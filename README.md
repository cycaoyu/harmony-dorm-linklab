# 宿序实验室

> 智能宿舍自动化规则编排 App · 主题三「联动实验室」  
> HarmonyOS 5.0.5（API 17） · ArkTS / ArkUI · Stage Model

![运行效果](docs/images/run-composite.png)

宿舍里的空调、照明、风扇和加湿器常常各自控制：温度高要制冷，湿度高要除湿，天暗要补光，太干要加湿。把这些想法写成“满足条件时执行设备动作”的规则并不难，难的是让规则**可解释地执行**：哪些条件命中了、为什么这条规则先执行、同一台设备被两条规则同时控制时怎么办、退出重开后还记不记得。

宿序实验室把这些环节做成一个离线可运行的 Mock App：调整温度/湿度/光照，查看规则引擎的执行顺序，发现并调整冲突，最后在进程重启后恢复规则、设备与记录。

## 功能

- **Mock 环境**：温度、湿度、光照三个可调读数，预设“夏夜闷热 / 梅雨午后 / 冬夜干燥”三组场景。
- **4 类设备**：空调、照明、风扇、加湿器，状态包括开关、模式、亮度、风速、雾量。
- **规则管理**：内置 9 条规则，支持新增、编辑、删除、启停；规则可以包含 2 个 AND 条件。
- **规则引擎**：按优先级降序、同优先级按规则 ID 升序执行；首次控制设备的规则生效，后续同设备动作若不同则记为冲突并跳过。
- **执行记录**：记录环境快照、命中顺序、每台设备的前后变化、跳过/冲突原因，最多保留 20 条。
- **持久化**：规则、设备、环境、当前场景存入 Preferences；执行记录存入 RDB `run_logs`。
- **恢复与清理**：支持恢复默认规则/设备、清空记录；所有写操作有失败提示。
- **自动化测试**：12 条 Hypium 本地单元测试，正常、边界、异常全覆盖。

## 应用截图

| 演练页 | 运行结果 |
|---|---|
| ![dashboard](docs/screenshots/01-dashboard.jpg) | ![result](docs/screenshots/02-run-devices.jpg) |

| 规则编排 | 规则编辑 |
|---|---|
| ![rules](docs/screenshots/03-rules.jpg) | ![editor](docs/screenshots/04-rule-editor.jpg) |

| 执行记录 | 重启后恢复 |
|---|---|
| ![logs](docs/screenshots/05-logs.jpg) | ![restore](docs/screenshots/07-restore-devices.jpg) |

## 运行环境

| 项目 | 版本 |
|---|---|
| 开发工具 | DevEco Studio 5.0.13.240 |
| HarmonyOS SDK | 5.0.5（API 17） |
| 应用模型 | Stage Model |
| 语言 / UI | ArkTS / ArkUI |
| 本地单元测试框架 | Hypium 1.0.21 |
| 验证设备 | HarmonyOS 5.0.5 手机模拟器（API 17，x86_64） |
| Node（构建工具） | 18.20.1 |
| 应用包名 | `com.cy.linklab` |

## 运行方法

### 方式一：DevEco Studio（推荐）

1. 使用 DevEco Studio 5.0.13.240 或兼容的 API 17 版本打开本目录；
2. 等待 `ohpm install` / Sync 完成；
3. 启动 API 17 手机模拟器，或连接开启开发者模式的 HarmonyOS 5.0.5 真机；
4. 选择 `entry` 模块，点击 Run；
5. 真机运行时如果提示没有签名，按 DevEco 的提示完成自动签名后再运行。

### 方式二：命令行构建（本机验证方式）

```powershell
$env:NODE_HOME='<DevEco Studio>/tools/node'
$env:JAVA_HOME='<DevEco Studio>/jbr'
$env:DEVECO_SDK_HOME='<DevEco Studio>/sdk'
$env:HVIGOR_USER_HOME='<项目目录>/.hvigor-home'
$env:NPM_CONFIG_CACHE='<项目目录>/.npm-cache'
hvigorw assembleHap --mode module -p product=default -p module=entry@default -p buildMode=debug --no-daemon
```

本机实测构建成功，输出在 `entry/build/default/outputs/default/entry-default-unsigned.hap`。

### 本地单元测试

```powershell
hvigorw test --mode module -p product=default -p module=entry@default -p isLocalTest=true -p unitTestMode=true --no-daemon
```

本机结果：`Tests run: 12, Failure: 0, Error: 0, Pass: 12, Ignore: 0`。  
原始日志见 [docs/evidence/unit-test-result.txt](docs/evidence/unit-test-result.txt)。

## 规则引擎设计

### 执行顺序

1. `validateEnvironment` 检查环境范围；
2. 收集 `enabled` 为 true 且条件全部满足的规则；
3. 按 `priority` 降序、`id` 升序排序；
4. 逐条处理动作：如果目标设备尚未被控制，写入新的设备状态；否则检查该动作是否与已生效动作相同；
5. 不同则 `conflictCount + 1`、`skippedCount + 1`，记录冲突原因；相同则仅跳过；
6. 返回新设备数组、`changes`、`matchedRuleIds`。

关键输入输出：

```ts
evaluateRules(
  rules: AutomationRule[],
  env: Environment,
  devices: DeviceState[]
): EngineResult
```

### 9 条默认规则

| 规则 | 条件 | 动作 | 优先级 |
|---|---|---|---|
| R01 高温高湿 · 制冷 | 温度 ≥ 29°C **且** 湿度 ≥ 70% | 空调制冷 24°C | 80 |
| R02 回南天 · 除湿 | 湿度 ≥ 80% | 空调除湿 26°C | 60 |
| R03 暗光 · 补光 | 光照 < 300 lx | 照明亮度 80% | 50 |
| R04 闷热 · 通风 | 温度 ≥ 27°C **且** 湿度 ≥ 60% | 风扇中速 | 40 |
| R05 干燥 · 加湿 | 湿度 < 45% | 加湿器 2 档 | 45 |
| R06 温度回落 · 关空调 | 温度 ≤ 25°C | 空调关闭 | 85 |
| R07 光照充足 · 关灯 | 光照 ≥ 600 lx | 照明关闭 | 55 |
| R08 湿度回升 · 关加湿 | 湿度 ≥ 55% | 加湿器关闭 | 56 |
| R09 环境舒适 · 关风扇 | 温度 < 25°C **且** 湿度 < 60% | 风扇关闭 | 42 |

R01 与 R02 都控制空调。夏夜场景（31°C / 82% / 180 lx）中，R01 先执行；R02 的目标动作与之不同，因此被记为冲突。开启/关闭规则之间留有区间（例如空调 25°C 以下关、29°C 以上开），形成简单的迟滞，避免临界值频繁切换。

### 冲突调整方法

在规则页修改任意规则的 P 值，重新运行即可。例如把 R02 改为 P93 后，R02 会先写入空调除湿；R01 随后因同设备冲突被跳过。调整后按底部“恢复默认”即可回到初始 9 条启用状态。

## 持久化

### Preferences

| 键 | 内容 |
|---|---|
| `rules_v1` | 规则数组 JSON |
| `devices_v1` | 4 台设备状态 |
| `env_v1` | 温度/湿度/光照 |
| `scenario_v1` | 当前场景 ID（空串为手动环境） |

### RDB

```sql
CREATE TABLE IF NOT EXISTS run_logs (
  id TEXT PRIMARY KEY NOT NULL,
  created_at INTEGER NOT NULL,
  scenario_name TEXT NOT NULL,
  env_json TEXT NOT NULL,
  result_json TEXT NOT NULL
);
```

执行记录按时间倒序读取最近 20 条；插入后清理旧记录。读取损坏的 JSON 行会被跳过，Preferences JSON 损坏时回退默认规则/设备。

重启验证：`aa force-stop` 后重新 `aa start`，记录页仍显示原记录，设备页仍保持空调制冷 24°C、照明 80%、风扇中速、加湿器关闭。见 [恢复组合图](docs/images/restore-composite.png) 和 [证据说明](docs/evidence/README.md)。

## 测试

| 测试组 | 数量 | 覆盖内容 |
|---|---|---|
| RuleEngineNormal | 4 | 夏夜冲突与顺序、冬夜设备、禁用规则、优先级修改 |
| RuleEngineBoundary | 5 | 29°C/70%、300/600 lx、45/55% 迟滞、双条件 AND、同优先级 ID 平局 |
| RuleEngineException | 3 | 越界环境、空条件规则、无命中保持设备 |
| **合计** | **12** | **Failure: 0 / Error: 0** |

![Hypium 测试输出](docs/images/unit-test-output.png)

## 架构

![系统架构](docs/images/architecture.png)

![业务流程图](docs/images/business-flow.png)

代码分层：

```text
entry/src/main/ets/
  model/Domain.ets            领域模型与类型
  data/Defaults.ets           默认规则、设备与场景
  data/SettingsStore.ets      Preferences
  data/LogStore.ets           RDB
  engine/RuleEngine.ets       纯函数规则引擎
  pages/Index.ets             ArkUI 三页签界面
entry/src/test/
  RuleEngine.test.ets         12 条 Hypium 本地单元测试
```

## 演示录屏

[38.9 秒实机演示](docs/demo.mp4)（模拟器屏幕逐帧采集合成，30 fps，630×1360）

## 文档

- [软件需求说明书（Word）](docs/软件需求说明书.docx)
- [软件需求说明书（Markdown）](docs/软件需求说明书.md)
- [验证证据](docs/evidence/README.md)
- [个人期末报告（Word）](docs/鸿蒙高级应用开发工程师认证-20230313134-曹煜-期末大作业报告.docx)
- [个人期末报告（PDF 预览）](docs/鸿蒙高级应用开发工程师认证-20230313134-曹煜-期末大作业报告.pdf)

## 提交前必须完成

本项目本地代码、测试、截图与录屏已完成。以下两项为课程交付的硬性要求，需要账号持有人完成：

1. 注册/使用一个 **可用的唯一 GitHub 用户名**（`cy` 已被其他用户占用，建议如 `cy-linklab` 或 `cy-20230313134`）；
2. 新建仓库（建议名 `harmony-dorm-linklab`），将本地提交推送到远端，然后把**用户名**和**仓库 URL**同时写入：

   - 学习通作业答案处；
   - 本 README 的本节；
   - `docs/软件需求说明书.docx` 和报告基本信息。

本地仓库已经包含真实代码和提交历史，远端推送后即可核验。推送示例：

```bash
git remote add origin https://github.com/<GitHub用户名>/harmony-dorm-linklab.git
git push -u origin main
```

推送后请同时核对：提交历史中的作者邮箱是否为 `3308682911@qq.com`，GitHub 账号与报告/README 中的用户名是否一致。

## 已知限制

- 设备动作是 Mock 状态，不驱动真实空调/灯具/风扇/加湿器。
- 场景为内置 3 组，不支持自定义场景命名保存。
- 执行记录最多 20 条，够课堂实验，不适合长期审计。
- 规则条件目前支持 1～2 个环境条件，不支持时间、用户是否在宿舍等额外维度。
- 未接入云平台与多用户同步。

## 独立完成说明

本项目由曹煜（20230313134，23物联1）独立完成。需求分析、数据建模、规则引擎、ArkUI 界面、Preferences/RDB 持久化、测试、文档与报告均由本人完成，无组员。

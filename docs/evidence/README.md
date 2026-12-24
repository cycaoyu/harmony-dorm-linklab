# 验证证据

本目录保存期末大作业的真实运行证据。截图来自 HarmonyOS 5.0.5（API 17）模拟器，应用包名为 `com.cy.linklab`。

## 1. 编译与安装

- HAP 构建命令：

```text
hvigorw assembleHap --mode module -p product=default -p module=entry@default -p buildMode=debug --no-daemon
```

- 结果：`BUILD SUCCESSFUL`，输出 `entry/build/default/outputs/default/entry-default-unsigned.hap`。
- 模拟器安装：

```text
hdc -t 127.0.0.1:5555 install -r entry-default-unsigned.hap
hdc -t 127.0.0.1:5555 shell aa start -a EntryAbility -b com.cy.linklab
```

- 结果：`install bundle successfully`、`start ability successfully`。

## 2. 单元测试

执行命令：

```text
hvigorw test --mode module -p product=default -p module=entry@default -p isLocalTest=true -p unitTestMode=true --no-daemon
```

原始结果见 [unit-test-result.txt](unit-test-result.txt)，摘录：

```text
Tests run: 12, Failure: 0, Error: 0, Pass: 12, Ignore: 0
```

12 条测试分为 `RuleEngineNormal`、`RuleEngineBoundary`、`RuleEngineException` 三组，覆盖正常、边界与异常输入。

## 3. 进程重启恢复

验证步骤：

1. 在“演练”页点击“夏夜闷热”，产生 1 条执行记录；
2. 使用 `hdc shell aa force-stop com.cy.linklab` 结束进程；
3. 使用 `hdc shell aa start -a EntryAbility -b com.cy.linklab` 重新启动；
4. 重新进入“记录”页，原记录仍存在；返回“演练”页，设备卡仍为空调制冷 24°C、照明 80%、风扇中速、加湿器关闭。

证据：

- [restart-logs.jpg](../screenshots/06-restore-logs.jpg)
- [restart-devices.jpg](../screenshots/07-restore-devices.jpg)
- 对 `/data/app/el2/100/database/com.cy.linklab/rdb/linklab.db` 的实际查询（在宿主机用 Python `sqlite3` 读取）：

```text
tables [('run_logs',)]
rows 2
my15s3fq-1jpy 1798092384614 夏夜闷热 {"temp":31,"humidity":82,"light":180}
 matched ['R01', 'R02', 'R08', 'R03', 'R04'] applied 4 skipped 1 conflict 1
```

`run_logs` 中保存了执行顺序、`appliedCount=4`、`skippedCount=1`、`conflictCount=1`，与环境 31°C/82%/180 lx 的预期一致。数据库文件 [linklab.db](linklab.db) 保留在本目录供核查。

## 4. 录屏

[演示录屏](../demo.mp4) 是从模拟器屏幕逐帧采集后按原始时序合成的 38.9 秒视频，分辨率 630×1360，30 fps。内容依次为：启动、运行“夏夜闷热”、查看设备与冲突结果、查看规则与编辑器、查看执行记录、强制结束进程后重开并恢复记录/设备。录屏使用真实设备画面，没有用静态页面拼接代替交互过程。

## 5. 截图文件

`docs/screenshots/` 保存 7 张未裁切的原始手机截图：

| 文件 | 内容 |
|---|---|
| 01-dashboard.jpg | 冷启动后的演练页 |
| 02-run-devices.jpg | 运行后的结果条与 4 台设备 |
| 03-rules.jpg | 9 条规则、9 条启用 |
| 04-rule-editor.jpg | R01 编辑界面：双条件 AND、优先级与动作 |
| 05-logs.jpg | RDB 执行记录与 R02 冲突原因 |
| 06-restore-logs.jpg | 强制结束并重开后的记录仍存在 |
| 07-restore-devices.jpg | 强制结束并重开后的设备状态恢复 |

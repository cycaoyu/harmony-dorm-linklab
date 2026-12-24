import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { promptAction } from '@kit.ArkUI';
import {
  AutomationRule,
  CompareOp,
  DeviceAction,
  DeviceChange,
  DeviceId,
  DeviceMode,
  DeviceState,
  EngineResult,
  EnvKey,
  Environment,
  RuleCondition,
  RunRecord,
  Scenario,
  actionText,
  cloneEnvironment,
  conditionText,
  deviceBadge,
  deviceColor,
  deviceLabel,
  deviceSummary,
  deviceTint,
  envLabel,
  envUnit,
  environmentShort,
  formatDate,
  formatTime,
  modeLabel,
  pad2,
  sameDeviceState
} from '../model/Domain';
import {
  defaultDevices,
  defaultEnvironment,
  defaultRules,
  defaultScenarios,
  scenarioNameById
} from '../data/Defaults';
import {
  loadDevices,
  loadEnvironment,
  loadRules,
  loadScenario,
  openSettingsStore,
  saveDevices,
  saveEnvironment,
  saveRules,
  saveScenario
} from '../data/SettingsStore';
import { clearRunLogs, ensureLogDb, insertRunLog, loadRunLogs } from '../data/LogStore';
import { evaluateRules } from '../engine/RuleEngine';

const PRIMARY: string = '#1B5B50';
const INK: string = '#1C2A25';
const MUTED: string = '#7C877F';
const PAGE_BG: string = '#F3F5F0';

@Entry
@Component
struct Index {
  @State private ready: boolean = false;
  @State private activeTab: number = 0;
  @State private rules: AutomationRule[] = [];
  @State private devices: DeviceState[] = [];
  @State private env: Environment = defaultEnvironment();
  @State private logs: RunRecord[] = [];
  @State private scenarios: Scenario[] = defaultScenarios();
  @State private currentScenarioId: string = 'summer_night';
  @State private lastResult: EngineResult | undefined = undefined;
  @State private pendingRun: boolean = true;
  @State private storageNote: string = 'Preferences + RDB';
  @State private loadNote: string = '正在恢复本地规则与设备状态…';
  @State private ruleCount: number = 0;
  @State private deviceCount: number = 0;
  @State private enabledRuleCount: number = 0;

  @State private showEditor: boolean = false;
  @State private editingId: string = '';
  @State private editName: string = '';
  @State private editPriority: number = 50;
  @State private editSecond: boolean = false;
  @State private editC1Key: EnvKey = EnvKey.TEMP;
  @State private editC1Op: CompareOp = CompareOp.GTE;
  @State private editC1Value: number = 30;
  @State private editC2Key: EnvKey = EnvKey.HUMIDITY;
  @State private editC2Op: CompareOp = CompareOp.GTE;
  @State private editC2Value: number = 70;
  @State private editDevice: DeviceId = DeviceId.AC;
  @State private editOn: boolean = true;
  @State private editMode: DeviceMode = DeviceMode.COOL;
  @State private editValue: number = 24;
  @State private editError: string = '';

  private prefs?: preferences.Preferences;
  private appContext?: common.UIAbilityContext;
  private envSaveTimer: number = -1;

  aboutToAppear(): void {
    this.initialize();
  }

  aboutToDisappear(): void {
    if (this.envSaveTimer !== -1) {
      clearTimeout(this.envSaveTimer);
      this.envSaveTimer = -1;
    }
  }

  private refreshCounts(): void {
    let enabled = 0;
    for (let i = 0; i < this.rules.length; i++) {
      if (this.rules[i].enabled) {
        enabled += 1;
      }
    }
    this.ruleCount = this.rules.length;
    this.deviceCount = this.devices.length;
    this.enabledRuleCount = enabled;
  }

  private async initialize(): Promise<void> {
    this.ready = false;
    this.loadNote = '正在恢复本地规则与设备状态…';
    try {
      this.appContext = getContext(this) as common.UIAbilityContext;
      this.prefs = await openSettingsStore(this.appContext);
      this.rules = await loadRules(this.prefs);
      this.devices = await loadDevices(this.prefs);
      this.env = await loadEnvironment(this.prefs);
      this.currentScenarioId = await loadScenario(this.prefs);
      this.scenarios = defaultScenarios();
      try {
        await ensureLogDb(this.appContext);
        this.logs = await loadRunLogs(this.appContext);
        this.storageNote = `已恢复 ${this.rules.length} 条规则 / ${this.logs.length} 条演练记录`;
      } catch (logError) {
        this.logs = [];
        this.storageNote = 'RDB 暂不可用，规则仍从 Preferences 恢复';
      }
      this.pendingRun = this.logs.length === 0;
      this.refreshCounts();
      this.ready = true;
      this.loadNote = '已就绪';
      await this.persistRules();
      await this.persistRuntime();
    } catch (error) {
      this.rules = defaultRules();
      this.devices = defaultDevices();
      this.env = defaultEnvironment();
      this.currentScenarioId = 'summer_night';
      this.scenarios = defaultScenarios();
      this.logs = [];
      this.pendingRun = true;
      this.refreshCounts();
      this.storageNote = '本地存储不可用，当前使用默认模拟数据';
      this.loadNote = '已使用默认数据启动';
      this.ready = true;
    }
  }

  private toast(message: string): void {
    promptAction.showToast({ message: message, duration: 2200 });
  }

  private async persistRules(): Promise<void> {
    const store = this.prefs;
    if (store === undefined) {
      return;
    }
    try {
      await saveRules(store, this.rules);
      this.storageNote = '规则已写入 Preferences';
    } catch (error) {
      this.storageNote = '规则保存失败，当前仅保留内存状态';
      console.error('[LinkLab] save rules failed');
    }
  }

  private async persistRuntime(): Promise<void> {
    const store = this.prefs;
    if (store === undefined) {
      return;
    }
    try {
      await saveDevices(store, this.devices);
      await saveEnvironment(store, this.env);
      await saveScenario(store, this.currentScenarioId);
      this.storageNote = 'Preferences + RDB 已同步';
    } catch (error) {
      this.storageNote = '运行状态保存失败，当前仅保留内存状态';
      console.error('[LinkLab] save runtime failed');
    }
  }

  private scheduleEnvSave(): void {
    if (this.envSaveTimer !== -1) {
      clearTimeout(this.envSaveTimer);
    }
    this.envSaveTimer = setTimeout(() => {
      this.envSaveTimer = -1;
      this.persistRuntime();
    }, 280);
  }

  private updateEnvironment(key: string, rawValue: number): void {
    const value = Math.round(rawValue);
    if ((key === 'temp' && this.env.temp === value) ||
      (key === 'humidity' && this.env.humidity === value) ||
      (key === 'light' && this.env.light === value)) {
      return;
    }
    if (key === 'temp') {
      this.env = { temp: value, humidity: this.env.humidity, light: this.env.light };
    } else if (key === 'humidity') {
      this.env = { temp: this.env.temp, humidity: value, light: this.env.light };
    } else {
      this.env = { temp: this.env.temp, humidity: this.env.humidity, light: value };
    }
    this.currentScenarioId = '';
    this.pendingRun = true;
    this.scheduleEnvSave();
  }

  private applyScenario(scenario: Scenario): void {
    this.env = cloneEnvironment(scenario.env);
    this.currentScenarioId = scenario.id;
    this.pendingRun = false;
    this.runSimulation();
  }

  private makeRunId(): string {
    return `${Date.now().toString(36)}-${Math.floor(Math.random() * 100000).toString(36)}`;
  }

  private runSimulation(): void {
    if (!this.ready) {
      return;
    }
    const result = evaluateRules(this.rules, this.env, this.devices);
    if (!result.ok) {
      this.toast(result.errors.length > 0 ? result.errors[0] : '环境参数无效');
      return;
    }
    this.devices = result.devices;
    this.lastResult = result;
    this.pendingRun = false;
    const record: RunRecord = {
      id: this.makeRunId(),
      timestamp: Date.now(),
      scenarioName: this.currentScenarioId === '' ? '手动环境' :
        scenarioNameById(this.currentScenarioId),
      env: cloneEnvironment(this.env),
      result: result
    };
    this.logs = [record, ...this.logs].slice(0, 20);
    this.persistRuntime();
    this.persistLog(record);
    if (result.matchedRuleIds.length === 0) {
      this.toast('当前环境没有规则命中');
      return;
    }
    let message = `已执行 ${result.appliedCount} 条规则`;
    if (result.conflictCount > 0) {
      message += `，${result.conflictCount} 条冲突按优先级跳过`;
    }
    this.toast(message);
  }

  private async persistLog(record: RunRecord): Promise<void> {
    const context = this.appContext;
    if (context === undefined) {
      return;
    }
    try {
      await insertRunLog(context, record);
    } catch (error) {
      this.storageNote = '执行记录写入 RDB 失败';
      console.error('[LinkLab] insert log failed');
    }
  }

  private confirmClearLogs(): void {
    if (this.logs.length === 0) {
      return;
    }
    this.getUIContext().showAlertDialog({
      title: '清空演练记录？',
      message: '只删除 RDB 中的执行记录，规则、设备和当前环境会保留。',
      primaryButton: {
        value: '取消',
        action: () => {
        }
      },
      secondaryButton: {
        value: '清空',
        fontColor: '#B65A45',
        action: () => {
          this.clearLogs();
        }
      }
    });
  }

  private async clearLogs(): Promise<void> {
    this.logs = [];
    const context = this.appContext;
    if (context === undefined) {
      return;
    }
    try {
      await clearRunLogs(context);
      this.storageNote = '演练记录已清空';
    } catch (error) {
      this.storageNote = '清空 RDB 记录失败';
    }
  }

  private sortRules(rules: AutomationRule[]): AutomationRule[] {
    const result = rules.slice();
    result.sort((left: AutomationRule, right: AutomationRule): number => {
      if (right.priority !== left.priority) {
        return right.priority - left.priority;
      }
      if (left.id < right.id) {
        return -1;
      }
      if (left.id > right.id) {
        return 1;
      }
      return 0;
    });
    return result;
  }

  private toggleRule(id: string, enabled: boolean): void {
    const next: AutomationRule[] = [];
    for (let i = 0; i < this.rules.length; i++) {
      const item = this.rules[i];
      if (item.id === id) {
        next.push({
          id: item.id,
          name: item.name,
          enabled: enabled,
          priority: item.priority,
          conditions: item.conditions,
          action: item.action
        });
      } else {
        next.push(item);
      }
    }
    this.rules = next;
    this.refreshCounts();
    this.pendingRun = true;
    this.persistRules();
  }

  private confirmDeleteRule(rule: AutomationRule): void {
    this.getUIContext().showAlertDialog({
      title: `删除「${rule.name}」？`,
      message: '删除后需要重新运行引擎，规则才会从当前决策中移除。',
      primaryButton: {
        value: '取消',
        action: () => {
        }
      },
      secondaryButton: {
        value: '删除',
        fontColor: '#B65A45',
        action: () => {
          this.deleteRule(rule.id);
        }
      }
    });
  }

  private deleteRule(id: string): void {
    const next: AutomationRule[] = [];
    for (let i = 0; i < this.rules.length; i++) {
      if (this.rules[i].id !== id) {
        next.push(this.rules[i]);
      }
    }
    this.rules = next;
    this.refreshCounts();
    this.pendingRun = true;
    this.persistRules();
    this.toast('规则已删除');
  }

  private confirmReset(): void {
    this.getUIContext().showAlertDialog({
      title: '恢复 9 条默认规则？',
      message: '内置规则和 4 台模拟设备会恢复初始状态；演练记录保留。',
      primaryButton: {
        value: '取消',
        action: () => {
        }
      },
      secondaryButton: {
        value: '恢复默认',
        fontColor: '#B65A45',
        action: () => {
          this.resetDefaults();
        }
      }
    });
  }

  private resetDefaults(): void {
    this.rules = defaultRules();
    this.devices = defaultDevices();
    this.env = defaultEnvironment();
    this.currentScenarioId = 'summer_night';
    this.lastResult = undefined;
    this.pendingRun = true;
    this.refreshCounts();
    this.persistRules();
    this.persistRuntime();
    this.toast('已恢复默认规则与设备');
  }

  private defaultConditionValue(key: EnvKey): number {
    if (key === EnvKey.TEMP) {
      return 28;
    }
    if (key === EnvKey.HUMIDITY) {
      return 70;
    }
    return 300;
  }

  private conditionMin(key: EnvKey): number {
    if (key === EnvKey.TEMP) {
      return 10;
    }
    if (key === EnvKey.HUMIDITY) {
      return 20;
    }
    return 0;
  }

  private conditionMax(key: EnvKey): number {
    if (key === EnvKey.TEMP) {
      return 45;
    }
    if (key === EnvKey.HUMIDITY) {
      return 100;
    }
    return 1000;
  }

  private conditionStep(key: EnvKey): number {
    if (key === EnvKey.LIGHT) {
      return 10;
    }
    return 1;
  }

  private openNewRule(): void {
    this.editingId = '';
    this.editName = '';
    this.editPriority = 50;
    this.editSecond = false;
    this.editC1Key = EnvKey.TEMP;
    this.editC1Op = CompareOp.GTE;
    this.editC1Value = 30;
    this.editC2Key = EnvKey.HUMIDITY;
    this.editC2Op = CompareOp.GTE;
    this.editC2Value = 70;
    this.editDevice = DeviceId.AC;
    this.editOn = true;
    this.editMode = DeviceMode.COOL;
    this.editValue = 24;
    this.editError = '';
    this.showEditor = true;
  }

  private openEditRule(rule: AutomationRule): void {
    this.editingId = rule.id;
    this.editName = rule.name;
    this.editPriority = rule.priority;
    this.editSecond = rule.conditions.length > 1;
    this.editC1Key = rule.conditions[0].key;
    this.editC1Op = rule.conditions[0].op;
    this.editC1Value = rule.conditions[0].value;
    this.editC2Key = rule.conditions.length > 1 ? rule.conditions[1].key : EnvKey.HUMIDITY;
    this.editC2Op = rule.conditions.length > 1 ? rule.conditions[1].op : CompareOp.GTE;
    this.editC2Value = rule.conditions.length > 1 ? rule.conditions[1].value : 70;
    this.editDevice = rule.action.deviceId;
    this.editOn = rule.action.on;
    this.editMode = rule.action.mode;
    this.editValue = rule.action.value;
    this.editError = '';
    this.showEditor = true;
  }

  private setEditDevice(deviceId: DeviceId): void {
    if (this.editDevice === deviceId) {
      return;
    }
    this.editDevice = deviceId;
    if (deviceId === DeviceId.AC) {
      this.editValue = 24;
      this.editMode = DeviceMode.COOL;
    } else if (deviceId === DeviceId.LIGHT) {
      this.editValue = 80;
    } else {
      this.editValue = 2;
    }
  }

  private setConditionKey(index: number, key: EnvKey): void {
    if (index === 1) {
      if (this.editC1Key !== key) {
        this.editC1Key = key;
        this.editC1Value = this.defaultConditionValue(key);
      }
    } else if (this.editC2Key !== key) {
      this.editC2Key = key;
      this.editC2Value = this.defaultConditionValue(key);
    }
  }

  private setConditionOp(index: number, op: CompareOp): void {
    if (index === 1) {
      this.editC1Op = op;
    } else {
      this.editC2Op = op;
    }
  }

  private setConditionValue(index: number, value: number): void {
    if (index === 1) {
      this.editC1Value = value;
    } else {
      this.editC2Value = value;
    }
  }

  private saveEditor(): void {
    const name = this.editName.trim();
    if (name.length === 0) {
      this.editError = '请填写规则名称';
      return;
    }
    const conditions: RuleCondition[] = [
      { key: this.editC1Key, op: this.editC1Op, value: this.editC1Value }
    ];
    if (this.editSecond) {
      conditions.push({ key: this.editC2Key, op: this.editC2Op, value: this.editC2Value });
    }
    const action: DeviceAction = {
      deviceId: this.editDevice,
      on: this.editOn,
      mode: this.editMode,
      value: this.editValue
    };
    const next: AutomationRule[] = [];
    if (this.editingId === '') {
      const id = `R${Date.now().toString(36).toUpperCase()}${Math.floor(Math.random() * 90 + 10)}`;
      next.push({
        id: id,
        name: name,
        enabled: true,
        priority: this.editPriority,
        conditions: conditions,
        action: action
      });
      for (let i = 0; i < this.rules.length; i++) {
        next.push(this.rules[i]);
      }
    } else {
      for (let i = 0; i < this.rules.length; i++) {
        const item = this.rules[i];
        if (item.id === this.editingId) {
          next.push({
            id: item.id,
            name: name,
            enabled: item.enabled,
            priority: this.editPriority,
            conditions: conditions,
            action: action
          });
        } else {
          next.push(item);
        }
      }
    }
    this.rules = this.sortRules(next);
    this.refreshCounts();
    this.showEditor = false;
    this.pendingRun = true;
    this.persistRules();
    this.toast(this.editingId === '' ? '规则已创建' : '规则已更新');
  }

  private changeSummary(change: DeviceChange): string {
    const name = deviceLabel(change.deviceId);
    if (sameDeviceState(change.before, change.after)) {
      return `${name} 保持 ${deviceSummary(change.before)}`;
    }
    return `${name} ${deviceSummary(change.before)} → ${deviceSummary(change.after)}`;
  }

  private changeTag(change: DeviceChange): string {
    if (!change.accepted) {
      return change.conflict ? '冲突' : '跳过';
    }
    return '执行';
  }

  private changeTagColor(change: DeviceChange): string {
    if (!change.accepted) {
      return change.conflict ? '#B06A18' : '#7D8981';
    }
    return '#21705F';
  }

  private actionLabel(): string {
    if (this.editDevice === DeviceId.AC) {
      return '目标温度';
    }
    if (this.editDevice === DeviceId.LIGHT) {
      return '亮度';
    }
    if (this.editDevice === DeviceId.FAN) {
      return '风速档位';
    }
    return '雾量档位';
  }

  private actionMin(): number {
    if (this.editDevice === DeviceId.AC) {
      return 18;
    }
    if (this.editDevice === DeviceId.LIGHT) {
      return 10;
    }
    return 1;
  }

  private actionMax(): number {
    if (this.editDevice === DeviceId.AC) {
      return 30;
    }
    if (this.editDevice === DeviceId.LIGHT) {
      return 100;
    }
    return 3;
  }

  private actionStep(): number {
    if (this.editDevice === DeviceId.LIGHT) {
      return 5;
    }
    return 1;
  }

  private actionUnit(): string {
    if (this.editDevice === DeviceId.AC) {
      return '°C';
    }
    if (this.editDevice === DeviceId.LIGHT) {
      return '%';
    }
    return '档';
  }

  build() {
    Column() {
      this.header()
      if (this.ready) {
        Stack() {
          if (this.activeTab === 0) {
            this.practicePage()
          } else if (this.activeTab === 1) {
            this.rulesPage()
          } else {
            this.recordsPage()
          }
        }
        .width('100%')
        .layoutWeight(1)
        this.bottomNav()
      } else {
        this.loadingPage()
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(PAGE_BG)
    .bindSheet($$this.showEditor, this.ruleSheet(), {
      height: '92%',
      showClose: true,
      backgroundColor: '#F3F5F0'
    })
  }

  @Builder
  header() {
    Column({ space: 14 }) {
      Row() {
        Column({ space: 2 }) {
          Text('宿序实验室')
            .fontSize(26)
            .fontWeight(FontWeight.Bold)
            .fontColor('#F4FFF9')
            .letterSpacing(1)
          Text('SMART DORM · AUTOMATION LAB')
            .fontSize(8)
            .fontColor('#A7D3C3')
            .letterSpacing(1.4)
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
        Column({ space: 2 }) {
          Text('MOCK')
            .fontSize(8)
            .fontWeight(FontWeight.Medium)
            .fontColor('#174E49')
          Text('API 17')
            .fontSize(9)
            .fontColor('#5A8075')
        }
        .padding({ left: 10, right: 10, top: 7, bottom: 7 })
        .borderRadius(12)
        .backgroundColor('#E9F5EF')
      }
      .width('100%')

      Row({ space: 8 }) {
        Text(`${this.deviceCount} 类设备`)
          .fontSize(9)
          .fontColor('#D8F3E7')
          .padding({ left: 9, right: 9, top: 5, bottom: 5 })
          .backgroundColor('#26FFFFFF')
          .borderRadius(20)
        Text(`${this.ruleCount} 条规则`)
          .fontSize(9)
          .fontColor('#D8F3E7')
          .padding({ left: 9, right: 9, top: 5, bottom: 5 })
          .backgroundColor('#26FFFFFF')
          .borderRadius(20)
        Text(`${this.enabledRuleCount} 条启用`)
          .fontSize(9)
          .fontColor('#D8F3E7')
          .padding({ left: 9, right: 9, top: 5, bottom: 5 })
          .backgroundColor('#26FFFFFF')
          .borderRadius(20)
      }
      .width('100%')
    }
    .width('100%')
    .padding({ left: 20, right: 20, top: 18, bottom: 16 })
    .linearGradient({
      angle: 125,
      colors: [['#123E3B', 0.0], ['#1B5B50', 0.62], ['#267166', 1.0]]
    })
    .borderRadius({ bottomLeft: 28, bottomRight: 28 })
  }

  @Builder
  loadingPage() {
    Column({ space: 14 }) {
      LoadingProgress()
        .width(44)
        .height(44)
        .color(PRIMARY)
      Text(this.loadNote)
        .fontSize(13)
        .fontColor(INK)
      Text('规则与设备来自 Preferences，演练日志来自 RDB')
        .fontSize(10)
        .fontColor(MUTED)
    }
    .width('100%')
    .layoutWeight(1)
    .justifyContent(FlexAlign.Center)
  }

  @Builder
  bottomNav() {
    Row() {
      this.navItem(0, '▶', '演练')
      this.navItem(1, '≋', '规则')
      this.navItem(2, '≡', '记录')
    }
    .width('100%')
    .height(64)
    .padding({ left: 10, right: 10 })
    .backgroundColor('#FFFFFF')
    .border({ width: { top: 1 }, color: '#E5EBE4' })
  }

  @Builder
  navItem(index: number, marker: string, label: string) {
    Row({ space: 7 }) {
      Text(marker)
        .fontSize(15)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.activeTab === index ? PRIMARY : '#9AA59D')
      Text(label)
        .fontSize(11)
        .fontWeight(this.activeTab === index ? FontWeight.Medium : FontWeight.Regular)
        .fontColor(this.activeTab === index ? PRIMARY : '#8C978F')
    }
    .layoutWeight(1)
    .height(42)
    .justifyContent(FlexAlign.Center)
    .borderRadius(16)
    .backgroundColor(this.activeTab === index ? '#E5F2EA' : '#00FFFFFF')
    .onClick(() => {
      this.activeTab = index;
    })
  }

  @Builder
  practicePage() {
    Scroll() {
      Column({ space: 14 }) {
        this.environmentCard()
        this.scenarioSection()
        this.runButton()
        if (this.pendingRun) {
          Text('环境或规则有变更，点击运行以刷新设备状态并写入日志。')
            .fontSize(10)
            .fontColor('#A36A22')
            .width('100%')
            .padding({ left: 4, right: 4 })
        }
        this.resultCard()
        this.deviceSection()
        Text('设备动作由规则引擎计算，不是固定动画；每次运行都会按优先级重放。')
          .fontSize(10)
          .fontColor('#8B968E')
          .width('100%')
          .padding({ left: 4, right: 4, bottom: 6 })
      }
      .width('100%')
      .padding({ left: 18, right: 18, top: 14, bottom: 24 })
    }
    .width('100%')
    .height('100%')
    .scrollBar(BarState.Off)
  }

  @Builder
  environmentCard() {
    Column({ space: 12 }) {
      Row() {
        Column({ space: 2 }) {
          Text('Mock 环境')
            .fontSize(17)
            .fontWeight(FontWeight.Bold)
            .fontColor(INK)
          Text('拖动传感器读数，再让规则引擎演算')
            .fontSize(10)
            .fontColor(MUTED)
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
        Text(this.currentScenarioId === '' ? '手动环境' : scenarioNameById(this.currentScenarioId))
          .fontSize(10)
          .fontColor(PRIMARY)
          .padding({ left: 10, right: 10, top: 6, bottom: 6 })
          .backgroundColor('#E9F4ED')
          .borderRadius(14)
      }
      .width('100%')

      this.envRow('温度', 'temp', this.env.temp, '°C', 10, 45, 1, '#DE7955')
      this.envRow('湿度', 'humidity', this.env.humidity, '%', 20, 100, 1, '#4C8EC4')
      this.envRow('光照', 'light', this.env.light, 'lx', 0, 1000, 10, '#C89B34')
    }
    .width('100%')
    .padding(17)
    .backgroundColor('#FFFFFF')
    .borderRadius(22)
  }

  @Builder
  envRow(label: string, key: string, value: number, unit: string,
    min: number, max: number, step: number, color: string) {
    Column({ space: 2 }) {
      Row() {
        Text(label)
          .fontSize(12)
          .fontColor('#48564F')
        Blank()
        Text(`${value}${unit}`)
          .fontSize(15)
          .fontWeight(FontWeight.Bold)
          .fontColor(INK)
      }
      .width('100%')

      Slider({ value: value, min: min, max: max, step: step, style: SliderStyle.OutSet })
        .width('100%')
        .trackColor('#E7ECE7')
        .selectedColor(color)
        .blockColor(color)
        .onChange((next: number) => {
          this.updateEnvironment(key, next);
        })
    }
    .width('100%')
  }

  @Builder
  scenarioSection() {
    Column({ space: 9 }) {
      Row() {
        Text('场景演练')
          .fontSize(15)
          .fontWeight(FontWeight.Bold)
          .fontColor(INK)
        Blank()
        Text('点击卡片立即运行')
          .fontSize(9)
          .fontColor(MUTED)
      }
      .width('100%')
      .padding({ left: 4, right: 4 })

      Scroll() {
        Row({ space: 10 }) {
          ForEach(this.scenarios, (scenario: Scenario) => {
            this.scenarioCard(scenario)
          }, (scenario: Scenario) => `${scenario.id}-${this.currentScenarioId === scenario.id}`)
        }
      }
      .width('100%')
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
    }
    .width('100%')
  }

  @Builder
  scenarioCard(scenario: Scenario) {
    Column({ space: 6 }) {
      Text(scenario.name)
        .fontSize(14)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.currentScenarioId === scenario.id ? '#F5FFF9' : INK)
      Text(scenario.caption)
        .fontSize(9)
        .fontColor(this.currentScenarioId === scenario.id ? '#C6E6D7' : '#7D8981')
        .maxLines(2)
        .lineHeight(13)
      Blank()
      Text(environmentShort(scenario.env))
        .fontSize(8)
        .fontColor(this.currentScenarioId === scenario.id ? '#D8F0E5' : PRIMARY)
    }
    .width(150)
    .height(116)
    .padding(13)
    .alignItems(HorizontalAlign.Start)
    .backgroundColor(this.currentScenarioId === scenario.id ? '#1B5B50' : '#FFFFFF')
    .borderRadius(18)
    .onClick(() => {
      this.applyScenario(scenario);
    })
  }

  @Builder
  runButton() {
    Button(`▶  运行规则引擎`)
      .width('100%')
      .height(50)
      .fontSize(15)
      .fontWeight(FontWeight.Medium)
      .fontColor('#FFFFFF')
      .backgroundColor(PRIMARY)
      .borderRadius(18)
      .shadow({ radius: 12, color: '#331B5B50', offsetX: 0, offsetY: 4 })
      .onClick(() => {
        this.runSimulation();
      })
  }

  @Builder
  resultCard() {
    if (this.lastResult !== undefined) {
      Column({ space: 8 }) {
        Row() {
          Text('上次演算')
            .fontSize(11)
            .fontWeight(FontWeight.Medium)
            .fontColor('#5E6D64')
          Blank()
          Text(this.pendingRun ? '结果待刷新' : '已同步')
            .fontSize(9)
            .fontColor(this.pendingRun ? '#A36A22' : '#32735F')
        }
        .width('100%')

        Text(`${this.lastResult.appliedCount} 条执行 · ${this.lastResult.skippedCount} 条跳过 · ${this.lastResult.conflictCount} 条冲突`)
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .fontColor(INK)
          .width('100%')

        if (this.lastResult.conflictCount > 0) {
          Row({ space: 7 }) {
            Text('!')
              .fontSize(10)
              .fontWeight(FontWeight.Bold)
              .fontColor('#FFFFFF')
              .width(18)
              .height(18)
              .textAlign(TextAlign.Center)
              .backgroundColor('#D4862D')
              .borderRadius(9)
            Text('同设备动作冲突时，优先级高者生效；可在规则页调整 P 值。')
              .fontSize(9)
              .fontColor('#8A5618')
              .layoutWeight(1)
              .lineHeight(14)
          }
          .width('100%')
        }

        Text(`命中顺序  ${this.lastResult.matchedRuleIds.join(' → ')}`)
          .fontSize(9)
          .fontColor('#718078')
          .width('100%')
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .width('100%')
      .padding(15)
      .backgroundColor(this.lastResult.conflictCount > 0 ? '#FFF6E6' : '#EDF7F1')
      .borderRadius(18)
    }
  }

  @Builder
  deviceSection() {
    Column({ space: 10 }) {
      Row() {
        Text('模拟设备')
          .fontSize(15)
          .fontWeight(FontWeight.Bold)
          .fontColor(INK)
        Blank()
        Text('4 台 · 状态可恢复')
          .fontSize(9)
          .fontColor(MUTED)
      }
      .width('100%')
      .padding({ left: 4, right: 4 })

      Grid() {
        ForEach(this.devices, (device: DeviceState) => {
          GridItem() {
            this.deviceCard(device)
          }
        }, (device: DeviceState) => `${device.id}-${device.on}-${device.mode}-${device.level}-${device.target}`)
      }
      .columnsTemplate('1fr 1fr')
      .rowsTemplate('1fr 1fr')
      .columnsGap(11)
      .rowsGap(11)
      .width('100%')
      .height(250)
      .scrollBar(BarState.Off)
      .enableScrollInteraction(false)
    }
    .width('100%')
  }

  @Builder
  deviceCard(device: DeviceState) {
    Column({ space: 7 }) {
      Row() {
        Text(deviceBadge(device.id))
          .fontSize(14)
          .fontWeight(FontWeight.Bold)
          .fontColor('#FFFFFF')
          .width(32)
          .height(32)
          .textAlign(TextAlign.Center)
          .backgroundColor(deviceColor(device.id))
          .borderRadius(11)
        Blank()
        Text(device.on ? '● 运行中' : '○ 待机')
          .fontSize(8)
          .fontColor(device.on ? '#2C725F' : '#95A098')
      }
      .width('100%')

      Text(device.name)
        .fontSize(14)
        .fontWeight(FontWeight.Medium)
        .fontColor(INK)
        .width('100%')

      Text(deviceSummary(device))
        .fontSize(12)
        .fontColor(device.on ? '#34584D' : '#8A958E')
        .width('100%')
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .width('100%')
    .height('100%')
    .padding(13)
    .alignItems(HorizontalAlign.Start)
    .backgroundColor(device.on ? deviceTint(device.id) : '#FFFFFF')
    .borderRadius(18)
    .border({ width: 1, color: device.on ? deviceColor(device.id) : '#ECF0EA' })
  }

  @Builder
  rulesPage() {
    Scroll() {
      Column({ space: 13 }) {
        Row() {
          Column({ space: 2 }) {
            Text('自动化规则')
              .fontSize(22)
              .fontWeight(FontWeight.Bold)
              .fontColor(INK)
            Text('条件满足即执行；冲突时优先级高者先写入')
              .fontSize(10)
              .fontColor(MUTED)
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)
          Button('＋ 新建')
            .height(38)
            .fontSize(12)
            .fontColor('#FFFFFF')
            .backgroundColor(PRIMARY)
            .borderRadius(14)
            .onClick(() => {
              this.openNewRule();
            })
        }
        .width('100%')
        .padding({ left: 4, right: 4, top: 2 })

        Row({ space: 9 }) {
          Text('裁决')
            .fontSize(11)
            .fontWeight(FontWeight.Bold)
            .fontColor('#9A5D16')
            .padding({ left: 9, right: 9, top: 5, bottom: 5 })
            .backgroundColor('#FFE9C7')
            .borderRadius(10)
          Text('优先级高者先执行；同优先级按规则 ID 升序。后到的同设备动作若不同，记为冲突并跳过。')
            .fontSize(9)
            .fontColor('#86551A')
            .layoutWeight(1)
            .lineHeight(14)
        }
        .width('100%')
        .padding(12)
        .backgroundColor('#FFF7E8')
        .borderRadius(16)

        if (this.rules.length === 0) {
          this.emptyRules()
        } else {
          ForEach(this.rules, (rule: AutomationRule) => {
            this.ruleCard(rule)
          }, (rule: AutomationRule) => `${rule.id}-${rule.enabled}-${rule.priority}-${rule.name}-${JSON.stringify(rule.conditions)}-${JSON.stringify(rule.action)}`)
        }

        Row() {
          Text('条件之间为 AND 关系；规则可新增、修改、启停和删除。')
            .fontSize(9)
            .fontColor(MUTED)
            .layoutWeight(1)
          Button('恢复默认')
            .height(34)
            .fontSize(10)
            .fontColor('#8A5B32')
            .backgroundColor('#F5EDE2')
            .borderRadius(12)
            .onClick(() => {
              this.confirmReset();
            })
        }
        .width('100%')
        .padding({ left: 4, right: 4, top: 2, bottom: 12 })
      }
      .width('100%')
      .padding({ left: 18, right: 18, top: 14, bottom: 22 })
    }
    .width('100%')
    .height('100%')
    .scrollBar(BarState.Off)
  }

  @Builder
  emptyRules() {
    Column({ space: 10 }) {
      Text('还没有规则')
        .fontSize(16)
        .fontWeight(FontWeight.Medium)
        .fontColor(INK)
      Text('新建一条“当……时，执行……”的自动联动，或恢复内置规则。')
        .fontSize(11)
        .fontColor(MUTED)
        .textAlign(TextAlign.Center)
      Button('新建第一条规则')
        .height(38)
        .fontSize(12)
        .fontColor('#FFFFFF')
        .backgroundColor(PRIMARY)
        .borderRadius(14)
        .onClick(() => {
          this.openNewRule();
        })
    }
    .width('100%')
    .padding(24)
    .backgroundColor('#FFFFFF')
    .borderRadius(20)
  }

  @Builder
  ruleCard(rule: AutomationRule) {
    Column({ space: 10 }) {
      Row({ space: 10 }) {
        Text(`P${rule.priority}`)
          .fontSize(10)
          .fontWeight(FontWeight.Bold)
          .fontColor('#FFFFFF')
          .padding({ left: 8, right: 8, top: 5, bottom: 5 })
          .backgroundColor(rule.priority >= 80 ? '#BF6A2C' :
            (rule.priority >= 60 ? '#2F7D6D' : '#839189'))
          .borderRadius(10)
        Column({ space: 3 }) {
          Text(rule.name)
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .fontColor(INK)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Text(`${rule.id} · ${rule.enabled ? '启用' : '已停用'}`)
            .fontSize(9)
            .fontColor('#8B968E')
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
        Toggle({ type: ToggleType.Switch, isOn: rule.enabled })
          .selectedColor(PRIMARY)
          .onChange((isOn: boolean) => {
            this.toggleRule(rule.id, isOn);
          })
      }
      .width('100%')

      Row({ space: 6 }) {
        ForEach(rule.conditions, (condition: RuleCondition) => {
          Text(conditionText(condition))
            .fontSize(9)
            .fontColor('#385248')
            .padding({ left: 9, right: 9, top: 5, bottom: 5 })
            .backgroundColor('#EEF5EF')
            .borderRadius(10)
        })
      }
      .width('100%')

      Row({ space: 8 }) {
        Text(deviceBadge(rule.action.deviceId))
          .fontSize(11)
          .fontWeight(FontWeight.Bold)
          .fontColor('#FFFFFF')
          .width(24)
          .height(24)
          .textAlign(TextAlign.Center)
          .backgroundColor(deviceColor(rule.action.deviceId))
          .borderRadius(8)
        Text(actionText(rule.action))
          .fontSize(11)
          .fontColor('#40534A')
          .layoutWeight(1)
        Text(rule.enabled ? '等待触发' : '停用')
          .fontSize(9)
          .fontColor(rule.enabled ? '#3B7B68' : '#98A39C')
      }
      .width('100%')
      .padding({ left: 10, right: 10, top: 9, bottom: 9 })
      .backgroundColor('#F8FAF7')
      .borderRadius(13)

      Divider()
        .color('#EDF1EC')
        .strokeWidth(1)

      Row() {
        Text('修改后需重新运行引擎')
          .fontSize(9)
          .fontColor('#98A39C')
          .layoutWeight(1)
        Button('编辑')
          .height(30)
          .fontSize(10)
          .fontColor(PRIMARY)
          .backgroundColor('#EAF4ED')
          .borderRadius(10)
          .onClick(() => {
            this.openEditRule(rule);
          })
        Button('删除')
          .height(30)
          .fontSize(10)
          .fontColor('#B25D48')
          .backgroundColor('#00FFFFFF')
          .borderRadius(10)
          .margin({ left: 4 })
          .onClick(() => {
            this.confirmDeleteRule(rule);
          })
      }
      .width('100%')
    }
    .width('100%')
    .padding(15)
    .backgroundColor(rule.enabled ? '#FFFFFF' : '#F7F9F6')
    .borderRadius(20)
    .opacity(rule.enabled ? 1 : 0.78)
    .border({ width: 1, color: '#EDF1EC' })
  }

  @Builder
  recordsPage() {
    Scroll() {
      Column({ space: 12 }) {
        Row() {
          Column({ space: 2 }) {
            Text('执行记录')
              .fontSize(22)
              .fontWeight(FontWeight.Bold)
              .fontColor(INK)
            Text('RDB · 触发、动作顺序与冲突都会被保留')
              .fontSize(10)
              .fontColor(MUTED)
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)
          Button('清空')
            .height(34)
            .fontSize(10)
            .fontColor('#B25D48')
            .backgroundColor('#F8E9E4')
            .borderRadius(12)
            .enabled(this.logs.length > 0)
            .onClick(() => {
              this.confirmClearLogs();
            })
        }
        .width('100%')
        .padding({ left: 4, right: 4, top: 2 })

        Row({ space: 8 }) {
          Text('本地存储')
            .fontSize(10)
            .fontWeight(FontWeight.Medium)
            .fontColor('#356655')
          Text(this.storageNote)
            .fontSize(9)
            .fontColor('#60746A')
            .layoutWeight(1)
            .maxLines(2)
        }
        .width('100%')
        .padding(12)
        .backgroundColor('#E9F4ED')
        .borderRadius(15)

        if (this.logs.length === 0) {
          this.emptyLogs()
        } else {
          ForEach(this.logs, (record: RunRecord) => {
            this.logCard(record)
          }, (record: RunRecord) => record.id)
        }
      }
      .width('100%')
      .padding({ left: 18, right: 18, top: 14, bottom: 24 })
    }
    .width('100%')
    .height('100%')
    .scrollBar(BarState.Off)
  }

  @Builder
  emptyLogs() {
    Column({ space: 12 }) {
      Text('≡')
        .fontSize(34)
        .fontColor('#A7B4AA')
      Text('暂无演练记录')
        .fontSize(15)
        .fontWeight(FontWeight.Medium)
        .fontColor(INK)
      Text('回到“演练”页选择场景或调整 Mock 环境，点击运行后这里会出现每条规则的执行顺序。')
        .fontSize(11)
        .fontColor(MUTED)
        .textAlign(TextAlign.Center)
        .lineHeight(17)
    }
    .width('100%')
    .padding(28)
    .backgroundColor('#FFFFFF')
    .borderRadius(20)
  }

  @Builder
  logCard(record: RunRecord) {
    Column({ space: 10 }) {
      Row({ space: 8 }) {
        Column({ space: 3 }) {
          Text(formatDate(record.timestamp))
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor(INK)
          Text(`${record.scenarioName} · ${formatTime(record.timestamp)}`)
            .fontSize(9)
            .fontColor('#8B968E')
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
        if (record.result.conflictCount > 0) {
          Text(`冲突 ${record.result.conflictCount}`)
            .fontSize(9)
            .fontColor('#995C16')
            .padding({ left: 8, right: 8, top: 4, bottom: 4 })
            .backgroundColor('#FFEBCB')
            .borderRadius(9)
        } else {
          Text('无冲突')
            .fontSize(9)
            .fontColor('#3C7764')
            .padding({ left: 8, right: 8, top: 4, bottom: 4 })
            .backgroundColor('#E8F5EE')
            .borderRadius(9)
        }
      }
      .width('100%')

      Text(`${record.env.temp}°C · ${record.env.humidity}% · ${record.env.light} lx`)
        .fontSize(10)
        .fontColor('#66756C')
        .width('100%')

      Row({ space: 9 }) {
        this.miniMetric('执行', record.result.appliedCount, '#2D7762')
        this.miniMetric('跳过', record.result.skippedCount, '#8A9490')
        this.miniMetric('冲突', record.result.conflictCount, '#B47222')
      }
      .width('100%')

      Divider()
        .color('#EEF2ED')
        .strokeWidth(1)

      ForEach(record.result.changes, (change: DeviceChange, index: number) => {
        this.logStep(change, index)
      })
    }
    .width('100%')
    .padding(15)
    .backgroundColor('#FFFFFF')
    .borderRadius(20)
    .border({ width: 1, color: '#EDF1EC' })
  }

  @Builder
  miniMetric(label: string, value: number, color: string) {
    Column({ space: 2 }) {
      Text(`${value}`)
        .fontSize(16)
        .fontWeight(FontWeight.Bold)
        .fontColor(color)
      Text(label)
        .fontSize(9)
        .fontColor('#8B968E')
    }
    .layoutWeight(1)
    .alignItems(HorizontalAlign.Start)
    .padding({ left: 10, right: 10, top: 8, bottom: 8 })
    .backgroundColor('#F7F9F6')
    .borderRadius(12)
  }

  @Builder
  logStep(change: DeviceChange, index: number) {
    Row({ space: 9 }) {
      Text(pad2(index + 1))
        .fontSize(9)
        .fontWeight(FontWeight.Bold)
        .fontColor('#91A097')
        .width(18)
      Column({ space: 3 }) {
        Row({ space: 6 }) {
          Text(`${change.ruleId} · ${change.ruleName}`)
            .fontSize(10)
            .fontColor('#3E5047')
            .layoutWeight(1)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Text(this.changeTag(change))
            .fontSize(8)
            .fontColor(this.changeTagColor(change))
            .padding({ left: 6, right: 6, top: 3, bottom: 3 })
            .backgroundColor(change.accepted ? '#EAF5EE' :
              (change.conflict ? '#FFF0D9' : '#F1F4F0'))
            .borderRadius(8)
        }
        .width('100%')

        Text(this.changeSummary(change))
          .fontSize(9)
          .fontColor('#6C7B72')
          .width('100%')
        if (change.conflict) {
          Text(change.reason)
            .fontSize(8)
            .fontColor('#AE6B1D')
            .width('100%')
        }
      }
      .layoutWeight(1)
    }
    .width('100%')
    .padding({ top: 5, bottom: 5 })
  }

  @Builder
  ruleSheet() {
    Scroll() {
      Column({ space: 14 }) {
        Row() {
          Column({ space: 3 }) {
            Text(this.editingId === '' ? '新建规则' : '编辑规则')
              .fontSize(22)
              .fontWeight(FontWeight.Bold)
              .fontColor(INK)
            Text('条件之间为 AND；同设备冲突按优先级裁决')
              .fontSize(10)
              .fontColor(MUTED)
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)
        }
        .width('100%')

        Column({ space: 7 }) {
          this.formLabel('规则名称')
          TextInput({ placeholder: '例如：夜间阅读补光', text: this.editName })
            .height(48)
            .fontSize(13)
            .fontColor(INK)
            .placeholderColor('#9EA9A2')
            .backgroundColor('#FFFFFF')
            .borderRadius(14)
            .padding({ left: 14, right: 14 })
            .maxLength(24)
            .onChange((value: string) => {
              this.editName = value;
            })
        }
        .width('100%')

        Column({ space: 7 }) {
          Row() {
            Text('优先级')
              .fontSize(11)
              .fontWeight(FontWeight.Medium)
              .fontColor('#4D5B53')
            Blank()
            Text(`P${this.editPriority}`)
              .fontSize(13)
              .fontWeight(FontWeight.Bold)
              .fontColor(PRIMARY)
          }
          .width('100%')
          Slider({ value: this.editPriority, min: 1, max: 100, step: 1, style: SliderStyle.OutSet })
            .width('100%')
            .trackColor('#E5EBE5')
            .selectedColor(PRIMARY)
            .blockColor(PRIMARY)
            .onChange((value: number) => {
              this.editPriority = Math.round(value);
            })
          Text('数值越大越先执行；同优先级按规则 ID 升序。')
            .fontSize(9)
            .fontColor('#8E9A92')
        }
        .width('100%')
        .padding(14)
        .backgroundColor('#FFFFFF')
        .borderRadius(16)

        Row() {
          Text('触发条件')
            .fontSize(13)
            .fontWeight(FontWeight.Bold)
            .fontColor(INK)
          Blank()
          Text('双条件 AND')
            .fontSize(10)
            .fontColor('#64726A')
          Toggle({ type: ToggleType.Switch, isOn: this.editSecond })
            .selectedColor(PRIMARY)
            .margin({ left: 6 })
            .onChange((isOn: boolean) => {
              this.editSecond = isOn;
              if (isOn && this.editC2Key === this.editC1Key) {
                this.editC2Key = EnvKey.HUMIDITY;
                this.editC2Op = CompareOp.GTE;
                this.editC2Value = this.defaultConditionValue(EnvKey.HUMIDITY);
              }
            })
        }
        .width('100%')
        .padding({ left: 4, right: 4 })

        this.conditionEditor(1, this.editC1Key, this.editC1Op, this.editC1Value)
        if (this.editSecond) {
          this.conditionEditor(2, this.editC2Key, this.editC2Op, this.editC2Value)
        }

        Text('执行动作')
          .fontSize(13)
          .fontWeight(FontWeight.Bold)
          .fontColor(INK)
          .width('100%')
          .padding({ left: 4 })

        Column({ space: 11 }) {
          this.formLabel('控制设备')
          Row({ space: 6 }) {
            this.deviceChip(DeviceId.AC, '空调')
            this.deviceChip(DeviceId.LIGHT, '照明')
            this.deviceChip(DeviceId.FAN, '风扇')
            this.deviceChip(DeviceId.HUMIDIFIER, '加湿器')
          }
          .width('100%')

          Row({ space: 6 }) {
            this.powerChip(true, '开启')
            this.powerChip(false, '关闭')
          }
          .width('100%')

          if (this.editOn) {
            if (this.editDevice === DeviceId.AC) {
              this.formLabel('空调模式')
              Row({ space: 6 }) {
                this.modeChip(DeviceMode.COOL, '制冷')
                this.modeChip(DeviceMode.DEHUMIDIFY, '除湿')
                this.modeChip(DeviceMode.HEAT, '制热')
              }
              .width('100%')
            }

            Row() {
              Text(this.actionLabel())
                .fontSize(11)
                .fontWeight(FontWeight.Medium)
                .fontColor('#4D5B53')
              Blank()
              Text(`${this.editValue}${this.actionUnit()}`)
                .fontSize(13)
                .fontWeight(FontWeight.Bold)
                .fontColor(PRIMARY)
            }
            .width('100%')
            Slider({
              value: this.editValue,
              min: this.actionMin(),
              max: this.actionMax(),
              step: this.actionStep(),
              style: SliderStyle.OutSet
            })
              .width('100%')
              .trackColor('#E5EBE5')
              .selectedColor(PRIMARY)
              .blockColor(PRIMARY)
              .onChange((value: number) => {
                this.editValue = Math.round(value);
              })
          }
        }
        .width('100%')
        .padding(14)
        .backgroundColor('#FFFFFF')
        .borderRadius(16)

        if (this.editError.length > 0) {
          Text(this.editError)
            .fontSize(11)
            .fontColor('#B4513C')
            .width('100%')
            .padding({ left: 4 })
        }

        Row({ space: 10 }) {
          Button('取消')
            .layoutWeight(1)
            .height(46)
            .fontSize(13)
            .fontColor('#647169')
            .backgroundColor('#E9EEE8')
            .borderRadius(15)
            .onClick(() => {
              this.showEditor = false;
            })
          Button(this.editingId === '' ? '保存规则' : '保存修改')
            .layoutWeight(2)
            .height(46)
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor('#FFFFFF')
            .backgroundColor(PRIMARY)
            .borderRadius(15)
            .onClick(() => {
              this.saveEditor();
            })
        }
        .width('100%')
        .padding({ top: 4, bottom: 26 })
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 12, bottom: 20 })
    }
    .width('100%')
    .height('100%')
    .scrollBar(BarState.Off)
    .backgroundColor('#F3F5F0')
  }

  @Builder
  formLabel(text: string) {
    Text(text)
      .fontSize(11)
      .fontWeight(FontWeight.Medium)
      .fontColor('#4D5B53')
      .width('100%')
  }

  @Builder
  conditionEditor(index: number, key: EnvKey, op: CompareOp, value: number) {
    Column({ space: 9 }) {
      Row() {
        Text(`条件 ${index}`)
          .fontSize(11)
          .fontWeight(FontWeight.Medium)
          .fontColor('#4D5B53')
        Blank()
        Text('全部满足')
          .fontSize(9)
          .fontColor('#88968E')
          .padding({ left: 9, right: 9, top: 4, bottom: 4 })
          .backgroundColor('#F0F4EF')
          .borderRadius(9)
      }
      .width('100%')

      Row({ space: 5 }) {
        this.keyChip(index, EnvKey.TEMP, '温度', key)
        this.keyChip(index, EnvKey.HUMIDITY, '湿度', key)
        this.keyChip(index, EnvKey.LIGHT, '光照', key)
      }
      .width('100%')

      Row({ space: 5 }) {
        this.opChip(index, CompareOp.GTE, '≥', op)
        this.opChip(index, CompareOp.GT, '>', op)
        this.opChip(index, CompareOp.LTE, '≤', op)
        this.opChip(index, CompareOp.LT, '<', op)
      }
      .width('100%')

      Row() {
        Text(`${envLabel(key)}阈值`)
          .fontSize(10)
          .fontColor('#77837B')
        Blank()
        Text(`${value}${envUnit(key)}`)
          .fontSize(13)
          .fontWeight(FontWeight.Bold)
          .fontColor(PRIMARY)
      }
      .width('100%')
      Slider({
        value: value,
        min: this.conditionMin(key),
        max: this.conditionMax(key),
        step: this.conditionStep(key),
        style: SliderStyle.OutSet
      })
        .width('100%')
        .trackColor('#E5EBE5')
        .selectedColor(PRIMARY)
        .blockColor(PRIMARY)
        .onChange((next: number) => {
          this.setConditionValue(index, Math.round(next));
        })
    }
    .width('100%')
    .padding(14)
    .backgroundColor('#FFFFFF')
    .borderRadius(16)
  }

  @Builder
  keyChip(index: number, value: EnvKey, label: string, current: EnvKey) {
    Text(label)
      .fontSize(10)
      .fontColor(current === value ? '#FFFFFF' : '#66746B')
      .textAlign(TextAlign.Center)
      .layoutWeight(1)
      .height(34)
      .backgroundColor(current === value ? PRIMARY : '#F1F5F0')
      .borderRadius(11)
      .onClick(() => {
        this.setConditionKey(index, value);
      })
  }

  @Builder
  opChip(index: number, value: CompareOp, label: string, current: CompareOp) {
    Text(label)
      .fontSize(12)
      .fontWeight(FontWeight.Medium)
      .fontColor(current === value ? '#FFFFFF' : '#66746B')
      .textAlign(TextAlign.Center)
      .layoutWeight(1)
      .height(34)
      .backgroundColor(current === value ? PRIMARY : '#F1F5F0')
      .borderRadius(11)
      .onClick(() => {
        this.setConditionOp(index, value);
      })
  }

  @Builder
  deviceChip(id: DeviceId, label: string) {
    Text(label)
      .fontSize(10)
      .fontColor(this.editDevice === id ? '#FFFFFF' : '#66746B')
      .textAlign(TextAlign.Center)
      .layoutWeight(1)
      .height(36)
      .backgroundColor(this.editDevice === id ? deviceColor(id) : '#F1F5F0')
      .borderRadius(11)
      .onClick(() => {
        this.setEditDevice(id);
      })
  }

  @Builder
  powerChip(on: boolean, label: string) {
    Text(label)
      .fontSize(10)
      .fontColor(this.editOn === on ? '#FFFFFF' : '#66746B')
      .textAlign(TextAlign.Center)
      .layoutWeight(1)
      .height(34)
      .backgroundColor(this.editOn === on ?
        (on ? '#2E7D68' : '#A96B58') : '#F1F5F0')
      .borderRadius(11)
      .onClick(() => {
        this.editOn = on;
      })
  }

  @Builder
  modeChip(mode: DeviceMode, label: string) {
    Text(label)
      .fontSize(10)
      .fontColor(this.editMode === mode ? '#FFFFFF' : '#66746B')
      .textAlign(TextAlign.Center)
      .layoutWeight(1)
      .height(34)
      .backgroundColor(this.editMode === mode ? PRIMARY : '#F1F5F0')
      .borderRadius(11)
      .onClick(() => {
        this.editMode = mode;
      })
  }
}

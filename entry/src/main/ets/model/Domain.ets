export enum DeviceId {
  AC = 'ac',
  LIGHT = 'light',
  FAN = 'fan',
  HUMIDIFIER = 'humidifier'
}

export enum EnvKey {
  TEMP = 'temp',
  HUMIDITY = 'humidity',
  LIGHT = 'light'
}

export enum CompareOp {
  GTE = 'gte',
  GT = 'gt',
  LTE = 'lte',
  LT = 'lt'
}

export enum DeviceMode {
  COOL = 'cool',
  DEHUMIDIFY = 'dehumidify',
  HEAT = 'heat'
}

export interface Environment {
  temp: number;
  humidity: number;
  light: number;
}

export interface RuleCondition {
  key: EnvKey;
  op: CompareOp;
  value: number;
}

export interface DeviceAction {
  deviceId: DeviceId;
  on: boolean;
  mode: DeviceMode;
  value: number;
}

export interface AutomationRule {
  id: string;
  name: string;
  enabled: boolean;
  priority: number;
  conditions: RuleCondition[];
  action: DeviceAction;
}

export interface DeviceState {
  id: DeviceId;
  name: string;
  on: boolean;
  mode: DeviceMode;
  level: number;
  target: number;
}

export interface DeviceChange {
  ruleId: string;
  ruleName: string;
  priority: number;
  deviceId: DeviceId;
  before: DeviceState;
  after: DeviceState;
  accepted: boolean;
  conflict: boolean;
  reason: string;
}

export interface EngineResult {
  ok: boolean;
  errors: string[];
  devices: DeviceState[];
  changes: DeviceChange[];
  matchedRuleIds: string[];
  conflictCount: number;
  appliedCount: number;
  skippedCount: number;
}

export interface RunRecord {
  id: string;
  timestamp: number;
  scenarioName: string;
  env: Environment;
  result: EngineResult;
}

export interface Scenario {
  id: string;
  name: string;
  caption: string;
  env: Environment;
}

export function cloneEnvironment(env: Environment): Environment {
  return { temp: env.temp, humidity: env.humidity, light: env.light };
}

export function cloneDevice(device: DeviceState): DeviceState {
  return {
    id: device.id,
    name: device.name,
    on: device.on,
    mode: device.mode,
    level: device.level,
    target: device.target
  };
}

export function cloneDevices(devices: DeviceState[]): DeviceState[] {
  const result: DeviceState[] = [];
  for (let i = 0; i < devices.length; i++) {
    result.push(cloneDevice(devices[i]));
  }
  return result;
}

export function clamp(value: number, min: number, max: number): number {
  if (value < min) {
    return min;
  }
  if (value > max) {
    return max;
  }
  return value;
}

export function deviceLabel(id: DeviceId): string {
  switch (id) {
    case DeviceId.AC:
      return '空调';
    case DeviceId.LIGHT:
      return '照明';
    case DeviceId.FAN:
      return '风扇';
    case DeviceId.HUMIDIFIER:
      return '加湿器';
    default:
      return '设备';
  }
}

export function deviceBadge(id: DeviceId): string {
  switch (id) {
    case DeviceId.AC:
      return '空';
    case DeviceId.LIGHT:
      return '灯';
    case DeviceId.FAN:
      return '风';
    case DeviceId.HUMIDIFIER:
      return '湿';
    default:
      return '设';
  }
}

export function deviceColor(id: DeviceId): string {
  switch (id) {
    case DeviceId.AC:
      return '#5D8CE5';
    case DeviceId.LIGHT:
      return '#D99A37';
    case DeviceId.FAN:
      return '#3B9C92';
    case DeviceId.HUMIDIFIER:
      return '#7B80D8';
    default:
      return '#77827C';
  }
}

export function deviceTint(id: DeviceId): string {
  switch (id) {
    case DeviceId.AC:
      return '#EEF4FF';
    case DeviceId.LIGHT:
      return '#FFF6E6';
    case DeviceId.FAN:
      return '#ECF8F5';
    case DeviceId.HUMIDIFIER:
      return '#F0F0FF';
    default:
      return '#F1F4F1';
  }
}

export function modeLabel(mode: DeviceMode): string {
  switch (mode) {
    case DeviceMode.COOL:
      return '制冷';
    case DeviceMode.DEHUMIDIFY:
      return '除湿';
    case DeviceMode.HEAT:
      return '制热';
    default:
      return '自动';
  }
}

export function deviceSummary(device: DeviceState): string {
  if (!device.on) {
    return '已关闭';
  }
  switch (device.id) {
    case DeviceId.AC:
      return `${modeLabel(device.mode)} ${device.target}°C`;
    case DeviceId.LIGHT:
      return `亮度 ${device.level}%`;
    case DeviceId.FAN:
      return `${fanSpeedLabel(device.level)}`;
    case DeviceId.HUMIDIFIER:
      return `雾量 ${device.level} 档`;
    default:
      return '运行中';
  }
}

export function fanSpeedLabel(level: number): string {
  if (level >= 3) {
    return '高速';
  }
  if (level === 2) {
    return '中速';
  }
  return '低速';
}

export function envLabel(key: EnvKey): string {
  switch (key) {
    case EnvKey.TEMP:
      return '温度';
    case EnvKey.HUMIDITY:
      return '湿度';
    case EnvKey.LIGHT:
      return '光照';
    default:
      return '环境';
  }
}

export function envUnit(key: EnvKey): string {
  switch (key) {
    case EnvKey.TEMP:
      return '°C';
    case EnvKey.HUMIDITY:
      return '%';
    case EnvKey.LIGHT:
      return 'lx';
    default:
      return '';
  }
}

export function compareSymbol(op: CompareOp): string {
  switch (op) {
    case CompareOp.GTE:
      return '≥';
    case CompareOp.GT:
      return '>';
    case CompareOp.LTE:
      return '≤';
    case CompareOp.LT:
      return '<';
    default:
      return '=';
  }
}

export function conditionText(condition: RuleCondition): string {
  return `${envLabel(condition.key)} ${compareSymbol(condition.op)} ${condition.value}${envUnit(condition.key)}`;
}

export function actionText(action: DeviceAction): string {
  const name = deviceLabel(action.deviceId);
  if (!action.on) {
    return `${name} · 关闭`;
  }
  switch (action.deviceId) {
    case DeviceId.AC:
      return `${name} · ${modeLabel(action.mode)} ${action.value}°C`;
    case DeviceId.LIGHT:
      return `${name} · 亮度 ${action.value}%`;
    case DeviceId.FAN:
      return `${name} · ${fanSpeedLabel(action.value)}`;
    case DeviceId.HUMIDIFIER:
      return `${name} · ${action.value} 档`;
    default:
      return `${name} · 开启`;
  }
}

export function environmentSummary(env: Environment): string {
  return `${env.temp}°C · ${env.humidity}% · ${env.light} lx`;
}

export function environmentShort(env: Environment): string {
  return `${env.temp}° / ${env.humidity}% / ${env.light}lx`;
}

export function validateEnvironment(env: Environment): string[] {
  const errors: string[] = [];
  if (!Number.isFinite(env.temp) || env.temp < -10 || env.temp > 50) {
    errors.push('温度超出 -10～50°C 的模拟范围');
  }
  if (!Number.isFinite(env.humidity) || env.humidity < 0 || env.humidity > 100) {
    errors.push('湿度超出 0～100% 的模拟范围');
  }
  if (!Number.isFinite(env.light) || env.light < 0 || env.light > 2000) {
    errors.push('光照超出 0～2000 lx 的模拟范围');
  }
  return errors;
}

export function formatTime(timestamp: number): string {
  const date = new Date(timestamp);
  return `${pad2(date.getHours())}:${pad2(date.getMinutes())}:${pad2(date.getSeconds())}`;
}

export function formatDate(timestamp: number): string {
  const date = new Date(timestamp);
  return `${date.getMonth() + 1}月${date.getDate()}日 ${formatTime(timestamp)}`;
}

export function pad2(value: number): string {
  return value < 10 ? `0${value}` : `${value}`;
}

export function sameDeviceState(left: DeviceState, right: DeviceState): boolean {
  return left.on === right.on && left.mode === right.mode &&
    left.level === right.level && left.target === right.target;
}

export function isDeviceIdValue(value: string): boolean {
  return value === DeviceId.AC || value === DeviceId.LIGHT ||
    value === DeviceId.FAN || value === DeviceId.HUMIDIFIER;
}

export function isEnvKeyValue(value: string): boolean {
  return value === EnvKey.TEMP || value === EnvKey.HUMIDITY ||
    value === EnvKey.LIGHT;
}

export function isCompareOpValue(value: string): boolean {
  return value === CompareOp.GTE || value === CompareOp.GT ||
    value === CompareOp.LTE || value === CompareOp.LT;
}

export function isDeviceModeValue(value: string): boolean {
  return value === DeviceMode.COOL || value === DeviceMode.DEHUMIDIFY ||
    value === DeviceMode.HEAT;
}

import {
  AutomationRule,
  CompareOp,
  DeviceAction,
  DeviceId,
  DeviceMode,
  DeviceState,
  EnvKey,
  Environment,
  RuleCondition,
  Scenario,
  deviceLabel
} from '../model/Domain';

function rule(id: string, name: string, priority: number,
  conditions: RuleCondition[], action: DeviceAction): AutomationRule {
  return {
    id: id,
    name: name,
    enabled: true,
    priority: priority,
    conditions: conditions,
    action: action
  };
}

function condition(key: EnvKey, op: CompareOp, value: number): RuleCondition {
  return { key: key, op: op, value: value };
}

export function defaultRules(): AutomationRule[] {
  const rules: AutomationRule[] = [];
  rules.push(rule('R01', '高温高湿 · 制冷', 80,
    [condition(EnvKey.TEMP, CompareOp.GTE, 29),
      condition(EnvKey.HUMIDITY, CompareOp.GTE, 70)],
    { deviceId: DeviceId.AC, on: true, mode: DeviceMode.COOL, value: 24 }));
  rules.push(rule('R02', '回南天 · 除湿', 60,
    [condition(EnvKey.HUMIDITY, CompareOp.GTE, 80)],
    { deviceId: DeviceId.AC, on: true, mode: DeviceMode.DEHUMIDIFY, value: 26 }));
  rules.push(rule('R03', '暗光 · 补光', 50,
    [condition(EnvKey.LIGHT, CompareOp.LT, 300)],
    { deviceId: DeviceId.LIGHT, on: true, mode: DeviceMode.COOL, value: 80 }));
  rules.push(rule('R04', '闷热 · 通风', 40,
    [condition(EnvKey.TEMP, CompareOp.GTE, 27),
      condition(EnvKey.HUMIDITY, CompareOp.GTE, 60)],
    { deviceId: DeviceId.FAN, on: true, mode: DeviceMode.COOL, value: 2 }));
  rules.push(rule('R05', '干燥 · 加湿', 45,
    [condition(EnvKey.HUMIDITY, CompareOp.LT, 45)],
    { deviceId: DeviceId.HUMIDIFIER, on: true, mode: DeviceMode.COOL, value: 2 }));
  rules.push(rule('R06', '温度回落 · 关空调', 85,
    [condition(EnvKey.TEMP, CompareOp.LTE, 25)],
    { deviceId: DeviceId.AC, on: false, mode: DeviceMode.COOL, value: 24 }));
  rules.push(rule('R07', '光照充足 · 关灯', 55,
    [condition(EnvKey.LIGHT, CompareOp.GTE, 600)],
    { deviceId: DeviceId.LIGHT, on: false, mode: DeviceMode.COOL, value: 80 }));
  rules.push(rule('R08', '湿度回升 · 关加湿', 56,
    [condition(EnvKey.HUMIDITY, CompareOp.GTE, 55)],
    { deviceId: DeviceId.HUMIDIFIER, on: false, mode: DeviceMode.COOL, value: 2 }));
  rules.push(rule('R09', '环境舒适 · 关风扇', 42,
    [condition(EnvKey.TEMP, CompareOp.LT, 25),
      condition(EnvKey.HUMIDITY, CompareOp.LT, 60)],
    { deviceId: DeviceId.FAN, on: false, mode: DeviceMode.COOL, value: 2 }));
  return rules;
}

export function defaultDevices(): DeviceState[] {
  return [
    {
      id: DeviceId.AC,
      name: deviceLabel(DeviceId.AC),
      on: false,
      mode: DeviceMode.COOL,
      level: 0,
      target: 24
    },
    {
      id: DeviceId.LIGHT,
      name: deviceLabel(DeviceId.LIGHT),
      on: false,
      mode: DeviceMode.COOL,
      level: 50,
      target: 24
    },
    {
      id: DeviceId.FAN,
      name: deviceLabel(DeviceId.FAN),
      on: false,
      mode: DeviceMode.COOL,
      level: 1,
      target: 24
    },
    {
      id: DeviceId.HUMIDIFIER,
      name: deviceLabel(DeviceId.HUMIDIFIER),
      on: false,
      mode: DeviceMode.COOL,
      level: 1,
      target: 24
    }
  ];
}

export function defaultEnvironment(): Environment {
  return { temp: 31, humidity: 82, light: 180 };
}

export function defaultScenarios(): Scenario[] {
  return [
    {
      id: 'summer_night',
      name: '夏夜闷热',
      caption: '高湿高温，检验空调冲突',
      env: { temp: 31, humidity: 82, light: 180 }
    },
    {
      id: 'rainy_noon',
      name: '梅雨午后',
      caption: '高湿弱光，除湿与补光',
      env: { temp: 26, humidity: 88, light: 620 }
    },
    {
      id: 'winter_dry',
      name: '冬夜干燥',
      caption: '低温干燥，加湿并补光',
      env: { temp: 18, humidity: 32, light: 120 }
    }
  ];
}

export function scenarioNameById(id: string): string {
  if (id === 'summer_night') {
    return '夏夜闷热';
  }
  if (id === 'rainy_noon') {
    return '梅雨午后';
  }
  if (id === 'winter_dry') {
    return '冬夜干燥';
  }
  return '手动环境';
}

import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import {
  AutomationRule,
  DeviceAction,
  DeviceId,
  DeviceState,
  Environment,
  RuleCondition,
  clamp,
  cloneEnvironment,
  deviceLabel,
  isCompareOpValue,
  isDeviceIdValue,
  isDeviceModeValue,
  isEnvKeyValue,
  validateEnvironment
} from '../model/Domain';
import { defaultDevices, defaultEnvironment, defaultRules } from './Defaults';

const RULES_KEY: string = 'rules_v1';
const DEVICES_KEY: string = 'devices_v1';
const ENV_KEY: string = 'env_v1';
const SCENARIO_KEY: string = 'scenario_v1';

export async function openSettingsStore(context: common.Context): Promise<preferences.Preferences> {
  return await preferences.getPreferences(context, { name: 'linklab_settings' });
}

function validCondition(condition: RuleCondition): boolean {
  if (condition === undefined || condition === null) {
    return false;
  }
  return typeof condition.key === 'string' && isEnvKeyValue(condition.key) &&
    typeof condition.op === 'string' && isCompareOpValue(condition.op) &&
    typeof condition.value === 'number' && Number.isFinite(condition.value);
}

function validAction(action: DeviceAction): boolean {
  if (action === undefined || action === null) {
    return false;
  }
  return typeof action.deviceId === 'string' && isDeviceIdValue(action.deviceId) &&
    typeof action.on === 'boolean' &&
    typeof action.mode === 'string' && isDeviceModeValue(action.mode) &&
    typeof action.value === 'number' && Number.isFinite(action.value);
}

function validRule(rule: AutomationRule): boolean {
  if (rule === undefined || rule === null) {
    return false;
  }
  if (typeof rule.id !== 'string' || rule.id.length === 0 ||
    typeof rule.name !== 'string' || rule.name.length === 0 ||
    typeof rule.enabled !== 'boolean' ||
    typeof rule.priority !== 'number' || !Number.isFinite(rule.priority)) {
    return false;
  }
  if (!Array.isArray(rule.conditions) || rule.conditions.length === 0 ||
    rule.conditions.length > 2) {
    return false;
  }
  for (let i = 0; i < rule.conditions.length; i++) {
    if (!validCondition(rule.conditions[i])) {
      return false;
    }
  }
  return validAction(rule.action);
}

function normalizedRule(rule: AutomationRule): AutomationRule {
  const conditions: RuleCondition[] = [];
  for (let i = 0; i < rule.conditions.length; i++) {
    const item = rule.conditions[i];
    conditions.push({ key: item.key, op: item.op, value: item.value });
  }
  return {
    id: rule.id,
    name: rule.name,
    enabled: rule.enabled,
    priority: clamp(Math.round(rule.priority), 1, 100),
    conditions: conditions,
    action: {
      deviceId: rule.action.deviceId,
      on: rule.action.on,
      mode: rule.action.mode,
      value: rule.action.value
    }
  };
}

export async function loadRules(store: preferences.Preferences): Promise<AutomationRule[]> {
  const raw = await store.get(RULES_KEY, '') as string;
  if (raw === '') {
    return defaultRules();
  }
  try {
    const parsed = JSON.parse(raw) as AutomationRule[];
    if (!Array.isArray(parsed)) {
      console.warn('[LinkLab] rules are not an array, use defaults');
      return defaultRules();
    }
    if (parsed.length === 0) {
      return [];
    }
    const result: AutomationRule[] = [];
    for (let i = 0; i < parsed.length; i++) {
      if (validRule(parsed[i])) {
        result.push(normalizedRule(parsed[i]));
      }
    }
    if (result.length === 0) {
      console.warn('[LinkLab] no valid rules found, use defaults');
      return defaultRules();
    }
    return result;
  } catch (error) {
    console.warn('[LinkLab] failed to parse rules, use defaults');
    return defaultRules();
  }
}

function validDevice(device: DeviceState): boolean {
  if (device === undefined || device === null) {
    return false;
  }
  return typeof device.id === 'string' && isDeviceIdValue(device.id) &&
    typeof device.on === 'boolean' &&
    typeof device.mode === 'string' && isDeviceModeValue(device.mode) &&
    typeof device.level === 'number' && Number.isFinite(device.level) &&
    typeof device.target === 'number' && Number.isFinite(device.target);
}

export async function loadDevices(store: preferences.Preferences): Promise<DeviceState[]> {
  const result = defaultDevices();
  const raw = await store.get(DEVICES_KEY, '') as string;
  if (raw === '') {
    return result;
  }
  try {
    const parsed = JSON.parse(raw) as DeviceState[];
    if (!Array.isArray(parsed)) {
      return result;
    }
    for (let i = 0; i < parsed.length; i++) {
      const item = parsed[i];
      if (!validDevice(item)) {
        continue;
      }
      for (let j = 0; j < result.length; j++) {
        if (result[j].id !== item.id) {
          continue;
        }
        result[j].on = item.on;
        result[j].mode = item.mode;
        if (item.id === DeviceId.LIGHT) {
          result[j].level = clamp(Math.round(item.level), 10, 100);
        } else if (item.id === DeviceId.FAN ||
          item.id === DeviceId.HUMIDIFIER) {
          result[j].level = clamp(Math.round(item.level), 1, 3);
        } else {
          result[j].level = clamp(Math.round(item.level), 0, 100);
        }
        result[j].target = clamp(Math.round(item.target), 18, 30);
        result[j].name = deviceLabel(item.id);
        break;
      }
    }
    return result;
  } catch (error) {
    console.warn('[LinkLab] failed to parse devices, use defaults');
    return defaultDevices();
  }
}

export async function loadEnvironment(store: preferences.Preferences): Promise<Environment> {
  const raw = await store.get(ENV_KEY, '') as string;
  if (raw === '') {
    return defaultEnvironment();
  }
  try {
    const env = JSON.parse(raw) as Environment;
    if (env === undefined || env === null ||
      typeof env.temp !== 'number' || typeof env.humidity !== 'number' ||
      typeof env.light !== 'number') {
      return defaultEnvironment();
    }
    if (validateEnvironment(env).length > 0) {
      return defaultEnvironment();
    }
    return cloneEnvironment(env);
  } catch (error) {
    console.warn('[LinkLab] failed to parse environment, use defaults');
    return defaultEnvironment();
  }
}

export async function loadScenario(store: preferences.Preferences): Promise<string> {
  const exists = await store.has(SCENARIO_KEY);
  if (!exists) {
    return 'summer_night';
  }
  const raw = await store.get(SCENARIO_KEY, '') as string;
  if (raw === 'summer_night' || raw === 'rainy_noon' ||
    raw === 'winter_dry' || raw === '') {
    return raw;
  }
  return '';
}

async function putJson(store: preferences.Preferences, key: string,
  value: string): Promise<void> {
  await store.put(key, value);
  await store.flush();
}

export async function saveRules(store: preferences.Preferences,
  rules: AutomationRule[]): Promise<void> {
  await putJson(store, RULES_KEY, JSON.stringify(rules));
}

export async function saveDevices(store: preferences.Preferences,
  devices: DeviceState[]): Promise<void> {
  await putJson(store, DEVICES_KEY, JSON.stringify(devices));
}

export async function saveEnvironment(store: preferences.Preferences,
  env: Environment): Promise<void> {
  await putJson(store, ENV_KEY, JSON.stringify(env));
}

export async function saveScenario(store: preferences.Preferences,
  scenarioId: string): Promise<void> {
  await putJson(store, SCENARIO_KEY, scenarioId);
}

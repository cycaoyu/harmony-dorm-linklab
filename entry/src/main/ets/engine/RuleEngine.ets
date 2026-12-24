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
  clamp,
  cloneDevices,
  cloneDevice,
  deviceLabel,
  sameDeviceState,
  validateEnvironment
} from '../model/Domain';

function compare(value: number, op: CompareOp, threshold: number): boolean {
  switch (op) {
    case CompareOp.GTE:
      return value >= threshold;
    case CompareOp.GT:
      return value > threshold;
    case CompareOp.LTE:
      return value <= threshold;
    case CompareOp.LT:
      return value < threshold;
    default:
      return false;
  }
}

function conditionMatched(condition: RuleCondition, env: Environment): boolean {
  let actual: number = 0;
  switch (condition.key) {
    case EnvKey.TEMP:
      actual = env.temp;
      break;
    case EnvKey.HUMIDITY:
      actual = env.humidity;
      break;
    case EnvKey.LIGHT:
      actual = env.light;
      break;
    default:
      actual = 0;
      break;
  }
  return compare(actual, condition.op, condition.value);
}

export function ruleMatches(rule: AutomationRule, env: Environment): boolean {
  if (rule.conditions.length === 0) {
    return false;
  }
  for (let i = 0; i < rule.conditions.length; i++) {
    if (!conditionMatched(rule.conditions[i], env)) {
      return false;
    }
  }
  return true;
}

function applyAction(device: DeviceState, action: DeviceAction): DeviceState {
  const next = cloneDevice(device);
  next.on = action.on;
  if (!action.on) {
    return next;
  }
  if (action.deviceId === DeviceId.AC) {
    next.mode = action.mode;
    next.target = clamp(Math.round(action.value), 18, 30);
    return next;
  }
  if (action.deviceId === DeviceId.LIGHT) {
    next.level = clamp(Math.round(action.value), 10, 100);
    return next;
  }
  next.level = clamp(Math.round(action.value), 1, 3);
  return next;
}

function findDevice(devices: DeviceState[], id: DeviceId): number {
  for (let i = 0; i < devices.length; i++) {
    if (devices[i].id === id) {
      return i;
    }
  }
  return -1;
}

function emptyResult(devices: DeviceState[], errors: string[]): EngineResult {
  return {
    ok: false,
    errors: errors,
    devices: cloneDevices(devices),
    changes: [],
    matchedRuleIds: [],
    conflictCount: 0,
    appliedCount: 0,
    skippedCount: 0
  };
}

export function evaluateRules(rules: AutomationRule[], env: Environment,
  devices: DeviceState[]): EngineResult {
  const errors: string[] = validateEnvironment(env);
  if (errors.length > 0) {
    return emptyResult(devices, errors);
  }

  const matched: AutomationRule[] = [];
  for (let i = 0; i < rules.length; i++) {
    if (rules[i].enabled && ruleMatches(rules[i], env)) {
      matched.push(rules[i]);
    }
  }

  matched.sort((left: AutomationRule, right: AutomationRule): number => {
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

  const working = cloneDevices(devices);
  const changes: DeviceChange[] = [];
  const matchedRuleIds: string[] = [];
  const claimedIds: DeviceId[] = [];
  const claimedNames: string[] = [];
  const claimedPriorities: number[] = [];
  let appliedCount: number = 0;
  let skippedCount: number = 0;
  let conflictCount: number = 0;

  for (let i = 0; i < matched.length; i++) {
    const rule = matched[i];
    matchedRuleIds.push(rule.id);
    const index = findDevice(working, rule.action.deviceId);
    if (index < 0) {
      skippedCount += 1;
      changes.push({
        ruleId: rule.id,
        ruleName: rule.name,
        priority: rule.priority,
        deviceId: rule.action.deviceId,
        before: cloneDevice(working[0]),
        after: cloneDevice(working[0]),
        accepted: false,
        conflict: false,
        reason: `未找到设备 ${deviceLabel(rule.action.deviceId)}，已跳过`
      });
      continue;
    }

    const before = cloneDevice(working[index]);
    const next = applyAction(before, rule.action);
    let claimedIndex = -1;
    for (let j = 0; j < claimedIds.length; j++) {
      if (claimedIds[j] === rule.action.deviceId) {
        claimedIndex = j;
        break;
      }
    }

    if (claimedIndex >= 0) {
      const conflict = !sameDeviceState(before, next);
      if (conflict) {
        conflictCount += 1;
      }
      skippedCount += 1;
      changes.push({
        ruleId: rule.id,
        ruleName: rule.name,
        priority: rule.priority,
        deviceId: rule.action.deviceId,
        before: before,
        after: before,
        accepted: false,
        conflict: conflict,
        reason: conflict
          ? `与 ${claimedNames[claimedIndex]}（P${claimedPriorities[claimedIndex]}）冲突，按优先级跳过`
          : `设备已由 ${claimedNames[claimedIndex]}（P${claimedPriorities[claimedIndex]}）控制，无需重复执行`
      });
      continue;
    }

    working[index] = next;
    claimedIds.push(rule.action.deviceId);
    claimedNames.push(rule.id + ' ' + rule.name);
    claimedPriorities.push(rule.priority);
    appliedCount += 1;
    changes.push({
      ruleId: rule.id,
      ruleName: rule.name,
      priority: rule.priority,
      deviceId: rule.action.deviceId,
      before: before,
      after: cloneDevice(next),
      accepted: true,
      conflict: false,
      reason: '执行'
    });
  }

  return {
    ok: true,
    errors: [],
    devices: working,
    changes: changes,
    matchedRuleIds: matchedRuleIds,
    conflictCount: conflictCount,
    appliedCount: appliedCount,
    skippedCount: skippedCount
  };
}

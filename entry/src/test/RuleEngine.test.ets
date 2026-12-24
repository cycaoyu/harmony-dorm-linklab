import { describe, expect, it } from '@ohos/hypium';
import {
  AutomationRule,
  CompareOp,
  DeviceId,
  DeviceMode,
  DeviceState,
  EnvKey,
  Environment,
  RuleCondition
} from '../main/ets/model/Domain';
import { defaultDevices, defaultRules } from '../main/ets/data/Defaults';
import { evaluateRules } from '../main/ets/engine/RuleEngine';

function env(temp: number, humidity: number, light: number): Environment {
  return { temp: temp, humidity: humidity, light: light };
}

function findDevice(devices: DeviceState[], id: DeviceId): DeviceState {
  for (let i = 0; i < devices.length; i++) {
    if (devices[i].id === id) {
      return devices[i];
    }
  }
  return defaultDevices()[0];
}

function customRule(id: string, priority: number, conditions: RuleCondition[],
  deviceId: DeviceId, mode: DeviceMode, value: number): AutomationRule {
  return {
    id: id,
    name: `测试规则 ${id}`,
    enabled: true,
    priority: priority,
    conditions: conditions,
    action: {
      deviceId: deviceId,
      on: true,
      mode: mode,
      value: value
    }
  };
}

export function ruleEngineNormalTests(): void {
  describe('RuleEngineNormal', () => {
    it('summer_night_executes_in_priority_order_and_resolves_conflict', 0, () => {
      const result = evaluateRules(defaultRules(), env(31, 82, 180), defaultDevices());
      expect(result.ok).assertTrue();
      expect(result.matchedRuleIds.join('>')).assertEqual('R01>R02>R08>R03>R04');
      expect(result.appliedCount).assertEqual(4);
      expect(result.skippedCount).assertEqual(1);
      expect(result.conflictCount).assertEqual(1);

      const ac = findDevice(result.devices, DeviceId.AC);
      const light = findDevice(result.devices, DeviceId.LIGHT);
      const fan = findDevice(result.devices, DeviceId.FAN);
      const humidifier = findDevice(result.devices, DeviceId.HUMIDIFIER);
      expect(ac.on).assertTrue();
      expect(ac.mode).assertEqual(DeviceMode.COOL);
      expect(ac.target).assertEqual(24);
      expect(light.on).assertTrue();
      expect(light.level).assertEqual(80);
      expect(fan.on).assertTrue();
      expect(fan.level).assertEqual(2);
      expect(humidifier.on).assertFalse();

      expect(result.changes[1].ruleId).assertEqual('R02');
      expect(result.changes[1].accepted).assertFalse();
      expect(result.changes[1].conflict).assertTrue();
    });

    it('winter_dry_turns_on_light_and_humidifier', 0, () => {
      const result = evaluateRules(defaultRules(), env(18, 32, 120), defaultDevices());
      expect(result.ok).assertTrue();
      const light = findDevice(result.devices, DeviceId.LIGHT);
      const humidifier = findDevice(result.devices, DeviceId.HUMIDIFIER);
      const fan = findDevice(result.devices, DeviceId.FAN);
      expect(light.on).assertTrue();
      expect(light.level).assertEqual(80);
      expect(humidifier.on).assertTrue();
      expect(humidifier.level).assertEqual(2);
      expect(fan.on).assertFalse();
      expect(result.matchedRuleIds.join('>')).assertEqual('R06>R03>R05>R09');
    });

    it('disabled_rule_is_not_evaluated', 0, () => {
      const rules = defaultRules();
      for (let i = 0; i < rules.length; i++) {
        if (rules[i].id === 'R01') {
          rules[i].enabled = false;
        }
      }
      const result = evaluateRules(rules, env(31, 82, 180), defaultDevices());
      expect(result.ok).assertTrue();
      expect(result.matchedRuleIds.indexOf('R01')).assertEqual(-1);
      const ac = findDevice(result.devices, DeviceId.AC);
      expect(ac.on).assertTrue();
      expect(ac.mode).assertEqual(DeviceMode.DEHUMIDIFY);
      expect(result.conflictCount).assertEqual(0);
    });

    it('switching_priority_changes_which_ac_action_wins', 0, () => {
      const rules = defaultRules();
      for (let i = 0; i < rules.length; i++) {
        if (rules[i].id === 'R02') {
          rules[i].priority = 93;
        }
      }
      const result = evaluateRules(rules, env(31, 82, 180), defaultDevices());
      expect(result.conflictCount).assertEqual(1);
      expect(result.changes[0].ruleId).assertEqual('R02');
      expect(result.changes[0].accepted).assertTrue();
      expect(result.changes[1].ruleId).assertEqual('R01');
      expect(result.changes[1].conflict).assertTrue();
      const ac = findDevice(result.devices, DeviceId.AC);
      expect(ac.mode).assertEqual(DeviceMode.DEHUMIDIFY);
    });
  });
}

export function ruleEngineBoundaryTests(): void {
  describe('RuleEngineBoundary', () => {
    it('temperature_29_and_humidity_70_trigger_R01_exactly', 0, () => {
      const result = evaluateRules(defaultRules(), env(29, 70, 300), defaultDevices());
      expect(result.matchedRuleIds.indexOf('R01') >= 0).assertTrue();
      expect(result.matchedRuleIds.indexOf('R03')).assertEqual(-1);
      expect(result.matchedRuleIds.indexOf('R07')).assertEqual(-1);
      const ac = findDevice(result.devices, DeviceId.AC);
      expect(ac.on).assertTrue();
      expect(ac.mode).assertEqual(DeviceMode.COOL);
    });

    it('light_300_and_600_are_boundaries_for_light_rules', 0, () => {
      const at300 = evaluateRules(defaultRules(), env(24, 50, 300), defaultDevices());
      expect(at300.matchedRuleIds.indexOf('R03')).assertEqual(-1);
      expect(at300.matchedRuleIds.indexOf('R07')).assertEqual(-1);
      const at600 = evaluateRules(defaultRules(), env(24, 50, 600), defaultDevices());
      expect(at600.matchedRuleIds.indexOf('R03')).assertEqual(-1);
      expect(at600.matchedRuleIds.indexOf('R07') >= 0).assertTrue();
    });

    it('humidity_45_and_55_boundaries_use_hysteresis', 0, () => {
      const dry = evaluateRules(defaultRules(), env(26, 44, 500), defaultDevices());
      expect(dry.matchedRuleIds.indexOf('R05') >= 0).assertTrue();
      const normal = evaluateRules(defaultRules(), env(26, 45, 500), defaultDevices());
      expect(normal.matchedRuleIds.indexOf('R05')).assertEqual(-1);
      const rising = evaluateRules(defaultRules(), env(26, 55, 500), defaultDevices());
      expect(rising.matchedRuleIds.indexOf('R08') >= 0).assertTrue();
    });

    it('two_condition_rule_requires_both_conditions', 0, () => {
      const onlyTemp = evaluateRules(defaultRules(), env(30, 50, 500), defaultDevices());
      expect(onlyTemp.matchedRuleIds.length).assertEqual(0);
      const both = evaluateRules(defaultRules(), env(30, 70, 500), defaultDevices());
      expect(both.matchedRuleIds.indexOf('R01') >= 0).assertTrue();
      expect(both.matchedRuleIds.indexOf('R04') >= 0).assertTrue();
    });

    it('same_priority_uses_rule_id_as_tie_breaker', 0, () => {
      const condition: RuleCondition = {
        key: EnvKey.TEMP,
        op: CompareOp.GTE,
        value: 20
      };
      const rules: AutomationRule[] = [
        customRule('R_ZZ', 50, [condition], DeviceId.LIGHT, DeviceMode.COOL, 70),
        customRule('R_AA', 50, [condition], DeviceId.LIGHT, DeviceMode.COOL, 30)
      ];
      const result = evaluateRules(rules, env(26, 50, 500), defaultDevices());
      expect(result.matchedRuleIds.join('>')).assertEqual('R_AA>R_ZZ');
      expect(result.changes[0].accepted).assertTrue();
      const light = findDevice(result.devices, DeviceId.LIGHT);
      expect(light.on).assertTrue();
      expect(light.level).assertEqual(30);
      expect(result.changes[1].conflict).assertTrue();
    });
  });
}

export function ruleEngineExceptionTests(): void {
  describe('RuleEngineException', () => {
    it('invalid_environment_returns_errors_and_does_not_change_devices', 0, () => {
      const result = evaluateRules(defaultRules(), env(60, 120, -5), defaultDevices());
      expect(result.ok).assertFalse();
      expect(result.errors.length).assertEqual(3);
      expect(result.changes.length).assertEqual(0);
      expect(result.devices[0].on).assertFalse();
      expect(result.appliedCount).assertEqual(0);
    });

    it('rule_without_conditions_is_not_triggered', 0, () => {
      const broken: AutomationRule = {
        id: 'R_BROKEN',
        name: '空条件规则',
        enabled: true,
        priority: 50,
        conditions: [],
        action: {
          deviceId: DeviceId.LIGHT,
          on: true,
          mode: DeviceMode.COOL,
          value: 80
        }
      };
      const result = evaluateRules([broken], env(26, 50, 500), defaultDevices());
      expect(result.ok).assertTrue();
      expect(result.matchedRuleIds.length).assertEqual(0);
      expect(result.devices[1].on).assertFalse();
    });

    it('no_matching_rule_keeps_existing_device_state', 0, () => {
      const devices = defaultDevices();
      devices[0].on = true;
      devices[0].target = 23;
      const result = evaluateRules(defaultRules(), env(26, 50, 500), devices);
      expect(result.ok).assertTrue();
      expect(result.matchedRuleIds.length).assertEqual(0);
      expect(result.appliedCount).assertEqual(0);
      expect(result.devices[0].on).assertTrue();
      expect(result.devices[0].target).assertEqual(23);
    });
  });
}

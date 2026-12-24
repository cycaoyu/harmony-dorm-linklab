import {
  ruleEngineBoundaryTests,
  ruleEngineExceptionTests,
  ruleEngineNormalTests
} from './RuleEngine.test';

export default function testsuite(): void {
  ruleEngineNormalTests();
  ruleEngineBoundaryTests();
  ruleEngineExceptionTests();
}

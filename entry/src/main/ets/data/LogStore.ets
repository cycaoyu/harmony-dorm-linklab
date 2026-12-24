import { common } from '@kit.AbilityKit';
import { relationalStore } from '@kit.ArkData';
import { EngineResult, Environment, RunRecord } from '../model/Domain';

const DB_NAME: string = 'linklab.db';
const TABLE: string = 'run_logs';
const MAX_LOGS: number = 20;

async function openDb(context: common.Context): Promise<relationalStore.RdbStore> {
  const config: relationalStore.StoreConfig = {
    name: DB_NAME,
    securityLevel: relationalStore.SecurityLevel.S1
  };
  const db = await relationalStore.getRdbStore(context.getApplicationContext(), config);
  try {
    await db.executeSql(
      'CREATE TABLE IF NOT EXISTS run_logs (' +
        'id TEXT PRIMARY KEY NOT NULL, ' +
        'created_at INTEGER NOT NULL, ' +
        'scenario_name TEXT NOT NULL, ' +
        'env_json TEXT NOT NULL, ' +
        'result_json TEXT NOT NULL)'
    );
    return db;
  } catch (error) {
    await db.close();
    throw new Error((error as Error).message);
  }
}

export async function ensureLogDb(context: common.Context): Promise<void> {
  const db = await openDb(context);
  await db.close();
}

function validEnv(env: Environment): boolean {
  return env !== undefined && env !== null &&
    typeof env.temp === 'number' && typeof env.humidity === 'number' &&
    typeof env.light === 'number';
}

function validResult(result: EngineResult): boolean {
  return result !== undefined && result !== null &&
    typeof result.ok === 'boolean' && typeof result.appliedCount === 'number' &&
    typeof result.skippedCount === 'number' &&
    typeof result.conflictCount === 'number' &&
    Array.isArray(result.changes) && Array.isArray(result.devices);
}

function parseRow(id: string, timestamp: number, scenarioName: string,
  envJson: string, resultJson: string): RunRecord | undefined {
  try {
    const env = JSON.parse(envJson) as Environment;
    const result = JSON.parse(resultJson) as EngineResult;
    if (!validEnv(env) || !validResult(result)) {
      return undefined;
    }
    return {
      id: id,
      timestamp: timestamp,
      scenarioName: scenarioName,
      env: env,
      result: result
    };
  } catch (error) {
    console.warn('[LinkLab] skip a broken log row');
    return undefined;
  }
}

export async function loadRunLogs(context: common.Context): Promise<RunRecord[]> {
  const db = await openDb(context);
  const records: RunRecord[] = [];
  try {
    const rows = await db.querySql(
      'SELECT id, created_at, scenario_name, env_json, result_json ' +
        'FROM run_logs ORDER BY created_at DESC, id DESC LIMIT ' + MAX_LOGS
    );
    try {
      while (rows.goToNextRow()) {
        const record = parseRow(rows.getString(0), rows.getLong(1),
          rows.getString(2), rows.getString(3), rows.getString(4));
        if (record !== undefined) {
          records.push(record);
        }
      }
    } finally {
      rows.close();
    }
  } finally {
    await db.close();
  }
  return records;
}

export async function insertRunLog(context: common.Context,
  record: RunRecord): Promise<void> {
  const db = await openDb(context);
  try {
    const values: relationalStore.ValuesBucket = {
      id: record.id,
      created_at: record.timestamp,
      scenario_name: record.scenarioName,
      env_json: JSON.stringify(record.env),
      result_json: JSON.stringify(record.result)
    };
    await db.insert(TABLE, values);
    await db.executeSql(
      'DELETE FROM run_logs WHERE id NOT IN (' +
        'SELECT id FROM run_logs ORDER BY created_at DESC, id DESC LIMIT ' + MAX_LOGS +
        ')'
    );
  } finally {
    await db.close();
  }
}

export async function clearRunLogs(context: common.Context): Promise<void> {
  const db = await openDb(context);
  try {
    await db.executeSql('DELETE FROM run_logs');
  } finally {
    await db.close();
  }
}

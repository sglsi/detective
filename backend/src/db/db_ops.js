/**
 * 数据库导出 / 合并导入核心逻辑（备份脚本、定时任务、admin 接口共用）
 *
 * - 只操作 5 张业务表白名单（BUSINESS_TABLES），不含 db_backups 自身
 * - 全部走 pg 直连（PGDATABASE_URL || DATABASE_URL || SUPABASE_DB_URL，与 ensure_schema.js 一致）
 * - 备份内容含用户邮箱，禁止打印行内容；报告里只出现主键值与计数
 */

const crypto = require('crypto');
const fs = require('fs');
const os = require('os');
const path = require('path');
const { Client } = require('pg');

const BUSINESS_TABLES = ['profiles', 'game_saves', 'case_progress', 'legacy_password_hashes', 'health_check'];

// 导入顺序：被引用表在前（case_progress.user_id -> profiles.id）
const IMPORT_ORDER = ['profiles', 'game_saves', 'case_progress', 'legacy_password_hashes'];
// health_check 是平台表，当前连接角色对其无 INSERT/UPDATE/DELETE 权限 -> 只导出不导入
const READ_ONLY_TABLES = ['health_check'];

const BACKUP_TABLE = 'db_backups';
const KEEP_BACKUP_ROWS = 14;
const KEEP_BACKUP_FILES = 14;
// 默认本地兜底目录：可用 DB_BACKUP_OUT_DIR 覆盖（测试/特殊部署）；不可写时 writeBackupFile 回退 os.tmpdir()
const DEFAULT_OUT_DIR = process.env.DB_BACKUP_OUT_DIR || path.join(__dirname, '..', '..', 'data', 'backups');

class BackupError extends Error {
  constructor(message) {
    super(message);
    this.code = 'BAD_BACKUP';
  }
}

function dbUrl() {
  return process.env.PGDATABASE_URL || process.env.DATABASE_URL || process.env.SUPABASE_DB_URL || '';
}

function detectEnv() {
  const proj = String(process.env.COZE_PROJECT_ENV || '').toLowerCase();
  if (proj) {
    if (/prod/.test(proj)) return 'prod';
    if (/dev|test|stag/.test(proj)) return 'dev';
  }
  const srv = String(process.env.COZE_SERVER_ENV || '').toLowerCase();
  if (/prod/.test(srv)) return 'prod';
  return 'dev';
}

function md5Hex(text) {
  return crypto.createHash('md5').update(text).digest('hex');
}

function rowsMd5(rows) {
  return md5Hex(JSON.stringify(rows));
}

function assertTable(table) {
  if (!BUSINESS_TABLES.includes(table)) throw new Error(`非法表名: ${table}`);
}

async function connect() {
  const url = dbUrl();
  if (!url) throw new Error('缺少数据库连接串（PGDATABASE_URL / DATABASE_URL / SUPABASE_DB_URL）');
  const client = new Client({ connectionString: url, ssl: { rejectUnauthorized: false } });
  await client.connect();
  return client;
}

async function tableExists(client, table) {
  const r = await client.query(
    "SELECT 1 FROM information_schema.tables WHERE table_schema='public' AND table_name=$1 LIMIT 1",
    [table]
  );
  return r.rows.length > 0;
}

async function exportTables(client, tables = BUSINESS_TABLES) {
  const out = {};
  for (const table of tables) {
    assertTable(table);
    const r = await client.query(`SELECT coalesce(jsonb_agg(to_jsonb(x)), '[]'::jsonb) AS rows FROM public.${table} x`);
    out[table] = r.rows[0].rows;
  }
  return out;
}

async function countRows(client, tables) {
  const out = {};
  for (const table of tables) {
    assertTable(table);
    const r = await client.query(`SELECT count(*)::int AS n FROM public.${table}`);
    out[table] = r.rows[0].n;
  }
  return out;
}

function tsStamp(d = new Date()) {
  const p = (n) => String(n).padStart(2, '0');
  return `${d.getFullYear()}${p(d.getMonth() + 1)}${p(d.getDate())}_${p(d.getHours())}${p(d.getMinutes())}${p(d.getSeconds())}`;
}

// 本地兜底目录：仓库相对路径不可写时（prod 运行时 cwd=/opt/bytefaas，backend/data 不存在且建不出来）
// 回退到 os.tmpdir()；两处都不可写则由调用方容错跳过本地文件
function fallbackOutDir() {
  return path.join(os.tmpdir(), 'detective-db-backups');
}

function ensureOutDir(outDir) {
  try {
    fs.mkdirSync(outDir, { recursive: true });
    return outDir;
  } catch (e) {
    const fb = fallbackOutDir();
    if (outDir !== fb) {
      try {
        fs.mkdirSync(fb, { recursive: true });
        console.warn(`[db_ops] WARN 备份目录不可写（${outDir}: ${e.code || e.message}），本地文件改写到 ${fb}`);
        return fb;
      } catch {
        /* 回退目录也不可写 -> 抛出原错误，由调用方容错 */
      }
    }
    throw e;
  }
}

// 导出到本地 JSON 文件（含 .meta.json），写完回读自校验
async function writeBackupFile({ client, tables = BUSINESS_TABLES, outDir = DEFAULT_OUT_DIR, env = detectEnv(), prefix = '' } = {}) {
  outDir = ensureOutDir(outDir);
  const backupAt = new Date().toISOString();
  const data = await exportTables(client, tables);
  const counts = await countRows(client, tables);

  const name = prefix ? `db_${env}_${prefix}_${tsStamp()}.json` : `db_${env}_${tsStamp()}.json`;
  let file = path.join(outDir, name);
  let fileStamp = new Date();
  // 同一秒内连跑两次时避免覆盖同名文件：文件名时间戳顺延
  while (fs.existsSync(file)) {
    fileStamp = new Date(fileStamp.getTime() + 1000);
    const alt = prefix ? `db_${env}_${prefix}_${tsStamp(fileStamp)}.json` : `db_${env}_${tsStamp(fileStamp)}.json`;
    file = path.join(outDir, alt);
  }
  const metaFile = file.replace(/\.json$/, '.meta.json');
  const body = JSON.stringify({ backup_at: backupAt, env, tables: data });
  fs.writeFileSync(file, body);

  const tablesMeta = {};
  let totalRows = 0;
  let allMatch = true;
  for (const table of tables) {
    const rows = data[table].length;
    tablesMeta[table] = { rows, md5: rowsMd5(data[table]) };
    totalRows += rows;
    if (rows !== counts[table]) allMatch = false;
  }

  // 自校验：回读文件重新 parse，逐表行数与 count(*) 比对
  const parsed = JSON.parse(fs.readFileSync(file, 'utf8'));
  for (const table of tables) {
    const rows = Array.isArray(parsed.tables && parsed.tables[table]) ? parsed.tables[table].length : -1;
    if (rows !== counts[table] || rows !== tablesMeta[table].rows) allMatch = false;
  }

  const meta = {
    backup_at: backupAt,
    file: name,
    size: Buffer.byteLength(body),
    env,
    tables: tablesMeta,
    total_rows: totalRows,
    all_match: allMatch,
  };
  fs.writeFileSync(metaFile, JSON.stringify(meta, null, 2));

  return {
    file,
    meta_file: metaFile,
    out_dir: outDir,
    size: meta.size,
    env,
    backup_at: backupAt,
    tables: tablesMeta,
    total_rows: totalRows,
    all_match: allMatch,
  };
}

// 只清理本脚本命名模式 `db_<env>_<YYYYMMDD_HHMMSS>.json` 的旧文件，历史备份（db_dev_20261231.json / deploy_* / web_prototype_* 等）不动
function pruneOldFiles({ outDir = DEFAULT_OUT_DIR, env, keep = KEEP_BACKUP_FILES } = {}) {
  const re = new RegExp(`^db_${env}_\\d{8}_\\d{6}\\.json$`);
  const removed = [];
  let names = [];
  try {
    names = fs.readdirSync(outDir);
  } catch {
    return removed;
  }
  const matched = names.filter((n) => re.test(n)).sort();
  const excess = matched.slice(0, Math.max(0, matched.length - keep));
  for (const n of excess) {
    for (const target of [n, n.replace(/\.json$/, '.meta.json')]) {
      try {
        fs.unlinkSync(path.join(outDir, target));
        removed.push(target);
      } catch {
        /* 文件不存在忽略 */
      }
    }
  }
  return removed;
}

async function pruneBackupRows(client, keep = KEEP_BACKUP_ROWS) {
  await client.query(
    `DELETE FROM public.${BACKUP_TABLE} WHERE id NOT IN (
       SELECT id FROM public.${BACKUP_TABLE} ORDER BY created_at DESC, id DESC LIMIT $1
     )`,
    [keep]
  );
}

// 备份一次：导出 5 表 -> 写 db_backups 一行 -> 裁剪保留 14 行 -> 本地文件兜底
async function runBackup({ reason = 'scheduled', client = null, tables = BUSINESS_TABLES, outDir = DEFAULT_OUT_DIR, keepRows = KEEP_BACKUP_ROWS, writeLocal = true, filePrefix = '' } = {}) {
  const own = !client;
  const c = client || (await connect());
  try {
    const env = detectEnv();
    const backupAt = new Date().toISOString();
    const data = await exportTables(c, tables);
    const tablesMeta = {};
    let totalRows = 0;
    for (const table of tables) {
      tablesMeta[table] = { rows: data[table].length, md5: rowsMd5(data[table]) };
      totalRows += data[table].length;
    }
    const digest = md5Hex(JSON.stringify(tablesMeta));
    const meta = { backup_at: backupAt, env, total_rows: totalRows, tables: tablesMeta };

    const r = await c.query(
      `INSERT INTO public.${BACKUP_TABLE} (env, reason, total_rows, md5, meta, tables)
       VALUES ($1, $2, $3, $4, $5, $6) RETURNING id, created_at`,
      [env, reason, totalRows, digest, JSON.stringify(meta), JSON.stringify({ backup_at: backupAt, env, tables: data })]
    );
    await pruneBackupRows(c, keepRows);

    let localFile = null;
    if (writeLocal) {
      try {
        const local = await writeBackupFile({ client: c, tables, outDir, env, prefix: filePrefix });
        localFile = local.file;
        pruneOldFiles({ outDir: local.out_dir, env });
      } catch (e) {
        console.warn(`[db_ops] WARN 本地兜底文件写入失败（已跳过，db_backups 记录不受影响）: ${e.message}`);
      }
    }

    return {
      ok: true,
      backup_id: r.rows[0].id,
      created_at: r.rows[0].created_at,
      env,
      total_rows: totalRows,
      md5: digest,
      tables: tablesMeta,
      local_file: localFile,
    };
  } finally {
    if (own) {
      try {
        await c.end();
      } catch {
        /* ignore */
      }
    }
  }
}

// ============================================================
// 备份状态查询（admin 接口 / 定时任务共用）
// ============================================================

// Asia/Shanghai 当天 00:00 对应的 UTC 时间
function shanghaiDayStart(now = new Date()) {
  const offsetMs = 8 * 60 * 60 * 1000;
  const local = new Date(now.getTime() + offsetMs);
  return new Date(Date.UTC(local.getUTCFullYear(), local.getUTCMonth(), local.getUTCDate()) - offsetMs);
}

async function findTodayScheduledBackup(client) {
  const r = await client.query(
    `SELECT id, created_at, total_rows, md5 FROM public.${BACKUP_TABLE}
      WHERE reason = 'scheduled' AND created_at >= $1 ORDER BY id DESC LIMIT 1`,
    [shanghaiDayStart().toISOString()]
  );
  return r.rows[0] || null;
}

async function listBackups(limit = 5) {
  const client = await connect();
  try {
    const total = await client.query(`SELECT count(*)::int AS n FROM public.${BACKUP_TABLE}`);
    const items = await client.query(
      `SELECT id, created_at, reason, total_rows, md5 FROM public.${BACKUP_TABLE} ORDER BY id DESC LIMIT $1`,
      [limit]
    );
    return { total: total.rows[0].n, items: items.rows };
  } finally {
    try {
      await client.end();
    } catch {
      /* ignore */
    }
  }
}

// 幂等备份入口：skipIfToday=true 且当天已有 scheduled 行 -> 不新建，返回该行
async function backupOnce({ reason = 'manual', skipIfToday = false, writeLocal = true } = {}) {
  const client = await connect();
  try {
    if (skipIfToday) {
      const existing = await findTodayScheduledBackup(client);
      if (existing) return { ok: true, skipped: true, existing };
    }
    return await runBackup({ reason, client, writeLocal });
  } finally {
    try {
      await client.end();
    } catch {
      /* ignore */
    }
  }
}

// ============================================================
// 合并导入
// ============================================================

function validateBackup(payload) {
  if (!payload || typeof payload !== 'object' || Array.isArray(payload)) throw new BackupError('备份内容必须是 JSON 对象');
  const tables = payload.tables;
  if (!tables || typeof tables !== 'object' || Array.isArray(tables)) throw new BackupError('备份缺少 tables 字段');
  const unknown = Object.keys(tables).filter((t) => !BUSINESS_TABLES.includes(t));
  if (unknown.length) throw new BackupError(`备份包含不在白名单内的表: ${unknown.join(', ')}`);
  for (const [table, rows] of Object.entries(tables)) {
    if (!Array.isArray(rows)) throw new BackupError(`表 ${table} 的数据不是数组`);
  }
}

async function tableSchema(client, table) {
  const cols = await client.query(
    `SELECT column_name, data_type FROM information_schema.columns
      WHERE table_schema='public' AND table_name=$1 ORDER BY ordinal_position`,
    [table]
  );
  const pk = await client.query(
    `SELECT kcu.column_name
       FROM information_schema.table_constraints tc
       JOIN information_schema.key_column_usage kcu
         ON tc.constraint_name = kcu.constraint_name AND tc.table_schema = kcu.table_schema
      WHERE tc.table_schema='public' AND tc.table_name=$1 AND tc.constraint_type='PRIMARY KEY'
      ORDER BY kcu.ordinal_position`,
    [table]
  );
  const columnSet = new Set(cols.rows.map((r) => r.column_name));
  const types = {};
  for (const r of cols.rows) types[r.column_name] = r.data_type;
  return { columnSet, types, pk: pk.rows.map((r) => r.column_name) };
}

function encodeParam(value, dataType) {
  if (value === null || value === undefined) return null;
  if (dataType === 'jsonb' || dataType === 'json') return JSON.stringify(value);
  return value;
}

function toMs(value) {
  if (value instanceof Date) return value.getTime();
  if (typeof value === 'number') return value;
  if (typeof value === 'string') {
    const ms = Date.parse(value);
    return Number.isNaN(ms) ? null : ms;
  }
  return null;
}

function tsOf(row) {
  for (const key of ['updated_at', 'created_at']) {
    if (row[key] !== undefined && row[key] !== null) {
      const ms = toMs(row[key]);
      if (ms !== null) return { key, ms };
    }
  }
  return null;
}

function pushSample(rep, kind, keySample) {
  if (rep.samples[kind].length < 5) rep.samples[kind].push(keySample);
}

async function planImport(client, payload, { onlyMissing = false, force = false } = {}) {
  validateBackup(payload);
  const report = { env: payload.env || null, backup_at: payload.backup_at || null, tables: {}, totals: { insert: 0, update: 0, skip: 0, failed: 0 } };
  const ops = [];
  const schemas = {};

  for (const table of BUSINESS_TABLES) {
    if (!(table in payload.tables)) continue;
    const rows = payload.tables[table];
    const rep = { insert: 0, update: 0, skip: 0, failed: 0, errors: [], notes: [], samples: { insert: [], update: [], skip: [] } };
    report.tables[table] = rep;

    if (READ_ONLY_TABLES.includes(table)) {
      rep.skip = rows.length;
      rep.notes.push('平台只读表（当前角色无写权限），仅导出不导入');
      report.totals.skip += rows.length;
      continue;
    }

    const exists = await tableExists(client, table);
    if (!exists) {
      rep.errors.push({ key: null, error: '目标库缺少该表，整表跳过' });
      rep.failed += rows.length;
      report.totals.failed += rows.length;
      continue;
    }
    const schema = await tableSchema(client, table);
    schemas[table] = schema;
    // 无主键的表（health_check）退化为「整行所有列作匹配键」
    const keyCols = schema.pk.length ? schema.pk : [...schema.columnSet];
    if (!schema.pk.length) rep.notes.push('目标表无主键，按整行所有列匹配');

    const whereSql = keyCols.map((c, i) => `"${c}" IS NOT DISTINCT FROM $${i + 1}`).join(' AND ');

    for (const srcRow of rows) {
      if (!srcRow || typeof srcRow !== 'object' || Array.isArray(srcRow)) {
        rep.errors.push({ key: null, error: '行不是对象' });
        rep.failed++;
        continue;
      }
      const row = {};
      for (const [k, v] of Object.entries(srcRow)) {
        if (schema.columnSet.has(k)) row[k] = v;
      }
      const keyVals = keyCols.map((k) => row[k]);
      if (keyVals.some((v) => v === undefined)) {
        rep.errors.push({ key: null, error: `缺少匹配键列（${keyCols.join(',')}）` });
        rep.failed++;
        continue;
      }
      const keySample = {};
      keyCols.forEach((k, i) => (keySample[k] = keyVals[i]));

      const sel = await client.query(
        `SELECT * FROM public.${table} WHERE ${whereSql} LIMIT 1`,
        keyCols.map((k, i) => encodeParam(keyVals[i], schema.types[k]))
      );

      if (!sel.rows.length) {
        rep.insert++;
        pushSample(rep, 'insert', keySample);
        ops.push({ table, action: 'insert', row, keyCols, keyVals, keySample });
        continue;
      }

      if (force) {
        rep.update++;
        pushSample(rep, 'update', keySample);
        ops.push({ table, action: 'update', row, keyCols, keyVals, keySample });
        continue;
      }
      if (onlyMissing) {
        rep.skip++;
        pushSample(rep, 'skip', keySample);
        continue;
      }

      const srcTs = tsOf(row);
      const dstTs = tsOf(sel.rows[0]);
      if (srcTs && dstTs) {
        if (srcTs.ms > dstTs.ms) {
          rep.update++;
          pushSample(rep, 'update', keySample);
          ops.push({ table, action: 'update', row, keyCols, keyVals, keySample });
        } else {
          rep.skip++;
          pushSample(rep, 'skip', keySample);
        }
      } else {
        rep.skip++;
        pushSample(rep, 'skip', keySample);
        const note = '源或目标缺少 updated_at/created_at，默认跳过（--force 才覆盖）';
        if (!rep.notes.includes(note)) rep.notes.push(note);
      }
    }

    report.totals.insert += rep.insert;
    report.totals.update += rep.update;
    report.totals.skip += rep.skip;
    report.totals.failed += rep.failed;
  }

  return { report, ops, schemas };
}

function buildInsert(table, op, schema) {
  const cols = Object.keys(op.row);
  return {
    text: `INSERT INTO public.${table} (${cols.map((c) => `"${c}"`).join(', ')}) VALUES (${cols.map((_, i) => `$${i + 1}`).join(', ')})`,
    values: cols.map((c) => encodeParam(op.row[c], schema.types[c])),
  };
}

function buildUpdate(table, op, schema) {
  const setCols = Object.keys(op.row).filter((c) => !op.keyCols.includes(c));
  if (!setCols.length) return null;
  const setSql = setCols.map((c, i) => `"${c}" = $${i + 1}`).join(', ');
  const whereSql = op.keyCols.map((k, i) => `"${k}" IS NOT DISTINCT FROM $${setCols.length + i + 1}`).join(' AND ');
  return {
    text: `UPDATE public.${table} SET ${setSql} WHERE ${whereSql}`,
    values: [...setCols.map((c) => encodeParam(op.row[c], schema.types[c])), ...op.keyCols.map((k, i) => encodeParam(op.keyVals[i], schema.types[k]))],
  };
}

// 单事务 + 每行 SAVEPOINT：单行失败（外键/约束）只回滚该行并记录，不中断其他行/其他表；连接级失败整体回滚
async function applyImport(client, report, ops, schemas) {
  await client.query('BEGIN');
  try {
    for (const op of ops) {
      const rep = report.tables[op.table];
      const schema = schemas[op.table];
      const sql = op.action === 'insert' ? buildInsert(op.table, op, schema) : buildUpdate(op.table, op, schema);
      if (!sql) {
        rep.update--;
        rep.skip++;
        continue;
      }
      await client.query('SAVEPOINT sp_row');
      try {
        await client.query(sql.text, sql.values);
        await client.query('RELEASE SAVEPOINT sp_row');
      } catch (e) {
        await client.query('ROLLBACK TO SAVEPOINT sp_row');
        if (op.action === 'insert') rep.insert--;
        else rep.update--;
        rep.skip++;
        rep.failed++;
        rep.errors.push({ key: op.keySample, action: op.action, error: e.message });
        report.totals.insert -= op.action === 'insert' ? 1 : 0;
        report.totals.update -= op.action === 'update' ? 1 : 0;
        report.totals.skip += 1;
        report.totals.failed += 1;
      }
    }
    await client.query('COMMIT');
  } catch (e) {
    await client.query('ROLLBACK');
    throw e;
  }
}

async function importBackup(payload, { apply = false, force = false, onlyMissing = false, outDir = DEFAULT_OUT_DIR } = {}) {
  validateBackup(payload);
  const client = await connect();
  try {
    const tables = BUSINESS_TABLES.filter((t) => t in payload.tables);
    const existing = [];
    for (const t of tables) if (await tableExists(client, t)) existing.push(t);
    const before = existing.length ? await countRows(client, existing) : {};

    const { report, ops, schemas } = await planImport(client, payload, { onlyMissing, force });
    const result = { dry_run: !apply, apply, force, only_missing: onlyMissing, ...report };

    if (apply) {
      // 预备份以 db_backups 行（reason='pre_import'）为准，本地文件只是兜底：
      // 写文件失败（prod 目录不可写）不影响预备份落库，也不阻断导入
      const pre = await runBackup({ reason: 'pre_import', client, outDir, filePrefix: 'pre_import' });
      result.pre_import_backup = {
        backup_id: pre.backup_id,
        created_at: pre.created_at,
        total_rows: pre.total_rows,
        md5: pre.md5,
        local_file: pre.local_file,
      };
      await applyImport(client, report, ops, schemas);
      result.before = before;
      result.after = existing.length ? await countRows(client, existing) : {};
    }
    return result;
  } finally {
    try {
      await client.end();
    } catch {
      /* ignore */
    }
  }
}

module.exports = {
  BUSINESS_TABLES,
  IMPORT_ORDER,
  READ_ONLY_TABLES,
  BACKUP_TABLE,
  KEEP_BACKUP_ROWS,
  KEEP_BACKUP_FILES,
  DEFAULT_OUT_DIR,
  BackupError,
  dbUrl,
  detectEnv,
  md5Hex,
  rowsMd5,
  connect,
  tableExists,
  exportTables,
  countRows,
  writeBackupFile,
  pruneOldFiles,
  pruneBackupRows,
  runBackup,
  shanghaiDayStart,
  findTodayScheduledBackup,
  listBackups,
  backupOnce,
  validateBackup,
  planImport,
  applyImport,
  importBackup,
};

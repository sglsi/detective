/**
 * 每日定时备份（进程内，无外部 cron）
 *
 * - 启动 60 秒后检查一次，之后每 30 分钟检查一次
 * - 今天（Asia/Shanghai）没有 reason='scheduled' 的 db_backups 行 -> 备份一次（5 表 -> db_backups + 本地文件兜底）
 * - 保留最近 14 行（runBackup 内裁剪）
 * - 全程 try/catch：失败只打日志，不影响服务
 */

const ops = require('../db/db_ops');

const FIRST_DELAY_MS = 60 * 1000;
const CHECK_INTERVAL_MS = 30 * 60 * 1000;
const KEEP_ROWS = ops.KEEP_BACKUP_ROWS;

// Asia/Shanghai 当天 00:00 对应的 UTC 时间
function shanghaiDayStart(now = new Date()) {
  const offsetMs = 8 * 60 * 60 * 1000;
  const local = new Date(now.getTime() + offsetMs);
  const y = local.getUTCFullYear();
  const m = local.getUTCMonth();
  const d = local.getUTCDate();
  return new Date(Date.UTC(y, m, d) - offsetMs);
}

async function runTick() {
  let client = null;
  try {
    if (!ops.dbUrl()) return;
    client = await ops.connect();
    if (!(await ops.tableExists(client, ops.BACKUP_TABLE))) {
      console.log('  [db-backup-job] db_backups 表不存在，跳过');
      return;
    }
    const dayStart = shanghaiDayStart();
    const done = await client.query(
      "SELECT 1 FROM public.db_backups WHERE reason = 'scheduled' AND created_at >= $1 LIMIT 1",
      [dayStart.toISOString()]
    );
    if (done.rows.length) return;
    const out = await ops.runBackup({ reason: 'scheduled', client, keepRows: KEEP_ROWS, writeLocal: true });
    console.log(`  [db-backup-job] 每日备份完成 id=${out.backup_id} rows=${out.total_rows} env=${out.env}`);
  } catch (e) {
    console.error('  [db-backup-job] 失败（忽略）:', e.message);
  } finally {
    if (client) {
      try {
        await client.end();
      } catch {
        /* ignore */
      }
    }
  }
}

function startDbBackupJob() {
  if (String(process.env.STORAGE_MODE || '').toLowerCase() === 'local') {
    console.log('  [db-backup-job] STORAGE_MODE=local，跳过定时备份');
    return null;
  }
  if (!ops.dbUrl()) {
    console.log('  [db-backup-job] 未配置数据库连接串，跳过定时备份');
    return null;
  }
  console.log('  [db-backup-job] 已启动（60s 首检，之后每 30 分钟检查一次）');
  const first = setTimeout(runTick, FIRST_DELAY_MS);
  if (first.unref) first.unref();
  const timer = setInterval(runTick, CHECK_INTERVAL_MS);
  if (timer.unref) timer.unref();
  return timer;
}

module.exports = { startDbBackupJob, runTick, shanghaiDayStart };

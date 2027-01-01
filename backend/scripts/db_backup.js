#!/usr/bin/env node
/**
 * 数据库全量导出（5 张业务表）
 *
 * 用法:
 *   node backend/scripts/db_backup.js [--out-dir DIR] [--keep N] [--tables a,b] [--prefix pre_import]
 *
 * 输出: backend/data/backups/db_<env>_<YYYYMMDD_HHMMSS>.json + .meta.json
 * 自校验: 回读文件逐表行数与 select count(*) 比对，不一致 exit 1
 * --keep N: 只清理本脚本命名模式 db_<env>_<时间戳>.json 的旧文件（默认 14），历史备份不动
 * 不打印行内容（含用户邮箱），最后一行打印 JSON 摘要
 */

require('dotenv').config();
const ops = require('../src/db/db_ops');

function parseArgs(argv) {
  const args = { outDir: ops.DEFAULT_OUT_DIR, keep: ops.KEEP_BACKUP_FILES, tables: null, prefix: '' };
  for (let i = 0; i < argv.length; i++) {
    const a = argv[i];
    if (a === '--out-dir') args.outDir = argv[++i];
    else if (a === '--keep') args.keep = parseInt(argv[++i], 10);
    else if (a === '--tables') args.tables = argv[++i];
    else if (a === '--prefix') args.prefix = argv[++i];
    else if (a === '--help' || a === '-h') {
      console.log('用法: node backend/scripts/db_backup.js [--out-dir DIR] [--keep N] [--tables a,b] [--prefix pre_import]');
      process.exit(0);
    } else {
      console.error(`未知参数: ${a}`);
      process.exit(1);
    }
  }
  if (!Number.isFinite(args.keep) || args.keep < 1) {
    console.error('--keep 必须是 >= 1 的整数');
    process.exit(1);
  }
  return args;
}

(async () => {
  const args = parseArgs(process.argv.slice(2));
  const tables = args.tables
    ? args.tables.split(',').map((s) => s.trim()).filter(Boolean)
    : ops.BUSINESS_TABLES;
  for (const t of tables) {
    if (!ops.BUSINESS_TABLES.includes(t)) {
      console.error(`非法表名: ${t}（允许: ${ops.BUSINESS_TABLES.join(', ')}）`);
      process.exit(1);
    }
  }

  const client = await ops.connect();
  try {
    const res = await ops.writeBackupFile({ client, tables, outDir: args.outDir, prefix: args.prefix });
    const removed = ops.pruneOldFiles({ outDir: res.out_dir, env: res.env, keep: args.keep });
    if (removed.length) console.error(`[db_backup] 清理旧备份 ${removed.length} 个: ${removed.join(', ')}`);

    console.log(`[db_backup] env=${res.env} 表=${Object.keys(res.tables).length} 行=${res.total_rows} 文件=${res.file} (${res.size} B) all_match=${res.all_match}`);
    console.log(
      JSON.stringify({
        file: res.file,
        meta_file: res.meta_file,
        out_dir: res.out_dir,
        size: res.size,
        env: res.env,
        backup_at: res.backup_at,
        tables: res.tables,
        total_rows: res.total_rows,
        all_match: res.all_match,
        removed_old: removed.length,
      })
    );

    if (!res.all_match) {
      console.error('[db_backup] ERROR 自校验失败：导出文件行数与数据库 count(*) 不一致');
      process.exit(1);
    }
  } finally {
    try {
      await client.end();
    } catch {
      /* ignore */
    }
  }
})().catch((e) => {
  console.error('[db_backup] ERROR', e.message);
  process.exit(1);
});

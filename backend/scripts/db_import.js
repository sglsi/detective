#!/usr/bin/env node
/**
 * 幂等合并导入（dev -> prod 迁移的写入端）
 *
 * 用法:
 *   node backend/scripts/db_import.js <backup.json> [--apply] [--force] [--only-missing] [--out-dir DIR]
 *
 * 默认 dry-run：只输出每表 {insert, update, skip, failed} 计数 + 最多 5 条样例（只含主键值）
 * 合并规则（目标已有该行时）:
 *   取行上的 updated_at（没有则 created_at）比较：源更新 -> update，否则 skip（保留目标）
 *   两边都没有时间戳 -> 默认 skip，--force 才覆盖；--only-missing 只插不更新
 * --apply: 先自动备份当前库（db_<env>_pre_import_<时间戳>.json）-> 单事务执行 -> 打印 before/after 行数
 * 只接受 5 张业务表白名单；出现其他表名 exit 1
 */

require('dotenv').config();
const fs = require('fs');
const path = require('path');
const ops = require('../src/db/db_ops');

function parseArgs(argv) {
  const args = { file: null, apply: false, force: false, onlyMissing: false, outDir: ops.DEFAULT_OUT_DIR };
  for (let i = 0; i < argv.length; i++) {
    const a = argv[i];
    if (a === '--apply') args.apply = true;
    else if (a === '--force') args.force = true;
    else if (a === '--only-missing') args.onlyMissing = true;
    else if (a === '--out-dir') args.outDir = argv[++i];
    else if (a === '--help' || a === '-h') {
      console.log('用法: node backend/scripts/db_import.js <backup.json> [--apply] [--force] [--only-missing] [--out-dir DIR]');
      process.exit(0);
    } else if (a.startsWith('--')) {
      console.error(`未知参数: ${a}`);
      process.exit(1);
    } else if (!args.file) {
      args.file = a;
    } else {
      console.error(`多余参数: ${a}`);
      process.exit(1);
    }
  }
  if (!args.file) {
    console.error('缺少备份文件路径');
    process.exit(1);
  }
  return args;
}

(async () => {
  const args = parseArgs(process.argv.slice(2));
  const abs = path.resolve(args.file);
  let payload;
  try {
    payload = JSON.parse(fs.readFileSync(abs, 'utf8'));
  } catch (e) {
    console.error(`[db_import] ERROR 读取备份文件失败: ${e.message}`);
    process.exit(1);
  }

  const report = await ops.importBackup(payload, {
    apply: args.apply,
    force: args.force,
    onlyMissing: args.onlyMissing,
    outDir: args.outDir,
  });

  console.log(`[db_import] ${report.dry_run ? 'DRY-RUN' : 'APPLIED'} 源=${abs}`);
  console.log(JSON.stringify(report, null, 2));

  if (report.totals.failed > 0) {
    console.error(`[db_import] 注意：${report.totals.failed} 行失败（见 report.tables.*.errors），其余已${args.apply ? '提交' : '正常计划'}`);
  }
})().catch((e) => {
  console.error('[db_import] ERROR', e.message);
  process.exit(1);
});

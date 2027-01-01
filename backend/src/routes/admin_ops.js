/**
 * 管理接口（/api/admin），x-admin-token 保护
 *
 * - ADMIN_TOKEN 未配置 -> 整个 /api/admin 返回 404（视为接口不存在）
 * - token 不匹配 -> 401
 * - 日志只记 method/url/status 与结果摘要，不记 token 与请求体
 */

const express = require('express');
const crypto = require('crypto');
const ops = require('../db/db_ops');

const router = express.Router();

function tokenMatches(provided, expected) {
  const a = Buffer.from(String(provided || ''), 'utf8');
  const b = Buffer.from(String(expected), 'utf8');
  if (a.length !== b.length) return false;
  return crypto.timingSafeEqual(a, b);
}

router.use((req, res, next) => {
  const expected = process.env.ADMIN_TOKEN;
  if (!expected) return res.status(404).json({ error: '接口不存在' });
  if (!tokenMatches(req.get('x-admin-token'), expected)) return res.status(401).json({ error: '未授权' });
  next();
});

// body 可选: { "reason": "scheduled"|"manual", "skipIfToday": true }
// skipIfToday=true 且当天（Asia/Shanghai）已有 reason='scheduled' 行 -> 不新建，返回该行
router.post('/db-backup', async (req, res) => {
  try {
    const body = req.body && typeof req.body === 'object' ? req.body : {};
    const reason = body.reason === 'scheduled' ? 'scheduled' : 'manual';
    const skipIfToday = body.skipIfToday === true;
    const out = await ops.backupOnce({ reason, skipIfToday, writeLocal: true });
    if (out.skipped) {
      const e = out.existing;
      console.log(`[admin] db-backup skipped（今日已有 scheduled id=${e.id}）`);
      return res.json({ ok: true, skipped: true, existing: { id: e.id, created_at: e.created_at, total_rows: e.total_rows, md5: e.md5 } });
    }
    console.log(`[admin] db-backup ok id=${out.backup_id} rows=${out.total_rows} reason=${reason}`);
    res.json({ ok: true, backup_id: out.backup_id, created_at: out.created_at, total_rows: out.total_rows, md5: out.md5 });
  } catch (e) {
    console.error('[admin] db-backup 失败:', e.message);
    res.status(500).json({ ok: false, error: e.message });
  }
});

router.get('/db-backups', async (req, res) => {
  try {
    let limit = parseInt(req.query.limit, 10);
    if (!Number.isFinite(limit)) limit = 5;
    limit = Math.min(20, Math.max(1, limit));
    const out = await ops.listBackups(limit);
    res.json({ ok: true, total: out.total, items: out.items });
  } catch (e) {
    console.error('[admin] db-backups 失败:', e.message);
    res.status(500).json({ ok: false, error: e.message });
  }
});

router.post('/db-import', async (req, res) => {
  try {
    const apply = req.query.apply === '1';
    const force = req.query.force === '1';
    const onlyMissing = req.query.only_missing === '1';
    const report = await ops.importBackup(req.body, { apply, force, onlyMissing });
    const t = report.totals || {};
    console.log(`[admin] db-import ${apply ? 'APPLY' : 'DRY-RUN'} insert=${t.insert || 0} update=${t.update || 0} skip=${t.skip || 0} failed=${t.failed || 0}`);
    res.json(report);
  } catch (e) {
    if (e.code === 'BAD_BACKUP') return res.status(400).json({ ok: false, error: e.message });
    console.error('[admin] db-import 失败:', e.message);
    res.status(500).json({ ok: false, error: e.message });
  }
});

module.exports = router;

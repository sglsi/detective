// 存档路由: 上传 / 下载 / 列表
const express = require('express');
const router = express.Router();
const { getStorage } = require('../db/storage');
const { authRequired } = require('../middleware/auth');

// 单份存档 payload 的字节上限（与客户端 SaveManager.MAX_SAVE_BYTES 对齐）
const MAX_SAVE_BYTES = 512 * 1024;

// GET /api/saves — 获取存档列表
router.get('/', authRequired, async (req, res) => {
  try {
    const storage = getStorage();
    const saves = await storage.listSaves(req.userId);
    res.json({ saves, count: saves.length });
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

// GET /api/saves/latest — 获取最新存档
router.get('/latest', authRequired, async (req, res) => {
  try {
    const storage = getStorage();
    const save = await storage.getLatestSave(req.userId, req.query.case_id);
    if (!save) {
      return res.status(404).json({ error: '没有找到存档' });
    }
    res.json({ save });
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

// GET /api/saves/slot/:slot — 获取指定槽位的完整存档
// 客户端本地缓存（Web 端 IndexedDB）随环境重建丢失时，用它把存档拉回本地。
router.get('/slot/:slot', authRequired, async (req, res) => {
  try {
    const slot = parseInt(req.params.slot, 10);
    if (!Number.isInteger(slot) || slot < 0 || slot > 2) {
      return res.status(400).json({ error: '无效存档槽位' });
    }
    const storage = getStorage();
    const save = await storage.getSaveSlot(req.userId, slot);
    if (!save) {
      return res.status(404).json({ error: '该槽位没有存档' });
    }
    res.json({ save });
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

// DELETE /api/saves/slot/:slot — 删除指定槽位的云端存档
// 鉴权与归属校验同 GET：只认 req.userId，storage 层按 user_id + slot 双条件删，
// 别人的槽位删不到。客户端 clear_slot() 先删云端再删本地，删成功后 sync 不会复活槽位。
router.delete('/slot/:slot', authRequired, async (req, res) => {
  try {
    const slot = parseInt(req.params.slot, 10);
    if (!Number.isInteger(slot) || slot < 0 || slot > 2) {
      return res.status(400).json({ error: '无效存档槽位' });
    }
    const storage = getStorage();
    const deleted = await storage.deleteSaveSlot(req.userId, slot);
    if (!deleted) {
      return res.status(404).json({ error: '该槽位没有存档' });
    }
    res.json({ message: '存档已删除', slot, deleted: true });
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

// POST /api/saves — 上传存档（按 user_id + slot 覆盖最新）
router.post('/', authRequired, async (req, res) => {
  try {
    const saveData = req.body;
    if (!saveData.case_id) {
      return res.status(400).json({ error: '缺少 case_id' });
    }
    // scene_id 必填：SQLite 模式把它写进独立列，缺失时 node:sqlite 绑定 undefined 会抛
    // 「Provided value cannot be bound to SQLite parameter」→ 500。在入口统一校验成 400，
    // 两种存储模式语义一致（Supabase 模式同样拒绝缺 scene_id 的 payload）。
    if (!saveData.scene_id) {
      return res.status(400).json({ error: '缺少 scene_id' });
    }
    // 存档大小硬上限：与客户端 SaveManager.MAX_SAVE_BYTES 保持一致（512KB）。
    // 超限直接 413，不做截断——截断出来的 JSON 是坏档，比拒绝更糟。
    const payloadBytes = Buffer.byteLength(JSON.stringify(saveData), 'utf8');
    if (payloadBytes > MAX_SAVE_BYTES) {
      return res.status(413).json({
        error: `存档数据过大（${Math.round(payloadBytes / 1024)}KB，上限 ${MAX_SAVE_BYTES / 1024}KB）`,
      });
    }
    const storage = getStorage();
    const result = await storage.upsertSave(req.userId, saveData);
    res.json({
      message: '存档已同步',
      save_id: result.save_id,
      updated_at: result.updated_at,
    });
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

module.exports = router;

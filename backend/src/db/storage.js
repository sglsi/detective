// 存储适配层 (Storage Adapter)
//
// 设计目标：解耦业务路由与底层存储，支持两种后端：
//   1. SupabaseStorage  — 生产环境，使用 @supabase/supabase-js（真实部署时填 .env 凭据）
//   2. SQLiteStorage    — 本地开发/CI，使用 Node 内置 node:sqlite（零外部依赖，开箱即用）
//
// 路由层只依赖 StorageAdapter 接口，通过 getStorage() 工厂按 .env 自动选择后端，
// 无需在业务代码中判断当前环境。

const crypto = require('crypto');
const jwt = require('jsonwebtoken');
const os = require('os');
const path = require('path');

// ============================================================
// 抽象基类
// ============================================================
class StorageAdapter {
  // --- Auth ---
  async registerUser({ email, password, username, phone }) { throw new Error('not implemented'); }
  async loginUser({ email, password }) { throw new Error('not implemented'); }
  async createGuest(guestId, expiresHours) { throw new Error('not implemented'); }

  // --- Saves ---
  async upsertSave(userId, saveData) { throw new Error('not implemented'); }
  async listSaves(userId) { throw new Error('not implemented'); }
  async getLatestSave(userId, caseId) { throw new Error('not implemented'); }
  async getSaveSlot(userId, slot) { throw new Error('not implemented'); }
  async deleteSaveSlot(userId, slot) { throw new Error('not implemented'); }

  // --- Progress ---
  async getProgress(userId, caseId) { throw new Error('not implemented'); }
  async upsertProgress(userId, caseId, updates) { throw new Error('not implemented'); }
  async listProgress(userId) { throw new Error('not implemented'); }
}

// ============================================================
// 工具：密码哈希 (scrypt, 零外部依赖)
// ============================================================
function hashPassword(password, salt = crypto.randomBytes(16).toString('hex')) {
  const derived = crypto.scryptSync(password, salt, 64).toString('hex');
  return `${salt}:${derived}`;
}

function verifyPassword(password, stored) {
  if (!stored || !stored.includes(':')) return false;
  const [salt, hash] = stored.split(':');
  const derived = crypto.scryptSync(password, salt, 64).toString('hex');
  return crypto.timingSafeEqual(Buffer.from(hash, 'hex'), Buffer.from(derived, 'hex'));
}

function signJwt(payload) {
  // 密钥统一由 config/jwt_secret 解析：local 模式 + 非 development 缺 JWT_SECRET 会直接抛错
  const secret = require('../config/jwt_secret').getJwtSecret();
  return jwt.sign(payload, secret, { expiresIn: '30d' });
}

// 存档时间戳统一为整数秒再落列。
// Godot 的 Time.get_unix_time_from_system() 返回 float（如 1797300856.8619），
// 直接写 game_saves.timestamp（bigint）会被 Postgres 拒绝 → 整次存档 500 →
// 玩家在线上永远"云端同步失败"（本地看起来正常）。payload 里保留原始精度。
function toEpochSeconds(value) {
  const n = Number(value);
  if (!Number.isFinite(n) || n <= 0) return Math.floor(Date.now() / 1000);
  return Math.floor(n);
}

// 服务端信封：存档里 payload 之外的元数据（主键 / 归属 / 列级时间）。
// 两种存储实现都把它放在返回对象的 `_meta` 里，绝不混进 payload 顶层——客户端的
// checksum 覆盖 payload 自身（canonical JSON），顶层多一个键或多改一个值都会让
// 云端档在客户端被判成「校验和不匹配」而整片跳过读档/同步。
function saveEnvelope(row) {
  return {
    id: row.id,
    user_id: row.user_id,
    case_id: row.case_id,
    slot: row.slot ?? 0,
    timestamp: row.timestamp ?? 0,
    created_at: row.created_at ?? null,
    updated_at: row.updated_at ?? null,
  };
}

// ============================================================
// SQLite 本地存储 (开发/CI)
// ============================================================
const { DatabaseSync } = require('node:sqlite');

// 将 Git Bash/WSL 下可能出现的 POSIX 风格路径 (/c/... 或 /mnt/c/...)
// 归一化为原生 Windows 路径，避免 node:sqlite 底层 C 库 open 时报 SQLITE_IOERR(disk I/O error)。
function toNativePath(p) {
  if (process.platform !== 'win32') return p;
  let m = p.match(/^\/([a-zA-Z])\/(.*)$/);
  if (m) return m[1].toUpperCase() + ':\\' + m[2].replace(/\//g, '\\');
  m = p.match(/^\/mnt\/([a-zA-Z])\/(.*)$/);
  if (m) return m[1].toUpperCase() + ':\\' + m[2].replace(/\//g, '\\');
  return p;
}

class SQLiteStorage extends StorageAdapter {
  constructor() {
    super();
    const fs = require('fs');
    const path = require('path');
    // 1) 解析数据库路径（SQLITE_PATH 优先；否则落到仓库外的持久位置，避免被 .gitignore 的
    //    data/ 在克隆/合并/重装时丢失；本地与 Docker 各自稳定，账号不再被空库覆盖）
    const dbPath = SQLiteStorage._resolveDbPath();
    // 2) 旧仓库内 data/local_dev.db 自动迁到持久位置（保留早期账号）
    SQLiteStorage._migrateLegacyDb(dbPath);
    // 3) 启动前自动备份（防误删 / 未来破坏性迁移）
    SQLiteStorage._backupBeforeOpen(dbPath);
    // 4) 完整性校验：损坏即隔离并从备份恢复，绝不静默用坏库
    SQLiteStorage._ensureHealthy(dbPath);
    // 5) 保证数据库文件所在目录存在（全新环境首次运行无 legacy 可迁移时，目录不会被任何步骤创建）
    fs.mkdirSync(path.dirname(dbPath), { recursive: true });
    this.db = new DatabaseSync(dbPath);
    try {
      this.db.exec('PRAGMA journal_mode = WAL;');
    } catch (e) {
      console.warn('  ⚠️ WAL 模式不可用，回退默认 journal：', e.message);
    }
    this._initSchema();
    console.log('  [storage] SQLite 数据库路径:', dbPath);
  }

  // 解析数据库绝对路径：SQLITE_PATH 环境变量优先（Docker 卷场景），否则仓库外持久位置
  static _resolveDbPath() {
    if (process.env.SQLITE_PATH) {
      return toNativePath(process.env.SQLITE_PATH);
    }
    const base = process.env.APPDATA || os.homedir();
    const dir = path.join(base, 'sherlock-detective');
    return toNativePath(path.join(dir, 'local_dev.db'));
  }

  // 把旧默认位置（<backend>/data/local_dev.db，仓库内且被 gitignore）迁到持久位置
  static _migrateLegacyDb(dbPath) {
    const fs = require('fs');
    const path = require('path');
    const legacy = toNativePath(path.join(__dirname, '..', '..', 'data', 'local_dev.db'));
    if (!fs.existsSync(legacy) || fs.existsSync(dbPath)) return;
    const dir = path.dirname(dbPath);
    if (!fs.existsSync(dir)) fs.mkdirSync(dir, { recursive: true });
    // 先把 WAL 落盘到主库，避免只拷主库丢未提交数据
    try {
      const tmp = new DatabaseSync(legacy);
      tmp.exec('PRAGMA wal_checkpoint(TRUNCATE);');
      tmp.close();
    } catch (e) { /* 忽略，继续拷贝 */ }
    fs.copyFileSync(legacy, dbPath);
    console.log('  [storage] 已从旧位置迁移数据库（保留已有账号）：', legacy, '→', dbPath);
  }

  // 启动前对现有库做时间戳备份，仅保留最近 5 份
  static _backupBeforeOpen(dbPath) {
    const fs = require('fs');
    const path = require('path');
    if (!fs.existsSync(dbPath)) return;
    if (!fs.statSync(dbPath).size) return;
    const backupDir = path.join(path.dirname(dbPath), 'backups');
    if (!fs.existsSync(backupDir)) fs.mkdirSync(backupDir, { recursive: true });
    const ts = new Date().toISOString().replace(/[:.]/g, '-');
    fs.copyFileSync(dbPath, path.join(backupDir, 'local_dev.db.bak.' + ts));
    const files = fs.readdirSync(backupDir)
      .filter(f => f.startsWith('local_dev.db.bak.'))
      .map(f => path.join(backupDir, f))
      .sort((a, b) => fs.statSync(b).mtimeMs - fs.statSync(a).mtimeMs);
    for (const f of files.slice(5)) fs.unlinkSync(f);
    console.log('  [storage] 已生成启动前备份（保留最近 5 份）');
  }

  // 完整性校验：库存在且非空时检查；损坏则隔离文件并从最新备份恢复，仍失败则重建空库
  static _ensureHealthy(dbPath) {
    const fs = require('fs');
    const path = require('path');
    if (!fs.existsSync(dbPath) || !fs.statSync(dbPath).size) return;
    let healthy = false;
    try {
      const tmp = new DatabaseSync(dbPath);
      const res = tmp.prepare('PRAGMA integrity_check').get();
      healthy = !!res && res['integrity_check'] === 'ok';
      tmp.close();
    } catch (e) { healthy = false; }
    if (healthy) return;
    const ts = new Date().toISOString().replace(/[:.]/g, '-');
    const corrupt = dbPath + '.corrupt.' + ts;
    if (fs.existsSync(dbPath)) fs.renameSync(dbPath, corrupt);
    const backupDir = path.join(path.dirname(dbPath), 'backups');
    let restored = false;
    if (fs.existsSync(backupDir)) {
      const files = fs.readdirSync(backupDir)
        .filter(f => f.startsWith('local_dev.db.bak.'))
        .map(f => path.join(backupDir, f))
        .sort((a, b) => fs.statSync(b).mtimeMs - fs.statSync(a).mtimeMs);
      if (files.length) { fs.copyFileSync(files[0], dbPath); restored = true; }
    }
    console.warn('  ⚠️ 数据库完整性校验失败，已隔离损坏文件:', corrupt,
      restored ? '（已从最新备份恢复）' : '（将重建空库，请检查备份目录）');
  }


  _initSchema() {
    this.db.exec(`
      CREATE TABLE IF NOT EXISTS profiles (
        id TEXT PRIMARY KEY,
        username TEXT UNIQUE,
        email TEXT UNIQUE,
        password_hash TEXT,
        phone TEXT,
        is_guest BOOLEAN DEFAULT 0,
        guest_expires_at TEXT,
        created_at TEXT DEFAULT (datetime('now'))
      );

      CREATE TABLE IF NOT EXISTS game_saves (
        id TEXT PRIMARY KEY,
        user_id TEXT NOT NULL,
        save_version INTEGER DEFAULT 1,
        case_id TEXT NOT NULL,
        scene_id TEXT,
        difficulty INTEGER DEFAULT 1,
        clue_count INTEGER DEFAULT 0,
        observation_score INTEGER DEFAULT 0,
        reasoning_score INTEGER DEFAULT 0,
        insight_score INTEGER DEFAULT 0,
        unlocked_locations TEXT DEFAULT '[]',
        completed_milestones TEXT DEFAULT '[]',
        dialogue_progress TEXT DEFAULT '{}',
        clue_states TEXT DEFAULT '{}',
        game_time INTEGER DEFAULT 0,
        metadata TEXT DEFAULT '{}',
        slot INTEGER DEFAULT 0,
        timestamp INTEGER DEFAULT 0,
        payload TEXT DEFAULT '{}',
        created_at TEXT DEFAULT (datetime('now')),
        updated_at TEXT DEFAULT (datetime('now'))
      );

      CREATE INDEX IF NOT EXISTS idx_saves_user_case
        ON game_saves(user_id, case_id, updated_at DESC);

      CREATE TABLE IF NOT EXISTS case_progress (
        id TEXT PRIMARY KEY,
        user_id TEXT NOT NULL,
        case_id TEXT NOT NULL,
        status TEXT DEFAULT 'not_started',
        scenes_completed TEXT DEFAULT '[]',
        clues_found INTEGER DEFAULT 0,
        clues_total INTEGER DEFAULT 0,
        reasoning_chains_completed INTEGER DEFAULT 0,
        observation_stars INTEGER DEFAULT 0,
        reasoning_stars INTEGER DEFAULT 0,
        insight_stars INTEGER DEFAULT 0,
        badges_earned TEXT DEFAULT '[]',
        started_at TEXT DEFAULT (datetime('now')),
        completed_at TEXT,
        updated_at TEXT DEFAULT (datetime('now')),
        UNIQUE(user_id, case_id)
      );
    `);

    // 旧库升级：补 slot/timestamp/payload 三列（SQLite 不支持 ADD COLUMN IF NOT EXISTS，
    // 重复添加会抛错，忽略即可）；随后清理同一 (user_id, slot) 的历史重复行，
    // 最后才能建唯一索引（否则多行 slot=0 会让索引创建失败）。
    for (const col of [
      ['slot', 'INTEGER DEFAULT 0'],
      ['timestamp', 'INTEGER DEFAULT 0'],
      ['payload', "TEXT DEFAULT '{}'"],
    ]) {
      try {
        this.db.exec(`ALTER TABLE game_saves ADD COLUMN ${col[0]} ${col[1]}`);
      } catch (e) {
        // 列已存在
      }
    }
    try {
      this.db.exec(`DELETE FROM game_saves WHERE id NOT IN (
        SELECT id FROM (
          SELECT id, ROW_NUMBER() OVER (PARTITION BY user_id, slot ORDER BY updated_at DESC) AS rn
          FROM game_saves
        ) WHERE rn = 1
      )`);
    } catch (e) {
      // 旧 SQLite 无窗口函数时跳过去重
    }
    this.db.exec(`CREATE UNIQUE INDEX IF NOT EXISTS idx_saves_user_slot ON game_saves(user_id, slot);`);
  }

  // --- Auth ---
  async registerUser({ email, password, username, phone }) {
    const id = crypto.randomUUID();
    const uname = username || email.split('@')[0];
    // 预检：明确区分「邮箱已注册」与「用户名被占用」两种冲突，给出可操作的提示
    const existing = this.db
      .prepare('SELECT email, username FROM profiles WHERE email = ? OR username = ?')
      .get(email, uname);
    if (existing) {
      if (existing.email === email) {
        throw { status: 409, message: '该邮箱已注册，请直接登录或更换邮箱' };
      }
      throw { status: 409, message: '该用户名已被占用，请更换用户名' };
    }
    const hash = hashPassword(password);
    this.db.prepare(
      `INSERT INTO profiles (id, username, email, password_hash, phone, is_guest)
       VALUES (?, ?, ?, ?, ?, 0)`
    ).run(id, uname, email, hash, phone || null);
    // 注册即签发令牌（等价于注册后自动登录）。
    // 不返回令牌会让客户端陷入「自认已登录、却无凭据」的状态：它会按注册用户
    // 去同步云端存档/进度，但请求既无 Authorization 也无 X-Guest-ID，
    // 后端只能回 401「未提供认证令牌」（浏览器控制台一条红字）。
    const token = signJwt({ sub: id, email });
    // refresh_token 与 token 同值：SQLite 模式没有独立续期能力（/api/auth/refresh 回 501），
    // 这里只保持响应形状与 Supabase 一致，客户端会按「不可刷新」处理。
    return { id, username: uname, email, token, refresh_token: token };
  }

  async loginUser({ email, password }) {
    const row = this.db.prepare('SELECT * FROM profiles WHERE email = ?').get(email);
    if (!row || !verifyPassword(password, row.password_hash)) {
      throw { status: 401, message: '邮箱或密码错误' };
    }
    const token = signJwt({ sub: row.id, email: row.email });
    return {
      token,
      refresh_token: token,
      user: { id: row.id, username: row.username, email: row.email },
    };
  }

  async createGuest(guestId, expiresHours) {
    const expires = new Date(Date.now() + (expiresHours || 24) * 3600000).toISOString();
    return { guest_id: guestId, expires_at: expires };
  }

  // --- Saves ---
  // 存档以完整 JSON payload 存储；旧行（无 payload）回退到分列字段组装。
  //
  // 返回形状 = payload 原样平铺 + 服务端信封 `_meta`。客户端 seal_payload 的 checksum
  // 覆盖 payload 自身（canonical JSON），所以这里一个 payload 字段都不能改：
  // 用列值覆盖 timestamp/slot/case_id 会改数值或类型，把 id/user_id/updated_at 混进顶层
  // 会多出键 → 客户端校验和必然不符 → 云端读档/同步被整片判成「存档损坏」。
  // 信封字段（客户端要用的服务端时间/主键/归属）统一放 `_meta`，不参与校验和。
  _rowToSave(row) {
    if (!row) return null;
    let payload = null;
    try {
      const parsed = JSON.parse(row.payload || '{}');
      if (parsed && typeof parsed === 'object' && !Array.isArray(parsed) && Object.keys(parsed).length > 0) {
        payload = parsed;
      }
    } catch (e) {
      // payload 损坏时回退到分列字段
    }
    if (!payload) {
      payload = {
        save_version: row.save_version,
        case_id: row.case_id,
        scene_id: row.scene_id,
        difficulty: row.difficulty,
        clue_count: row.clue_count,
        observation_score: row.observation_score,
        reasoning_score: row.reasoning_score,
        insight_score: row.insight_score,
        unlocked_locations: JSON.parse(row.unlocked_locations || '[]'),
        completed_milestones: JSON.parse(row.completed_milestones || '[]'),
        dialogue_progress: JSON.parse(row.dialogue_progress || '{}'),
        clue_states: JSON.parse(row.clue_states || '{}'),
        game_time: row.game_time,
        metadata: JSON.parse(row.metadata || '{}'),
        slot: row.slot ?? 0,
        timestamp: row.timestamp ?? 0,
      };
    }
    return { ...payload, _meta: saveEnvelope(row) };
  }

  async upsertSave(userId, saveData) {
    const now = new Date().toISOString();
    const slot = Number.isInteger(saveData.slot) ? saveData.slot : 0;
    const existing = this.db
      .prepare('SELECT id FROM game_saves WHERE user_id = ? AND slot = ?')
      .get(userId, slot);

    const id = existing ? existing.id : crypto.randomUUID();
    const json = (v, d) => JSON.stringify(v !== undefined ? v : d);
    const payload = json(saveData, {});

    if (existing) {
      this.db.prepare(`
        UPDATE game_saves SET
          save_version=?, case_id=?, scene_id=?, difficulty=?, clue_count=?,
          observation_score=?, reasoning_score=?, insight_score=?,
          unlocked_locations=?, completed_milestones=?, dialogue_progress=?,
          clue_states=?, game_time=?, metadata=?, slot=?, timestamp=?, payload=?, updated_at=?
        WHERE id=?`)
        .run(
          saveData.save_version || 1, saveData.case_id || '', saveData.scene_id || '', saveData.difficulty || 1,
          saveData.clue_count || 0, saveData.observation_score || 0,
          saveData.reasoning_score || 0, saveData.insight_score || 0,
          json(saveData.unlocked_locations, []), json(saveData.completed_milestones, []),
          json(saveData.dialogue_progress, {}), json(saveData.clue_states, {}),
          saveData.game_time || 0, json(saveData.metadata, {}),
          slot, toEpochSeconds(saveData.timestamp), payload, now, id
        );
    } else {
      this.db.prepare(`
        INSERT INTO game_saves
          (id, user_id, save_version, case_id, scene_id, difficulty, clue_count,
           observation_score, reasoning_score, insight_score,
           unlocked_locations, completed_milestones, dialogue_progress,
           clue_states, game_time, metadata, slot, timestamp, payload, created_at, updated_at)
        VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)`)
        .run(
          id, userId,
          saveData.save_version || 1, saveData.case_id || '', saveData.scene_id || '', saveData.difficulty || 1,
          saveData.clue_count || 0, saveData.observation_score || 0,
          saveData.reasoning_score || 0, saveData.insight_score || 0,
          json(saveData.unlocked_locations, []), json(saveData.completed_milestones, []),
          json(saveData.dialogue_progress, {}), json(saveData.clue_states, {}),
          saveData.game_time || 0, json(saveData.metadata, {}),
          slot, toEpochSeconds(saveData.timestamp), payload, now, now
        );
    }
    return { save_id: id, updated_at: now };
  }

  async listSaves(userId) {
    const rows = this.db.prepare(
      `SELECT id, case_id, slot, scene_id, difficulty, timestamp, updated_at, payload
       FROM game_saves WHERE user_id = ? ORDER BY timestamp DESC LIMIT 20`
    ).all(userId);
    return rows.map((r) => {
      let label = '';
      try { label = (JSON.parse(r.payload || '{}') || {}).label || ''; } catch (e) { label = ''; }
      return {
        id: r.id, case_id: r.case_id, slot: r.slot, scene_id: r.scene_id,
        difficulty: r.difficulty, timestamp: r.timestamp, updated_at: r.updated_at, label,
      };
    });
  }

  async getLatestSave(userId, caseId) {
    let sql = 'SELECT * FROM game_saves WHERE user_id = ?';
    const args = [userId];
    if (caseId) { sql += ' AND case_id = ?'; args.push(caseId); }
    sql += ' ORDER BY timestamp DESC LIMIT 1';
    const row = this.db.prepare(sql).get(...args);
    return this._rowToSave(row);
  }

  async getSaveSlot(userId, slot) {
    const row = this.db.prepare('SELECT * FROM game_saves WHERE user_id = ? AND slot = ?')
      .get(userId, slot);
    return this._rowToSave(row);
  }

  // 删除某槽位，返回是否真的删掉了一行。user_id + slot 双条件：只按 slot 删会删到别人的档。
  async deleteSaveSlot(userId, slot) {
    const info = this.db.prepare('DELETE FROM game_saves WHERE user_id = ? AND slot = ?')
      .run(userId, slot);
    return (info.changes || 0) > 0;
  }

  // --- Progress ---
  _rowToProgress(row) {
    if (!row) return null;
    return {
      case_id: row.case_id,
      status: row.status,
      scenes_completed: JSON.parse(row.scenes_completed || '[]'),
      clues_found: row.clues_found,
      clues_total: row.clues_total,
      reasoning_chains_completed: row.reasoning_chains_completed,
      observation_stars: row.observation_stars,
      reasoning_stars: row.reasoning_stars,
      insight_stars: row.insight_stars,
      badges_earned: JSON.parse(row.badges_earned || '[]'),
      started_at: row.started_at,
      completed_at: row.completed_at,
      updated_at: row.updated_at,
    };
  }

  async getProgress(userId, caseId) {
    const row = this.db
      .prepare('SELECT * FROM case_progress WHERE user_id = ? AND case_id = ?')
      .get(userId, caseId);
    return this._rowToProgress(row);
  }

  async upsertProgress(userId, caseId, updates) {
    const now = new Date().toISOString();
    const existing = this.db
      .prepare('SELECT id FROM case_progress WHERE user_id = ? AND case_id = ?')
      .get(userId, caseId);

    const id = existing ? existing.id : crypto.randomUUID();
    const cols = ['status', 'scenes_completed', 'clues_found', 'clues_total',
      'reasoning_chains_completed', 'observation_stars', 'reasoning_stars',
      'insight_stars', 'badges_earned'];

    if (existing) {
      const sets = cols.map(c => `${c}=?`).join(', ');
      this.db.prepare(`
        UPDATE case_progress SET ${sets}, updated_at=?
        WHERE user_id = ? AND case_id = ?
      `).run(
        ...cols.map(c => {
          const v = updates[c];
          return (c === 'scenes_completed' || c === 'badges_earned') ? JSON.stringify(v !== undefined ? v : []) : (v || 0);
        }),
        now, userId, caseId);
    } else {
      this.db.prepare(`
        INSERT INTO case_progress
          (id, user_id, case_id, status, scenes_completed, clues_found, clues_total,
           reasoning_chains_completed, observation_stars, reasoning_stars, insight_stars,
           badges_earned, started_at, updated_at)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
      `).run(
        id, userId, caseId, updates.status || 'not_started',
        JSON.stringify(updates.scenes_completed || []),
        updates.clues_found || 0, updates.clues_total || 0,
        updates.reasoning_chains_completed || 0,
        updates.observation_stars || 0, updates.reasoning_stars || 0,
        updates.insight_stars || 0, JSON.stringify(updates.badges_earned || []),
        now, now
      );
    }

    const row = this.db
      .prepare('SELECT * FROM case_progress WHERE id = ?')
      .get(id);
    return this._rowToProgress(row);
  }

  async listProgress(userId) {
    const rows = this.db.prepare(
      `SELECT case_id, status, observation_stars, reasoning_stars, insight_stars, badges_earned, completed_at
       FROM case_progress WHERE user_id = ? ORDER BY updated_at DESC`
    ).all(userId);
    return rows.map(r => ({
      case_id: r.case_id, status: r.status,
      observation_stars: r.observation_stars, reasoning_stars: r.reasoning_stars,
      insight_stars: r.insight_stars,
      badges_earned: JSON.parse(r.badges_earned || '[]'),
      completed_at: r.completed_at,
    }));
  }
}

// ============================================================
// Supabase 生产存储 (保留现有逻辑)
// ============================================================
class SupabaseStorage extends StorageAdapter {
  constructor() {
    super();
    const { getSupabaseAdmin, getSupabaseAnon } = require('./supabase');
    // admin client 专用于表读写 + admin API；登录/注册/换 token 一律走独立
    // anon client —— 否则 signInWithPassword 会把用户 session 写进 admin client，
    // 后续所有表请求都带用户 token 以 authenticated 身份执行，而公共表 RLS
    // 全开且无 policy，表现就是 SELECT 静默空、INSERT 报 RLS violation
    // （2026-12-09「登录后存档 500」根因）。
    this.getSupabase = getSupabaseAdmin;
    this.authClient = getSupabaseAnon();
  }

  async registerUser({ email, password, username, phone }) {
    const supabase = this.getSupabase();
    const { data: authData, error: authError } = await supabase.auth.admin.createUser({
      email, password, email_confirm: true,
      user_metadata: { username, phone },
    });
    if (authError) throw { status: 400, message: authError.message };
    await supabase.from('profiles').insert({
      id: authData.user.id,
      username: username || email.split('@')[0],
      email, phone: phone || null, is_guest: false,
    });
    // 注册后立即签发正规 Supabase access_token（走 anon client，理由同 loginUser）：
    // 若沿用本地 signJwt，Supabase 模式下中间件 getUser 验不过 → 注册即 401 → 静默降级游客。
    const { data: sd, error: se } = await this.authClient.auth.signInWithPassword({ email, password });
    if (se) throw { status: 500, message: '账号已创建，但登录会话签发失败，请直接登录' };
    return {
      id: authData.user.id,
      username: username || email.split('@')[0],
      email,
      token: sd.session.access_token,
      refresh_token: sd.session.refresh_token,
    };
  }

  async loginUser({ email, password }) {
    // 密码认证必须走 anon client（this.authClient）：拿 Supabase 签发的 access_token。
    // 若在 admin client 上 signInWithPassword，用户 session 会污染表读写 client，
    // 后续所有 .from() 都以 authenticated 角色 + RLS（无 policy）执行 → 写档报错。
    const { data, error } = await this.authClient.auth.signInWithPassword({ email, password });
    if (error) {
      // bcrypt 失败 → 懒迁移回退：若该邮箱存在 legacy scrypt 哈希，校验通过则
      // 立即升级为 bcrypt 并返回与正常登录一致的响应（见 AGENTS.md「老账号原密码懒迁移」）
      const legacy = await this._tryLegacyLogin({ email, password });
      if (!legacy) throw { status: 401, message: '邮箱或密码错误' };
      return legacy;
    }
    const { data: profile } = await this.getSupabase()
      .from('profiles').select('username, is_guest').eq('id', data.user.id).single();
    return {
      token: data.session.access_token,
      refresh_token: data.session.refresh_token,
      user: { id: data.user.id, username: profile?.username || email.split('@')[0], email: data.user.email },
    };
  }

  // legacy scrypt 回退：校验通过 → 升级 bcrypt + 删 legacy 行 → 返回正常登录响应；
  // 校验失败 / 无 legacy 记录 / 缺 profiles → null（调用方按普通 401 处理）。
  // 升级失败（admin API 不可用等）→ 降级仍允许登录（本地 JWT），legacy 行保留，打 WARN。
  async _tryLegacyLogin({ email, password }) {
    const supabase = this.getSupabase();
    const { data: legacy } = await supabase
      .from('legacy_password_hashes')
      .select('salt_hex, derived_hex')
      .eq('email', email)
      .maybeSingle();
    if (!legacy || !/^[0-9a-f]{32}$/.test(legacy.salt_hex) || !/^[0-9a-f]{128}$/.test(legacy.derived_hex)) {
      return null;
    }
    // 必须复刻 SQLite hashPassword 的字符串 salt 写法（hex 字符串按 UTF-8 参与 scrypt），
    // 若误用 Buffer.from(hex)（少一半字节）算出的 derived 与存量哈希对不上。
    const derived = crypto.scryptSync(password, legacy.salt_hex, 64);
    if (derived.length !== 64) return null;
    if (!crypto.timingSafeEqual(derived, Buffer.from(legacy.derived_hex, 'hex'))) return null;

    const { data: prof } = await supabase
      .from('profiles').select('id, username').eq('email', email).maybeSingle();
    if (!prof) return null;

    try {
      const { error: upErr } = await supabase.auth.admin.updateUserById(prof.id, { password });
      if (upErr) throw new Error(upErr.message);
      await supabase.from('legacy_password_hashes').delete().eq('email', email);
      console.log(`[legacy-auth] upgraded ${email}`);
      // 升级成功：重走一次 bcrypt 登录（走 anon client，理由同 loginUser），
      // 响应与正常登录逐字段一致
      const { data: d2, error: e2 } = await this.authClient.auth.signInWithPassword({ email, password });
      if (!e2) {
        return {
          token: d2.session.access_token,
          refresh_token: d2.session.refresh_token,
          user: { id: d2.user.id, username: prof.username || email.split('@')[0], email: d2.user.email },
        };
      }
      console.error(`[legacy-auth] upgraded but re-login failed ${email}`);
      return null;
    } catch (e) {
      console.warn(`[legacy-auth] upgrade failed ${email}: ${e.message}`);
    }
    // 降级：升级失败仍放行登录（凭证已验真），legacy 行保留待下次重试
    const token = signJwt({ sub: prof.id, email });
    return {
      token,
      refresh_token: token,
      user: { id: prof.id, username: prof.username || email.split('@')[0], email },
    };
  }

  async createGuest(guestId, expiresHours) {
    const expires = new Date(Date.now() + (expiresHours || 24) * 3600000).toISOString();
    return { guest_id: guestId, expires_at: expires };
  }

  // 存档以**完整 JSON payload** 落库（不拆列）：存档里含推理链结论、线索墙图谱、
  // 对话进度等大量结构化字段，拆列保存必然丢数据，读档后进度残缺。
  async upsertSave(userId, saveData) {
    const supabase = this.getSupabase();
    const now = new Date().toISOString();
    const slot = Number.isInteger(saveData.slot) ? saveData.slot : 0;
    const row = {
      user_id: userId,
      case_id: saveData.case_id || '',
      slot,
      save_version: saveData.save_version || 1,
      timestamp: toEpochSeconds(saveData.timestamp),
      payload: saveData,
      updated_at: now,
    };
    const { data, error } = await supabase
      .from('game_saves')
      .upsert(row, { onConflict: 'user_id,slot' })
      .select().single();
    if (error) throw error;
    return { save_id: data.id, updated_at: data.updated_at };
  }

  async listSaves(userId) {
    const supabase = this.getSupabase();
    // 托管库表按 payload jsonb 存储完整存档，没有拆出的 scene_id/difficulty 列，
    // 摘要字段从 payload 里取（payload->> 在 supabase-js 的 select 里取不到值，
    //   统一拉回 payload 后在 Node 侧解析更可靠）。
    const { data, error } = await supabase
      .from('game_saves')
      .select('id, case_id, slot, timestamp, updated_at, payload')
      .eq('user_id', userId).order('timestamp', { ascending: false }).limit(20);
    if (error) throw error;
    return (data || []).map((r) => {
      const p = r.payload || {};
      return {
        id: r.id,
        case_id: r.case_id,
        slot: r.slot,
        scene_id: p.scene_id || '',
        difficulty: Number(p.difficulty ?? 0),
        clue_count: Number(p.clue_count ?? 0),
        timestamp: r.timestamp || 0,
        updated_at: r.updated_at,
        label: p.label || '',
      };
    });
  }

  // 把行展开成客户端可直接消费的存档字典：payload 原样平铺 + 服务端信封 `_meta`
  // （形状与 SQLite 实现的 `_rowToSave` 保持一致；原因见那里的注释）
  _expandSaveRow(row) {
    if (!row) return null;
    const payload = (row.payload && typeof row.payload === 'object' && !Array.isArray(row.payload))
      ? row.payload : {};
    return { ...payload, _meta: saveEnvelope(row) };
  }

  async getLatestSave(userId, caseId) {
    const supabase = this.getSupabase();
    let query = supabase.from('game_saves').select('*')
      .eq('user_id', userId).order('timestamp', { ascending: false }).limit(1);
    if (caseId) query = query.eq('case_id', caseId);
    const { data, error } = await query.maybeSingle();
    if (error) throw error;
    return this._expandSaveRow(data);
  }

  // 按槽位取完整存档（客户端本地缓存丢失后据此恢复）
  async getSaveSlot(userId, slot) {
    const supabase = this.getSupabase();
    const { data, error } = await supabase
      .from('game_saves').select('*')
      .eq('user_id', userId).eq('slot', slot).maybeSingle();
    if (error) throw error;
    return this._expandSaveRow(data);
  }

  // 删除某槽位，返回是否真的删掉了一行（.select('id') 才能拿回被删的行，否则 data 恒为 null）。
  // service_role 绕过 RLS，所以 user_id 过滤必须显式写上，不能删到别人的档。
  async deleteSaveSlot(userId, slot) {
    const supabase = this.getSupabase();
    const { data, error } = await supabase
      .from('game_saves').delete()
      .eq('user_id', userId).eq('slot', slot).select('id');
    if (error) throw error;
    return Array.isArray(data) && data.length > 0;
  }

  async getProgress(userId, caseId) {
    const supabase = this.getSupabase();
    const { data, error } = await supabase
      .from('case_progress').select('*').eq('user_id', userId).eq('case_id', caseId).single();
    if (error) {
      if (error.code === 'PGRST116') return null;
      throw error;
    }
    return data;
  }

  async upsertProgress(userId, caseId, updates) {
    const supabase = this.getSupabase();
    const { data, error } = await supabase.from('case_progress').upsert({
      user_id: userId, case_id: caseId, ...updates, updated_at: new Date().toISOString(),
    }, { onConflict: 'user_id,case_id' }).select().single();
    if (error) throw error;
    return data;
  }

  async listProgress(userId) {
    const supabase = this.getSupabase();
    const { data } = await supabase
      .from('case_progress')
      .select('case_id, status, observation_stars, reasoning_stars, insight_stars, badges_earned, completed_at')
      .eq('user_id', userId).order('updated_at', { ascending: false });
    return data;
  }
}

// ============================================================
// 工厂：按 .env 自动选择后端
// ============================================================
let _storage = null;

// 存储后端判定：local / supabase / auto 三态统一入口。
// getStorage() 与 isLocalMode() 必须共用同一判据 —— 若认证判定与存储后端脱节
// （如 STORAGE_MODE=local 走 SQLite，但 isLocalMode 只看 env URL 返回 false），
// 本地签发的 JWT 会被送去 Supabase getUser 验证而 401（2026-12-09 CI 回归暴露）。
function resolveStorageMode() {
  const mode = (process.env.STORAGE_MODE || 'auto').toLowerCase();
  if (mode === 'local') return 'local';
  if (mode === 'supabase') return 'supabase';
  // auto: 仅当 SUPABASE_URL 和 SERVICE_KEY 均为真实非空值时使用 Supabase
  // （平台注入的 COZE_SUPABASE_* 同样视为已配置 —— 否则托管环境会退回本地
  //   SQLite，沙箱重建后存档连同数据库文件一起消失）
  const url = process.env.SUPABASE_URL || process.env.COZE_SUPABASE_URL;
  const key = process.env.SUPABASE_SERVICE_KEY || process.env.COZE_SUPABASE_SERVICE_ROLE_KEY;
  const configured = !!(url && key && !url.includes('your-project') && !key.includes('your-service'));
  return configured ? 'supabase' : 'local';
}

function getStorage() {
  if (_storage) return _storage;
  const useSupabase = resolveStorageMode() === 'supabase';
  if (useSupabase) {
    console.log('  [storage] 使用 Supabase 后端');
    _storage = new SupabaseStorage();
  } else {
    console.log('  [storage] 使用本地 SQLite 后端（开发/CI 模式）');
    _storage = new SQLiteStorage();
  }
  return _storage;
}

function isLocalMode() {
  return resolveStorageMode() === 'local';
}

// 令牌续期（POST /api/auth/refresh 的后端实现）。
// 只有 Supabase 模式能真正续期：用 anon client 的 refreshSession 换新会话。
// SQLite 模式的 refresh_token 是本地 JWT 哨兵，没有续期能力 → 501（客户端识别为
// 「不可刷新」并走重新登录，而不是当成网络错误反复重试）。
// 失败一律 401 且消息固定，绝不回显/记录 refresh_token 本身。
async function refreshAuthSession(refreshToken) {
  if (isLocalMode()) {
    throw { status: 501, message: '当前存储模式不支持令牌续期，请重新登录' };
  }
  if (!refreshToken || typeof refreshToken !== 'string') {
    throw { status: 401, message: '登录凭证已失效，请重新登录' };
  }
  const { getSupabaseAnon } = require('./supabase');
  let session = null;
  let user = null;
  try {
    const { data, error } = await getSupabaseAnon().auth.refreshSession({ refresh_token: refreshToken });
    if (error || !data || !data.session || !data.session.access_token) {
      throw { status: 401, message: '登录凭证已失效，请重新登录' };
    }
    session = data.session;
    user = data.user || null;
  } catch (e) {
    if (e && e.status) throw e;
    throw { status: 401, message: '登录凭证已失效，请重新登录' };
  }
  return {
    token: session.access_token,
    refresh_token: session.refresh_token || refreshToken,
    expires_at: session.expires_at,
    expires_in: session.expires_in,
    user: { id: (user && user.id) || '', email: (user && user.email) || '' },
  };
}

module.exports = { StorageAdapter, SQLiteStorage, SupabaseStorage, getStorage, isLocalMode, refreshAuthSession, hashPassword, verifyPassword, signJwt };

// 存储实例指纹校验
//
// 背景：沙箱/部署环境重建时平台可能注入新的 COZE_SUPABASE_URL（指向不同
// 托管实例），玩家会看到"存档/账号凭空消失"。本模块在启动时记录实例指纹，
// 实例切换时醒目告警，便于第一时间发现"数据看着像丢了"的真实原因。

const crypto = require('crypto');
const fs = require('fs');
const path = require('path');

const FINGERPRINT_FILE = path.join(__dirname, '..', '..', 'data', 'storage.fingerprint');

function storageUrl() {
  return process.env.SUPABASE_URL || process.env.COZE_SUPABASE_URL || '';
}

// host 脱敏：只保留 URL 的 host（实例名）部分前 24 字符
function hostOf(url) {
  try {
    return new URL(url).host.slice(0, 24) || url;
  } catch (_) {
    return url.slice(0, 24);
  }
}

function hash16(url) {
  return crypto.createHash('sha256').update(url).digest('hex').slice(0, 16);
}

function readFingerprint(file) {
  try {
    return JSON.parse(fs.readFileSync(file, 'utf8'));
  } catch (_) {
    return null;
  }
}

function writeFingerprint(file, data) {
  try {
    fs.writeFileSync(file, JSON.stringify(data, null, 2) + '\n', 'utf8');
  } catch (err) {
    console.error('  [storage-guard] WARN 无法写入指纹文件:', err.message);
  }
}

async function runStorageGuard() {
  const url = storageUrl();
  const now = new Date().toISOString();

  if (!url) {
    console.log('  [storage-guard] 跳过：未配置 SUPABASE_URL/COZE_SUPABASE_URL');
    return;
  }

  const fp = hash16(url);
  const host = hostOf(url);
  const file = FINGERPRINT_FILE;

  if (!fs.existsSync(file)) {
    writeFingerprint(file, { fingerprint: fp, host, first_seen: now, last_seen: now });
    console.log(`  [storage-guard] baseline created fp=${fp} host=${host}`);
  } else {
    const prev = readFingerprint(file);
    if (prev && prev.fingerprint === fp) {
      writeFingerprint(file, { ...prev, last_seen: now });
      console.log(`  [storage-guard] OK fp=${fp}`);
    } else {
      // 实例变化：备份旧文件后写入新基线；只告警，不拒绝启动
      try {
        fs.copyFileSync(file, `${file}.prev`);
      } catch (_) { /* 备份失败不阻塞 */ }
      writeFingerprint(file, { fingerprint: fp, host, first_seen: prev ? prev.first_seen : now, last_seen: now });
      console.error(`  [storage-guard] !!! STORAGE INSTANCE CHANGED old=${prev ? prev.fingerprint : '(unknown)'} new=${fp}`);
    }
  }

  // 只读统计当前库用户数（失败不影响启动）
  try {
    const { Client } = require('pg');
    const db = process.env.PGDATABASE_URL || process.env.DATABASE_URL || process.env.SUPABASE_DB_URL;
    if (!db) throw new Error('未配置 PGDATABASE_URL');
    const client = new Client({ connectionString: db });
    await client.connect();
    try {
      const { rows } = await client.query('SELECT count(*)::int AS n FROM auth.users');
      console.log(`  [storage-guard] auth.users count=${rows[0] ? rows[0].n : 0}`);
    } finally {
      await client.end();
    }
  } catch (err) {
    console.error('  [storage-guard] WARN auth.users count 不可用:', err.message);
  }
}

module.exports = { runStorageGuard, FINGERPRINT_FILE, hash16 };
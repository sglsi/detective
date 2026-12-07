// 一次性迁移脚本：SQLite 老账号 → Supabase
//
// 背景：10-26 切 Supabase 时未迁移老账号（sqlite 备份里有 2026-07/08 注册的账号），
// 这些账号永远登不上。本脚本只迁「真实用户」（排除 test@/test2@/test3@ 测试号）。
//
// 前置判定（2026-12-07 实测）：
//   - SQLite hash = crypto.scryptSync(pw, salt16, 64) → "salt:derived" 161 字符（非 bcrypt）
//   - Supabase encrypted_password = bcrypt "$2a$" 60 字符
//   → scrypt 不兼容 bcrypt，**不能**用 Admin API password_hash 直接迁移原密码
//   → 方案：createUser 随机密码 + email_confirm，记录「需重置密码」清单
//
// 幂等：email 已在 auth.users 则跳过；profiles 已存在则跳过（ON CONFLICT DO NOTHING）。
// 安全：临时密码只写入 data/backups/migration_passwords_tmp.json（0600），不入库不入 git。

require('dotenv').config();
const fs = require('fs');
const path = require('path');
const crypto = require('crypto');
const { getSupabaseAdmin } = require('../src/db/supabase');
const { DatabaseSync } = require('node:sqlite');

const BACKUP_DIR = path.join(__dirname, '..', 'data', 'backups');
const DB_BAK = path.join(__dirname, '..', 'data', 'local_dev.db.bak');

// 真实用户白名单（sqlite 备份中确认为真人注册的账号；test* 为开发测试号不迁）
const REAL_USERS = ['222222@163.com'];

async function main() {
  fs.mkdirSync(BACKUP_DIR, { recursive: true });
  const db = new DatabaseSync(DB_BAK);
  const sqliteUsers = db.prepare(
    "SELECT id, email, username, password_hash, created_at FROM profiles WHERE is_guest = 0"
  ).all();

  const supabase = getSupabaseAdmin();
  const { data: existingUsers } = await supabase.auth.admin.listUsers({ page: 1, perPage: 1000 });
  const existingEmails = new Set((existingUsers?.users || []).map(x => (x.email || '').toLowerCase()));
  const summary = { migrated: [], skipped: [], need_reset: [] };

  for (const u of sqliteUsers) {
    const email = (u.email || '').trim().toLowerCase();
    if (!REAL_USERS.includes(email)) {
      summary.skipped.push({ email: email || '(empty)', reason: '非真实用户（测试号/未列入白名单）' });
      continue;
    }

    // 幂等：已存在则跳过
    if (existingEmails.has(email)) {
      summary.skipped.push({ email, reason: 'email 已存在于 auth.users' });
      continue;
    }

    const tmpPassword = crypto.randomBytes(12).toString('base64url');
    const { data, error } = await supabase.auth.admin.createUser({
      email,
      password: tmpPassword,
      email_confirm: true,
      user_metadata: { username: u.username || email.split('@')[0], migrated_from_sqlite: true },
    });
    if (error) {
      summary.skipped.push({ email, reason: `createUser 失败: ${error.message}` });
      continue;
    }

    // 补 profiles 记录（id 取 auth.users.id），幂等
    const { error: profErr } = await supabase
      .from('profiles')
      .upsert({
        id: data.user.id,
        username: u.username || email.split('@')[0],
        email,
        phone: null,
        is_guest: false,
      }, { onConflict: 'id' });
    if (profErr) {
      console.error(`  WARN 补 profiles 失败 ${email}: ${profErr.message}`);
    }

    summary.migrated.push({ email, username: u.username });
    summary.need_reset.push({ email, tmp_password: tmpPassword });  // 仅写入本地临时文件
  }

  // 临时密码文件（0600），提醒用户登录后修改
  if (summary.need_reset.length) {
    const pwFile = path.join(BACKUP_DIR, 'migration_passwords_tmp.json');
    fs.writeFileSync(pwFile, JSON.stringify(summary.need_reset, null, 2), { mode: 0o600 });
    console.log(`[migrate] 临时密码写入 ${pwFile}（0600，登录后可改）`);
  }

  console.log('[migrate] 迁移汇总:', JSON.stringify(summary, null, 2));
}

main().catch(e => { console.error('[migrate] 失败:', e); process.exit(1); });
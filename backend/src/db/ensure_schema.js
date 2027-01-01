// 启动时校验并幂等建表（仅 Supabase 托管模式）
//
// 背景：migrate.js 在 Supabase 模式下只打印 SQL 提示、不执行，导致托管库
// 长期缺 profiles/case_progress 表；storage.js registerUser 对 profiles
// insert 不检查 error，注册"成功"但用户数据静默不落库，登录后再查不到。
// 本模块在服务监听前校验表存在性，缺失则按迁移文件 DDL 幂等创建。

const { Client } = require('pg');

// 与 migrations/001_initial_schema.sql 保持一致的 DDL（表体部分）。
// 注意：game_saves 使用**当前运行时结构**（payload jsonb 整档、user_id text、
// UNIQUE(user_id,slot)）——001 里的分列结构已随 2026-10 存档演进废弃，
// 见 AGENTS.md「存档持久化」。该表已存在于托管库，此处仅为全新环境兜底。
const DDL = {
  profiles: `
    CREATE TABLE IF NOT EXISTS public.profiles (
      id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
      username TEXT UNIQUE,
      email TEXT,
      phone TEXT,
      avatar_url TEXT,
      is_guest BOOLEAN DEFAULT TRUE,
      guest_expires_at TIMESTAMPTZ,
      created_at TIMESTAMPTZ DEFAULT NOW(),
      updated_at TIMESTAMPTZ DEFAULT NOW()
    );
  `,
  game_saves: `
    CREATE TABLE IF NOT EXISTS public.game_saves (
      id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
      user_id text NOT NULL,
      case_id text NOT NULL DEFAULT '',
      slot integer NOT NULL DEFAULT 0,
      save_version integer NOT NULL DEFAULT 1,
      timestamp bigint NOT NULL DEFAULT 0,
      payload jsonb NOT NULL DEFAULT '{}'::jsonb,
      created_at timestamptz NOT NULL DEFAULT now(),
      updated_at timestamptz NOT NULL DEFAULT now(),
      UNIQUE (user_id, slot)
    );
  `,
  case_progress: `
    CREATE TABLE IF NOT EXISTS public.case_progress (
      id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
      user_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
      case_id TEXT NOT NULL,
      status TEXT DEFAULT 'not_started',
      scenes_completed JSONB DEFAULT '[]',
      clues_found INTEGER DEFAULT 0,
      clues_total INTEGER DEFAULT 0,
      reasoning_chains_completed INTEGER DEFAULT 0,
      observation_stars INTEGER DEFAULT 0,
      reasoning_stars INTEGER DEFAULT 0,
      insight_stars INTEGER DEFAULT 0,
      badges_earned JSONB DEFAULT '[]',
      started_at TIMESTAMPTZ DEFAULT NOW(),
      completed_at TIMESTAMPTZ,
      updated_at TIMESTAMPTZ DEFAULT NOW(),
      UNIQUE(user_id, case_id)
    );
    CREATE INDEX IF NOT EXISTS idx_progress_user_case
      ON public.case_progress(user_id, case_id);
  `,
  // SQLite 时代老账号的 scrypt 哈希（login 懒迁移用）：只存哈希不存明文，
  // 见 AGENTS.md「老账号原密码懒迁移」。表里最多几十行，长期只减不增。
  legacy_password_hashes: `
    CREATE TABLE IF NOT EXISTS public.legacy_password_hashes (
      email text PRIMARY KEY,
      salt_hex text NOT NULL,
      derived_hex text NOT NULL,
      created_at timestamptz NOT NULL DEFAULT now()
    );
  `,
  // 备份记录（每日定时备份 + admin 手工备份），见 AGENTS.md「数据迁移与备份」。
  // 无 policy：RLS 开启后只有 service role / pg 直连可读写。
  db_backups: `
    CREATE TABLE IF NOT EXISTS public.db_backups (
      id bigserial PRIMARY KEY,
      created_at timestamptz NOT NULL DEFAULT now(),
      env text,
      reason text NOT NULL DEFAULT 'scheduled',
      total_rows integer NOT NULL DEFAULT 0,
      md5 text,
      meta jsonb NOT NULL DEFAULT '{}'::jsonb,
      tables jsonb NOT NULL
    );
    ALTER TABLE public.db_backups ENABLE ROW LEVEL SECURITY;
    CREATE INDEX IF NOT EXISTS idx_db_backups_created_at ON public.db_backups (created_at desc);
  `,
};

const REQUIRED = ['profiles', 'game_saves', 'case_progress', 'legacy_password_hashes', 'db_backups'];

function dbUrl() {
  return process.env.PGDATABASE_URL || process.env.DATABASE_URL || process.env.SUPABASE_DB_URL || '';
}

async function tableExists(client, name) {
  const { rows } = await client.query(
    "SELECT 1 FROM information_schema.tables WHERE table_schema='public' AND table_name=$1",
    [name],
  );
  return rows.length > 0;
}

async function ensureSchema() {
  const url = dbUrl();
  if (!url) {
    console.log('  [schema] 跳过：未配置 PGDATABASE_URL/DATABASE_URL/SUPABASE_DB_URL');
    return;
  }
  const client = new Client({ connectionString: url });
  try {
    await client.connect();
  } catch (e) {
    console.error('  [schema] ERROR 数据库连接失败:', e.message);
    return;
  }
  try {
    for (const name of REQUIRED) {
      try {
        const exists = await tableExists(client, name);
        if (exists) {
          console.log(`  [schema] exists ${name}`);
          continue;
        }
        await client.query(DDL[name]);
        console.log(`  [schema] created ${name}`);
      } catch (e) {
        console.error(`  [schema] ERROR ${name}:`, e.message);
      }
    }
  } finally {
    try { await client.end(); } catch (e) { /* 连接已失效则忽略 */ }
  }
}

module.exports = { ensureSchema };
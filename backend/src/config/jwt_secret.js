// JWT 密钥解析 — 唯一来源，不要在其他文件里再写 process.env.JWT_SECRET。
//
// 规则：
//   local 模式（SQLite）+ 非 development + 未注入 JWT_SECRET
//     → 直接抛错，由 server.js 在监听前捕获并 exit(1)。
//     仓库里公开的兜底密钥不能用来签发票据，否则任何人都能伪造 token。
//   Supabase 模式 + 未注入
//     → 只 WARN：该模式下令牌校验走 supabase.auth.getUser()，本地密钥不参与验签。
//   development
//     → 沿用开发兜底值，不阻断本地开发与 CI。

const DEV_FALLBACK_SECRET = 'dev_local_secret_change_me_in_production';

// 与 db/storage.js 的 resolveStorageMode 保持同一判据；
// 此处独立实现是为了避免 config ← db 的循环依赖。
function resolveStorageMode() {
  const mode = (process.env.STORAGE_MODE || 'auto').toLowerCase();
  if (mode === 'local') return 'local';
  if (mode === 'supabase') return 'supabase';
  const url = process.env.SUPABASE_URL || process.env.COZE_SUPABASE_URL;
  const key = process.env.SUPABASE_SERVICE_KEY || process.env.COZE_SUPABASE_SERVICE_ROLE_KEY;
  const configured = !!(url && key && !url.includes('your-project') && !key.includes('your-service'));
  return configured ? 'supabase' : 'local';
}

let _warned = false;

function getJwtSecret() {
  const explicit = process.env.JWT_SECRET || process.env.SUPABASE_JWT_SECRET;
  if (explicit) return explicit;

  const mode = resolveStorageMode();
  const env = process.env.NODE_ENV || 'development';

  if (mode === 'local' && env !== 'development') {
    throw new Error(
      '[auth] FATAL 未注入 JWT_SECRET：当前 STORAGE_MODE 解析为 local、NODE_ENV=' + env +
      '，拒绝用内置开发密钥签发票据（仓库内公开，任何人都能伪造 token）。\n' +
      '        修复：export JWT_SECRET=$(openssl rand -hex 32) 后重启；\n' +
      '        或改用托管库：export STORAGE_MODE=supabase 并注入 SUPABASE_URL/SERVICE_KEY。'
    );
  }

  if (mode === 'supabase' && !_warned) {
    _warned = true;
    console.warn('  [auth] WARN 未注入 JWT_SECRET：Supabase 模式下令牌校验走 auth.getUser，' +
      '本地密钥不参与验签，已降级使用开发默认值（不影响鉴权安全性）。');
  }

  return DEV_FALLBACK_SECRET;
}

module.exports = { getJwtSecret, resolveStorageMode, DEV_FALLBACK_SECRET };

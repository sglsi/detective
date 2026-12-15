// JWT 认证中间件
//
// 支持两种 token 来源：
//   1. 本地模式（SQLite）：后端用 JWT_SECRET 签发并验证（jsonwebtoken）
//   2. Supabase 模式：验证 Supabase Auth 签发的 access_token —— 本地没有 Supabase
//      项目的 JWT secret，无法验签，改用官方受信接口 supabase.auth.getUser(token)
//      做实质校验（每次一个轻量网络往返；登录/归档场景频率低，可接受）
//
// 两种方式最终都得到 userId（payload.sub / auth.users.id）。
// 游客模式：从请求头 X-Guest-ID 提取 guestId，不要求 token。

const jwt = require('jsonwebtoken');
const { isLocalMode } = require('../db/storage');
const { getSupabaseAnon } = require('../db/supabase');
const { getJwtSecret } = require('../config/jwt_secret');

function _secret() {
  // 统一解析（local + 非 development 未注入 JWT_SECRET 时抛错；启动期已由 server.js 拦下）
  return getJwtSecret();
}

async function authRequired(req, res, next) {
  const authHeader = req.headers.authorization;

  // 游客模式：允许通过 X-Guest-ID 访问（受限接口）
  const guestId = req.headers['x-guest-id'];
  if (guestId && !authHeader) {
    req.guestId = guestId;
    req.isGuest = true;
    req.userId = `guest:${guestId}`;
    return next();
  }

  if (!authHeader || !authHeader.startsWith('Bearer ')) {
    return res.status(401).json({ error: '未提供认证令牌' });
  }

  const token = authHeader.split(' ')[1];

  try {
    if (isLocalMode()) {
      const decoded = jwt.verify(token, _secret());
      req.userId = decoded.sub || decoded.user_id;
      req.userEmail = decoded.email;
      req.isGuest = false;
      return next();
    }
    // Supabase 模式：登录返回的 access_token 必须经 Supabase Auth 验证，
    // 不能拿本地 fallback 密钥验签（否则登录后所有带 token 的请求全 401，
    // 客户端被静默降级为游客 —— 2026-12-09 222222 账号"登录成功却以游客存档"根因）。
    const { data, error } = await getSupabaseAnon().auth.getUser(token);
    if (error || !data.user) {
      return res.status(401).json({ error: '认证令牌无效或已过期' });
    }
    req.userId = data.user.id;
    req.userEmail = data.user.email;
    req.isGuest = false;
    next();
  } catch (err) {
    return res.status(401).json({ error: '认证令牌无效或已过期' });
  }
}

// 游客模式：从请求头中提取 guest_id
function guestMiddleware(req, res, next) {
  const guestId = req.headers['x-guest-id'];
  if (guestId) {
    req.guestId = guestId;
    req.isGuest = true;
  } else {
    req.isGuest = false;
  }
  next();
}

// 导出 getSecret 供 /api/auth/me 的"静默校验"复用同一密钥来源，
// 避免两处各自读环境变量而漂移。
module.exports = { authRequired, guestMiddleware, getSecret: _secret };

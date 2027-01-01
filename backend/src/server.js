// 维多利亚伦敦探案项目 — 后端 API 服务器入口
// Godot 客户端通过 RESTful API 与此服务通信

require('dotenv').config();

const express = require('express');
const cors = require('cors');
const helmet = require('helmet');
const morgan = require('morgan');
const rateLimit = require('express-rate-limit');

const authRoutes = require('./routes/auth');
const saveRoutes = require('./routes/saves');
const progressRoutes = require('./routes/progress');
const healthRoutes = require('./routes/health');
const editorRoutes = require('./routes/editor');
const evaluateRoutes = require('./routes/evaluate');

const app = express();
const PORT = process.env.PORT || 3000;

// ===== 中间件 =====
app.use(helmet());
app.use(cors({
  origin: '*',  // Godot HTTPRequest 跨域
  // DELETE 必须在内：/api/saves/slot/:slot 删除接口（跨域时预检会问）
  methods: ['GET', 'POST', 'PUT', 'DELETE'],
  // X-Guest-ID 必须在内：游客身份就是靠这个头传的，缺了它浏览器预检直接把请求拦在门外
  allowedHeaders: ['Content-Type', 'Authorization', 'X-Guest-ID', 'X-Admin-Token'],
}));
app.use(morgan('dev'));

// 管理接口必须在全局 express.json(1mb) 之前挂：db-import 的 body 是一整份备份 JSON，
// 需要独立放宽到 16mb；且挂在限流器之前，避免大流量导入消耗玩家配额。
app.use('/api/admin', express.json({ limit: '16mb' }), require('./routes/admin_ops'));

app.use(express.json({ limit: '1mb' }));

// 只信任最近一跳代理（容器内的 proxy_server.py）：req.ip 取 X-Forwarded-For 的最后一跳，
// 否则 Web 端所有玩家在限流器眼里都是 127.0.0.1，共享同一个 200/15min 预算。
// 必须是 1 而不是 true —— true 会让客户端自带的 X-Forwarded-For 被采信，限流可直接绕过。
app.set('trust proxy', 1);

// 速率限制（/api/health 不消耗预算：客户端 30s 一次的连通性探测不该把玩家预算吃光，
// 因此健康检查路由挂在限流器之前）
const limiter = rateLimit({
  windowMs: 15 * 60 * 1000, // 15分钟
  max: 200,                  // 最多200次请求
  message: { error: '请求过于频繁，请稍后再试' },
});
app.use('/api/health', healthRoutes);
app.use('/api/', limiter);

// ===== 路由 =====
app.use('/api/auth', authRoutes);
app.use('/api/saves', saveRoutes);
app.use('/api/progress', progressRoutes);
app.use('/api/editor', editorRoutes);
app.use('/api/evaluate', evaluateRoutes);

// ===== 404 =====
app.use((req, res) => {
  res.status(404).json({ error: '接口不存在' });
});

// ===== 错误处理 =====
app.use((err, req, res, next) => {
  console.error('[Error]', err.message);
  res.status(err.status || 500).json({
    error: process.env.NODE_ENV === 'development' ? err.message : '服务器内部错误',
  });
});

// ===== 启动 =====
async function startServer() {
  // 监听前先校验 JWT 密钥：local 模式 + 非 development 且未注入 JWT_SECRET 时拒绝启动，
  // 而不是静默用仓库里公开的兜底密钥签发 token（任何人都能伪造）。
  try {
    require('./config/jwt_secret').getJwtSecret();
  } catch (err) {
    console.error(err.message);
    process.exit(1);
  }

  // 监听前先做数据库防丢失加固（失败不中断启动）：
  // 1. 幂等建表 —— 托管库缺 profiles/case_progress 时按迁移 DDL 补齐，
  //    否则注册"成功"但用户数据静默不落库（storage.js 不检查 insert error）。
  // 2. 存储实例指纹 —— 沙箱重建换实例时醒目告警，避免"数据凭空消失"误判。
  try {
    await require('./db/ensure_schema').ensureSchema();
  } catch (err) {
    console.error('  [schema] WARN 校验失败（继续启动）:', err.message);
  }
  try {
    await require('./db/storage_guard').runStorageGuard();
  } catch (err) {
    console.error('  [storage-guard] WARN 校验失败（继续启动）:', err.message);
  }
  try {
    require('./jobs/db_backup_job').startDbBackupJob();
  } catch (err) {
    console.error('  [db-backup-job] WARN 启动失败（继续启动）:', err.message);
  }

  app.listen(PORT, '0.0.0.0', () => {
    console.log('='.repeat(50));
    console.log('  维多利亚伦敦探案 — 后端 API 服务');
    console.log('='.repeat(50));
    console.log(`  地址: http://0.0.0.0:${PORT}`);
    console.log(`  环境: ${process.env.NODE_ENV || 'development'}`);
    console.log(`  Supabase: ${process.env.SUPABASE_URL || process.env.COZE_SUPABASE_URL ? '已配置' : '未配置'}`);
    // 提前初始化存储层：既能在启动日志里看清实际落到托管库还是本地 SQLite，
    // 也能让凭据缺失在启动阶段就暴露，而不是等到玩家第一次存档才 500。
    try {
      require('./db/storage').getStorage();
    } catch (err) {
      console.error('  [storage] 初始化失败:', err.message);
    }
    console.log('='.repeat(50));
  });
}

startServer();

module.exports = app;

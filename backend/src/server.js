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
  methods: ['GET', 'POST', 'PUT', 'DELETE'],
  allowedHeaders: ['Content-Type', 'Authorization'],
}));
app.use(morgan('dev'));
app.use(express.json({ limit: '1mb' }));

// 速率限制
const limiter = rateLimit({
  windowMs: 15 * 60 * 1000, // 15分钟
  max: 200,                  // 最多200次请求
  message: { error: '请求过于频繁，请稍后再试' },
});
app.use('/api/', limiter);

// ===== 路由 =====
app.use('/api/health', healthRoutes);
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

// 【临时诊断路由】线上 5000 静态服务连不上的排查用（2026-12-31），定位后立刻删除本文件
// 与 server.js 里对它的挂载。只读：仅拼接固定路径的日志文件与 ps/ss 输出，不接收参数、不执行任意命令。
const express = require('express');
const fs = require('fs');
const { execFileSync } = require('child_process');

const router = express.Router();

const DIAG_FILE = '/tmp/coze-deploy-diag.txt';
const WEB_LOG = '/tmp/coze-deploy-web.log';
const BACKEND_LOG = '/tmp/coze-deploy-backend.log';

// 诊断文本会暴露在公网（无需登录），把形似凭据的值打码后再输出
function redact(text) {
  return String(text).replace(/^([^=\n]*(KEY|TOKEN|SECRET|PASSWORD|DATABASE_URL)[^=\n]*)=.*$/gim, '$1=<redacted>');
}

function tail(file, lines) {
  try {
    return redact(fs.readFileSync(file, 'utf8').split('\n').slice(-lines).join('\n'));
  } catch (err) {
    return `(读取失败: ${err.message})`;
  }
}

function run(cmd, args) {
  try {
    return execFileSync(cmd, args, { timeout: 3000, encoding: 'utf8' });
  } catch (err) {
    return `(执行失败: ${cmd} ${args.join(' ')} -> ${err.message})`;
  }
}

router.get('/', (req, res) => {
  const out = [
    '===== /tmp/coze-deploy-diag.txt =====',
    tail(DIAG_FILE, 500),
    '===== ps aux =====',
    run('ps', ['aux']),
    '===== ss -ltnp =====',
    run('ss', ['-ltnp']),
    '===== /tmp/coze-deploy-web.log (tail 50) =====',
    tail(WEB_LOG, 50),
    '===== /tmp/coze-deploy-backend.log (tail 50) =====',
    tail(BACKEND_LOG, 50),
  ].join('\n');
  res.type('text/plain; charset=utf-8').send(out);
});

module.exports = router;

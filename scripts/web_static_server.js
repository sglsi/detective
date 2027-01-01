#!/usr/bin/env node
'use strict';

// 纯 Node（零第三方依赖）等价实现 proxy_server.py。
// 部署运行时只允许声明一个（nodejs-24），python3 不再是部署依赖；
// 本地预览（coze-preview-run.sh）仍走 proxy_server.py，两边行为保持一致。
//
//   /api/*  → 反向代理到 BACKEND_URL（默认 http://127.0.0.1:3000）
//   /kb/*   → 外部化知识库静态目录（仅扁平文件名，拒绝路径穿越）
//   其他    → 静态文件（MIME 映射与 python 版一致；未知路径就是 404，无 SPA 回退）
//   / 与 /index.html → 302 到 /index.html?v=<pck 构建戳>（绕开浏览器缓存的旧入口）

const http = require('http');
const fs = require('fs');
const path = require('path');

const PROJECT_DIR = path.resolve(__dirname, '..');
const BACKEND = (process.env.BACKEND_URL || 'http://127.0.0.1:3000').replace(/\/+$/, '');
const PROXY_TIMEOUT_MS = 30000;

const MIME = {
  '.html': 'text/html; charset=utf-8',
  '.js': 'text/javascript',
  '.mjs': 'text/javascript',
  '.css': 'text/css',
  '.json': 'application/json',
  '.png': 'image/png',
  '.jpg': 'image/jpeg',
  '.jpeg': 'image/jpeg',
  '.webp': 'image/webp',
  '.ico': 'image/x-icon',
  '.svg': 'image/svg+xml',
  '.wasm': 'application/wasm',
};

// python 版 guess_type 未命中自定义表时会落到 mimetypes.guess_type，
// 这里补一张常见扩展名的兜底表（web_build 里的 png/js/html/wasm/pck 已在上表覆盖）
const FALLBACK_MIME = {
  '.txt': 'text/plain',
  '.xml': 'application/xml',
  '.pdf': 'application/pdf',
  '.mp3': 'audio/mpeg',
  '.mp4': 'video/mp4',
  '.webm': 'video/webm',
  '.ogg': 'audio/ogg',
  '.wav': 'audio/x-wav',
  '.woff': 'font/woff',
  '.woff2': 'font/woff2',
  '.ttf': 'font/ttf',
  '.otf': 'font/otf',
  '.zip': 'application/zip',
  '.tar': 'application/x-tar',
  '.md': 'text/markdown',
  '.csv': 'text/csv',
  '.htm': 'text/html',
  '.gif': 'image/gif',
  '.bmp': 'image/bmp',
  '.avif': 'image/avif',
  '.apng': 'image/apng',
  '.webmanifest': 'application/manifest+json',
  '.jsonld': 'application/ld+json',
};

const BUILD_STAMP_RE = /mainPack['"]?\s*:\s*['"]index\.pck\?v=([^'"]+)/;

// 请求头白名单与 python 版一致。X-Guest-ID 必须透传：它是游客存档的归属键，
// 漏掉后端只认令牌 → 游客请求一律 401。
const FORWARD_REQUEST_HEADERS = [
  'content-type',
  'authorization',
  'accept',
  'x-guest-id',
  // 管理接口鉴权头（/api/admin/*），漏掉它经 5000 反代的 admin 请求一律 401
  'x-admin-token',
  'access-control-request-method',
  'access-control-request-headers',
];
const FORWARD_RESPONSE_HEADERS = [
  'content-type',
  'access-control-allow-origin',
  'access-control-allow-methods',
  'access-control-allow-headers',
  'access-control-allow-credentials',
  'authorization',
];

let ROOT = process.cwd();
let KB_DIR = process.env.KB_DIR || path.join(PROJECT_DIR, 'godot_project', 'data', 'knowledge', 'kb');

function parseArgs(argv) {
  const out = { port: 8080, directory: null, kbDir: null };
  for (let i = 0; i < argv.length; i++) {
    const a = argv[i];
    if (a === '--port') out.port = parseInt(argv[++i], 10);
    else if (a === '--directory') out.directory = argv[++i];
    else if (a === '--kb-dir') out.kbDir = argv[++i];
  }
  return out;
}

function guessType(filePath) {
  const ext = path.extname(filePath).toLowerCase();
  return MIME[ext] || FALLBACK_MIME[ext] || 'application/octet-stream';
}

// 每个响应都带：Cache-Control: no-store + Access-Control-Allow-Origin（兜底）
function finishHeaders(res) {
  res.setHeader('Cache-Control', 'no-store');
  if (!res.getHeader('Access-Control-Allow-Origin')) {
    res.setHeader('Access-Control-Allow-Origin', '*');
  }
}

// 与 http.server.BaseHTTPRequestHandler.responses / error_message_format 对齐，
// 保证错误页与 python 版逐字节一致
const ERROR_EXPLAIN = {
  400: 'Bad request syntax or unsupported method',
  404: 'Nothing matches the given URI',
  500: 'Server got itself in trouble',
  501: 'Server does not support this operation',
};

function errorBody(code, message) {
  const explain = ERROR_EXPLAIN[code] || '';
  return '<!DOCTYPE HTML>\n<html lang="en">\n    <head>\n        <meta charset="utf-8">\n'
    + '        <title>Error response</title>\n    </head>\n    <body>\n'
    + '        <h1>Error response</h1>\n'
    + `        <p>Error code: ${code}</p>\n`
    + `        <p>Message: ${message}.</p>\n`
    + `        <p>Error code explanation: ${code} - ${explain}.</p>\n`
    + '    </body>\n</html>\n';
}

function sendError(res, code, message, headOnly) {
  const body = Buffer.from(errorBody(code, message), 'utf-8');
  finishHeaders(res);
  res.writeHead(code, {
    'Content-Type': 'text/html;charset=utf-8',
    'Content-Length': body.length,
  });
  res.end(headOnly ? undefined : body);
}

function buildStamp() {
  try {
    const fd = fs.openSync(path.join(ROOT, 'index.html'), 'r');
    try {
      const buf = Buffer.alloc(65536);
      const n = fs.readSync(fd, buf, 0, 65536, 0);
      const m = BUILD_STAMP_RE.exec(buf.subarray(0, n).toString('utf-8'));
      if (m) return m[1];
    } finally {
      fs.closeSync(fd);
    }
    return String(Math.floor(fs.statSync(path.join(ROOT, 'index.html')).mtimeMs / 1000));
  } catch (e) {
    return '0';
  }
}

function safeDecode(s) {
  try {
    return decodeURIComponent(s);
  } catch (e) {
    return s;
  }
}

function serveKb(req, res, urlPath, headOnly) {
  const rel = safeDecode(urlPath.split('?')[0]).slice('/kb/'.length);
  if (!rel || rel.includes('/') || rel.includes('\\') || rel.includes('..')) {
    return sendError(res, 404, 'Not Found', headOnly);
  }
  const full = path.join(KB_DIR, rel);
  let data;
  try {
    if (!fs.statSync(full).isFile()) throw new Error('not a file');
    data = fs.readFileSync(full);
  } catch (e) {
    if (e.code === 'ENOENT' || e.message === 'not a file') {
      return sendError(res, 404, 'Knowledge base file not found', headOnly);
    }
    return sendError(res, 500, `Read error: ${e.message}`, headOnly);
  }
  finishHeaders(res);
  res.writeHead(200, {
    'Content-Type': 'application/json; charset=utf-8',
    'Content-Length': data.length,
  });
  res.end(headOnly ? undefined : data);
}

function listDirectory(res, dirPath, urlPath) {
  let entries;
  try {
    entries = fs.readdirSync(dirPath, { withFileTypes: true });
  } catch (e) {
    return sendError(res, 500, `Read error: ${e.message}`, false);
  }
  const display = urlPath.split('?')[0];
  const rows = entries.map((e) => {
    const name = e.name + (e.isDirectory() ? '/' : '');
    return `<li><a href="${encodeURIComponent(e.name)}${e.isDirectory() ? '/' : ''}">${name}</a></li>`;
  }).join('\n');
  const html = '<!DOCTYPE html>\n<html>\n<head>\n<meta charset="utf-8">\n'
    + `<title>Directory listing for ${display}</title>\n</head>\n<body>\n`
    + `<h1>Directory listing for ${display}</h1>\n<hr>\n<ul>\n${rows}\n</ul>\n<hr>\n</body>\n</html>\n`;
  const body = Buffer.from(html, 'utf-8');
  finishHeaders(res);
  res.writeHead(200, {
    'Content-Type': 'text/html; charset=utf-8',
    'Content-Length': body.length,
  });
  res.end(body);
}

function serveStatic(req, res, urlPath, headOnly) {
  const clean = safeDecode(urlPath.split('?')[0].split('#')[0]);
  const parts = clean.split('/').filter((w) => w && w !== '.' && w !== '..' && !w.includes('\\'));
  const full = path.resolve(ROOT, ...parts);
  if (full !== ROOT && !full.startsWith(ROOT + path.sep)) {
    return sendError(res, 404, 'File not found', headOnly);
  }

  let st;
  try {
    st = fs.statSync(full);
  } catch (e) {
    return sendError(res, 404, 'File not found', headOnly);
  }

  if (st.isDirectory()) {
    const [p, q] = urlPath.split('?');
    if (!p.endsWith('/')) {
      finishHeaders(res);
      res.writeHead(301, { Location: p + '/' + (q ? '?' + q : ''), 'Content-Length': 0 });
      return res.end();
    }
    for (const idx of ['index.html', 'index.htm']) {
      const f = path.join(full, idx);
      try {
        if (fs.statSync(f).isFile()) return serveFile(req, res, f, headOnly);
      } catch (e) { /* 继续找下一个 */ }
    }
    return listDirectory(res, full, urlPath);
  }

  return serveFile(req, res, full, headOnly);
}

function serveFile(req, res, filePath, headOnly) {
  let st;
  try {
    st = fs.statSync(filePath);
  } catch (e) {
    return sendError(res, 404, 'File not found', headOnly);
  }
  const mtimeSec = Math.floor(st.mtimeMs / 1000);
  const lastModified = new Date(mtimeSec * 1000).toUTCString();

  const ims = req.headers['if-modified-since'];
  if (ims) {
    const since = Date.parse(ims);
    if (!Number.isNaN(since) && mtimeSec <= Math.floor(since / 1000)) {
      finishHeaders(res);
      res.writeHead(304, { 'Last-Modified': lastModified });
      return res.end();
    }
  }

  finishHeaders(res);
  res.writeHead(200, {
    'Content-Type': guessType(filePath),
    'Content-Length': st.size,
    'Last-Modified': lastModified,
  });
  if (headOnly) return res.end();
  const stream = fs.createReadStream(filePath);
  stream.on('error', () => res.destroy());
  stream.pipe(res);
}

function proxyApi(req, res) {
  const hasLength = req.headers['content-length'] !== undefined;
  const wantLen = hasLength ? (parseInt(req.headers['content-length'], 10) || 0) : 0;
  const chunks = [];
  req.on('data', (c) => chunks.push(c));
  req.on('error', () => res.destroy());
  req.on('end', () => {
    // 与 python 版一致：没有 Content-Length 时不转发请求体
    const body = hasLength ? Buffer.concat(chunks).subarray(0, wantLen) : null;

    const headers = { 'content-length': body ? body.length : 0 };
    for (const h of FORWARD_REQUEST_HEADERS) {
      if (req.headers[h] !== undefined) headers[h] = req.headers[h];
    }
    // 覆盖客户端自带的 XFF：后端 trust proxy=1 只信最近一跳，
    // 否则伪造 XFF 就能每次换一个限流桶，200/15min 形同虚设。
    const remote = (req.socket.remoteAddress || 'unknown').replace(/^::ffff:/, '');
    headers['x-forwarded-for'] = remote;

    let target;
    try {
      target = new URL(BACKEND + req.url);
    } catch (e) {
      return sendProxyError(res, e);
    }

    const upstream = http.request({
      hostname: target.hostname,
      port: target.port || 80,
      path: target.pathname + target.search,
      method: req.method,
      headers,
      timeout: PROXY_TIMEOUT_MS,
    }, (ur) => {
      const parts = [];
      ur.on('data', (c) => parts.push(c));
      ur.on('end', () => {
        const rbody = Buffer.concat(parts);
        const status = ur.statusCode || 502;
        finishHeaders(res);
        if (status >= 400) {
          // python 版对 HTTPError 只回状态码 + CORS + Content-Length（不转发 Content-Type）
          res.writeHead(status, { 'Content-Length': rbody.length });
          return res.end(rbody);
        }
        const out = { 'Content-Length': rbody.length };
        for (const h of FORWARD_RESPONSE_HEADERS) {
          if (ur.headers[h] !== undefined) out[h] = ur.headers[h];
        }
        res.writeHead(status, out);
        res.end(rbody);
      });
      ur.on('error', (e) => sendProxyError(res, e));
    });

    upstream.on('timeout', () => upstream.destroy(new Error('timeout after 30000ms')));
    upstream.on('error', (e) => sendProxyError(res, e));
    if (body && body.length) upstream.write(body);
    upstream.end();
  });
}

function sendProxyError(res, e) {
  if (res.headersSent) return res.destroy();
  const msg = (e && e.message) ? e.message : String(e);
  const body = Buffer.from(`{"error":"后端代理失败: ${msg}"}`, 'utf-8');
  finishHeaders(res);
  res.writeHead(502, {
    'Content-Type': 'application/json',
    'Content-Length': body.length,
  });
  res.end(body);
}

const args = parseArgs(process.argv.slice(2));
if (!args.directory) {
  console.error('用法: node scripts/web_static_server.js --port 5000 --directory godot_project/web_build [--kb-dir DIR]');
  process.exit(2);
}
ROOT = path.resolve(args.directory);
if (args.kbDir) KB_DIR = path.resolve(args.kbDir);

const server = http.createServer((req, res) => {
  const urlPath = req.url || '/';
  const method = req.method;
  const headOnly = method === 'HEAD';

  if (method === 'GET' || method === 'HEAD') {
    if (method === 'GET' && urlPath.startsWith('/api/')) return proxyApi(req, res);
    if (urlPath.startsWith('/kb/')) return serveKb(req, res, urlPath, headOnly);
    if (method === 'GET' && (urlPath === '/' || urlPath === '/index.html' || urlPath.startsWith('/index.html?'))) {
      const q = urlPath.includes('?') ? urlPath.slice(urlPath.indexOf('?') + 1) : '';
      const v = new URLSearchParams(q).get('v') || '';
      const stamp = buildStamp();
      if (v !== stamp) {
        finishHeaders(res);
        res.writeHead(302, { Location: `/index.html?v=${stamp}` });
        return res.end();
      }
    }
    return serveStatic(req, res, urlPath, headOnly);
  }

  if (['POST', 'PUT', 'DELETE', 'OPTIONS'].includes(method)) {
    if (urlPath.startsWith('/api/')) return proxyApi(req, res);
    return sendError(res, 501, `Unsupported method ('${method}')`, false);
  }

  return sendError(res, 501, `Unsupported method ('${method}')`, false);
});

server.listen(args.port, '0.0.0.0', () => {
  console.log(`[Proxy Server] Serving ${ROOT} on 0.0.0.0:${args.port}`);
  console.log(`[Proxy Server] /api/* → ${BACKEND}`);
  console.log(`[Proxy Server] /kb/* → ${KB_DIR}`);
  console.log('[Proxy Server] runtime: node (web_static_server.js)');
});

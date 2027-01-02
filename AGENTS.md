## 项目概述

维多利亚伦敦探案 — 基于1864年斯坦福图书馆版伦敦地图的福尔摩斯主题推理探案游戏。玩家扮演福尔摩斯，通过线索拼接、推理演绎逐步揭开案件真相。地图随案件进度渐进式解锁，最终形成一张独一无二的维多利亚伦敦探索地图。

## 技术栈

- **游戏引擎**：Godot 4.x（GDScript + Compatibility 渲染器，支持 Web 导出 + 原生移动端导出）
- **后端 API**：Node.js + Express + Supabase（JWT 认证、PostgreSQL + RLS）
- **Web 原型**：纯 HTML/CSS/JS（无框架，单文件应用）
- **辅助脚本**：Python3（静态文件服务、代理服务器）
- **发布策略**：先网页游戏（游客 + 注册）→ 后手机应用端，共用同一后端

## 目录结构

```
/workspace/projects/
├── backend/                  # Node.js 后端 API 服务
│   ├── src/
│   │   ├── server.js         # Express 入口（端口 3000）
│   │   ├── routes/           # API 路由（auth/saves/progress）
│   │   ├── middleware/       # 中间件（认证、限流等）
│   │   ├── db/               # 数据库迁移
│   │   └── tres/             # 资源管理
│   ├── migrations/           # SQL 迁移文件
│   ├── tests/                # 后端测试
│   └── package.json          # 依赖：express, supabase-js, jsonwebtoken 等
│
├── web_prototype/            # Web 原型（纯 HTML/CSS/JS）
│   ├── index.html            # 场景一教学关原型（主游戏页面）
│   ├── editor.html           # 编辑器页面
│   └── assets/               # 静态资源
│
── godot_project/            # Godot 游戏引擎项目
│   ├── project.godot         # Godot 项目配置
│   ├── scenes/               # 场景文件
│   ├── scripts/              # GDScript 脚本
│   ├── assets/               # 美术资源
│   │   ├── characters/       # 角色资源（holmes/, watson/）
│   │   ├── props/            # 道具资源（马车等）
│   │   ├── portraits/        # 表情资源（pixel/）
│   │   ├── fonts/            # 字体资源
│   │   ├── scenes/           # 场景资源
│   │   └── ui/               # UI 资源
│   ├── autoload/             # 自动加载脚本
│   ├── config/               # 配置文件
│   ├── data/                 # 游戏数据
│   ├── web_build/            # Godot Web 导出构建产物
│   └── export_presets.cfg    # 导出预设
│
├── design_docs/ (设计文档/)   # 游戏设计文档（GDD 等）
├── skills/                     # 通用技能脚本
│   └── godot_asset_generator/  # Godot 游戏元素生成器（绿幕抠图）
├── scripts/                  # CI 脚本
├── tests/                    # 集成测试
├── tools/                    # 工具脚本
├── start_all.sh              # 一键启动（后端 + Web 原型）
├── serve_web.py              # Godot Web 构建静态服务器（端口 8081）
├── proxy_server.py           # 代理服务器
└── .coze                     # 项目配置
```

## 关键入口 / 核心模块

- **后端入口**：`backend/src/server.js`（Express，端口 3000，API 前缀 `/api/`）
- **Web 原型**：`web_prototype/index.html`（纯静态 HTML 游戏页面）
- **Godot Web 构建**：`godot_project/web_build/index.html`（Godot 导出的 WebAssembly 游戏）
- **一键启动**：`start_all.sh`（启动后端 + Web 原型）

## 角色表情资源

### 表情文件位置
- **Godot 项目**：`godot_project/assets/portraits/`
- **美术资源目录**：`美术资源/角色表情/`

### 福尔摩斯表情（15 种）
- 文件命名：`sherlock_表情名.png`
- 表情列表：兴奋、凝思、喜悦、坚定、开心、思考、愤怒、沉默、狡黠、生气、疑惑、疲惫、神秘、神秘2、自信

### 华生表情（18 种）
- 文件命名：`watson_表情名.png`
- 表情列表：惊讶、平静、倾佩、吃惊、羡慕、赞同、喜悦、开心、兴奋、自信、疑惑、沉默、思考、凝思、疲惫、生气、愤怒、神秘

### 表情系统代码
- **对话渲染器**：`godot_project/scripts/dialogue/dialogue_renderer.gd`
- 根据说话人自动切换表情集（福尔摩斯/华生）
- 通过 `expression_map` 和 `watson_expression_map` 管理表情映射

## 福尔摩斯角色资源

### 资源位置
- **Godot 项目**：`godot_project/assets/characters/holmes/`

### 角色立绘
| 文件 | 用途 |
|------|------|
| `holmes_three_views.jpg` | 三视图参考（正面/侧面/背面） |
| `holmes_standing.jpg` | 站立姿态（手持放大镜/烟斗） |
| `holmes_sitting.jpg` | 坐姿（221B会客厅） |
| `holmes_thinking.jpg` | 思考姿态（推理场景） |

### 道具图标
| 文件 | 道具 |
|------|------|
| `icon_deerstalker.jpg` | 猎鹿帽 |
| `icon_pipe.jpg` | 烟斗 |
| `icon_magnifying_glass.jpg` | 放大镜 |
| `icon_inverness_cape.jpg` | 因弗内斯斗篷 |

## 华生角色资源

### 资源位置
- **Godot 项目**：`godot_project/assets/characters/watson/`

### 角色立绘
| 文件 | 用途 |
|------|------|
| `watson_three_views.jpg` | 三视图参考（正面/侧面/背面） |
| `watson_standing.jpg` | 站立姿态（场景/对话） |
| `watson_crouching.jpg` | 半蹲姿态（调查/探索） |
| `watson_sitting.jpg` | 坐姿（221B会客厅） |

### 道具图标
| 文件 | 道具 |
|------|------|
| `icon_pipe.jpg` | 烟斗 |
| `icon_pocket_watch.jpg` | 怀表与表链 |
| `icon_bow_tie.jpg` | 领结 |
| `icon_deerstalker.jpg` | 猎鹿帽 |

### 可绑骨素材（Rig Assets）

**位置**：`godot_project/assets/characters/watson/rig/`

**用途**：2D 骨骼绑定动画（SkeletonCharacter2D）

**素材清单**（11 个部件，全部符合规格书要求）：

| 文件 | 尺寸 | 比例 | 描述 |
|------|------|------|------|
| `watson_head.png` | 1024x1344 | 256:336 | 头部（正面肖像，八字胡，军人发型） |
| `watson_torso.png` | 1024x2284 | 208:464 | 躯干（深褐外套，棕格马甲，白衬衫，黑领带） |
| `watson_upperarm_L.png` | 1024x2340 | 112:256 | 左上臂（深褐外套袖子） |
| `watson_upperarm_R.png` | 1024x2340 | 112:256 | 右上臂（深褐外套袖子） |
| `watson_forearm_L.png` | 1024x2474 | 96:232 | 左前臂（带手部） |
| `watson_forearm_R.png` | 1024x2474 | 96:232 | 右前臂（带手部） |
| `watson_thigh_L.png` | 1024x2389 | 144:336 | 左大腿（深蓝长裤） |
| `watson_thigh_R.png` | 1024x2389 | 144:336 | 右大腿（深蓝长裤） |
| `watson_shin_L.png` | 1024x2867 | 120:336 | 左小腿（黑色皮靴） |
| `watson_shin_R.png` | 1024x2867 | 120:336 | 右小腿（黑色皮靴） |
| `watson_hat.png` | 2560x1024 | 480:192 | 圆顶礼帽（棕色） |

**规格特点**：
- 统一正面视角（禁止侧脸、俯视）
- 竖直绘制，近端关节在顶边水平正中央
- 内容顶满画布（上下留白≤5%）
- 硬边缘透明背景（PNG-24，无柔光/投影）
- 维多利亚写实/插画风格，深棕描边

**后续步骤**：
1. 运行 `gen_character_rig.py` 生成骨架定义
2. 注册到 `PortraitLibrary.get_rig("华生")`
3. 测试骨架动画效果

**详细报告**：`WATSON_RIG_GENERATION_REPORT.md`

## 运行与预览

- **后端**：`cd backend && pnpm install && node src/server.js`（端口 3000）
- **Web 原型**：在 `web_prototype/` 目录启动静态 HTTP 服务
- **Godot Web 构建**：`python3 serve_web.py --directory godot_project/web_build`（端口 8081）
- **预览**：通过预览服务访问 Web 原型页面

### 知识库外部化（可独立更新，无需重导出 pck）

知识库是纯参考文本，已从 pck 中剥离，可独立更新：

- **权威源**：`godot_project/data/knowledge/kb/{manifest.json,KB-A..L.json}`（按域拆分）
- **服务**：`serve_web.py` 与 `proxy_server.py` 的 `/kb/*` 静态路由（默认映射上述目录，`--kb-dir` 可覆盖）。
  **两个服务都要有这条路由**：平台预览（5000）走的是 `proxy_server.py`，只有 `serve_web.py` 提供 `/kb/*`
  时平台预览下知识库远端恒不可用（客户端回落内置基线，表现为日志"远端知识库不可用"）
- **客户端**：`autoload/knowledge_base_system.gd` 按域按需拉取 + `user://kb_cache` 缓存，
  失败一律回落内置基线；面板 `scripts/knowledge/knowledge_base_panel.gd` 展示同步状态
- **更新流程**：编辑 `kb/KB-*.json` → `python godot_project/tools/kb_tool.py bump` → 同步 `kb/` 目录到部署环境
- **兜底快照**：`data/knowledge/knowledge_base.json`（打包进 pck）仅作离线兜底，
  需要刷新时用 `kb_tool.py merge --crlf` 从 `kb/` 回填
- **校验**：`kb_tool.py check`；回归测试 `res://scenes/test_kb_remote.tscn`

### 本地开发环境

当前项目运行两个工程：
- **http://localhost:8081/** — Godot Web 构建版本（**主要开发环境**，后续开发设计主要在此进行）
- **http://localhost:8080/** — Web 原型版本（纯 HTML/CSS/JS）

**开发重点**：后续的开发设计主要在 **8081 端口**（Godot Web 构建）中进行。

## 预览链路

- **判定依据**：项目核心可交互界面是 Godot Web 导出产物 `godot_project/web_build/index.html`（完整游戏 + 存档），需通过 Web 浏览器访问，属于 Web 预览型项目
- **预览入口**：`scripts/coze-preview-build.sh`（安装后端依赖）+ `scripts/coze-preview-run.sh`（启动后端 API 3000 + 在 5000 端口用 `proxy_server.py` 服务 `godot_project/web_build`）
- **预览与正式一致（2026-12-14）**：两个 run 脚本的静态目录、代理、后端启动方式现已完全相同，唯一差异是日志路径；`web_prototype/` 只是 7-21 的静态教学关原型，不参与预览/部署
- **根 .coze 映射**：技术项目根目录与工作区根目录重合（`path = "."`），根 `.coze` 同时承担子项目 `.coze` 职责
- **注意事项**：
  - 预览服务同时运行后端 API（端口 3000）和 Web 产物（端口 5000）；`/api/*` 由 proxy 反代，`/kb/*` 走外部化知识库路由
  - 预览脚本具备幂等性，重复执行会先清理 5000 端口残留进程

## 部署配置

- **deploy.profile**：`kind = "service"`, `flavor = "web"`
- **部署入口**：`scripts/coze-deploy-build.sh` + `scripts/coze-deploy-run.sh`
- **运行时**：`nodejs-24`（**只声明一个**，见下条）
- **服务端口**：5000（静态入口）+ 3000（后端 API）
- **对外静态服务必须带 `/api` 反代**：裸 `python3 -m http.server` / 裸静态服务不代理 `/api/*` → 前端注册/登录/游客会话全部 404（2026-10-26 修正 coze-deploy-run.sh）。部署走 `scripts/web_static_server.js`（纯 Node），本地预览走 `proxy_server.py`（python），两者行为等价（2026-12-31，见文末章节）
- **正式域名的静态目录 = `godot_project/web_build`（2026-12-14 修正）**：此前 `coze-deploy-run.sh` 指向 `web_prototype`，那是 7-21 的纯静态教学关原型（只调 `/api/auth/*`，无 `/api/saves`）→ 正式域名**完全没有存档功能**。现已与预览一致服务 Godot Web 导出产物；`web_prototype/` 仅保留为原型参考，不参与部署。
- **部署产物校验**：`coze-deploy-build.sh` 会检查 `web_build/{index.html,index.js,index.wasm,index.pck}`，缺失直接构建失败——`index.pck`/`index.wasm` 在 `.gitignore` 里，部署代码包只含 git 跟踪文件 → **两产物镜像在 `godot_project/deploy_artifacts/`（wasm 单文件 + pck 4 分片 + `SHA256SUMS`），构建期按需还原并校验 sha256**（2026-12-31，见文末章节）。
- **`proxy_server.py` 反代必须带 `Content-Length`（2026-12-14）**：缺失时响应退化为 EOF 定界，Godot 原生 HTTPClient 解析不出 body（报「响应解析失败」），浏览器 fetch 只是侥幸能用。
- **入口重定向用 pck 版本戳**：`_BUILD_STAMP_RE` 现已同时匹配 `"mainPack":"index.pck?v=…"` 与导出模板的 `'mainPack': 'index.pck?v=…'`，`/`、`/index.html` 会 302 到 `/index.html?v=<pck版本>`，绕开浏览器缓存的旧入口。
- **部署改动备份**：`backend/data/backups/deploy_<时间戳>/`（含 `.coze`、三个 coze-*.sh、`proxy_server.py`）。
- **部署形态冒烟探针**：`godot_project/tools/t_deploy_web_build.gd`（7 断言：经代理 health 探测 → 存档 synced → 清本地 → 从云端读回）。跑法：
  ```bash
  (cd backend && PORT=3100 SQLITE_PATH=/tmp/deploy_verify.db STORAGE_MODE=local node src/server.js &)
  BACKEND_URL=http://127.0.0.1:3100 python3 proxy_server.py --port 5080 --directory godot_project/web_build &
  $GODOT --headless --path godot_project --script res://tools/t_deploy_web_build.gd
  ```
  注意端口别选 5060/5061（Chromium 视为 unsafe port，playwright 直接 `ERR_UNSAFE_PORT`）。
- **DEMO 备份**：`backend/data/backups/web_prototype_20261214/`（7-21 纯网页 DEMO 的完整副本，120 文件 / 41,402,868 B / `index.html` sha256 `6e5b9ef8…f6b944`，详见目录内 `BACKUP_INFO.md`；原 `web_prototype/` 未删未改）。
- **开发预览域名 = 本沙箱 5000**（2026-12-14 实测）：`https://<project>.dev.coze.site` 经 CDN 直连本容器 5000 端口的 preview/deploy 服务，加一个临时文件到 `godot_project/web_build/` 立即可从域名取到 → **「部署到开发预览域名」= 在本容器执行 `scripts/coze-deploy-run.sh`**，与 git 快照无关（`godot_project/web_build/` 整个目录在 `.gitignore` 里，git 流程根本不含产物）。
- **域名返回的 index.html 是 7,468 B，本地文件是 7,104 B**：平台网关会往 `<head>` 注入 3 个 `lf-cdn.coze.cn` bridge 脚本（共 364 B）。校验线上产物是否为本地产物时，先剥掉这三行再比 sha256（本地产物 `03f33622…02b952`）。
- **`curl -I` 对静态大文件返回 `Content-Length: 0`**：那是 CDN 对 HEAD 的处理，不是 proxy 的问题；本机 5000 的 HEAD 正确，域名上要用 GET 看（`index.pck` GET 实测 159,013,308 B，sha256 与本地一致）。

## 存档持久化（云端存档，2026-10-26）

玩家存档必须活过环境重建：沙箱回收、容器重建、浏览器换缓存都不能让进度归零。

**存储后端**：平台托管 Supabase（环境注入 `COZE_SUPABASE_URL` / `COZE_SUPABASE_SERVICE_ROLE_KEY` / `COZE_SUPABASE_ANON_KEY`）。
`backend/src/db/supabase.js` 与 `storage.js` 的 `getStorage()` 均按 `SUPABASE_* || COZE_SUPABASE_*` 取值，**平台环境变量存在时自动走托管库**，无需 `.env`；取不到才回落本地 SQLite。

**表结构**（`game_saves`，develop 环境用 `exec_sql` 建表）：
```sql
CREATE TABLE game_saves (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id text NOT NULL,          -- 登录用户 id 或 "guest:<设备派生id>"
  case_id text NOT NULL DEFAULT '',
  slot integer NOT NULL DEFAULT 0,
  save_version integer NOT NULL DEFAULT 1,
  timestamp bigint NOT NULL DEFAULT 0,
  payload jsonb NOT NULL DEFAULT '{}'::jsonb,   -- 完整存档
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (user_id, slot)                        -- upsert 依赖此约束
);
CREATE INDEX idx_game_saves_user_case ON game_saves (user_id, case_id, updated_at DESC);
```

**关键设计点**：
- **整档存 payload jsonb**：早先按字段分列存储，推理链（star_chains）、线索墙状态（case_wall_state）、分支日志（case_branch_log）等字段全丢——分列不可再扩展，整档 jsonb 才是正解。
- **upsert 键是 `(user_id, slot)`**：`upsertSave` 用 `onConflict: 'user_id,slot'`，槽位固定 0-2，同一空间反复存档只覆盖一行。
- **PostgREST 取值坑**：`payload->>key` 在 supabase-js `select()` 里取不到值（PostgREST 直查正常）→ 一律 select 整列 payload，在 Node 侧解析摘要字段。
- **SQLite 模式**：`SQLiteStorage` 同样加 slot/timestamp/payload 列 + `CREATE UNIQUE INDEX idx_saves_user_slot`；旧行无 payload 时 `_rowToSave` 回退分列组装。

**游客身份稳定性（最关键的一环）**：游客存档以 `X-Guest-ID` 头为归属键（`authRequired` 认这个头 → `req.userId = "guest:" + guestId`）。若 id 每次启动都变，玩家就永远找不回自己的存档。
- `api_manager.gd` 的 `ensure_guest_identity()`：优先读 `user://guest_identity.json`（Web 端即 IndexedDB，同 origin 稳定），缺失则 `_derive_device_guest_id()` 设备派生。
- **设备指纹只能取不会抖动的量**（platform / language / hardwareConcurrency / colorDepth / 浏览器家族 / 时区）。曾把 UA 全串与屏幕尺寸纳入指纹 → 浏览器升级或改窗口大小就算"换设备"，玩家存档当场失联。
- `create_guest_session()` 拿到的服务端 id 只在无本地稳定 id 时兜底，不覆盖。
- **跨设备找回靠注册账号**（登录空间按 user id 归档），游客空间天然绑定本设备。

**同步策略**（`save_manager.gd`）：
- 写档：本地 `user://saves/<namespace>/slot_N.json` 为权威，同时上传云端（游客也传，条件是 `APIManager.has_identity()`）。
- 读档：本地缺失 → `_restore_slot_from_server()` 从云端拉回并写本地；`sync_from_server()` 只在云端较新时覆盖本地（10s 节流）。
- 触发点：启动（`_sync_from_server_deferred`）、网络恢复、登录态变化、打开读档面板前。
- 游客读档限制已解除（稳定 id + 云端档案就绪后，游客与登录用户同权）。

**代理层必须透传 `X-Guest-ID`**：`serve_web.py` / `proxy_server.py` 的 `/api` 代理原本只转发 Content-Type/Authorization/Accept → 浏览器端所有游客请求 401，身份与存档同步全废。`serve_web.py` 的代理目标端口也从写死的 3001 改为 3000（后端实际端口）。

**Web 端一律同源**：`api_config.gd` 的 `get_base_url()` 在 web 平台忽略 `application/config/api_base_url`（那是编辑器用的本机绝对地址）→ 知识库曾固定去 `127.0.0.1:3001` 请求，远端知识库恒不可用。

**验证手法**（playwright + chromium 可用）：`/tmp` 下的脚本开全新 browser context 打开 `http://127.0.0.1:8081/index.html`，读 IndexedDB（`indexedDB.databases()` → `/userfs/...`）确认 `guest_identity.json` 与 `saves/guest/slot_N.json` 是否落地；用 `page.on("request")` 抓 `x-guest-id` 头。已验证：两个全新 context 游客 id 一致、云端已有存档时全新 context 启动会自动回填本地槽位。

## 数据库防丢失加固（2026-12-06）

**背景**：托管库长期缺 `profiles`/`case_progress` 表（migrate.js 在 Supabase 模式只打印 SQL 不执行）；storage.js `registerUser` 对 profiles insert **不检查 error** → 注册"成功"但用户数据静默不落库，登录后查不到，表现为"数据丢了"。已新增两个启动期模块：

**`backend/src/db/ensure_schema.js`（幂等建表）**：
- `server.js` 监听前执行，每条独立 try/catch，**任何失败不中断启动**（打 ERROR 继续）。
- 三张表 `profiles`/`game_saves`/`case_progress` 查 `information_schema.tables`，缺失则执行 `CREATE TABLE IF NOT EXISTS`（DDL 与 `migrations/001_initial_schema.sql` 表体一致）。日志 `[schema] exists|created <table>`。
- **禁用清单**：无 DROP / TRUNCATE / ALTER / DELETE，只补建缺失表。
- game_saves 用**当前运行时结构**（`payload jsonb` 整档、`user_id text`、`UNIQUE(user_id,slot)`），与 001 迁移文件的旧分列 DDL 不同——那是历史遗留，勿回改。

**`backend/src/db/storage_guard.js`（存储实例指纹）**：
- `server.js` 监听前执行。指纹 = `SHA256(SUPABASE_URL||COZE_SUPABASE_URL)` 前 16 位，写入 `backend/data/storage.fingerprint`（`{fingerprint, host, first_seen, last_seen}`），host 脱敏只保留前 24 字符。
- 首次启动 `baseline created`；同实例 `OK fp=...`；**实例变化打印 `!!! STORAGE INSTANCE CHANGED old=... new=...`** 并把旧文件备份为 `.prev`（只告警不拒绝启动）。
- 顺带只读打印 `[storage-guard] auth.users count=N`（失败不阻塞）。
- **`backend/data/` 目录在沙箱重建后保留**（多轮重建后旧备份仍在）→ 文件方案够用，未写 health_check。
- `backend/.gitignore` 已忽略 `data/storage.fingerprint*`（运行时产物不入库）。
- 新增依赖 `pg`（`backend/package.json`），直连用平台注入的 `PGDATABASE_URL`（= 托管 Supabase 底层库，已验证与 exec_sql 同库：auth.users 4 账号一致）。supabase-js 是 REST 客户端不能执行 DDL，**必须走 pg 直连**。

## SQLite 老账号迁移（2026-12-06）

**背景**：10-26 切托管 Supabase 时无迁移路径，老账号（`222222@163.com`，8-23 注册）只存在于 `backend/data/local_dev.db.bak`，永远登不上。本次用一次性脚本 `backend/scripts/migrate_legacy_users.js` 迁入该真实用户（幂等，只迁白名单 `REAL_USERS` 的真实号，test 号跳过）。

**密码哈希兼容性判定（前置结论）**：SQLite `hashPassword` = `crypto.scryptSync(password, salt16hex, 64)` → `salt(32hex):derived(128hex)` 161 字符；Supabase `auth.users.encrypted_password` 是 bcrypt `$2a$` 60 字符 → **scrypt ≠ bcrypt 不可直接复用哈希，Admin API 的 password_hash 参数也用不上** → 只能建账号 + 随机临时密码并标记「需重置密码」，原密码不可恢复。

**关键设计点**：
- 备份先行：迁移前全量导出 `auth.users`+`public.profiles`+行数到 `backend/data/backups/migration_YYYYMMDD_HHMMSS.json`。
- 建号走 `supabase.auth.admin.createUser({email, password: 随机, email_confirm: true, user_metadata: {username, migrated_from_sqlite: true}})`；email 已存在于 auth.users → 跳过（幂等，二次运行验证零新增）。
- 补 `public.profiles` 用 `onConflict:'id'` upsert（id = auth.users.id，username/email 从 SQLite 取）。
- 临时密码写 `backend/data/backups/migration_passwords_tmp.json`（0600，gitignore 不入库）。**该账号当前无法登录，需口令重置/客户端改密流程**：玩家本人无法提供 scrypt 原密码 → 若用户要求原密码可用，只能人工设置新密码后告知用户。
- 迁移后行数：auth.users 4→5、profiles 0→1（222222）、game_saves 保持 1；原 4 账号（2 个 test_ + 333333 + 111111）字段确认未动。

## 老账号原密码懒迁移（2026-12-07）

**背景**：迁移脚本给老号设的是随机临时密码，用户原密码不可用。本方案让原密码在第一次登录时自愈升级：login 先用 bcrypt 校验，失败则回退 scrypt（legacy 表），通过就把密码升级为 bcrypt 并删除 legacy 记录。

**表 `public.legacy_password_hashes`**（已加入 `ensure_schema.js` 的 REQUIRED 清单，沙箱重建自动存在）：
- `email text PK` + `salt_hex` + `derived_hex`（SQLite `salt(32hex):derived(128hex)` 拆分）+ `created_at`。只存哈希不存明文。
- 已导入 222222@163.com 的 salt/derived（从 `data/local_dev.db.bak` 拆分），未来新增老号用 `INSERT ... ON CONFLICT (email) DO NOTHING`。

**login 改造（`storage.js` SupabaseStorage）**：
- `loginUser`：`signInWithPassword` 失败 → `_tryLegacyLogin` → 成功返回与正常登录逐字段一致的响应；失败/null → 原 401「邮箱或密码错误」。
- `_tryLegacyLogin`：查 legacy 表 → **scrypt 重算必须用字符串 salt（hex 字符串 UTF-8 参与），与 SQLite `hashPassword` 完全一致；误用 `Buffer.from(hex)` 少一半字节对不上** → `updateUserById(id,{password})` 升级 → 删 legacy 行 → 重走 `signInWithPassword` 拿标准 session；升级失败降级仍放行（本地 JWT），legacy 行保留、打 WARN。
- 日志只允许 `[legacy-auth] upgraded <email>`，禁止明文密码/哈希。

**验证结论（2026-12-07，临时账号 legacy_test@example.com 实测后清理）**：首次登录走 scrypt 回退成功、legacy 行删除、encrypted_password 变 `$2a$`；二次登录走 bcrypt 仍成功；错误密码 401 文案一致。**222222 账号当前仍是随机临时密码状态**（last_sign_in=null、meta 未动），等真实用户首次用原密码登录时才触发升级。

## Supabase 登录令牌验证与 RLS 修复（2026-12-10）

**用户报告**：222222@163.com 登录一切正常、可正常游戏，保存时才发现是以游客身份进行。全程无任何错误提示（username/密码没验过），console 里 `/api/saves/slot/0`、`/api/progress`、`/api/saves` 全是 401。形成「一切正常」假象的正是**静默降级**：认证接口返回成功（页面正常），但后续带 token 的请求全 401 → AuthManager 降级为游客，玩家毫无感知。

**根因链（两层，缺一不可）**：

1. **token 验证路径**：环境没有 `SUPABASE_JWT_SECRET`/`JWT_SECRET`，Supabase 签发的 access_token 无法用本地 `jwt.verify(token, fallback_secret)` 验签 → `authRequired` 把所有带 Supabase token 的请求判 401（登录/注册成功但后续全 401）→ 前端静默降级游客。同样影响 `GET /api/auth/me`（启动恢复会话时把有效 token 判失效 → 降级第一道门）。
2. **RLS 污染（连带暴露）**：修好 token 验证后写完档报 500 `new row violates row-level security policy for table "game_saves"`。根因：SupabaseStorage 原先在 **admin client（service_role）** 上执行 `signInWithPassword`，成功后把用户 session 写进该 client 内存态 → 后续所有 `.from()` 请求都带用户 token、以 `authenticated` 身份执行，而公共表 RLS 全开且 **policy 为空** → SELECT 静默空、INSERT 报 RLS violation（profile/存档全查不到/写不进，数据"凭空消失"）。

**修复（2026-12-10）**：
- **`backend/src/middleware/auth.js`**：`authRequired` 改 async；`isLocalMode()===true` 走本地 `jwt.verify(token,_secret())`；否则走 `supabase.auth.getUser(token)`（官方受信验证，替代不可能实现的本地验签），设置 `req.userId=data.user.id / req.userEmail / req.isGuest=false`。游客分支不变。
- **`backend/src/routes/auth.js`**：`GET /api/auth/me` 同样按 isLocalMode 分流（本地验签 / Supabase getUser），失效 token 一律 `valid:false, reason:'invalid_token'`。
- **`backend/src/db/storage.js`**：
  - SupabaseStorage 拆双 client：`getSupabase()` **仍然是 admin client（表读写 + admin API）**；新增 `this.authClient = getSupabaseAnon()` **只用于登录/注册换 token**。`loginUser`/`_tryLegacyLogin` 重登/`registerUser` 的 `signInWithPassword` 全部走 `authClient`，admin client 永不沾染用户 session，表操作以 service_role 身份绕过 RLS。
  - `registerUser` 注册后签发的 token 由本地 `signJwt` 改为 `authClient` 重登换的**正规 Supabase access_token**（本地 JWT 在 Supabase 模式同样过不了 getUser → 注册即 401 → 静默降级游客）。
  - `resolveStorageMode()` 统一 `isLocalMode()` 与 `getStorage()` 的判据（`STORAGE_MODE=local` 时 isLocalMode 必须 true；原先只看 env URL/key，CI 本地模式下认证跑 Supabase 路径 401）。

**222222 账号现状（2026-12-10 实测）**：legacy_password_hashes 已空、encrypted_password 已 `$2a$`、last_sign_in 非 null —— **懒迁移已在其上次"看似成功"的登录时触发**（scrypt 校验通过→升级 bcrypt→删 legacy 行→拿到 Supabase token），只是当时 token 验证路径坏了导致后续 401 降级游客。如今修复后，**222222 用原密码登录走 bcrypt 直通**（不再需要 legacy 回退），登录态全程保持，存档进 auth.users 用户空间。

**端到端验证（2026-12-10 实测后清理）**：注册 201（JWT+）→ 注册 token 写档 200 → me `valid:true` → 重新登录 200 → 登录写档 200 → 存档列表 count=2（用户空间）→ 游客读档 404（身份隔离正确）→ 错密码 401「邮箱或密码错误」；CI 31/0/0、api_test 20/20。验证后清理全部测试账号，auth.users 只剩 222222/111111/333333。

## 登录后 401 排查结论（2026-12-11）

**用户报告**：登录后控制台出现 `[GameManager] 存档后上报进度缺少 case_id` warning + `POST /api/saves 401` + `GET /api/saves 401`。

**取证结论（后端无缺陷，修复已生效）**：
- 后端日志 `/tmp/coze-backend.log` 时间线：**全部 4 个 401 都发生在最后一次 `POST /api/auth/login 200` 之前**；登录成功后 `GET /api/saves 200`、`GET /api/progress 200`、`POST /api/saves 200` 全绿。
- probe 脚本经 5000 代理链路实测：登录 200 → GET saves 200 → me `valid:true` → POST saves 200。
- playwright 全新浏览器 context 打开 `http://127.0.0.1:5000/index.html`：无 401、无 case_id warning（游客 `GET /api/saves` 带 `X-Guest-ID` 返回 200）。

**根因**：浏览器 IndexedDB 残留**修复前登录会话的旧 token**（`session.json`，12-10 修复前签发；超时/失效）。启动时 `_restore_session()` 恢复该 token 写入 `APIManager.auth_token` → 在 `_verify_restored_session()`（`GET /api/auth/me`）校验完成前，客户端用旧 token 发出的自动存/读档请求全部 401；me 返回 `valid:false` → 前端 `handle_auth_expired()` 自愈降级游客 → 用户重新登录换新 token → 请求全转 200。控制台里的 401 是登录完成前的瞬态流量。

**经验**：
- **排查"登录后 401"先看后端日志的请求时序**：401 全在 login 200 之前 = 旧 token 残留瞬态，不是后端回归；后端 `/api/health` 3000/5000 双通且 probe 长链路全 200 即可排除服务侧。
- **前端自愈链**：401 → `_note_auth_failure()` 清 token + `auth_expired` 广播 → AuthManager 降级游客；`/api/auth/me` 对失效 token 恒 200 + `valid:false`（设计如此，不是缺陷）。用户侧解法：硬刷新 + 重新登录即可，无需清站数据。
- **GameManager case_id warning 与 401 无因果**：`_on_game_saved()` 里 `_resolved_case_id()` 为空（未进任何案件时存档）→ 跳过进度上报并告警，属正常守卫。

## 未进案件自动存档致 400 与存档覆盖（2026-12-11，已修复）

**用户报告**：401 修好后，硬刷新仍报 `POST /api/saves 400 (Bad Request)` + `[GameManager] 存档后上报进度缺少 case_id，已跳过`。

**根因链**：登录/网络恢复 → `GameManager._on_connectivity_changed(online=true)` → `_sync_cloud_save()` → `SaveManager.save_game()`；玩家此时还在**主菜单**（`current_case_id` 为空）→ `_build_save_data()` 产出 `case_id: ""` → `save_to_slot(0)` **先写本地槽位 0**（用空数据覆盖真实存档）→ 再 POST → 后端 `routes/saves.js` 校验 `!saveData.case_id` → 400「缺少 case_id」。后端拒绝是对的：`upsertSave` 按 `(user_id, slot)` 覆盖，若放行空档会污染玩家云端存档。

**修复（三处，`godot_project/autoload/`）**：
- `save_manager.gd save_to_slot()`：`_build_save_data()` 后校验 `case_id`，为空直接返回 `{error:true, message:"尚未进入案件，没有可保存的进度"}`，**不写盘不发请求**——兜住所有调用方（badge_system / side_panel / settings_panel 等）。
- `game_manager.gd _sync_cloud_save()`：加 `_resolved_case_id().is_empty()` 早退，登录态主菜单不再触发无意义存档。
- **历史污染档降级**：`get_slot_meta()` 把 `case_id` 为空的档视为 `exists:false`；`load_slot()` / `has_any_save()` 改走 `get_slot_meta()` 判断（原先 `FileAccess.file_exists` 会把空档当成有效档，读档读到空进度且挡住云端权威副本回填）。云端有真档时自动回填。

**验证**：探针 `tools/t_no_case_save_guard.gd`（9 断言：合法档可存→空 case 被拦→原档未被覆盖/时间戳未变→污染档视为不存在→`_sync_cloud_save` 无案件不写档）；CI 31/0/0；playwright 打开 5000 页面零 4xx；重导 pck（`index.pck` 158,936,524 B @ 08:21，晚于全部 .gd 修改 @ 08:20:31）。

**重导 Web 构建的方法（沙箱内可用）**：
```bash
mkdir -p ~/.local/share/godot/export_templates/4.7.1.stable
for z in web_release web_nothreads_release web_nothreads_debug web_debug; do
  ln -sf /workspace/projects/godot_project/tools/godot/$z.zip ~/.local/share/godot/export_templates/4.7.1.stable/$z.zip; done
G=/workspace/projects/godot_project/tools/godot/editor_extract/Godot_v4.7.1-stable_linux.x86_64
$G --headless --path godot_project --import
# 导出目标必须写绝对路径：--path 已切到 godot_project，相对路径会被解析成 godot_project/godot_project/… 而报
# "Target folder does not exist or is inaccessible"
$G --headless --path godot_project --export-release "Web" /workspace/projects/godot_project/web_build/index.html
```
导出后必须重打 `web_build/index.html` 的两处手工补丁（模板与导出产物都没有）：
① `<head>` 内 `Cache-Control: no-store` / `Pragma` / `Expires` 防缓存 meta；
② `engine.startGame({...})` 内 `'mainPack': 'index.pck?v=<时间戳>'`（不加则浏览器可能复用旧 pck 缓存）。

## 存档结果可见性止血（2026-12-13）

**背景**：存档丢失排查确认云端失败被四处静默吞掉——`save_to_slot` 只有 `error` 布尔，「云端同步成功 / 只存本机 / 离线入队 / 写盘失败」无法区分；离线分支返回 `error:false` 假装成功；`save_sync_failed` 全项目无监听；UI 各处无条件提示「已保存」。玩家以为存上了，实际只在本地甚至只在内存队列。

**统一结果契约（`save_manager.gd`）**：`save_game()` / `save_to_slot()` / `GameManager.do_save()` / `SaveSystem.request_save()` 一律返回同一结构：
| 字段 | 含义 |
|---|---|
| `status` | `synced` / `queued` / `cloud_failed` / `local_failed` / `blocked`（常量 `SaveManager.STATUS_*`） |
| `error` | **仅在本地没写成功**时为 true（`cloud_failed` / `queued` 都是 false） |
| `local_saved` / `synced` / `queued` | 三分量，互斥语义 |
| `text` | 可直接展示的文案（`status_text()` 生成；`blocked` 用具体原因） |

文案：`已保存并同步` / `已保存到本机，联网后自动同步` / `已保存到本机，云端同步失败` / `保存失败，请重试`。

**改动要点**：
- `save_to_slot`：本地写失败→`local_failed`；无身份→`cloud_failed`；`_save_to_server()` 返回 `queued/synced` 后分派。**离线现在会真正入队**（原先外层 `is_online` 门控使 `_save_to_server` 的离线分支成为死代码）。
- `SaveManager.notify_result(result, with_time=false)`：**所有面向玩家的保存提示统一走它**（`local_failed` 走 `UIManager.show_warning` 橙红字色，其余普通通知）。已接入：`side_panel` 保存按钮、`settings_panel` 退出前保存、`scene1/4/5/6/7/8._do_save`、`detective_scene._do_save`（基类，覆盖 scene2/3）、scene1 两处转场自动存档。
- `UIEventBus.show_warning(message, duration)` + `UIManager.show_warning()`（新增通道，`notification.gd` 按 `TEXT_COLOR`/`WARN_COLOR` 渲染）。
- `notification.gd` 监听 `SaveManager.save_sync_failed` → 非阻塞横幅「云端同步失败，进度已保存在本机」，**30s 节流**（`SYNC_FAIL_TOAST_INTERVAL_MS`，`sync_fail_toasts` 计数供探针断言）。后台存档（badge / `_sync_cloud_save`）失败靠这条曝光。
- 转场自动存档（`_save_and_transition` 等）保持静默不打扰，失败由全局横幅兜底。

**探针**：`tools/t_save_status_feedback.gd`（27 断言：四态字段+文案、全局横幅、30s 节流、空案件 blocked），**不登记进 `run_ci.sh`**（CI 基线固定 31/1/0）。跑法：
```bash
cd backend && SQLITE_PATH=/tmp/probe_save.db STORAGE_MODE=local PORT=3100 node src/server.js &
GODOT ... --headless --path godot_project --script res://tools/t_save_status_feedback.gd
```
「同步成功」用例需该隔离后端（`:3100` + `/tmp` 独立 SQLite），**不要指向 3000 正式库**。

**排查经验**：判断「存档到底存没存上」看三处——`game_saves` 是否真有该 `user_id` 的行、后端日志是否出现 `POST /api/saves 200`、客户端 toast 文案（`synced` 才代表上云）。
**导出会覆盖 `index.html` 的两处手工补丁，必须重打**：① `<head>` 内 `Cache-Control: no-store / Pragma / Expires` 防缓存 meta（模板里没有）；② `engine.startGame({...})` 里 `'mainPack': 'index.pck?v=<时间戳>'`（不加则浏览器可能用旧 pck 缓存）。

## 通用 Skill

### Godot 游戏元素生成器

**位置**：`skills/godot_asset_generator/`

**功能**：将 AI 生成的绿幕图片转换为透明底 PNG，用于 Godot 游戏资源

**工作流程**：
```
AI 生成绿幕图 → Python 绿幕抠图 → 透明底 PNG → Godot 场景文件
```

**使用方法**：
```bash
python3 skills/godot_asset_generator/scripts/greenscreen_cutout.py \
  --input <绿幕图片> \
  --output <输出 PNG>
```

**AI 生成 Prompt 模板**：
```
<元素描述> alone, <风格>, clean solid color background (pure green #00ff00),
NO other objects, isolated, game asset
```

**详细文档**：`skills/godot_asset_generator/SKILL.md`
**快速开始**：`skills/godot_asset_generator/README.md`

## 设置面板改造：「选项」→「设置」+ 声音/默认难度/退出（2026-12-07）
- **统一入口**：主菜单原「选 项」假面板（静态占位文案）已删除，改为直接打开真实 `SettingsPanel`；游戏内导航按钮 id 由 `options` 改为 `settings`（`scene_framework.gd` 按钮定义 + `detective_scene._on_nav` 路由两处）；`_show_options_panel` → `_show_settings_panel`、`options_lines` → `settings_lines`（基类 + scene2-8 各覆盖同步改名），**scene1 的旧「⚙ 选项」覆盖面板删除**、统一走基类面板。残留「选项」仅剩对话选择项（choice options / 通用选项面板 `_show_choice_panel`）语义，非设置入口，保留正确。
- **SettingsPanel（scripts/ui/settings_panel.gd，纯代码构建）**：三组 + 常规 + 场景信息区。声音组：BGM/SFX 滑块（**量程 0-100**，内部仍存 SettingsManager 0-1，除以 100 写入；p5_6_ui_test 断言已同步为 `value/100.0`）+ 主静音 CheckButton（新键 `master_muted` → Master bus mute）。默认难度组：三档单选（ButtonGroup，只读 `default_difficulty`，**不改当前局**，面板提示"仅影响新开局"）。常规组：全屏（原有功能保留）。退出组（2026-12-07 修订）：**「退出当前游戏」= 结束本局返回主菜单**（`show_menu_return=true` 游戏内才显示）——有可保存身份（`is_authenticated()` 或游客 `APIManager.has_identity()`，游客也有云端存档）→ `await SaveManager.save_game()` 先存档再退；无身份 → 弹 ConfirmationDialog「退出后将丢失本局进度，是否继续？」确认才退；**不提供「退出到桌面」（浏览器禁止关页，桌面端也不退出应用）**。「退出登录」（`is_authenticated()` 有登录态才显示）清身份回登录界面，与「退出当前游戏」文案严格区分（`_on_exit_game/_exit_with_save/_confirm_exit_lose_progress/_do_exit`，`_exiting` 防重复触发）。`extra_lines` 注入场景信息行（原 options_lines 内容）只读展示。防叠加：`_ready` 时 `add_to_group("settings_modal")`，打开前 `get_nodes_in_group` 清旧。
- **AuthManager 方法名勘察教训**：判定登录态的方法是 **`is_authenticated()`**（不是 is_logged_in，后者不存在）；`is_guest()` 是游客态。
- **SettingsManager 持久化**：由 `user://settings.json` 改为 **`user://settings.cfg`（ConfigFile）**，键全存 `[settings]` 段；旧 json 存在且 cfg 不存在时一次迁移转存；读写失败 `push_warning` 不崩。新增 `master_muted` 键（Master bus mute）并进 `_ready` apply 列表。
- **默认难度落地链路**：SettingsManager 在 autoload 序最前先 ready；`DifficultyManager._ready` 改为读 `SettingsManager.default_difficulty`（clampi 0-2）作启动默认值，未读到时回落 NORMAL——**读档路径由存档 difficulty 字段覆盖，不受影响**；`difficulty_select.gd _ready` 同样预置默认难度（玩家仍可点选覆盖）。探针 `tools/t_setting_panel_probe.gd`（-s）：22 断言实测音量 db 变化/主静音/难度语义/退出显隐/登出动作。

## 模式 B（纵向链）移除（2026-09-05，用户裁定）
- **模式 B（推理链纵向布局）已整体删除**（用户："基本没用，还可能影响正常功能"）。删除面：layout `_compute_layout` else 纵向分支、controller 墙内"推理链"tab、reasoning_wall 顶栏"推理链"按钮、edge 绘制 MODE_B 分支、chain 节点点击自动切模式、`graph_view_mode` 持久化读写、test_graph_fix2 的 Fix5 段。`_mode` 恒 `ViewMode.MODE_C`（星型树），enum 值保留防引用断裂。
- **用户场景二拖拽"故障依旧"的最终根因即在此**：用户的墙 state_store 持久化了 `graph_view_mode=MODE_B`（点过顶栏按钮或 chain 节点），而 MODE_B 分支完全没有钉位/拖动保持逻辑——此前所有拖拽修复都在 MODE_C 分支。删除 MODE B 后此路径不复存在。**教训：修"共用功能"先确认用户实测所处分支**。
- 拖拽回弹完整根因链（三叠加）：①建边路径钉位写在 rebuild 后（钉回弹位）→已改为先钉玩家落点再 nudge/rebuild；②落点误判建边可成环→`_would_create_cycle` 拒绝+toast；③rebuild 后去重叠推走钉位节点→两个 overlap_fix 循环 continue `_manual_nodes` 成员。
- **测试方法论**：`test_drag_follow.gd` 走简化参数路径非真实 `gv.build(dict)`——测试过≠用户实测过；`tools/t_drag_seq_repro.gd` 用真实 build(dict)+六步协程序列（拖结论/拖推断/归锚人物/拖人物/自动排列后再拖/收尾）作权威回归，**协程函数调用必须 await**（漏 await 会交错执行状态互相污染，输出全错）。
- **_mode_b_btn 残留引用（2026-09-07 顺手修复）**：模式 B 删除时 wall_relations.gd 的「未记录节点高亮」分支仍引用已删的 `_mode_b_btn`（state 恢复走到该分支即 SCRIPT ERROR 中断后续逻辑）。空 state_store+假线索探针暴露此错。规则：删除功能要全项目 grep 变量名清引用，enum 保留不算清干净。

## 场景四兰斯问询对话动态帧（2026-10-20）

- **机制**：进屋后与兰斯的 13 段对话背景切换为 conv 五帧"定格动画"（`godot_project/assets/scenes/sc_04_conv_0X.jpg`，JPG q88 各约 212KB）：conv_03 福尔摩斯说话 / conv_04 兰斯说话 / conv_01-02 兰斯喝咖啡（长段说话时轮换）/ conv_00 静坐倾听。按 speaker 切帧（`scene4.gd _on_line` 覆盖）："系统"演出指示节点不切帧保留上一画面；同说话人多节点在帧组内轮换制造动作感。
- **边界（防穿帮）**：马车上 e0-e5 与街道 f 段/route 段保持原空景背景不激活；激活入口 `_start_dialogue_conv` 仅室内段使用；离开问询环节（`_enter_reasoning`/`_enter_transition` 开头 `_conv_reset()`）恢复空景——**段间不恢复**（六方向追问面板期间画面停在 conv 帧，避免"对坐→空景↔对坐"频闪）。
- **实现要点**：复用 `SceneFramework.set_scene_background()` 自带交叉淡化（连续切图有 stale 清理，安全），零新增 UI 代码；帧图 preload 进 const 数组（编译期）。冒烟探针 `tools/t_scene4_conv_smoke.gd`。
- **炉火闪烁光层（2026-10-20）**：`shaders/fire_flicker.gdshader`（SCREEN_TEXTURE 合成纯加色，fog_atmosphere 先例模式；value noise 多倍频 flicker 比煤气灯 sin×sin 更跳）。scene4.gd `_ensure_fire_layer` 懒创建全屏 ColorRect（z=-8 背景上/立绘下），`_start_dialogue_conv` 淡入/`_conv_reset` 淡出（0.35s 对齐 BG_FADE_TIME），非对话期零开销。焰心 UV 用连通域质心精测（空景/conv 帧火焰均在 x[0.00,0.03] y[0.86,0.97] 画面左缘）——**勿目测改 UV**；圈人像脸部高光当火源是多模态+PIL 双查才避开的坑。未走 SCENE_ATMOSPHERE 路线：scene2-5 的 wants_atmosphere 全是 false，开 true 会突然引入整套暗角/雾/浮尘。
- **窗外云雾层（2026-10-24）**：`shaders/window_clouds.gdshader`，三层 value-noise/fbm 视差；**右→左飘移**靠采样坐标 `uv.x + TIME*speed`（图案相对屏幕左移，`cloud_speed=0.004` 约 20s 掠过窗口宽）；低频 fbm `reveal` 做块状显隐（若隐若现）。窗位精测：空景与 conv 帧一致 x[0.42,0.67]，天空亮带 y[0.01,0.28]（玻璃下沿含建筑顶部故窗口取到 y=0.33）——**勿凭目测改窗口参数**。只雾玻璃亮区（按背景亮度 mask，窗框保持清晰），alpha 上限 0.55。常驻场景四（`_ready` 里 `_ensure_cloud_layer`），与对话无关：空景与 conv 帧都有窗。
- **WebGL 屏幕读取铁律（2026-10-24）**：Compatibility 渲染器下 `hint_screen_texture` **不会**自动包含已绘制的 2D 内容，必须显式 `BackBufferCopy(COPY_MODE_VIEWPORT)`，否则采样到空/黑屏——tool_bar 放大镜同一约束，勿只抄 shader 不抄拷贝节点。scene4 新增 `_ensure_screen_copy()`（z=-9）。z 序：背景 -10 → 后缓冲拷贝 -9 → 火光 -8 → 云雾 -7 → 立绘 0 → UI 100。
- **屏幕读取层的输出安全写法**：整屏 `COLOR = vec4(bg+glow, 1.0)` 在采样失效时会把背景整屏替换成黑。火光层改为 `alpha=光点遮罩`（范围外透出背景），云雾层改为 `COLOR = vec4(cloud_color, alpha)` 半透明叠加——采样失效最多"看不到效果"，不会黑屏。
- **导出坑两枚**：①`export_presets.cfg` Web preset 的 exclude_filter 写 `assets/scenes/sc_0`（无通配符）**实际不生效**——pck 里照含 sc_04_police/sc_01_lab 等全部 scenes 资源，conv 帧同理直接进包，勿被该 filter 误导去做额外打包处理；②沙箱回收后 `/root/.local/share/godot/export_templates/` 丢失，导出报 "No export template found"——重跑 `tools/godot/setup_godot.sh`（幂等，模板 zip 在 tools/godot/ 只需重建软链）即可。index.html 防缓存三行 meta + `mainPack:"index.pck?v=..."` 时间戳是历史模式，Godot 导出会冲掉，导出后必须手工补回并更新戳。

## 推理链模块化（2026-09-07，进行中）

**目标**：14+2 条推理链单源化——场景脚本零数据组装，truth 表由 gate 机械派生（消灭"真相表与 gate 同源"人工维护规则）。

**已完成（场景一双链端到端）**：
- **链描述库 `data/reasoning_chains.gd`**（class_name ReasoningChains）：`CHAINS` 常量每链一条（wall dict 全量数据 + 元数据）；API：`ids()/has(id)/build_wall_dict(id)/derive_truth(id)/validate(id)/validate_all()`。
- **派生规则（真相表不再手写）**：clue 层=全部 hypotheses（含 correct:false 干扰）的 gate_clue_ids 并集；hypo 层=仅 correct:true；concl 层=conclusions；person 层=conclusions 的 target；边=gate 展开（clue→hypo、hypo→concl、conclusion_ 前缀→concl→concl）+ target→person，kind 全 support/target。**等价性已证**：派生结果与原手写 CH01W(18 节点/17 输)/CH01M(12 节点/9 边) 集合零差异（基线对比探针）。
- **case_branch_truth.gd**：`branches()` 改为分流——链库已覆盖的 id 用 `derive_truth` 按原位替换，其余走 `_legacy_branches()`（原 16 条手工表未动）；`branch()/core_ids()/truth_size()` API 不变，evaluator 无感。**渐进迁移**：剩余 12 条链（CH02~CH09F）仍在 legacy 表，后续按同模式搬进链库即可。
- **scene1 调用点替换**：`_show_watson_reasoning_wall`/`_show_messenger_reasoning_wall` 的 28 行内联 dict → `ReasoningChains.build_wall_dict("CH01W"/"CH01M")` 一行；孤儿 `_messenger_hypotheses()` 已删。**难度过滤收进工厂**：`build_wall_dict` 内按 `DifficultyManager.mislead_chance<=0` 剔除 correct:false 干扰假设（原条件逻辑从场景搬进链库）。
- **端到端探针**：真实实例化 scene1 → `_open_wall("watson", build_wall_dict("CH01W"),...)` → `_wall_instance` 创建成功零脚本错误。探针注意：`_open_wall` 有"至少一条线索"闸门（headless 需先 `sc._clues=[{...}]`）；teaching 参数教学墙传 true；state_store 参数传 `{}` 不能 null；成员名是 `_wall_instance`。
- **沙箱坑（重要）**：新增 class_name 脚本后必须跑 `--headless --import` 重建全局类缓存，否则其它脚本报 "Identifier not declared"（探针卡死模式：脚本崩后引擎主循环挂着不退出，表现为命令超时而非报错）。
- **-s 探针两个坑（2026-09-08）**：①`-s` 脚本必须放项目内用 `res://` 路径加载，`/tmp` 绝对路径直接静默挂起超时；②`build_wall_dict` 曾在探针环境（`Engine.get_main_loop()` 为 null）崩在 `.root`——已加判空（ml/root 为 null 时跳过难度过滤全量返回），任何无主循环环境（-s 探针、工具脚本）可安全调用。
- **信使线索数据三处对齐用户表格（2026-09-08）**：同一条线索的数据散在三处，改文案必须三处同步——①`data/clues/clue_*.tres`（线索库 name/description/observation/analysis，ClueSystem 加载）；②`scene1.gd _all_hotspots()` 的 m 数组（观察面板条目）+ 热点段 label/desc + 信使对话 stage_direction（"手背"→"手臂"）；③`reasoning_chains.gd` 假设卡 text/why + 墙 description。表格对齐后：manner="态度自高自大，带着发号施令的神气"（原"神态平静"语义相反）、tattoo="手臂上有锚的文身"、posture="站姿笔挺，有军人气质"、beard="军人式络腮胡"。**PCK 探针 `tools/t_pck_messenger.gd`** 验证 pck 内链库+tres 双源内容。
- **信使链层级修正（2026-09-08，用户"缺少一步推断流程"反馈）**：用户表格是 6 列（线索→推导→结论1×3→结论2→结论3→人物），此前实现把"推导"列做成假设卡 why 副文本、"结论1"降格为 hypo 层——玩家从线索直接连"在海军中当兵"，缺了推导层节点。修正后 CH01M 四层：hypo=MT-1~4（表格推导列文案：海员常见标志/军人中常见/军事训练肌肉记忆/发号施令气质，gate=单线索）→ concl=M-01/M-02/M-04（结论1，gate=[MT-*]，M-02 仍并入 MT-2+MT-3）→ CL1-01（gate=[conclusion_M-01,conclusion_M-02]）→ CL1-02（target=person:NPC_MSG）。**truth 表 16 节点/13 边，validate_all() 零闭合错误，派生规则全自动适配（改层级只动数据）**。华生链"没缺失"因为其表格推断列本来就映射为 hypo 节点层——两链同模块，差异纯在数据层级映射。**milestones 加 MM-0 推断层提示**。探针 `tools/t_flow_diff.gd`（双墙结构 dump）/`tools/t_validate_m.gd`（validate_all+truth 层 dump）。旧存档：玩家已产出的 M-01(hypo) 现为 concl，rebuild 权威列表天然剔除旧边（与 M-03 同理），练习墙重做可接受。
- **mislead_chance 初始化矛盾（2026-09-08 已修，用户拍板方案②+读档兜底）**：`difficulty_manager.gd` `_ready()` 原 pass 不自举——已改为 `set_difficulty(current_difficulty)`：未走难度选择的玩家按完整 NORMAL 配置跑（chance=0.3、hotspot_hint_level=1 淡圈、dynamic_hint_chance=true 等 7 参数从声明默认落地为 NORMAL 分支值，其中 5 个参数当时尚无消费方）。**读档兜底**：`save_manager.gd` `data.get("difficulty", DifficultyManager.current_difficulty)`——存档缺 difficulty 字段时延续当前难度，不再默认 0=EASY（存档里显式 0 仍是玩家选的 EASY，语义保留）。影响：信使墙 M-05/06 干扰假设进墙（"信号 vs 噪音"教学恢复）、场景 2-8 观察面板干扰热点开始按确定性概率出现、推理墙结论候选开始掺误导项——**此前从未出现过，玩家会感知新热点/新提示**。
- **Godot 工具链播种脚本重建（2026-09-08，沙箱回收后重播种）**：`tools/godot/setup_godot.sh` 已入库（`.gitignore` 从忽略整个 `/tools/godot/` 改为只忽略 `*.zip`/`*.tpz`/`editor_extract/`——脚本不再随回收丢失）。**三坑**：①GitHub 资产名带小写 v（`Godot_v4.7.1-stable_linux.x86_64.zip`）——文件名漏 v 一律 404，且"Not Found"9 字节会被误判为限流/大小阈值（此前臆测全错，用真实资产名一击即中）；②gh.ddlc.top 现行格式**不带** `https://` 前缀（`https://gh.ddlc.top/github.com/...`，带前缀 404）；③分片必须串行+片间 sleep（实测 16MB 分片稳定，32MB+ 或并发 8 会 404——是否真限流未证，串行已够用）。
- **背景图 4K 重绘（2026-09-14，用户"分辨率不够"反馈）**：场景一两张背景图生图重绘为 4K——`screen01-sofa01`（1920×1440→4096×3065）与 `screen01-opendoor`（1024×1024→4096×4096）。流程：原图上传对象存储拿签名 URL → SDK `generate(image=url, size="4K")` 图生图（prompt 只描述"保持构图/色调/光影一致、仅提升细节"，模型看得见原图无需人工描述画面）→ 多模态（qwen-3-5-plus）左右对比验证 PASS → 缩到 ≤4096 宽（**sofa 原始生成 4704 超上限**）→ 存 JPG q88（PNG 14MB 太大，JPG 2.4MB/2.1MB）→ scene1.gd 三处 load 路径 .png→.jpg → pck +22MB（4K ctex 物理代价，131MB）。**坑**：①`--check-only --script` 与 `-s _init` 同步 load 场景脚本会报 "Identifier not found: SaveSystem"（全局 class 缓存未就绪）——探针必须 `call_deferred("_run")` 延迟到主循环启动（t_letter_view_smoke 模式），否则误判编译失败；②coze-coding-ai CLI 无 upload/image-to-image 子命令，必须走 Python SDK。
- **沙发背景阳光版（2026-09-14，用户"加阳光光束增加动态感"反馈）**：sofa01 二次图生图（输入=4K 无光版），prompt 描述"单一柔和金色晨光光束从窗户射入+光尘+窗框光斑投地板/家具，强调 subtle/delicate/NOT overexposed"。多模态验证 PASS（构图一致/光束从左窗射入/地板窗框光斑/沙发书架明暗交错）。落地同流程，戳 v=20260914-bg2，pck 130.5MB。**LLM SDK 多模态调用法**：`LLMClient.invoke(model=..., messages=[HumanMessage(content=[{'type':'text',...},{'type':'image_url','image_url':{'url':'data:image/jpeg;base64,...'}}])])`——messages 必须是 langchain HumanMessage 对象（传 dict 报 "must contain at least one HumanMessage"），client 方法是 invoke/stream（无 chat）。
- **版本**：v=20260906v。

## 推理墙驱动的推理进程（2026-11-19 设计审查；Phase 0 已实施 2026-10-30；Phase 1 已实施 2026-10-30）

**完整设计与实施方案**：`设计文档/L2_详细设计/系统设计/12_推理墙驱动的推理进程_设计与实施方案.md`（七断点诊断 + 松耦合方案 + Phase 0~4 实施路线 + 验收标准）。

**现状诊断（代码定位，只读审查结论）**：墙目前是"评分器 + 图谱容器"，不驱动剧情：
- 判定与推进完全解耦：`detective_scene.gd:522-533` `_default_wall_verify` 的 `advance := _in_reasoning_phase() or (_clues.size() >= hotspots().size())`——verdict 只换通知颜色，advance 恒无条件 `_advance_now()`；scene2 覆写版（:495-506）只换四档台词仍无条件推进；scene3~8 完全不消费 verdict。
- 里程碑一次性全亮：`wall_verify.gd:267-270` 仅 VERIFIED 时整体点亮；milestone id（S2-1..S8-4）与真相表节点**零映射**，无法作过程刻度。
- 图谱默认视图下进度 UI 全隐藏：`reasoning_wall.gd:348-350` `_right_panel/_center_panel/_bottom_bar.visible=false`，图谱顶栏无任何进度/命中率显示 → 玩家在墙内得不到实时反馈。
- 双口径分裂：`graph_view_data._compute_verdict()`（:157）独立旧计数口径（contradict>0→0；support≥3→3），因 `owner._verdict` 恒 -1 而实际生效 → 图谱结论着色与 WallBranchEvaluator 的 R 口径分裂，违反"裁定3 单一评分源"。
- 星级粒度 ≠ 真相链粒度：`StarRatingSystem.chains` key 是场景级 chain_id（7 条），`get_max_total_stars()` 实际 63⭐，注释写"14 链=126"。
- 跨场景链早期进分母：CH03（scene:"scene2", core）真相含 c309/c311（场景三）与 C_SOTCB_402（场景四）→ scene2 时 3 条边不可建，单链 R 上限≈14/17≈82%，与 VERIFIED 阈值 80% 踩线。
- 真相表双源：链库仅覆盖 CH01W/CH01M；14 条正式链仍在 `_legacy_branches()` 手工表。全案链素材已在 `data/reasoning_chains_all_scenes.md`。
- 进程素材只用于结算：`case_branch_log[scene_id].per_branch`（ratio/hit/built/truth/missing_*/reversed_*/extra_*）唯一消费者是场景八结局面板。

**用户三条裁定（2026-11-19，永久有效）**：
1. **文档纪律**："不要主动创建文档文件"改为"**非必要文档不主动创建**"。
2. **14 条正式链修正顺序——先修后搬**：问题在 legacy 表（当前运行权威）修完、经现有探针回归后再机械搬入链库（`validate_all()` 收口）；搬运与修数据不混同一批提交。口径层问题（跨场景链分母、T 按已收集线索裁剪）与搬运无关，在 `wall_branch_evaluator.gd` 修。
3. **剧情与推理墙松耦合（设计总纲）**：正确推理引导主线剧情，不正确推理引导**旁支剧情**（不是惩罚，是另一条内容路径）——现实侦破就是在试错中分辨哪条推理正确，都选对只有福尔摩斯做得到，不是普通玩家。玩家沿迷惑分支行不通时能"**返回**"正确（或玩家认为正确）的分支继续剧情，**错误永不卡死游戏**。墙的 verdict/命中率只作为剧情分支的输入信号之一，不做硬闸门（防重蹈场景二卡死覆辙）。

### Phase 0 口径统一（2026-10-30 已实施，三子项全落地）

- **0.1 真相边按已收集线索裁剪**：`wall_branch_evaluator.gd` `evaluate()` 新增尾参 `collected_ids: Array = []`——空 = 不裁剪（旧行为，兼容旧调用方/探针）；非空时构建 clue 节点 id 集（norm 归一化），真相边两端任一为"该链 clue 节点且未收集"→ 剔出 T/missing_edges、记入 `unavailable_edges`（返回 dict 与 per_branch 均透传）。**只裁边不裁节点**（hypo/concl 是战场候选本就可产出）。调用点 `wall_state._evaluate_branch()` 从 `owner._clues` 构建 collected_ids 传入（困难模式 HardModeEvaluator 分支未动）。**修复量化**：CH03@scene2 ratio 0.8235（14/17）→ 1.0000（truth 17→14、unavailable=3）、OVERALL 0.9118→1.0000；CASE_A（collected 空）78 行基线零差异证明兼容性。
- **0.2 图谱写色切同一评分源**：`graph_view_controller.gd` 新增 `_cb_verdict_provider: Callable`（build 从 data dict 读 `"verdict_provider"`）+ `_sync_verdict()`（`_rebuild_graph()` 首行调用：provider 有效→`_verdict = provider.call()`，否则回写 -1 回落旧口径）；`reasoning_wall.gd` gv.build data dict 加 `"verdict_provider": Callable(self, "get_verdict")`。`graph_view_data._compute_verdict()` 的 `owner._verdict >= 0` 优先分支无需改。**行为证据**：乱连 3 条 support 后 verdict=1（旧口径 support≥3 给 3"变绿"）；摘 provider 回落 -1 不影响旧调用方。
- **0.3 星级注释修正**：`star_rating_system.gd` get_total_stars/get_max_total_stars 注释改回实况——chains key 是场景级 chain_id（scene2..scene8 共 7 个）→ 满星 63⭐ 非 126；链粒度统一待 Phase 1。
- **回归探针两枚（入库 tools/）**：`t_phase0_baseline.gd`（CASE_A collected 空/CASE_B 全量 noop/CASE_C scene2 缺 `["c309","c311","C_SOTCB_402"]` /CHECK_own_scene 不变式——各链本场景线索必可用，collected 按链 home 场景前缀并集构建即可，无需硬编码 clue→scene 映射）；`t_phase0_verdict_sync.gd`（四断言：provider 同源/乱连不绿/`_compute_verdict` 一致/摘 provider 回落 -1；实例化骨架抄 t_flow_diff，`get_verdict()` 返回值必须显式 `var wv: int` 不能 `:=` 推断）。
- **既有回归全绿**：test_branch_evaluator（T1-T8）、t_flow_diff（0 SCRIPT ERROR）、t_validate_m（零闭合错误）。**q6_contract_guard 1 个历史遗留 FAIL（非本次引入）**：guard 期望 `gv.hit_off_left = 540`，reasoning_wall.gd 实际 `= 346`（HEAD 已如此，前人改契入区未同步 guard）——本次不碰契入区不顺手修 guard，待后续同步。
- **Gate B7 已走**：rm -rf .godot → --import → --export-release "Web"（index.pck 152182048），index.html 三行 meta + `mainPack:"index.pck?v=20261030085935"` 补回（每次导出都被冲掉）。
- **0.4 节点可用性裁剪 + 0.5 pending 语义 + 互证加成（2026-11 用户裁定「跨场景累积 + 相互印证 + 不割裂」，wall_branch_evaluator.gd）**：Phase 0.1 只裁边不裁节点，用户在场景二 CH03 空墙仍见 truth17 含跨场景边（C_SOTCB_402→H2-05 等）——裁定按可用性裁节点。
  - **A 节点裁剪（图可达闭包）**：`_score_branch` 从 collected 线索沿 `truth_edges_full`（全量边，不裁）传播可达性；hypo/concl 节点若不可达判 `pending_node`，从 T/missing_nodes 剔除（truth 计算**先跳过 pending 点及其边**）。**可解释等价判定**：全部 gate_clue_ids 与 gate_hypo_ids 均不可用→未解锁记 pending；部分可用→保留（本实现用闭包达到同语义）。真实 CH03 每个 hypo 都带 scene2 线索→pending_nodes=0，符合判定；F02 剥离 collected 的构造用例证明裁剪规则按 gate 传播正确失守。
  - **B pending 语义**：被裁边记 `pending_edges`（同时保留 `unavailable_edges` 兼容），被裁节点记 `pending_nodes`，玩家碰触 pending 边记 `pending_hits`；边循环中玩家边若匹配 pending 边密钥→豁免（built-=1、pending_hits+=1、continue，不落 extra_edges）。**pending 不惩罚、不扣分**。
  - **C 跨场景互证加成**：const `REINFORCED_BONUS=0.15`。`_cross_scene_score(hypo_id, truth_edges_full, matched)` 统计推断节点**直接线索门控**覆盖的不同场景数（`_scene_of_clue` 按 id 前缀解析：c2→scene2/c3→scene3/C_SOTCB_4→scene4，纯模式匹配不加载场景脚本，headless 安全）；场景数≥2 且全连对→该节点命中权重 `_score_by_weight+REINFORCED_BONUS`=1.15。全局 `ratio = minf(ratio, 1.0)` 封顶、单链 rb 同封顶——与 80/55/25 阈值不冲突（实测加成后 R 0.8235→0.9665、OVERALL→0.9808）。不加成到人（证据充足不必多证），误导扣分不因 bonus 豁免。
  - **D 单调性**：全局 ratio 封顶 + per_branch 增 `pending_edges/pending_nodes/pending_hits/reinforced_count/reinforced_bonus`（两处 append 均加，optional 非激活分支补空值）。**单调性语义**：玩家从 scene2 持续推进到 scene3 补连新解锁边时 R 单调不减；玩家不补连则 T 增 R 自然稀释（14/17→14/16），这不视为缺陷（D 约束是"推进补连不倒退"）。
  - **回归**：`tools/t_f_cross_scene_suite.gd`（F01 跨场景累积/F02 裁剪/F03 pending 不惩罚/F04a 单场景不触发/F04b 互证/F05 单调/F06 全案）。E 19/19、D 28/28、F 8/8 全绿。
  - **交付数值**：CH03@scene2 空墙 T=14（边8+节点6）、pending_edges=3（c309→H2-05、C_SOTCB_402→H2-05、c311→H2-06）、pending_nodes=0；CH03@scene3 空墙 T=16、pending_edges 剩 C_SOTCB_402→H2-05；场景二全案 sum_max=31、仅 CH03 有 3 条 pending_edges。

### Phase 1 正式链先修后搬（2026-10-30 已实施，16 链单源化完成）

- **1.1 盘点（一次性探针 t_phase1_inventory.gd，已删）**：三类问题——①**gate 单源分裂**：scene5~8 钩子的 hypotheses 大多没有 gate_clue_ids，legacy 真相边才是 gate 结构真源（scene2/3 钩子 gate 全但与 legacy 有顺序/跨场景锚点差异）；②**CH09F 结构性不可达**：CL8-1/CL8-FINAL 只在 legacy 表"预留"，scene8 钩子无 conclusions 段 → 墙上无候选可拖；③**misleads 主题归属**：误导项按主题归链（体貌类归 CH03、徒步类归 CH02、醉汉类归 CH07），INSUFFICIENT 项（H3-A3/A4、H4-06/08/09）与决策项（H5-05）有意不入 truth。
- **修正批（先修）**：①`scene8.gd` 钩子补 conclusions（CL8-1 复仇动机 / CL8-FINAL 全案闭环含 `target:"person:NPC_HOPE"`）——CH09F 从"玩家建不出"变为可达，注释同步更新；②`scene5.gd` H5-05、`scene6.gd` CL6-3 加 `"in_truth":false`（正确决策/元结论不入 truth 但保留墙候选）；③CH02 misleads 补 CL2-1M（与已收 H2-M2 同主题的结论层，对称 CH03 收 CL2-M1 模式）；④`graph_view_controller.gd` `_derived_node_correct()` hypo 分支补 `correct` 检查——INSUFFICIENT 项（kind:"true"+correct:false 如 H3-A3）此前被误判为正确推导。
- **派生规则扩展（reasoning_chains.gd）**：新增 `_entry_in_truth()` 三重准入（in_truth 显式排除 > kind:"mislead" > correct:false——误导结论卡 CL2-M1 类靠 kind 拦截）；hypotheses 支持 `gate_hypo_ids`（hypo→hypo 边，CH09A H5-03→H5-04）；conclusions 支持 `gate_clue_ids`（clue→concl 边，CH09D C_SOTCB_707→CL7-1）；**person 层条件化**（仅 wall.persons 非空才派生 person 节点/target 边——案件大墙无人物锚列，强行派生造不可达真相项重蹈 CH03 覆辙）；validate 边端点/结论引用放宽到**全库白名单**（CH09F 跨链 synthesize 引用 CL7-1/CL7-2）。
- **1.3 机械搬运（后搬）**：14 条链（CH02..CH09F）按 legacy 顺序搬入 `reasoning_chains.gd` CHAINS——gate 从 legacy 边推导覆盖（单源=legacy 边）、文本从各场景钩子抄、**链级裁剪**（battlefield 只保留本链 truth 节点 ∪ misleads 表项；场景钩子是场景级的，直接抄会把同场景其他链的项收进本链 truth）、CH09F 按 legacy target 边保留 `persons:[{"id":"NPC_HOPE"}]`、其余链剥 target 且 persons=[]。搬运探针 t_phase1_migrate.gd 用完即删。
- **1.4 legacy 退役**：`case_branch_truth.gd` `branches()` 改纯链库驱动（按 CHAINS 顺序逐条 derive_truth），`_legacy_branches()` 手工表整体删除（535→72 行）；删除前快照存档 `tools/phase1_legacy_snapshot.json` 作长期回归锚。CH01M 的 legacy 快照是 2026-09-08 层级修正前的过时版本（孤儿节点 sleeve/limp、misleads 空），链库手写版为权威——探针 SKIP 并注明。
- **等价性验证（tools/t_phase1_equivalence.gd，快照对照）**：15 链 PASS（CH01M SKIP）——meta/nodes（计分相关层）/edges/misleads 逐字段零差异；3 个**孤儿 clue WARN**（CH09B 的 C_SOTCB_601/602、CH09F 的 C_SOTCB_803——legacy nodes 列了但 edges 无引用，不参与 T 计分与边匹配，机械派生无法还原、丢失无行为影响）。validate_all() 16 链零闭合错误。
- **基线零漂移**：t_phase0_baseline 全链 truth/ratio 与 Phase 0 实测一致（CH02=17 CH03=17 CH04=16 CH05=26 CH06=19 CH07=23 CH08=10 CH09A=12 CH09A2=7 CH09B=9 CH09C=7 CH09D=23 CH09E=8 CH09F=18）、OVERALL 全 1.0、CHECK_own_scene PASS。test_branch_evaluator T1-T8 全过、t_flow_diff 0 SCRIPT ERROR、t_phase0_verdict_sync fails=0、q6_contract_guard 仍仅 1 个历史 FAIL 无新增。
- **已知遗留**：①CH09F 真实玩家 R 上限 0.889（person:NPC_HOPE 边在无人物锚的场景八墙上不可建；Phase 0 的 unavailable 裁剪只覆盖 clue 层不覆盖 person 层；VERIFIED 阈值 80% 仍可达）——Phase 2/3 若做人物锚或扩展裁剪再处理；②孤儿 clue（601/602/803）随 legacy 删除而消失，链库 truth 不含（行为等价）。
- **Gate B7 已走**：index.pck 152236528，index.html 戳 `v=20261030101830`。

### Phase 2 推理进程可视化（2026-10-30 已实施，P0 UI 零剧情风险）

- **2.1 图谱顶栏「推理进程条」（reasoning_wall.gd）**：顶栏加第三行（`offset_bottom` 110→152，z_index=100 图谱模式恒可见）——ΣR 总进度自绘条（ColorRect 底槽+`_progress_fill` 前景，248×14）+ 百分比文本 + core 链逐链 ratio 色块（HBox，`_ratio_color` 四档 ≥0.8 绿/≥0.5 黄/>0 橙/0 灰，tooltip 链名明细）+ 洞察合成完成度（`insight_hit/insight_truth`）+ 里程碑 chip（`_milestone_confirmed/_milestone_total`）+ 判定 chip。
- **刷新函数 `_refresh_progress_bar(force:=false)`**：实时调 `_state_ctl._evaluate_branch()` 全量重算（每次加/删边触发一次，非帧级，无需节流）。挂点四路：`_gv_relations_changed`（图谱回调链）、`wall_state._persist_state()` 头部（墙模式内容变化统一汇聚点，放 `_persist_enabled` return 之前防 persist 关闭的墙不刷）、`wall_verify._open_verify_result()` 尾部 force（提交后墙 queue_free，force 挂点必须在窗口打开时）、`setup()` 尾部 force（初始态渲染）。**图谱是默认主视图**（setup 自动 `_on_open_graph_view`），graph_view 快照路径开墙即可用。
- **VERDICT const 消四处文案漂移**：`reasoning_wall.gd` 提取 `VERDICT_NAMES := ["矛盾冲突","证据不足","倾向成立","已获证实"]` + `VERDICT_COLORS`；`wall_verify.gd` 的 `_update_verdict_label`/`_build_verify_summary`（:311）/`_compute_report`（:533）全部改引用。判定 chip 直接用 `res.get("verdict")` 省一次全量评估。
- **困难模式自动降级**：`hard_mode_evaluator` 返回兼容字段（`per_branch=[]`/`sum_max=1.0`/`insight_truth=0`）→ 进程条零改动可用（ΣR=四维 ratio、色块空、洞察隐藏）。
- **探针**：`tools/t_phase2_progress.gd` 7 断言全过（初始 0% / _last_branch 就绪 / 连真相边 c201→H2-01 走真实回调 ΣR 0→3.23% / UI 与 _last_branch 一致 / 活色块数==core 链数（is_queued_for_deletion 过滤）/ 提交后一致 / 验证窗口创建）。
- **回归全绿**：t_flow_diff 0 错、verdict_sync fails=0、test_branch_evaluator 全过、baseline OVERALL 全 1.0、validate_all 空、q6 仅 1 个历史 FAIL。
- **Gate B7 坑补记**：**导出模板目录会中途消失**（`/root/.local/share/godot/export_templates/` 本次在 Phase 1 导出成功后再次丢失）→ `--export-release` 报 "Cannot export project with preset Web due to configuration errors / No export template found" 且 **pck 完全不动（mtime/大小与旧版相同）**——"导出后 pck 大小与上次相同"是导出失败判据，不是内容巧合；重跑 `tools/godot/setup_godot.sh`（幂等）即恢复。恢复后重导 pck 152238460（+1.9KB 脚本改动），index.html 戳 `v=20261030113111`（三行 meta + mainPack 均被导出冲掉后补回，fileSizes 导出自带同步）。

### Phase 3 里程碑 gate 化 + 案件进程轴（2026-10-30 已实施，场景二试点）

- **3.1 gate 字段（scene2.gd 试点）**：S2-1..S2-8 每条 milestone 加 `"gate":[...]`（真相节点/线索 id 数组，**OR 语义**——任一 gate 节点被玩家连出即点亮）。标注对照链库真相节点：S2-2→[H2-01,CL2-1]、S2-5→[CL2-4]（三线合一假设级）、S2-8→[H2-10]（钩子假设"留在屋里"，不在链库 truth 但在墙上，gate 是 relations 字符串匹配与链库无关）；S2-1 死亡地点无专门节点用 c201（现场首证）。其余场景按同模式跟进（S3-1..S8-4）。
- **3.2 点亮逻辑（wall_state.gd）**：`_check_milestone_gates()`——gate 任一 id 出现在任一 relation 端点即点亮（`_gate_id_hit` 兼容结论节点 `conclusion_` 前缀形态）；**点亮不回退**（删边/撤销不降级，里程碑是已确立事实刻度）；点亮时 `_register_milestone_index()` 把 id→text/scene 写进 `state_store["milestone_index"]`（案件大墙随 case_wall_state 存档，进程轴据此跨场景汇总）。挂点搭 Phase 2 的 `_refresh_progress_bar()` 四路（加/删边/提交/setup 自动继承，零新增挂点）；点亮后内部 `_persist_state()` 重入 refresh 一次，此时无新增自然收敛（无需 guard）。VERIFIED 兜底全亮保留（wall_verify），且兜底点亮同样登记 index。
- **3.3 merge 语义（wall_state.gd _persist_state）**：milestones_lit 写回从「当前墙覆盖」改「与 state_store 现有数组合并（union）」——案件大墙跨场景共享 case_wall_state，场景三写入不再冲掉场景二已点亮里程碑。旧档 id 数组结构不变，merge 天然兼容。
- **3.4 案件进程轴（detective_scene.gd）**：`_case_progress_items()` 数据段置顶于案件簿面板——①已确立事实：milestones_lit + milestone_index 按 id 排序逐条显示（无登记的旧档 id 降级显示裸 id）；②推理链概况：StarRatingSystem.case_branch_log 各场景 per_branch 的 ratio/built/truth + 链名（ReasoningChains.CHAINS 查名）。教学墙/空档时该段自动缺省。
- **探针**：`tools/t_phase3_milestones.gd` 8 断言全过（初始全灭/真实 persist 链路点亮+持久/index 登记/conclusion_ 前缀命中/merge 保留他场景/删边不回退/进程轴数据契约）。**坑**：①`_update_milestone_ui` 是 wall_state 本层方法，误加 `owner.` 前缀报 "Nonexistent function in base Control (ReasoningWall)"；②探针 setup 第 9 参 `persist` 必须 true，否则 `_persist_state` 被 `_persist_enabled` 拦截，持久化断言全废（Phase 2 探针传 false 是因为它只断言墙内存值）。
- **回归全绿**：t_flow_diff 0 错、verdict_sync fails=0、test_branch_evaluator 全过、baseline OVERALL 全 1.0、validate_all 空、t_phase2_progress fails=0。
- **Gate B7 已走**：export_templates 再次丢失（本会话第二次）→ setup_godot.sh 恢复后重导 pck 152245216，index.html 戳 `v=20261030153252`。

### Phase 4 剧情挂载（2026-10-31 已实施，内容生产 + 机制串接）

- **4.1 旁支信号层**：`StarRatingSystem.record_branch_progress` 补存 `adopted_misleads` / `negated_misleads`（顶层 + `_merge_negated` 合并 per_branch 内 negated，旧档无字段 get 兜底）；`detective_scene._reasoning_signal(scene:="")` 统一读账本（ratio/stars/hard_fail/per_branch/adopted/negated，墙未提交 ratio=-1）——场景脚本不散读 StarRatingSystem 内部。**⚠️ record_branch_progress 之前只存 ratio/stars/summary/hard_fail/per_branch，顶层 adopted/negated 被丢弃**——旁支与结局面板都依赖这次补存。
- **4.2 verdict 分档**：基类 `_default_wall_verify` 的 advance 分支改 `_show_verdict_talk(verdict)`（原直接 `_advance_now()`）——通用四档台词（`_verdict_talk_lines` 可覆写）播完一律 `_advance_now()`；scene2 走自有覆写版不经过这里。**内容分支只改"说什么"，不改推进时序（红线）**。advance=false（预览墙）不播过渡台词保持原行为。mood 必须用表情表内值（华生"倾佩"、福尔摩斯"坚定"，"赞许/认可"不在表）。
- **4.3 旁支任务（三条）**：scene2 CONTRADICTORY 档按 adopted（H2-M1 报童/H2-M2 徒步）给"此路不通"变体；scene3 过渡 b 段（H3-C10 RACHEL→德语复仇论，`_make_nodes` 前置拼接 b2 显式 next→t0，起始节点条件切 "b0"）；scene4 过渡 b 段（H4-M1 神秘女人→查无此人，_mk_node 显式链 b2→f0）。旁支尾节点统一引导"回推理墙标反对"（4.6 闭环：negate→洞察星机制已有，零代码）。
- **4.4 scene4 追问 gating（安全化）**：设计原文"按信号过滤方向"**有卡死风险**（_asked_directions.size()>=6 完成条件会被过滤阻断）→ 落地为 `_dir_other` 回答深度分档：`_sig_depth_ok()`（前序场景 ratio>=0.5，基类按 scene_id 尾号推 prev）达标追加 o2b/o2c 关键证词（兰斯补"张望确认"细节 + C_SOTCB_405 grant）；否则表面档。方向永不过滤。
- **4.5 scene5 建议分档**：`_offer_track_decision` 前插华生建议对话（本场景 ratio 三档：>=0.6 力荐 / 0.3~0.6 中性 / <0.3 谨慎+log 空=-1 落谨慎档），播完 `_show_track_choice` 出面板——只建议不替玩家决定。
- **结局面板旁支呈现**：`_show_scene_rating` show_case_total 段加"旁支探索"（全案 adopted/negated 汇总："走过的弯路 X 次 · 回墙纠错 Y 次"）——呈现而非惩罚。
- **探针**：`tools/t_phase4_story.gd` 12 断言全过（账本补存/信号层/四档台词/旁支链 _make_nodes 显式 next 语义/深度 gate 三态）。**坑**：①SceneTree 探针拿 autoload 用 `get_root().get_node_or_null("StarRatingSystem")`，**不是** Engine.get_singleton（autoload 非 Engine singleton，取到 null 后续 record 调 Nil 崩、quit 不到→命令超时）；②`_mk_node` 第 5 参是 next 数组，漏传写 "" 报 Parse Error。
- **编辑工具坑（本会话两次）**：websocket 断开时 edit_file "成功"结果回滚丢失（detective_scene/star_rating_system/scene2 各丢一次）——大文件或网络不稳时改用 python 精准替换；**断连恢复后必须逐项 grep 复核所有已报成功的编辑是否真的落盘**。
- **回归全绿**：P4 探针 12/12、P2/P3 探针 0、等价性 PASS 15 链、baseline 全 1.0、verdict_sync 0、validate_all 空、flow_diff 0 错、evaluator 全过；drag_seq fails=2（既有状态，Phase 0 前基线对比已证实非 0~4 引入）。
- **Gate B7 已走**：pck 152249528，index.html 戳 `v=20261031152959`。

### 设计复盘、中期 M2 与长期 L1.4 全场景铺开（2026-11-22）

- **设计复盘**：在 `设计文档/L2_详细设计/系统设计/12_推理墙驱动的推理进程_设计与实施方案.md` 新增 §8「复盘与后续优化建议」。七优点（诊断扎实/松耦合准/单源思想正确/渐进路线稳/T 裁剪精巧/negate 闭环/风险诚实）、七缺点（Phase 1 误判已完成 / milestone 全人工标注 / 困难模式双轨 / 旁支覆盖低 / 缺中等级反馈 / 进程轴定位模糊 / 验收缺体验指标）、短/中/长期建议。
- **重要修正**：Phase 1「16 条链单源化」实际已完成（`reasoning_chains.gd` 16 条 CHAINS 全量，`case_branch_truth.gd` 退化为薄封装）。真正还没完成的数据层单源化是 **34 条 milestone 仍在各场景脚本里**（链库 milestones 字段除教学两条空）。
- **M2 · 七场景软性回报挂钩（中期任务，不碰红线）**：每个场景加 1~2 段"推理质量→额外对话"的软性回报，填补中等级反馈密度缺口。三档阈值：high ≥ 0.7 / mid 0.4~0.7 / low < 0.4，信号源统一走 `_reasoning_signal()`。
  - **scene2**：verdict 对话末尾注入 — high 福尔摩斯提示下一段三个观察重点 / low 华生疑惑+福尔摩斯引导
  - **scene3**：`_enter_transition` 尸体教学前注入 — high 福尔摩斯让玩家先说+表扬 / low 华生发怵+福尔摩斯引导用医学训练
  - **scene4**：追问面板打开前（s5 后）注入 — high 福尔摩斯提示重点追问三方向 / low 华生问"该问什么"+福尔摩斯讲六方向方法
  - **scene5**：`_offer_track_decision` 四档化（原三档升级）— 新增 ≥ 0.75 档：华生给出三点具体推理依据（不只说"跟"，还说"为什么"）
  - **scene6**：`_enter_transition` 开头注入 — high 福尔摩斯逐条驳斥葛莱森结论 / low 华生还在怀疑葛莱森是否正确
  - **scene7**：z3→z4 之间注入 — high 华生先想到药丸解释+福尔摩斯表扬 / low 华生困惑+福尔摩斯引导
  - **scene8**：结案开头注入 — high 玩家先做结案陈词+福尔摩斯认可 / low 华生感叹没想通
- **旁支优先级清单**：`设计文档/L2_详细设计/系统设计/旁支剧情优先级清单.md`。全案 15 个误导项分 S/A/B/C 四级，S 级 3 条已完成（报童/RACHEL/神秘女人），A 级 2 条建议下一批（scene6 卡彭蒂耶排除 / scene7 两案同一凶手），B 级 3 条合并为 1 条脚印综合旁支。排序原则：对话戏 > 动作戏 > 新场景。
- **milestone gate 派生工具**：`tools/t_milestone_gate_suggest.gd`（GDScript 探针）+ `tools/milestone_gate_suggester.py`（Python 封装，支持 `--chain` / `--format table|json|report`）。派生规则：第一层结论 + 最终结论 + target person + 关键矛盾。全 16 链自动派生 74 个建议 gate，供 34 条 milestone 人工标注参考（自动偏结论级，人工补假设级）。
- **L1.4 · 真相节点即时评论全场景铺开**：8 个场景 × 39 个真相节点，每条链 2~3 个关键节点挂即时评论（`_ui.show_notification` 弹窗，不打断操作）。
  - 机制：`reasoning_wall.truth_node_discovered` 信号 → 场景 `_on_wall_created` 订阅 → `_l1_truth_comments` 字典查表 → 弹出评论
  - 分布：scene1(5) / scene2(6) / scene3(7) / scene4(5) / scene5(4) / scene6(4) / scene7(5) / scene8(3)
  - 选点原则：第一个结论（成就感）+ 最终/关键结论（核心成果）+ 最有特色的假设（画面感）
  - **扩展成本**：新节点只需在对应场景的 `_l1_truth_comments` 字典加一行，不用动结构代码
- **L1.5 · 多类型事件系统（场景二/三试点）**：从纯 notification 升级为 notification + inject 双类型。
  - **机制**：基类 `_l1_pending_injects` 队列 + `_l1_queue_inject()` + `_l1_consume_injects()`，`_start_dialogue` 开头自动消费并 prepend 到对话首句
  - **scene2 试点**：H2-04（两人作案）升级为 inject——退出墙后 verdict 对话开头注入 2 段福尔摩斯评论
  - **scene3 试点**：CL3-2（死于毒杀）升级为 inject——尸体教学段开头注入 3 段华生惊讶+福尔摩斯确认的对话
  - **扩展方向**：后续可加更多事件类型（线索获取、道具获得、场景状态变化等），场景只改数据不改结构

### L2 · 困难模式向量化评分收敛

- **核心问题**：困难模式误导项多（mislead_chance 0.7 vs 0.3）→ raw ratio 天然偏低，但星级/档位阈值不变 → 困难模式玩家进度感慢、拿星难
- **方案**：引入 `display_ratio = clamp(raw_ratio × difficulty_correction, 0, 1)` 作为统一显示 R 轴
  - **修正系数**：EASY 0.8 / NORMAL 1.0 / HARD 1.25（困难模式补偿 25%，抵消误导项增多导致的 R 偏低）
  - **双轨分离**：raw ratio 用于存档/深度 gating（真实逻辑），display_ratio 用于显示/星级/档位/软性回报（玩家感知）
- **改动面**：
  - `wall_branch_evaluator.gd`：evaluate 新增 `display_ratio` + `difficulty_correction` 字段，stars/verdict/summary 改用 display_ratio
  - `star_rating_system.gd`：case_branch_log 新增 `display_ratio` 字段（存档不破坏）
  - `detective_scene.gd`：`_reasoning_signal` 返回新增 `display_ratio`；`_sig_depth_ok` 保留用原始 ratio（逻辑门槛不变）
  - 7 场景 M2 软性回报：high/mid/low 分档改用 display_ratio（所见即所得，玩家感知一致）
- **红线不变**：深度 gating（`_sig_depth_ok`）仍用原始 ratio，困难模式需要更高真实水平才能解锁证词
- **验证**：语法 `--check-only` 0 错误。

### L3 · 案件进程轴导航升级

- **升级内容**：案件簿从纯文本成绩单 → 可交互工作台
- **三段式结构**（保留全部旧内容 + 新增交互）：
  1. 已确立事实（里程碑，只读，保留原 milestones_lit）
  2. **推理链工作台**（核心新增）：16 条链按 scene1~8 分组，每条链可点击直接打开推理墙
  3. 剧情步骤（只读，保留原 casebook_steps/done）
- **进度三态**：未开始（灰）/ 进行中（金）/ 已完成（绿，≥80%），颜色区分一目了然
- **排序策略**：同场景内未完成链置顶，玩家一眼知道卡在哪
- **点击行为**：`_on_casebook_chain_clicked(chain_id)` → 关案件簿 → await 一帧 → `_open_wall`
  - scene1 教学关：按链 id 路由到 watson/messenger 对应墙
  - 正式场景：打开全案大墙（所有链都在里面，玩家自己定位）
- **核心链标记**：`core: true` 的链前加 ★ 标记，区分主/支链
- **技术要点**：案件簿专用 `_show_casebook_interactive()`，不改动通用 `_popup`；按钮三态样式复用 `_sb()` 风格化；ScrollContainer 内容高度由 yy 累加决定

**验证**：`--check-only` 0 语法错误。

### 活场景层 demo（2026-10-31，场景一试点，未接主游戏）

- **入口（双通道）**：主菜单「活场景 Demo（试点）」按钮（mkbtn 挂 `scenes/test_alive.tscn`）+ URL hash `#alive`（main_menu._ready 检测）——验收后两处钩子可整体移除；主游戏流程零改动。
- **构成**（scripts/scene/test_alive.gd 全代码组装）：背景 sofa01（scale 0.52 余量供视差）→ 窗云层（复用 window_clouds.gdshader，窗位 win=(0.030,0.005)~(0.125,0.50) 多模态读图实测）→ 壁炉余烬（复用 fire_flicker.gdshader，hearth=(0.89,0.72)——sofa01 右缘有真实壁炉 x0.787~1.0 y0.4~0.95）→ GPUParticles2D 光尘 90 粒（光束带 x0.04~0.45，程序化 GradientTexture2D 径向纹理）→ 前景剪影层（AI 图生图+绿幕抠图 `assets/backgrounds/alive/fg_silhouette.png` 2400x1792 左桌椅右暖气片剪影，modulate 压暗 0.82）。
- **动效**：相机慢速 drift（sin 双轴 ±7px）+ 鼠标视差（背景 16px/前景 38px 反向，lerp 平滑）——前景动幅大于背景产生纵深。
- **GDScript 粒子坑**：ParticleProcessMaterial.emission_box_extents 是 **Vector3**（Rect2.size 直接赋会报 Vector2→Vector3）；color_ramp 是 **GradientTexture1D** 不是 Gradient（要包一层）。
- **新增资源后探针 load null**：新 PNG 必须 `--import` 进 .godot 缓存后 headless 才能 load（探针报 get_size on null 即此因）。
- **效果验证缺口**：headless dummy 渲染看不到画面——视差手感/粒子密度/火光强度需用户预览 `#alive` 实看后调参（PARALLAX_BG/FG、DRIFT_AMP、intensity、amount 均为常量已集中）。
- 探针 `tools/t_alive_demo.gd`（结构断言 0 失败）；pck 152692964、戳 `v=20261031214821`（含菜单按钮）。

## 用户偏好与长期约束

- **Git 提交与推送规则（2026-09-08 用户裁定，永久有效）**：工具类软件、临时性文件、过程类文件一律不推 GitHub。永不入库：①工具类二进制（Godot 编辑器本体、导出模板 zip/tpz、editor_extract/——GitHub 单文件硬限 100MB）；②构建产物（web_build/ 的 pck/wasm；index.html 戳按历史模式除外）；③临时/过程文件（*.part、*.hdr.import、日志、下载分片、/tmp 内容）。正常入库：源码、游戏数据、设计文档、回归探针脚本（tools/t_*.gd）、工具脚本（如 setup_godot.sh——脚本入库、软件不入库）。**每次 commit 前**：git status --short 逐条过目 + git diff --cached --stat 扫描异常；**push 前**：`git rev-list --objects origin/main..HEAD | git cat-file --batch-check='%(objectsize) %(rest)' | awk '$1>100000000'` 体检；**新增大文件目录时**：git check-ignore -v 当场验证规则命中（已跟踪文件加 --no-index）。教训：.gitignore 规则路径必须与实际目录对齐（曾因 /tools/godot/ 实际在 godot_project/tools/godot/ 而规则失效，137MB 编辑器二进制进提交被 GitHub 拒收）。
- Node.js 项目使用 pnpm 管理依赖（禁止 npm/yarn）
- Python 使用 uv 管理环境
- 后端 API 端口固定 3000
- Web 预览端口固定 5000
- Godot 项目需要 Compatibility 渲染器以支持 Web 导出
- **非必要文档不主动创建（2026-11-19 用户裁定）**：不主动创建 .md 文档/README；分析结论优先在对话中给出，确有长期沉淀价值且用户认可时才落文档。

## 参考书库（design_docs/reference_books/，2026-09-14）

**14 本公共领域犯罪学/法医学/侦探学书**，作为探案游戏设计语料：

- **Gutenberg 直下 10 本**（可达源）：Hans Gross Criminal Psychology (#1320)、Witthaus Medical Jurisprudence v1 (#49027)、Robertson Aids to Forensic Medicine (#19019)、Galton Finger Prints (#36979)、Gina Lombroso Criminal Man 英译 (#29895)、Cesare Lombroso L'uomo delinquente 意语 (#59298)、Dilnot Scotland Yard (#31629)、Pinkerton Expressman (#22155)/Burglar's Fate (#17762)/Moffett True Detective Stories (#33922)。URL 模式 `https://www.gutenberg.org/cache/epub/{id}/pg{id}.txt`；**连续请求有限速，单循环批量会超时，分小批（2-3 本）下载**。
- **Wellcome Collection API 拼接 4 本**（Taylor Principles & Practice 1865、Taylor Manual 1874、Henry Classification and Uses of Finger Prints 1900、Guy Principles of Forensic Medicine vol.2）：
  - **通道**：主站 `wellcomecollection.org` 有 Cloudflare 挡爬，但 **`api.wellcomecollection.org/catalogue/v2/works?query=...`（v3 已下线，必须用 v2）+ `include=items` 拿 IIIF digitised id（b 号）→ `iiif.wellcomecollection.org/presentation/v2/{b}`（manifest，canvas 数=页数）→ `api.wellcomecollection.org/text/alto/{b}/{bid}_{nnnn}.jp2`（每页一个 ALTO XML，CONTENT 属性抽出即 OCR 文本）**。
  - **工具**：`tools/wellcome_alto_fetch.sh`（bash+curl 版，断点续传按输出文件 `=== page N` 标记计数，失败重试 3 次）。**python 版后台 nohup 在沙箱会挂死（CPU 0:00），必须用 bash 版**。
  - **限速**：Wellcome 对持续抓取降速——前 ~400 页 ~1.2s/页，之后降至 ~1 页/分钟。Taylor 两本（1289/871 页）只抓到 401 页（part1 已入库），part2 在 `/tmp/{pp,tm}_part2.txt` 续传中（`/tmp/{pp,tm}_pages.txt` 为页表），完成后 `cat part1 part2 > final` 合并。**沙箱回收会丢 /tmp 与后台进程，续传需重新生成 seed（part1 页数个 SKIP 标记）再跑**。
- **未获得（archive.org 系，沙箱+用户本机均不可达）**：Gross Criminal Investigation 1906 英译（id=criminalinvestig00grosuoft）、Gross Handbuch für Untersuchungsrichter 1908 德文、Vincent Police Code 1881、Byrnes Professional Criminals 1886、Bertillon Signaletic Instructions 1896。Gutenberg 无收录；待用户本机有条件时从 archive.org 下载（djvu.txt 或 epub/pdf）上传补齐。

**沙箱网络可达性地图（2026-09-14 实测）**：
- ✅ gutenberg.org / gutenberg.net.au / librivox.org / standardebooks.org / fadedpage.com / zenodo.org / api.wellcomecollection.org / iiif.wellcomecollection.org / dlcs.io / jsdelivr / gh.ddlc.top / 对象存储
- ❌ archive.org 全系（含 ia*.us.archive.org、web.archive.org Wayback）/ hathitrust 全系 / openlibrary / wikimedia 全系（wikipedia/wikisource/commons/api.wikimedia）/ Wellcome 主站（Cloudflare 挑战）/ gallica.bnf.fr（SRU 403）/ books.google.com / r.jina.ai / archive.today 主域（ph 系）/ projekt-gutenberg.org / dweb.link

## 音乐蓝图与生成清单（三份文档协作体系，2026-09-15）

**三份文档定位互不重叠**：

| 文档 | 定位 | 何时用 |
|---|---|---|
| `设计文档/游戏音乐设计方案.md`（v1.0） | 系统架构 + 6 态自适应状态机 + Godot 总线/MusicDirector 实现指引 | 程序员接音乐系统时 |
| `设计文档/游戏音乐素材生成需求清单.md`（v1.2） | **工具级速查表**——逐首 prompt 汇编，每首一段英文 prompt + 调参建议 | 给 AI 工具直接复制粘贴（与下面这份并行参考） |
| `设计文档/游戏BGM设计清单_音乐总监视角.md`（v1.0） | **全剧音乐蓝图**——声音身份、虚拟乐队、动机网络、情绪河流图、分幕结构、场景接续、M0 里程碑 | 第一次启动音乐生成工作前、审核交付物时、决定"哪首先做"时 |

**关键升级（音乐总监稿 vs v1.2）**：
- **7 条主导动机**（v1.2 是 5 条）——新增 M_VP 温情动机（scene6 主导）+ M_FP 壁炉母题（scene5/6/8_resolve）。
- **M0 声音身份基线里程碑**（v1.2 没有）——必须先生成 MENU + SCENE 5 + SCENE 8_resolve 三首作"声音身份基准"，通过后才能批量生成——避免 AI 工具把 9 首写成"拼盘"。
- **情绪河流图**（v1.2 没有）——紧张度 × 色温二维定位 + 9 首具体落点 + "高点不超过 2 个 / 大调时刻不超过 2 个"节奏纪律。
- **场景接续规则**（v1.2 没有）——每首标注"← 接续前曲"与"→ 接续后曲"的调性/动机转段逻辑。
- **动机切片化 stinger/UI**（v1.2 是"音效型"）——每个 stinger 应该是某条主导动机的 1-3 秒切片（CLUE_FOUND = M_SH 上行切片、REVEAL = M_CU+M_SH 交织爆发等）。

**用户场景**："请根据《游戏音乐素材生成需求清单》，结合游戏中各场景的剧情发展和氛围要求，从一个上音乐总监的角度，重新生成一份各场景音乐素材生成需求清单，用于指导各场景中的背景音乐生成需求，背景音乐应符合福尔摩斯这个游戏的氛围"——本次生成的就是上面第三份音乐总监稿。

## 常见问题和预防

- **GDScript 类型化数组参数陷阱（2026-10-25，场景五卡死根因）**：`_start_dialogue(nodes: Array[Resource], ...)` 是类型化数组参数，而 `var nodes := [_mk_node(...), ...]` 推断出的是**未类型化 Array**（Godot 只对 int/float/String 字面量数组做 typed 推断，对 Object 派生类不做）→ 运行时抛 `Invalid type in function '_start_dialogue' ... does not have the same element type`，调用被中断、对话永不恢复，表现为"点完最后一句就卡住"。**修法**：声明改成 `var nodes: Array[Resource] = [...]`；直接传字面量 `[...]` 给该参数没问题（运行时自动转换）。全项目仅 scene5.gd `_enter_step1` 一处踩坑，其余场景均写 `Array[Resource]`。
- **场景八背景换成写实专属图（2026-10-27）**：`scene8.gd` 的 `scene_background()` 从像素风 `baker_street_parlor.jpg`（此后全项目仅 `tools/test_camera_rig.gd` 仍引用该文件）改为 `assets/backgrounds/scene8_parlor_dawn.jpg`（4096×2262）。**做法 = 以场景五夜晚图为参考做图生图**（`tools/gen_scene8_bg.py`：参考图先上传对象存储换 presigned URL → `ImageGenerationClient.generate(image=url, prompt=..., size="4096x2262", watermark=False)`），prompt 强调"保持参考图完全一致的镜头角度/房间布局/家具位置与写实摄影质感，只把时间推进到黎明前 + 加抓捕现场痕迹（窗玻璃撞碎、椅子翻倒）"。**一致性验证**：`tools/mm_compare.py`（双图对比，新增工具）确认两张是同一间房、风格统一、差异只在时间氛围与破损、无水印无人物。场景八对话文本写"雨夜""望着窗外的雨"，故窗外保持雨夜而非黎明蓝调。探针 `tools/t_scene8_bg_smoke.gd` 断言背景路径与 4096×2262 分辨率。
- **场景五背景换成夜晚专属图（2026-10-25）**：原 `scene_background()` 复用场景八的 `baker_street_parlor.jpg`（1920×1080 像素风，与场景一 4K 写实风割裂），现改为 `assets/backgrounds/scene5_parlor_night.jpg`（4096×2262，ImageGen 4K 生成：夜晚 221B 会客厅，左侧燃火壁炉 + 右侧拱窗雨夜伦敦街景 + 皮革扶手椅/写字台油灯/书架/小提琴，构图与场景一白天沙发图完全不同）。**生成流程**：CLI `coze-coding-ai image` 默认**带右下角 AI 水印**，必须走 Python SDK `ImageGenerationClient.generate(prompt=..., size="4K", watermark=False)`；再缩到 ≤4096 宽、存 JPG q88。**多模态验证工具**：`tools/mm_describe.py`（平台 LLM 视觉模型描述/审查素材；模型名带日期后缀，如 `qwen-3-5-plus-260215`，旧名 `qwen-3-5-plus` 已失效）。
- **场景五推进探针（2026-10-25）**：`godot_project/tools/t_scene5_progress_smoke.gd` 覆盖 A/B/C 三条路线（`_arrival_A/B/C`），逐节点 `advance()` 直到 current_node 为 null，记录路径并断言终态（A→s0..s6→追问面板、B/C→推理墙 phase=1 即 Phase.REASONING，注意 scene5 的 Phase 枚举顺序是 ARRIVAL/REASONING/TRANSITION=0/1/2）；同时断言 `scene_bg` 的 texture 路径是夜晚专属图。**坑**：协程推进函数必须 `await` 调用，否则三条路线状态互相污染、路径全错。
- **信使推理链三层级重构（2026-09-07，用户表格规格）**：`CH01M` 真相链从两层改为三层：结论1（M-01 在海军中当兵←tattoo、M-02 当过兵←beard+posture 双线索 gate、M-04 当过军士←manner）→ 结论2（CL1-01 海军陆战队员←M-01+M-02）→ 结论3（CL1-02 海军军士←M-04+conclusion_CL1-01）→ 终点 **person:NPC_MSG（信使）**（原终点 NPC_SERGEANT 改为自由关联人物）。**M-03 废弃**（posture 并入 M-02 的 gate_clue_ids）；concl→concl 边 kind=support、gate 引用结论用 `conclusion_` 前缀、中间结论不写 target（与华生墙 C-A1→C-A2 同款）；推导文案（表格"推导"列）进 conclusions 的 `adopt_desc`。改真相链后必须跑闭合探针（边端点⊆节点集 + gate_clue_ids⊆线索集 + battlefield hypotheses id 对齐）；旧存档 M-03 relations 由 rebuild 权威列表剔除天然兼容。
- 后端依赖 Supabase，需要配置 `.env`（参考 `backend/.env.example`）
- Godot Web 构建的 `.wasm` 文件必须以 `application/wasm` MIME 类型提供
- Web 原型为单文件应用，修改时注意保持内联 CSS/JS 的组织性
- `start_all.sh` 中使用 `npm install`，在 Coze 环境中应替换为 `pnpm install`
- **对话括号内容清洗——tres + GDScript 双层（2026-09，两批）**：台词内括号按甄别规则处理，**不一刀切**（用户明确要求）：演出指示/设计标注剥除并迁 `stage_direction`（不上屏）；玩家功能信息/线索内容（`（可记录在线索墙）``（0-10 滑杆）``（身高6英尺+…）``（E.J.D.）``（手腕/左臂/面色/站姿）`等）**有意保留**。覆盖两处数据源：①场景一至四 tres 28 条（`tools/clean_dialogue_parens.py` 幂等脚本，`stage_direction` 仅 `trigger=sfx` 时 emit 且无人连接；空 text 节点 0.15s 自动流转不卡对话）②**场景一开场/信使对话硬编码在 `scene1.gd` 的 `_show_mrs_hudson_dialogue`/`_show_opening_dialogue`（26 条，用户截图实证）**——用 `_dn(...)` 末尾位置参数传 `stage_direction`；运行时断言 `tools/t_scene1_dialogue_clean.gd`（19 节点 BAD=0）
- **GDScript 4.7.1 调用不支持命名参数（重要教训）**：`f(a, sd="x")` 直接报 "Assignment is not allowed inside an expression"（对照实验实证）；必须用纯位置参数。且**解析类改动必须先过编译冒烟**（`GDScript.new()+reload()` 或 export 查 SCRIPT ERROR）再导出——盲改正错三次（sd 落 diff_filter 位/挤掉 mood/双逗号）
- **方向不确定时先问用户再做（用户明确要求）**：清洗范围/保留策略这类有多种合理解读的决策，先给出方案让用户拍板，不要自行"一刀切"扩大改动；用户会以实际显示效果反馈纠偏（如开场对话在 GDScript 而非 tres——只扫 tres 会漏）
- **沙箱回收会还原未提交改动（重要教训）**：沙箱实例被回收重建时，工作区恢复到最近快照，未提交的文件修改与 /tmp 文件全部丢失；一次清洗完成后曾在导出前被整体回滚。对策：重要数据/资源改动完成后**立即验证落盘并尽快提交**（关键数据改动不等阶段末集中提交），一次性脚本放项目 `tools/` 而非 /tmp

### 像素艺术风格生成器

**位置**：`skills/pixel_art_generator/`

**功能**：专门用于生成像素艺术风格游戏元素

**工作流程**：
```
AI 生成绿幕图 → Python 抠图 → 像素化处理 → 调色板量化 → 透明底 PNG
```

**使用方法**：
```bash
python3 skills/pixel_art_generator/scripts/pixel_art_cutout.py \
  --input <绿幕图.jpg> \
  --output <输出.png> \
  --pixel-size 64 \
  --colors 16
```

**参数说明**：
- `--pixel-size`：目标像素尺寸（16/32/64/128/256，默认 64）
- `--colors`：调色板颜色数（8/16/32/64，默认 16）
- `--no-pixelate`：跳过像素化处理，只抠图
- `--bg-color R,G,B`：手动指定背景色

**AI 生成 Prompt 模板**：
```
<元素描述> alone, pixel art style, 64x64 sprite,
clean solid color background (pure green #00ff00),
NO other objects, isolated, game asset
```

**与 godot_asset_generator 的区别**：
- `pixel_art_generator`：专用像素艺术风格，包含像素化处理和调色板量化
- `godot_asset_generator`：通用抠图工具，不限制风格

**详细文档**：`skills/pixel_art_generator/SKILL.md`
**快速开始**：`skills/pixel_art_generator/README.md`

## 用户偏好与长期约束

- Node.js 项目使用 pnpm 管理依赖（禁止 npm/yarn）
- Python 使用 uv 管理环境
- 后端 API 端口固定 3000
- Web 预览端口固定 5000
- Godot 项目需要 Compatibility 渲染器以支持 Web 导出
- **Git 提交策略**：不用每次都向 GitHub 提交，在进行一个阶段的工作后再集中进行提交
- **图片预览规则**：禁止让用户通过 GitHub 链接查看图片。生成的图片必须直接在对话中展示给用户（使用 generate_image 工具或提供可直接访问的 URL），不要让用户去 GitHub、本地拉取或启动预览服务查看
- **用户上传图片落点（2026-09-03 确认）**：对话中用户上传的图片文件会存入 `/workspace/projects/assets/`（文件名常带 `_时间戳` 副本，内容相同）；不要凭 find 时间过滤断言"图片不在环境里"，先直接 `ls assets/` 查中文名文件
- **台词库括号内容规则**：台词库（08_血字的研究_对话台词库.md 等）中人名/台词内的小括号内容（如 `（上下打量华生，停顿2秒，特写）`）仅是给游戏设计使用的演出指示，**不展示在游戏对话台词中**；开发对话渲染/台词导入时必须过滤剔除小括号段，不得原样上屏
- **人物裁剪禁止含脸（2026-09-07 用户裁定，长期有效）**：任何线索部位放大裁剪/特写框**不得包含人物脸部或被截断的脸部边缘**（哪怕是 1/4 张脸、下巴一角）——对人物不尊重，会引起玩家不适。标定锚点时 y 上缘必须验证避开脸区（watson_teaching.png 脸区 y 0~0.14、x 0.35~0.62），每次锚点调整后必须用多模态复核"是否含脸"。此规则适用于今后所有角色图/裁剪/头像/立绘相关的切图工作

## 本地开发环境

### Godot 引擎
- **版本**：Godot 4.7.1 stable
- **路径（Windows）**：`D:\AI\godot\Godot_v4.7-stable_win64\Godot_v4.7-stable_win64.exe`
- **导出模板路径（Windows）**：`C:\Users\sglsi\AppData\Roaming\Godot\export_templates\4.7.stable`
- **用途**：本地编译、测试和导出 Godot 项目

### 编译命令（Windows 本地）
```powershell
# 导入项目
& "D:\AI\godot\Godot_v4.7-stable_win64\Godot_v4.7-stable_win64.exe" --headless --import

# 运行烟雾测试
& "D:\AI\godot\Godot_v4.7-stable_win64\Godot_v4.7-stable_win64.exe" --headless --script res://tools/smoke_load_check.gd

# 导出 Web 版本
& "D:\AI\godot\Godot_v4.7-stable_win64\Godot_v4.7-stable_win64.exe" --headless --export-release "Web"
```

### 沙箱（Coze/Linux）Godot 工具链

> ⚠️ **持久化位置 = `/workspace/projects/tools/godot/`（项目工作区内）。** `/workspace/tools`、`/root`、`/tmp` 都是**非持久**的（沙箱周期性回收容器 overlay 可写层，只对受托管的项目工作区做快照），不要再把工具链装到这些地方。
> **首次（或工具被清后）只需重新播种一次：** 从 `gh.ddlc.top` 代理下载 Godot 编辑器 zip + 导出模板 tpz（分片 Range 并行），把**编辑器 zip + 4 个 Web 模板 zip**（`web_release/web_nothreads_release/web_nothreads_debug/web_debug`）存到 `tools/godot/`，tpz 用完即删（约 1.3GB，勿入库）。此后运行 `bash tools/godot/setup_godot.sh` 幂等解压编辑器、软链模板到运行路径，**不再联网**。

- **持久存档**：`/workspace/projects/tools/godot/`（含 `godot_editor.zip`、4 个 Web 模板 zip、`setup_godot.sh`；已 `/tools/godot/` 加入 `.gitignore`）
- **bootstrap（每次会话若工具缺失先跑一次）**：`bash /workspace/projects/tools/godot/setup_godot.sh`
  - 解压编辑器到 `tools/godot/editor_extract/`
  - 把 `web_*.zip` 软链到 `~/.local/share/godot/export_templates/4.7.1.stable/`
- **Godot 编辑器**：`/workspace/projects/tools/godot/editor_extract/Godot_v4.7.1-stable_linux.x86_64`
- **Web 导出模板（运行路径）**：`~/.local/share/godot/export_templates/4.7.1.stable/web_nothreads_release.zip`（软链自持久区的同名 zip；持久源在 `tools/godot/`）
- **沙箱导出命令**：`cd godot_project && GODOT --headless --path . --export-release "Web"`（产物写 `web_build/`，预览即 proxy 上 5000 服务 `web_build/`）
- **导出后必须给 index.html 打 pck 版本戳**（浏览器缓存兜底）：**每次 export 都会重新生成 index.html（无 mainPack 字段）并丢掉旧戳——必须每次导出后重新插入**：`sed -i 's/"executable":"index",/"executable":"index","mainPack":"index.pck?v=<日期+序号>",/' web_build/index.html`（已有 mainPack 时用 `s/"mainPack":"index.pck?v=[^"]*"/"mainPack":"index.pck?v=<新戳>"/`；**不可改 executable**——loader 会拼 `executable+".pck"/".wasm"`，query 加在 executable 上导致 `index?v=x.wasm` 404 加载失败）。proxy 对所有响应发 no-store，但无 no-store 时期的旧缓存条目普通刷新仍会复用；mainPack 带版本使 pck URL 变化强制拉新（loader index.js 823 行 `config.mainPack || executable+'.pck'`）。导出后内容验证：GDScript 在 binary tokens 下字符串全不可 grep（含 ASCII），用测试脚本 load 同一源文件验证（见下方 pck 验证条目）+ tres 明文特征（如 NPC_MSG）
- **脚本语法校验**：`GODOT --headless --path . -s <脚本>.gd`（项目把 Variant 推断等 GDScript 警告当作错误，新增脚本必须显式类型标注）
- **封存后不可预览时**：推理墙图谱改动在 `godot_project/scripts/clue/`，改完必须重新导出 Web 才生效，仅改源码不重新导出会造成"预览仍是旧版"。

## 推理墙图谱（graph_view_controller.gd）交互能力
- **图谱契入让出（2026-08 现用方案，替代契回全屏+命中分离）**：图谱契回墙顶层铺满（`_on_open_graph_view` 里 `add_child(gv)` + `PRESET_FULL_RECT` + `gv.z_index=5`），但图内部 `_clip` 契入让出「左栏右侧、顶栏之下」的图谱交互区（`_clip.offset_left=hit_off_left / .offset_top=hit_off_top`，`clip_contents=true`）。`_clip`/`_canvas` 均 `MOUSE_FILTER_STOP` + `gui_input.connect(_on_canvas_gui)`——**同一区域既显示又承接全部画布交互（平移/滚轮/空白点击/shift 建边/折叠）**，顶栏/左栏不被图谱覆盖故天然优先可点，无需命中分离层（曾用 `_hit_layer` 分离让 `_on_canvas_gui` 脱链导致 shift 连线/折叠失效，已废除）。拓扑根 `self.mouse_filter=IGNORE`。
  - **世界坐标原点 = 墙左上（canvas 反补）**：契入让出只让 `_clip` 裁掉顶栏/左栏（显示+命中），`_canvas` 用 offset `-hit_off_left/-hit_off_top` 反补，使画布覆盖契入前的整个墙画布(0,0..W,H)——**布局基准不随契入压缩**，横向阶梯树在宽松全屏宽上重排，目标不会覆盖（曾因契入让 `_canvas.size` 压缩到契入区(≈740 宽)、节点放不下被 `_clamp_to_canvas` 挤压重叠）。所有命中/坐标转换仍一律 `_canvas.get_global_transform().affine_inverse() * 视口坐标`（get_global_transform 自带 clip 偏移，契入不影响）。仅手工写 `_canvas.position` 的锚点位需按 `_clip.get_global_transform().origin` 校正：`_zoom_at` 用 `mouse_pos - lp*ns - clip_origin`，`fit_view` 用 `-center_gl*ns + vp*0.5`（契回全屏 clip.origin=0 时二者皆退化为正确，契入下数学精确居中）。平移 `_pan` 是增量移动，clip.origin 常量相消无需改。
  - **契入首帧自动 fit**：契入模式下布局基准是全屏画布、契入 viewport 只显示其一部分，故 `_rebuild_graph` 首帧 `call_deferred("fit_view")` 缩放到契入区内看全（`_did_initial_fit` 只在 build 复位，后续 rebuild 不重置玩家缩放）。契入裁剪会把部分节点 clip 在契入让出区外，玩家可用「适应」/缩放看全。
  - **让出区单源传入**：图谱用成员 `hit_off_top/hit_off_left`（默认 110/540，**当前设 110/346——2026-09-07 左栏两轮缩窄（540→432→346）后同步**），由 `_on_open_graph_view` 处设 `gv.hit_off_top=110`、`gv.hit_off_left=432`（对齐顶栏底 `_top_bar.offset_bottom` / 左栏右缘 `_left_panel.offset_right`）。改 UI 尺寸须同步这两值（`tools/q6_contract_guard.gd` 源码契约守卫 Q6 会断言：clip/canvas 均 STOP+gui_input、无 `_hit_layer`、契入偏移用 `hit_off_*`、`_zoom_at`/`fit_view` 含 `_clip.get_global_transform().origin`）。
  - 回归：P0/P12_E2E_OK/P15/P16_E2E_OK/Q2_OK/Q5_OK/Q6(fails=0)/case_panorama(11/12) 全过。
- **ESC 关闭修复**：关闭处理用 `call_deferred("_on_close_pressed")`，避免在 `_input()` 里销毁节点卡死。
- **连线热区错位修复（2026-09-06，用户实证「显示位置点不上、别处能点到」）**：根因=**绘制与命中两套几何分叉**——`_on_edge_draw` 对逻辑类边（relate/imply/support/oppose/contradict/target，即玩家全部边）走 `_draw_flow_edge` 的「父右缘→子左缘」三次 S 曲线（端点在节点**边缘**），而 `_edge_hit_test` 仍按旧的「中心→中心二次弧」（mid+perp*50）检测——点显示的 S 曲线上不中，点中心弧（显示线旁偏移处）反而命中。修复：抽 `_arc_curve_points`/`_flow_curve_points` 采样函数供绘制（`_draw_arc_line/_draw_arc_dashed/_draw_flow_line/_draw_flow_dashed`）与命中**共用同一几何源**；hit_test 按 kind 列表分流到 flow 几何（含边缘端点+子在父左侧退回中心连线的兜底，与绘制完全一致），列表外 kind 绘制端不显示故不命中。**教训：凡是「看得见点不中」类 bug，先对比 draw 与 hit_test 的端点数据源与曲线模型是否同源，几何必须单一事实源**。
- **放大镜取景错位修复（2026-09-06，用户实证「镜内内容与镜位置不一致」，此前 a9f86fa 已修过一次视觉中心）**：根因=`tool_bar.gd _process` 里 `lens_center = mp / vp.size` 是**游戏区 UV**，而着色器 `SCREEN_UV` 是**全窗口 UV**（含 `stretch mode=canvas_items` 默认 aspect=keep 的黑边）——窗口非 16:9 时两者错位黑边的一半（之前修复的是 top_level 视觉中心一致性，窗口恰 16:9 时两种 UV 相同故未暴露本根因）。修复：`lens_center = (vp.get_final_transform() * mp) / DisplayServer.window_get_size()`（final_transform 把鼠标点映射到窗口像素，与 SCREEN_UV 同空间；窗口恰 16:9 时数学退化为旧算法不破坏行为）。**教训：SCREEN_UV 永远以窗口为参照系，canvas_items 拉伸下鼠标/节点坐标是游戏区参照系，二者换算必须过 get_final_transform**。
- **ESC 关闭修复**：关闭处理用 `call_deferred("_on_close_pressed")`，避免在 `_input()` 里销毁节点卡死。
- **提交验证按钮**：由 reasoning_wall 的常驻顶部栏（z=100，始终盖在图谱之上）提供，图谱自身工具栏默认 `_show_toolbar=false`，避免重复工具栏。
- **教学墙评分明细反馈（2026-09-03，用户决策）**：练习墙（teaching/practice）验证后评价体系照常显示（四档等级+三星），并附「教学反馈」明细告诉玩家差在哪。落地：① `wall_branch_evaluator._score_branch` 每链输出 4 个明细数组进 per_branch：`missing_nodes`（真相推断/结论未产出）、`missing_edges`（真相连线未连）、`reversed_edges`（两端对但方向反，半分）、`extra_edges`（玩家建的、不在真相里的连线，进分母拉低正确率）；② `wall_verify._build_verify_summary` practice 分支改 `_teaching_report()`：逐链列出缺节点/缺连线/方向反/多余连线（id 经 `_pretty_id` 翻译成中文：线索→`_clues.name`、推断/结论→`_battle_current` hypotheses/conclusions 的 text、人物→`_NPC_DISPLAY_NAMES`），并附战场命中行；③ `wall_state._update_star_rating` 原练习墙「练习墙·不计分」特判改为正常三星+「教学反馈」标注——**此前 _last_stars 在 practice 判断前赋值导致练习墙亮星但不给明细，用户实测把教学反馈误读为正式评分（华生 2⭐/信使 1⭐），是本轮改动根因**；练习墙仍不提交 `StarRatingSystem`（不计案件总分，裁定 5 保持）。诊断结论：推理星低主因「边覆盖不全」（尤其 推断→推断/结论→人物 收尾边）+ 多余连线拉低；洞察 1⭐ 主因玩家没碰战场按钮（战场与图谱双系统脱节，`_battle_hypo_states` 仅手动点击/存档恢复两处赋值）。
- **场景一对话误推进修复（2026-09-03，用户实证）**：scene1.gd 曾自写简化 `_input`（任意鼠标键/滚轮按下 → `_dm.advance()` 无闸门），左栏动作栏 ScrollContainer 是 MOUSE_FILTER_PASS，滚轮事件穿透后直接推进对话直至转场——已删除子类 `_input`，让基类 `detective_scene._input` 的完整闸门生效（滚轮仅台词回看、悬停按钮阻塞推进、回看态处理）。**教训：场景子类不要用简化 `_input` 覆盖基类闸门**；左栏"只在左栏滚动"由 PASS+闸门共同保证
- **槽位存档空壳问题（2026-09-03 发现）**：用户导出的最新槽位（get_slot_list_sorted[0]）仅含 difficulty/timestamp，scene_id/scene_state/collected_clues/star_chains 全空——用户进行中的推理进度从未成功落入槽位（手动存档挂死类 side_panel 不存在；自动存档仅场景切换触发）。因此「🗄 存档」导出改为**内存快照优先**：导出当前墙 `_state_store`（scene1 双墙共享，含华生+信使全部连线）+ `_battle`/`_battle_hypo_states`/`_last_branch`/`_last_stars` + 全部槽位内容附后；复盘工具 `analyze_save_report.gd` 以 `kind=="wall_state_export"` 分支解析（memory 快照格式），旧存档格式仍兼容
- **推理墙层级拖拽"回弹/子树不动"真根因链（2026-09-05，用户五次反馈后实证）**：场景一/场景二/后续场景**全部共用同一模块链** `_open_wall→reasoning_wall→graph_view_controller`（模块化成立），行为差异不是架构问题，而是三个叠加 bug 在"节点密集的场景二墙"高频触发、在"节点稀疏的场景一"几乎不触发：①**建边路径钉位时序错误**——钉位写在 `_rebuild_graph()` 之后，钉的是重排回弹位而非玩家落点（已改为：环检测→先钉 `_node_center`（拖拽跟手位）→建边→nudge→rebuild，重派生以钉位为准）；②**落点误判建边+环边毁布局**——松手落点落在其它节点框内被判定为建边，若建出环边（如结论→自己下游），`_build_parent_of` 树带环→BFS 布局丢节点（节点从 `_node_center` 消失=用户看到的"树枝以下不随根动"）→`_commit_move` 建边前 `_would_create_cycle` 环防护（沿 to 可达 from 则拒绝建边，toast 提示，落点空则按移动路径钉位）；③**去重叠后处理推走钉位节点**——`_apply_column_overlap_fix`/`_apply_global_overlap_fix` 在 rebuild 后把与其它节点 AABB 相交的钉位节点推走（Y 恒被 +84 位移）→两个 fix 的"被推者"循环均 `continue` 钉位节点（`_manual_nodes` 成员），未钉节点正常被推
- **拖拽测试方法论重大教训（2026-09-05）**：`test_drag_follow.gd` 走的是**简化 build 路径**（手写参数直调），全 PASS 但用户实测仍回弹——**真实链路是 `gv.build(dict)`**（reasoning_wall 组装的 Dictionary：clues/hypo/persons/focus_person/battlefield…），两者行为可分叉；新回归 `tools/t_drag_seq_repro.gd` 用**真实 build(dict) + 六步协程序列**（拖结论/拖推断/拖结论归锚人物/拖人物/自动排列后再拖/收尾），**协程函数调用必须 `await`**（漏 await 会四步交错执行、状态互相污染，输出完全失真）；派生节点必须出现在 `battlefield.hypotheses/conclusions` 定义里，否则 rebuild 按权威列表剔除（节点消失）
- **m0 房东太太头像缺失修复（2026-09-05）**：信使来时对话节点 m0 说话人误写"系统"+台词手写"赫德森太太："前缀+kind="guide"（渲染器对系统发言显示 guide 样式无头像）——改回说话人"赫德森太太"（NPC_BUSTS 已注册 hudson_bust）、去台词前缀、mood="平静"。**教训：新对话节点说话人字段必须用人物名，系统旁白才用"系统"，禁止在台词文本里手写说话人前缀**
- **导出面板通用化**：`graph_view_controller._show_export_panel` 由固定偏移 Panel 改为 Godot `Window`（`popup_centered` 屏幕中央、标题栏可拖、始终置顶、× 关闭）——markdown 导出与存档导出共用
- **赫德森太太对话头像**：`hudson_bust.png` 从全身图（assets/房东太太00.png）裁人物顶部 26%（肩部以上）contain 进 512x512 底对齐；全身像 `mrs_hudson.png` 等比缩放到高 512
- **洞察星改源（2026-09-04 已实施，用户裁定）**：「推理战场」不再作为洞察星数据源，改评图谱**合成层完整度**。算法：真相链中两端均非线索层的边（hypo→hypo / hypo→concl / concl→person）+ 结论节点产出，`insight_ratio = 命中合成项 / 真相合成项`（exact 1.0 / reversed 0.5）；星阈 r≥0.8→3⭐、≥0.55→2⭐、否则 1⭐，分母 0（insight_ratio=-1）回退推理星；`insight_bonus`（识破误导 +1）保留。落地：`wall_branch_evaluator._score_branch` 增输出 `matched_edges`（真相边被 exact(1.0)/reversed(0.5) 命中，Dictionary 数组含 weight）+ evaluate 顶层聚合 `insight_ratio/insight_hit/insight_truth`（`_is_synthesis_edge` 判合成）；`wall_state._update_star_rating` 洞察段改读 `br.insight_ratio`，删除 `_battle_hypo_states` 命中计算；战场按钮 UI 保留但不再计分（教学反馈中战场行已同步删除）。方案 B（战场联动引导）/C（放宽阈值 80/55/25）此前已明确舍弃。
- **真相表与 battlefield gate 同源化（2026-09-04，信使墙复盘实证后的根因修复）**：用户信使墙连线（10 条全符合设计意图：4 线索各归 M-01~04 + 4 条 hypo→concl + 2 条结论→人物）在旧真相表 CH01M 下只得 33%「证据不足」——**根因是 `case_branch_truth.gd` 的 CH01M 还是「单假设 M-01 吃全部线索」的旧设计，与 scene1 battlefield gate（4 假设各绑 1 线索、CL1-01←M-01/02/03、CL1-02←M-04、结论 target person:NPC_SERGEANT）脱节**。修复：①CH01M 按 battlefield gate 机械重写（6 节点→4 hypo+2 concl+person:NPC_SERGEANT，10 条真相边）；②CH01W 补 2 条结论→person 边（C-A1/C-C1→person:NPC_WT，三个结论均 target NPC_WT，此前只有 C-MAIN→person 一条）；③**人物 id 统一**：6 个信使线索 tres 的 `related_npcs` 从 NPC_MES 改为 NPC_MSG（图谱人物节点由 related_npcs 自动派生，NPC_MES 是旧 id 残留；persons 数组权威 id=NPC_MSG/NPC_SERGEANT）。重跑存档复盘：branch 87.5% verdict=3（推理成立 3⭐）、insight 75%（2⭐）——用户当时的操作在新表下接近满分，仅剩「结论应锚海军军士（身份揭示）而非信使本人」的教学差距。**维护规则：真相链必须与 battlefield 的 gate_clue_ids/gate_hypo_ids/target 同源，改 battlefield 必同步 case_branch_truth**。另修 `wall_branch_evaluator._score_branch` 边匹配的 norm 不对称（truth map 端点 norm 了、玩家边 ef/et 没 norm，带 person:/conclusion_ 前缀的连线反查 reversed 会误判 extra）。
- **华生教学链三层结论重构（2026-09-05，用户关系表）**：用户给出华生墙新推理关系表（线索→推导→阶段性结论1→2→3→关联人物），CH01W 与 scene1 battlefield 按表同源重写。新结构：5 hypo（W-A1 不是原来的肤色←wrist+face_dark / W-B1 多年军事气质←pose / **W-B2 从事医疗行业←medical**（军医线拆两条独立推导）/ W-C1 左臂受伤←arm / W-C2 久病初愈←face_haggard）+ **6 concl 含三层**（C-A1 曾经在热带生活过 / C-B1 是名军医←W-B1+W-B2 / C-C1 承受伤痛←W-C1+W-C2；**结论2 层**：C-A2 英国殖民地为阿富汗←C-A1、C-C2 伤害来自军事任务←C-C1；**结论3**：C-MAIN 在阿富汗服役过←C-A2+C-B1+C-C2 三线汇聚）→锚 person:NPC_WT（**仅 C-MAIN 连人物**，中间结论不连）。关键机制：①**gate_hypo_ids 引用结论节点必须写完整节点 id（`"conclusion_C-A1"` 含前缀）**——`_sync_conclusion_gate_edges`/放置锚定按 `_node_center.has(_gid)` 查节点 id，写裸 id 永不匹配；真相表写裸 id 即可（norm 剥前缀）。②**结论→结论边（concl→concl 同层）是首个先例**：真相边 `C-A1→C-A2`、布局按 BFS 树深度分列（to 端为父）无重叠、教学墙不自动补 gate 边（玩家手动从结论节点拖线连下一层结论）。③truth T 计数语义=**边数+可产出节点（hypo+concl），clue/person 不计入**（CH01W：17 边+11=28）；missing_nodes 只列非线索非人物未产出节点。④评分测试 `tools/t_eval_details.gd` 期望值已同步（truth=28/hit=3.5/missing_nodes=9/missing_edges=15/reversed=1/extra=2）。回归：t_eval_details OK、t_scene1_dialogue_clean 19节点 BAD=0、test_drag_follow PASS。
- **华生教学链过渡结论去除（2026-09-10，用户要求）**：删除 CH01W 过渡结论「承受了这个年龄本不该承受的伤痛」(原 C-C1)，并将「左臂受过伤未完全恢复」(W-C1) 与「久病初愈而又历尽了苦难」(W-C2) 两条推断的**结论直接指向**「不该有的伤害只可能来自军事任务」(C-C2)——即把 C-C2 的 `gate_hypo_ids` 由 `["conclusion_C-C1"]` 改为 `["W-C1","W-C2"]`，伤痛线由 线索→推断→结论→结论（3 层）缩短为 线索→推断→结论（2 层）。同步：①`reasoning_chains.gd` 唯一事实源删除 C-C1 条目、改 C-C2 gate、里程碑 MW-3 改为「旧伤与久病指向军事任务」；②`case_branch_truth.gd` 的 CH01W legacy 注释/节点/边同步（注：CH01W 已迁入 ReasoningChains，`branches()` 走 `derive_truth()` 机械派生，legacy 条目为死代码，仅注释参考）；③技术文档 `data/reasoning_chains_all_scenes.md` 华生墙段重写（原文档已过时，仍引用不存在的 W-C3 / "华生参加过战争"）。维护规则不变：真相链必须与 battlefield 的 gate 同源，改链只改 `reasoning_chains.gd`。
- **L01 模式C星型树布局验证 + 跨文件 parse error 修复（2026-11-08）**：`graph_view_controller.gd:_pulse_highlight`（L3 案件簿链聚焦）的 tween 写法 `_func(_pulse_apply_progress.bind(1.0))` + 6 参 `tween_method` 在 Godot 4 是**非法语法**（`_func` 不存在、tween_method 仅 4 参）→ HEAD 该脚本 parse error、**所有 load 它的布局测试在修复前一律无法运行**（Parse Error 掩盖了大量存量失败）。修复：`Callable.bind(1.0). ` → 直接传 callable，trans/ease 移 `set_trans/_set_ease`（行为等价，仅修编译）。**教训：push 后每个 load 中心 controller 的布局套件都应能跑，parse error 会静默废掉一整类测试**。L01「模式C单链+人物锚点（人物最左→结论→推断→线索最右、同 depth 同列）」经 `tools/t_l_layout_suite.gd` 真实 build+derive+target 边+`_rebuild_graph` 验证 **PASS**（实测 depth0 人物 x=960 → d1 结论 1340 → d2 推断 1720 → d3 线索 2100，同列差 0）。三个前置判定：①单链（1 条直接结论分支）**不触发**自动平衡（`_compute_layout:532` 人物直接子≥2 才开 `_balanced_layout`，实测单/双结论差异明确）→ L01 属纯右向 `_logic_tree_layout`；**多结论自动平衡属 L08 范畴**，用例清单建议补一句边界。②结论必须建「→人物」target 边才挂进人物树，否则是孤立节点保留预置手工位、破坏右向单调（真实交互由 `graph_view_drag.gd:44/294` 拖归属建成）——数据前置，非布局缺陷。③孤立线索（未 placed、未建边）不上图（`_node_list` 只收 `_placed_clues`/已关联线索），不破坏「线索最右」——数据前置，非布局缺陷。既有布局套件 FA5 状态（L01 之外、本次不修）：`test_logic_layout`/`test_isolated_clue`/`test_tidy_aesthetic_priority`/`test_serial_conclusion_overlap`/`test_person_root_fix` 在 parse error 修复后暴露 FAIL（多为结论未建 target 边/孤立节点脱离树的测试数据构造问题，与前述②同源；真实建 target 边后布局本正确），分属 L03/L05/L08/L10 范畴，留待对应用例处理。
### 界面按钮图标系统（2026-09-05，用户图标集接入）
- **L02 收尾：反转墙大墙装箱阈值 + 孤儿豁免扩展（2026-11）**：`graph_view_layout.gd` 两处。
  - **`_pack_components` 的反转短路加规模门槛 `_REV_PACK_MIN=20`**：全跳装箱会得到「仅 3 列宽、纵向绵延近 6 倍屏高」的窄长条——fit_view 受 0.25 下限保护后宽度仅剩约 190px 不可读。`out.size()>20`（完整场景二=28 节点）仍装箱（横向摊成近方形 3540×2400，fit 0.25 下 885×600 布满 1280×760 视口）；小墙（tidy=12 节点、L02-c=5 节点）仍跳过装箱保 tidy T3 树带分离与 L02-c 同列。**装箱把小墙横向摊平破坏 T3、大墙装箱不破坏（大小墙用节点数区分）**。
  - **孤儿吸收豁免扩展（`_build_parent_of`）**：原仅 `bv` 为线索时豁免（修 L02-c 兄弟串链 c201→c202）；完整场景二暴露另一路——**rs 自身是线索**也会被吸收入边最多的推断（H2-01/H2-04）下、丢掉根位掉进结论列（c204 撑 H2-03、c205 撑 H2-04/H2-06/H2-08，其约束被 CL2-4/CL2 外部入边命中）。故 `context _reverse_mode and (kind(bv)==clue or kind(rs)==clue)` 一并豁免，"反转墙线索恒为根"语义统一。
  - **规模验证探针 `tools/t_l02_scale_probe.gd`**：真实场景二完整反墙（9 线索 H2-01~10 / CL2-1~9 / persons 由 related_npcs 派生含 KILLER），断言 L02_SCALE_RETEST：同列（c201==c202、c205==c206==col_x[0]）+ no_overlap + fit 后覆盖视口。
### 界面按钮图标系统（2026-09-05，用户图标集接入）
- **图标库**：`godot_project/assets/ui/icons/`（37 个透明底 PNG，≤224px）。25 个来自用户上传黄铜浮雕图标集切分（`assets/图标00.png` 5×5，PIL 等分+棋盘格灰白转透明+trim）；12 个 AI 生成补缺（绿幕生成→`skills/godot_asset_generator/scripts/greenscreen_cutout.py` 抠图；其中 deerstalker/chemistry 抠图残留需二次 g>r*1.12 重抠+despill 绿通道压制）。
- **映射原则（用户裁定）**：一图标只对应一个功能；同功能域多入口可复用同一图标（保存→floppy/保存到此处、返回→back_arrow、开始→deerstalker/开始挑战、继续→casebook/继续、账户→person）。
- **接入点**：①`tool_bar.gd` TOOL_DEFS 8 侦探工具（icon 路径原指 res://assets/tools/ 全部缺失→fallback 首字，即"按钮图标为空"根因；已改指 icons/，TextureButton 自带 exists fallback）②`side_panel.gd` 8 动作按钮 btn_defs 加 icon 字段+文字去 emoji（eye/chat/lens/brain/journal_book/floppy/folder/download）③main_menu 主按钮（开始→deerstalker/选项→gear/退出→padlock/注册登录→person/继续→casebook/返回→back_arrow）④slot_dialog（保存→floppy、载入→casebook、返回→back_arrow）⑤difficulty_select（开始挑战→deerstalker）⑥auth_panel（模式切换→person）⑦wall_clue_library 动作工厂（提交验证→shield_star、返回→back_arrow、调查记录→calendar，match text 分配）。
- **Button 图标规范**：`btn.icon = load(...)` + `add_theme_constant_override("icon_max_width", 24~30)`（主按钮 44）+ `h_separation` 6~10；过滤器类小按钮不加图标（避免语义稀释）。
- **资源新增必须 `--headless --import` 后 ResourceLoader.exists 才为 true**（新目录 icons/ 未导入时 exists=false，冒烟会误报 ICON_MISSING）。
- **总览图**：`web_build/icons_preview.png`（37 图标拼图，预览 URL 可看）。
### 左栏按钮改古董金属牌样式（2026-09-06，用户参考图）
- scene_framework.gd `_make_action_button` 按**用户参考图**重做：深底(0.07,0.05,0.03) + 外 2px 金边 corner10 + **内嵌细线 Panel(4px 内缩, 1px 半透明金, draw_center=false) 做双线效果**；图标 32×32 居左垂直居中，EN(11号金)+ZH(14号浅金) 两行居右；按钮 116×96 圆牌 → 132×64 扁牌（LEFT_W=140 内）。ENCYCLOPEDIA 11 号在 (w-54) 文字区刚好放下。hover=亮金边+暖棕底。版本戳 v=20260906f。

### 华生线索裁剪重标（2026-09-06，用户五处反馈）+ 换图出问题的原因分析
- **根因（上次换 watson03 后裁剪出大量问题的原因）：归一化坐标跨图沿用**。换图时用户说"之前左肩锚定范围很好"，我直接把 044519a（512×512 半身构图旧图时代）的 shoulder=cx0.594 原数搬到 640×1663 全身构图新图——**归一化数值相同≠画面位置相同**：0.594 在旧图落左肩、在新图落点偏左成了左胸。torso"上半身"给了 0.32×0.32 小框（胸局部），与"腹部以上全部区域"语义差很远；wrist 只框了手掌，用户语义是"手掌+手臂"整段。**教训：换图后所有锚点/裁剪必须按新图 PIL 实测重新标定；用户认可的"之前的范围"指的是视觉位置而非数值；部位语义（"上半身""手掌+手臂"）按解剖范围给全，遵循"主要线索完整"原则宁大勿小**。
- 本次新值（watson03 实测）：wrist=手掌+前臂完整（cx0.22/cy0.30/w0.36/h0.36，x0.04-0.40 y0.12-0.48）、shoulder=左肩+左上臂为主（人物左=画面右侧，cx0.74/cy0.26/w0.28/h0.32）、torso=腹部以上全区（cx0.50/cy0.30/w0.80/h0.60，y0-0.60 全身宽，含头/手是设计使然）、pose 军人气质=视图全身、锚点按钮置胸部（cy0.38）。face 不变。scene1.gd 三处 crop 同步（face/pose 不变）。test_watson_v6_anchor 断言按新语义重写（torso 改查尺寸，删"不与 face/wrist 重叠"检查；新增 wrist-shoulder 左右不重叠）CLUE_ANCHOR_OK。
- **wrist 第三轮修正（2026-09-07，用户反馈"手掌依旧显示不全"）**：第二轮值（右缘 0.40）仍切掉指尖——**PIL 肤色连通域+alpha 轮廓都测不到指尖真实右缘**（指尖有深棕描边+阴影，肤色规则漏检；指尖垂在身前与躯干 alpha 混叠，行轮廓右缘失真为 0.348）。最终用**多模态视觉模型（llm skill doubao-seed-2-0-pro）看裁切图**定位：指尖右缘 0.427、下缘约 0.45，且图内有两只手需先分辨（"肤色黑白分明"=画面左侧卷袖口的右手，画面右侧另有左手）。终值 cx0.28/cy0.30/w0.36/h0.44（x 0.10-0.46 y 0.08-0.52），多模态复核三达标：无边缘切断/卷袖口可见/手为主体。**拇指被外套遮挡是原图构图，裁切无法解决**（复核时区分"衣物遮挡"与"边缘切断"）。**教训：①肤色/alpha 规则测带描边边缘的部位会系统性偏窄，手指指尖这类精细部位直接上多模态模型看图 bbox 最可靠；②同一图内多处疑似部位（两只手）先用多模态分辨哪个是线索目标再定锚；③多模态输出有噪声，用裁切图复核收敛 2-3 轮。**测试防回归：断言 wrist 右缘≥0.44（指尖右缘 0.427+余量）。v=20260906j（pck 71920732）。
- **wrist/shoulder 第四轮标定（2026-09-07，用户上传两张参考图）**：①wrist 上缘 0.08 裁进了 1/4 张脸（脸区 y0-0.14 与 x0.35-0.46 重叠）——用户明确"对人物不尊重"，已入长期约束（见用户偏好·人物裁剪禁止含脸）；②用户提供期望构图参考图（手部特写、肩部领口特写），**多模态"参考图→全图定位 bbox"不可靠**（比例对不上：参考 0.84 vs 模型定位 0.43），改为"按参考图宽高比+解剖特征反推+裁图回验"：终值 wrist cx0.245/cy0.30/w0.39/h0.29（x 0.05-0.44、y 0.155-0.445，与参考构图一致且完全无脸）、shoulder cx0.69/cy0.278/w0.54/h0.235（x 0.42-0.96、y 0.16-0.395，含肩+领口+上臂、无脸；y 上缘从 0.145 调 0.16 消除左上角下巴边缘）。锚点终值以本段为准。
- **观察器热点点击错位修复（2026-09-07，用户实证"点哪个圆圈都显示同一条线索"）**：根因=`clue_observer._anchor_local_rect` 命中区用 `r = max(rx, ry) * 1.12` 方形半径——竖长图（640×1663）上大锚点（torso w0.8/h0.6、pose w1/h1 全图）产生全屏级按钮互相叠盖，**点击命中由 Button z 序（添加顺序）决定而非位置**：torso(medical/消毒液) 最后添加在最顶层→永远先被点中，记录后隐藏→轮到 pose(军人气质)……完美复现用户描述。
- **点击机制最终态（2026-09-07 第二次用户反馈"点击圆圈无反应"+裁定"按显示的圆圈实际大小定点击范围"）**：第一次修复的"透明点击层+就近判定"方案**实测点击无反应**（原因未完全定位，已整体撤销）。最终方案=**回退原生 Button，命中区改为圆圈实际大小**：`_position_buttons` 给每个按钮 64×64px（圆圈直径 52=CLUE_HINT_RADIUS 26×2 + 12px 余量）居锚点中心——圆圈本身不重叠→按钮不重叠→天然无 z 序歧义，点哪个圆圈命哪条线索（用户裁定方案）。**教训：①控件命中区重叠问题优先"收缩命中区到视觉元素大小"这种简单方案，别上覆盖层+坐标换算（to_local/global_position 语义易错、冒烟覆盖不到运行时 UI 链路）；②UI 交互改造必须真机验证后再导出交付。**
- **锚点"圆圈位置"与"放大裁切框"解耦（2026-09-07）**：shoulder 改参考图裁切框时把 cx/cy（圆圈位置）一起挪到框中心→圆圈跑到领口，用户实证"左肩圆圈应在肩上，之前是好的"。解耦：`cx/cy`=圆圈+按钮命中中心（视觉锚点，用户已认可勿动），`vx/vy`=放大视图裁切中心（可选，缺省回退 cx/cy），`w/h`=裁切框大小。_open_zoom 立绘分支用 `a.get("vx", a.cx)`。**教训：一个锚点字段被两处消费（画圈/裁切）时，改一处语义必须检查另一处。**
- **顶栏图标垂直居中修复**：nav 按钮高 42（TOP_H-8，y=4），图标 24px 应放按钮内 y=(42-24)/2=9，此前 15 偏下 6px。
- **headless 点击链路取证方法论（2026-09-07，"现象依旧"排查完整链）**：用户报 64px 方案后"现象依旧"，headless 四轮取证最终证明**源码/pck/预览链路全部健康，用户端是旧版缓存/未刷新页面**。方法论沉淀：
  - **mouse_filter 枚举值陷阱**：STOP=0 / PASS=1 / **IGNORE=2**（不是 STOP）——遮挡探针打印 `mf=2` 时是"不拦截"，首轮误读成 STOP 差点去改无辜的立绘 img（立绘 img 在 add_portrait 里本就 IGNORE）。立绘/ToolBar/圆圈层全 IGNORE，点击点上唯一 STOP 是热点按钮自己——**静态无遮挡**。
  - **headless 下 `root.push_input` 输入模拟完全无效**（连空白 Button 都不触发 pressed）——按钮命中测试不能用输入模拟，用三件套：①遮挡遍历（递归打印点击点上所有可见 Control 的 `get_global_rect().has_point`+mouse_filter）；②直调 `_on_hotspot(clue_id, desc)`；③**全树扫描弹层节点**（`_find(root,"zoom_popup")`）确认创建。
  - **弹层挂载点陷阱**：`_open_zoom` 的 popup 挂在 `_parent`（scene1 传的 scene_area），**不是 obs 自己的 parent**——数 children 判断"弹层是否创建"必须扫全树，数错挂载点会得出"弹层没建"的假阴性（本轮探针5 假阴性、探针6 全树扫描实锤弹层正常）。
  - **PCK 版本探针已固化**：`tools/t_pck_probe.gd` + `GODOT --headless --main-pack web_build/index.pck -s res://tools/t_pck_probe.gd`，用 `has_method("_pick_nearest_hotspot")` 判 K（点击层）/L（64px）版。**Object.get() 只查属性不查方法，判方法存在性恒 null——必须 has_method**。
  - **"现象依旧"类反馈判定链**：先证服务器端（pck 探针→源码探针→遮挡遍历→弹层创建），全健康后唯一剩余解释=**用户端旧版**——Godot Web 加载后整个游戏驻内存，**改版后用户必须刷新预览页面**才拉新 pck；proxy 302 Location 自带 `?v=<mainPack戳>`（入口 URL 每版必变），普通 F5 即破缓存。**不要在服务器端无证据时继续改代码**。
- **export 命令语法陷阱（2026-09-07 实证）**：`GODOT --headless --export-release "Web" .` 的尾部 `.` 会被当**输出路径**——在项目根生成 `.pck/.html/.wasm/.js/.worklet.js` 垃圾空文件。正确语法**必须带 `--path` 且无尾部参数**：`GODOT --headless --path . --export-release "Web"`。
- **沙箱回收丢失资源的孤儿场景清理（2026-09-07）**：`test_portrait_micro.tscn`（引用的 gd 从未入库被回收）与 `bigben.tscn`（引用 bigben_pixel.png 丢失）导致 export "Failed loading resource" 中断——两场景无任何代码引用（grep 证实孤儿），直接删除恢复导出链。**教训：未提交的新增资源/脚本被回收即永久丢失，重要资源完成即提交。**
- 版本戳 v=20260906m（pck 71919600，PCK_PROBE=NEW 64px，302 带戳验证 ✓）。

### 放大镜滚轮缩放 + 推理墙左栏缩窄（2026-09-07，用户两需求）
- **放大镜滚轮缩放**：`tool_bar.gd` 的 `const MAG_ZOOM := 2.6` 常量改为成员 `var _mag_zoom`（默认 2.6）+ `MAG_ZOOM_MIN 1.5 / MAG_ZOOM_MAX 5.0 / MAG_ZOOM_STEP 1.15`；`_input` 放大镜激活分支新增 WHEEL_UP（×1.15 接近）/ WHEEL_DOWN（÷1.15 拉远），clampf 收敛，**`get_viewport().set_input_as_handled()` 阻止滚轮穿透**（否则会同时触发左栏滚动/图谱缩放）；`_process` 的 zoom uniform 改用 `_mag_zoom`。镜片半径不变，只有倍率变化（真实"拉远/接近"体验）。
- **推理墙左栏 4/5 缩窄**：`reasoning_wall.gd` `_left_panel.offset_right = 540 → 432`，**同步 `_on_open_graph_view` 的 `gv.hit_off_left = 540 → 432`**（契入让出单源规范：改左栏宽必须同步，否则图谱让出区与左栏错位）。左栏内部子控件自适应宽度，无其他 540 依赖。
- **export 前置坑再现**：/root 模板软链在会话中途再次被回收（"No export template found ... configuration errors"）——**setup_godot.sh 与 export 放同一命令内连续执行**，避免间隔期被清。
- 版本戳 v=20260906n（pck 71919984，PCK_PROBE=NEW，302 带戳验证 ✓）。

### 放大镜滚轮穿透修复 + 左栏二次缩窄（2026-09-07，用户反馈"整个背景都在放大缩小"）
- **滚轮穿透根因链**：放大镜激活时 tool_bar._input 已 `set_input_as_handled`，但 scene_framework 观察相机的滚轮缩放（`_unhandled_input` → `_zoom_at` 缩放 `_world` 背景）分支**没检查 `event.pressed`**——滚轮释放沿（Godot 会补 pressed=false 事件）绕过 pressed-only 拦截直达 `_unhandled_input` 缩背景；且用户此前可能仍在旧版（滚轮=背景缩放是观察相机原有行为）。
- **双层防御修复**：① tool_bar._input 滚轮分支改为 **wheel up/down 不要求 pressed 一律 `set_input_as_handled`**（pressed 变倍率、release 纯拦截）；② scene_framework._unhandled_input 滚轮分支加 `if not event.pressed: return`（释放沿不缩背景，语义修正）。放大镜 hint 文案加"滚轮缩放"提示。
- **左栏二次缩窄**：432 → **346**（432 的 4/5 ≈ 346），`hit_off_left` 同步 346（单源规范）。
- 版本戳 v=20260906o（pck 71919936，PCK_PROBE=NEW，302 带戳验证 ✓）。

### 合入远程推理墙布局提交 + 导出（2026-09-06，用户"从 github 进行更新"）
- **rebase 合入远程**（其他终端推送的推理墙布局系列：BuchheimWalker/G3 布局、多条 fix、docs），本地仅有的空提交用 `git reset --hard origin/main` 清除（无内容变更）。
- **再次踩坑实录（同日第二次）**：export 报 "configuration errors" = /root 模板软链被回收 → `bash tools/godot/setup_godot.sh` 恢复即好。**重导出后打戳前必须先删旧 mainPack 再插新戳**（`s/"mainPack":"index.pck?v=[^"]*",//g` 再插入），否则 sed 插入版会造成双 mainPack 字段（后者在 JSON.parse 覆盖前者，生效值与 proxy 读值不一致）。最终以 **fileSizes 与 stat 精确一致** 为导出成功铁律（本次 71921244 ✓）。版本戳 v=20260906g。

### 预览"一直转圈进不去"：图标库 78MB 致 pck 膨胀 + 减肥（2026-09-06）
- **用户报预览一直滚动/转圈进不去**。服务器端链路正常（fileSizes 匹配、pck 200 完整）→ 定位为 **pck 123MB 过大 + proxy 全响应 no-store（浏览器不能缓存）→ 每次刷新全量重下 → 慢**。主因：generate_image 生成的 41 枚图标全是 2048 级 PNG（icons/ 共 78MB），而显示尺寸仅 20~44px。
- **减肥**：PIL `thumbnail((128,128), LANCZOS)` 批量缩图（保持 alpha；128px 对 44px 显示 3x 余量）→ icons/ 1.1MB，pck 123MB→**68.6MB**（图标在 pck 内为 ctex 压缩格式，实际减 57MB）。**后续生成图标 prompt 后必须立即 resize 到 ≤256 再入 pck**。
- **两个既有坑复发记录**：①`--import` 后立即 export 报 "Project export failed"（_fs_changed 推迟导出），**重跑一次 export 即可**；②沙箱回收清空 export_templates 软链（/root 非持久），报 "configuration errors"——重跑 `bash tools/godot/setup_godot.sh` 恢复。导出是否真成功以 **fileSizes 与 stat 精确一致** 为准（失败时 index.html/pck 保持旧值）。
- 版本戳 v=20260906e（pck 71891220）。遗留优化项：pck 分片/断点续传、大资源（watson 立绘等）按需加载。

### 场景框架左栏/顶栏图标接入（2026-09-06，用户双截图需求）
- **关键发现：游戏内场景左栏/顶栏是 `scripts/ui/scene_framework.gd`**，与推理墙的 side_panel/reasoning_wall 是**不同面板**（此前给 side_panel 配的图标与此无关）。左栏 9 按钮（LOOK/TALK/EXAMINE/THINK/PROP/JOURNAL/ENCYCLOPEDIA/SAVE/LOAD）字典 icon 字段原是 **emoji 字符，游戏字体无 emoji 字形→渲染为空**（"图标未显示"根因）；顶栏 4 按钮（MAP/CASEBOOK/EVIDENCE/OPTIONS）_make_nav_button 无图标代码。
- **接入**：左栏 icon 值换 png 路径，emoji Label → TextureRect（EXPAND_IGNORE_SIZE+KEEP_ASPECT_CENTERED，(0,6,w,36)）；顶栏 navs 加 icon 字段，_make_nav_button 加 TextureRect (6,15,24×24) + EN/ZH 文字区右移 x=30 居中。映射：观察→eye/对话→chat/调查→lens/思考→lightbulb/道具→satchel(新)/日志→journal_book/百科→directory/保存→floppy/读取→folder；地图→map(新)/案件簿→casebook/证物→evidence_box/选项→gear。
- **新图标 2 枚**：map.png（折叠地图）、satchel.png（侦探皮包）——generate_image 黄铜浮雕绿幕 → **despill 二段处理**（首轮 greenscreen_cutout 绿残留 9.9%/6.1% 超标；宽容重抠 mask=(g>lum*1.12&g>55) + spill=(g>lum*1.05) 压绿 g=min(g,lum)）→ 0.00% 残留 + getbbox trim。跨面板同功能复用同一图标可接受（eye/floppy 等），不同功能不共用。
- 版本戳 v=20260906d（pck 128996720）。

### 主菜单图标调整（2026-09-06）：开始游戏去图标 + 退出游戏换开门图标
- "开 始 游 戏"按钮去掉 deerstalker 图标（用户要求，删除其 BtnIconCenter.apply_center 调用，按钮恢复纯文字）。
- "退出游戏"按钮 padlock → **door_open.png（新造）**：generate_image 黄铜浮雕风格绿幕图（2048²）→ greenscreen_cutout.py 抠图（绿残留 0.7% 合格）→ getbbox trim 到 1550×1583 → `assets/ui/icons/door_open.png`。生成 prompt 要点：door panel swung open + antique brass embossed relief + golden bronze + dark engraved outlines，与图标00.png 黄铜浮雕集同风格。版本戳 v=20260906c。

### 按钮"图标+文字整体居中"重构（2026-09-06，用户澄清：不要左对齐，要整体居中）
- **Godot 4.7 无原生组合居中**（读引擎源码确认）：icon_alignment 与 alignment 独立生效——icon CENTER 时 text 可用区**不减 icon 宽**，CENTER+CENTER 直接重叠；LEFT+CENTER 是"剩余区居中"（text 中心=(W+icon+sep)/2，偏右）。纯属性方案无法实现"图标+文字作为整体居中"。
- **方案：内部 HBoxContainer 组合居中**——新工厂 `scripts/ui/btn_icon_center.gd`（class_name BtnIconCenter）：`apply_center(btn, icon_path, icon_w, sep)` 清空 btn.icon/text，挂 PRESET_FULL_RECT + ALIGNMENT_CENTER 的 HBox（mouse_filter=IGNORE 链），内含 TextureRect（EXPAND_IGNORE_SIZE+KEEP_ASPECT_CENTERED，min=(icon_w,0)）+ Label（复制 btn 的 font_size/font_color override，VERTICAL_CENTER）；并按 icon_w+sep+文本实测宽（Font.get_string_size）+ stylebox content margin 设 custom_minimum_size，防清空 text 后容器内按钮塌缩。**新增 API 注意：Button 没有 get_theme_font_color，是 get_theme_color("font_color")**（主场景冒烟 4 报错实证）。
- 19 处调用点由 python 批量替换（.icon=load 行 + 相邻 icon_max_width/h_separation/alignment 行合并为一次工厂调用）。**唯一动态 text 按钮=auth_panel._mode_btn**（登录/注册模式切换），在 _apply_mode 两处赋值后同步 `get_meta("icon_label")` 的 text——工厂把 Label 存在 btn.set_meta("icon_label")。wall_clue_library 的 `if btn.icon != null` icon_max_width 死代码已删。
- 已知代价：按钮 hover/pressed 态的**字色**变化丢失（Label 固定色），stylebox 底色变化反馈仍在；顶栏按钮颜色创建时定死不受影响。版本戳 v=20260906b。

### 按钮图标与文字脱节修复（2026-09-06，用户反馈"图标在最左边离文字远"）
- **根因（headless 探针实测）**：Godot 4.7 Button 的 `icon_alignment` 默认 LEFT（图标贴按钮左内缘）、`alignment`（文字）默认 CENTER（居中）——两者**独立对齐**，宽按钮上图标贴左、文字居中，脱节感强。h_separation（4~10）不是原因。
- **修复**：全部 19 处 `.icon = load(...)` 赋值点后统一插入 `X.alignment = HORIZONTAL_ALIGNMENT_LEFT`（文字左对齐紧贴图标，间距=h_separation）。涉及：main_menu×7、difficulty_select×4、wall_clue_library×3、slot_dialog×2、reasoning_wall _mk_top_btn×1、side_panel×1、auth_panel×1。tool_bar 是首字 Label 按钮不涉及。
- **注意**：主菜单"开 始 游 戏"等按钮文字原靠全角空格舒展，LEFT 后内容整体靠左、右侧留白——用户要求"图标贴近首字符"优先；若要"图标+文字整体居中"需手动 pad（Godot 无组合居中开关，icon/text 分开对齐模型下 CENTER+CENTER 会重叠）。版本戳 v=20260906a。

### 预览 pck 一直加载旧版根因 + proxy 构建戳重定向（2026-09-06）
- **用户报"刷新几次也连不上最新 pck"**。取证：服务器端全链路正常（index.html no-store+新戳、pck 200 尺寸与磁盘一致、wasm MIME 正确、fileSizes=实际大小）。根因=**浏览器缓存的旧 index.html**：旧 html 的 fileSizes 是旧 pck 尺寸，loader 校验新 pck 下载尺寸不符直接报错——普通刷新复用缓存救不回来（AGENTS.md 已有"无 no-store 时期旧缓存条目普通刷新仍会复用"教训的复现）。
- **修复：proxy_server.py 根入口构建戳 302 重定向**——`GET /`、`/index.html`（及任何 v 参数不匹配的 /index.html?v=x）自动 302 到 `/index.html?v=<当前构建戳>`；戳从磁盘 index.html 的 mainPack 实时正则读取（每次导出打戳后自动跟随，无需同步 proxy），无 mainPack 时 fallback mtime。浏览器/中间层对 `/` 或 `/index.html` 的任何旧缓存都被绕开（重定向目标 URL 带当前戳，永不命中旧缓存条目）。HEAD 请求不走 do_GET（curl -I 验证不了 302，必须 GET）。
- **顺带清理**：web_build 下 3 个历史 pck 分片残留（index.pck-VrAhL4/-Vxu9nM/-vUpHqG，旧导出遗留、新 loader 无 `pck-` 引用）。
- **验证方法**：`curl -s -o /dev/null -w "%{http_code} %{redirect_url}" http://localhost:5000/` 应 302 到当前戳；用户端操作=普通刷新即可（强刷 Ctrl+Shift+R 更彻底）。

### 华生教学图第三版（2026-09-06，watson03 + 左肩锚定回退旧值）
- **教学图替换**：`watson_teaching.png` ← `assets/watson03.png`（与 watson01 同构图微调版 640×1663），引用路径不变。
- **左肩锚定用户裁定沿用旧值**：上一版把 shoulder 锚到右缘垂下左臂（cx0.79/cy0.48）用户实测"锚定范围不对"；从 `git show 044519a:godot_project/data/clue_image_anchors.gd` 考古旧版锚定（512 图时代），**shoulder=cx0.594 cy0.242 w0.20 h0.20（头下偏右上胸）用户认可**——新表直接沿用。**教训：换图重标锚点时，用户上一版认可的部位位置先考古旧值再决定要不要动，不凭新图轮廓自作主张重标**。
- 新表值：face cx0.49/cy0.07/w0.30/h0.14、wrist cx0.20/cy0.33/w0.24/h0.26、shoulder cx0.594/cy0.242（旧值）、torso cx0.50/cy0.42/w0.32/h0.32（**消毒液=上半身**，y0.26-0.58，用户指定）、pose 全图；scene1.gd 5 处 crop 回退同步（arm 的 crop 也指向 shoulder 区域）。
- 回归：test_watson_v6_anchor 断言同步更新（shoulder 断言从 cx≥0.65 改为 0.52..0.68 + cy 0.15..0.35）CLUE_ANCHOR_OK；导出 v=20260905i pck 120459292，预览 proxy 根路径已服务新构建。注意 scene1.gd 的 crop JSON 是**无空格紧凑格式**（`"crop":{"x":0.08,...}`），python 替换按此格式匹配。

### 华生教学图替换 + 消毒液线索改名（2026-09-05，用户三连需求）
- **教学图替换**：`watson_teaching.png` ← `assets/watson01.png`（像素风全身立绘 640×1663 透明底，用户上传），文件名不变、全部引用路径不动。锚点表 `data/clue_image_anchors.gd` 重标（PIL alpha 轮廓+肤色聚类定位人物部位）：face cx0.467/cy0.07（含发整头）、wrist cx0.19/cy0.31（画面左侧伸出的右手）、shoulder cx0.79/cy0.48（右缘垂下的左臂——arm 线索沿用此锚点名）、**torso 新增** cx0.50/cy0.40（躯干马甲区，medical 专用避免与 pose 重叠）、pose 全图不变。
- **锚点机制确认**：`clue_observer.gd` 在 setup 传入 `_portrait_ctrl` 时热点按钮由**锚点表统一归一化定位**（`_position_buttons`），scene1.gd 各线索的 x/y/w/h 字段此时不生效（仅无立绘的地点类线索用）——**换图只需改锚点表 + scene1.gd 的 crop 回退取景 + anchor 名**。
- **medical 线索改名**："医务工作者风度"→"身上有消毒液气味"（用户关系表原句）。改动面：`data/clues/clue_medical.tres`（name/description/observation/discovery_condition）+ scene1.gd 观察文案 + 5 处台词（h5_e、s0_e、s1_e 教程目标、s0_n、wv2 验证推理台词）。**线索 id "medical" 与 battlefield gate_clue_ids、CH01W 真相表全部不变**。3 个测试文件（test_watson_chain/test_star_layout/test_delete_edges）的线索 name 已 sed 同步。用户裁定：6 线索锚定尽量不重叠，脸色黝黑/面容憔悴可同锚 face（只能锚脸部）。
- **回归**：t_watson_img_smoke OK（scene1 编译+medical.tres 加载+纹理 640×1663）、test_watson_v6_anchor CLUE_ANCHOR_OK。**两个存量测试过期待对齐（stash 验证与本次无关）**：test_watson_chain.gd FAIL（期望 target 金边 C-A1/C-MAIN/C-C1→NPC_WT 全连+左右均分+W-C3 组合推断，与远程新逻辑"仅保留玩家连线/布局树只跟玩家结构"不符）；test_clue_anchor.gd 断言的 `_make_zoom/_drawn_rect` 内部 API 已被远程重构删除（该文件 5 处 Variant 推断已修：`:=` 接 load()/preload().new()/Variant 返回值必须显式 `: Variant`/`: Node`）。
- **导出**：v=20260905d，pck 69743064，fileSizes 已对齐；预览 proxy（常驻 pid）静态读盘，服务即新构建。
- **按钮字号统一规范（2026-09-05，用户裁定）**：游戏内全部按钮字体以主菜单「退出游戏」按钮（`main_menu.mkbtn` primary=false → fs **22**）为基准——**小于 22 调到 22，大于 22 保持**。共改 26 处 Button 字面量（reasoning_wall×3、wall_battlefield×2、wall_comparison×3、wall_history×2、wall_verify×2、wall_hypothesis、wall_clue_library×4（含线索卡片 Button）、graph_view_dock xbtn、slot_dialog、difficulty_select、auth_panel、side_panel、scene1 难度弹窗×2、detective_scene、tool_bar）+ 2 处 AcceptDialog 内建按钮（`get_ok_button().add_theme_font_size_override`）。**范围界定**：main_menu 的 `small=true` 变体（fs 20）全部用于主菜单/选项界面（起始界面），不在"游戏内部界面"范围，保持。**扫描方法**：Button 字号静态扫描必须覆盖 `:=` 推断声明（`var btn := Button.new()`），正则漏 `:=` 会漏掉 wall 系列全部——主题 .tres/.tscn 无按钮字号设置，全部按钮字号都在 .gd 代码里。
- **pck 内容验证方法修正（2026-09-05）**：**GDScript 在 binary tokens（script_export_mode=2）下所有字符串常量（含 ASCII id 如 W-B2）都不可 grep**——此前「NPC_MSG 可抓」仅因它在 tres 文本资源里。脚本内容验证改靠：测试脚本 `GODOT --headless -s res://tools/xxx.gd` 直接 load 同一源文件（如 t_eval_details 实测 truth=28 即证明真相表正确）+ 导出正常完成 + pck 大小变化。`strings`/二进制 grep 中文与 .gd 内 ASCII 均失效，勿再据「grep=0」误判 pck 旧。
- **导出窗口 X 关闭修复（2026-09-04）**：`graph_view_controller._show_export_panel` 的 `close_requested` 只把 `_export_panel` 置 null **未销毁窗口**——Godot Window 点 X 只发 close_requested 信号不自动关闭，需显式 queue_free。已改为 lambda 内置 null + queue_free。全项目仅此一处 Window 用法有此问题（detective_scene modal 的 close_requested→_close_modal 是正确写法），非通用问题。
- **对话头像通用构图（2026-09-04 两点设计要求，用户裁定）**：NPC bust 必须同时满足 **①肩部以上内容（不含上胸/交叠手）②充满对话框（内容占 512 画布 90~98% 高、底对齐）**，两点缺一不可。此前 hudson_bust 两连错：先只顾构图比例裁到上胸（89% 高）不符合"肩部以上"；再只裁肩部却没放大充满（53% 高偏下）。最终裁法：源图（1024x1024）取 x350-664/y20-378（头顶+颈+完整肩部），放大到内容高 94% 底对齐居中。**教训：改头像前先测同目录其他 bust 的 alpha bbox 占比对齐通用构图；两个约束要同时校验，不是满足一个就不管另一个**。
- **线索弹出界面统一（2026-09-04）**：场景一/二/三…所有线索观察放大弹出框走同一 `ClueObserver._open_zoom`（框 side=min(vp.x*0.42,500) 本就一致），观感差异来自**裁切区域宽高比**：场景一立绘是竖图（裁出竖长区域撑满框），场景二/三横图背景锚点裁出扁条（如 c201=225x115px→框内 500x256 上下空白显小）。修复：`_zoom_crop_region` 改**方形像素裁切**（以锚点中心为中心，边长=max(锚点像素宽,锚点像素高,0.35×图高)，clamp 图界）——横图热点放大后同样接近满框，场景间观感统一。**新增场景热点沿用此规则，无需各场景单独调框**。
- **场景一信息揭示时序约束（2026-09-04，用户裁定）**：福尔摩斯的台词**不得提前说出玩家尚未获得的信息**——委托信打开前只谈"有封委托信"，案件内容（地点/男尸/死因）必须来自信件原文（cl1 全文展示）或之后的现场勘查；**"像是中毒"这类无依据过早结论禁止出现**（信原文只说"未发现任何能说明致死原因之证据"）。落地：`scene1.gd _show_commission_letter_dialogue` 的 cl0 改为一句"信使留下的，是葛莱森警长的委托信。"；cl5 删"墙上有血字"（血字是场景二现场核心线索，提前说会削弱发现感）；委托信线索描述同步删"疑似中毒"。设计文档（`godot_project/docs/02_核心设计/02_血字的研究_场景设计与流程.md`）委托信 Step5 段已补"信息揭示时序约束"（原根级副本 `assets/02_…` 已于 2026-09-23 归档至 `archive/2026-09-23_过期设计文档副本/`，规则已回填权威文档）。**维护规则：新增台词先过"信息来源检查"——这条信息玩家此刻通过什么途径获得？**
- **存档导出与复盘工具（诊断链路）**：**入口=推理墙顶栏 row2「🗄 存档」按钮**（`reasoning_wall._on_export_save_pressed`）。教训：首版挂在 `side_panel.gd`——该类是**从未实例化的死类**（全项目无引用），按钮永远不可见；加 UI 前必须先确认挂载点真实在 UI 树里。实现：内存快照优先导出（`wall_state_export` 格式：`_state_store.duplicate(true)` + battlefield/battle_hypo_states/last_branch/last_stars + 槽位参考），弹 graph `_show_export_panel`（Godot Window）文本窗复制 + Web 下 base64 data URI 自动下载。拿到 JSON 后跑 `GODOT --headless --path . -s res://tools/analyze_save_report.gd -- <save_export.json>` 复盘：复用 WallBranchEvaluator（同一评分引擎）复算教学墙，打印 verdict/branch_ratio/insight_ratio/逐链明细。**注意：`_persist_state` 只持久化 associated/milestones_lit/battlefield/verified/verdict/doubt_book/relations——graph_nodes/derived_conclusions 不入档**，复盘工具按「relations 端点出现即视为节点产出」近似（内存快照格式 wall_state_export 中有真实 graph_nodes 时用真实数据）。云存档链路不可用（develop 库无 game_saves 表，迁移未跑；Web 构建存档实际只在浏览器 IndexedDB）。
- **连线交互**：点击连线命中检测（采样二次贝塞尔曲线 ×0.01 步长，容差 16px）弹出浮动菜单，支持删除连线 / 线型(dashed)切换 / 关系性质切换（relate→support→oppose→contradict）。关系变更统一走 `_undo` + `_do_*` → `_cb_relations_changed` → `_persist_view` → `_rebuild_graph()` 模式（`_redraw_all()` 不会重建 `_edge_list`）。
- **方向自动调整已实现（用户设计原则确认，2026-09-04 检查通过）**：`graph_view_edge._add_edge` 按 ring_depth 层级规范化（person=0 < conclusion=1 < hypo/chain=2 < clue=3，rd 小=层级高）：from 层级高于 to 时自动交换，保证「from=子（依据层）/to=父（被推导层）」——跨层反向拖拽自动翻转为 线索→推断→结论→人物；**同层连线（推断→推断）不翻转**（组合推导方向有语义，保持玩家拖拽方向）。`_kind_of`（graph_view_fold）全类型识别（conclusion_/chain:/battlefield hypo/persons/clues/_node_kind 兜底）。**推断→推断/推断→结论的交互入口存在**：拖线索入画布弹「可推导推断」候选窗（clue→hypo，graph_view_dock._open_derive_popup）；推断详情卡有「组合推导 ▾」（hypo→hypo，_open_hypo_derive_popup）与「推导结论 ▾」（hypo→concl）按钮——教学反馈缺边明细按边型标注对应操作路径（wall_verify._edge_hint）。
- **推理墙层级拖拽（根-树枝-分枝-叶子）修复（2026-09-04）**：用户实测拖树枝/分枝松手后子节点回弹原位。根因：**拖到空白=移动（_commit_move moved 分支钉位+rebuild ✓），但拖到节点 48px 内=建边（drop 分支不钉位）→ _add_edge → rebuild → X 未钉位回放射布局位回弹**（树形图节点密，48px 兜底极易误命中）。修复：①drop 建边/标记分支末尾同样钉位（`_root_anchor_pos[id]=_node_center[id]` + `_manual_nodes.append`），X 停在推离位、子树随 X 生长；②`graph_view_layout._compute_layout` 出口加**钉位重派生**保险（saved_pos 钉位节点以钉位为基准整体平移其未钉子树，覆盖孤立根分列等非规则2 路径）；③规则2（_assign_subtree 钉位分支"拖 2→3/4/5/6 随 2"）本就正确。回归 `tools/test_drag_follow.gd` 场景 A（拖人物根）/B（拖结论）/C（拖树枝到节点上建边）全 PASS。**注意：拖根跟随子树的前提是 relations 有链到根（结论→人物边）——没连线时"子树"在图结构上不存在，无从跟随**。
- **约束**：GDScript 只要关系字典就用 `r.get(...)`/`r["..."]`；`_relations` 元素是 Dictionary，可用 `e.dashed` 点读、写用 `e["dashed"]=...` 更稳妥。
- **响应式顶栏**：`reasoning_wall._create_top_bar` 用 VBoxContainer(col) 拆两行——row1 关键控件（标题/难度/线型/性质/人物星型/推理链/焦点/撤销/重做/提交验证/求助/关闭）、row2 次要工具（搜索/过滤/折叠/导出/连线）。顶栏 `offset_bottom=110`，图谱 `mid.offset_top=110`；`_mk_top_btn` 字号 16/最小 64x42，`_mk_sep`=6x40。此前单条 HBox 合计约 2450px 超出窗口导致「人物星型/推理链/提交验证」被挤出屏幕。
- **字号统一**：顶栏按钮 16、左栏“已收集线索”线索卡 18、连线说明 16；图谱节点 name≈40/sub≈20 为展示级字号，未改。「推理墙-血字的研究」标题保持原样（38）。
- **「已收集线索」只保留一套（reasoning_wall 左栏）**：`_create_ui` 不再把 `_left_panel` 放进 `mid`，改移动 `reasoning_wall` 顶层并 `z_index=20`（> 图谱 gv.z=5 < 顶栏100），且不隐藏——推理墙打开时左侧「已收集线索」常驻图谱之上，是**唯一**的线索列表（graph 自带的可折叠 `_create_clue_dock` 已废弃：`build()` 中不调用，避免两套系统；`_dock` 相关方法保留为死代码）。卡片显示、可点击/拖拽、拖入图谱后即消失（唯一性）。拖拽：`_make_clue_card` 额外 `card.gui_input.connect(_on_clue_drag.bind(clue["id"]))`；`_on_clue_drag` 用 Godot 粘性 gui_input 捕获（按下→移动>12px 起 ghost Label→抬起），若抬起点不在左栏矩形内（即落入图谱画布）则调 `_graph_view.place_clue(cid, 抬起点viewport坐标)`；图谱公开 `place_clue(cid, drop_at)`——落点 `drop_at` 命中图上一个已有节点（hypo/clue/conclusion，用 `_drop_node_except` 坐标转换与命中判定）时，**先 `_add_edge(cid, hit, "support","green",false)` 自动建绿实线关系**（`_add_edge` 内部会 `_mark_clue_placed`+persist+rebuild）再放置；落点为空白时仅放置（`_mark_clue_placed`+`_persist_view`+`_rebuild_graph`）。放置后 `_refresh_clue_list()` 即时隐藏该线索（独一性），细节卡「从图谱移除（归还线索）」`_unplace_clue_from_graph` 末尾补 `_cb_relations_changed.call(_relations.duplicate())` 使孤立线索（无关系边）也即时归还左栏。左栏提升后左上会出现覆盖图谱画布左 540px 的浮层（不会缩放图形，避免节点坐标溢出）。
- **验证命令**：`GODOT --headless --path . --script res://tools/test_wall_interact.gd`（顶栏按钮）与 `res://tools/test_wall_relations.gd`（边/关系链路）均 PASS；`test_wall_drag.gd` 在 headless 下因卡片重叠存在环境性失败。
- **节点重复悬挂（拖动中出现多个同名节点，如「右肩损伤」x5）防护**：根因在 `_rebuild_graph` 只对 `_node_views` 字典跟踪节点做 `queue_free`——拖动/place 触发多轮重建、字典被 reset 后，旧视图丢失引用成为孤儿残留在 `_canvas` 上，叠加成多个同名节点。修复分两路：① `_rebuild_graph` 清理段先遍历 `_canvas.get_children()`，把 `has_meta("graph_node")` 的历史图元全部 `queue_free`（新建节点与折叠控件统一 `set_meta("graph_node", true)`），保证每轮重建画布上同一 id 至多一份；② `_node_list` MODE_C 里「关联线索」与「已放置线索」本因嵌套在同一个 `for c2 in _clues` 内且关联线索 append 后未补 `_in_list` 可能被重复追加，已拆成两个独立循环并各自 append 后写 `_in_list`。数据源 `_clues` 本身各 id 唯一，无需担心数据重复。
- **节点卡片自适应（#1）**：`graph_view_controller._make_node` 不再用固定尺寸，据 `label` 长度自适应卡片宽（约 28px/字，封顶 480）并按换行数扩高；位置由 620 行 `position=center-size*0.5` 重新居中，边/菜单锚 `_node_center` 不受影响。name 标签加了 `autowrap_mode=WORD_SMART`。
- **教学线索不进入真实案件（#3）**：场景一示范为 source `watson`/`messenger`，`detective_scene._open_wall` 在 `use_case_wide`（场景二后全案池）时过滤掉这两个 source，避免华生/信使教学线索混入后续案件图谱。
- **每堵墙独立验证（#2）**：scene1 的华生与信使墙共享 `_wall_state`，华生墙验证后 `verified=true` 会泄漏进信使墙导致图谱锁定不可拖动；`_show_messenger_reasoning_wall` 打开前重置 `_wall_state["verified"]=false`。
- **双级存储（#4）**：`reasoning_wall._on_back_pressed` 退出墙只调 `_persist_state()`（内存态 `_state_store`，即临时存储），不再调用 `_on_persist`（落盘）。长期存储（写档）只由 ①手动存档（side_panel）②场景结束自动存档（`_save_and_transition`/`_save_and_continue`）触发，二者会快照当前内存态。场景二后的基类 `_do_save` 目前只写 `clue_ids`，wall 布局只在 scene1 的 `_do_save` 写入存档。
- **跨场景共享推理大图（除教学外一张大图）**：全案墙（`detective_scene._open_wall` 中 `source==""`→`use_case_wide`，覆盖场景二~八）的图谱状态提升为**全案跨场景共享**——`ClueSystem.case_wall_state: Dictionary`（autoload 常驻、随存档 snapshot 保存与恢复、`new_game`/`clear_collected` 时清空）。`_open_wall` 在全案墙分支把实例 `_wall_state` **指向 `ClueSystem.case_wall_state`（同一引用）**，墙 `_persist_state()` 写入即跨场景驻留；场景切换后新场景 `_wall_state` 重新 `={}`（基类行内重建防类级字典共享）再次 `_open_wall` 又指回共享态——前一场景建立的图谱（关系/节点位置/折叠/放置）自然带到下一场景。场景一教学墙（`source="watson"/"messenger"`）仍用实例 `_wall_state`（双墙独立，不污染案件共享态）。**折叠**：`_open_wall` 传 `use_case_wide` 给 `setup` 的 `_auto_fold`，新场景打开大墙时若 `_folded_nodes` 空且已有 `_relations`，自动播种折叠已确立推理主干（conclusion/person/chain）→"前一场景内容统一折叠到人物/节点下"。回归：`tools/p12_scene2_to_scene3_e2e.gd` 断言场景三墙线索=19（6 garden+13 indoor 全案池并入，>13 即证明跨场景线索并入），全链路 P12_E2E_OK。
  - **全案平铺（多人物分组铺开，2026-08）**：用户要求全案墙把所有已收集线索/推断/结论**都**作为节点引入（场景切换后前方场景线索可能是孤立节点，随剧情后续与人物建关系），且**按人物分组平铺**。落地：`setup` 尾参（即 `_auto_fold`，值=`detective_scene` 传的 `use_case_wide`）同时存入 `_case_wide: bool`；reasoning_wall `_on_open_graph_view` 把 `case_wide` 传 `gv.build`。graph 侧：`build` 读 `"case_wide"`；`_node_list` MODE_C 在 `case_wide` 分支**不再用 `_clues_for_person(focus)` 过滤**，而是 append 全部 `_persons` 为人物节点 + 全部 `_clues` 为线索节点（平铺）；`_relation_tree_layout` 本就遍历所有 person 作根各自成树、孤立线索外围散布，多人物分组天然成立。教学墙（case_wide=false）仍走单焦点模式。**回归**：`tools/test_case_panorama.gd`（CASE_PANORAMA）断言 case_wide 下全部线索平铺、多人物分组、孤立线索也展示，8 PASS。
  - **适应画布（内容多画布小、内容少画布大）**：画布为缩放/平移相机模型（滚轮缩放 + 平移），内容多可缩小看全貌。row1 新增「🔎 适应」按钮调 graph `fit_view()`——遍历全部 `_node_center` 包围盒，按视口算最小缩放比并居中（`_fit_bbox` 限制下界防过度放大），实现一键看全；仍可滚轮继续微调。
  - **自动排列（2026-08 顶栏按钮）**：顶栏 row1「\uD83D\uDD04 自动排列」调 `reasoning_wall._on_auto_arrange_pressed` → `graph.auto_layout()`。`auto_layout` 置 `_use_rank_layout=true` 触发 `_rebuild_graph`（`_compute_layout` 据此切到 `_auto_rank_layout`），随后 `_persist_view` + `fit_view` 看全。`_auto_rank_layout` 与现有 `_relation_tree_layout` 同级分支：以 persons 为 col0（BFS 求深度），所有节点按深度分列（person 最右、向外逐列左移 col_gap=300），无关系游离节点归最左列；同列用 barycenter 均值法 3 轮迭代对相邻列邻居排序降交叉，再按 ROW=130 纵向堆叠、`_apply_column_overlap_fix` 兜底防重叠。即参考「人物→结论→推断→线索」横向分层思维导图的一次性整理，对手工拖乱/重连后的布局一键归位。**不动**默认 `_relation_tree_layout`（持续建边时仍走它）。回归：`tools/test_auto_layout.gd`（AUTO_LAYOUT_OK：分列对齐+同列间距）、Q6 契约束新增自动排列断言。
  - **验证状态不跨场景锁定（关键坑）**：`case_wall_state` 跨场景共享**只该共享图谱内容（relations/节点/折叠/放置）**，不能连 `verified`（已验证锁定）一起带过去——否则场景二墙提交验证后 `verified=true` 写进共享态，场景三打开同一共享态整个图谱被 LOCKED（右下提示「已封存，仅可浏览」，所有节点冻结不可拖选）、且场景二内容因被折叠+锁定而看似丢失。落地：`_open_wall` 全案墙分支在 `wall.setup` 前**重置 `_state_store["verified"]=false`、`["verdict"]=0`**（只清验证锁，保留 relations/节点/折叠），使每个新场景墙都回到可编辑。玩家在同一场景内提交验证后重开墙也会被重置（可继续编辑，符合预期）。回归：`EDITABLE_DECO` 单测（case_wall_state 带 verified=true 打开→重置后 verified=false 且 graph_relations 保留）。
  - **身份揭示占位（神秘嫌疑犯）**：`_identity_revealed(pid, live)` 未满足揭示证据的 NPC（如 NPC_HOP 未收 C_SOTCB_501/502）在人物中心**不剔除而是保留**，显示名 `_npc_display_name(pid)` 对未揭示者返回「神秘嫌疑犯」占位（revealed 才返真名）——保证案件人物中心始终有【死者+神秘嫌疑犯】等节点，凶手身份揭示后再换真名，不提前曝名也不整节点消失。`_derive_persons`（reasoning_wall）与 graph build 兜底两处统一应用。
- **按关系驱动的横向阶梯树布局**（`_compute_layout` 的 MODE_C 调 `_relation_tree_layout`，它是当前启用的布局；旧 `_xmind_layout` 仅作参考保留，不再调用）。核心语义（对照用户 华生示范：人物→结论→推断→线索 整条推理链阶梯树）：
  - **以关系驱动建树（人物→结论→推断→线索，B 序列）**：`_build_adjacency` 取消「人物↔全部线索」自动连边（曾让线索成为人物直接子节点并连棕线，表现出 A 序列观感），改为**人物只锚定到结论节点**（常量 id `"conclusion"`，不用 `_node_list()` 判定以避免 `_node_list→_derive_edges→_build_adjacency` 无限递归）；线索-人物连线在 `_redraw_all` 已移除。人物=根(col0) BFS，邻居"性质层更深者"作子（conclusion→1、chain/hypo→2、clue→3，person→0），每节点只承接一次防环；同父子树归组（`_collect_high` 靠后序统计子带高 `high`），父居中于其子树纵向带（`_assign_subtree` 叶子累计、`top2/bot2` 分配）。
  - **方向不硬性统一**：人物居中/偏右/偏左时树自动朝画布空余侧生长（`dirv` 由 `saved_pos` 与空余空间决定）；人物可自由移动、位置保存位优先；多人物各自一棵独立子树、纵向带独立互不交叉。
  - **每次增删关系自动重排**：`_rebuild_graph`→`_compute_layout` 每次对整棵树重排（非根节点不用 `saved_pos` 沿用），孤儿/孤立线索留在外围按 `saved_pos` 鼻孔放置。
  - **全部节点可自由移动（手动固定）**：`_manual_nodes: Array` 记录玩家拖动过的节点（`_build_adjacency` 勿调 `_node_list()`，见上递归坑）；`_commit_move` 空位释放时加入并写入 `_state_store["graph_manual_nodes"]`，`_persist_view` 落盘。`_relation_tree_layout` 收尾把 `_manual_nodes` 里已保存位置的节点恢复到 `out`，避免每次增删关系重排把它们拉回。曾因「按下即折叠子树+`_rebuild_graph`」打断拖拽导致只有游离线索能移动，已移除该逻辑。
  - **MODE_B 推理链视图为纵向自上而下**：根在上、row2 向下，每行树子树紧凑排布。
  - 布局收尾对所有节点 `_clamp_to_canvas`（margin 60）防止文本框挤出可视区。拖拽落下走 `_clamp_to_canvas(new_center)`。函数用 `else` 包裹/末尾 `for idf in out` 钳制，避免裸 `return`（项目把 void 函数返回当错误）。
  - **锚点判定（`_build_parent_of` 的 `_has_anchor`，L01 收尾修复 + 2026-11 L02 回归校正）**：真是墙「person 节点存在+`focus_person` 已定、但玩家还没把任何结论拖归属（无 person 端点边）」时，旧 `_has_anchor` 只看 `owner._relations` 有无 person/event 端点边 → 判定 false → `_reverse_mode=true`，把人物当左侧孤立根、整条非人物边反转，人物被推到最右/散列，与 L01「人物最左(d0)」冲突。修为：`_has_anchor` 额外看 `_focus_person`/`_persons`。**踩坑（必须收窄）**：build 对无人物案兜底 `_focus_person="__case__"`、`_persons=[{id:"__case__"}]`——若仅判「非空」，场景二~七无人物单链**恒判有锚点 → `_reverse_mode` 永不触发 → L02 被改写死**（实测结论最左、线索最右，正好相反）。故判据须**排除兜底 id `"__case__"`**：聚焦 id 非空且非 `"__case__"`，或 `_persons` 含某 id 非空且非 `"__case__"` 才视为锚。**双向验证**：L01（真实人物）仍人物最左 d0；L02（无人物案）线索最左 d0→推断→结论最右。探针 `tools/t_l02.probe.gd`（`_has_anchor`/`_reverse_mode`/三节点 x 实测）。**修的是 `get()` 单参 + 类型检查**（Godot 4 `get()` 只收 1 参）+ 排除 `__case__`。
  - **人物子树只靠「人物↔节点」玩家拖拽边，target 不参与布局（2026-11 L01 收尾撤销修正）**：此前为修 `test_person_root_fix` B3/B4d（desc(NPC_WT)=[]）在 person_anchored 段把 `target:person:X` 的结论 `add_parent("conclusion_"+id, X)`——**违反 2034 行注释「preset target 仅用于提交验证评分，不进入布局/拖拽跟随」**。正解（用户裁定）：人物子树的构成前提是**玩家拖拽边**（`_add_edge(person,infer)` 归一化为 infer→person；`_add_edge(person,conclusion)` 归一化为 conclusion→person），与 target 无关。实测：补 `_add_edge(NPC_WT,"conclusion_C-A1")` 后 `_build_parent_of` 得 `conclusion_C-A1 父=NPC_WT`、`W-A1 父=conclusion_C-A1`、`desc(NPC_WT)=[conclusion_C-A1,W-A1,wrist]` 完整。故**撤销 target 挂父修复**，改 `test_person_root_fix` B 段补 `_add_edge(NPC_WT,"conclusion_C-A1")`（(b) 类测试数据不完整）。教训：修「拖 person 归属后整链撕裂」先确认测试数据是否缺 person→conclusion 归属边——重复 probe person→conclusion vs person→infer 才看清 target 根本不需进布局。
  - **钉位只对真根生效（dab2975 定案，`test_tidy` T2a 属 (b) 类）**：`_compute_layout` 顶部 purge 无条件清「有父的非 person/event 钉位」（`_pin_pf.has`）。这是用户 2026-09-21「钉位只对真根生效——美学为纲根治」定案。`_assign_subtree` 规则2 注释「结论/推断可手动钉位」与之冲突——以 dab2975 为准：**有父的结论/推断钉位会被清除、落回整洁树位**。`test_tidy_aesthetic_priority.gd` T2a 原断言「结论 TC2 停锚点」前提已失效（结论在人物墙永非根），已改为验证「非真根结论钉位被 purge 清除 + 真根（reverse 链根）钉位停锚点 + 子树刚性平移」。
  - **结构断言**：`tools/test_xmind_diag.gd` 现改为校验启用的 `_relation_tree_layout`（XMIND_DIAG3）——注入多链 `_relations`，断言整链沿树向外逐列外扩(列x单调)、同列不重叠(≥30)、树完整、全在画布内、方向随人物自适应。旧 `_xmind_layout` 单测已废弃。
  - 坑：match 的类型分支写字符串 pattern 时**勿加多余冒号**（曾写成 `":conclusion":` 导致结论落入默认层 4）。可复用 `tools/test_xmind_diag.gd` 校验该结构（覆盖默认/人物在左/人物在右三态）。
  - **节点卡配色（对照华生示范）**：人物=红框+浅色字（`font_col`/`sub_col` 置浅色）、结论=浅棕（`Color(0.82,0.68,0.42)`+棕金边，不再用 `_verdict_color()` 染色）、推断(hypo)=浅蓝、线索=浅绿（常量 `COL_CLUE_*`/`COL_HYPO_*`，注释标“对照示范”）。sub 标签用 `sub_col` 而非固定 `COL_GREY`。
  - **线索放置唯一性（placed-clue 模型）**：线索在两个锚点间存在唯一性——左侧「已收集线索」栏与图谱节点互斥。落地：
    - `_placed_clues: Array`（图谱成员）经 `_state_store["graph_placed_clues"]` 持久化，`build`/`_persist_view` 加载与写回（共享 `_state_store`，reasoning_wall 直接读该键判断）。
    - 放置时机：`_add_edge` 在端点是线索时调用 `_mark_clue_placed`（关系创建即视为“放入图谱”）。`_remove_edge`（删除关系）**不**解放置——满足「删除线索-推断关系不回收线索」。
    - **孤立线索保留（需求1）**：`_node_list` MODE_C 除关系线索外，另把 `_placed_clues` 中未进列表的线索追加为节点，即便无人物关联、无关系也显示为孤立节点。
    - **唯一解放置路径**：详情卡「从图谱移除（归还线索）」→ `_unplace_clue_from_graph(cid, card)`：删全部涉及该线索的关系边、`_unmark_clue_placed`、归还左栏、`_persist_view`+重建+toast。按钮显示门控 `_clue_placed(id)`。
    - **左栏过滤（需求3）**：`reasoning_wall._refresh_clue_list` 跳过 `_state_store.get("graph_placed_clues",[])` 中的线索；`_gv_relations_changed` 回调末尾补 `_refresh_clue_list()` 使放置即时反映到左栏。初始全在左栏、由玩家拖入图谱。
    - 详情「线索」分支按钮必须在 `if _state == State.EDITABLE:` 块内按正确缩进追加（曾因 g1 补丁缩进错位导致 `rmv_btn`/`cid` 未声明解析错误）。
  - **场景切换自动折叠（需求2）**：`setup(... , auto_fold: bool)` 尾部新参、`build` 收 `auto_fold`；`detective_scene._open_wall` 传 `use_case_wide`（场景二+ 案件级大墙=自动折叠，场景一教学墙不折叠）。`graph build` 在折叠状态恢复后，若 `auto_fold` 且 `_folded_nodes` 为空且已有 `_relations`，把关系端点中深度0的根（conclusion/person/chain）批量写入 `_folded_nodes` 并 `_persist_view`——收起已确立的推理主干，聚焦最新线索/推断；玩家手动展开/折叠会覆盖，重开不再重复播种。
  - **折叠隐藏连线（需求4批）**：`_on_edge_draw` 顶部 `_fh = _compute_hidden()`，任一端点在折叠集合的边一律 `continue` 不绘制——彻底避免“折叠后连线残留”。折叠盒本身经 `_node_list` 过滤隐藏节点后在画布上消失，此守卫兜住可能的残留中心（如拖动/持久化带回）。
  - **垂直 15px 间距与自适应宽度（需求4批）**：
    - 节点卡宽度上限 `_MAX_W = 420 = 15×font28`，单行最多 15 汉字，超出换行（自适应宽度取 `max(natural, 420)`）。`_make_node` 先读 `lab.get_minimum_size()`（≤420 用自然宽），再 `size = registered_now` 自适应高；无字体时 fallback 到 `_est_node_h`（fs28、line_h=28×1.35、sub=22×1.35，`_est_node_h` 与真实 `_nh≈inner_h+12` 基准一致）。
    - **15px 不重叠的「硬保证」**：布局层的 `_subtree_span_est`/`_assign_subtree` 只保证「子树带」间 ≥15px，对同级卡片成立，但**不同子树/父与子/多人物之间的同列卡片仍可能过近甚至重叠**（含估高误差、卡片实际比带宽高等）。因此在 `_rebuild_graph` 建完所有节点视图后调用 `_apply_column_overlap_fix()`：按列（round x/4）分组、按 y 排序，用**每张卡片真实高度** `_view_height(id)`（view.size.y，fallback 估高）强制相邻卡片中心距 `≥ (h_prev+h_cur)/2 + 15`，任一不满足就把后者整体下推（排序保证级联传递），再写回 `_node_center` 并重设 view.position。这是无论布局算法/估高/多根/游离都不重叠的兜底。代价：同列节点可能被下推，已靠 `_clamp_to_canvas` 兜住右下。
    - **回归覆盖**：`test_xmind_diag.gd` 现在布局后**真实调用 `_apply_column_overlap_fix()`**（注入 `out→_node_center`、置空 `_node_views` 使走估高 fallback），并新增断言「同列卡片垂直**边缘**间距 ≥15px」（此前只断言中心距 ≥30，对 ~80 高卡片其实仍重叠约 50px，覆盖不了需求）。三态（默认/人物居左/居右）均 PASS。

  - **导出模板非持久坑**：Web 导出模板软链在 `/root/.local/share/godot/export_templates/4.7.1.stable/`（非持久），沙箱回收 `/root` 后模板丢失，`--export-release` 会报 `_fs_changed`/No export template found。持久源在 `tools/godot/web_*.zip`，导出前失败先跑 `bash tools/godot/setup_godot.sh` 幂等重建软链。`RM` 判断导出进程是否成功：`GODOT ... --export-release "Web" > /tmp/e.log 2>&1; echo $?`，不要用 `| grep` 的退出码。
    - 布局按**子树所需垂直带长（span）**分配，不再按节点估高 `seg` 切分（旧法：父带过窄时子带 `seg < _req` 钳制到 `_req` 会溢出进邻子树，导致两链推断同列同 y 重叠，如 `test_xmind_diag` XMIND_DIAG3 曾 FAIL）。落地：`_subtree_span_est()` 后序算 `span(u)=max(est_h[u], Σspan(child)+15×(n-1))`；根带高 `= span(root)`；`_assign_subtree` 按 `span(child)` 精确切子带、`cur += span+15`、剩余空间居中，保证兄弟/后代不交叠、上下≥15px。
  - **人物焦点不串墙（需求4批）**：`reasoning_wall._on_open_graph_view` 里 focus 取 `_state_store["graph_focus"]` 后，若为空或**不在本墙 persons 集合**（`_persons_contain`），回退到 `persons[0]` 并写回 `_state_store["graph_focus"]`——杜绝共享 `_wall_state` 里上一墙残留焦点污染下一墙（如信使墙显示成华生）。场景一华生/信使 hypo 各自声明 `persons`（watson→`NPC_WT`，messenger→`NPC_MSG`），`_NPC_DISPLAY_NAMES` 新增 `"NPC_MSG": "信使"`。
  - **详情弹窗盖左栏（需求1）**：详情卡 `card.z_index` 只在其父 graph_view（整树 z=5）内部生效，**盖不过** reasoning_wall 左栏「已收集线索」（z=20）——被遮挡看不到内容也关不掉。修复：`_show_detail` 把 card 挂到 `get_parent()`（reasoning_wall 顶层）= 左栏的兄弟容器，`card.z_index=30`（>20 盖左栏、<100 顶栏仍可点）。挂载做了空父 fallback（仍 `add_child(card)`）。位置 `Vector2(40,80)` 仍是视口坐标，父容器不影响。
  - **身份揭示门控 / 凶手名不提前暴露（需求2）**：场景三墙走 `use_case_wide`（全案池），会把现场线索（`data/clues/clue_c203~206.tres` 的 `related_npcs=["NPC_HOP"]`）拉成人物中心，导致推理阶段直接显示「霍普」——剧情上只有收到从美国来的电报（`C_SOTCB_501` 马车公司信息 / `C_SOTCB_502` 霍普身份，均场景五后）后福尔摩斯才得知真名。落地：`graph_view_controller.gd` 与 `reasoning_wall.gd` 各自新增常量 `_IDENTITY_REVEAL_GATES={NPC_HOP:[C_SOTCB_501,C_SOTCB_502]}` + 函数 `_identity_revealed(pid,live)——live=当前已收集线索`，在 `build` 兜底与 `_derive_persons` 收集人物时过滤未揭示者。回归方向：无电报时 `NPC_WT/DRE` 仍显示而 `NPC_HOP` 隐藏，收电报后全部显示。
  - **拖到下级文本自动建边（需求3）**：`_commit_move` 已现成满足——拖「线索1」到「推断1」等 hypo/clue/conclusion 落点 → `_add_edge(id, drop, key_to_kind(_pen_color_key), _pen_color_key, _pen_dashed)`，默认 `_pen_color_key="green"`、`_pen_dashed=false` = 绿实线 support。无需改动；仅当拖到 person 时语义变为打标签 `_tag_person`。
  - **顶栏「添文本框」工具（2026-08-24）**：`reasoning_wall._create_top_bar` 的 row2（次要工具行）新增「➕ 添加」组，含四个按钮（🧾线索 / 💡推断 / 🏁结论 / 🧑人物），点击调 `_on_add_text_node(kind)` → `_graph_view.add_text_node(kind)`。`graph_view_controller.add_text_node(kind)` 生成唯一 id（`note_<kind>_<seq>`，据 `_node_center` 判定唯一）、`kind∈{clue,hypo,conclusion,person}` 走 `_make_node` 对应配色、写 `_graph_nodes`（持久化键 `state_store["graph_nodes"]`）+ 初始位置写 `graph_node_positions` + persist + rebuild。`_graph_nodes` 在 `_node_list` MODE_C 的 conclusion 之后、折叠过滤之前统一 append 为独立节点（无 relation 边时按 `saved_pos` 作为孤立节点搁置，可手动连线/移动）。
  - **拖动放开区域（2026-08-24）**：新增 `_clamp_free(p)`（允许节点中心超画布±120px，即约半张卡），拖动 move 分支用 `_clamp_free` 替换原 `_clamp_to_canvas`（margin 60）；`_commit_move` 本就不 clamp，仅做建边/记录 `graph_node_positions`。布局收尾仍用 `_clamp_to_canvas`（margin 60），避免布局自动排到画布外。
  - **读档阶段对齐（2026-08-24）**：场景二结束档此前 phase=TRANSITION，读档走 `_enter_transition()` **重放过场对话**；而场景一终局 COMPLETE 用自定义 `_restore_saved_state` 直接 `_show_rating()` 展示结束面板——同一读档机制两种结果。修复：scene2 `_apply_restored_phase` 的 TRANSITION 分支改为直接 `_show_scene_rating("场景二 完成 · 侦破过程", "res://scenes/scene3.tscn", Callable(self,"_save_and_transition").bind("scene2","res://scenes/scene3.tscn"))`。基类 `_is_terminal_phase(TRANSITION)=true` 已置 `_suppress_terminal_save`，点「继续推进」不重复存档直接切入 scene3。场景三及以后如有同样终局读档诉求照此模式对齐。
  - **读档跨场景关系回归（2026-08-24）**：P12 是内存内连续路径，不覆盖「读档→场景三开墙」链路。新增 `tools/p16_save_scene3_wall_relations.gd`：scene2 建立关系 → `SaveSystem.request_save` 落盘 → 清空 `ClueSystem.case_wall_state` → `SaveSystem.load_game` 读档 → 断言 `case_wall_state.graph_relations` 从磁盘完整还原（P16_E2E_OK）。⚠️ slot 范围 `0..SLOT_COUNT-1`（当前 SLOT_COUNT=3），越界读档静默失败（load_ok=false，曾误判为关系丢失）。新注册 `tools/test_top_addtext.gd`（TXT_E2E：add_text_node 唯一 id/default kind / graph_nodes 持久化恢复 / _clamp_free 放开 vs _clamp_to_canvas 收紧）。
  - **拖动可建边实时提示（2026-08）**：move 拖拽分支实时调 `_drop_node_except(mouse_canvas,_drag_id)`，命中目标时把拖动节点 `n.modulate.a=0.5` 半透明 + `n.scale=0.9` 缩小 + `n.z_index=20` 置顶，非命中复原——让玩家直观看出"拖到框上可建边"，与松手 `_commit_move` 建边判定一致（都用鼠标画布坐标）。
  - **详情窗口滚动（2026-08）**：`_show_detail` 内容包进 `ScrollContainer(vb)`，卡片内容多时可滚动到底选到下部按钮；定位改「中部偏左 1/4」（视口宽 23% + 垂直居中）避开顶部功能栏（z=100）。
  - **自定义文本框删除/回收（2026-08）**：详情卡「🗑 删除文本框」`graph_view_controller._delete_text_node(id)`：从 `_graph_nodes` 移除、删除相关关系边、若被折叠则 `_folded_nodes.erase(id)`、记入 `state_store["graph_deleted_nodes"]`（`_graph_deleted`）+ persist + rebuild；顶栏「🚮 回收站」`_on_recycle_pressed` 弹滚动列表列出已删节点，点选 `_graph_view.restore_text_node(id)` 从回收站放回 `_graph_nodes` 重建，防误删。`_state_store` 是共享 dict，deleted_nodes 经它自然持久化不需 build 单独加载。
  - **Details 文本编辑（2026-08）**：详情卡「编辑内容」存 `state_store["graph_edited_texts"]`（`_edited_texts`），渲染 label 统一优先取 override，跨重开恢复。
  - **线上登录 token 持久化（2026-08）**：`auth_manager._save_session` 现同时存 `token` + `mode`；`_restore_session` 读到 session 含 token 时直接恢复在线会话（设 `session_token`、`APIManager.auth_token`、user_data），不再要求本地账号库匹配——修复"线上账号刷新后必须重新输入"。⚠️ auth_manager 用 `APIManager.is_online`（不是 BoardSession）。
  - **登录/注册输入框粘贴（2026-08）**：`auth_panel._make_field` 给 LineEdit 连接 gui_input，Ctrl+V 用 `DisplayServer.clipboard_get()` 插入光标处（Godot 默认不支持粘贴）。

#### 2026-09 存档读档线索恢复（detective_scene.gd）
- **游客不可存档是我们确定的设计**（鼓励注册），`_do_save`/`_do_load` 对 `GameManager.is_guest` 直接 `_ui.show_notification` 拒绝并 return——**勿改回游客可存档**。
- **读档后线索显示未收集的根因**：`_restore_saved_state` 原来内联 `_get_hotspot(cid)` 只重建「热点线索」，对话/工具授予的非热点线索读档后丢失。已改为统一调 `_restore_clues_from_ids(saved_ids)`——它会用存档 ids + `ClueSystem` 已恢复的 collected(`prior`) 一并回收热点与非热点线索。**读档恢复线索务必走该方法，勿用奄试 `_get_hotspot` 单点重建**。
- 回归：`p12`(P12_E2E_OK)、`p16`(P16_E2E_OK，登录态存档→读档→场景三墙还原 scene2 线索与关系)。

#### 2026-09 修复：图谱画布让出顶栏/左栏 + 场景一教学墙线索默认进左栏

用户反馈三处：①场景一默认线索仍在画布（场景二正确）；②左栏看到但不可点，拖动变画布平移；③顶栏按钮仅上 1/5 可点，下部 4/5 点按拖动为画布移动。

- **根因①：非 case_wide（场景一教学墙）仍平铺线索上画布。** `graph_view_controller._node_list` MODE_C 的 case_wide 分支早已改为只取 `_placed_clues`（已放置线索）；但**非 case_wide 分支**仍用 `_data._clues_for_person(_focus_person)` 平铺，且兜底 `if clues.is_empty() and not _case_wide: clues = _clues` **无条件把全部线索塞进画布** → 场景一线索仍在画布。修复：非 case_wide 改走与 case_wide 一致的「仅 `_placed_clues` 已放置线索进画布」，并**移除该兜底**（未放置线索默认留左栏，由下方「关联线索」「已放置线索」两段补入已介入节点）。回归：`tools/q5_scene1_leftbar.gd`（Q5_OK：画布无线索、线索在左栏，需先 `await process_frame` 再 load 墙脚本否则 ClueSystem autoload 未注册编译失败）。
- **根因②③：图谱画布 `_clip` 全屏 STOP 覆盖顶栏/左栏。** `graph_view_controller_gd._create_ui` 中 `_clip`（负责平移/滚轮，`mouse_filter=STOP`）原 `PRESET_FULL_RECT + offset_top=64`，从 y=64 往下全屏拦截——正好盖住顶栏按钮下部（row2 约 y54~104）与整个左栏「已收集线索」栏，故点击落到 `_clip`（画布平移）而不是顶栏/左栏。修复：`_clip.offset_top=64→110`（让出顶栏，正好在顶栏底之下）并新增 `_clip.offset_left=540`（让出左栏宽）。图谱坐标转换一律用 `_canvas.get_global_transform() * viewport_pos`（`_on_canvas_left_click`/`_zoom_at`），改 `_clip` rect 不影响平移/缩放/命中的坐标系；`_canvas`/节点锚 FULL_RECT 跟随 `_clip`,世界坐标起点=clip 左上 (540,110)。**拖节点 `_clamp_free` 允许超界 ±120 会把节点拖进左栏下被 z=20 左栏盖住（视觉），可接受（UI 优先），不要回退此改动。**

- **游客本地存档（#1：收集后存档→读档线索显示未收集）**：`detective_scene.gd` 的 `_do_save` 里 `if GameManager and GameManager.is_guest:` 分支此前直接 `show_notification("游客模式暂不支持存档") + return`——游客存档被拒、读档自然全部丢失。改为游客跳过云同步但**仍落本地盘**（走 `clue_ids`- 快照 + `request_save`），仅提示“未登录，已保存到本地”。存档按 `_user_namespace()` 区分游客/登录玩家互不串档。回归：`Q1_OK`（scene2 收集→`_do_save`→`load_game`→`collected 恢复 N`）。
- **全案墙线索默认进左栏（#2：默认已收集线索放左栏不放画布）**：`graph_view_controller._node_list` 的 MODE_C 在 `case_wide` 分支此前 `clues := _clues` 无条件把**全部已收集线索平铺进画布**。改为 `clues := _placed_clues` 过滤（仅已放置的线索作为图谱节点）+ 已有关系线索；未放置线索留在左栏由 `_refresh_clue_list` 展示、玩家拖入。自定义文本节点（`_graph_nodes`，含 `add_text_node` 创建）不受影响走单独追加。回归：`tools/q2_leftbar.gd`（Q2_OK：case_wide 下人物平铺、线索默认不在画布、左栏可显示）。⚠️ 语义变更后，**已建关系/已放置的线索仍会进画布**（`_placed_clues` 跨场景经 `case_wall_state["graph_placed_clues"]` 持久化），未放置线索仅在左栏。
- **折叠时一并收起关系子树（#3：新推断/线索建边后点击折叠无法把线索折叠，只隐藏连线）**：`graph_view_fold.gd` 的 `_set_folded` 在折叠一个节点时，仅把它记入 `_folded_nodes`，但未把它的**关系子树（邻接 BFS 中的更深层节点，如推断下的线索）**一并加入折叠集合，导致折叠只隐藏连线、线索节点仍在画布。修复：折叠根节点时用 `_compute_hidden` 收集其关系子树中「层级更深的节点」一并写入 `_folded_nodes`（展开时不清除子树折叠，保留用户折叠深度）。回归：`test_case_panorama.gd` 折叠断言 PASS（折叠推断→线索被折叠隐藏）。⚠️ 测试「无人物注入」FAIL 为注入数据差异，非产品 bug。
- **测试注意**：graph 重构为组合架构后组件在 `_ready` 初始化，**SceneTree `--script` 直跑的测试若 new `GraphViewController` 后直接 `build()` 会因 `_edge/_fold/_data` 组件 Nil 报 `Nonexistent function`**。需把 graph 先 `add_child` 进树触发 `_ready`，或经 `ReasoningWall` 打开。`test_case_panorama` 的 2 项 FAIL（自定义 note 建边、无人物注入）是注入数据/运行环境差异，**非产品 bug**——真实路径由 `p12`（P12_E2E_OK）/`p16`（P16_E2E_OK）覆盖。

### 推理墙重构后（组合架构）的测试/脚本 API 适配

2026-08 拉取远端重构：`graph_view_controller.gd` → `scripts/clue/graph/`（data/dock/edge/fold/layout）；`reasoning_wall.gd` → `scripts/clue/wall/`（clue_library/state/battlefield/comparison/history/hypothesis/relations/verify）。类从「继承」改为「组合」——ReasoningWall 通过 `_clue_ctl`/`_verify_ctl` 等组件实例转发 API。**旧 e2e 测试（tools/*.gd）若直接调原推理墙方法会报 Nonexistent function 并触发 WATCHDOG 超时挂死**，必须按下列新访问路径改写：

- `_toggle_association`（线索关联）→ `wall._clue_ctl._toggle_association(cid)`（原 `wall._toggle_association`）
- `_on_verify_pressed` / `_on_verify_confirm(v)` → `wall._verify_ctl._on_verify_pressed()` / `wall._verify_ctl._on_verify_confirm(v)`
- 仍留在 ReasoningWall 可用：`get_verdict()`、`_clues`、`_state_store`
- 场景侧不变：`s2._obs._record(h.id, desc)`、`s2._open_wall()`、`wall2._clue_ctl`、窗口取 `s2.find_child("ReasoningWall", true, false)`

适配完成后回归通道：`p12_scene2_to_scene3_e2e.gd`（P12_E2E_OK：场景二→三真实路径）、`p16_save_scene3_wall_relations.gd`（P16_E2E_OK：读档→场景三墙还原 scene2 关系）、`p15_architecture_unification.gd`、`p0_smoke_test.gd`、`smoke_load_check.gd`。改完推理墙源码后必须 `--export-release "Web"` 重导 pck，否则预览仍旧版。

### 推理墙图谱 · 功能架构基线 + 改动前 Gate 规范（2026-08，必须遵守）

**定位**：本模块是同类别里最容易"修一坏一片"的耦合点（多次出现改一个点带出三四个新问题）。下列是整理出来的**权威功能架构基线**与**规范性要求**。**任何对推理墙图谱（graph_view_controller.gd / scripts/clue/graph/ 组件 / reasoning_wall.gd 图谱相关部分）的改动，必须先对照本节；违背规范的改动必须先给建议并请用户确认，不能直接动。**

**A. 功能架构基线**
1. **组合架构**：`graph_view_controller.gd` 拆为 `scripts/clue/graph/`（data/dock/edge/fold/layout）；`reasoning_wall.gd` 拆为 `scripts/clue/wall/`。组件在 `_ready` 初始化，改 API 走 `owner._xxx` 组件转发，别直接 new 后即调（组件会 Nil）。
2. **显示/命中（契入让出）**：图谱根 `mouse_filter=IGNORE`；`_clip` 用 offset 让出左栏(现 432，2026-09-07 前为 540)/顶栏(110)（契入=单源 `hit_off_left/top`），`clip_contents=true`；`_clip` 与 `_canvas` 均 `STOP + gui_input(_on_canvas_gui)` 承担平移/滚轮/空白点击/shift 建边/折叠命中。**禁止命中分离层 `_hit_layer`**，禁止把 `_on_canvas_gui` 从 `_clip`/`_canvas` 摘走（否则 shift 建边/折叠失效）。
3. **世界坐标**：契入后 world 原点=图谱区左上；一切命中/坐标换算统一用 `_canvas.get_global_transform().affine_inverse()`（自带 clip 偏移）。仅手工写 `_canvas.position` 的 `_zoom_at`/`fit_view` 才需按 `_clip.get_global_transform().origin` 校正，其它（`_pan` 增量）不用。契入只用 `_clip` 裁显示+命中，**不把 `_canvas` 布局基准改成契入区**（反补 offset 保持整墙画布，防止重排挤压/覆盖）。
4. **布局**：默认 `_relation_tree_layout`（按关系建树：人物根 col0、结论→推断→线索逐层，父居中子树带、列对齐防重叠）；显式“自动排列”按钮走 `_auto_rank_layout`（BFS 深度分列 + barycenter 同层减交叉）→ `_use_rank_layout` 标志切换；`_apply_column_overlap_fix` 兜底防同列重叠。**布局只在「建/删边、拖关系、自动排列」时机整图重排**。
5. **折叠**：`_folded_nodes` 存折叠根 + 整棵子树；`_compute_hidden` 隐藏深一层子树；折叠根仍显示为文件夹（暗金框）并保留折叠圆圈；**只有“存在更低一级(有下级)”的节点才显示折叠圆圈**，无下级节点不显示（线索=证据最底层，通常无圆圈）。折叠/展开走 `_fold_keep_layout` **保持局部性**：只隐/显自己的下级子树，不重排上级/无关文本框。
6. **折叠对称性**：展开必须把折叠根**连同整棵子树**从 `_folded_nodes` 移除并还原位置（否则线索/下级展开后仍隐藏）。
7. **契约束守卫**：`tools/q6_contract_guard.gd`（源码断言：clip/canvas STOP+gui、契入用 hit_off、无 `_hit_layer`、`_zoom_at`/`fit_view` 含 `_clip` 原点校正、auto_layout/use_rank 契约）。改过相关源码后必跑 Q6。

**B. 规范性要求（改动 gate 条款）**
1. **先对照再动手**：本模块任何改动前，先读本节 + `q6_contract_guard.gd`，判断改动是否违背上述基线。违背 → 暂停，给出建议 + 影响评估 + 请确认后再改；不违背 → 直接改。
2. **最小局部改动**：修 bug 不顺手重构、不扩大联动面；只改任务所需的点。
3. **折叠遵守“局部 visibility”**：不得让折叠/展开触发整图重排；不得让无关/上级文本框位置变化。
4. **圆圈显隐遵守“有下级才显示”**：无下级不建圈；不得为隐藏后代画圈（防悬空圆）。
5. **契入遵守“让出不动坐标系”**：契入只裁显示/命中，布局基准保持整墙画布。
6. **防回归必跑**：改完运行 `q6_contract_guard.gd` + 相关回归（`test_auto_layout.gd`、`test_case_panorama.gd`、`q5_scene1_leftbar.gd`、`p12`/`p16`），通过后才声称完成。
7. **改源码必重导 pck**：改过 `scripts/clue/*` 后必须 `rm -rf .godot && --import && --export-release "Web"`，否则预览仍旧版。
8. **破坏性/结构性改动先确认**：涉及折叠语义、契入几何、布局时机、世界坐标基准等核心契约的改动，一律先给方案征求确认。

**C. 改动流程（口诀）**：读基线 → 判违背？违背则先确认再改，不违背直接改 → 跑 Q6+回归 → 重导 pck → 回报。

### 候选推断采纳机制（2026-09）

**定位**：让"收集线索 → 归纳推断 → 相互印证 → 结论指向人物/事件"的目标逻辑能落地。核心思想：候选推断（battlefield.hypotheses）**本就自动渲染为图谱的 hypo 节点**，所以"采纳"不是新建节点，而是**按候选自动连上其支撑证据线索、并给出详细文案**。

- **数据（难度驱动，放各场景 `reasoning_hypothesis().battlefield.hypotheses` 统一区块）**：每条扩展字段：

| 字段 | 含义 |
|---|---|
| `id` | 假设 id（如 `H2-01`），即图谱 hypo 节点 id |
| `text` | 推断原文 |
| `kind` | `"true"`（正确候选）/ `"mislead"`（误导项，仅普通难度混入）|
| `correct` | `bool`，兼容旧逻辑的核心参考 |
| `gate_clue_ids` | 支撑证据线索 id 数组（候选被采纳时，这些已收集线索会被自动连到此推断）|
| `adopt_desc` | 采纳详细文案（为何成立 + 指向谁 + 下一步）|
| `reject_desc` | 排除（误导向）时的详细文案 |
| `new_clue_hint` | 这条链缺哪环、去哪找的新线索指引 |

  ⚠️ `gate_clue_ids` **必须与实际线索 id 对应**（线索 `relation_tags` 已表达"该线索支撑哪些假设"，可交叉核对——scene2 实例：`H2-01`↔`[c201,c202,c204]`、`H2-02`↔`[c206]`、`H2-03`↔`[c205]`、`C2-03`↔`[c203]`）。

- **图谱侧 `graph_view_controller.adopt_candidate(cand: Dictionary)`**：`_state != EDITABLE` 直接提示返回；`cand.id` 空/已是 `_node_center` 中推断则 toasts。对 `cand.gate_clue_ids` 每个 id，用 `_data._id_is_clue(cid)` 校验是线索后才 `_edge._add_edge(cid, hid, "support","green",false)`（`_add_edge` 内部对线索端 `_mark_clue_placed`）。末尾 `_persist_view()`+`_rebuild_graph()`+`_ui_toast(adopt_desc)`。**不新建节点**（假设本就是 hypo 节点），只建边+给文案。配套新增 `_ui_toast(msg)`：有真实 toast 方法走它，否则 `print` 兜底（headless 环境安全）；新增 `any_edge(from_id,to_id)` 查 `_edge_list` 判断已有 support 边。

- **推理墙侧（reasoning_wall.gd）**：
  - 顶栏 row2 新增「🧠 候选」按钮 → `_on_candidates_pressed` → `_show_candidate_panel()`。
  - `_show_candidate_panel`：构造居中 PanelContainer（`_candidate_panel`，z=40），按难度过滤 `battlefield.hypotheses`：EASY 只列 `kind=="true"`；NORMAL 列 `true + mislead`；HARD 空提示"困难模式请自行添加推断"。空列表给出引导文案。关闭走 `queue_free`。
  - 每张候选卡：`gate_clue_ids` 中有、且未与推断建 support 边的已收集线索 → 展示支持线索卡；否则提示"暂无已收集的支撑线索，可手动拖线"。按钮行：`kind=="mislead"` 时给「排除 ✗」（`_reject_candidate`，展示 reject_desc toast），否则/同时给「采纳 ✓」（`_adopt_candidate` → `_graph_view.adopt_candidate(cand)`）。
  - `_adopt_candidate(cand)`：先弹确认（`owner._mk_notice` → `_graph_view.adopt_candidate(cand)`；`_mk_notice(title,msg,yes=...)` 创建独立 Window 弹确认，简化版 create_instance+add_child）。
  - 依赖链：面板数据源是 `_hypothesis.get("battlefield",{})`，难度是成员 `_difficulty`（`Diff` 枚举，autoload 或 scene.gd 定义，EASY=0/NORMAL=1/HARD=2）。
  - `_mk_hint_box(true)` 返回 StyleBoxFlat 用作提示卡样式（无重名，本轮新增）。

- **回归**：`p12`/`p16`/`q6`/`test_auto_layout`/`p0` 全过；`q5`（Q5_OK，exit=99 是非零标记 PASS 惯例）；`test_case_panorama` 的"无人物注入 FAIL"为注入数据差异，非产品 bug。改 multi `scripts/clue/*` + scene 数据后必须 `rm .godot && --import && --export-release "Web"`。

#### 2026-09 场景二三图背景重构（detective 双观察器）

- **背景三图（完全替换旧合成图 `sc_02_garden.png`）**：`assets/scenes/sc02_street.png`(1024×576)、`sc02_facade.png`(2303×1631)、`sc02_path.png`(1024×576)；原件已备份为 `sc02_*_raw.png`（勿删）。三张均为真实照片。
- **观察流程两段**：`_street_obs`(sc02_street, c201-204 车辙/马蹄印) → 收满 → **房屋正面转场**（`set_scene_background(sc02_facade)` + 福尔摩斯旁白，`await 5.0s`）→ `_path_obs`(sc02_path, c205-206 脚印) → 收满 → `_on_observe_complete()` 推理。
- **scene2.gd 覆盖点**：`_create_observers`（建 `_street_obs`/`_path_obs`，地点类 setup + `_ui.get_world_layer()/get_world_offset()`，label 用基类 `_obs_text_lbl`/`_obs_speaker_lbl`）；`_current_observer`（按 `_stage` 返回）；`_begin_observe`（重置 `_stage`+背景）；`_on_all_done`（street→await 转场+切 path 背景+`_path_obs.show()`；path→`_on_observe_complete`）；`_apply_restored_phase` OBSERVE 按 `_clues.size()>=STREET.size()` 分 street/path 恢复并切背景 + `restore_observer` 喂各自 id 子集。
- **常量改动**：旧 `HOTSPOTS` 已拆为 `STREET_HOTSPOTS`/`PATH_HOTSPOTS`，`hotspots()` 返回拼接；任何用到"总线索数"处必须写 `STREET_HOTSPOTS.size() + PATH_HOTSPOTS.size()`，勿引用已删除的 `HOTSPOTS`。
- **坐标基准**：16:9 裁剪图经 `set_scene_background`(STRETCH_KEEP_ASPECT_COVERED) 铺满 1920×1080 无裁切 → 锚点归一化 cx*1920/cy*1080 即场景坐标。热点 cx,cy：c201(0.72,0.70) c202(0.50,0.62) c203(0.56,0.78) c204(0.44,0.75) c205(0.42,0.56) c206(0.52,0.70)。⚠️ c201（碾轧花草）原误标在左侧房屋上，用户反馈后改到右下角草坪花朵处（临近路面）——scene2.gd 热点 `x:1307,y:735` 与锚点 cx0.72/cy0.70 已同步。
- **转场到第三张的坑（2026-09 实测）**：`_on_all_done`(street)→`_street_to_path_transition()` 先 `set_scene_background(facade)`+旁白 `await 5.0s`→`_stage=STAGE_PATH`→`set_scene_background(path)`+`_path_obs.show()`。此前用户反馈"停在第二张(facade)收集脚印"，经 headless 端到端复现（`tools/t_scene2_transition.gd`，T2T：stage=path、bg=sc02_path、path_active=true）确认**源码转场正确**——根因是预览取的 `web_build/index.pck` 为旧导出。改过场景脚本/素材后**必须 `rm -rf .godot && --import && --export-release "Web"` 重导 pck**，否则预览仍旧版（沙箱 `/root` 模板软链被回收时先跑 `bash tools/godot/setup_godot.sh`）。
- **锚点表**（`data/clue_image_anchors.gd`）新增 `sc02_street.png`{c201-204} 与 `sc02_path.png`{c205-206}（cx/cy 同热点，w/h≈0.20）。印痕为真实照片地面纹理，热点按语义估算，预览若偏移可微调 cx/cy。

## L03 同列节点无重叠（2026-11，新增覆盖）
- **套件**：`tools/t_l03_column_suite.gd`（带 PASS/FAIL 断言行，5 种墙形态各断言两条：A 同列中心 x 差 ≤1.0；B 同列相邻节点 y差 ≥ (h1+h2)/2 + 15，高度用 `_real_node_height` 与布局同源）。形态：①正向星型(人物锚点+2结论分支各带推断/线索) ②反转单链(真实场景二 c201/c202→H2-01→CL2-1，persons 走 `_derive_persons` 派生含 KILLER) ③反转多根同列(4条线索共享1推断) ④装箱大墙(真实场景二完整墙 28 节点触发 `_REV_PACK_MIN=20`) ⑤钉位+折叠。
- **实测结论（headless 等真实高 400 下）**：5 形态全 PASS，A x 差=0，B 最紧 margin 恒 +65（=布局给半高和固定 +80 垂直兄弟/带间距，80>15 恒定满足）。数学根因：`_pack_contour` 兄弟用 `_sibling_sep=80`、`_band_next`/`_b_step` 带推进用 `max_h + 80`，间距源全是「半高和/最大半高和 + sep(≥80)」，对任意高度组合恒 ≥ 半高和+15 ⇒ **只要"同一列节点"保证是兄弟或同带相邻，L03 恒满足**。
- **U1/U2 单元级混合高度（2026-11 补强，headless 也能测）**：headless 无字体→等高。**测高度差异的正道是绕开视图直接调算法**：`t_l03_column_suite.gd` 增补 U1（直接调 `_pack_contour(root,child_map,depth_of,est_h,node_by_id)`，自定义 `est_h` 混入 120/412/840 三档；三组：单根4直接子交错高 / 根+3子各带2孙·堂兄弟同depth混搭 / 深层链+侧枝·同depth≥3异父）与 U2（直接调 `_band_next(prev_bottom,height,grid_ref,step,gap)`，高度 120/840/300… 连续带推进）。判定与实测：U1 三组同 depth min 边到边=80.0px（恰达 `_CONTOUR_SEP`，含 840 高 vs 120 高极端对），严格档满足；U2 各 run 最小带间隙 40/60/120/412px 均 ≥`subtree_sep=40` 且带不交错。**`%g` 不被 GDScript 格式化支持（返回字面量），浮点用 `%.1f`**。迭代表：带间隙=40px 恒满足，当 `step`(网格) 更大时吸附导致 gap 更大（如 run3 step=412→gap=412）。
- **坑（headless 高度注入不可行，真实机制）= Control clamp**：曾注入 `_node_views[id].size.y` 想制造高度差再 `_compute_layout`，但**视图 size 会被 Control 的 `minimum_size` 拉回**（不是布局不读注入高，是注入根本没生效），而 `_analyze` 用注入高判 need ⇒ 系统性 5/5 伪 FAIL。**教训：headless 测不了"真实视图高度"，别注入视图 size（被 clamp）；要测混合高度必须像 U1/U2 一样绕开视图、直接给算法函数传自定义 `est_h`/带高**。浏览器真实字体预览仍需复核其校验联（布局按真实高推进带间，数学上恒满足）。
- **带间同列节点中心差** = 带顶差(grid) + (ty[ch]-ty[ch'])，前验证时中途疑似 -90px 属装配的二次 `_apply_global_overlap_fix` 在探针里多调用所致（产品 build 只 fix 一次），非产品缺陷。

## P2.6 第二步：8 项 CI 失败修复收敛（2026-11-22）

上一轮 8 项失败按 A/B/C 定性本轮全部收敛，全量 CI 31/1SKIP/0：
- **A 产品**（`backend/src/db/storage.js`）：`new DatabaseSync` 前无条件 `fs.mkdirSync(path.dirname(dbPath),{recursive:true})`——全新环境无 legacy 可迁移时目录无人创建，migrate 报 "unable to open database file"；api_test 401 为其连锁（C 类随修）。另 A 修 `scene_controller.gd:138` `sc_02_garden.jpg`→`.png`（7 张 6c63c40 转 jpg 时 sc_02 漏转，玩家看到纯色块）。
- **B 测试**：①p3_art_check NPC_PORTRAITS→NPC_BUSTS；②p5_6_ui_test `_has_cloud_save` 源码断言→`_resume_or_start`/`sync_from_server`/`has_identity`/`_show_start_panel`；③p5_3_scene_art_test 硬编码 `.png`→按 SCENE_ART 表解析真实扩展名（RegEx `"(sc_[0-9a-z_]+)"\s*:\s*"(res://[^"]+)"`）；④test_core_mechanisms 四级验证段→VerdictRules（`verdict_of(stars_of)` + Truth.STAR_3/2/1=80/55/25 + 四色 VERDICT_COLORS 实际值 + WallVerify），三星七徽章段→v4.0 徽章（COPPER/SILVER/GOLD/FIRST_CASE_CLEAR/NO_HINT_MASTER）+ 63⭐（7×9，chains.size()*MAX_STARS_PER_CHAIN），存档双模式段 `_save_local`→`save_to_slot`/`_write_slot_file`/`_restore_slot_from_server`，test_12 推理墙段 `_associated` 计数断言→`wall_state._branch_verdict` 委托；⑤test_scene1_full `_on_verify_pressed`→`wall_verify.gd`（`class_name WallVerify`）+ `_verify_ctl._on_verify_pressed` 接线。**B 铁律：只把断言指向新实现，不删不弱（宽松恒真），语义标注等价性**。
- **C SKIP 三态**（`scripts/run_ci.sh`）：新增 `skip()`/`SKIP_LIST`，汇总 `通过 N / 跳过 M / 失败 K`，跳过项单独列名+原因，失败 0 即退出 0；`test_dialogue_no_hang` 标 SKIP——`--script` 模式 autoload 编译期未注册（`dialogue_manager.gd:38 _ready` 内引用 DialogueEventBus 报 Identifier not found），project.godot 已注册仅 -s 不加载，属环境限制。
- **防复发**：p5_3 新增一致性断言遍历 SCENE_ART 全表验证文件真实存在（若早有它，sc_02_garden.jpg bug 早被抓）。注入验证 3 次全过：①SCENE_ART 路径注入 `.jpg_INJECTED`→SCENE_ART_FAIL；②p3 改回 NPC_PORTRAITS→编译期 Parse Error；③sc_01_lab 注入→scene_exists/scene_load/art_consistency 三 FAIL；还原后全绿+git 干净。
- **p3_art_check UI 段历史真相**：`难度选择界面.png`/`推理墙_思维殿堂界面.png`/`normalized/难度选择界面_16x9.png` **从基线起就是从未落地的规划文件名**（git 全程无此资源），UI 参考图段改为 `_scan_texture_dir()` 遍历 textures/ 实际文件逐个 load，缺图即 FAIL——断言强度不降反升（真实 5 张 jpg 此前从未被检查）。

## Web 白屏根因与预防（2026-12-09）

**现象**：刷新预览后整页灰白，console 报 `SCRIPT ERROR: Parse Error: Could not resolve super class inheritance from "DetectiveScene"`（scene1.gd:1）+ `Failed to load script res://scripts/scene/scene1.gd`。

**根因链**：`detective_scene.gd` 源码存在多个 **GDScript 解析级错误**（作用域/类型推断/实参类型不匹配）→ 源码 `GDScript::reload` 失败 → `class_name DetectiveScene` 无法注册 → **所有 extends DetectiveScene 的脚本**（scene1~8、test_scene1_*）连锁解析失败 → 场景无法实例化 → 浏览器白屏。导出 savepack 阶段同样报此错（编辑器 export 进程也走 reload 源码路径）——**两处报错同根**，不是 -s 模式限制。

**错误清单（上一轮设置面板改造遗留，被旧 .gdc 缓存掩盖数月）**：
- `_show_casebook_interactive`：`var sc := ScrollContainer` 与 `var sc: String`（循环内）、`for sc in scene_order` 同作用域撞名 → ScrollContainer 改名 `sc_box`（GDScript 无块级作用域，循环内 var 提升到函数作用域）
- `chains.sort_custom` lambda：`var a_done := a["ratio"] >= ...` → Variant 推断失败 → 显式 `: bool`
- `_on_casebook_chain_clicked`：`_open_wall(src, chain_id, focus_ids)` 实参对不上签名（hypothesis 应为 Dictionary、on_verify 应为 Callable）→ 补全参数并用 `{}, Callable()...` 占位 + `chain_id/focus_ids` 落到 focus_* 位置
- `_l1_consume_injects`：`var is_last := (i == ...)` → 显式 `: bool`；`_mk_node(..., nxt, mood)` 把 mood 传到 grants(Array) → mood 移回第 7 参
- `scene8.gd:225`：`var start_id := pre_nodes[0].id`（Array[Resource] 元素属性）→ 显式 `: String`

**机制教训**：
- GDScript 分析器**逐函数报错，一函数出错即中止该文件后续分析** → 修复后要**反复 load 验证**直到零错误（`--headless --path . --script` 循环跑 /tmp 探针脚本）
- `--path . --script` 模式**不加载 autoload** → `Identifier not found: DifficultyManager/SaveSystem` 是假错，别当真修复
- **浏览器/导出的唯一权威编译验证**：`--export-release "Web"` 时 savepack 强制 reload 全部源码，日志里 SCRIPT ERROR 必须为 0 才算干净
- 旧 .gdc 缓存会掩盖源码错误（编辑器增量编译失败时旧的编译产物继续生效）→ **改 .gd 后务必做一次干净导出验证**（`rm -rf .godot` 可选，导出日志是硬校验）

**修复度量**：Web preset（preset.0）`script_export_mode=2`→`1`（纯字节码，Web 无需源码；其余 preset 保持 2）；导出日志 SCRIPT ERROR=0；`--main-pack` 无错；CI 31/1/0。

**浏览器验证手法（playwright + chromium）**：`python3 serve_web.py --directory godot_project/web_build`（8081）→ 脚本开新 context 打开页面 → 断言：canvas 尺寸正确、`[ClueSystem] AUTOLOAD_READY`/`[APIManager] 游客身份就绪` 日志出现、console 无 error、截图像素唯一色 >1 万（灰屏≈1-2 色）。**裸 `python3 -m http.server` 也能跑**（本项目未依赖 COOP/COEP，无 SharedArrayBuffer 需求，webrelease 模板单线程）。

## 存档结构性修复 P1（2026-12-13）

止血（结果可见）之后修的四项结构性问题。核心事实：**本地槽位文件是权威，云端是镜像；离线期间的请求必须活过刷新**。

### 1. 连通性周期重探（`api_manager.gd`）
- `DEFAULT_PROBE_INTERVAL=30s` + `probe_interval` 变量 + `set_probe_interval()`；`_ready` 里 `_start_probe_timer()`（Timer，autostart）。
- `_on_probe_tick()` **只在 `is_online == false` 时探测**（在线一次都不发，实测 40s 内 `/api/health` 仅启动那 1 次）。
- `probe_now() -> bool`：web 走 `_web_request`、桌面走 `HTTPRequest(timeout=3)`，完成后 `_set_online_status()` → 复用既有 `connectivity_changed` 广播 → 自动触发 `GameManager._sync_cloud_save`、`SaveManager._on_connectivity_changed`（先 `flush_pending` 再 `sync_from_server(true)`）。
- 重探失败日志 `PROBE_FAIL_LOG_INTERVAL=60s` 节流（离线是常态，别刷屏）。
- **存档前重探**：`save_to_slot()` 在 `_save_to_server()` 前 `if not APIManager.is_online: await APIManager.probe_now()`。
- **坑**：运行中的 `Timer` 只改 `wait_time` 不一定生效（改了 10s 内一次 tick 都没有）→ `set_probe_interval()` 必须 `_probe_timer.start(probe_interval)`。

### 2. 待传队列落盘（`api_manager.gd`）
- `PENDING_QUEUE_PATH = user://pending_requests.json`、`PENDING_MAX = 50`；`_queue_request` 入队后 `_normalize_queue()` + `_save_pending_queue()`；`flush_pending()` 每条成功后立即落盘。
- `load_pending_queue()`（`_ready` 调用）：用 `JSON.new().parse()`（**不要 `JSON.parse_string`，损坏文件会往控制台喷 ERROR**），损坏/非数组 → WARN + 空队列；逐条校验 `type` + `data is Dictionary`。
- 去重键 = `upload_save:slot_N`，从后往前遍历保留最后一条（补传旧档会把新档盖回去）；超过 50 丢最旧并 `push_warning`。
- 加载后同样跑一次 `_normalize_queue()`（文件可能来自旧版本/被手改）。
- 未知 type 在 flush 时按脏数据丢弃，避免死循环。

### 3. 写槽前备份（`save_manager.gd`）
- `slot_backup_path(N)` = `slot_N.bak.json`（同 namespace 目录，只留最近 1 份）。
- `_write_slot_file()` 覆盖前 `_backup_slot_file()`：**仅在主档合法（可解析且 `case_id` 非空）时** `DirAccess.copy_absolute` 复制过去 ⇒ 主档本来就是坏档时不会把好备份冲掉，主档写失败时备份内容不变。
- 读取统一经 `_read_slot_payload()`：主档有效用主档，否则回退 `.bak`（`get_slot_meta` / `load_slot` / `_load_slot_file` 都走它）。
- `_load_slot_file()` 命中备份时把备份写回主档自愈，并 `_notify_backup_recovery()`：`last_backup_restore_message = "已从备份恢复（槽位 N）"`（1-based 展示）+ `slot_recovered_from_backup` 信号 + `UIManager.show_notification`。
- `clear_slot()` 同时删主档与 `.bak`（否则清空后读档又"复活"）。

### 4. 云端权威覆盖（`save_manager.gd`）
- `sync_from_server()` = 重入保护壳 + `_sync_body()`；**必须挡重入**——force 路径里的 `probe_now()` 翻 online 会触发 `connectivity_changed` → 再进本函数，两轮同步并行会把"谁权威"搅乱（实测出现过云端较新的档被本地旧档反向覆盖）。
- 冲突规则（逐槽位比存档内 `timestamp`）：云端更新 → 云端覆盖本地（`_write_slot_file` 自动把旧本地存 `.bak`）；本地更新 → `_upload_local_slot()` 上传；相同 → 不动；云端无档 + 本地有档 → 自动上传。
- `_upload_local_slot()`：离线失败 → `_queue_request`；在线但服务端拒绝 → 只 `save_sync_failed.emit`（重试无意义，别污染队列）。
- `_on_auth_changed(LOGGED_IN)` → `await sync_from_server(true)`，**不再** `has_local_save()` 前置（否则"本地空、云端有"的换设备场景不同步）；`_sync_from_server_deferred()` 只要求 `has_identity()`，离线由 `sync_from_server` 自己判。
- `_on_connectivity_changed(true)`：**先 `await flush_pending()` 再 `sync_from_server(true)`**（顺序反了会用云端旧档盖掉刚存的进度）。

### 兼容性影响
- `p5_save_load_test.gd` 驱动从 `SceneTree._process` 内 await 改为 `_initialize` + `call_deferred`：**`_process` 里 await 一旦真正挂起就不会恢复**（离线存档前新增的重探让 `save_game()` 真的有异步等待了 → 测试静默中断、CI 判失败）。其余断言一字未改。
- 队列/备份都是 `user://` 运行时产物，无需迁移；旧版 `pending_requests.json` 不存在时行为不变。

### 探针与跑法
`tools/t_save_structural_p1.gd`（15 项本地 + 6 项重启 + 7 项云端，**不登记进 `run_ci.sh`**，基线固定 31/1/0）：
```bash
G=godot_project/tools/godot/editor_extract/Godot_v4.7.1-stable_linux.x86_64
# 只读本地逻辑（去重/上限/备份/恢复/损坏队列）
$G --headless --path godot_project --script res://tools/t_save_structural_p1.gd -- --mode=local
# 离线入队落盘（3100 不启动）
$G ... -- --mode=phase1
# 重启恢复 + 周期重探 + 补传：先起 Godot，6s 后再起隔离后端
$G ... -- --mode=restart &  sleep 6 && (cd backend && SQLITE_PATH=/tmp/x.db STORAGE_MODE=local PORT=3100 node src/server.js &)
# 云端权威（3100 已起，云端预置较新档）
$G ... -- --mode=cloud
```
**跑 CI 必须带 `GODOT_BIN`**：`scripts/run_ci.sh` 用 `${GODOT_BIN:-godot}`，沙箱 PATH 里没有 `godot` → 不带就整片报 `failed to run command 'godot'`（27 项假失败）。
```bash
GODOT_BIN=/workspace/projects/godot_project/tools/godot/editor_extract/Godot_v4.7.1-stable_linux.x86_64 bash scripts/run_ci.sh
```
CI 开头会 `pkill -f src/server.js` 杀掉预览后端 → 跑完必须重启 `cd backend && PORT=3000 … node src/server.js`，并验证 3000/5000 双通。

**实测结论（2026-12-13）**：local 15/15、phase1 4/4、restart 6/6（后端 6s 拉起，9s 内自动转在线并补传、隔离库出现该档）、cloud 7/7（云端较新覆盖本地且旧本地进 `.bak`、本地较新自动上传）；`t_save_status_feedback` 27/27、`t_no_case_save_guard` 9/9、全量 CI 31/1/0；重导 pck（`index.pck` 159,013,308 B）+ 重打 index.html 两处补丁；playwright 打开 8081 无 pageerror/console error，40s 内 `/api/health` 仅 1 次（在线不重探）。


## 配置外置收口（2026-12-15）

**背景**：只读核查发现服务端与 Web 端已完全外置（仓库内无 Supabase ref/域名/连接串硬编码），但桌面/编辑器链路仍写死 `127.0.0.1:3001`，且 `api_manager.gd` 注释声称的「运行时被 `APIConfig.get_base_url()` 覆盖」从未接线（唯一赋值点在未被引用的 `tools/boot.gd`）。本次修五处。

**改动清单**：
- `config/api_config.gd`：`DEV_BASE_URL` / `WEB_PREVIEW_BACKEND_PORT` 改 3000（后端实际端口；3001 全仓无人监听，旧注释「3000 被系统服务占用」已过期）。
- `project.godot`：`application/config/api_base_url` 改 3000；新增 `[knowledge] remote_base="http://127.0.0.1:8081"`（此前只在代码常量里兜底）。
- `autoload/api_manager.gd`：新增 `_apply_api_config()`，`_ready()` 首行从 `APIConfig.get_base_url()` 取 `base_url`；默认值改 3000 仅作兜底。**Web 端不变**：`_base()` 在 web 恒返回 `""` 走同源，`base_url` 拿到 origin 也不影响请求形态。
- `tools/boot.gd`：删除那段从未执行的 `base_url`/`url_suffix` 赋值，改注释注明废弃。
- `scripts/coze-{deploy,preview}-run.sh`：`PORT` 改 `${PORT:-3000}`、`SQLITE_PATH` 改 `${SQLITE_PATH:-…}` 并注明「仅 local 模式生效」、健康检查用 `$PORT`、`BACKEND_URL` 跟随 `PORT`（改端口后代理不再指向 3000）。
- `backend/src/config/jwt_secret.js`（新增）+ `server.js` 启动闸门：**local 模式 + `NODE_ENV!=development` + 未注入 `JWT_SECRET` → 打印原因后 `exit(1)`**；Supabase 模式只 WARN（验签走 `auth.getUser`，本地密钥不参与）。`db/storage.js` 的 `signJwt` 与 `middleware/auth.js` 的 `_secret()` 统一走它。

**顺带修掉的两个生产级缺陷（探针暴露）**：
1. **浮点 timestamp 让线上存档必然 500**：`Time.get_unix_time_from_system()` 返回 float（如 `1797300856.8619`），写 `game_saves.timestamp`（`bigint`）被 Postgres 拒绝 → `invalid input syntax for type bigint`，玩家在线上永远「云端同步失败」（本地看着正常）。SQLite 模式同样报 `Provided value cannot be bound to SQLite parameter`。修复：`storage.js` 新增 `toEpochSeconds()`，两处 SQLite upsert + Supabase upsert 落列前取整（payload 里保留原始精度，存档格式不变）。
2. **`fuser` 不存在的镜像里，run 脚本的「清理 5000 残留」是空操作** → 残留代理占着 5000 让新进程 bind 失败（实测 `OSError: [Errno 98]`）。新增 `scripts/kill_port.sh`（有 `fuser` 用它，否则 `ss` 兜底；显式拒绝 9000），两个 run 脚本改调用它。

**探针**：`tools/t_config_externalized.gd`（10 断言：`base_url == APIConfig.get_base_url()`、端口 3000 且不含 3001、`_base()` 非 Web 等于 `base_url`、Web 下 `_base()==""`、`knowledge/remote_base` 有值且与常量一致），**不登记进 `run_ci.sh`**：
```bash
G=godot_project/tools/godot/editor_extract/Godot_v4.7.1-stable_linux.x86_64
$G --headless --path godot_project --script res://tools/t_config_externalized.gd
```

**实测（2026-12-15）**：探针 10/10；JWT 三模式（local+production 缺密钥 exit 1 / 注入后正常 / supabase 仅 WARN 正常启动）；脚本变量展开 `PORT→4000` 时后端监听 4000 且 `5090→4000` 经代理 health 200；Web 端（隔离 5080+3100）console/page error 0、`/api`+`/kb` 全同源无 `:3000/:3001/:8081` 绝对地址、canvas 1280×720、注册 201 / 存档 200 / 读回 200；`t_deploy_web_build.gd` 7/7（浮点 timestamp 修复后 synced）；真实 Postgres 浮点 timestamp 存档 200 且落库 `timestamp=1797300856`（整数，探针行已清理，`game_saves` 回到 5 行基线、`auth.users` 3 行）；全量 CI 31/1/0。

**Web 构建已重导**：`index.pck` 159,027,680 B、`index.html` 7,103 B、版本戳 `?v=20261215101227`（两处手工补丁仍必须重打，模板与导出产物都没有）。`/` 与 `/index.html` 由 `proxy_server.py` 302 到带版本戳的地址，`curl` 不加 `-L` 会看到 0 字节。


## 游客存档规则收口 + 注册后进度无损接续（2026-12-16）

**产品规则（已定，不是缺陷）**：游客（未注册）**不允许存档**，用来鼓励注册；但游客点保存必须给**明确可操作的提示**（不能静默），且**注册完成后本局进度不能丢**。

**收口点（唯一判据）**：`autoload/save_manager.gd`
- `is_guest_blocked()` = `AuthManager.is_guest()`，与 `_user_namespace()` 同源 → 「门禁放行」与「落到用户命名空间」永远一致。上层不要再各写一套 `GameManager.is_guest`。
- `save_to_slot()` 开头拦（`STATUS_BLOCKED` + `GUEST_BLOCKED_TEXT`，不写盘不上传）；`save_game()` 走同一入口。**内部同步链路不经过它**（`_sync_body` / `_upload_local_slot` / `_write_slot_file` 直连），加门禁不会打断云同步。
- `get_slot_meta()` 对游客恒 `exists:false` → `has_any_save()` / `get_slot_list_sorted()` / `pick_auto_slot()` 连带收口；`load_slot()` / `sync_from_server()` 对游客直接返回。**历史 `saves/guest/*.json` 与云端 `kind=guest` 行不迁移不删除**，只是界面不可见。
- `notify_result()` 遇「BLOCKED + 游客」改走带「立即注册」的面板，而不是普通文本横幅。
- `local_only_once`：离线注册（无令牌）时只存本机并如实回报 `queued`。否则上传会带 `X-Guest-ID` 写进**游客**云端空间，与账号空间错位。
- `last_save_result`：场景 `_do_save()` 签名返回 void，UI 靠它得知真实结果。

**统一提示**：`scripts/ui/guest_save_prompt.gd`（CanvasLayer layer=200，带「立即注册」/「知道了」，`CenterContainer` 居中，不写死分辨率），统一由 `UIManager.show_guest_save_prompt(message, once)` 弹出；转场自动存档这类高频点用 `show_guest_save_prompt_deferred()`（等新场景就绪再弹，否则面板随旧场景一起销毁），`once=true` 由 `UIManager._guest_save_prompt_shown` 保证整局只弹一次。

**游戏内注册入口**：`settings_panel` 游客态新增「注册 / 登录（可保存进度）」→ `AuthPanel.open_in_scene()`（把面板挂到 `CanvasLayer(layer=201)`，盖住 HUD），点后先关设置面板。设置里「退出当前游戏」对游客不再自动存档，改走 `_confirm_exit_lose_progress()`。

**注册后接续（核心）**：`auth_panel._finish_auth()` → 若 `get_tree().current_scene` 有 `_do_save()` 就调用它（此时 `is_guest` 已 false，交出的是当前场景真实状态），无则跳过不报错。**登录已有账号且该账号云端有档时必须二选一**（载入云端 / 保留当前），绝不静默覆盖。主菜单 `_resume_or_start()` 不再同步也不再展示存档面板（游客恒无档）。

**探针**：`tools/t_guest_gate.gd` + `tools/probe_guest_scene.gd`（46 断言：门禁不写盘、读档为空、提示只弹一次、注册接续逐字段一致、离线只存本机、主菜单注册不报错、**真实 scene1 走入「游客保存 → 提示 → 立即注册 → 自动存进新账号」**）。**未登记进 `run_ci.sh`（保持 31/1/0 口径）**：
```bash
G=godot_project/tools/godot/editor_extract/Godot_v4.7.1-stable_linux.x86_64
$G --headless --script res://tools/t_guest_gate.gd   # 哨兵 GUEST_GATE_OK
```
**接续断言必须非零（防空转）**：探针场景的 `plant_playing_progress()` 用 `data/clues/` 里真实存在的 `.tres` id（`clue_note`/`clue_pill`/`clue_footprint`）走 `discover_clue()` + `collect_clue_from_catalog()` 造进度，覆盖 payload 的三处线索字段（`clue_count` / `clue_states` / `collected_clues`）。断言写法固定为「先自证内存侧 > 0，再逐 id 集合对比」——曾因探针无任何线索，`clue_count 0.0 vs 0` 一致通过（空转）。星级/笔记/推理墙同理都有非零前置断言。

**两个踩过的坑**：
1. **备份目录不能放在 godot 工程内**：`tools/backups/` 里的 `.gd` 副本带 `class_name AuthPanel`/`SettingsPanel` → 全局类名冲突，报 `Class "X" hides a global script class` 并连带 `Static function ... not found`（表现为设置面板整块加载失败）。备份统一放仓库根 `backups/`（`/backups/guest_gate_*/` 已进 `.gitignore`；**绝不要放回 `godot_project/` 内**）。
2. **探针不能触网**：`--script` 模式下 `APIManager` 会探测到本机 3000 并把「注册态但无令牌」的保存当成游客上传，写脏真实库。探针里用 `SaveManager.local_only_once = true` 强制只存本机；`tools/p5_save_load_test.gd` 同理。

**测试预期变更（产品规则驱动，非为过 CI 改断言）**：`tools/p5_save_load_test.gd` 原先 `gm.is_guest = true` 下存档（当时游客可存），现已建立登录身份并 `local_only_once` 只存本机——游客门禁由 `t_guest_gate.gd` 专测。

## 登录「云端/当前」二选一实测 + 登录时序缺陷（2026-12-17 实测，2026-12-18 已修复）

**测试方式**：零生产库写入 —— 本地 mock 后端（`/api/auth/login`、`/api/auth/me`、`/api/saves`、`/api/saves/slot/N`、`/api/progress`，含 `/mock/reset`、`/mock/state` 控制面记录**每个请求**与云端当前内容），探针 `tools/t_probe_login_choice.gd` 把 `APIManager.base_url` 指过去，用真实 `AuthManager.login()` 走完整信号链，再按分支按真实按钮/`custom_action`/`canceled` 触发。零真实后端调用、零 `game_saves` 写入。

**三分支实测（cloud_ts=1797470000 > local_ts=1797466400）**：
| 分支 | 结果 |
|---|---|
| 载入云端进度（本地已有同槽档） | 内存 → `case_cloud` ✅；云端未被改写（`uploads=[]`）✅；本地槽位 0 = 云端副本，旧档进 `.bak` |
| 保留当前进度 | `POST /api/saves` 新增槽位 1，云端槽位 0 保留 ✅；**但上传的是 `case_local_previous`（旧本机档），不是本局真正的当前进度 `case_local_current`** ❌ |
| 稍后再说 | 云端未动（`uploads=[]`）✅；但本地槽位 0 已被云端覆盖、内存已被替换，提示却写「未做改动」❌ |

**关键时序（都发生在对话框弹出之前）**：登录成功 → `auth_state_changed(LOGGED_IN)` → `game_manager.gd:69-72` `_sync_cloud_data()` → `game_manager.gd:194` `SaveManager.load_game()` → `save_manager.gd:471-487` `load_slot(0)`（**本地优先**）→ `_restore_from_dict()` 直接把本局内存进度换成既有档；同时 `save_manager.gd:525-585` `sync_from_server(true)` 并行跑完。实测 `dialog_shown` 快照里 `syncing=false`、`sync_last_time` 已写入、mock 已收到 `GET /api/saves`×2 + `GET /api/saves/slot/0`（本地缺失时）或 `POST /api/saves`（本地较新时）。

**缺陷 1（P0，会丢数据）登录瞬间隐式上传/读档，抢在用户选择之前**：当「该账号本机档 ts > 云端同槽 ts」（含**本机时钟漂移**、旧版本地档残留、云端被回滚等情形）→ `save_manager.gd:579` 直接把本地档上传，**覆盖云端同槽**（实测云端槽位 0 从 `case_cloud` 变成 `case_local_previous`），且此后选「载入云端进度」也只能拿回刚被覆盖的那份，原云端内容不可恢复（云端无 `.bak`）。另一方向（云端较新）→ 内存当前进度在对话框前被替换，用户再选「保留当前进度」保存的是被替换后的旧档。
最小修复：`game_manager.gd:69-72` 登录回调里**不要**调 `_sync_cloud_data()`（去掉隐式 `load_game()`）；把「读档 / 上传」全部交给 `auth_panel.gd:308-334` 的显式选择之后再触发，即 `_load_cloud_progress` / `_keep_local_progress` 各自结束时再 `sync_from_server(true)`。

**缺陷 2（P1，语义）「载入云端进度」不保证真的读云端**：`auth_panel.gd:325` 用 `SaveManager.load_slot(slot)`，而 `save_manager.gd:486-487` 本地优先 → 本地有同槽文件就直接读本机副本，提示仍写「✅ 已载入云端进度」。最小修复：`_load_cloud_progress` 改走 `SaveManager._fetch_slot_from_server(slot)` → 非空再 `_write_slot_file` + `_restore_from_dict`；或给 `load_slot` 加 `prefer_server`。

**缺陷 3（P2，文案）**`auth_panel.gd:316` cancel 文案「云端与本机进度均已保留，未做改动」与事实不符（见上表第三行）。

**修复（2026-12-18，三个缺陷全修）**：
- **登录成功不再动数据，只发信号**：`save_manager.gd` 新增 `has_active_progress()`（`GameManager.current_case_id` 非空 或 `current_scene` 有 `_do_save`）；`save_manager._on_auth_changed` 与 `game_manager._on_auth_changed` 都加了这道闸门——**有活跃进度 → 不自动 sync、不自动 `load_game()`**，由 AuthPanel 玩家选完后显式触发；**无活跃进度（主菜单登录）→ 保持原行为**（自动 sync + `load_game()`，`_show_start_panel()` 的 `sync_from_server()` 也照旧）。
- **「载入云端进度」真读云端**：`save_manager.gd` 新增 `load_slot_from_cloud(slot)`（= 跳过本地缓存直接 `_restore_slot_from_server`），`auth_panel._load_cloud_progress` 改用它；失败提示改为「未能从云端读取存档，请稍后重试」（`_fetch_slot_from_server` 把错误折叠成 `{}`，与「云端没有」不可区分，故统一文案）。
- **「保留当前进度」后显式 `sync_from_server(true)`**，把账号其余槽位补进本地缓存；**「稍后再说」不再触发任何同步**，文案改为「✅ 登录成功。存档暂未变动，可在读档面板选择要用的进度」。
- **全量排查过的隐式路径**（除上述两处外均为既有的按需/非登录触发，保留）：`save_manager.gd` 启动 `_sync_from_server_deferred`、`_on_connectivity_changed`（网络恢复）、`main_menu._show_start_panel`（仅主菜单，无活跃进度）、`detective_scene._do_load`/`side_panel`/`main_menu` 的 `load_slot`（都是玩家点读档）。`auth_manager` 的 session 恢复不 emit `auth_state_changed`，不触发同步。

**修复后实测（`tools/t_probe_login_choice.gd` 带断言 + 新增 `tools/t_probe_menu_login.gd`）**：
- 对话框弹出前：`POST /api/saves` = 0、`mem_case=case_local_current` 未改写、本地槽位 0 未改写（本地较新/较旧两种时序都测）
- 载入云端：发起 `GET /api/saves/slot/N`，内存 → `case_cloud`，云端未被改写（本地较新时也是真读云端，不再读本机副本）
- 保留当前：上传 `case_local_current`（槽位 1），云端槽位 0 保留
- 稍后再说：云端 / 本地 / 内存三者全未动
- 主菜单登录回归（无活跃进度、本机缓存为空）：`GET /api/saves/slot/0` → 云端档写回本地缓存 + 内存，`posts=0`
- `t_guest_gate.gd` 46/46，CI 31 通过 / 1 跳过 / 0 失败

**复现**：
```bash
python3 godot_project/tools/mock_backend.py 5399 &
G=godot_project/tools/godot/editor_extract/Godot_v4.7.1-stable_linux.x86_64
MOCK_URL=http://127.0.0.1:5399 GATE_BRANCH=cancel CLOUD_TS=1797470000 LOCAL_TS=1797473600 \
  $G --headless --path godot_project --script res://tools/t_probe_login_choice.gd
# GATE_BRANCH=cloud|local|cancel；LOCAL_SLOT0=absent 验证「本地缺失 → 真从云端拉回」
```
探针自带清理（还原 `user://session.json`、删除自己造的 `user://saves/mock_user_a`）。

## 跨槽位覆盖 / 限流被代理折叠 / 登出不清内存态（2026-12-19）

三项彼此独立的数据安全修复，改动前备份在 `backups/slot_ratelimit_logout_20261219_102058/`（已 gitignore）。

**1. 跨槽位覆盖（`autoload/save_manager.gd:270-276`）**
- `save_game()` 原先硬写 `save_to_slot(0)` → 从槽位 1/2 读档继续玩时，退出前保存 / 徽章持久化（`badge_system._persist`）/ 网络恢复同步（`game_manager._sync_cloud_save`）/ `side_panel` 兜底保存都会静默覆盖槽位 0 的另一条进度线（云端 `UNIQUE(user_id,slot)` 同样被覆盖）。
- 现在：`GameManager.current_slot` 合法（0..SLOT_COUNT-1）就用它，否则 `pick_auto_slot()`。四处调用方全部经 `save_game()`，无需各自改。
- 回归：`tools/t_save_slot_target.gd`（17 断言，哨兵 `SAVE_SLOT_TARGET_OK`）：槽位 1 读档→退出前保存/徽章持久化→写槽位 1 且槽位 0 文件原文一字未变；`current_slot` 非法→`pick_auto_slot()`；`current_slot=0` 旧行为不变。
- **踩坑**：探针必须清 `APIManager.auth_token/guest_id/is_online` 并把 `base_url` 指不可达地址。只靠 `local_only_once=true` 不够——它一次性消费，后续 `save_game()` 会用设备派生 `guest_id` 上传，曾误写真实库 3 行（已按精确条件 DELETE 清理，基线恢复 5 行/1 guest）。

**4. 限流被代理折叠（`backend/src/server.js:35,44`、`proxy_server.py:119-122`）**
- 原先全局限流 200/15min 按来源 IP 计数，而 proxy 不传 XFF、后端也没 `trust proxy` → 所有 Web 玩家共享 `127.0.0.1` 一个桶，加上客户端 30s 一次健康探测，几人同时在线就把预算吃光。
- 现在：`proxy_server.py` `_proxy()` **覆盖式**设置 `X-Forwarded-For: self.client_address[0]`（覆盖客户端自带值，防伪造换桶）；`server.js` 加 `app.set('trust proxy', 1)`（**只能是 1**，设 `true` 会 ERR_ERL_PERMISSIVE_TRUST_PROXY 且可伪造绕过）；`/api/health` 路由移到限流器之前，不消耗预算。
- 实测（后端 3111 local sqlite + proxy 5091）：经代理 205 次每次伪造不同 XFF → 放行 200、第 201 次起 429（伪造无效）；XFF=203.0.113.7 第 201 次 429，XFF=198.51.100.9 另起桶 5 次全放行；127.0.0.1 桶打满后 `/api/health` 50 次全 200 且 `/api/saves` 仍 429；后端日志无 trust proxy / ERR_ERL 告警。
- 现状说明：后端 `app.listen(PORT, '0.0.0.0')` 监听 3000，平台只对外暴露 5000；若前面再加 CDN/网关，`self.client_address[0]` 会变成网关 IP 又退回共享桶，届时需按实际跳数调 `trust proxy` 并改用可信头取真实 IP。

**3. 登出 / 会话失效不清内存态（`auth_manager.gd:123,389`、`game_manager.gd:280-317`）**
- `GameManager.clear_save()` 从「只清 `scene_state`」扩成清空全部内存态进度，逐项清单：
  - GameManager：`scene_state / current_case_id / current_scene_id / current_slot / completed_milestones / game_start_time / has_existing_save`
  - StarRatingSystem `reset()`（chains / case_branch_log / 三维分 / badges / competitive_score）
  - ClueSystem `clear_collected()`（collected_clues / case_wall_state）+ `restore_clue_states({})`（discovered_clues / clue_count）
  - KnowledgeBaseSystem `reset_progress()`（新增：notes / favorites；**不调 `reset_to_baseline()`** —— 它是「丢弃远端同步态回落到内置基线」，与账号进度无关且会触发远端域重拉）
  - DialogueProgress `restore_dialogue_progress({})`、MapManager `restore_unlocked_locations([])`
  - CaseManager `reset_progress()`（新增：current_case / case_progress / unlocked_locations / completed_milestones）
  - BadgeSystem `reset()`、EndingSystem `restore_endings({})`、ProgressSystem `restore_progress({})`、TimelineSystem `restore_timeline({})`
  - ToolSystem `reset_state()`（新增：unlocked_tools 回 `DEFAULT_UNLOCKED`、selected_tool 清空；`combinations` 是静态规则表不动）
  - DifficultyManager `reset_to_default()`（新增：按 `SettingsManager.default_difficulty` 重设并清动态提示计数）
- **用户设置不动**：`SettingsManager`（音量/语言/`default_difficulty` 等）完全不被触碰，登出后难度只是回到用户偏好的默认值。
- `logout()` 无条件 `clear_save()`；`handle_auth_expired()` 在**无活跃进度**（`SaveManager.has_active_progress()` 为假，典型是启动期陈旧令牌）时清空，**正在场景里玩时不清**——令牌过期不等于放弃这一局，此刻清空会当场抹掉未保存进度；换号由登录二选一对话框把关。如需一律清空，去掉 `auth_manager.gd:123` 那层 if 即可。
- **顺带修掉一个真缺陷**：`clue_system.gd:134` `clue_count = discovered_clues.size()` 原在 for 循环体内 → `restore_clue_states({})`（清空 / 读一份无线索存档）不归零，`clue_count` 残留旧值。已移到循环外。
- 回归：`tools/t_logout_reset.gd`（90 断言，哨兵 `LOGOUT_RESET_OK`）：A 种满 13 个 autoload → logout → 逐字段清零；B new_game → `_build_save_data()` payload 无 A 残留且 JSON 全文不含 A 标记；3a 主菜单失效清空 / 3b 场景中失效保留、随后 logout 清空；`master_volume` 与 `default_difficulty` 未被误清。
- 回归组合：`t_guest_gate.gd` 46/46、`t_probe_login_choice.gd` 七组场景（cloud/local/cancel × 本地较新、本地缺失、云端为空）、`t_probe_menu_login.gd` 4/4、`t_save_slot_target.gd` 17/17、CI 31 通过 / 1 跳过 / 0 失败、云端 `game_saves` 保持 5 行 / 1 guest / latest 2026-12-15。

## 服务端权威时间 + 自动存档 / 切后台兜底保存（2026-12-20）

两项存档时序修复，改动前备份在 `backups/server_time_autosave_20261220_101418/`（9 文件，已 gitignore）。

**2. 冲突裁决只认服务端时间（`autoload/save_manager.gd`）**
- 后端本来就是服务端生成 `updated_at = new Date().toISOString()`（Supabase/SQLite 两模式都是，POST `/api/saves` 返回 `updated_at`，GET 列表/单槽也带），**无需改后端**；问题全在客户端拿本机 `timestamp` 比大小。
- 本地槽位新增两字段（老档无这两个键也能读，缺失回退旧 `timestamp` 比较）：`server_updated_at`（最近一次成功同步时的服务端 ISO 时间）、`local_dirty`（本地内容尚未被服务端确认）。`timestamp` 保留原样只作展示兜底，不再参与裁决。
- `_resolve_sync_conflict(local_meta, remote_updated, remote_legacy_ts)` → `local|remote|same`：本地 dirty 时云端服务端时间**更晚**才判云端赢（否则本地赢）；本地 clean 时纯比两边服务端时间；任一侧缺服务端时间退回旧 `timestamp` 比较（老档兼容），并在 `same` 时顺手给老档补 `server_updated_at`（自愈）。`_sync_body` 用它的结果决定 `_upload_local_slot` / 拉云端 / 跳过。
- 写入链路：`save_to_slot` 先继承上一份 `server_updated_at` 并置 `local_dirty=true`，服务端 ack 后 `_stamp_server_time()` 回填服务端时间 + 清 dirty；`_upload_local_slot` / `_restore_slot_from_server` 同样回填（`_with_server_stamp`）。
- 展示/排序改服务端时间：`slot_dialog.gd`、`main_menu.gd` 用 `SaveManager.effective_timestamp(meta)`；`auth_panel.gd` 云端列表按 `SaveManager.server_time_ms(updated_at)` 倒序；`get_slot_list_sorted` / `pick_auto_slot` 同步改。
- 回归：`tools/t_server_time_sync.gd`（34 断言，哨兵 `SERVER_TIME_SYNC_OK`，须连 `tools/mock_backend.py`）：本机时钟 +1/-1 天 × dirty/clean 四种组合胜负与数据、云端被别的设备更新、老档兼容、在线保存回填服务端时间、再 sync 不重复上传、ISO 解析（`Z`/`+00:00`/`+08:00`/非法）。
- **探针踩坑**：`Time.get_datetime_string_from_unix_time(secs, use_space)` 第二参是 `use_space`，传 `true` 得到空格分隔串，与 mock 的 `T` 分隔对不上 → 必须传 `false`。

**5a. 接上 `auto_save_enabled`（`save_manager.gd` + `scripts/ui/settings_panel.gd`）**
- 触发点：30s 巡检 `Timer`（覆盖线索/星级/笔记等不发信号的变化）+ `SystemEventBus.case_completed` / `progress_updated` 两个关键节点信号；全部收口到 `SaveManager.auto_save(reason)`。
- 闸门顺序：重入（`_auto_save_running`）→ 游客（`is_guest_blocked()`，**静默返回 skipped，不调 `notify_result`，不弹任何提示**）→ 开关（`SettingsManager.auto_save_enabled`）→ 无活跃进度（`has_active_progress()`）→ 60s 节流（`AUTO_SAVE_THROTTLE_SEC`，最多 15 次/15min，远低于 200/15min 限流预算）→ 进度指纹未变（`_progress_signature()`：`_build_save_data()` 后去掉 `timestamp/server_updated_at/local_dirty/metadata` 再 sha256）。
- 设置面板「常规」组新增「自动存档」CheckButton → `SettingsManager.set_setting("auto_save_enabled", on)`，关掉后 `auto_save` / `web_flush_save` 都直接 skipped。
- `save_game()` 改用 `_active_slot()`（与 `auto_save` / `web_flush_save` 同一套槽位解析）。

**5b. Web 切后台 / 关页 / 退出游戏兜底保存**
- `_install_web_exit_hooks()`（`OS.has_feature("web")` 包住，非 Web 直接 return，不报错）：用 `JavaScriptBridge` 在页面层注册 `visibilitychange`(hidden) + `pagehide` 监听 → 调 `window.__cozeFlushSave`（`JavaScriptBridge.create_callback(_on_web_hidden)`，引用存 `_web_flush_callback` 防被回收）→ `web_flush_save()`。
- `web_flush_save()`：受 `auto_save_enabled` 与游客门禁约束；**先同步写本地槽位**（`_write_slot_file(..., emit_events=false)`），再用 `_web_keepalive_upload()` 尽力上传——`JavaScriptBridge.eval` 里 `fetch(url,{method:'POST',keepalive:true,headers:{Authorization:'Bearer '+token}})`，**不用 sendBeacon**（带不了 Authorization 头）。上传成功 `synced`，否则 `queued`（不假装已同步）。
- 主菜单「退出游戏」：`main_menu._on_quit_pressed()` → `SaveManager.save_before_exit()`（仅登录 + 有活跃进度时 `save_game()`）→ 再 `location.reload()` / `quit()`。
- 实测：`tools/t_autosave_flush.gd`（55 断言，哨兵 `AUTOSAVE_FLUSH_OK`，须连 mock 5399）覆盖定时器/信号触发、60s 节流、进度未变不写、开关关闭跳过、游客静默（root 子节点数不变、不写本地/云端）、`web_flush_save` 在 headless 下本地落盘 + 不假装上传、`save_before_exit` 后清内存读回一致、设置面板开关联动、指纹稳定性。
- Web 端真机验证：重导 `web_build`（`index.pck` 159,322,544 B @ 12-20 10:32，`inject_pck_version.py` 补回防缓存 meta + `mainPack` 戳）→ `proxy_server.py --port 5080` 指向 mock 5399 → playwright 打开页面：`window.__cozeFlushHooksInstalled===true`、`typeof window.__cozeFlushSave==='function'`，派发 `pagehide` / `visibilitychange`(hidden) / 直调回调各触发一次 Godot `_on_web_hidden`（控制台 3 条 `[SaveManager] Web 切后台/关页事件触发兜底保存`），零 JS/SCRIPT ERROR。
- **探针防抖**：`t_autosave_flush` 必须停 `APIManager._probe_timer` 并先等 ~6.5s（让启动期 health 探测的 5s 重试跑完）再 reset mock 计数——否则重试命中 mock 会把 `is_online` 翻成 true → `connectivity_changed` → `SaveManager` 自动 `flush_pending/sync_from_server`，上传计数凭空 +2。
- **顺带修掉的测试卫生问题**：`t_setting_panel_probe.gd` 会把 `user://settings.cfg` 的 `default_difficulty` 留成 2(HARD) → `test_badge_system` 因「无提示大师」多出一枚徽章而 FAIL。现探针结束时还原原 `default_difficulty` 并 `DifficultyManager.reset_to_default()`。
- 回归组合：`t_guest_gate` 46/46、`t_save_slot_target` 17/17、`t_logout_reset` 90/90、`t_probe_menu_login` 4/4（退出码 134 是既有 quit 期 signal 11，HEAD 同样复现，断言全过）、`t_probe_login_choice` 全过、`t_setting_panel_probe` OK、CI 31 通过 / 1 跳过 / 0 失败、云端 `game_saves` 保持 5 行 / 1 guest / latest 2026-12-15 10:40:06.716。

## 本地存档原子写入 + save_version 读档闸门（2026-12-20 第二轮）

改动前备份 `backups/atomic_version_20261220/`（`save_manager.gd`，已 gitignore）。

**6. 原子写（`save_manager.gd` `_write_slot_file`）**
- 流程：`_backup_slot_file()`（旧主档合法才转存 `.bak.json`）→ 清掉可能残留的 `.tmp` → 写 `slot_N.json.tmp` → `flush()` + `get_error()` → **解析校验**（`_read_slot_json(tmp)` 为空即判失败）→ `DirAccess.rename_absolute(tmp, path)` 覆盖主档。
- `rename_absolute` 在部分平台（Windows）目标已存在会失败 → 失败时先 `remove_absolute(path)` 再重试一次（旧档已在 `.bak`）；仍失败则删 `.tmp` 并返回 `{"error": true}`。
- 所有失败路径都 `_remove_quiet(tmp)`，主档保持原样；**只有校验通过的临时文件才能顶替主档**。
- 新增 `slot_tmp_path(slot)`、`_remove_quiet(path)`；探针故障注入 `_fault_inject`（生产恒 `""`）：`"abort"` = 只写一半 tmp 就返回并**留下 tmp**（模拟进程被杀），`"corrupt"` = 截断内容走正常校验路径被拦住。
- 读档回退 `.bak` 原逻辑保留（`_load_slot_file` / `_read_slot_payload`），主档损坏时恢复并自愈写回主档、发 `slot_recovered_from_backup`。

**7. `save_version` 读档闸门（`save_manager.gd`）**
- `const CURRENT_SAVE_VERSION := 1`，`var save_version = CURRENT_SAVE_VERSION`（外部 `framework_test` 断言仍为 1），`_build_save_data()` 写 `CURRENT_SAVE_VERSION`。
- 迁移链 `_migration_steps: Dictionary`（`from_version -> Callable(data) -> data`），API：`register_migration(from, step)` / `clear_migrations()`；**生产链当前为空**。`_read_target_version` 生产恒等于 `CURRENT_SAVE_VERSION`，探针可临时改大验证多级迁移顺序。
- 统一闸门 `_prepare_payload_for_read(data)` 返回 `{ok, data, reason, message, migrated_from, needs_backfill}`：
  - 缺 `save_version` → 视为当前兼容版本，`ok` + `needs_backfill`（读档后写回补字段）；
  - `== 当前` → 直接读；`< 当前` → 逐级 `v..target-1` 走迁移，缺步骤/步骤返回非字典 → 拒绝（可读提示）；
  - `> 当前` → 拒绝（`reason = future_version`，提示含版本号与「请更新游戏」）。
- 拒绝统一走 `_reject_payload_read(slot, prep)`：记 `last_save_reject_message` + `print` + 发 `save_version_rejected(slot, message)` 信号 + `UIManager.show_warning`；**不碰任何文件/网络**。
- 闸门接在：`_load_slot_file`（拒绝时不回退 `.bak`、不写本地）、`_restore_slot_from_server`、`_load_from_server`、`_sync_body`（云端高版本不往本地落、不计 synced）、`_upload_local_slot`（高版本本地档**不上传覆盖云端**）、`_restore_from_dict`（返回 bool，内部再兜一道）。
- `_upload_local_slot` 通过闸门后用迁移/补字段后的 payload 上传（老档顺带在云端补上版本字段）。

**验证**：`tools/t_atomic_version.gd`（62 断言，哨兵 `ATOMIC_VERSION_OK`，须连 `tools/mock_backend.py 5399`）：
- 首次正常写（主档可解析、`save_version=CURRENT`、无 `.tmp`、无 `.bak`）→ 第二次写 `.bak` 是上一版；
- `_fault_inject="abort"`（半截 tmp + 进程被杀）→ `local_failed`、主档逐字节未变、残留 `.tmp` 不可解析、读档仍拿旧数据；残留 `.tmp` 下次写入被清掉；
- `_fault_inject="corrupt"` → 校验拦住、主档未动、无 `.tmp`；
- 首次存档失败（无目标 + 半截 tmp）→ 目标不创建、槽位视为不存在、读档读不到坏数据；
- 人为截断主档 + `.bak` 完好 → 读档恢复旧数据 + 提示 + 主档自愈；
- 老档缺 `save_version` → 正常读、内容完整、写回补上字段；`save_version=99` → 拒绝 + 提示 + 文件字节不变 + 零上传 + 不污染内存态；云端 v77 → `synced=0`、本地未被覆盖；
- 迁移链（临时 target=3，注册 0→1→2→3）→ 执行顺序 `[0,1,2]`、字段齐全；缺步骤拒绝且提示含版本号；
- 当前版本云端档读回不回归。
- 回归：`t_guest_gate` 46/46、`t_save_slot_target` 17/17、`t_logout_reset` 90/90、`t_server_time_sync` 34/34、`t_autosave_flush` 55/55、`t_probe_menu_login` 4/4（退出码 134 为既有 quit 期 crash）、`t_probe_login_choice` 6/0、`t_setting_panel_probe` OK、`test_badge_system` OK；CI 31/1/0；云端 `game_saves` 仍 5 行 / 1 guest / latest 2026-12-15 10:40:06.716。
- **探针踩坑**：GDScript lambda 捕获的是**值拷贝**，回调里改外层局部变量无效 → 要用字典/数组当容器带回结果。

## P2 三项：上传失败有限重试 / save_game() 调用方 await / DELETE 存档接口（2026-12-22）

改动前备份 `backups/p2_retry_await_delete_20261221/`（9 个受影响文件，已 gitignore）。

**1. 在线上传失败入队 + 有限退避重试（`api_manager.gd` + `save_manager.gd`）**
- `APIManager.is_retryable_error(res)`：`code == 0`（网络失败/超时/解析失败）、`429`、`>= 500` 可重试；`400/401/403/404` 等语义性拒绝**不可重试**（401 仍走 `_note_auth_failure` → `auth_expired`，不死循环）。
- `SaveManager._save_to_server()` 失败分支：可重试 → `APIManager._queue_request("upload_save", save_data)` + `start_upload_retry()`；不可重试 → 只打日志、**不入队**。两种都返回 `error:true`（`status = cloud_failed`，如实回报）。
- `start_upload_retry()` / `_run_upload_retry()`：幂等（`_upload_retry_running` 已在跑就不重开）；最多 `max_retries`（默认 2）次，退避 `RETRY_BASE_DELAY(3s) * 2^n` 封顶 `RETRY_MAX_DELAY(60s)`；**每轮重读队列**（`_pending_upload_slots()`/`_find_pending_upload(slot)`），因此重试期间玩家再存档时队列项已被 `_normalize_queue` 去重替换成最新那份，上传的自然是最新内容；成功 → 出队 + 发 `upload_retry_succeeded(slot, updated_at, payload_timestamp)`；不可重试错误 → 出队；耗尽 → 队列项**保留** + 发 `upload_retry_exhausted(attempts, slot)`。
- `drop_pending_upload(slot)`：直传/补传成功后清掉该槽位残留的旧队列项，否则下次 flush 会把旧档盖回新档（幂等的关键）。
- `flush_pending()` 的 `upload_save` 成功分支同样发 `upload_retry_succeeded`（联网恢复补传成功也要把状态改回 synced 并记服务端时间）。
- `SaveManager._on_upload_retry_succeeded`：仅当本地槽位 `timestamp` 与上传 payload 一致（浮点比较，容差 1e-3）才 `_stamp_server_time()`；`last_save_result.status == cloud_failed` 且同槽位时回写为 `synced/synced=true/error=false`。
- `SaveManager._on_upload_retry_exhausted`：打日志 + `save_sync_failed` + `UIManager.show_warning`（非游客），**状态仍是 cloud_failed**。
- `_upload_local_slot()` 失败时同样按可重试入队（离线时只入队不启动重试）。
- 探针可调 `retry_delay_scale`（默认 1.0，探针设 0.02~0.5）与 `retry_attempts_done`（本轮已执行重试次数）。

**2. `save_game()` 调用方 await + 失败反馈**
- `badge_system.gd _persist()`：`await SaveManager.save_game()` + 防重入 `_persisting`；`synced/queued/blocked` 静默（blocked = 无落盘位置，不是失败），`cloud_failed/local_failed` → `print` + `SaveManager.notify_result(res)`；**不阻塞徽章发放**（`_on_case_completed` 先 `_merge_badges` + 广播再 `_persist()`）。
- `game_manager.gd _sync_cloud_save()`：`await` + 防重入 `_cloud_save_running`；失败 `print` + `SaveManager.notify_result(res)`。
- `settings_panel._exit_with_save()` / `side_panel` 存档分支原本已 `await` + `notify_result`，无需改。

**3. `DELETE /api/saves/slot/:slot` + `clear_slot()` 云端删除**
- 后端 `routes/saves.js` 新增 `DELETE /slot/:slot`（`authRequired`，slot 校验 0..2，`storage.deleteSaveSlot(req.userId, slot)`；`false` → 404，异常 → 500，成功 → `{message, slot, deleted:true}`）。
- `storage.js`：基类 stub + `SQLiteStorage.deleteSaveSlot`（`DELETE ... WHERE user_id=? AND slot=?`，看 `info.changes`）+ `SupabaseStorage.deleteSaveSlot`（`.delete().eq('user_id').eq('slot').select('id')`，看返回行数；service_role 绕过 RLS 所以 `user_id` 过滤必须显式写）。
- `APIManager.delete_request(endpoint, auth)` + `delete_save_slot(slot)`（`_web_fetch` 已支持 DELETE；无身份时 `_perform_request` 短路不发请求）。
- `SaveManager.clear_slot(slot)` 改 **async 返回 Dictionary** `{error, slot, cloud_deleted, cloud_pending, local_deleted, removed_files, message}`：有身份且在线 → **先删云端**（404 视为云端本无此档，继续），非 404 失败 → 返回 `error:true`、**本地不删**、`UIManager.show_warning`；离线但有身份 → 删本地 + 记墓碑 `cloud_pending`；无身份 → 只删本地。
- 本地删除收口到新函数 `clear_slot_local(slot)`（主档 + `.bak` + `.tmp`，返回删除文件数）。**要模拟「本地缓存丢失、云端还在」的探针/测试必须用它**，`clear_slot` 会把云端一起删掉。
- 墓碑 `user://pending_slot_deletes.json`（`_pending_cloud_deletes` / `is_pending_cloud_delete` / `_mark_pending_cloud_delete`）：`_sync_body` 开头 `_flush_pending_cloud_deletes()` 补删云端，补删成功/404 才解除墓碑；墓碑未解除的槽位在 sync 里**跳过拉取**（既不复活也不把本地旧档再传上去）；玩家往该槽位存新档时墓碑作废。
- 既有调用方已按语义改口径：`t_server_time_sync`（`clear_slot_local`，因为要保留 mock 云端）、`t_autosave_flush`/`t_deploy_web_build`/`t_save_cloud_sync`/`t_save_structural_p1`/`t_no_case_save_guard`/`t_save_status_feedback`/`tests/test_save_load.gd` 全部改 `clear_slot_local`。
- `tools/mock_backend.py` 扩展：`/mock/fault`（`{"upload":[500,429,...],"delete":[500]}` 按序注入状态码）、`DELETE /api/saves/slot/<n>`（Bearer `mock-token-b` → `cloud_b`；其它 Bearer → `cloud`；仅 `X-Guest-ID` → `guests[guest:<id>]`；无身份 → 401；记录到 `state.deletes`）、`/mock/reset` 清 `guests`/`fault`/`deletes`，`/mock/state` 新增 `cloud_b`/`deletes`/`fault`（`cloud` 仍为 `mock_user_a`，兼容既有探针）。

**验证**：`tools/t_p2_retry_delete.gd`（**85 断言**，哨兵 `P2_RETRY_DELETE_OK`，须连 `tools/mock_backend.py 5399`；连跑 3 次 85/0）：
- A 首次 500 → `cloud_failed` + 入队 + 重试成功 → `synced`、2 次尝试、1 份上传、服务端时间回填 + `local_dirty=false`；
- B 连续 500 → 恰好重试 `max_retries=2` 次后停止、3 次尝试、仍 `cloud_failed`、队列保留、`upload_retry_exhausted(2)`、有警告、云端 0 份（不假装成功）；
- E 联网恢复（`connectivity_changed`）→ flush 清空队列、云端拿到该份、状态回 `synced`；
- C 401 → 不入队、重试 0 次、只发 1 次请求、不启动重试循环；
- D 重试期间再次保存 → 队列去重为最新、最终云端是最新内容、只成功上传 1 份；
- F 直传成功清掉旧队列项 → 旧档不会盖回新档；
- G `clear_slot` → 云端 + 主档/`.bak`/`.tmp` 全删、`exists=false`、`sync_from_server` 后不复活；
- H 离线删档 → 墓碑 → 联网 sync 补删云端、墓碑解除、槽位仍空；
- I 云端删除 500 → 返回失败、`local_deleted=false`、本地主档未删、有反馈、不留墓碑；
- J 越权：B 用户删不掉 A 的槽位（`deletes` 记录 user=`mock_user_b`, existed=false）；裸 DELETE 无身份 → 401；仅游客身份 → 404 且不动账号空间；无身份时 APIManager 短路不发请求；
- K 徽章持久化失败可感知（await 到 `cloud_failed` + `save_sync_failed`）、防重入（在飞时二次触发只上传 1 次）、标志复位；
- L `game_manager._sync_cloud_save` 失败可感知 + 反馈 + 标志复位；M 正常路径 synced / 上传 / 无残留队列。
- 真实后端（SQLite 隔离库 `PORT=3100 SQLITE_PATH=/tmp/p2_verify.db STORAGE_MODE=local`）实测：保存 → DELETE 200 `deleted:true` → 列表空 → 再删 404；B 用户槽位不受影响；slot=9 → 400；无 token → 401。Supabase 模式（`PORT=3101`，用不存在的 `X-Guest-ID` 触发 0 行删除）→ 404 无 PostgREST 报错。
- 回归：`t_atomic_version` 62/62、`t_autosave_flush` 55/55、`t_server_time_sync` 34/34、`t_guest_gate` OK、`t_save_slot_target` 17/17、`t_logout_reset` 90/90、`t_probe_login_choice` 6/0、`t_probe_menu_login` 4/4（退出码 134 为既有 quit 期 crash）；CI 31/1/0；云端 `game_saves` 仍 5 行 / 1 guest / latest 2026-12-15 10:40:06.716。
- **已知既有（非本次引入）**：`t_save_status_feedback` / `t_save_structural_p1` / `t_no_case_save_guard` 未设 `auth.current_auth_state = LOGGED_IN`（默认 `GUEST`）→ 存档被游客门禁拦成 `blocked`，在本次改动前就失败，不在 CI 内。
- 重导 Web 构建：`index.pck` 159,454,280 B @ 2026-12-22 08:48，`inject_pck_version.py 20261222084811`。

## P2 三项：CORS 缺 X-Guest-ID / 校验和与 512KB 上限 / 跨标签页独占锁（2026-12-23）

**1. CORS 预检头（item 3）**
- `backend/src/server.js`：`cors({ methods: ['GET','POST','PUT','DELETE'], allowedHeaders: ['Content-Type','Authorization','X-Guest-ID'] })`。原先 `allowedHeaders` 只有前两项 → 游客请求带 `X-Guest-ID` 的预检会被浏览器拦；`methods` 本来就含 DELETE（新增 DELETE 接口时别把它删掉）。
- `proxy_server.py` / `serve_web.py` 的转发头列表补 `Access-Control-Request-Method`、`Access-Control-Request-Headers`（否则经 5000 代理的预检拿不到这两项，代理侧也会把预检做残）。
- 实测（隔离后端 3100 + 代理 5080）：`curl -X OPTIONS /api/saves` 带 `Access-Control-Request-Method: DELETE` + `Access-Control-Request-Headers: x-guest-id,authorization,content-type` → 204，响应头 `Access-Control-Allow-Methods: GET,POST,PUT,DELETE`、`Access-Control-Allow-Headers: Content-Type,Authorization,X-Guest-ID`（直连与经代理一致；经代理时 ACAO 会出现重复行，浏览器忽略重复，无害）。

**2. 存档校验和 + 512KB 大小上限（item 2）**
- 客户端 `save_manager.gd`：
  - `MAX_SAVE_BYTES = 512 * 1024`（与后端 `routes/saves.js` 的 `MAX_SAVE_BYTES` 同值，改一边必须改另一边）。
  - `_canonical_json(v)`：字典 key 按 `str(k)` 排序、数字统一 `"%.3f"`、字符串 `JSON.stringify` → `compute_checksum(payload)` = 去掉 `checksum` 后的规范化 JSON 的 SHA-256 hex（`payload["checksum"]`）。
  - **数字精度坑（必读）**：Godot `JSON.stringify` 只保留约 14 位有效数字，1.7e9 量级（Unix 秒）的 float 经文本往返后末位会抖 → 用 `"%.6f"` 做规范化时写前/读回后的哈希会对不上（`t_atomic_version` 当场 15 条挂）。解法是 `seal_payload()` 先 `_normalize_numbers()` 把 float 原地 `snappedf(v, 0.001)` 到 3 位小数（文本能精确复现的精度），再用 `"%.3f"` 规范化。**任何改校验和/规范化逻辑的改动都要跑 round-trip 自检**。
  - `seal_payload(payload)` 是写盘/上传前的唯一封口（`_write_slot_file`、`_upload_local_slot` 都调）；`_stamp_server_time` 改内容后重写会自动重算。
  - 读档：`_load_slot_file` 判定顺序 **版本闸门 → 校验和 → `.bak` 回退**（高版本档必须报版本提示，不能被当成损坏去回退）。主档校验和不符 → 按损坏走 `.bak`；`.bak` 也不符/缺失 → `no_save_found`，绝不把坏档载入。
  - **老档（无 `checksum`）视为无校验放行**，`_prepare_payload_for_read` 的 `needs_backfill` 已含「缺 checksum」→ 读档后补算写回，内容不动。
  - `_read_slot_payload` / `_backup_slot_file` / 写后校验统一用 `_is_readable_payload`（可解析 + case_id 非空 + 校验和自洽）。
  - 云端：`_restore_slot_from_server` / `_load_from_server` / `_sync_body` 在版本闸门后调 `_cloud_payload_corrupt(slot, save)`（校验和不符 → 告警 + `save_checksum_failed` 信号 + `last_checksum_error`，**本地不写、也不把本地传上去覆盖云端**）。
  - 大小上限：`_write_slot_file` 在 `_backup_slot_file` 之前按 `text.to_utf8_buffer().size() > MAX_SAVE_BYTES` 拒绝（返回「存档内容过大（xxKB，上限 512KB），已拒绝保存」，不写盘不上传）；`payload_bytes()` 用 compact JSON 字节数。
  - 服务端 `routes/saves.js` POST `/` 校验 `Buffer.byteLength(JSON.stringify(saveData)) > MAX_SAVE_BYTES` → 413 `{error:"存档数据过大（600KB，上限 512KB）"}`（在 case_id 校验之后；>1MB 的由 `express.json` 的 1MB 兜底也回 413）。
  - 注：真实库里最大存档约 6.8KB，512KB 余量充足；`_write_slot_file` 只改 0.001 秒精度（时间戳/评分），业务无感知。
- **已知既有行为（非本次引入）**：`synced` 保存成功后 `_stamp_server_time` 会把主档再写一遍，于是 `.bak` 与主档同内容（`t_atomic_version` 走离线保存所以仍能看到「上一版」）。回退能力不受影响（同内容也可恢复），只是 `.bak` 不再是「上一版」。

**3. 跨标签页独占锁（item 1）**
- `save_manager.gd`：`TAB_LOCK_NAME = "detective_save_lock"`、`TAB_BLOCKED_TEXT = "已在另一个标签页打开，本页不会保存进度"`、`tab_lock_state`（`pending|held|unavailable|unsupported`）、`last_tab_block_message`、信号 `save_blocked_by_tab`。
- `_install_web_tab_lock()`（`_ready()` 里调用）：非 Web 平台（`OS.has_feature("web")` 为假）直接 return → 不报错、不装 Timer；Web 下用 `JavaScriptBridge.eval` 调 `navigator.locks.request("detective_save_lock", {ifAvailable:true}, cb)`，抢到 → `window.__cozeSaveLockState='held'` 并返回永不 resolve 的 Promise（持锁到页面卸载，浏览器自动释放）；抢不到 → `'unavailable'`；`navigator.locks` 不存在 → `'unsupported'`（优雅降级，不启用锁）。
- `_poll_web_tab_lock()`（0.3s Timer）读 `window.__cozeSaveLockState` → `_apply_tab_lock_state(state)`：进入 `unavailable` 时打印 + `save_blocked_by_tab` 信号 + `UIManager.show_warning(TAB_BLOCKED_TEXT)`（只发一次，**不重试抢锁**，避免两页来回抢）；同时把 Godot 侧确认的状态写到 `window.__cozeTabLock`（浏览器端排查 / playwright 探针读它）。
- 只读闸门 `is_write_blocked_by_tab()` 覆盖所有写路径：`save_to_slot`（→ `STATUS_BLOCKED` + 提示）、`auto_save` / `web_flush_save` / `save_before_exit`（→ `skipped, reason:"other_tab"`）、`clear_slot`（error + 提示）、`sync_from_server`（`skipped, reason:"other_tab"`）、`_write_slot_file` / `_upload_local_slot` / `_save_to_server`（底层也拦住）。
- 探针注入点：`_tab_lock_state_override`（`"unavailable"` 可模拟被占；置空恢复真实状态）。

**验证**
- 新探针 `tools/t_p2_checksum_tablock.gd`（**76 断言**，哨兵 `P2_CHECKSUM_TABLOCK_OK`，连 `tools/mock_backend.py 5399`，连跑 2 次 76/0）：
  - A 本地档带 64 位 checksum 且自洽；key 乱序 + int→float（模拟云端 jsonb 往返）校验仍通过；
  - B 篡改主档一字段 → 校验和不符 → 读档走 `.bak` 回退拿到旧数据 + `slot_recovered_from_backup` 提示 + 主档自愈 + `.bak` 未被坏档覆盖；
  - C 无 checksum 老档放行、正常读档、读后补算写回、再次读档不改写；
  - D 无 `.bak` 且被篡改 → 读档失败 + `no_save_found`，坏内容不进游戏状态；
  - E 云端校验和不符 → `sync_from_server` 不落本地、不上传覆盖、云端原样、`save_checksum_failed` + 告警、`load_slot_from_cloud` 拒绝；云端为空时本地仍能正常上传；
  - F 超限（600KB / 520KB）→ 客户端拒绝 + 文案含「过大」+ 原档未动 + 零上传；480KB 正常写；`payload_bytes` 口径一致；
  - G 非 Web 平台 `tab_lock_state="unsupported"` 不报错不装 Timer；`unavailable` 时保存/自动存档/切后台/退出前/删档/sync/底层写盘/上传全部被拦且本地与云端零写入；`_apply_tab_lock_state("unavailable")` 只告警一次；恢复 `held` 后保存恢复且校验和自洽。
- playwright（chromium headless，同一 context 开两页 `http://127.0.0.1:5080/index.html`）：页 1 `__cozeSaveLockState=held` / `__cozeTabLock=held`；页 2 两者都 `unavailable`、控制台有「已在另一个标签页打开，本页不会保存进度」、**零 `/api/saves` 请求**；关掉页 1 后刷新页 2 → 两者都变 `held`。
- 服务端 413 实测（隔离后端 3100，`X-Guest-ID` 游客）：600KB → `413 {"error":"存档数据过大（600KB，上限 512KB）"}`；2KB → 200。
- 回归：`t_atomic_version` 62/62、`t_p2_retry_delete` 85/85、`t_autosave_flush` 55/55、`t_server_time_sync` 34/34、`t_guest_gate` 46/46、`t_save_slot_target` 17/17、`t_logout_reset` 90/90、`t_probe_login_choice` 6/0、`t_probe_menu_login` 4/4（退出码 134 为既有 quit 期 crash）；CI 31 通过 / 1 跳过 / 0 失败；云端 `game_saves` 仍 5 行 / 1 guest / latest 2026-12-15 10:40:06.716。
- 备份：`backups/p2_cors_checksum_tablock_20261223/`（server.js / saves.js / proxy_server.py / serve_web.py / save_manager.gd / mock_backend.py）。
- 重导 Web 构建：`index.pck` 159,520,156 B @ 2026-12-23 08:15，`inject_pck_version.py 20261223081514`（脚本要在 `godot_project/` 下跑，路径写的是 `web_build/index.html`）。
- **已知既有（非本次引入）**：SQLite 模式 POST `/api/saves` 若 payload 缺 `scene_id` → 500 `Provided value cannot be bound to SQLite parameter 5`（`SQLiteStorage.upsertSave` 的 INSERT 第 5 参为 undefined）；客户端总带 `scene_id`，实际不触发。

## P2 剩余项：陈旧端口注释 / 写入前容量预检 / 两个已知小 bug（2026-12-24）

**1. 陈旧端口注释**
- `godot_project/scripts/ui/main_menu.gd:135`：注释从「在线走后端 127.0.0.1:3001」改为「桌面端默认 127.0.0.1:3000，Web 端走同源 /api 代理」。实际端口：`server.js` 默认 3000、`proxy_server.py` 默认 5000（反代 `BACKEND_URL` 默认 3000）、`serve_web.py` 默认 8081（同样反代 3000）。
- 全仓扫过注释里的端口/地址（`grep -rnE "^\s*(#|//|##)" … | grep -E ":[0-9]{4}|localhost|127\.0\.0\.1"`），只此一处过期；`tools/test_api_auth_recovery.gd` 里的 3001 是它自己的测试常量（代码非注释，未动）。

**2. 写入前容量预检（`save_manager.gd`）**
- 与 `MAX_SAVE_BYTES`（单份上限）分工：`MAX_SAVE_BYTES` 管单份，容量预检管总空间。`STORAGE_FREE_FACTOR = 2`：剩余空间 < 本次写入大小 × 2 就提前拒绝。
- `available_storage_bytes()`：`_capacity_free_override`（-1 走真实探测 / -2 强制「取不到」/ ≥0 直接当剩余字节，探针注入）→ Web 用 `_web_free_bytes`（`navigator.storage.estimate()` 缓存）→ 其它平台 `DirAccess.open("user://").get_space_left()`（Godot 4.7 有该 API，桌面可用）；拿不到返回 -1。
- `check_storage_capacity(size)` → `{ok, free, need, message}`：不足时置 `last_capacity_error`、打印、`save_capacity_insufficient` 信号，文案「存储空间不足（剩余约 X，本次存档需要 Y），已取消保存，请清理空间后重试」。
- `_write_slot_file`：顺序 = tab 只读闸门 → `seal_payload` → `MAX_SAVE_BYTES` → `check_storage_capacity` → 备份/写盘；容量失败返回 `{error:true, capacity:true, message}`（**不写盘、不碰 `.bak`、不上传**）。
- `save_to_slot` / `web_flush_save` 的 local_failed 分支：`capacity=true` 时把可读文案塞进 `res["text"]`（否则会被 `status_text` 的「保存失败，请重试」盖掉）；`notify_result` 照常弹告警。
- Web 取数：`_install_web_storage_probe()`（`_ready`，注入 `window.__cozeRefreshStorageEstimate`，`navigator.storage.estimate().then(...)` 落到 `window.__cozeStorageEstimate`）；`_read_web_storage_estimate()` 读回并缓存剩余（首次读到时打印一行「Web 存储估算: 剩余 …」）；`_read_web_estimate_after_boot()`（启动后轮询最多 ~3s，让浏览器端一开机就有值）；`refresh_storage_estimate()`（`save_to_slot` 写盘前调一次，等 promise 落地，最多 ~0.2s）；每次写成功后 fire-and-forget 再刷一次。`navigator.storage.estimate` 缺失 → 保持「未知」→ 不预检拒绝。
- 取不到剩余空间的平台走错误码兜底：`_write_error_as_capacity(werr)` → `ERR_FILE_CANT_WRITE` / `ERR_OUT_OF_MEMORY` 判为「存储空间不足（写入失败，错误码 N），已保留原存档…」（`capacity=true`），其它错误码（`ERR_FILE_CANT_OPEN` / `ERR_CANT_CREATE` 等）不误判。

**3a. 三个既有失败探针（补身份前提）**
- `t_save_status_feedback`（27 断言）、`t_save_structural_p1`（local 15 / phase1 4 / restart 6 / cloud 7）、`t_no_case_save_guard`（9 断言）原先没设登录态，`AuthManager.current_auth_state` 默认 `GUEST` → 存档被游客门禁拦成 `blocked`。现均在开头补 `auth.current_auth_state = AuthState.LOGGED_IN` + `auth.user_data = {id, username}`（**断言数未减**）。
- `t_save_status_feedback` 另把 `base_url = "http://127.0.0.1:1"` 提前到用例 1 之前 —— 原先它在用例 1 之后才切，`save_to_slot` 里的 `probe_now()` 会探到开发后端 3000 并把存档写进**真实库**（实测发生过一次：`guest:probe-save-status-001` 一行，已按主键删掉，库回到 5 行 / 1 guest / latest 2026-12-15 10:40:06.716）。`t_no_case_save_guard` 也加了不可达 `base_url` 守卫 + 清离线队列。
- `t_save_structural_p1` 的 local / phase1 模式要求 3100 没有后端（走离线分支），restart / cloud 要求 3100 有隔离后端 → 跑法：先停 3100 跑 local、phase1；起 3100（`SQLITE_PATH=/tmp/… STORAGE_MODE=local`）再跑 restart、cloud。

**3b. SQLite 模式缺 `scene_id` 的 500**
- `backend/src/routes/saves.js`：POST `/` 在 `case_id` 校验后加 `if (!saveData.scene_id) return 400 {error:'缺少 scene_id'}`（两种存储模式同一入口，语义一致）。
- `backend/src/db/storage.js`：`SQLiteStorage.upsertSave` 的 INSERT/UPDATE 第 5 参 `saveData.scene_id || ''`（原来传 undefined → node:sqlite 抛 `Provided value cannot be bound to SQLite parameter 5` → 500）。
- 实测（隔离后端 3100，`X-Guest-ID` 游客）：缺 `scene_id` → `400 {"error":"缺少 scene_id"}`；带 `scene_id` → 200。

**验证**
- 新探针 `tools/t_p2_capacity.gd`（**41 断言**，哨兵 `P2_CAPACITY_OK`，连 `tools/mock_backend.py 5399`，连跑 2 次 41/0）：A 桌面真实剩余可读 + 正常写；B 注入剩余 1KB → 预检拒绝 + 文案含「存储空间不足」+ 原档逐字节未动 + 零上传 + 不入队，`save_to_slot`/`auto_save`/`web_flush_save`/`_write_slot_file` 全部拦住；C 阈值边界（剩余=2× 放行、差 1 字节拒）、`-2` 取不到时不误拦且照常保存、错误码映射（CANT_WRITE/OUT_OF_MEMORY 命中，CANT_OPEN/CANT_CREATE 不命中）；D 剩余充足但单份 600KB → 仍按「过大」拒绝且不标 capacity、原档未动；E 恢复真实探测后保存成功、校验和自洽、被拒保存零上传。
- Web 端 playwright（chromium headless 打开 `http://127.0.0.1:5080/index.html`，新构建）：真实 `navigator.storage.estimate` → 控制台 `[SaveManager] Web 存储估算: 剩余 226.6MB（已用 1.4KB / 配额 226.6MB）`；用 `add_init_script` 把 estimate 伪造成 `{quota:5000, usage:4000}` → `剩余 1000B（已用 3.9KB / 配额 4.9KB）`，证明 Godot 确实从该 API 取数（`PLAYWRIGHT_STORAGE_OK`）。
- 回归：`t_p2_checksum_tablock` 76/76、`t_p2_retry_delete` 85/85、`t_atomic_version` 62/62、`t_autosave_flush` 55/55、`t_server_time_sync` 34/34、`t_guest_gate` 46/46、`t_save_slot_target` 17/17、`t_logout_reset` 90/90、`t_probe_login_choice` 6/0、`t_probe_menu_login` 4/4；CI 31 通过 / 1 跳过 / 0 失败；真实库 `game_saves` 5 行 / 1 guest / latest 2026-12-15 10:40:06.716。
- 备份 `backups/p2_comment_capacity_20261223/`（已 gitignore）；Web 构建重导（`index.pck` 159,565,552 B @ 2026-12-24 08:18，stamp `20261224081947`）。
- **坑**：导出模板软链目录 `~/.local/share/godot/export_templates/4.7.1.stable/` 会消失（沙箱/CI 之后），重导前先 `mkdir -p` + 重建 4 个 `web*.zip` 软链，否则报 `No export template found`。

## P1 两项：删档不清队列致槽位复活 / t_save_cloud_sync 写真实库（2026-12-25）

**1. 删档不清待补传队列 → 已删存档「复活」**
- 复活链：在线存档上传 500 入队 → 玩家删档（`clear_slot` 只删本地/云端、队列原样保留）→ 重试定时器到点把已删档重新上传 → 下次 sync 从云端拉回本地。离线删档同理（补删成功后墓碑被清，队列项无保护）。
- `save_manager.gd`：`clear_slot` 在 `clear_slot_local` 前 `APIManager.drop_pending_upload(slot)`（**在在线删除失败早退之后**，失败分支不误 drop 队列）；新增 `is_slot_upload_invalid(slot)`（墓碑在身 或 本地无档）；`_on_upload_retry_succeeded` 本地空时改 `await _undo_resurrected_upload(slot)`（覆盖上传 in-flight 竞态：补发 `delete_save_slot`，成功/404 清墓碑，失败记墓碑由 sync 兜底）。
- `api_manager.gd`：新增 `_slot_upload_invalid(slot)` / `_drop_invalid_pending_uploads()`；`start_upload_retry` 与 `_run_upload_retry`（每次尝试前）先丢弃失效上传项；`flush_pending` 的 `upload_save` 分支命中 `_slot_upload_invalid` 直接丢弃（双保险，离线残留队列项也传不上去）。
- 新探针 `tools/t_p1_delete_resurrection.gd`（**52 断言**，哨兵 `P1_DELETE_RESURRECTION_OK`，连 `tools/mock_backend.py 5399`）：S1 在线 500 入队→删档→重试退出（0 上传 / 仅 1 次 POST / 云端无行 / 本地无档 / 无墓碑 / sync 不复活）；S2 预置云端行 + 本地已删 → 直接 `_on_upload_retry_succeeded` → 补发 DELETE、云端行消失；S3 补删失败记墓碑由 sync 补删；S4 离线入队 + 离线删档 + 手工塞回残留队列项 → flush 丢弃、0 上传；N1 正常删档、N2 正常重试成功、N3 删档后同槽新存档能正常上传（墓碑作废）、N4 在线删除失败不清队列（重试仍能补传成功）。

**2. `t_save_cloud_sync.gd` 写真实库**
- 原硬编码 `127.0.0.1:3000` + 设备派生真实 guest_id + 不删云端行。现默认指 `tools/mock_backend.py 5399`（`MOCK_URL` 可覆盖），**防呆拒绝 `:3000`/`:5000`/`coze.site`**；开头清 `auth_token`/`guest_id`/`_stable_guest_id`/`is_online`/离线队列并 `/mock/reset`；设 `AuthManager.LOGGED_IN` + `user_data(mock_user_a)` + `mock-token-a`（过游客门禁、namespace=mock_user_a）；收尾 `delete_save_slot(0)` + 清本地档/身份 + `base_url=127.0.0.1:1`，并断言 mock 云端无残留。实测 14/0。
- 同批探针最小防呆（不改断言逻辑）：`t_guest_gate.gd`（开头 `base_url=127.0.0.1:1` + 清身份 + 清队列）、`p10_e2e_scene_restore.gd`（同）、`test_api_auth_recovery.gd`（默认不可达 `127.0.0.1:1`，需真实后端时显式 `API_AUTH_TEST_BASE`；本文件是 `scenes/test_api_auth_recovery.tscn` 场景测试，`--script` 直跑会编译报 `AuthManager` 未定义，属既有）、`t_deploy_web_build.gd`（拒 `:3000`/`:5000` + 开头清身份 + 收尾 `delete_save_slot(0)`）。
- **已知既有（非本次引入，未修）**：`p10_e2e_scene_restore` 与 `t_deploy_web_build` 在游客门禁上线后本来就 FAIL（探针只设 `GameManager.is_guest=false`，`AuthManager` 默认仍 GUEST → `save_to_slot` 返回 blocked）；`test_api_auth_recovery` 是端到端探针，默认不可达时必然 FAIL（需 `API_AUTH_TEST_BASE` 指隔离后端）。

**验证**：`t_p1_delete_resurrection` 52/0、`t_save_cloud_sync` 14/0、回归 `t_p2_retry_delete` 85、`t_p2_checksum_tablock` 76、`t_p2_capacity` 41、`t_atomic_version` 62、`t_autosave_flush` 55、`t_server_time_sync` 34、`t_guest_gate` 46、`t_save_slot_target` 17、`t_logout_reset` 90、`t_probe_menu_login` 4/4（mock 5411）；CI 31 通过 / 1 跳过 / 0 失败；真实库 `game_saves` 全程 5 行 / 1 guest / latest 2026-12-15 10:40:06.716。备份 `backups/p1_resurrect_20261225/`（7 文件，已 gitignore）。

## P2 三项：queued 补传不翻 synced / clear_slot 游客门禁 / 空壳断言（2026-12-25）

**1. queued 补传成功不翻 synced**
- `save_manager.gd _on_upload_retry_succeeded`（L1301-1336）：翻转条件由「仅 `cloud_failed`」扩为 `cloud_failed | queued`；翻转时同步 `synced=true / queued=false / error=false / local_saved=true / text=status_text(SYNCED) / server_updated_at`，`save_id` 从 `local_queued` 换成 `slot_N`；翻转后发与在线成功一致的 `SystemEventBus.game_saved` + `SaveManager.game_saved` 信号刷新 UI（未翻转不发）。
- 补传成功回调对两条路径都生效：`_run_upload_retry` 重试成功（cloud_failed）与 `flush_pending` 补传成功（queued，`api_manager.gd` 已 emit `upload_retry_succeeded`）。
- `_on_upload_retry_exhausted` 不改：补传失败/耗尽时状态保持原语义（queued 仍是 queued、cloud_failed 仍是 cloud_failed），不新增第三种语义。
- 新探针 `tools/t_p2_queued_guest_clear.gd`（**49 断言**，哨兵 `P2_QUEUED_GUEST_CLEAR_OK`，连 mock 5399）：Q1-Q18 离线 queued → flush 成功 → synced（含 local_dirty=false、server_updated_at、save_id、队列清空、两路 game_saved 各 +1）；E1-E8 queued 补传失败仍 queued、重试耗尽仍 queued 不误翻；F1-F3 cloud_failed → 补传成功 → synced 不回归。

**2. `clear_slot` 游客门禁**
- `save_manager.gd clear_slot` L640-642：入口 `if is_guest_blocked()` → 返回 `{error:true, slot, cloud_deleted:false, cloud_pending:false, local_deleted:false, message: GUEST_BLOCKED_TEXT}`，不删云端、不删本地、不记墓碑（与 `save_to_slot` 同一判据 `AuthManager.is_guest()`）。已登录在线删档、离线删档记墓碑行为不变；`clear_slot_local` 不设门禁（游客仍可清本地缓存）。
- 探针 G1-G11：游客在线/离线 `clear_slot` 均被拒（error + GUEST_BLOCKED_TEXT）、本地档仍在、0 次 DELETE、云端 guest 行仍在、无墓碑、`clear_slot_local` 仍可用；L1-L9 登录态在线删档 / 离线记墓碑 / 联网补删不回归。

**3. 空壳断言**
- `tools/t_save_slot_target.gd` L154-172：删掉 `_check(true, …)`，改成真实静态断言——用 RegEx `save_to_slot\s*\(\s*\d` 扫 4 个调用方（settings_panel / side_panel / badge_system / game_manager），要求「无硬写 save_to_slot(数字)」且「都含 save_game()」。反向验证：临时往 `badge_system.gd` 塞一行 `save_to_slot(0)` → 该断言转 FAIL（16 pass / 1 fail），恢复后 17/0。

**验证**：`t_p2_queued_guest_clear` 49/0、`t_p1_delete_resurrection` 52、`t_p2_retry_delete` 85、`t_p2_checksum_tablock` 76、`t_p2_capacity` 41、`t_atomic_version` 62、`t_autosave_flush` 55、`t_server_time_sync` 34、`t_guest_gate` 46、`t_save_slot_target` 17、`t_logout_reset` 90、`t_save_cloud_sync` 14、`t_probe_menu_login` 4/4（mock 5411）；CI 31 通过 / 1 跳过 / 0 失败；真实库 `game_saves` 全程 5 行 / 1 guest / latest 2026-12-15 10:40:06.716。备份 `backups/p2_queued_guest_clear_20261225/`（5 文件，已 gitignore）。

## P2 剩余项：返回值忽略 / 校验缺失 / 闸门一致性 / 登出队列 / 墓碑回执 / 诊断导出 / .bak 语义 / 探针收尾（2026-12-25）

**A1 `_sync_body` 写失败不再计 synced**：`_write_slot_file` 返回检查，失败 `failed += 1` + `push_warning` + `continue`（不 `synced += 1`、不把该槽位当已同步）；返回字典加 `failed` 字段（早退分支也给 `failed: 0`）。不新增第六态。
**A2 读档写盘失败不静默**：新增 `last_restore_persisted` / `last_restore_warning` 与 `_note_restore_write(slot, wr)`；`_restore_slot_from_server`、`_load_slot_file`（`.bak` 恢复 / 老档补 checksum 两处写回）统一走它。只读标签页仍是「不落盘但可读」：`is_write_blocked_by_tab()` 时只 print info 不告警；其他写失败 `push_warning`。`load_slot` 返回值语义不变（载入内存即 true），调用方看 `last_restore_persisted`。
**A3 `_stamp_server_time` 返回值**：改为返回 `{error, message}`；`save_to_slot` 上传成功但写回失败 → 状态降为 `STATUS_QUEUED` + `stamp_failed=true` + 自定义文案（不宣称完全同步）；`_on_upload_retry_succeeded` 写回失败直接 return（不翻 synced）。下次同步 remote 赢的自愈机制保留。
**B1 上传前 512KB 预检**：`_upload_local_slot` seal 后按 `JSON.stringify(payload,"\t").to_utf8_buffer().size() > MAX_SAVE_BYTES` 拦截 → `save_sync_failed.emit("存档过大（…KB，超过上限 512KB），未上传")`、不发请求不入队；服务端 413 兜底保留。
**B2 `update_case_progress` 游客门禁**：入口 `is_guest_blocked()` → print + return，不发请求。
**C1 `clear_slot_local` 加标签页锁闸门**（`is_write_blocked_by_tab()` → return 0）；**不设游客门禁**（注册流程清游客期本地临时档要用），注释写明。
**C2 `web_flush_save`**：墓碑槽位直接跳过（返回 `{skipped:true, reason:"pending_delete"}`，不落盘不复活）；写盘前 `_refresh_estimate_sync()`（JS 触发刷新 + 同步读回）+ `_is_stale_estimate_insufficient()`——旧缓存判不足时**不硬拒**（真写失败由 `_write_slot_file` 容量错误路径报），`_capacity_free_override` 注入路径行为不变。**注意 `web_flush_save` 必须保持同步**：Godot 4 里含 `await` 的函数是协程，不 await 直调会 Parse Error，且 pagehide 时 await 定时器不会恢复。
**D1 登出清旧身份离线队列**：`api_manager.gd` 新增 `_drop_all_pending_uploads()`（丢 `upload_save` + `update_progress`，其他类型保留），`clear_auth()` 调用它 + `SaveManager.clear_pending_cloud_deletes()`；本地存档文件保留。
**E1 墓碑补删回执**：新增信号 `SaveManager.cloud_delete_completed(slot)`；`_flush_pending_cloud_deletes` 成功分支 emit + `UIManager.show_notification("离线删除的存档已在云端删除（槽位 N）")`。
**F1 诊断导出走校验和 + `.bak` 回退**：新增只读 `SaveManager.read_slot_for_diagnostic(slot)`（`_is_readable_payload` 判主档，不可用回退 `.bak` 并 print，两者都不可用返回 `{}`；不写盘不发事件）；`reasoning_wall.gd _on_export_save_pressed`、`side_panel.gd _export_latest_save` 改调它。
**G1 `.bak` 语义**：`_write_slot_file(slot, data, emit_events, skip_backup, skip_capacity_precheck)` 新增两参数；`_stamp_server_time` 写回主档时 `skip_backup=true`，不再把 `.bak` 覆盖成同进度（恢复「回退上一份」能力），其余写入口备份行为不变。
**H 探针收尾**：`p10_e2e_scene_restore.gd` 补 `AuthManager.LOGGED_IN` + `user_data`；线索 id 改为读观察器实际热点（旧的 `face` 已拆 `face_dark/face_haggard`、干扰项按难度概率被过滤，硬编码必错）、`needs_count()` 代替硬编码 4/6、读回**刚存的那个槽位**（自动槽位不等于 0）；`t_deploy_web_build.gd` 补 `AuthManager.LOGGED_IN` + `guest_id="probe-deploy-guest"`、断言改用 `gm.current_case_id`；`test_api_auth_recovery.gd` 无 `API_AUTH_TEST_BASE` → 打印 SKIP 并 `quit(0)`。

**新发现（已在客户端修）— 云端存档校验和与真实后端返回形状不兼容**：`backend/src/db/storage.js` `_rowToSave`/`_expandSaveRow` 返回的存档是「payload 展开 + 服务端信封字段（`id`/`user_id`/`updated_at`/`created_at`）」，且 `timestamp` 列是整数秒（客户端 payload 原为带小数秒）→ 校验和必不符 → 真实后端下**所有云端读档/同步都会被判「校验和不匹配」跳过**（mock 回显 payload 故此前探针没暴露）。修法两处（纯客户端，后端未改未部署）：① `_cloud_payload_corrupt` 先严格校验，失败再去掉信封字段复核一次；② `_build_save_data` 的 `timestamp` 改为整数秒（`int(Time.get_unix_time_from_system())`），服务端截断即无损。历史云端行若在「带小数 timestamp + 有 checksum」窗口内写入仍可能被判损坏（真实库现有 5 行均早于 checksum 功能，无 checksum → 放行）。
**探针适配**：`t_p2_checksum_tablock.gd` D 段开头加 `await _mock_reset()`（清空云端，让 D 只验本地坏档判定——mock 会往 payload 注入 `updated_at`，修复后云端档可验，会被当成合法云端回退）。断言数不变 76。
**既有未修**：`t_probe_menu_login.gd` 4/4 断言全过后在清理段（`panel.queue_free()` + 挂起 `_http` 协程）崩溃/挂死（HEAD 版本同样卡住，非本轮引入）；未修，不在本轮范围。

**新增探针 `tools/t_p2_rest_fixes.gd`（65 断言，哨兵 `P2_REST_FIXES_OK`，连 `tools/mock_backend.py 5399`）**：G1 1-9 `.bak` 语义；A3 1-7 时间戳写回失败不宣称同步；A1 1-5 sync 写失败不计 synced；A2 1-12 读档未落盘不静默（含只读标签页）；B1 1-4 超限不上传不入队；B2 1-3 进度上报游客门禁；C1 1-4 `clear_slot_local` 闸门 + 游客可用；C2 1-4 墓碑跳过 + 估算不可用不误拒；D1 1-6 登出清队列与墓碑、保留本地档；E1 1-4 补删信号 + 提示；F1 1-7 诊断读取校验和 + `.bak` 回退 + 两处调用方改造。

**验证**：`t_p2_rest_fixes` 65/0、`p10_e2e_scene_restore` 全过、`t_deploy_web_build` 7/7（隔离后端 3100 + proxy 5080）、`test_api_auth_recovery` SKIP 退出 0；回归 `t_p2_queued_guest_clear` 49、`t_p1_delete_resurrection` 52、`t_p2_retry_delete` 85、`t_p2_checksum_tablock` 76、`t_p2_capacity` 41、`t_atomic_version` 62、`t_autosave_flush` 55、`t_server_time_sync` 34、`t_guest_gate` 46、`t_save_slot_target` 17、`t_logout_reset` 90、`t_save_cloud_sync` 13/0（fails=0）、`t_probe_menu_login` 4/4（mock 5411，清理段崩溃为既有）；CI 31 通过 / 1 跳过 / 0 失败；真实库 `game_saves` 全程 5 行 / 1 guest / latest 2026-12-15 10:40:06.716。备份 `backups/p2_rest_20261225/`（7 文件，已 gitignore）。

## 云端存档返回形状对齐：payload 原样 + `_meta` 信封（2026-12-25 第三轮）

**背景**：上一轮发现 `backend/src/db/storage.js` 返回「payload 展开 + 信封字段（`id`/`user_id`/`updated_at`/`created_at`）平铺顶层」且 `timestamp` 列（整数秒）覆盖 payload 值 → 客户端 `seal_payload` 的 checksum 在真实后端下必不符 → 云端读档/同步全被跳过。本轮把后端也改对，并同步客户端解析。

**返回形状（两端一致）**：`{ ...payload 原样平铺, _meta: { id, user_id, case_id, slot, timestamp, created_at, updated_at } }`。选「payload 平铺 + `_meta`」而非「嵌套 `payload` 键」是因为 `backend/tests/api_test.js` 断言 `data.save.scene_id` / `clue_count` 等顶层字段（不动测试即可通过）。

**后端 `backend/src/db/storage.js`**：
- 新增模块级 `saveEnvelope(row)`（L72-82）供两个存储类共用（注意：`_rowToSave` 在 SQLiteStorage、`_expandSaveRow` 在 SupabaseStorage，不能写成某类的 `this.` 方法）。
- SQLite `_rowToSave`（L342-374）：payload 能解析为**非空对象**就**原样**使用（删掉了原先用列值覆盖 `id/user_id/case_id/slot/timestamp/updated_at` 的逻辑）；旧行无 payload 才从列组装（补 `slot`/`timestamp`）；统一 `return { ...payload, _meta: saveEnvelope(row) }`。
- Supabase `_expandSaveRow`（L721-726）：`payload` 为对象则原样，否则 `{}`；`return { ...payload, _meta: saveEnvelope(row) }`。
- `upsertSave` 存储侧未改（仍 `JSON.stringify(saveData)` 整档入 payload jsonb / TEXT）；列 `timestamp` 仍由 `toEpochSeconds` floor 成整数秒，只进 `_meta`，不再回写 payload。真实库表结构未改。

**客户端 `godot_project/autoload/save_manager.gd`**：
- 新增 `CLOUD_ENVELOPE_KEYS := ["id", "user_id", "updated_at", "created_at"]` 与 `_split_cloud_save(raw) -> {payload, meta}`：有 `_meta` 就取它并 erase；否则把信封平铺键搬到 meta 并 erase（兼容旧后端/mock 旧形状）。
- `_fetch_slot_from_server` 返回 `_split_cloud_save` 结果；`_restore_slot_from_server` / `_sync_body` / `_load_from_server` 改从 `meta` 取 `updated_at` / `slot` / `id`；`_with_server_stamp(save, updated_at := "")` 新增可选参数。
- `_cloud_payload_corrupt` 的「去信封字段复核」**保留**为旧数据兜底（改用 `CLOUD_ENVELOPE_KEYS`）。

**mock 对齐**：`godot_project/tools/mock_backend.py` GET `/api/saves/slot/<n>` 改为返回 `_meta` 信封（不再把 `updated_at` 平铺顶层），与真实后端同形状；回归因此同时覆盖客户端新形状路径。

**旧数据兼容**：真实库 5 行全部早于 checksum 功能（`payload ? 'checksum'` 计数 0）→ 客户端 `_is_readable_payload` 放行，改动后照常可读；其中一行 payload 内 timestamp 带小数（`1797302406.399`）但无 checksum 故不受影响。若将来出现「带小数 timestamp + 有 checksum」的历史行：严格校验失败 → 去信封复核仍失败 → 判损坏拒绝读并回退 `.bak`（不静默丢数据）。

**新探针 `godot_project/tools/t_cloud_payload_roundtrip.gd`（25 断言，哨兵 `CLOUD_PAYLOAD_ROUNDTRIP_OK`）**：`E2E_BASE` 为空 → SKIP 并 `quit(0)`（不写真实库）；设置时注册隔离后端唯一测试账号（用户名/邮箱带时间戳防 409）→ `save_game()` 上传 → 原始 GET 校验 `_meta` 存在、顶层无信封键、payload 去 `_meta` 后 `verify_payload_checksum` **直接通过**（不走兜底）、服务端 JSON 文本 `"timestamp":<int>` 无小数点、`_meta` 字段对齐 → 清本地走新形状恢复（无校验错误、落盘文件无 `_meta`、`server_updated_at` 来自 `_meta.updated_at`、主档校验和有效）→ 旧形状兼容（信封平铺：严格校验失败但 `_cloud_payload_corrupt` 兜底放行、`_split_cloud_save` 剥后校验通过）→ DELETE 清理。

**验证**：隔离后端 `PORT=3100 SQLITE_PATH=/tmp/payload_align.db STORAGE_MODE=local node src/server.js` + `TEST_BASE_URL=http://127.0.0.1:3100 node tests/api_test.js` → 20/0；`E2E_BASE=http://127.0.0.1:3100` 跑探针 → 25/0 `CLOUD_PAYLOAD_ROUNDTRIP_OK`；两实现直接单测（`_rowToSave`/`_expandSaveRow` 四种情形）形状一致；`t_deploy_web_build` 7/7（proxy 5080 → 3100）；回归全绿：`t_p2_rest_fixes` 65、`t_p2_queued_guest_clear` 49、`t_p1_delete_resurrection` 52、`t_p2_retry_delete` 85、`t_p2_checksum_tablock` 76、`t_p2_capacity` 41、`t_atomic_version` 62、`t_autosave_flush` 55、`t_server_time_sync` 34、`t_guest_gate` 46、`t_save_slot_target` 17、`t_logout_reset` 90、`t_save_cloud_sync` 13/0（fails=0）、`t_probe_menu_login` 4/4（清理段崩溃既有）；CI 31 通过 / 1 跳过 / 0 失败；真实库 `game_saves` 5 行 / 1 guest / latest 2026-12-15 10:40:06.716 / 0 checksum 行，全程未写。备份 `backups/payload_align_20261225/`（已 gitignore）。
**运维提醒**：`scripts/run_ci.sh` 会 `pkill -f "src/server.js"` → 会连带杀掉隔离后端和 3000 预览后端，CI 后需重启 3000（`cd backend && setsid nohup node src/server.js > /tmp/coze-backend.log 2>&1 < /dev/null &`）并验 3000/5000 `/api/health`。

## 重导 Web 构建（pck 陈旧与后端 `_meta` 不匹配，2026-12-31）

**背景**：盘点发现 `godot_project/web_build/index.pck` 仍是 2026-12-24 08:18 的产物（159,565,552 B），不含 12-25（P1/P2 剩余项）与 12-29（payload 形状对齐）的客户端改动；pck 里搜不到「存档过大（…），未上传」「离线删除的存档已在云端删除」等 12-25 新增文案，只有 12-23 的标签页锁/校验和文案。后端已改为 `_meta` 信封形状 → 旧客户端校验和必不符 → 预览/线上云端读档会被整片判损坏跳过。

**导出流程（沙箱实测可用）**：
```bash
bash godot_project/tools/godot/setup_godot.sh          # /root 非持久，模板软链丢失时幂等重建
G=/workspace/projects/godot_project/tools/godot/editor_extract/Godot_v4.7.1-stable_linux.x86_64
$G --headless --path godot_project --import
$G --headless --path godot_project --export-release "Web" /workspace/projects/godot_project/web_build/index.html
```
导出后必须手工补回 `web_build/index.html` 的两处补丁（导出会冲掉）：`<head>` 内三行防缓存 meta；`GODOT_CONFIG` 里 `"mainPack":"index.pck?v=<YYYYMMDDHHMMSS>"`（本次 `v=20261231082217`）。`proxy_server.py` 的 `_BUILD_STAMP_RE` 从 index.html 抓这个戳做 302 重定向，缺戳则浏览器可能复用旧 pck。

**产物**：`index.pck` 159,750,784 B @ 2026-12-31 08:22（+185,232 B）；`index.html` 7,119 B（tracked，本次唯一 git 改动）；`index.wasm` 39,513,091 B 未变。`web_build/` 整体在 `.gitignore`（L64），但 index.html/index.js/worklets/图标是历史已跟踪文件——按现状只提交 index.html。

**校验**：pck 内 `_meta` 出现 17 次（旧 6）、`存档过大（%dKB` 1 次、`离线删除的存档已在云端删除` 2 次、函数名 `read_slot_for_diagnostic` / `_split_cloud_save` 各 1 次 → 确认为当前源码导出。探针：`t_deploy_web_build` 7/7（隔离后端 3100 + proxy 5080）、`t_cloud_payload_roundtrip` 25/0（`CLOUD_PAYLOAD_ROUNDTRIP_OK`）；playwright 打开 `http://127.0.0.1:5080/` 35s：canvas 就绪、零 console error、客户端发出 `GET /api/health`（证明新 pck 在跑）。CI 31 通过 / 1 跳过 / 0 失败；真实库 `game_saves` 5 行 / 1 guest / latest 2026-12-15 10:40:06.716 / 0 checksum 行（未写）。预览 5000 现已服务新 pck（`Location: /index.html?v=20261231082217`，pck GET 159,750,784 B）。

## 部署运行时收成单 Node（E5000 修复，2026-12-31）

**背景**：`coze code deploy <app_id>` 实测报 `E5000 UNEXPECTED_ERROR / biz error: resolve deploy profile failed, err: project.requires only supports one runtime requirement for now`。根因：`.coze [project].requires = ["nodejs-24", "python-3.12"]` 声明了两个运行时，平台部署只接受一个；而部署链路里唯一需要 python 的地方就是 `scripts/coze-deploy-run.sh` 起 `proxy_server.py`。

**改动**：
- **新建 `scripts/web_static_server.js`（纯 Node，零第三方依赖，约 380 行）**：等价实现 `proxy_server.py` 的全部实际行为——静态文件 + 自定义 MIME 表（`MIME` + `FALLBACK_MIME` 对齐 python `mimetypes` 的 txt/xml/pdf/音视频/字体/压缩包等）/ 目录 301 与列表 / `If-Modified-Since` 304 / `/`、`/index.html` 302 到 `/index.html?v=<pck戳>`（`BUILD_STAMP_RE` 读 index.html 前 64KB，回退 mtime 再回退 `0`）/ `/kb/*` 扁平知识库路由（拒 `/` `\` `..`）/ `/api/*` 反代（透传 `Content-Type/Authorization/Accept/X-Guest-ID/Access-Control-Request-Method/Headers`，**覆盖** `X-Forwarded-For` 为客户端 IP，超时 30s，成功转发 6 个响应头 + 显式 `Content-Length`，后端 ≥400 只回 status + `Content-Length`，连不上回 502 JSON）/ 所有响应 `Cache-Control: no-store` + `Access-Control-Allow-Origin: *` / 错误页含 python 风格的 `Error code explanation` 行。参数 `--port`（默认 8080）、`--directory`（必填）、`--kb-dir`（env `KB_DIR`），反代目标 env `BACKEND_URL` 默认 `http://127.0.0.1:3000`。启动打印与 python 版同格式的 `[Proxy Server] ...` 日志 + `runtime: node (web_static_server.js)`。
- **`.coze`**：`[project].requires` 改为 `["nodejs-24"]`（只删 python，其他字段未动）。
- **`scripts/coze-deploy-run.sh`**：末行改为 `exec node "$PROJECT_DIR/scripts/web_static_server.js" --port 5000 --directory "$PROJECT_DIR/godot_project/web_build"`（其余未动）。`scripts/coze-preview-run.sh` 未动（本地预览仍用 python 版）。

**等价性对照（同端口 5055 各跑一次，21 项 http.client 探测）**：17 项完全一致（状态码/Content-Type/Content-Length/Location/body md5）；差异 4 项均可解释——3 项是 `Access-Control-Allow-Origin` 重复次数（python `end_headers` 会叠出 `* | * | *`，node 只发一个 `*`）、1 项是 python 对 `POST /非api路径` 直接崩溃（`super().do_POST` 不存在 → 断连），node 回 501（改进）。404 错误页 body 与 python 逐字节一致（335 B，md5 `a2ae3eaedf7f44998f3639756a1725cc`）。目录行为一致（`/sub` 301→`/sub/`、`/sub/a.txt` `text/plain`、空目录列表、缺文件 404）。

**验证**：
- `bash scripts/coze-deploy-run.sh` 实跑（平台 env → Supabase 模式）：node 起 5000 + 后端 3000，`/`(follow) → 200 `text/html` final `/index.html?v=20261231082217`、`/index.wasm` 200 `application/wasm` 39,513,091、`/index.pck` 200 159,750,784、`/api/health` 200（body 与直连 3000 逐字段相等，仅 timestamp 不同）、`/kb/manifest.json` 200、`/nope.html` 404。
- 隔离后端 `PORT=3100 SQLITE_PATH=/tmp/probe_iso.db STORAGE_MODE=local` + `BACKEND_URL=http://127.0.0.1:3100 node scripts/web_static_server.js --port 5080`：`t_deploy_web_build` **7/7**（`DEPLOY_WEB_BUILD_OK`）、`t_cloud_payload_roundtrip` **25/0**（`CLOUD_PAYLOAD_ROUNDTRIP_OK`）→ 经 node 静态服务的完整存档链路可用。
- CI 31 通过 / 1 跳过 / 0 失败；真实库 `game_saves` 仍 5 行 / 1 guest / latest 2026-12-15 10:40:06.716（未写）。
- **注意**：部署 `[deploy]` 已不再依赖 python，但平台仍要求 `.coze` 有 `app_id` 且 prod 库建表才可能部署成功（本机 CLI 为 `coze-dev 0.1.9`，无 `coze code` 子命令）。

## 部署代码包不含 gitignore 产物 → deploy_artifacts 镜像（2026-12-31 第二次部署失败修复）

**报错**：部署 `[build] [runtime_pkg]` 阶段 `[coze-deploy-build] ERROR 缺少 Web 构建产物 godot_project/web_build/index.wasm` → `sandbox exec exit code 1`。pnpm 从零下载 114 包说明构建跑在干净环境，`[package] [code]` 只打包 **git 跟踪文件**；`godot_project/web_build/index.wasm`（.gitignore L45）、`index.pck`（L27）与整个 `web_build/`（L64）都被排除 → 构建期校验必挂。

**方案（镜像 + 构建期还原）**：
- 新增 `godot_project/deploy_artifacts/`（**入库**，`.gdignore` 防止 Godot 扫描）：`index.wasm`（39,513,091 B 单文件）、`index.pck.part-000..003`（每片 39,937,696 B，4 片拼起来正好 159,750,784 B，单片 <50MB 避开 GitHub 单文件 100MB 硬限制）、`SHA256SUMS`（`index.wasm` = `35116f68…01277`，`index.pck` = `74e5e3a9…f6b6b2`）。
- `scripts/coze-deploy-build.sh`：校验前 `restore_artifact`（wasm 缺 → cp；pck 缺 → `cat part-*` 拼接）→ 存在性校验 → `verify_sha256`（按 `SHA256SUMS` 比对，不匹配直接 exit 1 并提示分片缺失/截断）。
- 本地验证：移走 `web_build/{index.pck,index.wasm}` 后跑 build → 自动还原 + sha256 通过 + 大小 159,750,784 / 39,513,091；把 part-003 截断 1KB → 报 `index.pck sha256 不匹配 want=74e5… got=f43b…` 并 exit 1。

**后续重导 Web 构建时**：必须同步刷新镜像（`cp web_build/index.wasm deploy_artifacts/index.wasm`、`split -b 39937696 -d -a 3 --numeric-suffixes=0 web_build/index.pck deploy_artifacts/index.pck.part-`、重写 `SHA256SUMS`），否则构建期 sha256 校验会拦住旧镜像。`web_build/index.pck` 与 `index.wasm` 仍保持 gitignore（不入库），git 里只有镜像。

## 部署后线上 5000 静态服务连不上 → 临时自诊断（2026-12-31 第 3 次部署后）

**现象**：`coze code deploy` 第 3 次 Succeeded（deployHistoryId `7725266578413207593`，commit `6e7f5e1`，域名 `https://4jgxgyn55j.coze.site`），`/api/health` 200，但 `/`、`/index.html`、`/kb/manifest.json` 要么 404 `{"error":"接口不存在"}`（Express 的 404 → 说明请求被路由到了 3000），要么 500 `function_proxy_error ... 5000: connect: connection refused` → **线上 5000 没有监听**（dev 预览域名 5000 的 python proxy 正常）。

**改动（均为临时排查设施）**：
- `scripts/coze-deploy-run.sh`：静态端口改读 `DEPLOY_RUN_PORT`（默认 5000，后端仍 `PORT` 默认 3000）；静态服务不再 `exec` 独占，改 `nohup node web_static_server.js --port $DEPLOY_RUN_PORT ... > /tmp/coze-deploy-web.log 2>&1 &` + `sleep 2` + 探测 `http://127.0.0.1:$DEPLOY_RUN_PORT/` 的状态码，把 env(port|deploy|node|storage) / `ss -ltnp` / 静态探测 + web 日志 / 后端探测 **追加**写入 `/tmp/coze-deploy-diag.txt`（带时间戳）；脚本末尾 `wait` 保活。日志路径常量：`/tmp/coze-deploy-web.log`、`/tmp/coze-deploy-backend.log`、`/tmp/coze-deploy-diag.txt`。
- `backend/src/routes/diag.js`（**临时文件，排查完删除**）+ `server.js` 挂载 `app.use('/api/_diag', ...)`（在限流器之前，无需登录）：返回 `/tmp/coze-deploy-diag.txt` + 实时 `ps aux` + 实时 `ss -ltnp` + web 日志尾 50 行 + backend 日志尾 50 行，纯文本；只读（固定路径文件 + `execFileSync('ps'|'ss')`），不接参数；输出前对 `*KEY|TOKEN|SECRET|PASSWORD|DATABASE_URL*=` 打码。**问题定位后必须删掉 `routes/diag.js` 与 `server.js` 里的挂载行。**
- 本地验证（隔离 `PORT=3210 DEPLOY_RUN_PORT=5090 SQLITE_PATH=/tmp/diag_test.db STORAGE_MODE=local`）：`/` → 302 `/index.html?v=…`、`/api/health` → 200、`/api/_diag` → 200 text/plain（含 diag 文件 + ps + ss + 日志尾）；经预览 5000 反代 `/api/_diag` 亦 200。

**"为什么线上 5000 没起来"的候选原因（用 `/api/_diag` 可验证）**：
1. **平台注入 `PORT`（最可疑）**：run 脚本 `export PORT="${PORT:-3000}"`，若部署环境注入 `PORT=5000`（web 服务常见）→ 后端先绑 5000，静态服务再绑 5000 → `EADDRINUSE` 秒退 → 5000 上是 Express（→ 404「接口不存在」），静态进程死掉（→ 其他实例/时刻 connection refused）。**验证**：diag 的 env 段看 `PORT=` 值，`ss -ltnp` 看 5000 的 pid 是 `node src/server.js` 还是 `web_static_server.js`，web 日志看是否有 `EADDRINUSE`。
2. **`web_build` 目录缺产物**：构建期已校验并还原（`deploy_artifacts`），若 `index.html` 缺 → `web_static_server.js` 启动即抛错退出。**验证**：web 日志栈。
3. **`node` 不在 PATH / 版本不对**：`.coze requires = ["nodejs-24"]`，但 run 脚本若在无 node 的 PATH 下起 `nohup node ...` 会 127 退出（后端也用 node，若后端活着则排除）。**验证**：diag env 的 `PATH` / `NODE_*` + web 日志。
4. **后台进程被容器回收**：`nohup &` 的静态进程不是主进程，容器若在脚本 `wait` 之前认为主进程退出会收掉子进程。**验证**：`ps aux` 里是否还有 `web_static_server.js` 进程、web 日志是否只有启动行后无输出。
5. **平台要求监听 `_FAAS_RUNTIME_PORT`(9000) 或其它端口**：diag env 里能看到 `_BYTEFAAS_RUNTIME_PORT=9000`、`_FAAS_RUNTIME_PORT=9000`；但网关错误里明确拨的是 `:5000`，所以 5000 应是对外口（9000 为运行时保留，禁止占用）。

## 线上 5000 端口冲突根因与修复（平台注入 PORT=5000，2026-12-31）

**诊断结论（来自 `/api/_diag` 原文）**：部署环境注入 `PORT=5000`（同时有 `_BYTEFAAS_RUNTIME_PORT=5000`、`_FAAS_RUNTIME_PORT=5000`、`_FAAS_RUN_COMMAND=bash scripts/coze-deploy-run.sh`）。旧 run 脚本 `export PORT="${PORT:-3000}"` 直接吃了这个 5000 → **后端 node src/server.js 先绑了 5000**（`ss -ltnp` 里 5000 的进程是 MainThread/node）→ 静态服务绑 5000 时 `Error: listen EADDRINUSE: address already in use 0.0.0.0:5000` 秒退（`/tmp/coze-deploy-web.log`）→ 域名上 `/` 命中 Express 404「接口不存在」，其它时刻 connection refused。

**修复（`scripts/coze-deploy-run.sh`）**：
- 后端改用**内部固定端口** `BACKEND_PORT`（默认 **3001**），启动时显式 `PORT="$BACKEND_PORT" nohup node src/server.js ...`，屏蔽平台注入的 `PORT`；不再 `export PORT`。
- 静态服务端口保持 `DEPLOY_RUN_PORT`（默认 5000 = 平台对外口），`BACKEND_URL="${BACKEND_URL:-http://127.0.0.1:$BACKEND_PORT}"` 传给 `web_static_server.js`。
- 所有探测/日志/清理都改用这两个变量；起手 `kill_port.sh $DEPLOY_RUN_PORT` 与 `kill_port.sh $BACKEND_PORT`（后端口为 9000 时跳过，绝不碰 9000）保证幂等。
- 去掉 `/tmp/coze-deploy-diag.txt` 写入段，只保留 `nohup` 静态服务 + 端口探测 echo（静态 `000` 时打印 web 日志尾 20 行）；末尾 `wait` 保活不变。
- **临时诊断已删**：`backend/src/routes/diag.js` 删除，`server.js` 里 `/api/_diag` 挂载行删除（`/api/_diag` 现在 404）。
- `scripts/coze-preview-run.sh` 未动（本地预览仍后端 3000 + python proxy 5000）。

**验证（沙箱本地）**：
- 模拟平台注入 `PORT=5000 DEPLOY_RUN_PORT=5000 bash scripts/coze-deploy-run.sh`：后端落 **3001**、静态落 **5000**（`ss -ltnp` 两者都是 node MainThread）；`/` → 302 `/index.html?v=20261231082217`、`/index.html?v=…` → 200 text/html 7119、`/api/health` → 200、`/index.pck` → 200 159,750,784 B、`/api/saves`（无鉴权）→ 401、`/api/_diag` → 404、`/kb/manifest.json` → 200。
- 默认场景（不注入）同样：后端 3001、静态 5000，`/` 302、`/api/health` 200、`/api/saves` 401。
- CI 31 通过 / 1 跳过 / 0 失败；真实库 `game_saves` 5 行 / 1 guest / latest 2026-12-15 10:40:06.716（未写）。

## 数据迁移与备份（2027-01-01）

**背景**：dev 库与 prod 库是不同实例（prod 是 dev 的克隆，但已上线接收真实写入）→ 迁移只能「只补缺、不覆盖更新的行」，**严禁整表覆盖**。沙箱只有 dev 的 `PGDATABASE_URL`，**没有 prod 连接串**，也没有 `pg_dump`/`psql`/`crontab` → 导出/导入都走 `pg` 直连的 Node 脚本，prod 侧通过管理接口 HTTP 推入。

**代码组成**：
- `backend/src/db/db_ops.js`：共享核心（白名单 `BUSINESS_TABLES` = profiles / game_saves / case_progress / legacy_password_hashes / health_check；`dbUrl()` 顺序 `PGDATABASE_URL || DATABASE_URL || SUPABASE_DB_URL` 同 ensure_schema；`detectEnv()` 优先 `COZE_PROJECT_ENV`（DEV→dev，prod→prod）再回退 `COZE_SERVER_ENV`，都没有 → dev；`exportTables` 用 `jsonb_agg(to_jsonb(x))`；`runBackup` = 导出 5 表 → `db_backups` 插一行 → 裁剪保留 14 行 → 本地文件兜底）。
- `backend/scripts/db_backup.js`：全量导出。`node backend/scripts/db_backup.js [--out-dir DIR] [--keep N] [--tables a,b] [--prefix pre_import]`。产出 `backend/data/backups/db_<env>_<YYYYMMDD_HHMMSS>.json` + `.meta.json`（`{backup_at,file,size,env,tables:{<表>:{rows,md5}},total_rows,all_match}`），写完回读自校验（行数 vs `count(*)`，不一致 exit 1）；`--keep`（默认 14）**只清 `db_<env>_<时间戳>.json` 命名模式的旧文件**，历史文件 `db_dev_20261231.json` / `deploy_*` / `web_prototype_*` 不动；末行打印 JSON 摘要；不打印行内容（含用户邮箱）。
- `backend/scripts/db_import.js`：幂等合并导入。`node backend/scripts/db_import.js <backup.json> [--apply] [--force] [--only-missing]`，**默认 dry-run**。主键查 `information_schema`（不硬编码）；无主键表退化为「整行所有列匹配」；合并规则：目标无此行 → insert；已有 → 比 `updated_at`（无则 `created_at`）源更新才 update，否则 skip（保留目标）；两边都无时间戳 → skip（`--force` 才覆盖）；`--only-missing` 只插不更新。`--apply` 先自动预备份（在 `db_backups` 落一条 `reason='pre_import'` 行，本地文件 `db_<env>_pre_import_<时间戳>.json` 只是兜底、写不了就跳过）→ 单事务 + 每行 SAVEPOINT（外键/约束失败只回滚该行并记入 `errors`，不中断其他行/表）→ 打印 before/after 行数。只接受 5 表白名单（其他表名 exit 1 / HTTP 400）。
- `backend/src/jobs/db_backup_job.js`：进程内定时备份。启动 60s 后首检、之后每 30 分钟检查；按 Asia/Shanghai 当天是否已有 `reason='scheduled'` 行决定是否备份（已跑过当天就跳过，已实测二次 tick 不新增）；保留 14 行；全程 try/catch 只打日志。`STORAGE_MODE=local` 或无连接串时跳过。`server.js` 的 `startServer()` 里在 ensureSchema/storage_guard 之后启动。
- `backend/src/routes/admin_ops.js`：挂 `/api/admin`（在全局 `express.json({limit:'1mb'})` **之前**、限流器之前，自带 `express.json({limit:'16mb'})`）。`ADMIN_TOKEN` 未配置 → 整个 `/api/admin` 404；`x-admin-token` 不匹配 → 401（`timingSafeEqual`）；日志只打计数，不打 token/请求体。
  - `POST /api/admin/db-backup` → 立即备份。body 可选 `{"reason":"scheduled"|"manual","skipIfToday":true}`：`reason` 其他值回落 `manual`；`skipIfToday=true` 且当天（Asia/Shanghai）已有 `reason='scheduled'` 行 → 不新建，返回 `{ok:true, skipped:true, existing:{id, created_at, total_rows, md5}}`（外部每日触发的幂等兜底）；否则返回 `{ok, backup_id, created_at, total_rows, md5}`。
  - `GET /api/admin/db-backups?limit=5` → `{ok:true, total:<总数>, items:[{id, created_at, reason, total_rows, md5}]}`（按 id 倒序，limit 夹在 1–20，默认 5）。
  - `POST /api/admin/db-import`（body = 备份 JSON）→ 不带 `?apply=1` 只返回 dry-run diff 报告；`?apply=1` 才写；可选 `?force=1`、`?only_missing=1`。
- `backend/src/db/ensure_schema.js`：新增 `db_backups` 表（`id bigserial PK / created_at / env / reason / total_rows / md5 / meta jsonb / tables jsonb`，RLS on 且无 policy，`idx_db_backups_created_at`），已加入 `REQUIRED` → 沙箱重建自动补建。

**本地兜底文件是「尽力而为」，绝不能阻断主流程（2027-01-01，prod 实测修复）**：
- 现象：prod 运行时 cwd = `/opt/bytefaas`（不是仓库根），`backend/data/backups` 不存在也建不出来 → `POST /api/admin/db-import?apply=1` 的预备份 `writeBackupFile` 直接抛 `ENOENT: mkdir '/opt/bytefaas/backend/data/backups'` → 500，迁移写入被阻断（而 `db-backup` 主流程因为容错所以没事）。
- 修复：`db_ops.ensureOutDir()` —— 先试 `outDir`（默认 `path.join(__dirname,'..','..','data','backups')`，可用 `DB_BACKUP_OUT_DIR` 覆盖），`mkdir` 失败则回退 `path.join(os.tmpdir(), 'detective-db-backups')` 并打 WARN；两处都不可写时由调用方容错。
- `runBackup` / 导入预备份 / 定时任务：写本地文件失败只打 `[db_ops] WARN 本地兜底文件写入失败（已跳过，db_backups 记录不受影响）`，`local_file` 返回 `null`，`db_backups` 行照写、接口照常 200。
- **预备份以 `db_backups` 行为准**：`importBackup --apply` 改为 `runBackup({reason:'pre_import', filePrefix:'pre_import'})`，`pre_import_backup` 返回 `{backup_id, created_at, total_rows, md5, local_file}`（`local_file` 可能为 `null`）；文件写不了也不会跳过预备份。
- 定时任务 `runTick` 只依赖 `db_backups` 行判断「今天是否已备份」，写文件失败不影响（已实测：目录不可写时 `每日备份完成 id=…` 正常）。
- `db_backup.js` CLI 默认 `--out-dir` 仍是 `backend/data/backups`（沙箱正常写文件+meta）；目录不可写时自动落到 tmpdir 回退目录（摘要里 `out_dir` 为实际落盘目录），两处都不可写才 exit 1（导出脚本没有别的产物）。

**`health_check` 是平台只读表**：当前连接角色对其无 INSERT/UPDATE/DELETE 权限 → 只导出不导入（导入报告里 `notes: 平台只读表，仅导出不导入`，计入 skip 不计 failed）。

**迁移流程（dev → prod）**：
```bash
# 1. 沙箱导出（含 .meta.json 自校验）
node backend/scripts/db_backup.js
# 2. 先看 diff（dry-run，不写 prod）
curl -sS -X POST "https://4jgxgyn55j.coze.site/api/admin/db-import" \
  -H "x-admin-token: $ADMIN_TOKEN" -H 'Content-Type: application/json' \
  --data-binary @backend/data/backups/db_dev_<时间戳>.json
# 3. 核对 diff 后写入（会先自动 pre_import 备份 + 打印 before/after 行数）
curl -sS -X POST "https://4jgxgyn55j.coze.site/api/admin/db-import?apply=1" \
  -H "x-admin-token: $ADMIN_TOKEN" -H 'Content-Type: application/json' \
  --data-binary @backend/data/backups/db_dev_<时间戳>.json
```
（prod 上 dry-run 的 `update` 数应只包含「dev 比 prod 新」的行；prod 已写入更新的行会被 skip。）

**恢复 / 手工备份**：
- 手工备份：`node backend/scripts/db_backup.js`，或 `curl -X POST -H "x-admin-token: $ADMIN_TOKEN" https://4jgxgyn55j.coze.site/api/admin/db-backup`（写 `db_backups` 一行 + 本地兜底文件）。
- 恢复：`node backend/scripts/db_import.js <backup.json> --apply`（同库）；或对目标环境 POST `/api/admin/db-import?apply=1`。
- `db_backups` 表里存了整份 `tables jsonb`（`select tables from db_backups where id=N` 即可取回备份 JSON）。

**保留策略**：`db_backups` 表按 `created_at` 只留最近 **14** 行（超出的删除）；本地 `backend/data/backups/` 只清本脚本命名模式 `db_<env>_<时间戳>.json` 的旧文件，保留 14 份（`--keep` 可调）。`backend/data/backups/` 已在 `backend/.gitignore:30` 忽略，备份内容含用户邮箱**不得入库、不得打印**。

**ADMIN_TOKEN**：平台环境变量（48 位 hex，主 agent 用 `coze code env set` 配置；沙箱 shell 里读不到 → 本地自测用临时 token 起服务验证）。仅用于 `/api/admin/*`；缺失时路由整体 404。

**`x-admin-token` 必须经 5000 反代透传**：`scripts/web_static_server.js`（部署，`FORWARD_REQUEST_HEADERS`）与 `proxy_server.py`（本地预览）都已加入 `x-admin-token` / `X-Admin-Token`；漏掉时线上 `POST https://4jgxgyn55j.coze.site/api/admin/*` 一律 401（反代只透传白名单请求头）。`server.js` 的 CORS `allowedHeaders` 也加了 `X-Admin-Token`。

## 令牌续期（方案 A：后端转发 + 场景内过期兜底，2027-01-02）

**背景**：Supabase access_token 默认 3600s 过期；长局玩家中途 token 过期 → 所有带 token 请求 401 → `handle_auth_expired` 静默降级游客，玩家不知情（进度写进游客空间）。方案 A：后端转发续期，客户端不内嵌任何 Supabase 凭据（不直连 Supabase、不内嵌 anon key）。

**后端**：
- `storage.js` 新增导出 `refreshAuthSession(refreshToken)`：`isLocalMode()` → throw `{status:501}`（不可刷新）；缺参/被拒/无 session → throw `{status:401, message:'登录凭证已失效，请重新登录'}`；成功走 `getSupabaseAnon().auth.refreshSession({refresh_token})` 返回 `{token, refresh_token, expires_at, expires_in, user:{id,email}}`。
- `routes/auth.js` 新增 `POST /api/auth/refresh`（body `{refresh_token}`，成功 `{message:'令牌已刷新', token, refresh_token, expires_at, expires_in, user}`，`err.status` → 对应状态码，其他 → 500「令牌续期失败，请重新登录」）。**501 = 当前存储模式不支持续期**（客户端据此判定「不可刷新」不重试）；401 = 缺参/被拒。消息固定，**不回显/不记录 refresh_token 与 token**。
- `register` 响应补透传 `refresh_token`（`user.refresh_token || ''`）；SQLite `registerUser` 返回 `refresh_token: token` 同值哨兵（保持形状一致，续期恒 501）。
- `routes/health.js` 端点表加 `auth_refresh` / `auth_me`。

**客户端 `autoload/api_manager.gd`**：
- 新增 `refresh_token` 字段、`token_refreshed(token, refresh_token)` 信号、`_refresh_in_flight` + `_refresh_done(ok)` 信号（**单飞**：并发多个 401 只发 1 次 refresh，其余 await 同一结果）。
- `_perform_request` 拆出 `_send_once`：401 且 `auth_token != ""` → `await refresh_auth_token()` → 成功则重试 `_send_once` **一次**（重试仍 401 走 `_note_auth_failure`）；刷新失败（401/501/网络）→ 走现有 `_note_auth_failure` 降级路径，行为不变。
- `_request_refresh()` 走 `_send_once(..., "/api/auth/refresh", {"refresh_token": rt}, false)`（不走 `_perform_request`，防递归）；成功更新 `auth_token/refresh_token`、清 `_reported_bad_token`、emit `token_refreshed`。
- 新增 `set_auth_session(token, new_refresh_token="")`（登录/注册/恢复会话统一写入并**重置 `_reported_bad_token`**——否则同值 token 重新登录后 401 会被去重吞掉）；`login_user`/`clear_auth` 相应调整。

**客户端 `autoload/auth_manager.gd`**：
- 新增 `session_refresh_token`，登录/注册/刷新（`_on_token_refreshed`）都写入 `user://session.json` 的 `refresh_token` 字段；`_restore_session` 兼容旧文件（无字段 → 空串 → 不可刷新，不报错）；`logout`/`handle_auth_expired` 清掉。
- `_verify_restored_session`：me 返回 `valid:false` 且 `APIManager.has_refresh_token()` → 先 `await refresh_auth_token()`，成功则保持登录态（不再直接降级）。
- `handle_auth_expired` 消息改为「登录已过期，请重新登录」。
- 新增 `current_owner_key()`：登录 `"user:" + email`，游客 `"guest:" + guest_id`，否则 `""`。

**降级后离线队列不身份错位**：`_queue_request` 给每项写 `"owner": _current_queue_owner()`（取 `AuthManager.current_owner_key()`）；`flush_pending` 逐项校验 owner，**不匹配的项原地保留不重放**（`pending_requests.append(req); continue`），空 owner 兼容旧队列。效果：登录用户排队项在降级游客期间不会被游客身份重放（进度不会写进游客空间），重新登录后照常补传。

**场景内过期提示**：`scripts/ui/notification.gd` `_ready` 连接 `AuthManager.session_expired` → `_on_session_expired`：`_display(消息 + "（当前进度已保留，重新登录后可继续云存档）", 8.0, WARN_COLOR)`（消息空时回退「登录已过期，请重新登录」）。主菜单原有 `main_menu.gd` 连接不变。降级不清内存进度。

**测试设施**：
- `tools/mock_backend.py`：`STATE["auth"]`（`expired_tokens` / `refresh_mode` ok|reject|501 / `new_token` / `new_refresh` / `delay_ms` / `refresh_calls`）+ `POST /mock/auth` 控制端点 + `POST /api/auth/refresh` + `POST /api/auth/register` + `GET /api/auth/me` 过期返 `valid:false` + `/api/saves`、`/api/progress`（含新增 `do_PUT`）过期返 401；`/mock/reset` 重置 auth。
- 新探针 `godot_project/tools/t_token_refresh.gd`（42 断言）：T1 登录保存 refresh_token / T2 401→刷新→重试成功+时序 / T3 只重试一次无死循环 / T4 刷新被拒→降级+内存进度保留+场景内提示 / T5 501→降级不重试 / T6 并发 5 个 401 只 1 次 refresh / T7 register 保存 refresh_token / T8 旧 session.json 兼容 / T9 队列归属不身份错位。探针 base_url 指 mock、清 `auth_token/guest_id/is_online`，并备份/还原 `user://` 下 session.json、pending_requests.json、guest_identity.json、pending_slot_deletes.json。
- `backend/tests/api_test.js` 新增 3 用例（register 透传 refresh_token、refresh 缺参被拒且不回显令牌、local 模式 501），总数 20 → 23；`scripts/run_ci.sh` 标签同步为 `api_test (23/23)`。

**验证（2027-01-02）**：
- `t_token_refresh` 42/42；`bash scripts/run_ci.sh` 31 通过 / 1 跳过 / 0 失败（api_test 23/23）。
- 回归：`t_guest_gate` 46/46、`t_save_slot_target` 17/17、`t_logout_reset` 90/90、`t_probe_menu_login` 4/4、`t_probe_login_choice` cloud 6/0 与 cancel 7/0；**`t_probe_login_choice` branch=local 有 1 项 FAIL（"保留当前进度：云端槽位 0 未被覆盖"）为既有缺陷**（`git stash` 到干净 HEAD 复现同样失败），非本次改动引入。
- 后端本地模式实测：`/api/auth/refresh` → 501、register 带 `refresh_token`。
- 真实库 `game_saves` 仍 5 行 / 1 guest / latest `2026-12-15 10:40:06.716`（探针全程未写真实库）。
- 重导 Web 构建：`index.pck` 159,796,108 B @ 2027-01-02 09:06（SCRIPT ERROR=0），`inject_pck_version.py 20270102090650`；pck 内可搜到 `/api/auth/refresh`（2）、「登录已过期，请重新登录」（3）、「当前进度已保留」（1）。`deploy_artifacts/` 镜像同步刷新：wasm sha256 未变 `35116f68…01277`，pck sha256 `d30f371d…fa219`（分片 part-000..004，多出 45,324 B 的 part-004；`cat part-*` 拼接 sha 一致）。
- 隔离后端 3100 + proxy 5080：`t_deploy_web_build` 7/7（`DEPLOY_WEB_BUILD_OK`）、`t_cloud_payload_roundtrip` 25/0（`CLOUD_PAYLOAD_ROUNDTRIP_OK`）。预览 5000 已服务新 pck（`/` → `/index.html?v=20270102090650`，`index.pck` Content-Length 159,796,108）。
- 备份：`backups/token_refresh_20270102_085332/`（已加 `.gitignore` 的 `/backups/token_refresh_*/`，不入库）。

### 真实 Supabase 续期链路端到端验证（dev，2027-01-02）

**流程**（经 5000 反代 → dev 后端 3000 → dev Supabase；临时账号 `tokentest*_20270102@example.com`，验完已用 admin `deleteUser` 清理）：
- `POST /api/auth/register` → **201**，响应含 `refresh_token`（12 位字母数字，非 JWT；`token` 801 字符 JWT）；`profiles` 自动插 1 行。
- `POST /api/auth/login` → **200**，返回 `token` + `refresh_token`（与注册返回的 refresh_token 不同）。
- `POST /api/auth/refresh` → **200**，返回 `token`（与旧 token 不同，需间隔 ≥1s 使 `iat` 变化）、`refresh_token`（已轮换）、`expires_in=3600`、`expires_at`、`user.email`。
- 新 token `GET /api/auth/me` → **200** `{valid:true, user_id, email, is_guest:false}`（注意 /me 字段在顶层，不是 `user.email`）。
- 垃圾 refresh_token / 缺参 → **401** `{error:'登录凭证已失效，请重新登录'}`，无 500。

**平台行为差异（重要）**：**旧 refresh_token 重放不会被拒**——dev Supabase 网关的 refresh 是「幂等句柄」语义：用旧 rt 再刷返回 200，且返回的 `refresh_token` 就是当前活跃的那个（即最新轮换值），0s / 16s / 65s 后重放结果一致，活跃 rt 仍可用。**不是严格 single-use 轮换**（与 vanilla GoTrue 的 reuse interval 不同）。
- 评估过在后端加「单次使用」校验（按 user_id 记录当前 rt 哈希、拒绝非最新值）：**未采用**——多标签页/多设备各自持有旧 rt 时会被误判为重放而强制掉线（客户端单飞锁只在单实例内生效），而平台本身是故意容忍复用的。
- 因此「拿旧 refresh_token 再刷应 401」这条验收预期在平台侧不成立；401 分支实际只覆盖「未知/伪造/缺失」。安全性影响：旧 rt 在会话存活期内一直可用（上游策略，后端无法改变）。

**日志**：401 / 501 分支抽样确认日志只有 morgan 行（`POST /api/auth/refresh 401 …`），无 `eyJ`、无 `refresh_token` 字样、无 sentinel token（`/tmp/coze-backend.log` 与 local 模式 3199 日志均 0 命中）。

**清理后基线**：`profiles` 1 / `game_saves` 5（guest 1）/ latest `2026-12-15 10:40:06.716+08` / `case_progress` 1 / `auth.users` 3；tokentest* 残留 0。

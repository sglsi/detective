# SimHei 字体替换方案

## 0. 问题定性

`godot_project/assets/fonts/simhei.ttf`（9.3 MB）经名称表读取确认：

```
Copyright: © Beijing ZhongYi Electronics Co., 1995-2005, All rights reserved
Trademark: Trademark of ZHONGYI Electronic Co., Beijing
License:   Microsoft supplied font. You may use this font to create, display,
           and print content as permitted by the license terms of the Microsoft
           product, service, or content.
```

这是微软随 Windows 分发的商用字体（中易中标电子），**不允许再分发**。它当前被提交在公开仓库中，任何人可下载，且被打包进游戏产物。这属于确定性授权瑕疵，与是否添加 LICENSE 无关，需优先处理。

## 1. 引用点全量清单

已扫描仓库内 1,002 个文本文件（`.gd` / `.tscn` / `.tres` / `.import` / `.py` / `.md` / `.json` / `.html` 等），SimHei 引用共 **7 个文件、14 处**：

### 1.1 运行时（必须改，影响游戏产物）

| 文件 | 行 | 内容 | 处理 |
|---|---|---|---|
| `godot_project/project.godot` | 68 | `theme/custom_font="res://assets/fonts/simhei.ttf"` | 改为 OFL 字体路径 |

这是**全局主题字体**，`[gui]` 段的 `theme/custom_font` 对整个项目生效。已确认：

- 没有任何 `.tscn` / `.tres` 通过 `theme_override_fonts` 单独覆盖字体
- 没有使用 `SystemFont` 资源
- `godot_project/assets/fonts/` 目录下只有 `simhei.ttf` 一个文件，且**未提交 `.import` 文件**

因此只需改这一行，全局字体即完成切换。

### 1.2 开发工具（不影响产物，但需同步）

| 文件 | 行 | 引用 |
|---|---|---|
| `godot_project/tools/draw_human_skeleton.py` | 14, 15 | `assets/fonts/simhei.ttf`、`C:/Windows/Fonts/simhei.ttf` |
| `godot_project/tools/verify_human_web.py` | 124, 125 | `C:/Windows/Fonts/simhei.ttf`、`assets/fonts/simhei.ttf` |
| `godot_project/tools/gen_anchor_calibration.py` | 70, 71 | `C:/Windows/Fonts/msyh.ttc`、`C:/Windows/Fonts/simhei.ttf` |
| `godot_project/tools/gen_zoom_before_after.py` | 44, 45 | `C:/Windows/Fonts/msyh.ttc`、`simhei.ttf`、`msyhbd.ttc` |
| `godot_project/tools/calibrate_messenger_v2.py` | 42, 43 | `C:/Windows/Fonts/simhei.ttf` ×2 |
| `prototype_scene6_web/tools/annotate_room_from_door.py` | 17, 18 | `C:/Windows/Fonts/simhei.ttf` ×2 |

说明：指向 `C:/Windows/Fonts/` 的路径是**本机系统字体**，不随仓库分发，本身不构成侵权，但会导致换机后工具失效。建议统一改为「优先用仓库内 OFL 字体，找不到再回退系统字体」。

同时注意这些工具还引用了 `msyh.ttc`（微软雅黑）与 `msyhbd.ttc`，同属不可再分发的商业字体 —— 只要不提交进仓库就无问题，但**不要把它们的输出作为字体文件打包**。

## 2. 替换字体选型

全部为 SIL Open Font License 1.1，可商用、可嵌入、可再分发。

| 字体 | 许可 | 风格适配 | 全量体积 | 建议用途 |
|---|---|---|---|---|
| **思源宋体 / Source Han Serif SC** | OFL 1.1 | 衬线，维多利亚时代印刷感 | ~10 MB | 标题、信件、UI 主视觉 ⭐ |
| **思源黑体 / Source Han Sans SC** | OFL 1.1 | 无衬线，与 SimHei 最接近 | ~10 MB | UI 正文、HUD |
| **霞鹜文楷 LXGW WenKai** | OFL 1.1 | 楷体，手写叙事感 | ~18 MB | 旁白、日记、证词 |
| **得意黑 Smiley Sans** | OFL 1.1 | 斜切现代，不适合本作 | ~4 MB | 不推荐 |

**推荐组合**：正文用 **思源黑体**（与现有排版度量最接近，替换后不易错位），标题用 **思源宋体** 增强年代感。若只想改一处、最小改动，单用思源黑体即可。

> 注意体积：SimHei 是 9.3 MB，思源全量约 10 MB，直接替换对包体影响很小。若在意体积，见 §3 子集化。

## 3. 执行步骤

### 3.1 下载字体

从官方仓库获取（不要从第三方镜像站下载，避免被替换或注入）：

```bash
# 思源黑体（Adobe 官方 Release）
# https://github.com/adobe-fonts/source-han-sans/releases
# 取 SourceHanSansSC.zip → SourceHanSansSC-Regular.otf

# 思源宋体
# https://github.com/adobe-fonts/source-han-serif/releases
# 取 SourceHanSerifSC.zip → SourceHanSerifSC-Regular.otf

# 霞鹜文楷
# https://github.com/lxgw/LxgwWenKai/releases
```

### 3.2 （可选）子集化，把 10 MB 压到 1–2 MB

只保留游戏实际用到的字形。先把仓库里所有中文字符抽出来：

```bash
cd /path/to/detective
grep -rhoP '[\x{4e00}-\x{9fff}\x{3000}-\x{303f}\x{ff00}-\x{ffef}]' \
  --include='*.gd' --include='*.tscn' --include='*.tres' \
  --include='*.json' --include='*.md' --include='*.txt' . \
  | tr -d '\n' | fold -w1 | sort -u | tr -d '\n' > /tmp/glyphs.txt

wc -m /tmp/glyphs.txt   # 看看用到多少个字
```

再子集化（需要 `pip install fonttools`）：

```bash
pyftsubset SourceHanSansSC-Regular.otf \
  --text-file=/tmp/glyphs.txt \
  --unicodes=U+0020-007E,U+00A0-00FF,U+2000-206F,U+3000-303F,U+FF00-FFEF \
  --layout-features='*' \
  --output-file=GameSans-Regular.otf
```

⚠️ **OFL 的保留字体名（RFN）要求**：子集化属于「修改」，修改后的字体不能再使用原字体名。所以输出文件名必须改掉（如上例 `GameSans-Regular.otf`），不能仍叫 `SourceHanSansSC`。

### 3.3 落地文件

```
godot_project/assets/fonts/
├── GameSans-Regular.otf      ← 替换 simhei.ttf
├── GameSerif-Regular.otf     ← 可选，标题用
├── OFL.txt                   ← 必须随附，OFL 要求
└── README.md                 ← 记录来源 URL、版本、是否子集化、RFN 改名说明
```

`OFL.txt` 内容为对应字体发布包中的 `LICENSE` 原文，**不要改写**。

### 3.4 改 `project.godot`

```diff
 [gui]

-theme/custom_font="res://assets/fonts/simhei.ttf"
+theme/custom_font="res://assets/fonts/GameSans-Regular.otf"
```

### 3.5 删除原字体

```bash
git rm godot_project/assets/fonts/simhei.ttf
git commit -m "chore(assets): 用 OFL 授权字体替换不可再分发的 SimHei"
```

### 3.6 同步 6 个工具脚本

把「仓库内字体优先、系统字体兜底」的顺序统一：

```python
FONT_CANDIDATES = [
    Path("assets/fonts/GameSans-Regular.otf"),   # 仓库内 OFL 字体，优先
    Path("C:/Windows/Fonts/msyh.ttc"),           # 本机兜底，不分发
    Path("C:/Windows/Fonts/simhei.ttf"),
]
```

改动点：`draw_human_skeleton.py:14`、`verify_human_web.py:124`、`gen_anchor_calibration.py:71`、`gen_zoom_before_after.py:44`、`calibrate_messenger_v2.py:42`、`annotate_room_from_door.py:17`。

## 4. 必须处理：Git 历史

**仅在新提交中删除文件是不够的** —— 历史提交里仍有这个 9.3 MB 字体，任何人都能 `git log` 取回，公开仓库等于持续分发。

两种做法：

### 方案 A：重写历史（推荐，仓库是单人维护，风险低）

```bash
pip install git-filter-repo
git filter-repo --path godot_project/assets/fonts/simhei.ttf --invert-paths
git push --force --all
git push --force --tags
```

注意事项：

- 这会重写全部提交哈希，**所有已有的 clone / fork 都会失效**，需重新 clone
- 本仓库有 5 个分支，确认无未推送的本地提交
- 仓库约 397 MB，重写耗时较长；可顺手用 `git filter-repo --strip-blobs-bigger-than 5M` 一起清理 `godot_project/assets/audio/bgm/*.wav` 等大文件（那 200 MB BGM 更适合走 Git LFS）
- 强制推送后，GitHub 上旧的 commit 仍可能通过缓存 URL 访问一段时间，必要时联系 GitHub Support 清理

### 方案 B：不重写历史，但接受风险

若担心重写破坏引用，可保留历史，但需认识到：字体仍在公开历史中可被下载，法律风险并未消除，只是不再出现在最新版本里。**不建议**用于对外发布的产品仓库。

## 5. 验收清单

- [ ] `grep -ri simhei` 在仓库内无结果
- [ ] `godot_project/assets/fonts/` 下只有 OFL 字体 + `OFL.txt` + `README.md`
- [ ] `project.godot` 的 `theme/custom_font` 指向新字体
- [ ] Godot 编辑器内打开任意界面，中文显示正常、无方框（tofu）
- [ ] 导出 Web / 桌面产物，确认字体已打包进 pck
- [ ] `git log --all --oneline -- godot_project/assets/fonts/simhei.ttf` 无结果（历史已清理）
- [ ] 6 个工具脚本在无 `C:/Windows/Fonts/simhei.ttf` 的环境下仍可运行

## 6. 顺带发现

- `godot_project/addons/godot_mcp/` 未见 LICENSE 文件（`godot_ai` 有 MIT LICENSE）。若该插件来自第三方，建议补一份许可说明；若为自己编写，在 `NOTICE` 中标注即可。
- `godot_project/assets/audio/bgm/` 共 15 个 WAV、约 200 MB，且为未压缩 PCM。建议转 OGG/Opus 并走 Git LFS，既能显著减小仓库体积，也便于后续做素材来源归档。
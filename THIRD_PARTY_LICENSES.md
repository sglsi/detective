# 第三方组件许可清单

`detective`（维多利亚伦敦探案）使用的第三方组件与素材。核查日期：2026-12-11。

## 1. 代码与运行时

| 组件 | 位置 | 许可 | 义务 |
|---|---|---|---|
| Godot Engine 4.x | 导出产物 | MIT | 分发产物须保留其版权与许可声明（导出模板内含 `COPYRIGHT.txt`） |
| godot_ai 插件 | `godot_project/addons/godot_ai/` | MIT | 保留 LICENSE（已在仓库内） |
| godot_mcp 插件 | `godot_project/addons/godot_mcp/` | **未见 LICENSE** | 需补来源说明，或确认自研并在 NOTICE 标注 |
| Node 后端依赖（10 个直接依赖） | `backend/package.json` | 全部宽松许可 | 见下表 |

### 后端直接依赖

| 包 | 许可 |
|---|---|
| @supabase/supabase-js | MIT |
| cors | MIT |
| dotenv | BSD-2-Clause |
| express | MIT |
| express-rate-limit | MIT |
| helmet | MIT |
| jsonwebtoken | MIT |
| morgan | MIT |
| pg | MIT |
| uuid | MIT |

**结论：后端依赖树中无 GPL / AGPL / 非商业许可，与 AGPL-3.0 双许可模式兼容。**
如需完整传递依赖清单，在 `backend/` 下执行 `pnpm licenses list`。

## 2. 字体

| 字体 | 位置 | 许可 | 状态 |
|---|---|---|---|
| Zhi Mang Xing 钟齐志莽行书 | `assets/ui_preview/fonts/ZhiMangXing-Regular.ttf` | SIL OFL 1.1 | ✅ 合规，需随附 `OFL.txt` |
| SimHei 黑体 | `godot_project/assets/fonts/simhei.ttf` | 微软 / 中易，**禁止再分发** | ❌ 必须移除，见 FONT-REPLACEMENT.md |

## 3. 素材

| 素材 | 许可 | 状态 |
|---|---|---|
| AI 生成图片、BGM、角色立绘 | 著作权人保留所有权利 | 见 ASSETS.md |
| 1864 年斯坦福图书馆版伦敦地图扫描件 | 原图公有领域；扫描件条款依来源 | 需在 ASSETS.md §4 补来源 URL 与许可 |
| 福尔摩斯相关文本（`design_docs/reference_books/`） | 原著已进入公有领域 | 注意：所用**具体译本/改编文本**可能仍受版权保护，需逐篇确认 |

> `design_docs/reference_books/pinkerton_true_detective_stories.txt` 等英文原始文本：1900 年前出版物在美国已进入公有领域；若为现代点校版/注释版，则该版本另有版权。

## 4. 待办

- [ ] 移除 SimHei，替换为 OFL 字体（FONT-REPLACEMENT.md）
- [ ] 补 `godot_mcp` 的来源与许可
- [ ] 补地图扫描件来源与许可
- [ ] 为 ZhiMangXing 补 `OFL.txt`
- [ ] 导出产物确认含 Godot 的 `COPYRIGHT.txt`
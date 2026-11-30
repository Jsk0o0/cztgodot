# vendor/lazy-patch —— 第三方「懒人补丁包」源码级合并

本目录是 14 个游戏脚本的「合并版」源码：在 cztgodot 上游（含已合入的 PR #14 / PR #15
与本仓库便携改动）的基础上，逐函数并入了第三方「懒人补丁包.exe」作者的全部改动
（约 1600 行：物理插值、宽屏适配、Mod 皮肤系统、战斗遮挡剔除、自动剧情、配音同步、
退出菜单三选项、小地图回中、速度切换、vsync/fps 设置等）。

## 为什么在 vendor 而不在 godot/scripts

- `godot/scripts/` 保持上游源码干净，PR 仍可正常提给上游。
- 构建时用 `tools/build_vendor_pck.py` 编译本目录 14 个 .gd，整替 pck 中对应条目，
  **取代**双击 `懒人补丁包.exe` + `make_portable_mods.py` + `merge_pr_items.py` 三步。
- 没有本目录时游戏照常构建（`make win` 出纯净上游版）；有本目录才带上第三方补丁特性。

## 版权与署名

第三方补丁（「懒人补丁包」v22）的改动版权归其原作者，本仓库在获得分发许可的前提下以
源码形式并入并保留 `[懒人补丁]` 行内标注。官方原版数据、本仓库原创便携代码、上游 PR
代码分别归各自权利人。第三方补丁为独立第三方作品，与 cztgodot 上游无隶属关系。

## 维护

- 上游更新后：`git merge` 上游 → 用 `tools/apply_author_hunks.py` 或直接人工把新版
  改动并进本目录对应文件（工具能把「上游新 diff」自动套到 vendor 上，失败项列清单人工处理）。
- `tools/build_vendor_pck.py <gdre> <pck> --check` 编译自检；不带 --check 即注入。
- 语义对齐校验：vendor 与「最终 pck 反编译」归一化 diff 应为 0（字面量 0x 十六进制/科学计数
  等价已归一化）；shader 多行字符串、`: =` 空格等反编译风格差异属等价。
- 14 个文件清单见 tools/build_vendor_pck.py TARGETS；MANIFEST 见 ../MANIFEST.txt。

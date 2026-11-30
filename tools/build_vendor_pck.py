"""vendor 构建: 把 vendor/lazy-patch 的 14 个 .gd 编译成 gdc 注回 pck, 一步到位.

    python tools/build_vendor_pck.py <GDRE目录> <czt.pck> [--check]

背景: 第三方「懒人补丁包.exe」是 14 个脚本字节码的整体替换, 会覆盖上游修复;
上游修复若命中这 14 个文件, 传统流程需要 merge_pr_items.py 逐 PR 做字节码拼接.
现在补丁作者的全部改动 (物理插值/宽屏/皮肤/遮挡剔除/自动剧情等 ~1600 行) 已经
源码级并入 vendor/lazy-patch/ —— 本工具直接编译 vendor 注回, 取代:
    懒人补丁包.exe → make_portable_mods.py → merge_pr_items.py   (三步)
流程变成: make win → build_vendor_pck.py (一步, 无需补丁器).

--check: 只验证 vendor 文件全部能编译 (不写 pck).

前提: pck 来自 make win (本仓库分支源码). vendor 与 godot/scripts 同名文件是
"同一脚本的两个版本", 编译结果整替 pck 中对应条目.
"""
import os
import sys

import make_portable_mods as m

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
VENDOR = os.path.join(ROOT, "vendor", "lazy-patch", "scripts")
# name -> (vendor 相对路径, pck 内 res:// 路径)
TARGETS = {
    "game":        ("game.gd",                    "scripts/game.gdc"),
    "title":       ("title.gd",                   "scripts/title.gdc"),
    "mod_manager": ("mod_manager.gd",             "scripts/mod_manager.gdc"),
    "hd_textures": ("hd_textures.gd",             "scripts/hd_textures.gdc"),
    "fx":          ("fx.gd",                      "scripts/fx.gdc"),
    "dialog":      ("field/dialog.gd",            "scripts/field/dialog.gdc"),
    "field":       ("field/field.gd",             "scripts/field/field.gdc"),
    "field_actor": ("field/field_actor.gd",       "scripts/field/field_actor.gdc"),
    "main_menu":   ("field/main_menu.gd",         "scripts/field/main_menu.gdc"),
    "menu_jizai":  ("field/menu_jizai.gd",        "scripts/field/menu_jizai.gdc"),
    "menu_tianshu":("field/menu_tianshu.gd",      "scripts/field/menu_tianshu.gdc"),
    "minimap":     ("field/minimap.gd",           "scripts/field/minimap.gdc"),
    "battle":      ("battle/battle.gd",           "scripts/battle/battle.gdc"),
    "battle_hud":  ("battle/battle_hud.gd",       "scripts/battle/battle_hud.gdc"),
}


def main():
    args = [a for a in sys.argv[1:] if a != "--check"]
    check_only = "--check" in sys.argv[1:]
    if len(args) != 2:
        sys.exit(__doc__)
    m.GDRE_DIR, pck = os.path.abspath(args[0]), os.path.abspath(args[1])
    import tempfile
    bad = 0
    built = {}
    for name, (vrel, _res) in TARGETS.items():
        src = os.path.join(VENDOR, vrel.replace("/", os.sep))
        if not os.path.isfile(src):
            sys.exit(f"缺少 vendor 文件: {src}")
        with tempfile.TemporaryDirectory(prefix=f"vbp_{name}_") as wd:
            cwd_gd = os.path.join(wd, name + ".gd")
            with open(src, encoding="utf-8") as f:
                open(cwd_gd, "w", encoding="utf-8").write(f.read())
            gdc = m.compile_gd(wd, cwd_gd, os.path.join(wd, "o"))
        # 回读验证: 反编译回来必须仍是我们的代码 (编译丢块在这里被抓住)
        with tempfile.TemporaryDirectory(prefix=f"vbp_v_{name}_") as wd:
            back = m.decompile_named(wd, gdc, name)
        marks = [l.split("(")[0].strip() for l in
                 open(src, encoding="utf-8").read().splitlines()[:4000]
                 if l.startswith("func ")][:8]
        miss = [k for k in marks if k not in back]
        if miss:
            bad += 1
            print(f"{name:15s} 回读缺函数: {miss[:4]}")
        else:
            built[name] = gdc
            print(f"{name:15s} 编译 {len(gdc):7d}B  回读 {len(marks)}/8 个抽查函数在位")
        if check_only:
            continue
    if check_only or bad:
        sys.exit(1 if bad else 0)
    for name, (_vrel, res) in TARGETS.items():
        m.inject_named(pck, "res://" + res, built[name], name)
    print(f"vendor 注入完成: {len(built)} 个脚本 -> {pck}")


if __name__ == "__main__":
    main()

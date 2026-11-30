"""把「懒人补丁包」整替的 14 个脚本从 pck 解包成 .gd 源码快照(带无损重出闸标注).

用法:
    python tools/unpack_patch.py <GDRE目录> <czt.pck> <输出目录>

输出:
    <输出目录>/<name>.gd          反编译源码(共 14 个)
    <输出目录>/MANIFEST.txt       每个文件的字节数/行数/无损重出是否字节一致

无损重出闸: 反编译→重编译必须与原 gdc 字节一致, 该文件才允许被工具改后重出注入
(merge_pr_items.py / make_portable_mods.py 内置同一闸). DIFFERS 的文件只读参考,
不要重出——语义等价性目前无法静态证明, 只有运行时验证能兜底.
"""
import os
import sys
import tempfile

import make_portable_mods as m

NAMES = ["game", "title", "mod_manager", "hd_textures", "fx", "dialog",
         "field", "field_actor", "main_menu", "menu_jizai", "menu_tianshu",
         "minimap", "battle", "battle_hud"]


def main():
    if len(sys.argv) != 4:
        sys.exit(__doc__)
    m.GDRE_DIR, pck, out = os.path.abspath(sys.argv[1]), os.path.abspath(sys.argv[2]), os.path.abspath(sys.argv[3])
    os.makedirs(out, exist_ok=True)
    rows = []
    for name in NAMES:
        g = m.gdc_from_pck_named(pck, name + ".gdc")
        with tempfile.TemporaryDirectory(prefix="upk_") as wd:
            gd = m.decompile_named(wd, g, name)
            rt = m.compile_gd(wd, m.write_gd_named(wd, gd, name), os.path.join(wd, "rt"))
        gate = "BYTE-IDENTICAL (可安全重出)" if rt == g else f"DIFFERS {len(rt)}!={len(g)} (只读)"
        open(os.path.join(out, name + ".gd"), "w", encoding="utf-8").write(gd)
        rows.append(f"{name:15s} gdc={len(g):7d}B  gd={gd.count(chr(10)):5d} lines  {gate}")
        print(rows[-1])
    open(os.path.join(out, "MANIFEST.txt"), "w", encoding="utf-8").write(
        "source pck: " + pck + "\n" + "\n".join(rows) + "\n")
    print("unpacked ->", out)


if __name__ == "__main__":
    main()

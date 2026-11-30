"""把《苍之涛》全流程完美攻略.md 转成创意工坊 guide.json (g2-full-guide mod 用)。

  .venv/Scripts/python.exe tools/build_guide.py "<攻略.md>" out/guide.json

- 每个 `## N. 章名` 一节 → segment {id: sNNN, section, text}; 目录/前言照收 (前言 s000);
- 正文清洗: 去图片/配图注/引用行/markdown 链接/加粗/列表符号, 表格转纯文本, 空行合并;
- maps = 地图 ID → 章 id 的联动表 (进面板自动定位): 城市/店铺/迷宫按首次主线出现章归属;
  四国大地图、驿站、天书世界全程复用, 不映射 (开了反而误导); 每项对照 extracted/game/maps.json 校验。
"""
import json
import re
import sys

MAPS_JSON = "extracted/game/maps.json"

# 章号 → 游戏地图 ID 列表 (人工核对: 正文动线 × maps.json title; 全程复用的地图不收)
CHAPTER_MAPS = {
    1:  [12201, 12401, 12402, 12403, 12404, 12405],                          # 令狐国 + 城内店铺
    2:  [12202, 12412],                                                      # 车氏故宅, 老家臣茅屋
    3:  [12602, 12605, 12606],                                               # 木甲工房迷宫(废宅迷宫), 车老大夫石室(研究石室)
    4:  [12603, 12604, 12607, 12608, 12609, 12610],                          # 竹林/山崖, 令狐土牢, 地下密道
    5:  [12203, 12406, 12407, 12408, 12409, 12410, 12411, 12616, 13001, 13002, 13015],  # 曲沃城 + 店铺 + 冰窖 + 离宫
    6:  [12611, 12612],                                                      # 滏口陉
    7:  [12207, 12432],                                                      # 北狄部落 + 族长营帐
    8:  [12208, 12433, 12434],                                               # 狐戎部落 + 营帐
    9:  [12613, 12614, 13004],                                               # 井陉, 飞狐陉, 太恒山(本章末支线)
    10: [12204, 12413, 12414, 12415, 12416, 12417, 12418, 12419, 12420],     # 临淄 + 店铺 + 太史安宅
    11: [13005, 13006, 13007, 13010],                                        # 泰山, 大封神台, 姜太公墓(泰山地区)
    12: [12615, 13022],                                                      # 青龙结界, 青龙大殿
    14: [13008, 13009, 13011, 13012, 12617, 12618, 12619, 12620, 13014],     # 之罘山, 小封神台, 东海滨, 龙脉, 苍龙界
    15: [12205, 12421, 12422, 12423, 12424, 12425, 12437],                   # 郢都 + 店铺 + 楚王宫殿 + 客栈
    16: [13031],                                                             # DOMO水世界
    17: [12621],                                                             # 云梦泽
    18: [13016],                                                             # 霍山
    19: [12622, 13023],                                                      # 朱雀结界, 朱雀大殿
    20: [13019, 13020],                                                      # 太室山
    21: [13017, 13018],                                                      # 太华山
    22: [12206, 12426, 12427, 12428, 12429, 12430, 12431, 12435, 12436, 12438, 12439],  # 雍城 + 店铺 + 秦宫群 + 百里宅
    23: [13024, 13025, 13026, 12628, 12623, 12624, 12625, 12626, 12627, 12630],          # 陈宝祭庙 + 华池之台 + 昆仑诸岛/七重天
    24: [13027, 13028, 13021],                                               # 崤山峡谷, 伏羲宫殿(本章先到)
    25: [13030],                                                             # 昊泽
    26: [12629],                                                             # 周穆王陵墓
    27: [12631, 12632, 12633, 12634, 12635, 12636, 13032],                   # 昊天界诸重天 + 太辰宫(二重天隐藏)
    28: [12637, 12638, 12639],                                               # 太一圣殿
    # 13 天书世界(13013/13029), 驿站(120xx), 四国大地图(12001-4) 全程可用 → 不映射
}


def clean_body(lines):
    """markdown 行 → 纯文本行 (去图片/配图注/引用/语法; 表格转 'a | b' 文本)"""
    out = []
    for ln in lines:
        s = ln.strip()
        if not s:
            continue
        if s.startswith("![") or s.startswith("*〔配图〕"):
            continue
        if s.startswith(">"):
            continue
        s = re.sub(r"\[([^\]]*)\]\([^)]*\)", r"\1", s)          # 链接 → 锚文本
        s = re.sub(r"\*\*|\*+", "", s)                          # 加粗/斜体标记
        if s.startswith("|"):                                   # 表格行 → 纯文本
            cells = [c.strip() for c in s.strip("|").split("|")]
            if all(re.fullmatch(r":?-+:?", c) for c in cells if c):
                continue                                        # 分隔行
            s = "  ".join(c for c in cells if c)
        if s.startswith("- "):
            s = s[2:]
        if s.startswith("!["):
            continue
        out.append(s)
    return "\n".join(out)


def convert(md_path):
    text = open(md_path, encoding="utf-8").read()
    m = re.search(r"^# (.+)$", text, re.M)
    title = m.group(1).strip() if m else "攻略"
    am = re.search(r"\*\*作者\*\*：(\S+)", text)
    author = ("%s · 知乎" % am.group(1)) if am else ""

    # 按 ## 切章 (跳过"## 目录")
    parts = re.split(r"(?m)^## ", text)
    segs = []
    for p in parts[1:]:
        head, _, body = p.partition("\n")
        head = head.strip()
        if head.startswith("目录"):
            continue
        nm = re.match(r"(\d+)\.\s*(.*)", head)
        num = int(nm.group(1)) if nm else -1
        section = ("%d. %s" % (num, nm.group(2))) if nm else head
        body_txt = clean_body(body.splitlines())
        if not body_txt:
            continue
        segs.append({"id": "s%03d" % num, "section": section[:60], "text": body_txt, "_num": num})

    maps = {}
    valid = set(str(k) for k in json.load(open(MAPS_JSON, encoding="utf-8")))
    by_num = {s["_num"]: s["id"] for s in segs}
    for num, ids in CHAPTER_MAPS.items():
        if num not in by_num:
            sys.exit("映射引用了不存在的章: %d" % num)
        for mid in ids:
            if str(mid) not in valid:
                sys.exit("地图 ID 不在 maps.json: %s (章 %d)" % (mid, num))
            if str(mid) in maps:
                sys.exit("地图 %s 重复映射 (章 %d 已有 %s)" % (mid, num, maps[str(mid)]))
            maps[str(mid)] = by_num[num]
    for s in segs:
        del s["_num"]
    return {"title": title, "author": author, "segments": segs, "maps": maps}


if __name__ == "__main__":
    if len(sys.argv) < 3:
        sys.exit("用法: build_guide.py <攻略.md> <输出guide.json>")
    g = convert(sys.argv[1])
    with open(sys.argv[2], "w", encoding="utf-8") as f:
        json.dump(g, f, ensure_ascii=False)
    n_img = 0
    total = sum(len(s["text"]) for s in g["segments"])
    print("OK %s: %d 段, 正文共 %d 字, maps %d 条 → %s"
          % (g["title"], len(g["segments"]), total, len(g["maps"]), sys.argv[2]))
    longest = max(g["segments"], key=lambda s: len(s["text"]))
    print("最长段: %s (%d 字)" % (longest["section"], len(longest["text"])))

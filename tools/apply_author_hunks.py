"""把懒人补丁作者的改动 (反编译 diff) 自动套到真源码风格的 vendor 文件上.

    python tools/apply_author_hunks.py <old_decomp.gd> <patched_decomp.gd> <vendor_.gd>

原理: 对两份反编译文本做 SequenceMatcher(行归一化: 去空白、反编译 `var x: =` ≡ 源码
`var x :=`). 每个差异段:
  - 替换/删除: 用[前上下文+删除行+后上下文](只比对代码行, 忽略注释/空行差异)在 vendor
    里找唯一命中 → 只替换命中的删除行对应源码行, 换成新增行; 保留其余源码注释与风格.
  - 纯插入: 用两侧上下文定位, 在后上下文第一行前插入.
上下文逐步扩展(2→3→5→8→14 行)直到唯一. 仍失败 → 退出码 1 + 失败清单(人工处理),
成功的照常写入. 重复运行安全: 已应用段在 diff 里会消失(幂等靠重跑补丁基线保证).
"""
import difflib
import re
import sys


def norm(s):
    # 去空白 + 剥离行尾注释(引号感知): 源码常带 "# 注释" 尾巴, 反编译行没有 → 必须同样剥掉
    out, q = [], None
    i = 0
    while i < len(s):
        c = s[i]
        if q:
            if c == "\\" and q == '"':
                out.append(s[i:i + 2]); i += 2; continue
            if c == q:
                q = None
            out.append(c)
        else:
            if c in "\"'":
                q = c; out.append(c)
            elif c == "#":
                break
            else:
                out.append(c)
        i += 1
    return re.sub(r"\s+", "", "".join(out))


def code_idx(lines):
    """[(源码索引, 归一化)] 仅代码行(非空、非#开头)"""
    return [(i, norm(l)) for i, l in enumerate(lines)
            if norm(l) and not norm(l).startswith("#")]


def find_seq(hseq, pat):
    return [i for i in range(len(hseq) - len(pat) + 1) if hseq[i:i + len(pat)] == pat]


def main():
    if len(sys.argv) != 4:
        sys.exit(__doc__)
    old = open(sys.argv[1], encoding="utf-8").read().splitlines()
    new = open(sys.argv[2], encoding="utf-8").read().splitlines()
    vpath = sys.argv[3]
    vendor = open(vpath, encoding="utf-8").read().splitlines()

    sm = difflib.SequenceMatcher(None, [norm(l) for l in old],
                                 [norm(l) for l in new], autojunk=False)
    ops = [[o, "todo"] for o in sm.get_opcodes() if o[0] != "equal"]
    for ctx in (2, 3, 5, 8, 14):
        for op in ops:
            if op[1] in ("done", "failed"):
                continue
            tag, i1, i2, j1, j2 = op[0]
            old_c = code_idx(old)
            oseq = [n for _, n in old_c]
            lo = bisect_pos(oseq, oseq, i1)  # placeholder
            # old 段(i1:i2 归一化行)在 old_c 中的代码行子序列
            del_codes = [n for n in (norm(l) for l in old[i1:i2]) if n and not n.startswith("#")]
            ci = max(0, i1 - ctx)
            left = [n for n in (norm(l) for l in old[ci:i1]) if n and not n.startswith("#")]
            ci2 = min(len(old), i2 + ctx)
            right = [n for n in (norm(l) for l in old[i2:ci2]) if n and not n.startswith("#")]
            anchor = left + del_codes + right
            ins = new[j1:j2]
            hay = code_idx(vendor)
            hseq = [n for _, n in hay]
            hits = find_seq(hseq, anchor)
            if len(hits) != 1:
                if ctx >= 14:
                    op[1] = "failed"
                continue
            h = hits[0]
            if del_codes:
                s = h + len(left)
                e = s + len(del_codes) - 1
                s_i, e_i = hay[s][0], hay[e][0]
                vendor[s_i:e_i + 1] = ins
            else:
                # 纯插入: 插在右上下文首行的源码行之前; 无右上下文则接在左上下文末行之后
                if right:
                    at = hay[h + len(left)][0]
                else:
                    at = hay[h + len(left) - 1][0] + 1
                vendor[at:at] = ins
            op[1] = "done"
        if all(op[1] in ("done", "failed") for op in ops):
            break

    open(vpath, "w", encoding="utf-8").write("\n".join(vendor) + "\n")
    nfail = 0
    for op in ops:
        if op[1] == "failed":
            nfail += 1
            tag, i1, i2, j1, j2 = op[0]
            print(f"FAIL old[{i1}:{i2}] -> new[{j1}:{j2}]:")
            for l in old[i1:i2][:8]:
                print("   -", l[:110])
            for l in new[j1:j2][:8]:
                print("   +", l[:110])
    print(f"{vpath}: applied={len(ops) - nfail} failed={nfail}")
    sys.exit(1 if nfail else 0)


def bisect_pos(*_):
    return 0


if __name__ == "__main__":
    main()

"""轮回篇（同人原创二周目）编译器：godot/rinne/src/*.txt → godot/rinne/rinne.json

输出只含补丁（插在原版事件哪个位置、插什么新指令）和新事件，不含原版剧本：
原版代码在游戏运行时从玩家本机提取的数据读出，再由 ModManager.rinne_apply 拼上补丁。
编译时需要本机的 extracted/game/events/*.json 来把「原版台词片段」换算成位置号，并借用附近原版对白的窗口参数。

用法: python tools/rinne_build.py [--check]
测试（窗口在后台，不抢鼠标）: 用一周目剧情快照 + --rinne 播某个事件
  cd godot && Godot --path . res://scenes/field.tscn -- --rinne --snapshot=../extracted/story/snapshots/<事件>.json --event=<事件>
     --choices=1,0 --skip-battles --no-video --no-music --auto-advance=0.05 --quit-after-event --trace-events --bg --park-mouse
  （--choices 依次选第几个选项，0 起；--skip-battles 剧情战直接算赢；跑完删掉 godot/override.cfg）

源文件格式（一行一条，# 开头是注释）:
  @事件号 after 「原版台词片段」[N]     在第 N 处（默认 1）含该片段的原版对白之后插入（含它后面的 wait_text）
  @事件号 before 「原版台词片段」[N]    在那句对白之前插入（含它前面的 window_color 等设置）
  @事件号 after #位置 / before #位置    按原版指令位置号插入（没有对白可当锚点时用）
  @new 名字                               新建一个独立事件（插叙、新场景），用 [call 名字] 调用；说话人借原版任意事件的对话框
  @事件号 alt 「起」 「止」 if 旗标      旗标成立时用下面的台词代替原版「起」到「止」这几句（不成立照原版）
  @事件号 replace 「起」 「止」          总是用下面的台词代替原版「起」到「止」（中间的动作 / 表情也一起跳过）
  @box 地图 x,y,z 半宽x,半高y,半宽z 新事件名   轮回篇新增事件框 (只在轮回篇检测, 条件写在 @new 事件里; 单行)
  @fragment 梦话 | 出现旗标,旗标 | 改变旗标   菜单「梦的碎片」页的一条: 任一出现旗标成立才列出, 改变旗标成立标「已改变」(单行)
  @item 名字 | 图标用的原版物品号 | 道具说明   轮回篇道具 (单行, 编号见 godot/rinne/items.json，只增不改)：剧情物品，不能卖、不能丢，说明显示在物品栏
  @macro 名字                             一段常用的块内容，块里写 [use 名字] 展开（call_event 不会回来，要接着往下演的用这个）
  alt … if 的条件也可以写 有:道具名（身上有这件道具）
  片段在事件里出现不止一处时必须写 [N]
  块内:
    名字：台词                 角色对白（名字要在该事件的原版对白里出现过，借用它的窗口位置）
    [speaker 名字 角色]        自定义名字栏 (如「狐狸大侠」): 名字可任取，窗口借「角色」(车芸 / 嬴诗 / 原版说话人)
    字幕：台词                 黑底字幕（序章开场那种），前后要自己 [fadeout] / [fadein]
    [deja] / [deja 秒]         既视感画面效果
    [flag 名] / [unflag 名]    轮回篇旗标（编号见 godot/rinne/flags.json，只增不改）
    [bond 诗 +1]               羁绊 诗 / 桓 / 殷
    [choice 提示 | 选项1 | 选项2 ...]  选项（提示可空，由车芸说），之后 [case 1] … [case 2] … [end]
    [if 旗标] … [else] … [endif]   [ifbond 诗 >= 3] … [endif]   旗标写「原1302」= 原版旗标号
                               条件写「有:道具名」= 身上有这件道具（有:原5538 = 原版物品号）
    [give 道具] / [take 道具]  得到（播原版得到音效 + 「得到【…】」提示框）/ 悄悄扣掉
    [swap 旧 新]               悄悄扣掉旧道具、得到新道具，提示框写「【旧】变成【新】」
    提示：文字                 原版「得到【…】」那种居中小框（写角色看见的小动作、小物件）
    头顶154：台词              角色 154 头顶的小气泡（原版城镇 NPC 说话的样子）
    [goto 「原版台词片段」]    跳到原版那句对白（的设置开头）；[goto end] 跳到本块结尾；[goto #位置] 跳到原版位置号
    [call 名字]                调用 @new 定义的新事件（call_event）
    [fadeout] / [fadein]       渐黑 / 渐亮（原版 fade 10）
    [stop]                     结束这个事件（跳过原版后面的内容；跳过前要自己补上原版会设的旗标 / 道具 / 入队）
    [wait 百分之一秒]
    [op ["指令", 参数...]]     直接写一条原版指令（JSON）；参数写 事件:名字 = @new 定义的事件号
    [pose 角色 动作]           角色换成这个动作并一直保持（原版 set_pose）；角色写 车芸 / 嬴诗 / 桓远之 或角色号
    [action 角色 动作 之后]    播一次这个动作，播完换成「之后」的动作（原版 play_actor_action）
                               动作号见 out/rinne/动作图鉴/（tests/pose_gallery.gd 按模型截的图 + 原版用法）
    [cam x,y,z 距离 俯角,方位] 镜头切到这里（原版 camera_target / distance / angle 那一组）
    [battle 名字]              开打 godot/rinne/src/battles.json 里定义的自定义战斗（剧情战，输了回标题）
自定义战斗 godot/rinne/src/battles.json（只用原版战场 / 怪物；编号只增不改）:
  {"名字": {"id": 1–999, "base": 原版战场号（场景、站位、战斗脚本：音乐 / 开场镜头 / 不可逃都用它的）,
            "enemies": [{"monster": 原版怪物号, "at": base 的站位序号, "status": 开场状态位（可选，同原版 262 给第二个头目补 64）}]}}
"""
import json
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, 'godot', 'rinne', 'src')
OUT = os.path.join(ROOT, 'godot', 'rinne', 'rinne.json')
FLAGS = os.path.join(ROOT, 'godot', 'rinne', 'flags.json')
EVREG = os.path.join(ROOT, 'godot', 'rinne', 'events.json')   # 新事件名 → 事件号（990001 起，只增不改）
EVENT_BASE = 990000
ITREG = os.path.join(ROOT, 'godot', 'rinne', 'items.json')     # 道具名 → 物品号（只增不改）
ITEM_BASE = 5990000        # 避开原版物品号、道具图鉴范围 (3001–5999) 和工坊 mod 物品 (600 万起)
EVENTS = os.path.join(ROOT, 'extracted', 'game', 'events')
FLAG_BASE = 190000000
BATTLES = os.path.join(SRC, 'battles.json')
BATTLE_DB = os.path.join(ROOT, 'extracted', 'game', 'battle.json')
RINNE_BATTLE_BASE = 19900000
ACTORS = {'车芸': 1, '嬴诗': 2, '桓远之': 3}   # 同 godot/scripts/mod_manager.gd
NEW_POS = 1000000          # 新指令的位置号从这里起（原版脚本位置都小于 10 万）
BONDS = {'诗': 'shi', '桓': 'huan', '殷': 'yin'}
CARD = [1, 300, 200, 200, 200, 240, 15, 440, 120, 34826]   # 事件 10 开场字幕的窗口参数
TIP = [65281, 0, 320, 240, 320, 240, 0, 0, 1, 16384]      # 原版「得到【…】」提示框（事件 19 / 49）
TIP_WIDE = [65281, 0, 400, 240, 400, 240, 0, 0, 1, 16384]   # 长提示: 放在 800 宽画面正中 (原版的 320 偏左, 28 字以上会伸出左边)
CHOICE = [1, 0, 150, 470, 150, 470, 0, 510, 120, 2]       # 事件 258 / 503 选项的窗口参数


def strip(s):
    return re.sub(r'%[A-Z]\d?', '', s).replace('\n', '')


def load_events():
    ev = {}
    for f in sorted(os.listdir(EVENTS)):
        if not f.endswith('.json'):
            continue
        d = json.load(open(os.path.join(EVENTS, f), encoding='utf-8'))
        first = int(d['first'])
        for e, off in d['events'].items():
            e = int(e)
            # 每个文件只负责自己的事件范围（空槽指向本文件第一个脚本）
            span = 500 if first < 2001 else (3000 if first == 2001 else 2979)
            if off in d['codes'] and first <= e < first + span and e not in ev:
                ev[e] = d['codes'][off]
    return ev


class Err(Exception):
    pass


class Builder:
    def __init__(self, events):
        self.events = events
        self.flags = json.load(open(FLAGS, encoding='utf-8')) if os.path.exists(FLAGS) else {}
        self.fragments = []   # 梦的碎片 (书写顺序)
        self.boxes = {}       # 地图号 → 轮回篇新增事件框
        self.evreg = json.load(open(EVREG, encoding='utf-8')) if os.path.exists(EVREG) else {}
        self.itreg = json.load(open(ITREG, encoding='utf-8')) if os.path.exists(ITREG) else {}
        self.items = {}       # 名字 → {name, desc, icon}（@item 行）
        self.used_items = []  # (名字, 出处)：全部读完后检查有没有 @item 定义
        self.macros = {}
        self.new_events = {}
        self.pos = {}       # 事件号 → 下一个新位置
        self.patches = {}
        self.errors = []
        self.battles = {}     # 名字 → 记录（load_battles 校验后填）

    def link_before_entries(self):
        """同一原版位置 P 前面插了 before 块时: 其他补丁里跳到 P 的指令改跳到第一个 before 块的开头
        (运行时 before 块按书写顺序排在 P 前面, 依次落下去); 原版代码自己跳到 P 会绕过插入内容 —— 只能警告"""
        self.warnings = getattr(self, 'warnings', [])
        jump_ops = ('goto', 'if_flag_goto', 'if_not_flag_goto', 'if_bond_ge_goto', 'if_item_goto', 'menu_switch')
        for eid, plist in self.patches.items():
            entry = {}
            for k, p in enumerate(plist):
                if p['mode'] == 'before' and p['code'] and p['at'] not in entry:
                    entry[p['at']] = (k, p['code'][0][0])
            if not entry:
                continue
            orig_targets = set()
            for x in self.events[eid]:
                if x[1] in jump_ops:
                    for a in x[2:]:
                        for t in (a if isinstance(a, list) else [a]):
                            if isinstance(t, int):
                                orig_targets.add(t)
            for at in entry:
                if at in orig_targets:
                    self.warnings.append('事件 %d: 位置 %d 前插入的内容会被原版自己的跳转绕过' % (eid, at))
            for k, p in enumerate(plist):
                for ins in p['code']:
                    if ins[1] not in jump_ops:
                        continue
                    for j in range(2, len(ins)):
                        a = ins[j]
                        fix = lambda t: entry[t][1] if t in entry and entry[t][0] != k and not (p['mode'] == 'before' and p['at'] == t) else t
                        if isinstance(a, list):
                            ins[j] = [fix(t) if isinstance(t, int) else t for t in a]
                        elif isinstance(a, int) and j == len(ins) - 1:
                            ins[j] = fix(a)

    # ---- 辅助 ----
    def newpos(self, eid):
        p = self.pos.get(eid, NEW_POS)
        self.pos[eid] = p + 1
        return p

    def event_no(self, name):
        if name not in self.evreg:
            self.evreg[name] = EVENT_BASE + len(self.evreg) + 1
        return self.evreg[name]

    def flag(self, name):
        m = re.fullmatch(r'原(\d+)', name)   # 原版旗标号 (判断原版剧情进行到哪), 不进轮回篇旗标表
        if m:
            return int(m.group(1))
        if name not in self.flags:
            self.flags[name] = FLAG_BASE + len(self.flags) + 1
        return self.flags[name]

    def item(self, name):
        m = re.fullmatch(r'原(\d+)', name)   # 原版物品号
        if m:
            return int(m.group(1))
        if name not in self.itreg:
            self.itreg[name] = ITEM_BASE + len(self.itreg) + 1
        self.used_items.append(name)
        return self.itreg[name]

    def find_text(self, eid, frag, nth=None):
        code = self.events[eid]
        hits = [i for i, x in enumerate(code) if x[1] == 'text' and frag in strip(x[-1])]
        if not hits:
            raise Err('事件 %d 找不到原版对白「%s」' % (eid, frag))
        if nth is None:
            if len(hits) > 1:
                raise Err('事件 %d 有 %d 处「%s」，要写 [N] 指明第几处' % (eid, len(hits), frag))
            nth = 1
        if nth > len(hits):
            raise Err('事件 %d 只有 %d 处「%s」' % (eid, len(hits), frag))
        return hits[nth - 1]

    def group_start(self, eid, i):
        code = self.events[eid]
        while i > 0 and code[i - 1][1] in ('window_color', 'text_char_spacing', 'text_line_spacing', 'set_caption'):
            i -= 1
        return i

    def after_index(self, eid, i):
        code = self.events[eid]
        for j in range(i + 1, min(i + 7, len(code))):
            if code[j][1] == 'wait_text':
                return j
            if code[j][1] == 'text':
                break
        return i

    def speaker(self, eid, name, near):
        """名字 → (角色号, 窗口参数)：同一事件里离插入点最近的那人的原版对白"""
        code = self.events[eid]
        best = None
        for i, x in enumerate(code):
            if x[1] == 'text' and ('%C5' + name + '：') in x[-1].replace('%S3', '').replace('%S0', ''):
                if best is None or abs(i - near) < abs(best - near):
                    best = i
        if best is None:
            # 本事件里没有这个人: 借他在别的事件里的底部对话框 (原版对白 1 万多句里绝大多数是 1 号窗口)
            g = self.global_speaker(name)
            if g is None:
                raise Err('原版里找不到「%s」的对白，借不到窗口' % name)
            return g
        x = code[best]
        return x[2], x[3:12]

    def global_speaker(self, name):
        if not hasattr(self, '_gsp'):
            self._gsp = {}
            for e in sorted(self.events):
                for x in self.events[e]:
                    if x[1] == 'text' and x[2] == 1:
                        m = re.match(r'%C5([^：%]{1,12})：', x[-1].replace('%S3', '').replace('%S0', ''))
                        if m and m.group(1) not in self._gsp:
                            self._gsp[m.group(1)] = (1, x[3:12])
        return self._gsp.get(name)

    # ---- 指令 ----
    def text_group(self, eid, actor, params, s, card=False, tip=False):
        P = lambda *a: [self.newpos(eid)] + list(a)
        if tip:
            return [P('window_color', 150, 10, 10, 10), P('text_char_spacing', 2), P('text_line_spacing', 5),
                    P('text', *(TIP if s.startswith('得到') else TIP_WIDE), '%S0' + s), P('wait_text', TIP[0])]
        if card:
            return [P('window_color', 1, 0, 0, 0), P('text_char_spacing', 3), P('text_line_spacing', 5),
                    P('text', *CARD, s), P('wait_text', 1)]
        if params[0] > 0:   # 借到的是限时窗口 (边走边说的那种: 1.5 秒自动关, 标志 0x13 不收按键) → 换成等按键的普通对白框
            params = [0] + list(params[1:8]) + [2]
        return [P('window_color', 150, 10, 10, 10), P('text_char_spacing', 2), P('text_line_spacing', 5),
                P('text', actor, *params, s), P('wait_text', actor)]

    def compile_block(self, eid, lines, near):
        """块内各行 → 指令列表；跳转目标先用 ('L', 名字) 占位，最后回填"""
        flat = []
        for ln, raw in lines:
            m = re.match(r'^\[use\s+(\S+)\]$', raw.strip())
            if m and m.group(1) not in self.macros:
                self.errors.append('第 %d 行: 没有这个 @macro: %s' % (ln, m.group(1)))
            elif m:
                flat += [(ln, x) for _, x in self.macros[m.group(1)]]
            else:
                flat.append((ln, raw))
        lines = flat
        out = []
        labels = {}
        P = lambda *a: [self.newpos(eid)] + list(a)
        stack = []
        uid = [0]
        custom = {}   # 自定义名字栏 → 借窗口的原版角色

        def lab(kind):
            uid[0] += 1
            return '%s%d' % (kind, uid[0])

        end_label = lab('end')
        for ln, raw in lines:
            line = raw.strip()
            try:
                if not line or line.startswith('#'):
                    continue
                m = re.match(r'^\[(\w+)\s*(.*?)\]$', line)
                if m:
                    cmd, arg = m.group(1), m.group(2).strip()
                    if cmd == 'deja':
                        out.append(P('deja', float(arg) if arg else 1.6))
                    elif cmd in ('flag', 'unflag'):
                        out.append(P('set_flag' if cmd == 'flag' else 'clear_flag', self.flag(arg)))
                    elif cmd == 'give':
                        iid = self.item(arg)
                        out += [P('give_item', iid, 1), P('play_sound', 527)]
                        out += self.text_group(eid, 0, None, '得到【%%C9%%T%d.%%C0】' % iid, tip=True)
                    elif cmd == 'take':
                        out.append(P('take_item', self.item(arg), 1))
                    elif cmd == 'swap':
                        old, new = arg.split()
                        out += [P('take_item', self.item(old), 1), P('give_item', self.item(new), 1), P('play_sound', 527)]
                        out += self.text_group(eid, 0, None, '【%%C9%s%%C0】变成【%%C9%s%%C0】。' % (old, new), tip=True)
                    elif cmd == 'speaker':
                        base, role = arg.split()
                        custom[base] = role
                    elif cmd == 'bond':
                        k, v = arg.split()
                        out.append(P('rinne_bond', BONDS[k], int(v)))
                    elif cmd == 'wait':
                        out.append(P('wait', int(arg)))
                    elif cmd == 'stop':
                        out.append(P('end'))
                    elif cmd == 'fadeout':
                        out.append(P('fade', 10, 0, 0, 0, 0, 255))
                    elif cmd == 'fadein':
                        out.append(P('fade', 10, 0, 0, 0, 255, 0))
                    elif cmd == 'op':
                        out.append(P(*json.loads(re.sub(r'事件:([^\s,\]]+)', lambda k: str(self.event_no(k.group(1))), arg))))
                    elif cmd == 'cam':
                        mm = re.match(r'^(-?\d+),(-?\d+),(-?\d+) (\d+) (-?\d+),(-?\d+)$', arg)
                        if not mm:
                            raise Err('镜头要写成 [cam x,y,z 距离 俯角,方位]')
                        g = [int(x) for x in mm.groups()]
                        out += [P('camera_control', 1), P('camera_mode', 1), P('camera_target', *g[:3]), P('camera_distance', g[3]),
                                P('camera_zoom', 1, 0, 10), P('camera_angle', g[4], g[5], 0, 0), P('camera_control', 0)]
                    elif cmd in ('pose', 'action'):
                        parts = arg.split()
                        if len(parts) != (2 if cmd == 'pose' else 3):
                            raise Err('[%s] 参数个数不对: %s' % (cmd, arg))
                        who = ACTORS.get(parts[0]) or (int(parts[0]) if parts[0].isdigit() else None)
                        if who is None:
                            raise Err('不认识的角色: %s（写 车芸 / 嬴诗 / 桓远之 或角色号）' % parts[0])
                        nums = [int(x) for x in parts[1:]]
                        out.append(P('set_pose' if cmd == 'pose' else 'play_actor_action', who, *nums))
                    elif cmd == 'battle':
                        if arg not in self.battles:
                            raise Err('没有这场自定义战斗: %s（见 battles.json）' % arg)
                        out.append(P('start_battle', RINNE_BATTLE_BASE + self.battles[arg]['id']))
                    elif cmd == 'call':
                        out.append(P('call_event', self.event_no(arg)))
                    elif cmd == 'goto':
                        if arg.startswith('#'):
                            pos = int(arg[1:])
                            if not any(x[0] == pos for x in self.events[eid]):
                                raise Err('事件 %d 没有位置 %d' % (eid, pos))
                            out.append(P('goto', pos))
                        elif arg == 'end':
                            out.append(P('goto', ('L', end_label)))
                        else:
                            mm = re.match(r'^「(.+?)」(?:\[(\d+)\])?$', arg)
                            if not mm:
                                raise Err('goto 要写成 「片段」 或 「片段」[N]')
                            i = self.group_start(eid, self.find_text(eid, mm.group(1), int(mm.group(2)) if mm.group(2) else None))
                            out.append(P('goto', self.events[eid][i][0]))
                    elif cmd == 'choice':
                        parts = [p.strip() for p in arg.split('|')]
                        prompt, opts = parts[0], parts[1:]
                        s = '%S0%C5车芸：%S3%C0%N' + (prompt + '%N' if prompt else '') + '%S0' + '  '.join('%B' + o + '.' for o in opts)
                        out += [P('window_color', 150, 10, 10, 10), P('text_char_spacing', 2), P('text_line_spacing', 5),
                                P('text', *CHOICE, s), P('wait_text', 1)]
                        st = {'kind': 'choice', 'cases': [lab('case') for _ in opts], 'end': lab('cend')}
                        out.append(P('menu_switch', [('L', c) for c in st['cases']]))
                        stack.append(st)
                    elif cmd == 'case':
                        st = stack[-1]
                        n = int(arg) - 1
                        if n > 0:
                            out.append(P('goto', ('L', st['end'])))
                        labels[st['cases'][n]] = len(out)
                        st.setdefault('seen', set()).add(n)
                    elif cmd == 'end':
                        st = stack.pop()
                        for n, c in enumerate(st['cases']):
                            if n not in st.get('seen', ()):
                                labels[c] = len(out)   # 没写的分支 = 直接接下去
                        labels[st['end']] = len(out)
                    elif cmd in ('if', 'ifbond'):
                        st = {'kind': 'if', 'else': lab('else'), 'end': lab('iend')}
                        if cmd == 'if':
                            neg = arg.startswith('!')
                            c = arg.lstrip('!')
                            if c.startswith('有:'):   # 引擎只有「有这件就跳」(if_item_goto)
                                iid = self.item(c[2:])
                                if neg:
                                    out.append(P('if_item_goto', iid, 1, ('L', st['else'])))
                                else:
                                    ok = lab('ok')
                                    out.append(P('if_item_goto', iid, 1, ('L', ok)))
                                    out.append(P('goto', ('L', st['else'])))
                                    labels[ok] = len(out)
                            else:
                                out.append(P('if_flag_goto' if neg else 'if_not_flag_goto', self.flag(c), ('L', st['else'])))
                        else:
                            mm = re.match(r'(\S)\s*>=\s*(-?\d+)', arg)
                            ok = lab('ok')
                            out.append(P('if_bond_ge_goto', BONDS[mm.group(1)], int(mm.group(2)), ('L', ok)))
                            out.append(P('goto', ('L', st['else'])))
                            labels[ok] = len(out)
                        stack.append(st)
                    elif cmd == 'else':
                        st = stack[-1]
                        out.append(P('goto', ('L', st['end'])))
                        labels[st['else']] = len(out)
                        st['has_else'] = True
                    elif cmd == 'endif':
                        st = stack.pop()
                        if not st.get('has_else'):
                            labels[st['else']] = len(out)
                        labels[st['end']] = len(out)
                    else:
                        raise Err('不认识的指令 [%s]' % cmd)
                    continue
                m = re.match(r'^([^：]{1,12})：(.+)$', line)
                if not m:
                    raise Err('看不懂这一行')
                name, body = m.group(1), m.group(2)
                if name == '字幕':
                    out += self.text_group(eid, 0, None, '%S5' + body, card=True)
                elif re.match(r'^头顶\d+$', name):
                    out += self.text_group(eid, int(name[2:]), [0, 0, 0, 0, 0, 6, 0, 0, 8192], body)
                elif name == '提示':
                    out += self.text_group(eid, 0, None, body, tip=True)
                else:
                    actor, params = self.speaker(eid, custom.get(name, name), near)
                    out += self.text_group(eid, actor, params, '%C5' + name + '：%C0%N' + body)
            except Err as e:
                self.errors.append('第 %d 行: %s' % (ln, e))
            except Exception as e:  # noqa: BLE001
                self.errors.append('第 %d 行: %s（%r）' % (ln, e, raw))
        if stack:
            self.errors.append('事件 %d 的块里 [choice]/[if] 没有收尾' % eid)
        labels[end_label] = len(out)
        # 回填标签: 指向的那条指令的位置；指到块末尾 → 用块后面接着的原版指令（由调用者给出）
        return out, labels

    def resolve(self, out, labels, tail_pos):
        posat = lambda k: out[k][0] if k < len(out) else tail_pos
        for ins in out:
            for j, a in enumerate(ins):
                if isinstance(a, tuple):
                    ins[j] = posat(labels[a[1]])
                elif isinstance(a, list):
                    ins[j] = [posat(labels[b[1]]) if isinstance(b, tuple) else b for b in a]
        return out

    def block(self, eid, head, lines, ln):
        if eid == 'macro':
            self.macros[head] = lines
            return
        if eid == 'new':
            nid = self.event_no(head)
            if nid in self.new_events:
                raise Err('新事件「%s」重复定义' % head)
            self.events[nid] = []
            out, labels = self.compile_block(nid, lines, 0)
            tail = [self.newpos(nid), 'end']
            self.resolve(out, labels, tail[0])
            self.new_events[nid] = out + [tail]
            return
        code = self.events.get(eid)
        if code is None:
            raise Err('原版没有事件 %d' % eid)
        m = re.match(r'^(after|before)\s+(?:「(.+?)」(?:\[(\d+)\])?|#(\d+))$', head)
        if m:
            if m.group(4):
                hits = [k for k, x in enumerate(code) if x[0] == int(m.group(4))]
                if not hits:
                    raise Err('事件 %d 没有位置 %s' % (eid, m.group(4)))
                i = hits[0]
                if m.group(1) == 'before':
                    mode, at, nxt = 'before', code[i][0], code[i][0]
                    out, labels = self.compile_block(eid, lines, i)
                    self.resolve(out, labels, nxt)
                    self.patches.setdefault(eid, []).append({'mode': mode, 'at': at, 'code': out})
                    return
            else:
                i = self.find_text(eid, m.group(2), int(m.group(3)) if m.group(3) else None)
            if m.group(1) == 'after':
                if not m.group(4):
                    i = self.after_index(eid, i)
                mode, at, nxt = 'after', code[i][0], (code[i + 1][0] if i + 1 < len(code) else None)
            else:
                i = self.group_start(eid, i)
                mode, at, nxt = 'before', code[i][0], code[i][0]
            out, labels = self.compile_block(eid, lines, i)
            if nxt is None:
                nxt_ins = [self.newpos(eid), 'end']
                out.append(nxt_ins)
                nxt = nxt_ins[0]
            self.resolve(out, labels, nxt)
            self.patches.setdefault(eid, []).append({'mode': mode, 'at': at, 'code': out})
            return
        m = re.match(r'^(?:alt|replace)\s+「(.+?)」(?:\[(\d+)\])?\s+「(.+?)」(?:\[(\d+)\])?(?:\s+if\s+(\S+))?$', head)
        if m:
            fa, na, fb, nb, cond = m.group(1), m.group(2), m.group(3), m.group(4), m.group(5)
            a = self.group_start(eid, self.find_text(eid, fa, int(na) if na else None))
            b = self.after_index(eid, self.find_text(eid, fb, int(nb) if nb else None))
            if b < a:
                raise Err('alt 范围倒过来了')
            orig_start, after_b = code[a][0], code[b + 1][0]
            out, labels = self.compile_block(eid, lines, a)
            self.resolve(out, labels, after_b)
            jump = [self.newpos(eid), 'goto', after_b]
            gate = []
            if cond and cond.startswith('有:'):
                gate = [[self.newpos(eid), 'if_item_goto', self.item(cond[2:]), 1, (out[0] if out else jump)[0]],
                        [self.newpos(eid), 'goto', orig_start]]
            elif cond:
                gate = [[self.newpos(eid), 'if_not_flag_goto', self.flag(cond), orig_start]]
            self.patches.setdefault(eid, []).append({'mode': 'before', 'at': orig_start, 'code': gate + out + [jump]})
            return
        raise Err('看不懂块头「%s」' % head)

    def build_file(self, path):
        cur = None
        for ln, raw in enumerate(open(path, encoding='utf-8'), 1):
            line = raw.rstrip('\n')
            bm = re.match(r'^@box\s+(\d+)\s+(-?[\d.]+),(-?[\d.]+),(-?[\d.]+)\s+([\d.]+),([\d.]+),([\d.]+)\s+(\S+)$', line.strip())
            if bm:   # 轮回篇新增事件框: @box 地图 x,y,z 半宽x,半高y,半宽z 新事件名 (只在轮回篇检测; 条件写在事件里)
                self.flush(cur, path)
                cur = None
                g = bm.groups()
                c = [float(g[1]), float(g[2]), float(g[3])]
                h = [float(g[4]), float(g[5]), float(g[6])]
                eid = int(g[7]) if g[7].isdigit() else self.event_no(g[7])   # 数字 = 给原版事件加框 (如 209)
                self.boxes.setdefault(g[0], []).append({'event': eid, 'pos': c, 'min': [-h[0], -h[1], -h[2]],
                                                        'max': h, 'name': 'rinne:' + g[7]})
                continue
            fm = re.match(r'^@fragment\s+(.+)$', line.strip())
            if fm:   # 梦的碎片: @fragment 梦话 | 出现旗标,旗标 | 改变旗标 (单行, 不是块)
                self.flush(cur, path)
                cur = None
                parts = [x.strip() for x in fm.group(1).split('|')]
                if len(parts) != 3 or not parts[0] or not parts[1]:
                    self.errors.append('%s 第 %d 行: @fragment 要写成「梦话 | 出现旗标 | 改变旗标」' % (os.path.basename(path), ln))
                    continue
                self.fragments.append({'text': parts[0], 'seen': [self.flag(x.strip()) for x in parts[1].split(',') if x.strip()],
                                       'changed': self.flag(parts[2]) if parts[2] else 0})
                continue
            im = re.match(r'^@item\s+(.+)$', line.strip())
            if im:   # 轮回篇道具: @item 名字 | 图标用的原版物品号 | 说明 (单行)
                self.flush(cur, path)
                cur = None
                parts = [x.strip() for x in im.group(1).split('|')]
                if len(parts) != 3 or not all(parts) or not parts[1].isdigit() or parts[0] in self.items:
                    self.errors.append('%s 第 %d 行: @item 要写成「名字 | 原版物品号 | 说明」且不重名' % (os.path.basename(path), ln))
                    continue
                self.items[parts[0]] = {'id': self.item(parts[0]), 'name': parts[0], 'icon': int(parts[1]), 'desc': parts[2]}
                continue
            m = re.match(r'^@(\d+|new|macro)\s+(.+)$', line.strip())
            if m:
                self.flush(cur, path)
                cur = (int(m.group(1)) if m.group(1).isdigit() else m.group(1), m.group(2).strip(), [], ln)
            elif cur is not None:
                cur[2].append((ln, line))
            elif line.strip() and not line.strip().startswith('#'):
                self.errors.append('%s 第 %d 行: 块外的内容' % (os.path.basename(path), ln))
        self.flush(cur, path)

    def flush(self, cur, path):
        if cur is None:
            return
        eid, head, lines, ln = cur
        n0 = len(self.errors)
        try:
            self.block(eid, head, lines, ln)
        except Err as e:
            self.errors.append('第 %d 行: %s' % (ln, e))
        for k in range(n0, len(self.errors)):
            self.errors[k] = os.path.basename(path) + ' ' + self.errors[k]


def load_battles(b):
    if not os.path.exists(BATTLES):
        return
    src = json.load(open(BATTLES, encoding='utf-8'))
    db = json.load(open(BATTLE_DB, encoding='utf-8'))
    bfs, objs = db['battlefields'], db['objs']
    enemy_ids = {int(e['id']) for r in bfs.values() for e in r.get('enemies', [])}
    ids = set()
    for name, e in src.items():
        where = 'battles.json「%s」' % name
        n = e.get('id')
        if not isinstance(n, int) or not 1 <= n <= 999 or n in ids:
            b.errors.append('%s: id 要是 1–999 且不重复' % where)
            continue
        ids.add(n)
        base = bfs.get(str(e.get('base')))
        if not base:
            b.errors.append('%s: base %s 不是原版战场' % (where, e.get('base')))
            continue
        used = set()
        for en in e.get('enemies', []):
            at, mid = en.get('at'), en.get('monster')
            if not isinstance(at, int) or not 0 <= at < len(base['enemies']) or at in used:
                b.errors.append('%s: 站位 %s 不对（base 有 %d 个位置）' % (where, at, len(base['enemies'])))
            elif 'status' in en and (not isinstance(en['status'], int) or en['status'] <= 0):
                b.errors.append('%s: status 要是正整数' % where)
            elif mid not in enemy_ids or str(mid) not in objs:
                b.errors.append('%s: 怪物 %s 没在原版任何战场里出现过' % (where, mid))
            used.add(at)
        if not e.get('enemies'):
            b.errors.append('%s: 没有敌人' % where)
        b.battles[name] = e


def main():
    check = '--check' in sys.argv
    b = Builder(load_events())
    load_battles(b)
    for f in sorted(os.listdir(SRC)):
        if f.endswith('.txt'):
            b.build_file(os.path.join(SRC, f))
    for n in sorted(set(b.used_items) - set(b.items)):
        b.errors.append('道具「%s」没有 @item 定义' % n)
    objs = json.load(open(BATTLE_DB, encoding='utf-8'))['objs']
    for n, it in b.items.items():
        if objs.get(str(it['icon']), {}).get('sub') != 209:
            b.errors.append('道具「%s」: 图标 %d 不是原版剧情物品' % (n, it['icon']))
    if b.errors:
        print('\n'.join('✗ ' + e for e in b.errors))
        sys.exit(1)
    # 同一事件多个补丁：按原版位置从后往前套也行，这里保持书写顺序（各补丁锚点互不重叠）
    b.link_before_entries()
    for w in b.warnings:
        print('! ' + w)
    data = {'events': {str(k): v for k, v in sorted(b.new_events.items())}, 'patches': {str(k): v for k, v in sorted(b.patches.items())}, 'flags': b.flags,
            'fragments': b.fragments, 'boxes': b.boxes,
            'items': {str(it['id']): {k: it[k] for k in ('name', 'icon', 'desc')} for it in b.items.values()},
            'battles': {str(e['id']): {k: e[k] for k in ('base', 'enemies') if k in e} for e in b.battles.values()}}
    n = sum(len(p['code']) for v in b.patches.values() for p in v)
    print('补丁: %d 个事件, %d 处, %d 条新指令; 旗标 %d 个; 梦的碎片 %d 条; 道具 %d 件' % (len(b.patches), sum(len(v) for v in b.patches.values()), n, len(b.flags), len(b.fragments), len(b.items)))
    if check:
        return
    json.dump(data, open(OUT, 'w', encoding='utf-8'), ensure_ascii=False, separators=(',', ':'))
    json.dump(b.flags, open(FLAGS, 'w', encoding='utf-8'), ensure_ascii=False, indent=1)
    json.dump(b.itreg, open(ITREG, 'w', encoding='utf-8'), ensure_ascii=False, indent=1)
    json.dump(b.evreg, open(EVREG, 'w', encoding='utf-8'), ensure_ascii=False, indent=1)
    print('写出', os.path.relpath(OUT, ROOT))


if __name__ == '__main__':
    main()

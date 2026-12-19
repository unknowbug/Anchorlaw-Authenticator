#!/usr/bin/env python3
"""AA 验证器（Anchorlaw Authenticator）UI 线框稿生成器 — FigCraft 命令脚本。

用法:
    python3 design/build_ui.py            # 写 design/scripts/screens.json
然后:
    flatpak run --filesystem=/home/Black/work --command=figcraft-cli ai.storyteller.figcraft \
        run design/scripts/screens.json --out design/figcraft/AA-Authenticator-v0.1.figcraft
    for each frame: figcraft-cli export --node <name> --out design/exports/<name>.png <file>
"""
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parent
W, H = 360, 800

SANS = "Noto Sans CJK SC"
MONO = "Liberation Mono"

LIGHT = dict(
    bg="#F1F3F5", surface="#FFFFFF", surface2="#F5F6F7", t1="#182431", t2="#5E6670",
    t3="#8A9099", brand="#0A59F7", brand_tint="#E7F0FF", warn="#ED6F21", warn_tint="#FFF1E6",
    danger="#E84026", success="#64BB5C", divider="#E5E7EA", track="#DCE7FB", tabbar="#FFFFFF",
    on_brand="#FFFFFF",
)
DARK = dict(
    bg="#000000", surface="#1C1C1E", surface2="#2A2A2C", t1="#E6E8EB", t2="#A3A9B3",
    t3="#7A8088", brand="#317AF7", brand_tint="#162741", warn="#FF9F5A", warn_tint="#3A2413",
    danger="#FF6B5B", success="#6FCF69", divider="#33353A", track="#1E3A66", tabbar="#1C1C1E",
    on_brand="#FFFFFF",
)

FONT_REG = 400
FONT_MED = 500
FONT_SEMI = 600
FONT_BOLD = 700


def T(x, y, s, size, color, weight=FONT_REG, fam=SANS, w=None, align=None, name=None,
      ls=None, lh=None):
    n = {"type": "text", "x": x, "y": y, "text": s, "props": {
        "fontSize": size, "fontWeight": weight, "fontFamily": fam, "fill": color}}
    if w is not None:
        n["width"] = w
    if align:
        n["props"]["textAlign"] = align
    if ls is not None:
        n["props"]["letterSpacing"] = ls
    if lh is not None:
        n["props"]["lineHeight"] = lh
    if name:
        n["name"] = name
    return n


def R(x, y, w, h, fill, r=0, name=None, stroke=None, sw=1):
    p = {"fills": [fill]}
    if r:
        p["cornerRadius"] = r
    if stroke:
        p["strokes"] = [stroke]
        p["strokeWeight"] = sw
    n = {"type": "rectangle", "x": x, "y": y, "width": w, "height": h, "props": p}
    if name:
        n["name"] = name
    return n


def E(x, y, w, h, fill=None, stroke=None, sw=2, name=None, arc_start=None, arc_sweep=None):
    p = {}
    if fill:
        p["fills"] = [fill]
    else:
        p["fill"] = "none"
    if stroke:
        p["strokes"] = [stroke]
        p["strokeWeight"] = sw
    if arc_start is not None:
        p["arcStart"] = arc_start
    if arc_sweep is not None:
        p["arcSweep"] = arc_sweep
    n = {"type": "ellipse", "x": x, "y": y, "width": w, "height": h, "props": p}
    if name:
        n["name"] = name
    return n


def V(x, y, path, bbox=None, scale=1.0, stroke=None, sw=2, fill=None, name=None, cap=None, touch_x=None, touch_y=None):
    """Vector node. (x, y) is the TOP-LEFT of the path's bounding box.

    FigCraft positions a vector layer at x/y + the path's own bbox min, and scales
    the path to width/height. We therefore subtract the bbox min*scale and set the
    size to bbox*scale so the rendered result lands exactly at (x, y) at 1:1.
    """
    if bbox is not None:
        bx, by, bw, bh = bbox
    else:
        bx, by, bw, bh = 0, 0, 24, 24
    px, py = x - bx * scale, y - by * scale
    p = {"fill": fill if fill else "none"}
    if stroke:
        p["strokes"] = [stroke]
        p["strokeWeight"] = sw
    if cap:
        p["strokeCap"] = cap
    n = {"type": "vector", "x": px, "y": py, "width": max(bw * scale, 0.01),
         "height": max(bh * scale, 0.01), "path": path, "props": p}
    if name:
        n["name"] = name
    return n


# ---------------- icons (24px design grid) ----------------

def icon_plus(x, y, c, size=22):
    k = size / 24
    return [V(x + 5 * k, y + 5 * k, "M12 5 L12 19 M5 12 L19 12", (5, 5, 14, 14), k,
              stroke=c, sw=2 * k, cap="round")]


def icon_search(x, y, c, size=22):
    k = size / 24
    return [E(x + 2 * k, y + 2 * k, 13 * k, 13 * k, stroke=c, sw=2 * k),
            V(x + 14.5 * k, y + 14.5 * k, "M14.5 14.5 L20 20", (14.5, 14.5, 5.5, 5.5), k,
              stroke=c, sw=2 * k, cap="round")]


def icon_back(x, y, c, size=24):
    k = size / 24
    return [V(x + 8 * k, y + 5 * k, "M15 5 L8 12 L15 19", (8, 5, 7, 14), k,
              stroke=c, sw=2.2 * k, cap="round")]


def icon_chevron(x, y, c, size=18):
    k = size / 24
    return [V(x + 9 * k, y + 5 * k, "M9 5 L16 12 L9 19", (9, 5, 7, 14), k,
              stroke=c, sw=2 * k, cap="round")]


def icon_copy_outline(x, y, c, size=24):
    return [R(x + 8, y + 2, 12, 15, "#00000000", r=2, stroke=c, sw=1.8),
            R(x + 4, y + 6, 12, 15, "#00000000", r=2, stroke=c, sw=1.8)]


def icon_gear(x, y, c, size=24):
    k = size / 24
    path = ("M19.4 15a1.65 1.65 0 0 0 .33 1.82l.06.06a2 2 0 0 1 0 2.83 2 2 0 0 1-2.83 0l-.06-.06"
            "a1.65 1.65 0 0 0-1.82-.33 1.65 1.65 0 0 0-1 1.51V21a2 2 0 0 1-2 2 2 2 0 0 1-2-2v-.09"
            "A1.65 1.65 0 0 0 9 19.4a1.65 1.65 0 0 0-1.82.33l-.06.06a2 2 0 0 1-2.83 0 2 2 0 0 1 0-2.83"
            "l.06-.06a1.65 1.65 0 0 0 .33-1.82 1.65 1.65 0 0 0-1.51-1H3a2 2 0 0 1-2-2 2 2 0 0 1 2-2h.09"
            "A1.65 1.65 0 0 0 4.6 9a1.65 1.65 0 0 0-.33-1.82l-.06-.06a2 2 0 0 1 0-2.83 2 2 0 0 1 2.83 0"
            "l.06.06a1.65 1.65 0 0 0 1.82.33H9a1.65 1.65 0 0 0 1-1.51V3a2 2 0 0 1 2-2 2 2 0 0 1 2 2v.09"
            "a1.65 1.65 0 0 0 1 1.51 1.65 1.65 0 0 0 1.82-.33l.06-.06a2 2 0 0 1 2.83 0 2 2 0 0 1 0 2.83"
            "l-.06.06a1.65 1.65 0 0 0-.33 1.82V9a1.65 1.65 0 0 0 1.51 1H21a2 2 0 0 1 2 2 2 2 0 0 1-2 2h-.09"
            "a1.65 1.65 0 0 0-1.51 1z")
    return [V(x + 1 * k, y + 1 * k, path, (1, 1, 22, 22), k, stroke=c, sw=1.6 * k),
            E(x + 9 * k, y + 9 * k, 6 * k, 6 * k, stroke=c, sw=1.6 * k)]


def icon_key(x, y, c, size=24):
    k = size / 24
    return [E(x + 1 * k, y + 1 * k, 13 * k, 13 * k, stroke=c, sw=2 * k),
            V(x + 11 * k, y + 11 * k, "M11 11 L21 21 M15.5 15.5 L18.5 12.5 M18 18 L21 15",
              (11, 11, 10, 10), k, stroke=c, sw=2 * k, cap="round")]


def icon_qr(x, y, c, size=24):
    return [R(x + 2, y + 2, 7, 7, c, r=1.5), R(x + 15, y + 2, 7, 7, c, r=1.5),
            R(x + 2, y + 15, 7, 7, c, r=1.5), R(x + 15, y + 15, 3, 3, c, r=0.8),
            R(x + 19, y + 19, 3, 3, c, r=0.8), R(x + 15, y + 19, 3, 3, c, r=0.8),
            R(x + 19, y + 15, 3, 3, c, r=0.8)]


def icon_pencil(x, y, c, size=24):
    k = size / 24
    return [V(x + 4 * k, y + 5 * k, "M4 20 L4.5 16.5 L16 5 L19 8 L7.5 19.5 Z M14 7 L17 10",
              (4, 5, 15, 15), k, stroke=c, sw=2 * k, cap="round")]


def icon_photo(x, y, c, size=24):
    return [R(x + 2, y + 4, 20, 16, "#00000000", r=3, stroke=c, sw=2),
            E(x + 6, y + 8, 4, 4, fill=c),
            V(x + 3 * (size / 24), y + 12 * (size / 24), "M3 18 L9 12 L13 16 L16 13 L21 18",
              (3, 12, 18, 6), size / 24, stroke=c, sw=2 * (size / 24), cap="round")]


def icon_sort(x, y, c, size=22):
    k = size / 24
    return [V(x + 5 * k, y + 4 * k, "M9 4 L9 20 M5 8 L9 4 L13 8", (5, 4, 8, 16), k,
              stroke=c, sw=1.8 * k, cap="round"),
            V(x + 12 * k, y + 4 * k, "M15 20 L15 4 M11 16 L15 20 L19 16", (11, 4, 8, 16), k,
              stroke=c, sw=1.8 * k, cap="round")]


def icon_drag(x, y, c, size=22):
    k = size / 24
    return [V(x + 5 * k, y + 7 * k, "M5 7 L19 7 M5 12 L19 12 M5 17 L19 17", (5, 7, 14, 10), k,
              stroke=c, sw=1.8 * k, cap="round")]


def icon_more(x, y, c, size=24):
    return [E(x + 2, y + 9, 5, 5, fill=c), E(x + 10, y + 9, 5, 5, fill=c), E(x + 18, y + 9, 5, 5, fill=c)]


def icon_lock(x, y, c, size=24):
    k = size / 24
    return [R(x + 5 * k, y + 10 * k, 14 * k, 11 * k, c, r=3 * k),
            arc_vec(x + 12 * k, y + 8 * k, 4 * k, 180, 180, c, 2.4 * k),
            R(x + 8 * k - 1.2 * k, y + 8 * k, 2.4 * k, 3.4 * k, c),
            R(x + 16 * k - 1.2 * k, y + 8 * k, 2.4 * k, 3.4 * k, c)]


def arc_vec(cx, cy, r, start_deg, sweep_deg, color, sw, name=None):
    """Draw a circular arc as a polyline vector (ellipse arcs close like a pie)."""
    import math
    n = max(8, int(abs(sweep_deg) / 2.5))
    pts = []
    for i in range(n + 1):
        a = math.radians(start_deg + sweep_deg * i / n)
        px = cx + r * math.cos(a)
        py = cy + r * math.sin(a)
        pts.append((px, py))
    xs = [q[0] for q in pts]
    ys = [q[1] for q in pts]
    bx, by = min(xs), min(ys)
    bw, bh = max(xs) - bx, max(ys) - by
    d = f"M {pts[0][0]:.2f} {pts[0][1]:.2f} " + " ".join(f"L {px:.2f} {py:.2f}" for px, py in pts[1:])
    node = {"type": "vector", "x": 0, "y": 0, "width": max(bw, 0.01), "height": max(bh, 0.01),
            "path": d, "props": {"fill": "none", "strokes": [color], "strokeWeight": sw, "strokeCap": "round"}}
    if name:
        node["name"] = name
    return node


# ---------------- shared chrome ----------------

def status_bar(p):
    """Mock 状态栏：只画时间与极简指示，避免注意力。"""
    return [T(20, 14, "9:41", 13, p["t1"], weight=FONT_SEMI)]


def top_bar(p, title, back=False, right_icons=()):
    out = []
    if back:
        out += icon_back(16, 50, p["t1"])
        out.append(T(48, 50, title, 20, p["t1"], weight=FONT_SEMI))
    else:
        out.append(T(20, 46, title, 28, p["t1"], weight=FONT_BOLD))
    for fn, x in right_icons:
        out += fn(x, 54, p["t1"])
    return out


def tab_bar(p, active, dark=False):
    y0 = H - 72
    out = [R(0, y0, W, 72, p["tabbar"]), R(0, y0, W, 0.5, p["divider"]),
           R(0, H - 16, W, 16, p["tabbar"])]
    # tab 1: 验证码
    c1 = p["brand"] if active == 0 else p["t3"]
    out += icon_key(90 - 12, y0 + 8, c1, 24)
    out.append(T(90 - 40, y0 + 36, "验证码", 11, c1, w=80, align="center"))
    # tab 2: 设置
    c2 = p["brand"] if active == 1 else p["t3"]
    out += icon_gear(270 - 11, y0 + 7, c2, 22)
    out.append(T(270 - 40, y0 + 36, "设置", 11, c2, w=80, align="center"))
    return out


def home_indicator(p):
    return [R(120, H - 8, 120, 4, p["t1"], r=2)]


def avatar(x, y, d, letter, color):
    out = [E(x, y, d, d, fill=color),
           T(x, y + d * 0.22, letter, d * 0.42, "#FFFFFF", weight=FONT_SEMI, w=d, align="center")]
    return out


def countdown_ring(p, x, y, d, remaining, total, warn=False):
    c = p["warn"] if warn else p["brand"]
    sweep = 360 * remaining / total
    out = [E(x, y, d, d, stroke=p["track"], sw=2.5),
           arc_vec(x + d / 2, y + d / 2, d / 2, -90, sweep, c, 2.5),
           T(x, y + d * 0.24, str(remaining), d * 0.36, c, weight=FONT_SEMI, w=d, align="center")]
    return out


def text_w(s, size):
    """粗略估算单行文本宽度（拉丁约 0.55em，CJK 约 1em）。"""
    return sum(size * (1.0 if ord(ch) > 0x2E7F else 0.56) for ch in s)


def switch(p, x, y, on=False):
    """44x26 开关：on=品牌色轨道、圆点在右；off=灰轨道、圆点在左。"""
    out = [R(x, y, 44, 26, p["brand"] if on else p["divider"], r=13)]
    kx = x + 24 if on else x + 4
    out.append(E(kx, y + 3, 20, 20, fill="#FFFFFF"))
    return out


def account_card(p, y, issuer, account, code, remaining, letter, color, tier=False, warn=False,
                 show_code=False, reorder=False):
    x, w = 16, W - 32
    out = []
    if not show_code:
        h = 76
        out.append(R(x, y, w, h, p["surface"], r=18))
        out += avatar(x + 16, y + 16, 44, letter, color)
        out.append(T(x + 72, y + 14, issuer, 17, p["t1"], weight=FONT_SEMI))
        out.append(T(x + 72, y + 40, account, 13, p["t2"]))
        if reorder:
            out += icon_drag(x + w - 34, y + 27, p["t3"], 20)
        else:
            out += icon_chevron(x + w - 32, y + 29, p["t3"], 18)
        return out
    h = 116
    out.append(R(x, y, w, h, p["surface"], r=18))
    out += avatar(x + 16, y + 14, 44, letter, color)
    out.append(T(x + 72, y + 14, issuer, 17, p["t1"], weight=FONT_SEMI))
    out.append(T(x + 72, y + 40, account, 13, p["t2"]))
    code_color = p["warn"] if warn else p["t1"]
    out.append(T(x + 72, y + 68, code, 28, code_color, weight=FONT_SEMI, fam=MONO))
    out += countdown_ring(p, x + w - 42, y + 70, 26, remaining, 30, warn=warn)
    return out


# ---------------- screens ----------------

def screen_gate(p):
    ch = status_bar(p)
    # lock glyph
    ch += [E(W / 2 - 48, 196, 96, 96, fill=p["brand_tint"])]
    ch += icon_lock(W / 2 - 28, 214, p["brand"], 56)
    ch.append(T(0, 330, "AA验证器", 26, p["t1"], weight=FONT_BOLD, w=W, align="center"))
    ch.append(T(0, 374, "需要验证身份后才能查看验证码", 15, p["t2"], w=W, align="center"))
    ch.append(R(40, 450, 280, 48, p["brand"], r=24))
    ch.append(T(40, 463, "验证身份", 17, p["on_brand"], weight=FONT_SEMI, w=280, align="center"))
    ch.append(T(0, 524, "重新检测认证方式", 14, p["brand"], w=W, align="center"))
    return ch


def screen_vault(p, show=False):
    ch = status_bar(p)
    ch += top_bar(p, "验证码", right_icons=[(icon_search, 272), (icon_plus, 316), (icon_sort, 228)])
    cards = [
        ("GitHub", "me@x.com", "123 456", 24, "G", "#24292F", False, False),
        ("AWS", "root@corp", "654 321", 4, "A", "#ED6F21", True, True),
        ("Google", "alice@gmail.com", "891 042", 18, "G", "#1A73E8", False, False),
        ("Steam", "steamuser_01", "512 930", 11, "S", "#1B2838", False, False),
        ("Apple", "alice@icloud.com", "904 776", 8, "A", "#333333", False, False),
    ]
    if show:
        cards = cards[:4]
    y = 104
    for c in cards:
        ch += account_card(p, y, *c, show_code=show)
        y += 126 if show else 86
    ch += tab_bar(p, 0) + home_indicator(p)
    return ch


def screen_plus_menu(p):
    """默认列表 + 右上「+」弹出菜单（显示一次性密码 开关为关）。"""
    ch = screen_vault(p, show=False)
    mx, my, mw, mh = 124, 88, 220, 212
    # panel
    ch.append(R(mx, my, mw, mh, p["surface"], r=18))
    items = [("扫描二维码", icon_qr), ("手动输入密钥", icon_pencil), ("从相册选择", icon_photo)]
    for i, (label, icon) in enumerate(items):
        iy = my + 6 + i * 46
        ch += icon(mx + 16, iy + 13, p["t1"], 20)
        ch.append(T(mx + 48, iy + 12, label, 15, p["t1"]))
    ch.append(R(mx + 16, my + 148, mw - 32, 0.5, p["divider"]))
    ch.append(T(mx + 16, my + 168, "显示一次性密码", 15, p["t1"]))
    ch += switch(p, mx + mw - 16 - 44, my + 166, on=False)
    return ch


def screen_sort_mode(p):
    """手动排序模式：长按拖动，右上「完成」。"""
    ch = status_bar(p)
    ch.append(T(20, 50, "排序", 20, p["t1"], weight=FONT_SEMI))
    ch.append(T(260, 52, "完成", 15, p["brand"], weight=FONT_SEMI, w=84, align="right"))
    ch.append(T(20, 96, "长按拖动卡片，调整验证码显示顺序", 12, p["t3"]))
    cards = [
        ("GitHub", "me@x.com", "123 456", 24, "G", "#24292F", False, False),
        ("AWS", "root@corp", "654 321", 4, "A", "#ED6F21", True, True),
        ("Google", "alice@gmail.com", "891 042", 18, "G", "#1A73E8", False, False),
        ("Steam", "steamuser_01", "512 930", 11, "S", "#1B2838", False, False),
        ("Apple", "alice@icloud.com", "904 776", 8, "A", "#333333", False, False),
    ]
    y = 128
    for c in cards:
        ch += account_card(p, y, *c, show_code=False, reorder=True)
        y += 86
    return ch


def screen_empty(p):
    ch = status_bar(p)
    ch += top_bar(p, "验证码", right_icons=[(icon_search, 272), (icon_plus, 316), (icon_sort, 228)])
    ch += [E(W / 2 - 44, 210, 88, 88, fill=p["brand_tint"])]
    ch += icon_key(W / 2 - 20, 234, p["brand"], 40)
    ch.append(T(0, 330, "还没有验证码", 18, p["t1"], weight=FONT_SEMI, w=W, align="center"))
    ch.append(T(30, 362, "扫一扫 otpauth:// 二维码，或手动输入密钥", 13, p["t2"], w=300, align="center"))
    ch.append(R(80, 410, 200, 44, p["brand"], r=22))
    ch.append(T(80, 421, "扫码添加", 15, p["on_brand"], weight=FONT_SEMI, w=200, align="center"))
    ch.append(T(0, 470, "手动输入密钥", 14, p["brand"], w=W, align="center"))
    ch += tab_bar(p, 0) + home_indicator(p)
    return ch


def screen_detail(p):
    ch = status_bar(p)
    ch += icon_back(16, 50, p["t1"])
    ch.append(T(48, 50, "GitHub", 20, p["t1"], weight=FONT_SEMI))
    ch += icon_more(312, 50, p["t1"])
    # big ring with remaining seconds
    ch += [E(W / 2 - 70, 128, 140, 140, stroke=p["track"], sw=9),
           arc_vec(W / 2, 198, 70, -90, 360 * 24 / 30, p["brand"], 9)]
    ch.append(T(0, 175, "24", 40, p["brand"], weight=FONT_BOLD, fam=SANS, w=W, align="center"))
    ch.append(T(0, 222, "秒", 12, p["t2"], w=W, align="center"))
    ch.append(T(0, 288, "me@x.com", 14, p["t2"], w=W, align="center"))
    ch.append(T(0, 318, "123 456", 54, p["t1"], weight=FONT_SEMI, fam=MONO, w=W, align="center"))
    ch.append(T(0, 388, "点击复制验证码", 12, p["t3"], w=W, align="center"))
    return ch


def screen_add(p):
    ch = status_bar(p)
    ch += icon_back(16, 50, p["t1"])
    ch.append(T(48, 50, "添加验证码", 20, p["t1"], weight=FONT_SEMI))
    ch.append(T(20, 104, "选择一种方式添加你的 TOTP 账户", 13, p["t2"]))
    cards = [
        ("扫描二维码", "扫描 otpauth:// 二维码", icon_qr, 100),
        ("手动输入密钥", "输入 Base32 密钥与账号信息", icon_pencil, 214),
        ("从相册选择", "识别图片中的二维码", icon_photo, 328),
    ]
    for title, sub, icon, y in cards:
        ch.append(R(16, y, W - 32, 96 if title != "从相册选择" else 80, p["surface"], r=18))
        ch.append(E(32, y + 24, 44, 44, fill=p["brand_tint"]))
        ch += icon(44, y + 36, p["brand"], 20)
        ch.append(T(90, y + 24, title, 17, p["t1"], weight=FONT_SEMI))
        ch.append(T(90, y + 50, sub, 13, p["t2"]))
        ch += icon_chevron(W - 40, y + 36, p["t3"], 18)
    return ch


def input_field(p, y, label, placeholder, value_color=None, mono=False, value=None):
    out = [T(20, y, label, 13, p["t2"])]
    out.append(R(16, y + 22, W - 32, 48, p["surface"], r=12))
    out.append(T(28, y + 35, value if value else placeholder, 15,
                 p["t1"] if value else p["t3"], fam=MONO if mono else SANS))
    return out


def screen_manual(p):
    ch = status_bar(p)
    ch += icon_back(16, 50, p["t1"])
    ch.append(T(48, 50, "手动输入密钥", 20, p["t1"], weight=FONT_SEMI))
    ch += input_field(p, 112, "发行方", "如 GitHub", value="GitHub")
    ch += input_field(p, 194, "账号", "如 me@example.com", value="me@x.com")
    ch += input_field(p, 276, "密钥（Base32）", "如 JBSWY3DPEHPK3PXP", mono=True, value="JBSWY3DPEHPK3PXP")
    # advanced section
    ch.append(R(16, 372, W - 32, 16, p["bg"]))
    ch.append(T(20, 372, "高级", 13, p["t2"]))
    ch += icon_chevron(300, 374, p["t2"], 16)
    # algorithm segmented
    ch.append(T(20, 406, "算法", 13, p["t2"]))
    sx, sy, sw2 = 16, 430, W - 32
    ch.append(R(sx, sy, sw2, 40, p["surface2"], r=12))
    ch.append(R(sx + 4, sy + 4, (sw2 - 8) / 3, 32, p["surface"], r=9))
    for i, lab in enumerate(["SHA1", "SHA256", "SHA512"]):
        ch.append(T(sx + i * (sw2 - 8) / 3, sy + 11, lab, 14, p["t1"] if i == 0 else p["t3"],
                    weight=FONT_SEMI if i == 0 else FONT_REG, w=(sw2 - 8) / 3, align="center"))
    # digits segmented
    ch.append(T(20, 490, "位数", 13, p["t2"]))
    sy = 514
    ch.append(R(sx, sy, sw2, 40, p["surface2"], r=12))
    ch.append(R(sx + 4, sy + 4, (sw2 - 8) / 2, 32, p["surface"], r=9))
    for i, lab in enumerate(["6", "8"]):
        ch.append(T(sx + i * (sw2 - 8) / 2, sy + 11, lab, 14, p["t1"] if i == 0 else p["t3"],
                    weight=FONT_SEMI if i == 0 else FONT_REG, w=(sw2 - 8) / 2, align="center"))
    # period
    ch.append(T(20, 574, "周期（秒）", 13, p["t2"]))
    ch.append(R(16, 598, W - 32, 48, p["surface"], r=12))
    ch.append(T(28, 611, "30", 15, p["t1"], fam=MONO))
    # note
    ch.append(T(20, 664, "密钥只保存在本机加密存储，不会上传明文。", 12, p["t3"]))
    # primary
    ch.append(R(16, 724, W - 32, 48, p["brand"], r=24))
    ch.append(T(16, 737, "添加", 16, p["on_brand"], weight=FONT_SEMI, w=W - 32, align="center"))
    return ch


def screen_settings(p):
    ch = status_bar(p)
    ch += top_bar(p, "设置")
    # account / backup group
    y = 110
    ch.append(R(16, y, W - 32, 3 * 56, p["surface"], r=18))
    rows = [("华为账号", "未绑定"), ("备份与恢复", "上次成功：12-18 21:30"), ("转移账户", "")]
    for i, (k, v) in enumerate(rows):
        ry = y + i * 56
        ch.append(T(32, ry + 19, k, 15, p["t1"]))
        if v:
            ch.append(T(120, ry + 21, v, 12, p["t2"], w=180, align="right"))
        ch += icon_chevron(324, ry + 20, p["t3"], 16)
        if i < 2:
            ch.append(R(32, ry + 56, W - 64, 0.5, p["divider"]))
    # L2 row
    y = 306
    ch.append(T(20, y - 22, "安全", 12, p["t3"]))
    ch.append(R(16, y, W - 32, 2 * 56, p["surface"], r=18))
    rows2 = [("隐私口令（L2）", "未设置"), ("免重复认证", "关闭")]
    for i, (k, v) in enumerate(rows2):
        ry = y + i * 56
        ch.append(T(32, ry + 19, k, 15, p["t1"]))
        ch.append(T(120, ry + 21, v, 12, p["t2"], w=180, align="right"))
        ch += icon_chevron(324, ry + 20, p["t3"], 16)
        if i == 0:
            ch.append(R(32, ry + 56, W - 64, 0.5, p["divider"]))
    # about
    y = 458
    ch.append(T(20, y - 22, "其他", 12, p["t3"]))
    ch.append(R(16, y, W - 32, 2 * 56, p["surface"], r=18))
    rows3 = [("关于验证器", "1.0.0 (1)"), ("隐私政策", "")]
    for i, (k, v) in enumerate(rows3):
        ry = y + i * 56
        ch.append(T(32, ry + 19, k, 15, p["t1"]))
        if v:
            ch.append(T(120, ry + 21, v, 12, p["t2"], w=180, align="right"))
        ch += icon_chevron(324, ry + 20, p["t3"], 16)
        if i == 0:
            ch.append(R(32, ry + 56, W - 64, 0.5, p["divider"]))
    ch.append(T(20, 608, "建议在系统设置中开启防窥保护（设置 > 隐私和安全 > 防窥保护）。开启超级隐私模式后，相机不可用，无法扫描二维码添加 2FA 条目；可改用手动输入或从相册选择。", 11, p["t3"], w=W - 40, lh=16))
    ch.append(T(0, 690, "清空本机数据", 13, p["danger"], w=W, align="center"))
    ch += tab_bar(p, 1) + home_indicator(p)
    return ch


def screen_l2_status(p):
    """设置 → 隐私口令（L2）状态页（未启用）。"""
    ch = status_bar(p)
    ch += icon_back(16, 50, p["t1"])
    ch.append(T(48, 50, "隐私口令（L2）", 20, p["t1"], weight=FONT_SEMI))
    ch.append(T(20, 108, "启用后，华为账号云空间的备份会用隐私口令再加密一层；服务端无法解密，恢复备份时需要输入口令。",
                13, p["t2"], w=W - 40, lh=20))
    # status card
    ch.append(R(16, 196, W - 32, 148, p["surface"], r=18))
    ch.append(T(32, 214, "状态", 14, p["t2"]))
    ch.append(T(200, 214, "未启用", 14, p["t1"], w=128, align="right"))
    ch.append(R(32, 248, W - 64, 0.5, p["divider"]))
    ch.append(T(32, 262, "云端备份", 14, p["t2"]))
    ch.append(T(200, 262, "L1（无需口令）", 14, p["t1"], w=128, align="right"))
    ch.append(R(32, 296, W - 64, 0.5, p["divider"]))
    ch.append(T(32, 310, "上次修改", 14, p["t2"]))
    ch.append(T(200, 310, "—", 14, p["t1"], w=128, align="right"))
    # primary
    ch.append(R(16, 372, W - 32, 48, p["brand"], r=24))
    ch.append(T(16, 385, "启用隐私口令", 16, p["on_brand"], weight=FONT_SEMI, w=W - 32, align="center"))
    ch.append(T(20, 440, "忘记口令只能通过恢复码找回；两者都遗失时，L2 云端备份将无法恢复（本机数据不受影响）。",
                12, p["t3"], w=W - 40, lh=18))
    return ch


def screen_l2_confirm(p):
    """设置页点「启用隐私口令」后的提醒窗。"""
    ch = screen_l2_status(p)
    ch.append(R(0, 0, W, H, "#0000008C"))
    dx, dy, dw, dh = 28, 226, 304, 330
    ch.append(R(dx, dy, dw, dh, p["surface"], r=20))
    ch.append(T(dx + 24, dy + 24, "启用隐私口令（L2）？", 17, p["t1"], weight=FONT_SEMI))
    ch.append(T(dx + 24, dy + 62,
                "启用后，华为账号云空间的备份会用隐私口令再加密一层。\n"
                "恢复备份时，如果隐私口令遗失，将无法恢复云端备份中的 2FA 数据。\n"
                "恢复码可代替口令；恢复码也遗失则永久无法恢复。\n"
                "下次上传将覆盖云端现有备份并标记为 L2。",
                13, p["t2"], w=dw - 48, lh=21))
    ch.append(R(dx + 24, dy + 242, dw - 48, 0.5, p["divider"]))
    ch.append(R(dx + dw / 2, dy + 256, 0.5, 42, p["divider"]))
    ch.append(T(dx, dy + 268, "取消", 16, p["t2"], w=dw / 2, align="center"))
    ch.append(T(dx + dw / 2, dy + 268, "继续", 16, p["brand"], weight=FONT_SEMI, w=dw / 2, align="center"))
    return ch


def screen_l2_setup(p):
    ch = status_bar(p)
    ch += icon_back(16, 50, p["t1"])
    ch.append(T(48, 50, "设置隐私口令", 20, p["t1"], weight=FONT_SEMI))
    ch.append(T(20, 108, "启用后，云端备份会用你设置的口令再加密一层；服务端无法解密。",
                13, p["t2"], w=W - 40, lh=20))
    ch += input_field(p, 178, "口令", "至少 10 位")
    ch += input_field(p, 264, "确认口令", "再次输入口令")
    ch.append(T(20, 344, "至少 10 位；简单或重复口令会被拒绝（如 1234567890、aaaaaaaaaa）", 11, p["t3"], w=W - 40, lh=16))
    # checkbox
    ch.append(R(20, 396, 20, 20, "#00000000", r=5, stroke=p["t3"], sw=1.6))
    ch.append(T(50, 394, "我已知晓：恢复备份时，隐私口令遗失将无法恢复云端备份；恢复码可代替口令，恢复码也遗失则永久无法恢复。",
                12, p["t2"], w=W - 72, lh=18))
    ch.append(R(16, 724, W - 32, 48, p["brand"], r=24))
    ch.append(T(16, 737, "下一步", 16, p["on_brand"], weight=FONT_SEMI, w=W - 32, align="center"))
    return ch


def screen_recovery(p):
    ch = status_bar(p)
    ch += icon_back(16, 50, p["t1"])
    ch.append(T(48, 50, "恢复码 · 仅显示这一次", 20, p["t1"], weight=FONT_SEMI))
    ch.append(T(20, 104, "请抄下并离线保存；若隐私口令与恢复码都已遗失，L2 云端备份将无法恢复（本机数据不受影响）。", 13, p["t2"], w=W - 40, lh=20))
    ch.append(T(20, 148, "本页允许截屏保存。", 12, p["t3"]))
    ch.append(R(24, 178, W - 48, 148, p["surface"], r=18))
    ch.append(T(24, 214, "3F2A 9C1B 77E0 45D8", 21, p["t1"], fam=MONO, weight=FONT_SEMI, w=W - 48, align="center", ls=1))
    ch.append(T(24, 254, "B1C4 0A99 F3D2 6E71", 21, p["t1"], fam=MONO, weight=FONT_SEMI, w=W - 48, align="center", ls=1))
    ch.append(T(0, 352, "复制恢复码", 14, p["brand"], w=W, align="center"))
    ch.append(R(20, 410, 20, 20, "#00000000", r=5, stroke=p["t3"], sw=1.6))
    ch.append(T(50, 412, "我已抄写并妥善保存", 14, p["t1"]))
    ch.append(R(16, 724, W - 32, 48, p["brand"], r=24))
    ch.append(T(16, 737, "下一步", 16, p["on_brand"], weight=FONT_SEMI, w=W - 32, align="center"))
    return ch


def qr_pseudo(x, y, box, seed="transfer", color="#182431"):
    """MOCK 用伪二维码（真机用迁移码生成；这里只画出样子）。"""
    import random
    n = 25
    m = box / n
    rnd = random.Random(seed)
    grid = [[rnd.random() < 0.48 for _ in range(n)] for _ in range(n)]

    def finder(r0, c0):
        for i in range(7):
            for j in range(7):
                dark = (i in (0, 6) or j in (0, 6)) or (2 <= i <= 4 and 2 <= j <= 4)
                grid[r0 + i][c0 + j] = dark

    finder(0, 0)
    finder(0, n - 7)
    finder(n - 7, 0)
    parts = []
    for r in range(n):
        for c in range(n):
            if grid[r][c]:
                px, py = c * m, r * m
                parts.append(f"M{px:.2f} {py:.2f}h{m:.2f}v{m:.2f}h{-m:.2f}Z")
    return V(x, y, " ".join(parts), (0, 0, box, box), 1.0, fill=color, name="QR")


def screen_backup_logged_out(p):
    ch = status_bar(p)
    ch += icon_back(16, 50, p["t1"])
    ch.append(T(48, 50, "备份与恢复", 20, p["t1"], weight=FONT_SEMI))
    ch.append(T(20, 104, "华为账号", 12, p["t3"]))
    ch.append(R(16, 126, W - 32, 150, p["surface"], r=18))
    ch.append(T(32, 146, "未登录", 15, p["t1"], weight=FONT_SEMI))
    ch.append(T(32, 172, "登录后可手动上传备份；不会自动上传。", 12, p["t2"]))
    ch.append(R(32, 204, W - 64, 40, p["brand"], r=20))
    ch.append(T(32, 215, "登录华为账号", 14, p["on_brand"], weight=FONT_SEMI, w=W - 64, align="center"))
    ch.append(T(20, 300, "云端备份", 12, p["t3"]))
    ch.append(R(16, 322, W - 32, 56, p["surface"], r=18))
    ch.append(T(32, 340, "云端备份", 14, p["t1"]))
    ch.append(T(180, 340, "—", 12, p["t2"], w=148, align="right"))
    ch.append(T(20, 400, "软件设计：不会自动上传。服务器只保留一份备份；手动上传前会检查云端，已有备份时询问是否覆盖。仅当本机没有任何条目且已登录时，才会自动下载云端备份。系统云备份只同步导出留痕，不含验证码与密钥。",
                12, p["t3"], w=W - 40, lh=18))
    return ch


def screen_backup_logged_in(p, has_backup=False, local_count=3):
    ch = status_bar(p)
    ch += icon_back(16, 50, p["t1"])
    ch.append(T(48, 50, "备份与恢复", 20, p["t1"], weight=FONT_SEMI))
    ch.append(T(20, 104, "华为账号", 12, p["t3"]))
    ch.append(R(16, 126, W - 32, 76, p["surface"], r=18))
    ch.append(T(32, 142, "已登录", 15, p["t1"], weight=FONT_SEMI))
    ch.append(T(140, 144, "138****8888", 12, p["t2"], w=188, align="right"))
    ch.append(T(32, 168, "退出登录", 12, p["brand"]))
    ch.append(T(20, 226, "数据情况", 12, p["t3"]))
    ch.append(R(16, 248, W - 32, 200, p["surface"], r=18))
    rows = [("本机条目", f"{local_count} 个"),
            ("云端备份", "12 个条目" if has_backup else "无备份"),
            ("上次备份", "2026-12-18 21:30" if has_backup else "—")]
    for i, (k, v) in enumerate(rows):
        ry = 262 + i * 34
        ch.append(T(32, ry, k, 14, p["t1"]))
        ch.append(T(180, ry, v, 12, p["t2"], w=148, align="right"))
        if i < 2:
            ch.append(R(32, ry + 26, W - 64, 0.5, p["divider"]))
    ch.append(R(32, 366, W - 64, 40, p["brand"], r=20))
    ch.append(T(32, 377, "上传并覆盖云端备份" if has_backup else "上传备份", 14, p["on_brand"],
                weight=FONT_SEMI, w=W - 64, align="center"))
    if has_backup:
        ch.append(T(0, 414, "从云端恢复（覆盖本机）", 13, p["danger"], w=W, align="center"))
        ch.append(T(0, 436, "删除云端备份", 13, p["danger"], w=W, align="center"))
    ch.append(T(20, 480, "不会自动上传。上传或恢复前都会先确认覆盖。仅当本机为空且已登录时自动下载云端备份。系统云备份只同步导出留痕。",
                12, p["t3"], w=W - 40, lh=18))
    return ch


def screen_data_conflict(p):
    """登录后：本机有条目 + 云端有备份 → 数据对照提醒窗（不自动合并/覆盖）。"""
    ch = screen_backup_logged_in(p, has_backup=True, local_count=3)
    ch.append(R(0, 0, W, H, "#0000008C"))
    dx, dy, dw, dh = 28, 236, 304, 326
    ch.append(R(dx, dy, dw, dh, p["surface"], r=20))
    ch.append(T(dx + 24, dy + 24, "本机与云端都有数据", 17, p["t1"], weight=FONT_SEMI))
    ch.append(T(dx + 24, dy + 62,
                "本机：3 个条目\n云端：12 个条目 · 备份于 2026-12-18 21:30\n\n不会自动合并或覆盖。\n请选择如何处理：",
                13, p["t2"], w=dw - 48, lh=21))
    ch.append(R(dx + 24, dy + 210, dw - 48, 0.5, p["divider"]))
    ch.append(R(dx + dw / 2, dy + 224, 0.5, 42, p["divider"]))
    ch.append(T(dx, dy + 236, "保持本机", 16, p["t2"], w=dw / 2, align="center"))
    ch.append(T(dx + dw / 2, dy + 236, "用云端覆盖", 16, p["danger"], weight=FONT_SEMI, w=dw / 2, align="center"))
    return ch


def screen_cloud_restore_confirm(p):
    """从云端恢复 → 覆盖本机的二次确认。"""
    ch = screen_backup_logged_in(p, has_backup=True, local_count=3)
    ch.append(R(0, 0, W, H, "#0000008C"))
    dx, dy, dw, dh = 28, 236, 304, 310
    ch.append(R(dx, dy, dw, dh, p["surface"], r=20))
    ch.append(T(dx + 24, dy + 24, "用云端备份覆盖本机？", 17, p["t1"], weight=FONT_SEMI))
    ch.append(T(dx + 24, dy + 62,
                "本机的 3 个条目将被删除，并替换为云端的 12 个条目（2026-12-18 21:30）。\n此操作无法撤销。\n继续后需要系统身份验证（PIN 或生物识别）。",
                13, p["t2"], w=dw - 48, lh=21))
    ch.append(R(dx + 24, dy + 196, dw - 48, 0.5, p["divider"]))
    ch.append(R(dx + dw / 2, dy + 210, 0.5, 42, p["divider"]))
    ch.append(T(dx, dy + 222, "取消", 16, p["t2"], w=dw / 2, align="center"))
    ch.append(T(dx + dw / 2, dy + 222, "覆盖本机", 16, p["danger"], weight=FONT_SEMI, w=dw / 2, align="center"))
    return ch


def screen_backup_overwrite(p):
    ch = screen_backup_logged_in(p, has_backup=True)
    ch.append(R(0, 0, W, H, "#0000008C"))
    dx, dy, dw, dh = 28, 246, 304, 290
    ch.append(R(dx, dy, dw, dh, p["surface"], r=20))
    ch.append(T(dx + 24, dy + 24, "服务器上已存在备份", 17, p["t1"], weight=FONT_SEMI))
    ch.append(T(dx + 24, dy + 62,
                "云端已有一份备份：\n2026-12-18 21:30 · 12 个条目\n\n覆盖后旧备份将被替换，且无法找回。\n继续后需要系统身份验证（PIN 或生物识别）。",
                13, p["t2"], w=dw - 48, lh=21))
    ch.append(R(dx + 24, dy + 204, dw - 48, 0.5, p["divider"]))
    ch.append(R(dx + dw / 2, dy + 218, 0.5, 42, p["divider"]))
    ch.append(T(dx, dy + 230, "取消", 16, p["t2"], w=dw / 2, align="center"))
    ch.append(T(dx + dw / 2, dy + 230, "覆盖上传", 16, p["danger"], weight=FONT_SEMI, w=dw / 2, align="center"))
    return ch


def screen_auto_restore(p):
    ch = screen_vault(p, show=False)
    tw = 280
    tx = (W - tw) / 2
    ch.append(R(tx, 96, tw, 40, p["t1"], r=20))
    ch.append(T(tx, 107, "已从云端备份恢复 12 个条目", 13, "#FFFFFF", w=tw, align="center"))
    return ch


def screen_transfer_entry(p):
    ch = status_bar(p)
    ch += icon_back(16, 50, p["t1"])
    ch.append(T(48, 50, "转移账户", 20, p["t1"], weight=FONT_SEMI))
    ch.append(T(20, 104, "换机时把账户转移到新设备。二维码只在屏幕上短暂显示，不保存为文件。", 13, p["t2"], w=W - 40, lh=20))
    ch.append(R(16, 176, W - 32, 96, p["surface"], r=18))
    ch.append(T(32, 196, "生成转移二维码", 17, p["t1"], weight=FONT_SEMI))
    ch.append(T(32, 224, "在新设备上用 Google Authenticator 或本应用扫码导入", 12, p["t2"]))
    ch += icon_chevron(W - 40, 214, p["t3"], 18)
    ch.append(R(16, 288, W - 32, 96, p["surface"], r=18))
    ch.append(T(32, 308, "扫描二维码导入", 17, p["t1"], weight=FONT_SEMI))
    ch.append(T(32, 336, "扫描旧设备显示的转移二维码", 12, p["t2"]))
    ch += icon_chevron(W - 40, 326, p["t3"], 18)
    ch.append(T(20, 420, "兼容 Google Authenticator 迁移码（6/8 位、30 秒周期）；7 位码不支持。生成前需要系统 PIN 验证。",
                12, p["t3"], w=W - 40, lh=18))
    return ch


def chip(p, x, y, w, label):
    return [R(x, y, w, 30, p["brand_tint"], r=15),
            *icon_lock(x + 12, y + 7, p["brand"], 16),
            T(x + 32, y + 8, label, 12, p["brand"], weight=FONT_MED)]


def screen_transfer_qr(p):
    ch = status_bar(p)
    ch += icon_back(16, 50, p["t1"])
    ch.append(T(48, 50, "转移账户", 20, p["t1"], weight=FONT_SEMI))
    # privacy chips: 系统隐私模式 + 防窥保护（设备支持且开启时）
    ch += chip(p, 44, 96, 140, "已禁止截屏与录屏")
    ch += chip(p, 192, 96, 124, "防窥保护已开启")
    ch.append(T(0, 140, "用新设备扫描下方二维码", 13, p["t2"], w=W, align="center"))
    # QR panel
    ch.append(R(64, 168, 232, 232, p["surface"], r=20))
    ch.append(qr_pseudo(80, 184, 200))
    ch.append(T(0, 416, "第 1 / 1 个二维码 · 共 5 个条目", 12, p["t3"], w=W, align="center"))
    ch.append(T(30, 444, "导入后请在新旧设备上核对同一账户的验证码是否一致；不一致则该条目迁移失败。", 12, p["t2"], w=W - 60, align="center", lh=18))
    ch.append(T(30, 492, "二维码包含明文密钥；离开本页立即失效。", 12, p["t3"], w=W - 60, align="center", lh=18))
    ch.append(R(16, 724, W - 32, 48, p["brand"], r=24))
    ch.append(T(16, 737, "关闭", 16, p["on_brand"], weight=FONT_SEMI, w=W - 32, align="center"))
    return ch


def input_field_ph(p, y, label, placeholder):
    return input_field(p, y, label, placeholder)


def screen_l2_change_passphrase(p):
    ch = status_bar(p)
    ch += icon_back(16, 50, p["t1"])
    ch.append(T(48, 50, "修改隐私口令", 20, p["t1"], weight=FONT_SEMI))
    ch.append(T(20, 104, "修改后旧口令与旧恢复码立即失效。", 13, p["t2"], w=W - 40))
    ch += input_field(p, 150, "当前口令", "输入当前隐私口令")
    ch += input_field(p, 232, "新口令", "至少 10 位")
    ch += input_field(p, 314, "确认新口令", "再次输入新口令")
    ch.append(T(20, 396, "至少 10 位；简单或重复口令会被拒绝", 11, p["t3"], w=W - 40))
    ch.append(R(20, 444, 20, 20, "#00000000", r=5, stroke=p["t3"], sw=1.6))
    ch.append(T(50, 442, "我已知晓：忘记口令只能通过恢复码找回；新恢复码将替代旧恢复码，旧恢复码立即作废。",
                12, p["t2"], w=W - 72, lh=18))
    ch.append(R(16, 724, W - 32, 48, p["brand"], r=24))
    ch.append(T(16, 737, "下一步", 16, p["on_brand"], weight=FONT_SEMI, w=W - 32, align="center"))
    return ch


def screen_l2_enabled(p):
    """设置 → 隐私口令（L2）已启用状态页。"""
    ch = status_bar(p)
    ch += icon_back(16, 50, p["t1"])
    ch.append(T(48, 50, "隐私口令（L2）", 20, p["t1"], weight=FONT_SEMI))
    ch.append(T(20, 108, "云端备份使用隐私口令再加密一层；服务端无法解密。",
                13, p["t2"], w=W - 40, lh=20))
    ch.append(R(16, 196, W - 32, 148, p["surface"], r=18))
    rows = [("状态", "已开启"), ("云端备份", "L2（需口令）"), ("上次修改", "2026-12-18 21:30")]
    for i, (k, v) in enumerate(rows):
        ry = 214 + i * 38
        ch.append(T(32, ry, k, 14, p["t2"]))
        ch.append(T(200, ry, v, 14, p["t1"], w=128, align="right"))
        if i < 2:
            ch.append(R(32, ry + 26, W - 64, 0.5, p["divider"]))
    ch.append(R(16, 372, W - 32, 48, p["brand"], r=24))
    ch.append(T(16, 385, "修改口令", 16, p["on_brand"], weight=FONT_SEMI, w=W - 32, align="center"))
    ch.append(T(0, 444, "关闭 L2", 14, p["danger"], w=W, align="center"))
    ch.append(T(20, 494, "修改口令后，旧恢复码作废。关闭 L2 前需要输入当前口令；关闭后下一次上传将用 L1。", 12, p["t3"], w=W - 40, lh=18))
    return ch


def screen_l2_disable_confirm(p):
    ch = screen_l2_enabled(p)
    ch.append(R(0, 0, W, H, "#0000008C"))
    dx, dy, dw, dh = 28, 216, 304, 340
    ch.append(R(dx, dy, dw, dh, p["surface"], r=20))
    ch.append(T(dx + 24, dy + 24, "关闭隐私口令（L2）？", 17, p["t1"], weight=FONT_SEMI))
    ch.append(T(dx + 24, dy + 62,
                "关闭前需输入当前口令。关闭后：\n"
                "· 之后上传的云端备份使用 L1（服务端可解密）\n"
                "· 云端现有的 L2 备份在下一次上传覆盖前仍需口令\n"
                "· 恢复码作废\n"
                "此操作无法撤销。",
                13, p["t2"], w=dw - 48, lh=21))
    ch.append(R(dx + 24, dy + 246, dw - 48, 0.5, p["divider"]))
    ch.append(R(dx + dw / 2, dy + 260, 0.5, 42, p["divider"]))
    ch.append(T(dx, dy + 272, "取消", 16, p["t2"], w=dw / 2, align="center"))
    ch.append(T(dx + dw / 2, dy + 272, "继续", 16, p["danger"], weight=FONT_SEMI, w=dw / 2, align="center"))
    return ch


def screen_recovery_entry(p):
    ch = status_bar(p)
    ch += icon_back(16, 50, p["t1"])
    ch.append(T(48, 50, "使用恢复码解锁", 20, p["t1"], weight=FONT_SEMI))
    ch.append(T(20, 104, "输入启用 L2 时抄下的 32 位恢复码（忽略空格与连字符）。", 13, p["t2"], w=W - 40, lh=20))
    ch.append(R(16, 148, W - 32, 96, p["surface"], r=12))
    ch.append(T(32, 168, "3F2A 9C1B 77E0 45D8", 16, p["t1"], fam=MONO, weight=FONT_SEMI))
    ch.append(T(32, 200, "B1C4 0A99 F3D2 6E71", 16, p["t1"], fam=MONO, weight=FONT_SEMI))
    ch.append(T(20, 258, "恢复码错误", 12, p["danger"]))
    ch.append(T(20, 300, "恢复码与口令都遗失后，L2 云端备份将无法恢复。", 12, p["t3"], w=W - 40, lh=18))
    ch.append(T(0, 664, "改用隐私口令", 14, p["brand"], w=W, align="center"))
    ch.append(R(16, 724, W - 32, 48, p["brand"], r=24))
    ch.append(T(16, 737, "解锁", 16, p["on_brand"], weight=FONT_SEMI, w=W - 32, align="center"))
    return ch


def screen_about(p):
    ch = status_bar(p)
    ch += icon_back(16, 50, p["t1"])
    ch.append(T(48, 50, "关于验证器", 20, p["t1"], weight=FONT_SEMI))
    ch.append(E(W / 2 - 44, 124, 88, 88, fill=p["brand_tint"]))
    ch += icon_key(W / 2 - 20, 148, p["brand"], 40)
    ch.append(T(0, 236, "Anchorlaw-Authenticator", 17, p["t1"], weight=FONT_SEMI, w=W, align="center"))
    ch.append(T(0, 264, "AA验证器 · 1.0.0 (1)", 12, p["t2"], w=W, align="center"))
    y = 312
    ch.append(R(16, y, W - 32, 3 * 56, p["surface"], r=18))
    rows = ["隐私政策", "导出留痕", "开源许可"]
    for i, k in enumerate(rows):
        ry = y + i * 56
        ch.append(T(32, ry + 19, k, 15, p["t1"]))
        ch += icon_chevron(324, ry + 20, p["t3"], 16)
        if i < 2:
            ch.append(R(32, ry + 56, W - 64, 0.5, p["divider"]))
    ch.append(T(20, 520, "验证码只保存在本机（加密）。华为账号云备份由你手动上传；系统云备份只同步导出留痕。",
                12, p["t3"], w=W - 40, lh=18))
    return ch


def screen_privacy(p):
    ch = status_bar(p)
    ch += icon_back(16, 50, p["t1"])
    ch.append(T(48, 50, "隐私政策", 20, p["t1"], weight=FONT_SEMI))
    blocks = [
        ("本机数据", "验证码密钥加密保存在本机；不收集使用行为分析，不做广告追踪。"),
        ("华为账号云备份", "只在你手动点击「上传备份」时写入你的华为账号云空间。L1：密钥由服务端托管（服务端原则上可解密）；L2：整份云端备份用隐私口令再加密，服务端无法解密。"),
        ("系统云备份", "只同步导出留痕，不含验证码与密钥。"),
        ("导出留痕", "记录每次生成转移二维码的操作；应用内不可删除，随系统云备份同步。"),
        ("权限", "PRIVACY_WINDOW（防截屏）；INTERNET / GET_NETWORK_INFO（云备份）。不使用相机权限，扫码由系统扫码界面完成。"),
        ("剪贴板", "复制验证码后 30 秒主动清空；不写入日志。"),
    ]
    y = 104
    for title, body in blocks:
        ch.append(T(20, y, title, 14, p["t1"], weight=FONT_SEMI))
        y += 24
        ch.append(T(20, y, body, 12, p["t2"], w=W - 40, lh=18))
        y += 18 * (len(body) // 24 + 1) + 16
    return ch


def screen_audit_log(p):
    ch = status_bar(p)
    ch += icon_back(16, 50, p["t1"])
    ch.append(T(48, 50, "导出留痕", 20, p["t1"], weight=FONT_SEMI))
    ch.append(T(20, 104, "每一次生成转移二维码都会记录；应用内不能删除。", 12, p["t2"], w=W - 40))
    events = [("2026-12-19 20:58", "生成转移二维码", "5 个条目"),
              ("2026-12-18 21:02", "生成转移二维码", "2 个条目"),
              ("2026-12-18 20:45", "生成转移二维码", "1 个条目")]
    y = 140
    for t, op, n in events:
        ch.append(R(16, y, W - 32, 76, p["surface"], r=18))
        ch.append(T(32, y + 14, op, 14, p["t1"], weight=FONT_SEMI))
        ch.append(T(32, y + 40, t, 12, p["t2"]))
        ch.append(T(200, y + 40, n, 12, p["t2"], w=128, align="right"))
        y += 86
    ch.append(T(20, y + 18, "随系统云备份同步（仅同步留痕文件，不含验证码与密钥）。", 12, p["t3"], w=W - 40, lh=18))
    return ch


def screen_item_more(p):
    """详情页右上「⋯」进入的次级页：删除条目入口（确认框只做二次提醒，无系统认证）。"""
    ch = status_bar(p)
    ch += icon_back(16, 50, p["t1"])
    ch.append(T(48, 50, "条目设置", 20, p["t1"], weight=FONT_SEMI))
    ch.append(R(16, 110, W - 32, 56, p["surface"], r=18))
    ch.append(T(32, 129, "删除条目", 15, p["danger"]))
    ch += icon_chevron(324, 128, p["t3"], 16)
    ch.append(T(20, 190, "删除后需重新添加，或从备份恢复。", 12, p["t3"], w=W - 40, lh=18))
    return ch


def screen_upload_failed(p):
    ch = screen_backup_logged_in(p, has_backup=False, local_count=3)
    ch.append(R(16, 548, W - 32, 72, p["surface"], r=14))
    ch.append(T(32, 562, "上传失败", 14, p["danger"], weight=FONT_SEMI))
    ch.append(T(32, 586, "请检查网络后重试", 12, p["t2"]))
    ch.append(T(268, 564, "重试", 13, p["brand"], weight=FONT_SEMI, w=68, align="right"))
    return ch


def screen_restore_failed(p):
    ch = screen_backup_logged_in(p, has_backup=True, local_count=3)
    ch.append(R(0, 0, W, H, "#0000008C"))
    dx, dy, dw, dh = 28, 226, 304, 300
    ch.append(R(dx, dy, dw, dh, p["surface"], r=20))
    ch.append(T(dx + 24, dy + 24, "恢复失败", 17, p["t1"], weight=FONT_SEMI))
    ch.append(T(dx + 24, dy + 62,
                "云端备份无法解密或已损坏。\n请确认隐私口令正确后重试。\n本机数据未被修改。",
                13, p["t2"], w=dw - 48, lh=21))
    ch.append(R(dx + 24, dy + 190, dw - 48, 0.5, p["divider"]))
    ch.append(R(dx + dw / 2, dy + 204, 0.5, 42, p["divider"]))
    ch.append(T(dx, dy + 216, "取消", 16, p["t2"], w=dw / 2, align="center"))
    ch.append(T(dx + dw / 2, dy + 216, "重试", 16, p["brand"], weight=FONT_SEMI, w=dw / 2, align="center"))
    return ch


def screen_passphrase_backoff(p):
    ch = screen_detail(p)
    ch.append(R(0, 0, W, H, "#00000059"))
    sy = 430
    ch.append(R(0, sy, W, H - sy, p["surface"], r=28))
    ch.append(R(W / 2 - 20, sy + 10, 40, 4, p["divider"], r=2))
    ch.append(T(20, sy + 36, "输入隐私口令", 18, p["t1"], weight=FONT_SEMI))
    ch.append(R(16, sy + 82, W - 32, 48, p["surface2"], r=12))
    ch.append(T(28, sy + 95, "••••••••••", 15, p["t1"], fam=MONO))
    ch.append(T(0, sy + 146, "多次错误，请稍后再试", 12, p["danger"], w=W - 16, align="right"))
    ch.append(R(16, sy + 186, W - 32, 48, p["surface2"], r=24))
    ch.append(T(16, sy + 199, "解锁", 16, p["t3"], weight=FONT_SEMI, w=W - 32, align="center"))
    ch.append(T(0, sy + 254, "使用恢复码解锁", 14, p["brand"], w=W, align="center"))
    return ch


def screen_import_failed(p):
    ch = screen_transfer_import(p)
    ch.append(R(0, 0, W, H, "#0000008C"))
    dx, dy, dw, dh = 28, 226, 304, 300
    ch.append(R(dx, dy, dw, dh, p["surface"], r=20))
    ch.append(T(dx + 24, dy + 24, "无法导入", 17, p["t1"], weight=FONT_SEMI))
    ch.append(T(dx + 24, dy + 62,
                "不是有效的转移二维码，或内容已损坏。\n请确认扫描的是旧设备「转移账户」里的二维码。",
                13, p["t2"], w=dw - 48, lh=21))
    ch.append(R(dx + 24, dy + 190, dw - 48, 0.5, p["divider"]))
    ch.append(R(dx + dw / 2, dy + 204, 0.5, 42, p["divider"]))
    ch.append(T(dx, dy + 216, "关闭", 16, p["t2"], w=dw / 2, align="center"))
    ch.append(T(dx + dw / 2, dy + 216, "重新扫描", 16, p["brand"], weight=FONT_SEMI, w=dw / 2, align="center"))
    return ch


def screen_delete_item_confirm(p):
    """删除条目确认（仅二次提醒；不做 PIN/生物验证）。"""
    ch = screen_item_more(p)
    ch.append(R(0, 0, W, H, "#0000008C"))
    dx, dy, dw, dh = 28, 236, 304, 250
    ch.append(R(dx, dy, dw, dh, p["surface"], r=20))
    ch.append(T(dx + 24, dy + 24, "删除条目？", 17, p["t1"], weight=FONT_SEMI))
    ch.append(T(dx + 24, dy + 62,
                "从本机删除「GitHub · me@x.com」。\n删除后需重新添加或从备份恢复。",
                13, p["t2"], w=dw - 48, lh=21))
    ch.append(R(dx + 24, dy + 146, dw - 48, 0.5, p["divider"]))
    ch.append(R(dx + dw / 2, dy + 160, 0.5, 42, p["divider"]))
    ch.append(T(dx, dy + 172, "取消", 16, p["t2"], w=dw / 2, align="center"))
    ch.append(T(dx + dw / 2, dy + 172, "删除", 16, p["danger"], weight=FONT_SEMI, w=dw / 2, align="center"))
    return ch


def screen_clear_local_confirm(p):
    ch = screen_settings(p)
    ch.append(R(0, 0, W, H, "#0000008C"))
    dx, dy, dw, dh = 28, 226, 304, 330
    ch.append(R(dx, dy, dw, dh, p["surface"], r=20))
    ch.append(T(dx + 24, dy + 24, "清空本机数据？", 17, p["t1"], weight=FONT_SEMI))
    ch.append(T(dx + 24, dy + 62,
                "将删除本机全部验证码条目与本地密钥。\n云端备份不受影响。\n此操作无法撤销。",
                13, p["t2"], w=dw - 48, lh=21))
    ch.append(R(dx + 24, dy + 224, dw - 48, 0.5, p["divider"]))
    ch.append(R(dx + dw / 2, dy + 238, 0.5, 42, p["divider"]))
    ch.append(T(dx, dy + 250, "取消", 16, p["t2"], w=dw / 2, align="center"))
    ch.append(T(dx + dw / 2, dy + 250, "清空", 16, p["danger"], weight=FONT_SEMI, w=dw / 2, align="center"))
    return ch


def screen_delete_cloud_confirm(p):
    ch = screen_backup_logged_in(p, has_backup=True, local_count=3)
    ch.append(R(0, 0, W, H, "#0000008C"))
    dx, dy, dw, dh = 28, 226, 304, 330
    ch.append(R(dx, dy, dw, dh, p["surface"], r=20))
    ch.append(T(dx + 24, dy + 24, "删除云端备份？", 17, p["t1"], weight=FONT_SEMI))
    ch.append(T(dx + 24, dy + 62,
                "将删除华为账号云端的备份与托管密钥。\n本机条目不受影响。\n删除后云端备份无法恢复。\n继续后需要系统身份验证（PIN 或生物识别）。",
                13, p["t2"], w=dw - 48, lh=21))
    ch.append(R(dx + 24, dy + 224, dw - 48, 0.5, p["divider"]))
    ch.append(R(dx + dw / 2, dy + 238, 0.5, 42, p["divider"]))
    ch.append(T(dx, dy + 250, "取消", 16, p["t2"], w=dw / 2, align="center"))
    ch.append(T(dx + dw / 2, dy + 250, "删除", 16, p["danger"], weight=FONT_SEMI, w=dw / 2, align="center"))
    return ch


def screen_super_privacy(p):
    """超级隐私模式开启：相机不可用 → 扫码不可用提示。"""
    ch = status_bar(p)
    ch += icon_back(16, 50, p["t1"])
    ch.append(T(48, 50, "扫描二维码导入", 20, p["t1"], weight=FONT_SEMI))
    ch.append(R(16, 110, W - 32, 112, p["warn_tint"], r=18))
    ch.append(T(32, 128, "超级隐私模式已开启", 15, p["warn"], weight=FONT_SEMI))
    ch.append(T(32, 152, "相机不可用，扫码功能暂不可用。", 12, p["t2"]))
    ch.append(T(32, 174, "请到「设置 > 隐私和安全 > 超级隐私模式」关闭后重试。", 12, p["t2"], w=W - 64, lh=18))
    ch.append(T(0, 246, "重新检测", 14, p["brand"], w=W, align="center"))
    ch.append(R(16, 300, W - 32, 96, p["surface"], r=18))
    ch.append(T(32, 320, "仍可手动输入密钥", 15, p["t1"], weight=FONT_SEMI))
    ch.append(T(32, 346, "在「+ → 手动输入密钥」中添加账户", 12, p["t2"]))
    return ch


def screen_antipeep_mask(p):
    """防窥保护（dlpAntiPeep）检测到窥视时：隐藏敏感内容。"""
    ch = screen_transfer_qr(p)
    ch.append(R(0, 0, W, H, p["bg"]))
    ch.append(E(W / 2 - 36, 250, 72, 72, fill=p["brand_tint"]))
    ch += icon_lock(W / 2 - 18, 268, p["brand"], 36)
    ch.append(T(0, 350, "检测到有人注视屏幕", 18, p["t1"], weight=FONT_SEMI, w=W, align="center"))
    ch.append(T(40, 384, "二维码已隐藏，请确认安全后再查看。", 13, p["t2"], w=W - 80, align="center", lh=20))
    ch.append(R(16, 724, W - 32, 48, p["brand"], r=24))
    ch.append(T(16, 737, "关闭", 16, p["on_brand"], weight=FONT_SEMI, w=W - 32, align="center"))
    return ch


def screen_transfer_import(p):
    ch = status_bar(p)
    ch += icon_back(16, 50, p["t1"])
    ch.append(T(48, 50, "导入转移账户", 20, p["t1"], weight=FONT_SEMI))
    ch.append(T(20, 104, "已扫描到 3 个条目 · 来源：Google Authenticator 迁移码", 12, p["t2"], w=W - 40))
    items = [("GitHub", "me@x.com", "G", "#24292F"), ("AWS", "root@corp", "A", "#ED6F21"),
             ("Google", "alice@gmail.com", "G", "#1A73E8")]
    y = 140
    for issuer, acct, letter, color in items:
        ch.append(R(16, y, W - 32, 68, p["surface"], r=18))
        ch += avatar(32, y + 14, 40, letter, color)
        ch.append(T(84, y + 12, issuer, 15, p["t1"], weight=FONT_SEMI))
        ch.append(T(84, y + 36, acct, 12, p["t2"]))
        y += 78
    ch.append(T(20, 404, "导入不会自动删除旧设备上的条目；导入后请在旧设备中移除。", 12, p["t3"], w=W - 40, lh=18))
    ch.append(T(0, 470, "重新扫描", 14, p["brand"], w=W, align="center"))
    ch.append(R(16, 724, W - 32, 48, p["brand"], r=24))
    ch.append(T(16, 737, "导入 3 个条目", 16, p["on_brand"], weight=FONT_SEMI, w=W - 32, align="center"))
    return ch


def screen_sheet(p):
    """Detail 上叠加的'输入隐私口令'半模态（画成带遮罩的整屏示意）。"""
    base = screen_detail(p)
    # scrim
    out = base + [R(0, 0, W, H, "#00000059")]
    sy = 430
    out.append(R(0, sy, W, H - sy, p["surface"], r=28))
    out.append(R(W / 2 - 20, sy + 10, 40, 4, p["divider"], r=2))
    out.append(T(20, sy + 36, "输入隐私口令", 18, p["t1"], weight=FONT_SEMI))
    out.append(R(16, sy + 82, W - 32, 48, p["surface2"], r=12))
    out.append(T(28, sy + 95, "••••••••••", 15, p["t1"], fam=MONO))
    out.append(T(0, sy + 146, "口令错误", 12, p["danger"], w=W - 16, align="right"))
    out.append(R(16, sy + 186, W - 32, 48, p["brand"], r=24))
    out.append(T(16, sy + 199, "解锁", 16, p["on_brand"], weight=FONT_SEMI, w=W - 32, align="center"))
    out.append(T(0, sy + 254, "使用恢复码解锁", 14, p["brand"], w=W, align="center"))
    return out


SCREENS = [
    ("01_Gate", lambda p: screen_gate(p), LIGHT),
    ("02_Vault", lambda p: screen_vault(p, show=False), LIGHT),
    ("03_Vault_Empty", lambda p: screen_empty(p), LIGHT),
    ("04_Detail", lambda p: screen_detail(p), LIGHT),
    ("05_PlusMenu", lambda p: screen_plus_menu(p), LIGHT),
    ("06_Vault_ShowCodes", lambda p: screen_vault(p, show=True), LIGHT),
    ("07_ManualAdd", lambda p: screen_manual(p), LIGHT),
    ("08_Settings", lambda p: screen_settings(p), LIGHT),
    ("09_L2_Setup", lambda p: screen_l2_setup(p), LIGHT),
    ("10_RecoveryCode", lambda p: screen_recovery(p), LIGHT),
    ("11_Backup_LoggedOut", lambda p: screen_backup_logged_out(p), LIGHT),
    ("12_Backup_LoggedIn", lambda p: screen_backup_logged_in(p, has_backup=False), LIGHT),
    ("13_Backup_Overwrite", lambda p: screen_backup_overwrite(p), LIGHT),
    ("14_AutoRestore_Toast", lambda p: screen_auto_restore(p), LIGHT),
    ("15_Transfer_Entry", lambda p: screen_transfer_entry(p), LIGHT),
    ("16_Transfer_QR", lambda p: screen_transfer_qr(p), LIGHT),
    ("17_Transfer_Import", lambda p: screen_transfer_import(p), LIGHT),
    ("19_L2Status", lambda p: screen_l2_status(p), LIGHT),
    ("20_L2Confirm", lambda p: screen_l2_confirm(p), LIGHT),
    ("21_PassphraseSheet", lambda p: screen_sheet(p), LIGHT),
    ("22_Vault_Dark", lambda p: screen_vault(p, show=False), DARK),
    ("23_Vault_Dark_ShowCodes", lambda p: screen_vault(p, show=True), DARK),
    ("24_DataConflict", lambda p: screen_data_conflict(p), LIGHT),
    ("25_CloudRestoreConfirm", lambda p: screen_cloud_restore_confirm(p), LIGHT),
    ("26_AntiPeep_Mask", lambda p: screen_antipeep_mask(p), LIGHT),
    ("27_SuperPrivacyNotice", lambda p: screen_super_privacy(p), LIGHT),
    ("28_L2Enabled", lambda p: screen_l2_enabled(p), LIGHT),
    ("29_L2DisableConfirm", lambda p: screen_l2_disable_confirm(p), LIGHT),
    ("30_RecoveryCodeEntry", lambda p: screen_recovery_entry(p), LIGHT),
    ("32_About", lambda p: screen_about(p), LIGHT),
    ("33_PrivacyPolicy", lambda p: screen_privacy(p), LIGHT),
    ("34_ExportAuditLog", lambda p: screen_audit_log(p), LIGHT),
    ("36_L2ChangePassphrase", lambda p: screen_l2_change_passphrase(p), LIGHT),
    ("40_SortMode", lambda p: screen_sort_mode(p), LIGHT),
    ("41_DeleteItemConfirm", lambda p: screen_delete_item_confirm(p), LIGHT),
    ("42_ClearLocalConfirm", lambda p: screen_clear_local_confirm(p), LIGHT),
    ("43_DeleteCloudConfirm", lambda p: screen_delete_cloud_confirm(p), LIGHT),
    ("44_ItemMore", lambda p: screen_item_more(p), LIGHT),
    ("45_UploadFailed", lambda p: screen_upload_failed(p), LIGHT),
    ("46_RestoreFailed", lambda p: screen_restore_failed(p), LIGHT),
    ("47_PassphraseBackoff", lambda p: screen_passphrase_backoff(p), LIGHT),
    ("48_ImportFailed", lambda p: screen_import_failed(p), LIGHT),
]


def main():
    cmds = []
    x = 0
    for name, fn, pal in SCREENS:
        ch = fn(pal)
        cmds.append({"command": "node.create", "params": {
            "type": "frame", "name": name, "x": x, "y": 0, "width": W, "height": H,
            "props": {"fills": [pal["bg"]]}, "children": ch}})
        x += W + 60
    out = ROOT / "scripts" / "screens.json"
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(json.dumps(cmds, ensure_ascii=False), encoding="utf-8")
    print("wrote", out, len(cmds), "frames")


if __name__ == "__main__":
    main()

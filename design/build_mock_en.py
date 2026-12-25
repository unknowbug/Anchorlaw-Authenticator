#!/usr/bin/env python3
"""英文版手机样机（360x800）——给英文商店截图用。

设计画板（design/exports）只有中文 UI；这里用 Pillow 按同样的布局坐标
重画 6 个用到的页面（Gate / Vault / Detail / ManualAdd / L2_Setup / Transfer_QR），
文案全部英文。输出到 design/exports-en/<name>.png。
"""
import random
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / 'design' / 'exports-en'
OUT.mkdir(parents=True, exist_ok=True)

S = 3                     # 超采样倍数：设计坐标 360x800 → 1080x2400
W, H = 360, 800

NOTO_R = '/usr/share/fonts/opentype/noto/NotoSansCJK-Regular.ttc'
NOTO_B = '/usr/share/fonts/opentype/noto/NotoSansCJK-Bold.ttc'
MONO = '/usr/share/fonts/truetype/dejavu/DejaVuSansMono-Bold.ttf'

BG = '#F1F3F5'
SURFACE = '#FFFFFF'
SURFACE2 = '#F5F6F7'
T1 = '#182431'
T2 = '#5E6670'
T3 = '#8A9099'
BRAND = '#0A59F7'
BRAND_TINT = '#E7F0FF'
TRACK = '#DCE7FB'
DIVIDER = '#E5E7EA'
_ON = '#FFFFFF'

_fc = {}


def font(size, bold=False, mono=False):
    key = (round(size * S), bold, mono)
    if key not in _fc:
        if mono:
            _fc[key] = ImageFont.truetype(MONO, round(size * S))
        else:
            _fc[key] = ImageFont.truetype(NOTO_B if bold else NOTO_R, round(size * S), index=2)
    return _fc[key]


class Canvas:
    def __init__(self):
        self.im = Image.new('RGB', (W * S, H * S), BG)
        self.d = ImageDraw.Draw(self.im)

    def rect(self, x, y, w, h, fill, r=0, outline=None, width=1):
        box = [x * S, y * S, (x + w) * S, (y + h) * S]
        if r:
            self.d.rounded_rectangle(box, radius=r * S, fill=fill, outline=outline, width=int(width * S))
        else:
            self.d.rectangle(box, fill=fill, outline=outline, width=int(width * S))

    def ellipse(self, x, y, w, h, fill=None, outline=None, width=1):
        self.d.ellipse([x * S, y * S, (x + w) * S, (y + h) * S], fill=fill, outline=outline, width=int(width * S))

    def arc(self, cx, cy, r, start, end, color, width):
        self.d.arc([(cx - r) * S, (cy - r) * S, (cx + r) * S, (cy + r) * S], start, end, fill=color,
                   width=int(width * S))

    def line(self, pts, color, width=2.0):
        self.d.line([(x * S, y * S) for x, y in pts], fill=color, width=int(width * S), joint='curve')

    def t(self, x, y, s, size, color, bold=False, w=None, align='left', mono=False, lh=None, width=None,
          valign='top'):
        """画文本。x,y 为设计坐标。w+align：在 [x, x+w] 内居中/右对齐。width：自动折行宽度。"""
        f = font(size, bold, mono)
        lines = [s]
        if width is not None:
            lines = wrap(self.d, s, f, width)
        lh = lh or (size * 1.5)
        cy = y
        for line in lines:
            if w is not None:
                if align == 'center':
                    self.d.text(((x + w / 2) * S, cy * S), line, font=f, fill=color, anchor='ma')
                elif align == 'right':
                    self.d.text(((x + w) * S, cy * S), line, font=f, fill=color, anchor='ra')
                else:
                    self.d.text((x * S, cy * S), line, font=f, fill=color, anchor='la')
            else:
                self.d.text((x * S, cy * S), line, font=f, fill=color, anchor='la')
            cy += lh
        return cy

    def status(self):
        self.t(20, 14, '9:41', 13, T1, bold=True)

    def save(self, name):
        self.im.resize((W, H), Image.LANCZOS).save(OUT / (name + '.png'))
        print(OUT / (name + '.png'))


def wrap(draw, s, f, width):
    words = s.split(' ')
    lines, cur = [], ''
    for wd in words:
        trial = wd if not cur else cur + ' ' + wd
        if draw.textlength(trial, font=f) / S <= width:
            cur = trial
        else:
            if cur:
                lines.append(cur)
            cur = wd
    if cur:
        lines.append(cur)
    return lines


# ---------------- icons ----------------

def ic_back(c, x, y, color=T1):
    c.line([(x + 17, y + 6), (x + 5, y + 18), (x + 17, y + 30)], color, 2.2)


def ic_chevron(c, x, y, color=T3):
    c.line([(x + 3, y + 1), (x + 11, y + 9), (x + 3, y + 17)], color, 1.8)


def ic_more(c, x, y, color=T1):
    for i in range(3):
        c.ellipse(x + i * 8, y + 10, 3.2, 3.2, fill=color)


def ic_plus(c, x, y, color=T1):
    c.line([(x + 2, y + 11), (x + 20, y + 11)], color, 1.6)
    c.line([(x + 11, y + 2), (x + 11, y + 20)], color, 1.6)


def ic_search(c, x, y, color=T1):
    c.ellipse(x + 1, y + 1, 14, 14, outline=color, width=1.8)
    c.line([(x + 13, y + 13), (x + 21, y + 21)], color, 1.8)


def ic_sort(c, x, y, color=T1):
    c.line([(x + 5, y + 2), (x + 5, y + 16)], color, 1.6)
    c.line([(x + 5, y + 2), (x + 1, y + 7)], color, 1.6)
    c.line([(x + 5, y + 2), (x + 9, y + 7)], color, 1.6)
    c.line([(x + 15, y + 20), (x + 15, y + 6)], color, 1.6)
    c.line([(x + 15, y + 20), (x + 11, y + 15)], color, 1.6)
    c.line([(x + 15, y + 20), (x + 19, y + 15)], color, 1.6)


def ic_lock(c, cx, cy, color=BRAND, s=1.0):
    # 锁体
    c.rect(cx - 15 * s, cy - 2 * s, 30 * s, 24 * s, color, r=6 * s)
    # 锁梁
    c.arc(cx, cy - 2 * s, 10 * s, 180, 360, color, 4.5 * s)


def ic_key(c, x, y, color):
    c.ellipse(x + 1, y + 5, 14, 14, outline=color, width=2.0)
    c.line([(x + 15, y + 12), (x + 26, y + 12)], color, 2.0)
    c.line([(x + 22, y + 12), (x + 22, y + 18)], color, 2.0)
    c.line([(x + 26, y + 12), (x + 26, y + 17)], color, 2.0)


def ic_gear(c, x, y, color):
    cx, cy = x + 11, y + 11
    c.ellipse(cx - 7, cy - 7, 14, 14, outline=color, width=2.0)
    c.ellipse(cx - 2.5, cy - 2.5, 5, 5, fill=color)
    for i in range(8):
        import math
        a = math.pi * i / 4
        c.line([(cx + 8 * math.cos(a), cy + 8 * math.sin(a)), (cx + 11 * math.cos(a), cy + 11 * math.sin(a))],
               color, 1.8)


# ---------------- widgets ----------------

def tab_bar(c, active=0):
    y0 = H - 72
    c.rect(0, y0, W, 72, '#FFFFFF')
    c.rect(0, y0, W, 0.5, DIVIDER)
    c1 = BRAND if active == 0 else T3
    ic_key(c, 90 - 13, y0 + 6, c1)
    c.t(90 - 40, y0 + 36, 'Codes', 11, c1, w=80, align='center')
    c2 = BRAND if active == 1 else T3
    ic_gear(c, 270 - 11, y0 + 5, c2)
    c.t(270 - 40, y0 + 36, 'Settings', 11, c2, w=80, align='center')
    c.rect(120, H - 8, 120, 4, T1, r=2)


def input_field(c, y, label, value=None, placeholder='', mono=False):
    c.t(20, y, label, 13, T2)
    c.rect(16, y + 22, W - 32, 48, SURFACE, r=12)
    c.t(28, y + 35, value if value else placeholder, 15, T1 if value else T3, mono=mono)


def chip(c, x, y, label):
    f = font(12, True)
    tw = c.d.textlength(label, font=f) / S
    w = 32 + tw + 12
    c.rect(x, y, w, 30, BRAND_TINT, r=15)
    c.rect(x + 12, y + 10, 11, 10, BRAND, r=2)
    ic_lock_small(c, x + 12, y + 6)
    c.t(x + 30, y + 8, label, 12, BRAND, bold=True)
    return w


def ic_lock_small(c, x, y):
    c.arc(x + 5.5, y + 5, 4, 180, 360, BRAND, 1.6)
    c.line([(x + 1.5, y + 5), (x + 1.5, y + 7)], BRAND, 1.6)
    c.line([(x + 9.5, y + 5), (x + 9.5, y + 7)], BRAND, 1.6)


def qr_pseudo(draw_im, x, y, box, seed='transfer', color=T1):
    """装饰性伪二维码：随机点阵，无任何编码内容，扫描无结果（有意为之）。"""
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
    for r in range(n):
        for col in range(n):
            if grid[r][col]:
                px, py = (x + col * m) * S, (y + r * m) * S
                draw_im.rectangle([px, py, px + m * S, py + m * S], fill=color)


# ---------------- screens ----------------

def screen_gate():
    c = Canvas()
    c.status()
    c.ellipse(W / 2 - 48, 196, 96, 96, fill=BRAND_TINT)
    ic_lock(c, W / 2, 234, BRAND, 1.12)
    # 应用名：英文
    c.t(0, 330, 'Anchorlaw Authenticator', 24, T1, bold=True, w=W, align='center')
    c.t(0, 374, 'Verify your identity to view codes', 15, T2, w=W, align='center')
    c.rect(40, 450, 280, 48, BRAND, r=24)
    c.t(40, 463, 'Verify identity', 17, _ON, bold=True, w=280, align='center')
    c.t(0, 524, 'Check available methods again', 14, BRAND, w=W, align='center')
    c.save('01_Gate')


def screen_vault():
    c = Canvas()
    c.status()
    c.t(20, 46, 'Codes', 28, T1, bold=True)
    ic_sort(c, 228, 54, T1)
    ic_search(c, 272, 54, T1)
    ic_plus(c, 316, 54, T1)
    cards = [
        ('GitHub', 'me@x.com', 'G', '#24292F'),
        ('AWS', 'root@corp', 'A', '#ED6F21'),
        ('Google', 'alice@gmail.com', 'G', '#1A73E8'),
        ('Steam', 'steamuser_01', 'S', '#1B2838'),
        ('Apple', 'alice@icloud.com', 'A', '#333333'),
    ]
    y = 104
    for issuer, account, letter, color in cards:
        c.rect(16, y, W - 32, 76, SURFACE, r=18)
        c.ellipse(32, y + 16, 44, 44, fill=color)
        c.t(32, y + 24, letter, 18, '#FFFFFF', bold=True, w=44, align='center')
        c.t(88, y + 14, issuer, 17, T1, bold=True)
        c.t(88, y + 40, account, 13, T2)
        ic_chevron(c, 16 + (W - 32) - 32, y + 29, T3)
        y += 86
    tab_bar(c, 0)
    c.save('02_Vault')


def screen_detail():
    c = Canvas()
    c.status()
    ic_back(c, 16, 50)
    c.t(48, 50, 'GitHub', 20, T1, bold=True)
    ic_more(c, 312, 50, T1)
    cx, cy, r = 180, 198, 70
    c.ellipse(cx - r, cy - r, 2 * r, 2 * r, outline=TRACK, width=9)
    c.arc(cx, cy, r, -90, -90 + 360 * 24 / 30, BRAND, 9)
    c.t(0, 169, '24', 40, BRAND, bold=True, w=W, align='center')
    c.t(0, 222, 's', 12, T2, w=W, align='center')
    c.t(0, 288, 'me@x.com', 14, T2, w=W, align='center')
    c.t(0, 318, '123 456', 54, T1, mono=True, w=W, align='center')
    c.t(0, 388, 'Tap to copy the code', 12, T3, w=W, align='center')
    c.save('04_Detail')


def screen_manual():
    c = Canvas()
    c.status()
    ic_back(c, 16, 50)
    c.t(48, 50, 'Manual entry', 20, T1, bold=True)
    input_field(c, 112, 'Issuer', 'GitHub')
    input_field(c, 194, 'Account', 'me@x.com')
    input_field(c, 276, 'Secret (Base32)', 'JBSWY3DPEHPK3PXP', mono=True)
    c.rect(16, 372, W - 32, 16, BG)
    c.t(20, 372, 'Advanced', 13, T2)
    ic_chevron(c, 300, 374, T2)

    c.t(20, 406, 'Algorithm', 13, T2)
    sx, sy, sw2 = 16, 430, W - 32
    c.rect(sx, sy, sw2, 40, SURFACE2, r=12)
    c.rect(sx + 4, sy + 4, (sw2 - 8) / 3, 32, SURFACE, r=9)
    for i, lab in enumerate(['SHA1', 'SHA256', 'SHA512']):
        c.t(sx + i * (sw2 - 8) / 3, sy + 11, lab, 14, T1 if i == 0 else T3, bold=(i == 0),
            w=(sw2 - 8) / 3, align='center')

    c.t(20, 490, 'Digits', 13, T2)
    sy = 514
    c.rect(sx, sy, sw2, 40, SURFACE2, r=12)
    c.rect(sx + 4, sy + 4, (sw2 - 8) / 2, 32, SURFACE, r=9)
    for i, lab in enumerate(['6', '8']):
        c.t(sx + i * (sw2 - 8) / 2, sy + 11, lab, 14, T1 if i == 0 else T3, bold=(i == 0),
            w=(sw2 - 8) / 2, align='center')

    c.t(20, 574, 'Period (seconds)', 13, T2)
    c.rect(16, 598, W - 32, 48, SURFACE, r=12)
    c.t(28, 611, '30', 15, T1, mono=True)
    c.t(20, 664, 'Stored only in encrypted local storage; never uploaded.', 12, T3, width=W - 40, lh=16)
    c.rect(16, 724, W - 32, 48, BRAND, r=24)
    c.t(16, 737, 'Add', 16, _ON, bold=True, w=W - 32, align='center')
    c.save('07_ManualAdd')


def screen_l2_setup():
    c = Canvas()
    c.status()
    ic_back(c, 16, 50)
    c.t(48, 50, 'Set private passphrase', 20, T1, bold=True)
    end = c.t(20, 108, 'Once enabled, your cloud backup is encrypted again with your passphrase; '
                       'the server cannot decrypt it.', 13, T2, width=W - 40, lh=20)
    input_field(c, max(180, end + 8), 'Passphrase', placeholder='At least 10 characters')
    y2 = max(180, end + 8) + 86
    input_field(c, y2, 'Confirm passphrase', placeholder='Re-enter passphrase')
    y3 = y2 + 78
    end2 = c.t(20, y3, 'At least 10 characters; weak or repeated passphrases are rejected '
                       '(e.g. 1234567890, aaaaaaaaaa)', 11, T3, width=W - 40, lh=16)
    y4 = max(396, end2 + 12)
    c.rect(20, y4 + 2, 20, 20, None, r=5, outline=T3, width=1.6)
    c.t(50, y4, 'I understand: if the private passphrase is lost, the cloud backup cannot be restored; '
                'the recovery code can replace the passphrase, and if both are lost, recovery is impossible.',
        12, T2, width=W - 72, lh=18)
    c.rect(16, 724, W - 32, 48, BRAND, r=24)
    c.t(16, 737, 'Next', 16, _ON, bold=True, w=W - 32, align='center')
    c.save('09_L2_Setup')


def screen_transfer_qr():
    c = Canvas()
    c.status()
    ic_back(c, 16, 50)
    c.t(48, 50, 'Transfer accounts', 20, T1, bold=True)
    x = 32
    x += chip(c, x, 96, 'Screenshots blocked') + 8
    chip(c, x, 96, 'Anti-peep on')
    c.t(0, 140, 'Scan the QR code below with the new device', 13, T2, w=W, align='center')
    c.rect(64, 168, 232, 232, SURFACE, r=20)
    qr_pseudo(c.d, 80, 184, 200)
    c.t(0, 416, 'QR 1 / 1 · 5 entries', 12, T3, w=W, align='center')
    e = c.t(30, 444, 'After importing, check the code for the same account on both devices; '
                     'if they differ, that entry failed to migrate.', 12, T2, width=W - 60, lh=17)
    c.t(30, e + 10, 'The QR code contains the secret in plain text; leaving this page invalidates it.',
        12, T3, width=W - 60, lh=17)
    c.rect(16, 724, W - 32, 48, BRAND, r=24)
    c.t(16, 737, 'Close', 16, _ON, bold=True, w=W - 32, align='center')
    c.save('16_Transfer_QR')


if __name__ == '__main__':
    screen_gate()
    screen_vault()
    screen_detail()
    screen_manual()
    screen_l2_setup()
    screen_transfer_qr()

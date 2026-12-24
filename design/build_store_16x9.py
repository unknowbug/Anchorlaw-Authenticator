#!/usr/bin/env python3
"""把 design/exports 的 360x800 画板排成 1920x1080（16:9）应用市场截图（中/英两套）。"""
from PIL import Image, ImageDraw, ImageFont, ImageFilter
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SRC = ROOT / 'design' / 'exports'
OUT = ROOT / 'store' / 'screenshots-16x9'
OUT.mkdir(parents=True, exist_ok=True)

FONT_BOLD = '/home/Black/.local/share/fonts/方正正粗黑简体.ttf'
FONT_REG = '/home/Black/.local/share/fonts/方正正黑简体.ttf'
if not Path(FONT_REG).exists():
    FONT_BOLD = FONT_REG = '/usr/share/fonts/opentype/noto/NotoSansCJK-Bold.ttc'

W, H = 1920, 1080
BRAND = (10, 89, 247)
T1 = (24, 36, 49)

SLIDES = [
    # (source png, zh title, zh sub, en title, en sub)
    ('01_Gate', '每次打开\n都要验证身份', '人脸（ATL4）· 指纹 · PIN 保底\n认证失败即停留，绝不自动放行',
     'Identity check\nevery time', 'Face (ATL4) · Fingerprint · PIN fallback\nFailed or cancelled? Stay locked.'),
    ('02_Vault', '验证码默认隐藏\n需要时一键显示', '＋菜单里打开「显示一次性密码」\n退到后台自动锁定',
     'Codes hidden by default\nShow on demand', 'Toggle "Show one-time passwords" in the + menu\nAuto-locks when you leave'),
    ('04_Detail', '大码 + 显眼倒计时环', '剩余 5 秒变为橙色\n点击验证码复制，30 秒后自动清空剪贴板',
     'Big code, bold\ncountdown ring', 'Turns orange in the last 5 seconds\nTap to copy — clipboard cleared in 30 s'),
    ('07_ManualAdd', '手动输入密钥\n标准 TOTP', 'SHA1 / SHA256 / SHA512 · 6/8 位\n周期 15–120 秒，兼容所有主流验证器',
     'Enter a secret manually\nStandard TOTP', 'SHA1 / SHA256 / SHA512 · 6 or 8 digits\nPeriod 15–120 s — works with major apps'),
    ('09_L2_Setup', '隐私口令（L2）\n保护你的云备份', '云备份容器用隐私口令再加密一层\n华为云空间侧无法解密；恢复码可代替口令',
     'Privacy passphrase (L2)\nprotects your backup', 'Backup container gets an extra passphrase layer\nHuawei Cloud cannot decrypt it; recovery code works as backup'),
    ('16_Transfer_QR', '二维码迁移\n标准 otpauth 格式', '每码 10 个条目、自动分批\n二维码含明文密钥，离开本页立即失效',
     'QR transfer\nStandard otpauth format', '10 entries per QR, automatic batching\nPlaintext secret in QR — invalid on leaving'),
]

# 迁移二维码示意：用 App 自己的 encodeMigrationPayload/buildMigrationUris 生成的
# 演示数据（5 条 GitHub/AWS/Notion/Slack/Figma 示例条目，密钥为随机演示字节）。
# 设计画板里 16_Transfer_QR 的二维码是 qr_pseudo() 画的伪码，扫不出内容；
# 出图时用 qrencode 渲染这份真实 payload 覆盖上去，保证商店截图上的二维码可扫描。
DEMO_MIGRATION_URI = (
'otpauth-migration://offline?data=Ci0KCgEOGyg1Qk9caXYSD0dpdEh1YjptZUB4LmNvbRoGR2l0SHViIAEoATACOAAKJwoKCBUiLzxJVmNwfRIMQVdTOm1lQHguY29tGgNBV1MgASgBMAI4AAotCgoPHCk2Q1BdaneEEg9Ob3Rpb246bWVAeC5jb20aBk5vdGlvbiABKAEwAjgACisKChYjMD1KV2RxfosSDlNsYWNrOm1lQHguY29tGgVTbGFjayABKAEwAjgACisKCh0qN0RRXmt4hZISDkZpZ21hOm1lQHguY29tGgVGaWdtYSABKAEwAjgAEAEYASAAKPis0ZEB'
)

QR_BOX = {'16_Transfer_QR': (80, 184, 200)}  # 画板坐标（360x800）里的二维码区域
BOARD_QR_POS = {'16_Transfer_QR': (80, 184, 200)}

def real_qr_png(size_px, modules_hint=None):
    import subprocess, tempfile, os
    tmp = tempfile.mkdtemp()
    out = os.path.join(tmp, 'qr.png')
    subprocess.run(['qrencode', '-t', 'PNG', '-l', 'M', '-s', '1', '-m', '0', '-o', out, DEMO_MIGRATION_URI], check=True)
    qr = Image.open(out).convert('RGB')
    return qr

def paste_real_qr(base, box_x, box_y, box_size):
    qr = real_qr_png(box_size)
    n = qr.width
    # 整数倍放大，保持模块边缘锐利
    scale = max(1, box_size // n)
    side = n * scale
    big = qr.resize((side, side), Image.NEAREST)
    ox = box_x + (box_size - side) // 2
    oy = box_y + (box_size - side) // 2
    d = ImageDraw.Draw(base)
    d.rectangle([ox - 1, oy - 1, ox + side, oy + side], fill=(255, 255, 255))
    base.paste(big, (ox, oy))


def font(path, size):
    return ImageFont.truetype(path, size)

def gradient_bg():
    img = Image.new('RGB', (W, H), '#F4F7FC')
    d = ImageDraw.Draw(img)
    for y in range(H):
        t = y / H
        r = int(233 + (247 - 233) * t)
        g = int(240 + (250 - 240) * t)
        b = int(255 + (252 - 255) * t)
        d.line([(0, y), (W, y)], fill=(r, g, b))
    # soft brand blobs
    blob = Image.new('RGBA', (W, H), (0, 0, 0, 0))
    bd = ImageDraw.Draw(blob)
    bd.ellipse([-220, -260, 620, 420], fill=(10, 89, 247, 28))
    bd.ellipse([1500, 760, 2100, 1300], fill=(10, 89, 247, 22))
    img = Image.alpha_composite(img.convert('RGBA'), blob).convert('RGB')
    return img

def wrapped(draw, text, fnt, width):
    """按宽度折行（CJK 逐字；英文按词）。"""
    lines = []
    for para in text.split('\n'):
        cur = ''
        for ch in para:
            if draw.textlength(cur + ch, font=fnt) <= width:
                cur += ch
            else:
                lines.append(cur)
                cur = ch
        lines.append(cur)
    return lines

def slide(src_name, zt, zs, et, es, lang):
    base = gradient_bg()
    d = ImageDraw.Draw(base)
    # brand chip
    f_chip = font(FONT_BOLD, 30)
    chip = 'AA验证器' if lang == 'zh' else 'AA Authenticator'
    tw = d.textlength(chip, font=f_chip)
    d.rounded_rectangle([120, 96, 120 + tw + 56, 152], radius=28, fill=BRAND)
    d.text((148, 108), chip, font=f_chip, fill='white')
    # title / subtitle
    title = zt if lang == 'zh' else et
    sub = zs if lang == 'zh' else es
    f_title = font(FONT_BOLD, 82)
    f_sub = font(FONT_REG, 36)
    y = 250
    for line in title.split('\n'):
        d.text((120, y), line, font=f_title, fill=T1)
        y += 108
    y += 36
    for line in sub.split('\n'):
        d.text((120, y), line, font=f_sub, fill=(94, 102, 112))
        y += 56
    # bottom feature line
    f_bottom = font(FONT_REG, 30)
    bottom = '开源 · 全免费 · 无广告' if lang == 'zh' else 'Open source · Free · No ads'
    d.text((120, H - 120), bottom, font=f_bottom, fill=BRAND)

    # phone screenshot
    shot = Image.open(SRC / f'{src_name}.png').convert('RGB')
    ph = 900
    pw = int(shot.width * ph / shot.height)
    shot = shot.resize((pw, ph), Image.LANCZOS)
    mask = Image.new('L', (pw, ph), 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, pw - 1, ph - 1], radius=44, fill=255)
    px = W - pw - 150
    py = (H - ph) // 2
    # shadow
    shadow = Image.new('RGBA', (W, H), (0, 0, 0, 0))
    sd = ImageDraw.Draw(shadow)
    sd.rounded_rectangle([px - 6, py + 24, px + pw + 6, py + ph + 30], radius=50, fill=(20, 40, 80, 70))
    shadow = shadow.filter(ImageFilter.GaussianBlur(26))
    base = Image.alpha_composite(base.convert('RGBA'), shadow).convert('RGB')
    base.paste(shot, (px, py), mask)
    d2 = ImageDraw.Draw(base)
    d2.rounded_rectangle([px, py, px + pw - 1, py + ph - 1], radius=44, outline=(225, 230, 238), width=2)
    if src_name in QR_BOX:
        bx, by, bs = QR_BOX[src_name]
        k = ph / 800.0
        paste_real_qr(base, px + int(round(bx * k)), py + int(round(by * k)), int(round(bs * k)))
    out = OUT / f'{src_name}_{lang}.png'
    base.save(out)
    print(out)

# 竖版（1080x2400）迁移截图同样换成真实可扫二维码
def rebuild_portrait_transfer():
    src = SRC / '16_Transfer_QR.png'
    im = Image.open(src).convert('RGB').resize((1080, 2400), Image.LANCZOS)
    bx, by, bs = QR_BOX['16_Transfer_QR']
    k = 2400 / 800.0
    paste_real_qr(im, int(round(bx * k)), int(round(by * k)), int(round(bs * k)))
    p = ROOT / 'store' / 'screenshots' / '16_Transfer_QR.png'
    im.save(p)
    print(p)

if __name__ == '__main__':
    for src, zt, zs, et, es in SLIDES:
        slide(src, zt, zs, et, es, 'zh')
        slide(src, zt, zs, et, es, 'en')
    rebuild_portrait_transfer()

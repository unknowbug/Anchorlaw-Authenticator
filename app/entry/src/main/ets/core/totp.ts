// AA验证器 · TOTP 核心（纯 TS，无平台依赖；HMAC 由注入的 hmacFn 提供）
// 规范：RFC 4226 / RFC 6238；仅支持 TOTP，digits 6|8，period 15..120。

export type TotpAlgorithm = 'SHA1' | 'SHA256' | 'SHA512';

export interface TotpSpec {
  secret: string;
  algorithm: TotpAlgorithm;
  digits: 6 | 8;
  period: number;
}

export type HmacFn = (
  algorithm: TotpAlgorithm,
  key: Uint8Array,
  message: Uint8Array,
) => Uint8Array | Promise<Uint8Array>;

const B32_ALPHABET = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ234567';

/** 去掉空白与 '-'，转大写，保留末尾 '=' 填充。非法字符抛 INVALID_BASE32。 */
export function normalizeBase32(input: string): string {
  if (typeof input !== 'string') {
    throw new Error('INVALID_BASE32');
  }
  return input.replace(/[\s\-]/g, '').toUpperCase();
}

/** RFC 4648 Base32 解码（严格字母表 A-Z2-7）。 */
export function decodeBase32(input: string): Uint8Array {
  const s = normalizeBase32(input).replace(/=+$/, '');
  if (s.length === 0) {
    throw new Error('INVALID_BASE32');
  }
  const out: number[] = [];
  let buffer = 0;
  let bits = 0;
  for (let i = 0; i < s.length; i++) {
    const v = B32_ALPHABET.indexOf(s[i]);
    if (v < 0) {
      throw new Error('INVALID_BASE32');
    }
    buffer = (buffer << 5) | v;
    bits += 5;
    if (bits >= 8) {
      bits -= 8;
      out.push((buffer >> bits) & 0xff);
    }
  }
  return new Uint8Array(out);
}

export function validateTotpSpec(spec: TotpSpec): void {
  if (spec.algorithm !== 'SHA1' && spec.algorithm !== 'SHA256' && spec.algorithm !== 'SHA512') {
    throw new Error('INVALID_ALGORITHM');
  }
  if (spec.digits !== 6 && spec.digits !== 8) {
    throw new Error('INVALID_DIGITS');
  }
  if (!Number.isInteger(spec.period) || spec.period < 15 || spec.period > 120) {
    throw new Error('INVALID_PERIOD');
  }
  const key = decodeBase32(spec.secret);
  if (key.length === 0 || key.length > 64) {
    throw new Error('INVALID_SECRET_LENGTH');
  }
}

/** 8 字节大端计数器（时间步数）。 */
export function counterBytes(counter: number): Uint8Array {
  const out = new Uint8Array(8);
  let n = Math.floor(counter);
  for (let i = 7; i >= 0; i--) {
    out[i] = n % 256;
    n = Math.floor(n / 256);
  }
  return out;
}

/** 动态截断（RFC 4226 §5.3，31 位）：返回 digits 位十进制字符串（左侧补零）。 */
export function truncate(hmac: Uint8Array, digits: 6 | 8): string {
  if (hmac.length < 20) {
    throw new Error('INVALID_HMAC');
  }
  const offset = hmac[hmac.length - 1] & 0x0f;
  if (offset + 4 > hmac.length) {
    throw new Error('INVALID_HMAC');
  }
  const binary =
    ((hmac[offset] & 0x7f) << 24) |
    ((hmac[offset + 1] & 0xff) << 16) |
    ((hmac[offset + 2] & 0xff) << 8) |
    (hmac[offset + 3] & 0xff);
  const mod = digits === 6 ? 1000000 : 100000000;
  return String(binary % mod).padStart(digits, '0');
}

/** 生成 TOTP 码。timeMs 为毫秒时间戳。 */
export async function generateTotp(spec: TotpSpec, timeMs: number, hmacFn: HmacFn): Promise<string> {
  validateTotpSpec(spec);
  const key = decodeBase32(spec.secret);
  const counter = Math.floor(timeMs / 1000 / spec.period);
  const mac = await hmacFn(spec.algorithm, key, counterBytes(counter));
  return truncate(mac, spec.digits);
}

/** 剩余秒数：period - (floor(now/1000) % period)，范围 1..period。 */
export function remainingSeconds(period: number, timeMs: number): number {
  if (!Number.isInteger(period) || period <= 0) {
    throw new Error('INVALID_PERIOD');
  }
  return period - (Math.floor(timeMs / 1000) % period);
}

/** 剩余秒数/周期 比例（0..1]，用于倒计时环。 */
export function remainingRatio(period: number, timeMs: number): number {
  return remainingSeconds(period, timeMs) / period;
}

/** RFC 4648 Base32 编码（带 '=' 填充）。 */
export function encodeBase32(bytes: Uint8Array): string {
  const out: string[] = [];
  let buffer = 0;
  let bits = 0;
  for (let i = 0; i < bytes.length; i++) {
    buffer = ((buffer << 8) | (bytes[i] & 0xff)) & 0xffff;
    bits += 8;
    while (bits >= 5) {
      bits -= 5;
      out.push(B32_ALPHABET[(buffer >> bits) & 0x1f]);
    }
  }
  if (bits > 0) {
    out.push(B32_ALPHABET[(buffer << (5 - bits)) & 0x1f]);
  }
  while (out.length % 8 !== 0) {
    out.push('=');
  }
  return out.join('');
}

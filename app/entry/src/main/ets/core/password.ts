// 口令策略（纯 TS）：NFKC 归一化、10–128 字符、弱口令检测

export interface PasswordCheck {
  ok: boolean;
  reason: string;
}

const WEAK_LIST: string[] = [
  'password', 'password1', 'password123', 'password1234', 'passw0rd', 'p@ssw0rd', 'p@ssword',
  'qwertyuiop', 'qwerty123', 'qwerty123456', 'asdfghjkl', 'zxcvbnm123', 'iloveyou',
  'admin123', 'admin123456', 'welcome123', 'letmein123', 'abc123456', 'abcd1234', 'a1b2c3d4e5',
  '1234567890', '12345678910', '0123456789', '0987654321', '1111111111', '0000000000',
  '8888888888', '6666666666', '1231231234', '1122334455', '1q2w3e4r5t', '1qaz2wsx3e',
];

export function normalizePassphrase(pw: string): string {
  return pw.normalize('NFKC');
}

function isSequential(s: string): boolean {
  if (s.length < 10) return false;
  let asc = true;
  let desc = true;
  for (let i = 1; i < s.length; i++) {
    if (s.charCodeAt(i) !== s.charCodeAt(i - 1) + 1) asc = false;
    if (s.charCodeAt(i) !== s.charCodeAt(i - 1) - 1) desc = false;
  }
  return asc || desc;
}

export function checkPassphrase(pw: string): PasswordCheck {
  const s = normalizePassphrase(pw);
  const chars = Array.from(s);
  if (chars.length < 10) return { ok: false, reason: '至少 10 位' };
  if (chars.length > 128) return { ok: false, reason: '最多 128 位' };
  if (WEAK_LIST.indexOf(s.toLowerCase()) >= 0) return { ok: false, reason: '口令过于简单' };
  let allSame = true;
  for (const c of chars) {
    if (c !== chars[0]) { allSame = false; break; }
  }
  if (allSame) return { ok: false, reason: '口令过于简单' };
  if (isSequential(s.toLowerCase())) return { ok: false, reason: '口令过于简单' };
  return { ok: true, reason: '' };
}

/** 32 位 hex 恢复码归一化：去空格/连字符、转大写；非法返回 ''。 */
export function normalizeRecoveryCode(input: string): string {
  const s = input.replace(/[\s\-]/g, '').toUpperCase();
  if (s.length !== 32 || !/^[0-9A-F]{32}$/.test(s)) return '';
  return s;
}

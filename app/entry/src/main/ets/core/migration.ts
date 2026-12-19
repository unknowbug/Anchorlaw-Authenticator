// AA验证器 · 迁移二维码编解码（纯 TS）
// 批量：Google 兼容 otpauth-migration://offline?data=<base64(protobuf)>
// 单条：otpauth://totp/...（解析导入；生成展示为 P1）

import { decodeBase32, encodeBase32 } from './totp';

export type MigrationAlgorithm = 'SHA1' | 'SHA256' | 'SHA512';

export interface MigrationItem {
  issuer: string;
  account: string;
  secret: Uint8Array;
  algorithm: MigrationAlgorithm;
  digits: 6 | 8;
}

export interface SkippedInfo {
  reason: string;
  count: number;
}

export interface DecodedMigration {
  items: MigrationItem[];
  skipped: SkippedInfo[];
  batchSize: number;
  batchIndex: number;
  batchId: number;
}

export interface OtpAuthParam {
  issuer: string;
  account: string;
  secret: string;
  algorithm: MigrationAlgorithm;
  digits: 6 | 8;
  period: number;
}

export const MAX_ITEMS_PER_QR = 10;

// ---------- UTF-8 / Base64 ----------

export function utf8Encode(s: string): Uint8Array {
  const out: number[] = [];
  for (let i = 0; i < s.length; i++) {
    let cp = s.codePointAt(i) as number;
    if (cp > 0xffff) {
      i++;
    }
    if (cp < 0x80) {
      out.push(cp);
    } else if (cp < 0x800) {
      out.push(0xc0 | (cp >> 6), 0x80 | (cp & 0x3f));
    } else if (cp < 0x10000) {
      out.push(0xe0 | (cp >> 12), 0x80 | ((cp >> 6) & 0x3f), 0x80 | (cp & 0x3f));
    } else {
      out.push(0xf0 | (cp >> 18), 0x80 | ((cp >> 12) & 0x3f), 0x80 | ((cp >> 6) & 0x3f), 0x80 | (cp & 0x3f));
    }
  }
  return new Uint8Array(out);
}

export function utf8Decode(bytes: Uint8Array): string {
  let s = '';
  let i = 0;
  while (i < bytes.length) {
    const b = bytes[i++];
    let cp: number;
    if (b < 0x80) {
      cp = b;
    } else if ((b & 0xe0) === 0xc0) {
      if (i >= bytes.length) throw new Error('INVALID_UTF8');
      cp = ((b & 0x1f) << 6) | (bytes[i++] & 0x3f);
    } else if ((b & 0xf0) === 0xe0) {
      if (i + 1 >= bytes.length) throw new Error('INVALID_UTF8');
      cp = ((b & 0x0f) << 12) | ((bytes[i++] & 0x3f) << 6) | (bytes[i++] & 0x3f);
    } else if ((b & 0xf8) === 0xf0) {
      if (i + 2 >= bytes.length) throw new Error('INVALID_UTF8');
      cp = ((b & 0x07) << 18) | ((bytes[i++] & 0x3f) << 12) | ((bytes[i++] & 0x3f) << 6) | (bytes[i++] & 0x3f);
    } else {
      throw new Error('INVALID_UTF8');
    }
    s += String.fromCodePoint(cp);
  }
  return s;
}

const B64 = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/';

export function base64Encode(bytes: Uint8Array): string {
  let out = '';
  for (let i = 0; i < bytes.length; i += 3) {
    const b0 = bytes[i];
    const b1 = i + 1 < bytes.length ? bytes[i + 1] : 0;
    const b2 = i + 2 < bytes.length ? bytes[i + 2] : 0;
    out += B64[b0 >> 2];
    out += B64[((b0 & 3) << 4) | (b1 >> 4)];
    out += i + 1 < bytes.length ? B64[((b1 & 15) << 2) | (b2 >> 6)] : '=';
    out += i + 2 < bytes.length ? B64[b2 & 63] : '=';
  }
  return out;
}

export function base64Decode(s: string): Uint8Array {
  const clean = s.replace(/\s/g, '');
  if (clean.length % 4 !== 0) throw new Error('INVALID_BASE64');
  const out: number[] = [];
  for (let i = 0; i < clean.length; i += 4) {
    const c0 = B64.indexOf(clean[i]);
    const c1 = B64.indexOf(clean[i + 1]);
    const p2 = clean[i + 2];
    const p3 = clean[i + 3];
    const c2 = p2 === '=' ? 0 : B64.indexOf(p2);
    const c3 = p3 === '=' ? 0 : B64.indexOf(p3);
    if (c0 < 0 || c1 < 0 || c2 < 0 || c3 < 0 || (p2 === '=' && p3 !== '=')) {
      throw new Error('INVALID_BASE64');
    }
    out.push((c0 << 2) | (c1 >> 4));
    if (p2 !== '=') out.push(((c1 & 15) << 4) | (c2 >> 2));
    if (p3 !== '=') out.push(((c2 & 3) << 6) | c3);
  }
  return new Uint8Array(out);
}

// ---------- protobuf (minimal) ----------

function writeVarint(out: number[], value: number): void {
  let v = value;
  while (v >= 0x80) {
    out.push((v & 0x7f) | 0x80);
    v = Math.floor(v / 128);
  }
  out.push(v & 0x7f);
}

function readVarint(buf: Uint8Array, pos: number): { value: number; next: number } {
  let result = 0;
  let mul = 1;
  let count = 0;
  let p = pos;
  while (true) {
    if (p >= buf.length || count >= 10) throw new Error('INVALID_PROTOBUF');
    const b = buf[p++];
    result += (b & 0x7f) * mul;
    if ((b & 0x80) === 0) break;
    mul *= 128;
    count++;
  }
  if (!Number.isSafeInteger(result)) throw new Error('INVALID_PROTOBUF');
  return { value: result, next: p };
}

function writeTag(out: number[], field: number, wire: number): void {
  writeVarint(out, field * 8 + wire);
}

function writeBytesField(out: number[], field: number, bytes: Uint8Array): void {
  writeTag(out, field, 2);
  writeVarint(out, bytes.length);
  for (let i = 0; i < bytes.length; i++) out.push(bytes[i]);
}

function writeStringField(out: number[], field: number, s: string): void {
  writeBytesField(out, field, utf8Encode(s));
}

function writeVarintField(out: number[], field: number, v: number): void {
  writeTag(out, field, 0);
  writeVarint(out, v);
}

function algCode(a: MigrationAlgorithm): number {
  return a === 'SHA1' ? 1 : a === 'SHA256' ? 2 : 3;
}

function codeAlg(c: number): MigrationAlgorithm | null {
  return c === 1 ? 'SHA1' : c === 2 ? 'SHA256' : c === 3 ? 'SHA512' : null;
}

export function itemLabel(issuer: string, account: string): string {
  if (issuer && account) return issuer + ':' + account;
  if (issuer) return issuer;
  if (account) return account;
  return 'account';
}

/** 低层：编码一条 OtpParameters。opts 仅供测试构造非法/不支持项。 */
export function encodeOtpParameters(item: MigrationItem, opts?: {
  type?: number; digitsCode?: number; algCode?: number;
}): Uint8Array {
  const out: number[] = [];
  writeBytesField(out, 1, item.secret);
  writeStringField(out, 2, itemLabel(item.issuer, item.account));
  if (item.issuer) writeStringField(out, 3, item.issuer);
  writeVarintField(out, 4, opts?.algCode ?? algCode(item.algorithm));
  writeVarintField(out, 5, opts?.digitsCode ?? (item.digits === 6 ? 1 : 2));
  writeVarintField(out, 6, opts?.type ?? 2);
  writeVarintField(out, 7, 0);
  return new Uint8Array(out);
}

export function encodeMigrationPayload(items: MigrationItem[], batchSize: number, batchIndex: number, batchId: number): Uint8Array {
  const out: number[] = [];
  for (const item of items) {
    writeBytesField(out, 1, encodeOtpParameters(item));
  }
  writeVarintField(out, 2, 1);
  writeVarintField(out, 3, batchSize);
  writeVarintField(out, 4, batchIndex);
  writeVarintField(out, 5, batchId >>> 0);
  return new Uint8Array(out);
}

export function migrationUriFor(payload: Uint8Array): string {
  return 'otpauth-migration://offline?data=' + encodeURIComponent(base64Encode(payload));
}

export interface DecodeOptions {
  /** 仅测试用：注入原始 payload 字节 */
  now?: number;
}

export function decodeMigrationPayload(bytes: Uint8Array): DecodedMigration {
  if (bytes.length > 64 * 1024) throw new Error('PAYLOAD_TOO_LARGE');
  const items: MigrationItem[] = [];
  const skipped: Record<string, number> = {};
  const skip = (reason: string) => { skipped[reason] = (skipped[reason] ?? 0) + 1; };
  let version = -1;
  let batchSize = 0;
  let batchIndex = 0;
  let batchId = 0;
  let seenVersion = false;
  let seenBatchSize = false;
  let seenBatchIndex = false;
  let seenBatchId = false;
  let totalParams = 0;

  let pos = 0;
  while (pos < bytes.length) {
    const tag = readVarint(bytes, pos);
    pos = tag.next;
    const field = Math.floor(tag.value / 8);
    const wire = tag.value & 7;
    if (field <= 0 || !(wire === 0 || wire === 1 || wire === 2 || wire === 5)) {
      throw new Error('INVALID_PROTOBUF');
    }
    if (wire === 0) {
      const v = readVarint(bytes, pos);
      pos = v.next;
      if (field === 2) { if (!seenVersion) { version = v.value; seenVersion = true; } }
      else if (field === 3) { if (!seenBatchSize) { batchSize = v.value; seenBatchSize = true; } }
      else if (field === 4) { if (!seenBatchIndex) { batchIndex = v.value; seenBatchIndex = true; } }
      else if (field === 5) { if (!seenBatchId) { batchId = v.value; seenBatchId = true; } }
    } else if (wire === 2) {
      const len = readVarint(bytes, pos);
      pos = len.next;
      if (pos + len.value > bytes.length) throw new Error('INVALID_PROTOBUF');
      const chunk = bytes.subarray(pos, pos + len.value);
      pos += len.value;
      if (field === 1) {
        totalParams++;
        if (totalParams > 2000) throw new Error('TOO_MANY_ITEMS');
        items.push(...decodeOneParam(chunk, skip));
      }
      // 其他 length-delimited 字段忽略
    } else if (wire === 5) {
      if (pos + 4 > bytes.length) throw new Error('INVALID_PROTOBUF');
      pos += 4;
    } else if (wire === 1) {
      if (pos + 8 > bytes.length) throw new Error('INVALID_PROTOBUF');
      pos += 8;
    }
  }
  if (version !== 1) throw new Error('UNSUPPORTED_VERSION');
  if (!(batchSize >= 1 && batchSize <= 1000)) throw new Error('INVALID_BATCH');
  if (!(batchIndex >= 0 && batchIndex < batchSize)) throw new Error('INVALID_BATCH');
  const skippedList: SkippedInfo[] = Object.keys(skipped).map(k => ({ reason: k, count: skipped[k] }));
  return { items, skipped: skippedList, batchSize, batchIndex, batchId };
}

function decodeOneParam(chunk: Uint8Array, skip: (reason: string) => void): MigrationItem[] {
  let secret: Uint8Array | null = null;
  let name = '';
  let issuer = '';
  let alg = 0;
  let digits = 0;
  let type = 0;
  let seenAlg = false;
  let seenDigits = false;
  let seenType = false;
  let pos = 0;
  while (pos < chunk.length) {
    const tag = readVarint(chunk, pos);
    pos = tag.next;
    const field = Math.floor(tag.value / 8);
    const wire = tag.value & 7;
    if (field <= 0 || !(wire === 0 || wire === 1 || wire === 2 || wire === 5)) {
      throw new Error('INVALID_PROTOBUF');
    }
    if (wire === 0) {
      const v = readVarint(chunk, pos);
      pos = v.next;
      if (field === 4) { if (!seenAlg) { alg = v.value; seenAlg = true; } }
      else if (field === 5) { if (!seenDigits) { digits = v.value; seenDigits = true; } }
      else if (field === 6) { if (!seenType) { type = v.value; seenType = true; } }
    } else if (wire === 2) {
      const len = readVarint(chunk, pos);
      pos = len.next;
      if (pos + len.value > chunk.length) throw new Error('INVALID_PROTOBUF');
      const val = chunk.subarray(pos, pos + len.value);
      pos += len.value;
      if (field === 1) { if (secret === null) secret = new Uint8Array(val); }
      else if (field === 2) { if (name.length === 0) name = safeUtf8(val); }
      else if (field === 3) { if (issuer.length === 0) issuer = safeUtf8(val); }
    } else if (wire === 5) {
      if (pos + 4 > chunk.length) throw new Error('INVALID_PROTOBUF');
      pos += 4;
    } else if (wire === 1) {
      if (pos + 8 > chunk.length) throw new Error('INVALID_PROTOBUF');
      pos += 8;
    }
  }
  // 条目级校验 → 跳过并计数
  if (type !== 2) { skip(type === 1 ? 'HOTP' : 'UNSUPPORTED_TYPE'); return []; }
  const algorithm = codeAlg(alg);
  if (!algorithm) { skip('UNSUPPORTED_ALGORITHM'); return []; }
  if (digits !== 1 && digits !== 2) { skip('UNSUPPORTED_DIGITS'); return []; }
  if (!secret || secret.length < 1 || secret.length > 64) { skip('INVALID_SECRET'); return []; }
  if (utf8Encode(issuer).length > 256) { skip('ISSUER_TOO_LONG'); return []; }
  if (utf8Encode(name).length > 512) { skip('NAME_TOO_LONG'); return []; }

  let account = '';
  let useIssuer = issuer;
  if (name.length > 0) {
    const idx = name.indexOf(':');
    if (idx >= 0) {
      const prefix = name.slice(0, idx);
      account = name.slice(idx + 1);
      if (!useIssuer) useIssuer = prefix;
    } else {
      account = name;
    }
  }
  return [{ issuer: useIssuer, account, secret, algorithm, digits: digits === 1 ? 6 : 8 }];
}

function safeUtf8(bytes: Uint8Array): string {
  try {
    return utf8Decode(bytes);
  } catch {
    return '';
  }
}

/** 解析 otpauth-migration:// URI（含前置长度检查）。 */
export function parseMigrationUri(uri: string): DecodedMigration {
  if (typeof uri !== 'string' || uri.length > 96 * 1024) throw new Error('URI_TOO_LONG');
  if (!uri.startsWith('otpauth-migration://offline?')) throw new Error('INVALID_URI');
  const query = uri.substring('otpauth-migration://offline?'.length);
  const parts = query.split('&');
  let data = '';
  for (const p of parts) {
    const eq = p.indexOf('=');
    const key = eq >= 0 ? p.slice(0, eq) : p;
    if (key === 'data') {
      if (data) throw new Error('DUPLICATE_DATA');
      data = decodeURIComponent(eq >= 0 ? p.slice(eq + 1) : '');
    } else if (key.length > 0) {
      throw new Error('UNEXPECTED_PARAM');
    }
  }
  if (!data) throw new Error('MISSING_DATA');
  return decodeMigrationPayload(base64Decode(data));
}

export interface BuildMigrationResult {
  uris: string[];
  skipped: number;
}

/** 条目 → 分批（每码 ≤ MAX_ITEMS_PER_QR 条）；超长/非法条目跳过并计数。 */
export function buildMigrationUrisWithStats(items: MigrationItem[], batchId: number): BuildMigrationResult {
  const valid: MigrationItem[] = [];
  let skipped = 0;
  for (const it of items) {
    const label = itemLabel(it.issuer, it.account);
    if (utf8Encode(it.issuer).length > 256 || utf8Encode(label).length > 512
      || it.secret.length < 1 || it.secret.length > 64 || (it.digits !== 6 && it.digits !== 8)) {
      skipped++;
      continue;
    }
    valid.push(it);
  }
  const uris: string[] = [];
  const chunks: MigrationItem[][] = [];
  for (let i = 0; i < valid.length; i += MAX_ITEMS_PER_QR) {
    chunks.push(valid.slice(i, i + MAX_ITEMS_PER_QR));
  }
  const batchSize = chunks.length;
  for (let i = 0; i < batchSize; i++) {
    uris.push(migrationUriFor(encodeMigrationPayload(chunks[i], batchSize, i, batchId >>> 0)));
  }
  return { uris, skipped };
}

export function buildMigrationUris(items: MigrationItem[], batchId: number): string[] {
  return buildMigrationUrisWithStats(items, batchId).uris;
}

// ---------- 单条 otpauth:// ----------

export function parseOtpAuthUri(uri: string): OtpAuthParam {
  if (typeof uri !== 'string' || uri.length > 8192) throw new Error('URI_TOO_LONG');
  if (!uri.startsWith('otpauth://')) throw new Error('INVALID_URI');
  const rest = uri.substring('otpauth://'.length);
  const q = rest.indexOf('?');
  const pathPart = q >= 0 ? rest.substring(0, q) : rest;
  const query = q >= 0 ? rest.substring(q + 1) : '';
  const slash = pathPart.indexOf('/');
  const host = slash >= 0 ? pathPart.substring(0, slash) : pathPart;
  if (host !== 'totp') throw new Error('UNSUPPORTED_TYPE');
  const label = decodeURIComponent(slash >= 0 ? pathPart.substring(slash + 1) : '');
  if (label.length > 128) throw new Error('LABEL_TOO_LONG');
  const params: Record<string, string> = {};
  if (query.length > 0) {
    for (const part of query.split('&')) {
      const eq = part.indexOf('=');
      const k = eq >= 0 ? part.slice(0, eq) : part;
      const v = decodeURIComponent(eq >= 0 ? part.slice(eq + 1) : '');
      if (k === '') continue;
      if (params[k] !== undefined) throw new Error('DUPLICATE_PARAM');
      params[k] = v;
    }
  }
  if (!params['secret']) throw new Error('MISSING_SECRET');
  const secretBytes = decodeBase32(params['secret']);
  if (secretBytes.length < 1 || secretBytes.length > 64) throw new Error('INVALID_SECRET');
  const algorithm = (params['algorithm'] ?? 'SHA1').toUpperCase() as MigrationAlgorithm;
  if (algorithm !== 'SHA1' && algorithm !== 'SHA256' && algorithm !== 'SHA512') throw new Error('INVALID_ALGORITHM');
  const digitsNum = params['digits'] !== undefined ? Number(params['digits']) : 6;
  if (digitsNum === 7) throw new Error('UNSUPPORTED_7_DIGITS');
  if (digitsNum !== 6 && digitsNum !== 8) throw new Error('INVALID_DIGITS');
  const period = params['period'] !== undefined ? Number(params['period']) : 30;
  if (!Number.isInteger(period) || period < 15 || period > 120) throw new Error('INVALID_PERIOD');
  const issuerParam = params['issuer'];
  let issuer = issuerParam ?? '';
  let account = label;
  const idx = label.indexOf(':');
  if (idx >= 0) {
    if (!issuerParam) issuer = label.slice(0, idx);
    account = label.slice(idx + 1);
  }
  if (utf8Encode(issuer).length > 256) throw new Error('ISSUER_TOO_LONG');
  return {
    issuer, account, secret: encodeBase32(secretBytes),
    algorithm, digits: digitsNum as 6 | 8, period,
  };
}

export function formatOtpAuthUri(p: OtpAuthParam, secretBytes: Uint8Array): string {
  const label = encodeURIComponent(itemLabel(p.issuer, p.account));
  const q = [
    'secret=' + p.secret,
    'issuer=' + encodeURIComponent(p.issuer),
    'algorithm=' + p.algorithm,
    'digits=' + p.digits,
    'period=' + p.period,
  ];
  return 'otpauth://totp/' + label + '?' + q.join('&');
}

export function migrationItemToOtpAuthParam(item: MigrationItem): OtpAuthParam {
  return {
    issuer: item.issuer, account: item.account, secret: encodeBase32(item.secret),
    algorithm: item.algorithm, digits: item.digits, period: 30,
  };
}

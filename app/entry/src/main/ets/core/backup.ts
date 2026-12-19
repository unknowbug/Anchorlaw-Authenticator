// AA验证器 · 备份容器格式与 AAD（纯 TS，无平台依赖）
import { decodeBase32 } from './totp';
import { utf8Encode } from './migration';

export type BackupTier = 'L1' | 'L2';

export interface BackupItem {
  id: string;
  issuer: string;
  account: string;
  secret: string;              // BASE32
  algorithm: 'SHA1' | 'SHA256' | 'SHA512';
  digits: 6 | 8;
  period: number;
  sort_order: number;
  created_at: number;
  updated_at: number;
}

export interface BackupPayload {
  format: 2;
  vault_id: string;
  exported_at: number;
  device_id: string;
  items: BackupItem[];
}

export interface CipherBox {
  nonce: string;   // base64 12B
  ct: string;      // base64
  tag: string;     // base64 16B
}

export interface L2Kdf {
  id: 'pbkdf2-sha256';
  salt: string;    // base64 16B
  iter: number;
}

export interface L2Block {
  kdf: L2Kdf;
  wrapped_dek: CipherBox;
  verifier: CipherBox;
  recovery_kdf: L2Kdf;
  recovery_wrapped: CipherBox;
}

export interface BackupBody extends CipherBox {
  alg: 'AES-256-GCM';
  hkdf: 'HKDF-SHA256';
  salt: string;    // base64 16B
}

export interface BackupContainer {
  format: 2;
  tier: BackupTier;
  vault_id: string;
  body: BackupBody;
  l2?: L2Block;
  meta: { updated_at: number; item_count: number; device_id: string };
}

// ---------- AAD（字段域分离；与 backup-protocol-v0.2 §3 一致） ----------

export function bodyAad(tier: BackupTier, vaultId: string, saltB64: string): string {
  return `anchorlaw-auth|backup|2|${tier}|${vaultId}|body|${saltB64}`;
}

export function wrappedDekAad(vaultId: string, k: L2Kdf): string {
  return `anchorlaw-auth|backup|2|L2|${vaultId}|l2-dek|${k.id}|${k.salt}|${k.iter}`;
}

export function recoveryWrappedAad(vaultId: string, k: L2Kdf): string {
  return `anchorlaw-auth|backup|2|L2|${vaultId}|l2-recovery|${k.id}|${k.salt}|${k.iter}`;
}

export function verifierAad(vaultId: string): string {
  return `anchorlaw-auth|backup|2|L2|${vaultId}|l2-verifier`;
}

export function itemAad(vaultId: string, itemId: string): string {
  return `anchorlaw-auth|item|2|${vaultId}|${itemId}`;
}

export const VERIFIER_PLAINTEXT = 'H2FA-VERIFY';

// ---------- 校验 ----------

function isPlainObject(v: unknown): v is Record<string, unknown> {
  return typeof v === 'object' && v !== null && !Array.isArray(v);
}

function checkB64(v: unknown, expectedBytes: number | null, name: string): string {
  if (typeof v !== 'string' || v.length === 0 || v.length % 4 !== 0) {
    throw new Error('INVALID_' + name);
  }
  // 字符集校验（标准 base64）
  if (!/^[A-Za-z0-9+/]+={0,2}$/.test(v)) throw new Error('INVALID_' + name);
  if (expectedBytes !== null) {
    const pad = v.endsWith('==') ? 2 : v.endsWith('=') ? 1 : 0;
    const bytes = (v.length / 4) * 3 - pad;
    if (bytes !== expectedBytes) throw new Error('INVALID_' + name);
  }
  return v;
}

export function validateBackupItem(it: unknown): BackupItem {
  if (!isPlainObject(it)) throw new Error('INVALID_ITEM');
  const o = it as Record<string, unknown>;
  if (typeof o.id !== 'string' || o.id.length === 0 || o.id.length > 64) throw new Error('INVALID_ITEM_ID');
  if (typeof o.issuer !== 'string' || typeof o.account !== 'string') throw new Error('INVALID_ITEM_TEXT');
  if (utf8Encode(o.issuer).length > 256 || utf8Encode(o.account).length > 512) throw new Error('ITEM_TEXT_TOO_LONG');
  if (typeof o.secret !== 'string') throw new Error('INVALID_SECRET');
  let keyLen = 0;
  try { keyLen = decodeBase32(o.secret).length; } catch { throw new Error('INVALID_SECRET'); }
  if (keyLen < 1 || keyLen > 64) throw new Error('INVALID_SECRET');
  if (o.algorithm !== 'SHA1' && o.algorithm !== 'SHA256' && o.algorithm !== 'SHA512') throw new Error('INVALID_ALGORITHM');
  if (o.digits !== 6 && o.digits !== 8) throw new Error('INVALID_DIGITS');
  if (typeof o.period !== 'number' || !Number.isInteger(o.period) || o.period < 15 || o.period > 120) throw new Error('INVALID_PERIOD');
  for (const k of ['sort_order', 'created_at', 'updated_at']) {
    if (typeof o[k] !== 'number' || !Number.isFinite(o[k] as number)) throw new Error('INVALID_ITEM_NUMBER');
  }
  return o as unknown as BackupItem;
}

export function validateBackupPayload(p: unknown): BackupPayload {
  if (!isPlainObject(p)) throw new Error('INVALID_PAYLOAD');
  const o = p as Record<string, unknown>;
  if (o.format !== 2) throw new Error('UNSUPPORTED_FORMAT');
  if (typeof o.vault_id !== 'string' || o.vault_id.length === 0 || o.vault_id.length > 64) throw new Error('INVALID_VAULT_ID');
  if (typeof o.exported_at !== 'number' || typeof o.device_id !== 'string') throw new Error('INVALID_PAYLOAD');
  if (!Array.isArray(o.items) || o.items.length > 2000) throw new Error('TOO_MANY_ITEMS');
  for (const it of o.items) validateBackupItem(it);
  return p as unknown as BackupPayload;
}

export function parseBackupPayload(json: string): BackupPayload {
  let v: unknown;
  try { v = JSON.parse(json); } catch { throw new Error('INVALID_JSON'); }
  return validateBackupPayload(v);
}

export function validateContainer(c: unknown): BackupContainer {
  if (!isPlainObject(c)) throw new Error('INVALID_CONTAINER');
  const o = c as Record<string, unknown>;
  if (o.format !== 2) throw new Error('UNSUPPORTED_FORMAT');
  if (o.tier !== 'L1' && o.tier !== 'L2') throw new Error('INVALID_TIER');
  if (typeof o.vault_id !== 'string' || o.vault_id.length === 0) throw new Error('INVALID_VAULT_ID');
  const b = o.body;
  if (!isPlainObject(b)) throw new Error('INVALID_BODY');
  const body = b as Record<string, unknown>;
  if (body.alg !== 'AES-256-GCM' || body.hkdf !== 'HKDF-SHA256') throw new Error('INVALID_BODY');
  checkB64(body.salt, 16, 'SALT');
  checkB64(body.nonce, 12, 'NONCE');
  checkB64(body.tag, 16, 'TAG');
  if (typeof body.ct !== 'string' || body.ct.length === 0) throw new Error('INVALID_CT');
  if (o.tier === 'L2') {
    const l2 = o.l2;
    if (!isPlainObject(l2)) throw new Error('INVALID_L2');
    const l = l2 as Record<string, unknown>;
    checkKdf(l.kdf);
    checkKdf(l.recovery_kdf);
    checkBox(l.wrapped_dek);
    checkBox(l.recovery_wrapped);
    checkBox(l.verifier);
  }
  if (!isPlainObject(o.meta)) throw new Error('INVALID_META');
  return c as unknown as BackupContainer;
}

function checkKdf(v: unknown): void {
  if (!isPlainObject(v)) throw new Error('INVALID_KDF');
  const k = v as Record<string, unknown>;
  if (k.id !== 'pbkdf2-sha256') throw new Error('INVALID_KDF');
  checkB64(k.salt, 16, 'KDF_SALT');
  if (typeof k.iter !== 'number' || !Number.isInteger(k.iter) || k.iter < 600000) throw new Error('INVALID_KDF_ITER');
}

function checkBox(v: unknown): void {
  if (!isPlainObject(v)) throw new Error('INVALID_BOX');
  const box = v as Record<string, unknown>;
  checkB64(box.nonce, 12, 'NONCE');
  checkB64(box.tag, 16, 'TAG');
  if (typeof box.ct !== 'string' || box.ct.length === 0) throw new Error('INVALID_CT');
}

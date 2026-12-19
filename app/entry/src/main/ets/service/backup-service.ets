// BackupService —— 备份载荷构建 + 容器 L1/L2 加解密（纯逻辑，云传输由上层接入）
import { aesGcmEncrypt, aesGcmDecrypt, hkdfSha256, randomBytes } from '../core/crypto-harmony';
import { base64Encode, base64Decode, utf8Encode, utf8Decode } from '../core/migration';
import {
  BackupContainer, BackupPayload, BackupItem, BackupBody, BackupTier, validateContainer,
  parseBackupPayload, validateBackupPayload, bodyAad, BackupItem as BI,
} from '../core/backup';
import { TotpItem } from '../model/types';
import { L2State } from './l2-service';

const HKDF_INFO = 'h2fa-backup-v2-content';

export function buildPayload(items: TotpItem[], vaultId: string, deviceId: string, now: number): BackupPayload {
  const out: BackupItem[] = [];
  for (const it of items) {
    out.push({
      id: it.id, issuer: it.issuer, account: it.account, secret: it.secret,
      algorithm: it.algorithm, digits: it.digits, period: it.period,
      sort_order: it.sortOrder, created_at: it.createdAt, updated_at: it.updatedAt,
    });
  }
  return { format: 2, vault_id: vaultId, exported_at: now, device_id: deviceId, items: out };
}

async function encryptBody(payload: BackupPayload, tier: BackupTier, baseKey: Uint8Array): Promise<BackupBody> {
  const salt = await randomBytes(16);
  const nonce = await randomBytes(12);
  const saltB64 = base64Encode(salt);
  const subkey = await hkdfSha256(baseKey, salt, HKDF_INFO, 32);
  const aad = bodyAad(tier, payload.vault_id, saltB64);
  const plain = utf8Encode(JSON.stringify(payload));
  const out = await aesGcmEncrypt(subkey, nonce, utf8Encode(aad), plain);
  return {
    alg: 'AES-256-GCM', hkdf: 'HKDF-SHA256',
    salt: saltB64, nonce: base64Encode(nonce), ct: base64Encode(out.ct), tag: base64Encode(out.tag),
  };
}

async function decryptBody(container: BackupContainer, baseKey: Uint8Array): Promise<BackupPayload> {
  const body = container.body;
  if (body.alg !== 'AES-256-GCM' || body.hkdf !== 'HKDF-SHA256') throw new Error('INVALID_BODY');
  const salt = base64Decode(body.salt);
  const subkey = await hkdfSha256(baseKey, salt, HKDF_INFO, 32);
  const aad = bodyAad(container.tier, container.vault_id, body.salt);
  const plain = await aesGcmDecrypt(
    subkey, base64Decode(body.nonce), utf8Encode(aad), base64Decode(body.ct), base64Decode(body.tag),
  );
  const payload = parseBackupPayload(utf8Decode(plain));
  if (payload.vault_id !== container.vault_id) throw new Error('VAULT_ID_MISMATCH');
  return payload;
}

export async function sealL1(payload: BackupPayload, l1Key: Uint8Array): Promise<BackupContainer> {
  validateBackupPayload(payload);
  const body = await encryptBody(payload, 'L1', l1Key);
  return {
    format: 2, tier: 'L1', vault_id: payload.vault_id, body,
    meta: { updated_at: payload.exported_at, item_count: payload.items.length, device_id: payload.device_id },
  };
}

export async function openL1(container: BackupContainer, l1Key: Uint8Array): Promise<BackupPayload> {
  validateContainer(container);
  if (container.tier !== 'L1') throw new Error('TIER_MISMATCH');
  return decryptBody(container, l1Key);
}

export async function sealL2(payload: BackupPayload, l2State: L2State, l2Dek: Uint8Array): Promise<BackupContainer> {
  validateBackupPayload(payload);
  const body = await encryptBody(payload, 'L2', l2Dek);
  return {
    format: 2, tier: 'L2', vault_id: payload.vault_id, body,
    l2: {
      kdf: l2State.kdf,
      wrapped_dek: l2State.wrappedDek,
      verifier: l2State.verifier,
      recovery_kdf: l2State.recoveryKdf,
      recovery_wrapped: l2State.recoveryWrapped,
    },
    meta: { updated_at: payload.exported_at, item_count: payload.items.length, device_id: payload.device_id },
  };
}

export async function openL2(container: BackupContainer, l2Dek: Uint8Array): Promise<BackupPayload> {
  validateContainer(container);
  if (container.tier !== 'L2') throw new Error('TIER_MISMATCH');
  return decryptBody(container, l2Dek);
}

export function payloadToItems(payload: BackupPayload): TotpItem[] {
  const out: TotpItem[] = [];
  for (const it of payload.items) {
    out.push({
      id: it.id, issuer: it.issuer, account: it.account, secret: it.secret,
      algorithm: it.algorithm, digits: it.digits, period: it.period,
      sortOrder: it.sort_order, createdAt: it.created_at, updatedAt: it.updated_at,
    });
  }
  return out;
}

// AA验证器 · HarmonyOS Crypto Architecture Kit 绑定
import { cryptoFramework } from '@kit.CryptoArchitectureKit';
import { TotpAlgorithm, HmacFn } from './totp';

export async function hmacSha(algorithm: TotpAlgorithm, key: Uint8Array, message: Uint8Array): Promise<Uint8Array> {
  const mac = cryptoFramework.createMac(algorithm);
  const gen = cryptoFramework.createSymKeyGenerator('HMAC');
  const symKey = await gen.convertKey({ data: key });
  await mac.init(symKey);
  await mac.update({ data: message });
  const out = await mac.doFinal();
  return out.data;
}

export const hmacFn: HmacFn = hmacSha;

export async function randomBytes(len: number): Promise<Uint8Array> {
  const rnd = cryptoFramework.createRandom();
  const out = await rnd.generateRandom(len);
  return out.data;
}

export interface AesGcmOut {
  ct: Uint8Array;
  tag: Uint8Array;
}

async function aesKey(key: Uint8Array): Promise<cryptoFramework.SymKey> {
  const gen = cryptoFramework.createSymKeyGenerator('AES256');
  return await gen.convertKey({ data: key });
}

export async function aesGcmEncrypt(key: Uint8Array, nonce: Uint8Array, aad: Uint8Array, plain: Uint8Array): Promise<AesGcmOut> {
  const cipher = cryptoFramework.createCipher('AES256|GCM|NoPadding');
  const params: cryptoFramework.GcmParamsSpec = {
    algName: 'GcmParamsSpec',
    iv: { data: nonce },
    aad: { data: aad },
    authTag: { data: new Uint8Array(16) },
  };
  await cipher.init(cryptoFramework.CryptoMode.ENCRYPT_MODE, await aesKey(key), params);
  const out = await cipher.doFinal({ data: plain });
  const data = out.data;
  if (data.length < 16) {
    throw new Error('GCM_OUTPUT_INVALID');
  }
  return { ct: data.slice(0, data.length - 16), tag: data.slice(data.length - 16) };
}

export async function aesGcmDecrypt(key: Uint8Array, nonce: Uint8Array, aad: Uint8Array, ct: Uint8Array, tag: Uint8Array): Promise<Uint8Array> {
  const cipher = cryptoFramework.createCipher('AES256|GCM|NoPadding');
  const params: cryptoFramework.GcmParamsSpec = {
    algName: 'GcmParamsSpec',
    iv: { data: nonce },
    aad: { data: aad },
    authTag: { data: tag },
  };
  await cipher.init(cryptoFramework.CryptoMode.DECRYPT_MODE, await aesKey(key), params);
  const out = await cipher.doFinal({ data: ct });
  return out.data;
}

export async function pbkdf2Sha256(password: Uint8Array, salt: Uint8Array, iterations: number, keySize: number): Promise<Uint8Array> {
  const kdf = cryptoFramework.createKdf('PBKDF2|SHA256');
  const spec: cryptoFramework.PBKDF2Spec = {
    algName: 'PBKDF2',
    password: password,
    salt: salt,
    iterations: iterations,
    keySize: keySize,
  };
  const out = await kdf.generateSecret(spec);
  return out.data;
}

export async function hkdfSha256(ikm: Uint8Array, salt: Uint8Array, info: string, keySize: number): Promise<Uint8Array> {
  const kdf = cryptoFramework.createKdf('HKDF|SHA256');
  const infoBytes = new Uint8Array(info.length);
  for (let i = 0; i < info.length; i++) infoBytes[i] = info.charCodeAt(i) & 0x7f;
  const spec: cryptoFramework.HKDFSpec = {
    algName: 'HKDF',
    key: ikm,
    salt: salt,
    info: infoBytes,
    keySize: keySize,
  };
  const out = await kdf.generateSecret(spec);
  return out.data;
}

// KeyManager —— HUKS 包裹 local_dek；local_dek 用于本机数据 AES-256-GCM 加密
import { huks } from '@kit.UniversalKeystoreKit';
import { preferences } from '@kit.ArkData';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { common } from '@kit.AbilityKit';
import { aesGcmEncrypt, aesGcmDecrypt, randomBytes } from '../core/crypto-harmony';
import { base64Encode, base64Decode, utf8Encode, utf8Decode } from '../core/migration';

const KEY_ALIAS = 'aa_vault_key';
const KEY_PREF = 'aa_keys';
const P_WRAP_NONCE = 'local_dek_nonce';
const P_WRAP_CT = 'local_dek_wrapped';
const AAD_LOCAL_DEK = 'anchorlaw-auth|local-dek|2';
const AUDIT_ALIAS = 'aa_audit_key';
const AAD_AUDIT = 'anchorlaw-auth|audit|2';

interface AuditBox {
  nonce: string;
  ct: string;
}

interface WrapBox {
  nonce: string;
  ct: string;
  tag: string;
}

export class KeyManager {
  private ctx: common.Context;
  private prefs: preferences.Preferences | null = null;
  private dek: Uint8Array | null = null;

  constructor(ctx: common.Context) {
    this.ctx = ctx;
  }

  private async getPrefs(): Promise<preferences.Preferences> {
    if (this.prefs === null) {
      this.prefs = await preferences.getPreferences(this.ctx, KEY_PREF);
    }
    return this.prefs;
  }

  private async ensureKey(alias: string): Promise<void> {
    let exist = false;
    try {
      exist = await huks.isKeyItemExist(alias, { properties: [] });
    } catch (e) {
      // HUKS 在密钥不存在时以 12000011 拒绝（"The queried entity does not exist"），按不存在处理。
      hilog.info(0x0000, 'AAKey', 'isKeyItemExist threw: %{public}s', (e as Error).message);
      exist = false;
    }
    hilog.info(0x0000, 'AAKey', 'isKeyItemExist=%{public}s', exist ? 'true' : 'false');
    if (exist) return;
    const props: huks.HuksParam[] = [
      { tag: huks.HuksTag.HUKS_TAG_ALGORITHM, value: huks.HuksKeyAlg.HUKS_ALG_AES },
      { tag: huks.HuksTag.HUKS_TAG_KEY_SIZE, value: huks.HuksKeySize.HUKS_AES_KEY_SIZE_256 },
      { tag: huks.HuksTag.HUKS_TAG_PURPOSE, value: huks.HuksKeyPurpose.HUKS_KEY_PURPOSE_ENCRYPT | huks.HuksKeyPurpose.HUKS_KEY_PURPOSE_DECRYPT },
      { tag: huks.HuksTag.HUKS_TAG_PADDING, value: huks.HuksKeyPadding.HUKS_PADDING_NONE },
      { tag: huks.HuksTag.HUKS_TAG_BLOCK_MODE, value: huks.HuksCipherMode.HUKS_MODE_GCM },
    ];
    try {
      await huks.generateKeyItem(alias, { properties: props });
      hilog.info(0x0000, 'AAKey', 'generateKeyItem ok alias=%{public}s', alias);
    } catch (e) {
      hilog.error(0x0000, 'AAKey', 'generateKeyItem failed: %{public}s', (e as Error).message);
      throw new Error((e as Error).message);
    }
  }

  private async huksGcmEncrypt(alias: string, plain: Uint8Array, aad: Uint8Array, nonce: Uint8Array): Promise<Uint8Array> {
    const props: huks.HuksParam[] = [
      { tag: huks.HuksTag.HUKS_TAG_ALGORITHM, value: huks.HuksKeyAlg.HUKS_ALG_AES },
      { tag: huks.HuksTag.HUKS_TAG_KEY_SIZE, value: huks.HuksKeySize.HUKS_AES_KEY_SIZE_256 },
      { tag: huks.HuksTag.HUKS_TAG_PURPOSE, value: huks.HuksKeyPurpose.HUKS_KEY_PURPOSE_ENCRYPT },
      { tag: huks.HuksTag.HUKS_TAG_PADDING, value: huks.HuksKeyPadding.HUKS_PADDING_NONE },
      { tag: huks.HuksTag.HUKS_TAG_BLOCK_MODE, value: huks.HuksCipherMode.HUKS_MODE_GCM },
      { tag: huks.HuksTag.HUKS_TAG_NONCE, value: nonce },
      { tag: huks.HuksTag.HUKS_TAG_ASSOCIATED_DATA, value: aad },
    ];
    const options: huks.HuksOptions = { properties: props, inData: plain };
    try {
      const session = await huks.initSession(alias, options);
      const out = await huks.finishSession(session.handle, options);
      if (out.outData === undefined) throw new Error('HUKS_NO_OUTPUT');
      hilog.info(0x0000, 'AAKey', 'huks wrap ok len=%{public}d', out.outData.length);
      return out.outData;
    } catch (e) {
      hilog.error(0x0000, 'AAKey', 'huks wrap failed: %{public}s', (e as Error).message);
      throw new Error((e as Error).message);
    }
  }

  private async huksGcmDecrypt(alias: string, full: Uint8Array, aad: Uint8Array, nonce: Uint8Array): Promise<Uint8Array> {
    if (full.length < 16) throw new Error('HUKS_WRAP_INVALID');
    const ct = full.slice(0, full.length - 16);
    const tag = full.slice(full.length - 16);
    const props: huks.HuksParam[] = [
      { tag: huks.HuksTag.HUKS_TAG_ALGORITHM, value: huks.HuksKeyAlg.HUKS_ALG_AES },
      { tag: huks.HuksTag.HUKS_TAG_KEY_SIZE, value: huks.HuksKeySize.HUKS_AES_KEY_SIZE_256 },
      { tag: huks.HuksTag.HUKS_TAG_PURPOSE, value: huks.HuksKeyPurpose.HUKS_KEY_PURPOSE_DECRYPT },
      { tag: huks.HuksTag.HUKS_TAG_PADDING, value: huks.HuksKeyPadding.HUKS_PADDING_NONE },
      { tag: huks.HuksTag.HUKS_TAG_BLOCK_MODE, value: huks.HuksCipherMode.HUKS_MODE_GCM },
      { tag: huks.HuksTag.HUKS_TAG_NONCE, value: nonce },
      { tag: huks.HuksTag.HUKS_TAG_ASSOCIATED_DATA, value: aad },
      { tag: huks.HuksTag.HUKS_TAG_AE_TAG, value: tag },
    ];
    const options: huks.HuksOptions = { properties: props, inData: ct };
    const session = await huks.initSession(alias, options);
    const out = await huks.finishSession(session.handle, options);
    if (out.outData === undefined) throw new Error('HUKS_NO_OUTPUT');
    return out.outData;
  }

  /** 取得（必要时创建）local_dek（32B）。只在内存缓存。 */
  async getLocalDek(): Promise<Uint8Array> {
    if (this.dek !== null) return this.dek;
    await this.ensureKey(KEY_ALIAS);
    const prefs = await this.getPrefs();
    const nonceB64 = await prefs.get(P_WRAP_NONCE, '') as string;
    const ctB64 = await prefs.get(P_WRAP_CT, '') as string;
    if (nonceB64.length > 0 && ctB64.length > 0) {
      const nonce = base64Decode(nonceB64);
      const full = base64Decode(ctB64);
      const dek = await this.huksGcmDecrypt(KEY_ALIAS, full, utf8Encode(AAD_LOCAL_DEK), nonce);
      if (dek.length !== 32) throw new Error('LOCAL_DEK_INVALID');
      this.dek = dek;
      return dek;
    }
    hilog.info(0x0000, 'AAKey', 'creating new local_dek');
    const dek = await randomBytes(32);
    const nonce = await randomBytes(12);
    const wrapped = await this.huksGcmEncrypt(KEY_ALIAS, dek, utf8Encode(AAD_LOCAL_DEK), nonce);
    await prefs.put(P_WRAP_NONCE, base64Encode(nonce));
    await prefs.put(P_WRAP_CT, base64Encode(wrapped));
    await prefs.flush();
    this.dek = dek;
    return dek;
  }

  async seal(plain: string, aad: string): Promise<string> {
    const dek = await this.getLocalDek();
    const nonce = await randomBytes(12);
    const out = await aesGcmEncrypt(dek, nonce, utf8Encode(aad), utf8Encode(plain));
    const box: WrapBox = { nonce: base64Encode(nonce), ct: base64Encode(out.ct), tag: base64Encode(out.tag) };
    return JSON.stringify(box);
  }

  async open(boxJson: string, aad: string): Promise<string> {
    const dek = await this.getLocalDek();
    const box = JSON.parse(boxJson) as WrapBox;
    const plain = await aesGcmDecrypt(
      dek, base64Decode(box.nonce), utf8Encode(aad), base64Decode(box.ct), base64Decode(box.tag),
    );
    return utf8Decode(plain);
  }

  /** 导出留痕：用独立 HUKS 密钥 aa_audit_key 加密，不随「清空本机数据」删除。 */
  async sealAudit(plain: string): Promise<string> {
    await this.ensureKey(AUDIT_ALIAS);
    const nonce = await randomBytes(12);
    const out = await this.huksGcmEncrypt(AUDIT_ALIAS, utf8Encode(plain), utf8Encode(AAD_AUDIT), nonce);
    const box: AuditBox = { nonce: base64Encode(nonce), ct: base64Encode(out) };
    return JSON.stringify(box);
  }

  async openAudit(boxJson: string): Promise<string> {
    await this.ensureKey(AUDIT_ALIAS);
    const box = JSON.parse(boxJson) as AuditBox;
    const out = await this.huksGcmDecrypt(AUDIT_ALIAS, base64Decode(box.ct), utf8Encode(AAD_AUDIT), base64Decode(box.nonce));
    return utf8Decode(out);
  }

  /** 清空本机密钥：删除 HUKS 中 vault_key 及 wrapped local_dek。 */
  async clearAll(): Promise<void> {
    this.dek = null;
    try {
      await huks.deleteKeyItem(KEY_ALIAS, { properties: [] });
    } catch (e) {
      // ignore
    }
    const prefs = await this.getPrefs();
    await prefs.delete(P_WRAP_NONCE);
    await prefs.delete(P_WRAP_CT);
    await prefs.flush();
  }
}

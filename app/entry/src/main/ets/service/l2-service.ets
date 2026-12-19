// L2Service —— 整库云端备份加密的口令层（L2_DEK / KEK / 恢复码）
import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { pbkdf2Sha256, randomBytes, aesGcmEncrypt, aesGcmDecrypt } from '../core/crypto-harmony';
import { base64Encode, base64Decode, utf8Encode, utf8Decode } from '../core/migration';
import { checkPassphrase, normalizePassphrase, normalizeRecoveryCode } from '../core/password';
import { L2Kdf, L2Block, CipherBox, VERIFIER_PLAINTEXT, wrappedDekAad, recoveryWrappedAad, verifierAad } from '../core/backup';
import { KeyManager } from './key-manager';

export type Box = CipherBox;

export interface L2State {
  kdf: L2Kdf;
  wrappedDek: Box;
  verifier: Box;
  recoveryKdf: L2Kdf;
  recoveryWrapped: Box;
}

interface RecoveryBuild {
  kdf: L2Kdf;
  wrapped: Box;
}

const PREF = 'aa_l2';
const KEY_STATE = 'l2_state';
const ITER = 600000;

export class L2Service {
  private ctx: common.Context;
  private keys: KeyManager;
  private vaultId: string;
  private prefs: preferences.Preferences | null = null;
  private dek: Uint8Array | null = null;

  constructor(ctx: common.Context, keys: KeyManager, vaultId: string) {
    this.ctx = ctx;
    this.keys = keys;
    this.vaultId = vaultId;
  }

  private async getPrefs(): Promise<preferences.Preferences> {
    if (this.prefs === null) this.prefs = await preferences.getPreferences(this.ctx, PREF);
    return this.prefs;
  }

  private stateAad(): string {
    return 'anchorlaw-auth|l2-state|2|' + this.vaultId;
  }

  private async backoffRemaining(): Promise<number> {
    const p = await this.getPrefs();
    const until = await p.get('lock_until', 0) as number;
    const left = until - Date.now();
    return left > 0 ? left : 0;
  }

  private async recordFailure(): Promise<number> {
    const p = await this.getPrefs();
    const count = (await p.get('fail_count', 0) as number) + 1;
    await p.put('fail_count', count);
    let until = 0;
    if (count >= 5) {
      const sec = Math.min(30 * Math.pow(2, count - 5), 300);
      until = Date.now() + sec * 1000;
      await p.put('lock_until', until);
    }
    await p.flush();
    return until > Date.now() ? until - Date.now() : 0;
  }

  private async clearFailures(): Promise<void> {
    const p = await this.getPrefs();
    await p.put('fail_count', 0);
    await p.put('lock_until', 0);
    await p.flush();
  }

  async getBackoffRemaining(): Promise<number> {
    return await this.backoffRemaining();
  }

  async loadState(): Promise<L2State | null> {
    const p = await this.getPrefs();
    const box = await p.get(KEY_STATE, '') as string;
    if (box.length === 0) return null;
    const json = await this.keys.open(box, this.stateAad());
    return JSON.parse(json) as L2State;
  }

  private async saveState(st: L2State): Promise<void> {
    const p = await this.getPrefs();
    const box = await this.keys.seal(JSON.stringify(st), this.stateAad());
    await p.put(KEY_STATE, box);
    await p.flush();
  }

  private async enc(key: Uint8Array, aad: string, plain: Uint8Array): Promise<Box> {
    const nonce = await randomBytes(12);
    const out = await aesGcmEncrypt(key, nonce, utf8Encode(aad), plain);
    return { nonce: base64Encode(nonce), ct: base64Encode(out.ct), tag: base64Encode(out.tag) };
  }

  private async dec(key: Uint8Array, aad: string, box: Box): Promise<Uint8Array> {
    return await aesGcmDecrypt(
      key, base64Decode(box.nonce), utf8Encode(aad), base64Decode(box.ct), base64Decode(box.tag),
    );
  }

  private async deriveKek(passphrase: string, kdf: L2Kdf): Promise<Uint8Array> {
    return await pbkdf2Sha256(utf8Encode(normalizePassphrase(passphrase)), base64Decode(kdf.salt), kdf.iter, 32);
  }

  private async buildRecovery(recoveryCode: string, l2dek: Uint8Array): Promise<RecoveryBuild> {
    const salt = await randomBytes(16);
    const kdf: L2Kdf = { id: 'pbkdf2-sha256', salt: base64Encode(salt), iter: ITER };
    const rkek = await pbkdf2Sha256(utf8Encode(recoveryCode), salt, ITER, 32);
    const wrapped = await this.enc(rkek, recoveryWrappedAad(this.vaultId, kdf), l2dek);
    return { kdf, wrapped };
  }

  private newRecoveryCode(): Promise<string> {
    return randomBytes(16).then((b: Uint8Array): string => {
      let s = '';
      for (let i = 0; i < b.length; i++) s += b[i].toString(16).padStart(2, '0').toUpperCase();
      return s;
    });
  }

  /** 启用 L2：返回一次性恢复码（32 hex）。 */
  async enable(passphrase: string): Promise<string> {
    const chk = checkPassphrase(passphrase);
    if (!chk.ok) throw new Error(chk.reason);
    const salt = await randomBytes(16);
    const kdf: L2Kdf = { id: 'pbkdf2-sha256', salt: base64Encode(salt), iter: ITER };
    const kek = await this.deriveKek(passphrase, kdf);
    const l2dek = await randomBytes(32);
    const wrappedDek = await this.enc(kek, wrappedDekAad(this.vaultId, kdf), l2dek);
    const verifier = await this.enc(kek, verifierAad(this.vaultId), utf8Encode(VERIFIER_PLAINTEXT));
    const recoveryCode = await this.newRecoveryCode();
    const rec = await this.buildRecovery(recoveryCode, l2dek);
    const st: L2State = {
      kdf: kdf, wrappedDek: wrappedDek, verifier: verifier,
      recoveryKdf: rec.kdf, recoveryWrapped: rec.wrapped,
    };
    await this.saveState(st);
    this.dek = l2dek;
    return recoveryCode;
  }

  /** 从云端备份容器的 l2 块解锁（新设备 / 本地无 l2_state）。成功后调用 adoptBlock 保存本地状态。 */
  setVaultId(v: string): void {
    this.vaultId = v;
  }

  async unlockFromBlock(block: L2Block, passphrase: string, vaultId: string): Promise<boolean> {
    this.dek = null;
    if (await this.backoffRemaining() > 0) return false;
    try {
      const kek = await this.deriveKek(passphrase, block.kdf);
      const plain = await this.dec(kek, verifierAad(vaultId), block.verifier);
      if (utf8Decode(plain) !== VERIFIER_PLAINTEXT) { await this.recordFailure(); return false; }
      const dek = await this.dec(kek, wrappedDekAad(vaultId, block.kdf), block.wrapped_dek);
      if (dek.length !== 32) { await this.recordFailure(); return false; }
      this.dek = dek;
      this.vaultId = vaultId;
      await this.clearFailures();
      return true;
    } catch (e) {
      this.dek = null;
      await this.recordFailure();
      return false;
    }
  }

  async unlockFromBlockWithRecovery(block: L2Block, code: string, vaultId: string): Promise<boolean> {
    this.dek = null;
    if (await this.backoffRemaining() > 0) return false;
    const norm = normalizeRecoveryCode(code);
    if (norm.length === 0) { await this.recordFailure(); return false; }
    try {
      const rkek = await pbkdf2Sha256(utf8Encode(norm), base64Decode(block.recovery_kdf.salt), block.recovery_kdf.iter, 32);
      const dek = await this.dec(rkek, recoveryWrappedAad(vaultId, block.recovery_kdf), block.recovery_wrapped);
      if (dek.length !== 32) { await this.recordFailure(); return false; }
      this.dek = dek;
      this.vaultId = vaultId;
      await this.clearFailures();
      return true;
    } catch (e) {
      this.dek = null;
      await this.recordFailure();
      return false;
    }
  }

  /** 采纳云端 l2 块为本地 L2 状态（之后上传仍为 L2）。 */
  async adoptBlock(block: L2Block): Promise<void> {
    const st: L2State = {
      kdf: block.kdf, wrappedDek: block.wrapped_dek, verifier: block.verifier,
      recoveryKdf: block.recovery_kdf, recoveryWrapped: block.recovery_wrapped,
    };
    await this.saveState(st);
  }

  async verifyPassphrase(passphrase: string): Promise<boolean> {
    const st = await this.loadState();
    if (st === null) return false;
    try {
      const kek = await this.deriveKek(passphrase, st.kdf);
      const plain = await this.dec(kek, verifierAad(this.vaultId), st.verifier);
      return utf8Decode(plain) === VERIFIER_PLAINTEXT;
    } catch (e) {
      return false;
    }
  }

  async unlock(passphrase: string): Promise<boolean> {
    this.dek = null;
    if (await this.backoffRemaining() > 0) return false;
    const st = await this.loadState();
    if (st === null) return false;
    try {
      const kek = await this.deriveKek(passphrase, st.kdf);
      const plain = await this.dec(kek, verifierAad(this.vaultId), st.verifier);
      if (utf8Decode(plain) !== VERIFIER_PLAINTEXT) {
        await this.recordFailure();
        return false;
      }
      this.dek = await this.dec(kek, wrappedDekAad(this.vaultId, st.kdf), st.wrappedDek);
      if (this.dek.length !== 32) { this.dek = null; await this.recordFailure(); return false; }
      await this.clearFailures();
      return true;
    } catch (e) {
      this.dek = null;
      await this.recordFailure();
      return false;
    }
  }

  async unlockWithRecovery(code: string): Promise<boolean> {
    this.dek = null;
    if (await this.backoffRemaining() > 0) return false;
    const norm = normalizeRecoveryCode(code);
    if (norm.length === 0) { await this.recordFailure(); return false; }
    const st = await this.loadState();
    if (st === null) return false;
    try {
      const rkek = await pbkdf2Sha256(utf8Encode(norm), base64Decode(st.recoveryKdf.salt), st.recoveryKdf.iter, 32);
      const dek = await this.dec(rkek, recoveryWrappedAad(this.vaultId, st.recoveryKdf), st.recoveryWrapped);
      if (dek.length !== 32) { this.dek = null; await this.recordFailure(); return false; }
      this.dek = dek;
      await this.clearFailures();
      return true;
    } catch (e) {
      this.dek = null;
      await this.recordFailure();
      return false;
    }
  }

  /** 修改口令：需会话已解锁；返回新恢复码（旧作废）。 */
  async changePassphrase(newPassphrase: string): Promise<string> {
    if (this.dek === null) throw new Error('L2_LOCKED');
    const chk = checkPassphrase(newPassphrase);
    if (!chk.ok) throw new Error(chk.reason);
    const l2dek = this.dek;
    const salt = await randomBytes(16);
    const kdf: L2Kdf = { id: 'pbkdf2-sha256', salt: base64Encode(salt), iter: ITER };
    const kek = await this.deriveKek(newPassphrase, kdf);
    const wrappedDek = await this.enc(kek, wrappedDekAad(this.vaultId, kdf), l2dek);
    const verifier = await this.enc(kek, verifierAad(this.vaultId), utf8Encode(VERIFIER_PLAINTEXT));
    const recoveryCode = await this.newRecoveryCode();
    const rec = await this.buildRecovery(recoveryCode, l2dek);
    const st: L2State = {
      kdf: kdf, wrappedDek: wrappedDek, verifier: verifier,
      recoveryKdf: rec.kdf, recoveryWrapped: rec.wrapped,
    };
    await this.saveState(st);
    return recoveryCode;
  }

  async disable(): Promise<void> {
    const p = await this.getPrefs();
    await p.delete(KEY_STATE);
    await p.put('fail_count', 0);
    await p.put('lock_until', 0);
    await p.flush();
    this.dek = null;
  }

  isUnlocked(): boolean {
    return this.dek !== null;
  }

  getDek(): Uint8Array | null {
    return this.dek;
  }

  lock(): void {
    this.dek = null;
  }
}

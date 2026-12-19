// BackupController —— 云备份流程编排（L1/L2 选择、覆盖检查、恢复写本地）
// 注意：StubCloudTransport 与 dev L1 key 仅用于开发期联调；生产将替换为 CloudFoundationKit/后端 API。
import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { BackupContainer, BackupPayload } from '../core/backup';
import { randomBytes } from '../core/crypto-harmony';
import { base64Encode, base64Decode } from '../core/migration';
import { TotpItem } from '../model/types';
import { VaultStore } from './vault-store';
import { L2Service } from './l2-service';
import { buildPayload, sealL1, openL1, sealL2, openL2, payloadToItems } from './backup-service';
import { CloudTransport, BackupMeta } from './cloud-transport';

const DEV_PREF = 'aa_dev_backup';

export class BackupController {
  private ctx: common.Context;
  private store: VaultStore;
  private l2: L2Service;
  private transport: CloudTransport;
  private vaultId: string;
  private deviceId: string;
  private prefs: preferences.Preferences | null = null;

  constructor(ctx: common.Context, store: VaultStore, l2: L2Service, transport: CloudTransport,
              vaultId: string, deviceId: string) {
    this.ctx = ctx;
    this.store = store;
    this.l2 = l2;
    this.transport = transport;
    this.vaultId = vaultId;
    this.deviceId = deviceId;
  }

  private async getPrefs(): Promise<preferences.Preferences> {
    if (this.prefs === null) this.prefs = await preferences.getPreferences(this.ctx, DEV_PREF);
    return this.prefs;
  }

  /** 开发期 L1 备份密钥（生产：服务端 KMS 托管 backup_dek_L1） */
  private async devL1Key(openid: string): Promise<Uint8Array> {
    const p = await this.getPrefs();
    const k = 'l1_key_' + encodeURIComponent(openid);
    let b64 = await p.get(k, '') as string;
    if (b64.length === 0) {
      const key = await randomBytes(32);
      b64 = base64Encode(key);
      await p.put(k, b64);
      await p.flush();
    }
    return base64Decode(b64);
  }

  async getMeta(openid: string): Promise<BackupMeta | null> {
    return this.transport.meta(openid);
  }

  /** 上传备份。overwrite=false 时若云端已有备份会抛 BACKUP_EXISTS。返回本次 tier。 */
  async upload(openid: string, overwrite: boolean): Promise<string> {
    const items = await this.store.loadItems();
    const payload = buildPayload(items, this.vaultId, this.deviceId, Date.now());
    let container: BackupContainer;
    const l2State = await this.l2.loadState();
    if (l2State !== null) {
      const dek = this.l2.getDek();
      if (dek === null) throw new Error('L2_LOCKED');
      container = await sealL2(payload, l2State, dek);
    } else {
      const key = await this.devL1Key(openid);
      container = await sealL1(payload, key);
    }
    await this.transport.put(openid, container, overwrite);
    return container.tier;
  }

  /** 新设备：用云端容器 l2 块 + 口令解锁并采纳 L2 状态。 */
  async unlockL2FromCloud(openid: string, passphrase: string): Promise<boolean> {
    const container = await this.transport.get(openid);
    if (container === null || container.tier !== 'L2' || container.l2 === undefined) {
      throw new Error('NO_L2_BACKUP');
    }
    const ok = await this.l2.unlockFromBlock(container.l2, passphrase, container.vault_id);
    if (ok) {
      await this.l2.adoptBlock(container.l2);
      await this.store.setVaultId(container.vault_id);
      this.vaultId = container.vault_id;
    }
    return ok;
  }

  /** 新设备：用云端容器 l2 块 + 恢复码解锁并采纳 L2 状态。 */
  async unlockL2FromCloudWithRecovery(openid: string, code: string): Promise<boolean> {
    const container = await this.transport.get(openid);
    if (container === null || container.tier !== 'L2' || container.l2 === undefined) {
      throw new Error('NO_L2_BACKUP');
    }
    const ok = await this.l2.unlockFromBlockWithRecovery(container.l2, code, container.vault_id);
    if (ok) {
      await this.l2.adoptBlock(container.l2);
      await this.store.setVaultId(container.vault_id);
      this.vaultId = container.vault_id;
    }
    return ok;
  }

  /** 从云端恢复（覆盖本机）。返回条目数。 */
  async restore(openid: string): Promise<number> {
    const container = await this.transport.get(openid);
    if (container === null) throw new Error('NO_BACKUP');
    let payload: BackupPayload;
    if (container.tier === 'L2') {
      const dek = this.l2.getDek();
      if (dek === null) throw new Error('L2_LOCKED');
      payload = await openL2(container, dek);
    } else {
      const key = await this.devL1Key(openid);
      payload = await openL1(container, key);
    }
    // 采纳备份的 vault_id（AAD 绑定），之后本地状态与云端以同一 vault_id 运算
    await this.store.setVaultId(payload.vault_id);
    this.vaultId = payload.vault_id;
    this.l2.setVaultId(payload.vault_id);
    const items: TotpItem[] = payloadToItems(payload);
    await this.store.saveItems(items);
    return items.length;
  }

  async deleteCloud(openid: string): Promise<void> {
    await this.transport.remove(openid);
  }
}

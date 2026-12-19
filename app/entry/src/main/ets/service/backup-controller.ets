// BackupController —— 系统云空间（华为云空间）备份容器：L2 容器生成 / 用容器解锁 / 从容器恢复
// 说明：自建后端（上传/下载/删除/证明）相关代码已按 D48 移除；云备份由系统 BackupExtensionAbility + 云空间完成。
import { BackupContainer, BackupPayload } from '../core/backup';
import { TotpItem } from '../model/types';
import { VaultStore } from './vault-store';
import { L2Service } from './l2-service';
import { buildPayload, sealL2, openL2, payloadToItems } from './backup-service';

export class BackupController {
  private store: VaultStore;
  private l2: L2Service;
  private vaultId: string;
  private deviceId: string;

  constructor(store: VaultStore, l2: L2Service, vaultId: string, deviceId: string) {
    this.store = store;
    this.l2 = l2;
    this.vaultId = vaultId;
    this.deviceId = deviceId;
  }

  /** 生成用于系统云空间备份的 L2 容器（L2 需启用且本会话已解锁）。 */
  async buildCloudSpaceContainer(): Promise<BackupContainer> {
    const items = await this.store.loadItems();
    const payload = buildPayload(items, this.vaultId, this.deviceId, Date.now());
    const l2State = await this.l2.loadState();
    if (l2State === null) throw new Error('L2_NOT_ENABLED');
    const dek = this.l2.getDek();
    if (dek === null) throw new Error('L2_LOCKED');
    return await sealL2(payload, l2State, dek);
  }

  /** 用容器内的 vault_id 解锁 L2（系统云备份文件恢复路径）。 */
  async unlockL2FromContainer(container: BackupContainer, passphrase: string): Promise<boolean> {
    if (container.tier !== 'L2' || container.l2 === undefined) throw new Error('NO_L2_BACKUP');
    const ok = await this.l2.unlockFromBlock(container.l2, passphrase, container.vault_id);
    if (ok) {
      await this.l2.adoptBlock(container.l2);
      await this.store.setVaultId(container.vault_id);
      this.vaultId = container.vault_id;
    }
    return ok;
  }

  /** 从已解密的容器恢复（覆盖本机），返回条目数。 */
  async restoreFromContainer(container: BackupContainer): Promise<number> {
    if (container.tier !== 'L2') throw new Error('TIER_MISMATCH');
    const dek = this.l2.getDek();
    if (dek === null) throw new Error('L2_LOCKED');
    const payload: BackupPayload = await openL2(container, dek);
    await this.store.setVaultId(payload.vault_id);
    this.vaultId = payload.vault_id;
    this.l2.setVaultId(payload.vault_id);
    const items: TotpItem[] = payloadToItems(payload);
    await this.store.saveItems(items);
    return items.length;
  }
}

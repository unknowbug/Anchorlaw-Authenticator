// CloudTransport —— 云端备份存取抽象；StubCloudTransport 为开发期本地模拟（非生产）
import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { BackupContainer, validateContainer } from '../core/backup';

export interface BackupMeta {
  exists: boolean;
  version: number;
  tier: 'L1' | 'L2';
  updatedAt: number;
  itemCount: number;
}

export interface CloudTransport {
  meta(openid: string): Promise<BackupMeta | null>;
  put(openid: string, container: BackupContainer, overwrite: boolean): Promise<void>;
  get(openid: string): Promise<BackupContainer | null>;
  remove(openid: string): Promise<void>;
}

interface CloudEntity {
  version: number;
  container: BackupContainer;
}

export class StubCloudTransport implements CloudTransport {
  private ctx: common.Context;
  private prefs: preferences.Preferences | null = null;

  constructor(ctx: common.Context) {
    this.ctx = ctx;
  }

  private async getPrefs(): Promise<preferences.Preferences> {
    if (this.prefs === null) this.prefs = await preferences.getPreferences(this.ctx, 'aa_cloud_stub');
    return this.prefs;
  }

  private key(openid: string): string {
    return 'entity_' + encodeURIComponent(openid);
  }

  private async read(openid: string): Promise<CloudEntity | null> {
    try {
      const p = await this.getPrefs();
      const raw = await p.get(this.key(openid), '') as string;
      if (raw.length === 0) return null;
      return JSON.parse(raw) as CloudEntity;
    } catch (e) {
      return null;
    }
  }

  async meta(openid: string): Promise<BackupMeta | null> {
    const e = await this.read(openid);
    if (e === null) return null;
    return {
      exists: true, version: e.version, tier: e.container.tier,
      updatedAt: e.container.meta.updated_at, itemCount: e.container.meta.item_count,
    };
  }

  async put(openid: string, container: BackupContainer, overwrite: boolean): Promise<void> {
    validateContainer(container);
    const cur = await this.read(openid);
    if (cur !== null && !overwrite) throw new Error('BACKUP_EXISTS');
    const next: CloudEntity = { version: cur === null ? 1 : cur.version + 1, container: container };
    const p = await this.getPrefs();
    await p.put(this.key(openid), JSON.stringify(next));
    await p.flush();
  }

  async get(openid: string): Promise<BackupContainer | null> {
    const e = await this.read(openid);
    return e === null ? null : e.container;
  }

  async remove(openid: string): Promise<void> {
    const p = await this.getPrefs();
    await p.delete(this.key(openid));
    await p.flush();
  }
}

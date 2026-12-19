// VaultStore —— 本地数据层：条目 JSON 经 KeyManager（local_dek + AES-256-GCM）加密后存 Preferences
import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { TotpItem, AppSettings, defaultSettings } from '../model/types';
import { KeyManager } from './key-manager';
import { util } from '@kit.ArkTS';

const PREF_NAME = 'aa_vault';
const KEY_ITEMS_BOX = 'items_box_v1';
const KEY_SETTINGS = 'settings_v1';
const KEY_VAULT_ID = 'vault_id';
const KEY_DEVICE_ID = 'device_id';
const AAD_ITEMS = 'anchorlaw-auth|vault|2|items';
const AAD_SETTINGS = 'anchorlaw-auth|vault|2|settings';

export class VaultStore {
  private ctx: common.Context;
  private prefs: preferences.Preferences | null = null;
  private keys: KeyManager;

  constructor(ctx: common.Context, keys: KeyManager) {
    this.ctx = ctx;
    this.keys = keys;
  }

  private async getPrefs(): Promise<preferences.Preferences> {
    if (this.prefs === null) {
      this.prefs = await preferences.getPreferences(this.ctx, PREF_NAME);
    }
    return this.prefs;
  }

  async loadItems(): Promise<TotpItem[]> {
    const p = await this.getPrefs();
    const box = await p.get(KEY_ITEMS_BOX, '') as string;
    if (box.length === 0) return [];
    const json = await this.keys.open(box, AAD_ITEMS);
    const arr = JSON.parse(json) as TotpItem[];
    if (!Array.isArray(arr)) throw new Error('VAULT_DATA_INVALID');
    return arr;
  }

  async saveItems(items: TotpItem[]): Promise<void> {
    const p = await this.getPrefs();
    const box = await this.keys.seal(JSON.stringify(items), AAD_ITEMS);
    await p.put(KEY_ITEMS_BOX, box);
    await p.flush();
  }

  async loadSettings(): Promise<AppSettings> {
    const p = await this.getPrefs();
    const box = await p.get(KEY_SETTINGS, '') as string;
    if (box.length === 0) return defaultSettings();
    const s = JSON.parse(await this.keys.open(box, AAD_SETTINGS)) as AppSettings;
    const d = defaultSettings();
    return {
      graceSeconds: typeof s.graceSeconds === 'number' ? s.graceSeconds : d.graceSeconds,
      l2Enabled: s.l2Enabled === true,
      lastAccountOpenid: typeof s.lastAccountOpenid === 'string' ? s.lastAccountOpenid : '',
      lastBackupAt: typeof s.lastBackupAt === 'number' ? s.lastBackupAt : 0,
      autoSort: s.autoSort !== false,
      cloudCheckDone: s.cloudCheckDone === true,
    };
  }

  async saveSettings(s: AppSettings): Promise<void> {
    const p = await this.getPrefs();
    const box = await this.keys.seal(JSON.stringify(s), AAD_SETTINGS);
    await p.put(KEY_SETTINGS, box);
    await p.flush();
  }

  async getOrCreateVaultId(): Promise<string> {
    const p = await this.getPrefs();
    let v = await p.get(KEY_VAULT_ID, '') as string;
    if (v.length === 0) {
      v = util.generateRandomUUID(false);
      await p.put(KEY_VAULT_ID, v);
      await p.flush();
    }
    return v;
  }

  async setVaultId(v: string): Promise<void> {
    const p = await this.getPrefs();
    await p.put(KEY_VAULT_ID, v);
    await p.flush();
  }

  async getOrCreateDeviceId(): Promise<string> {
    const p = await this.getPrefs();
    let v = await p.get(KEY_DEVICE_ID, '') as string;
    if (v.length === 0) {
      v = util.generateRandomUUID(false);
      await p.put(KEY_DEVICE_ID, v);
      await p.flush();
    }
    return v;
  }

  async appendAudit(entryJson: string): Promise<void> {
    try {
      const ap = await preferences.getPreferences(this.ctx, 'aa_audit');
      const box = await ap.get('audit_log', '') as string;
      let arr: string[] = [];
      if (box.length > 0) {
        try { arr = JSON.parse(await this.keys.openAudit(box)) as string[]; } catch (e) { arr = []; }
      }
      arr.push(entryJson);
      await ap.put('audit_log', await this.keys.sealAudit(JSON.stringify(arr)));
      await ap.flush();
    } catch (e) {
      // 留痕失败不阻塞主流程
    }
  }

  async loadAudit(): Promise<string[]> {
    try {
      const ap = await preferences.getPreferences(this.ctx, 'aa_audit');
      const box = await ap.get('audit_log', '') as string;
      if (box.length === 0) return [];
      return JSON.parse(await this.keys.openAudit(box)) as string[];
    } catch (e) {
      return [];
    }
  }

  async getOrCreateDevOpenid(): Promise<string> {
    const p = await preferences.getPreferences(this.ctx, 'aa_account');
    let v = await p.get('openid', '') as string;
    if (v.length === 0) {
      v = 'dev-' + util.generateRandomUUID(false);
      await p.put('openid', v);
      await p.flush();
    }
    return v;
  }


  async getApiBase(): Promise<string> {
    try {
      const p = await preferences.getPreferences(this.ctx, 'aa_config');
      return await p.get('api_base', '') as string;
    } catch (e) {
      return '';
    }
  }

  async clearLocal(): Promise<void> {
    const p = await this.getPrefs();
    await p.clear();
    await p.flush();
    await this.keys.clearAll();
  }
}

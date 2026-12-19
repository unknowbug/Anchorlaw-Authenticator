// VaultStore —— 本地数据层（初版：Preferences 持久化；后续迭代接入加密与 RelationalStore）
import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { TotpItem, AppSettings, defaultSettings } from '../model/types';

const PREF_NAME = 'aa_vault';
const KEY_ITEMS = 'items_v1';
const KEY_SETTINGS = 'settings_v1';

export class VaultStore {
  private ctx: common.Context;
  private prefs: preferences.Preferences | null = null;

  constructor(ctx: common.Context) {
    this.ctx = ctx;
  }

  private async getPrefs(): Promise<preferences.Preferences> {
    if (this.prefs === null) {
      this.prefs = await preferences.getPreferences(this.ctx, PREF_NAME);
    }
    return this.prefs;
  }

  async loadItems(): Promise<TotpItem[]> {
    try {
      const p = await this.getPrefs();
      const raw = await p.get(KEY_ITEMS, '[]') as string;
      const arr = JSON.parse(raw) as TotpItem[];
      return Array.isArray(arr) ? arr : [];
    } catch {
      return [];
    }
  }

  async saveItems(items: TotpItem[]): Promise<void> {
    const p = await this.getPrefs();
    await p.put(KEY_ITEMS, JSON.stringify(items));
    await p.flush();
  }

  async loadSettings(): Promise<AppSettings> {
    try {
      const p = await this.getPrefs();
      const raw = await p.get(KEY_SETTINGS, '') as string;
      if (!raw) return defaultSettings();
      const s = JSON.parse(raw) as AppSettings;
      const d = defaultSettings();
      return {
        graceSeconds: typeof s.graceSeconds === 'number' ? s.graceSeconds : d.graceSeconds,
        l2Enabled: s.l2Enabled === true,
        lastAccountOpenid: typeof s.lastAccountOpenid === 'string' ? s.lastAccountOpenid : '',
        lastBackupAt: typeof s.lastBackupAt === 'number' ? s.lastBackupAt : 0,
        autoSort: s.autoSort !== false,
      };
    } catch {
      return defaultSettings();
    }
  }

  async saveSettings(s: AppSettings): Promise<void> {
    const p = await this.getPrefs();
    await p.put(KEY_SETTINGS, JSON.stringify(s));
    await p.flush();
  }
}

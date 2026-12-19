// HttpCloudTransport —— 按 backup-protocol-v0.2 §5 的云端备份 HTTP 适配层（未接真实后端时默认走 Stub）
// 配置：偏好 aa_config / api_base（如 https://api.example.com）+ session_token（由 Account Kit 登录换得）
import { http } from '@kit.NetworkKit';
import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { util } from '@kit.ArkTS';
import { BackupContainer } from '../core/backup';
import { BackupMeta, CloudTransport } from './cloud-transport';

interface ApiErrorBody {
  code?: string;
  message?: string;
  retryable?: boolean;
}

interface MetaResp {
  exists: boolean;
  version: number;
  tier: 'L1' | 'L2';
  updated_at: number;
  item_count: number;
  format: number;
  size: number;
}

export class HttpCloudTransport implements CloudTransport {
  private base: string;
  private token: string = '';
  private version: number = 0;
  private httpReq: http.HttpRequest | null = null;

  constructor(base: string) {
    this.base = base.endsWith('/') ? base.substring(0, base.length - 1) : base;
  }

  async loadSession(ctx: common.Context): Promise<void> {
    const p = await preferences.getPreferences(ctx, 'aa_config');
    this.token = await p.get('session_token', '') as string;
  }

  setVersion(v: number): void {
    this.version = v;
  }

  private async call(method: http.RequestMethod, path: string, body: string, extra: Record<string, string>): Promise<string> {
    const req = http.createHttp();
    try {
      const headers: Record<string, string> = {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
        'Authorization': 'Bearer ' + this.token,
      };
      if (extra['If-Match'] !== undefined) headers['If-Match'] = extra['If-Match'];
      if (extra['If-None-Match'] !== undefined) headers['If-None-Match'] = extra['If-None-Match'];
      if (extra['Idempotency-Key'] !== undefined) headers['Idempotency-Key'] = extra['Idempotency-Key'];
      const options: http.HttpRequestOptions = {
        method: method,
        header: headers,
        extraData: body.length > 0 ? body : undefined,
        expectDataType: http.HttpDataType.STRING,
        connectTimeout: 8000,
        readTimeout: 20000,
      };
      const resp = await req.request(this.base + path, options);
      const text = resp.result as string;
      if (resp.responseCode >= 200 && resp.responseCode < 300) {
        return text;
      }
      let code = 'HTTP_' + resp.responseCode.toString();
      try {
        const e = JSON.parse(text) as ApiErrorBody;
        if (e.code !== undefined && e.code.length > 0) code = e.code;
      } catch (x) {
        // keep HTTP_xxx code
      }
      throw new Error(code);
    } finally {
      req.destroy();
    }
  }

  async meta(openid: string): Promise<BackupMeta | null> {
    const text = await this.call(http.RequestMethod.GET, '/v1/backup/meta', '', {});
    const m = JSON.parse(text) as MetaResp;
    if (!m.exists) return null;
    this.version = m.version;
    return {
      exists: true, version: m.version, tier: m.tier,
      updatedAt: m.updated_at, itemCount: m.item_count,
    };
  }

  async put(openid: string, container: BackupContainer, overwrite: boolean): Promise<void> {
    const body = JSON.stringify(container);
    const extra: Record<string, string> = {};
    if (overwrite) {
      extra['If-Match'] = this.version.toString();
    } else {
      extra['If-None-Match'] = '*';
    }
    extra['Idempotency-Key'] = util.generateRandomUUID(false);
    await this.call(http.RequestMethod.PUT, '/v1/backup', body, extra);
    this.version = this.version + 1;
  }

  async get(openid: string): Promise<BackupContainer | null> {
    try {
      const text = await this.call(http.RequestMethod.GET, '/v1/backup', '', {});
      return JSON.parse(text) as BackupContainer;
    } catch (e) {
      if ((e as Error).message === 'NO_BACKUP') return null;
      throw e as Error;
    }
  }

  async remove(openid: string): Promise<void> {
    const extra: Record<string, string> = {};
    extra['Idempotency-Key'] = util.generateRandomUUID(false);
    await this.call(http.RequestMethod.DELETE, '/v1/backup', '', extra);
    this.version = 0;
  }
}

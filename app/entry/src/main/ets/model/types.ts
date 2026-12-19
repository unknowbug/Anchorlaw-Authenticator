export type OtpAlgorithm = 'SHA1' | 'SHA256' | 'SHA512';

export interface TotpItem {
  id: string;
  issuer: string;
  account: string;
  secret: string;
  algorithm: OtpAlgorithm;
  digits: 6 | 8;
  period: number;
  sortOrder: number;
  createdAt: number;
  updatedAt: number;
}

export interface AppSettings {
  graceSeconds: number;   // 0/15/30/60
  l2Enabled: boolean;
  lastAccountOpenid: string;
  lastBackupAt: number;
  autoSort: boolean;
  cloudCheckDone: boolean;   // 云端一致性检查是否已在本设备做过（仅登录/首次绑定时检查一次）
}

export function defaultSettings(): AppSettings {
  return { graceSeconds: 0, l2Enabled: false, lastAccountOpenid: '', lastBackupAt: 0, autoSort: true, cloudCheckDone: false };
}

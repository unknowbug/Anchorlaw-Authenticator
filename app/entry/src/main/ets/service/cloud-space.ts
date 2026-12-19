// 系统云空间备份文件读写（files/cloudbackup/backup.json；由 BackupExtensionAbility + backup_config 纳入云备份）
import { fileIo as fs } from '@kit.CoreFileKit';
import { common } from '@kit.AbilityKit';

export function cloudSpaceDir(ctx: common.Context): string {
  return ctx.filesDir + '/cloudbackup';
}

export function cloudSpaceFile(ctx: common.Context): string {
  return cloudSpaceDir(ctx) + '/backup.json';
}

export function writeCloudSpaceBackup(ctx: common.Context, containerJson: string): void {
  const dir = cloudSpaceDir(ctx);
  let exists = false;
  try {
    exists = fs.accessSync(dir);
  } catch (e) {
    exists = false;
  }
  if (!exists) {
    try { fs.mkdirSync(dir, true); } catch (e2) { /* 已存在或创建失败，后面 open 会报错 */ }
  }
  const f = fs.openSync(cloudSpaceFile(ctx), fs.OpenMode.CREATE | fs.OpenMode.READ_WRITE | fs.OpenMode.TRUNC);
  try {
    fs.writeSync(f.fd, containerJson);
  } finally {
    fs.closeSync(f);
  }
}

export function hasCloudSpaceBackup(ctx: common.Context): boolean {
  try {
    return fs.accessSync(cloudSpaceFile(ctx));
  } catch (e) {
    return false;
  }
}

export function readCloudSpaceBackup(ctx: common.Context): string {
  try {
    return fs.readTextSync(cloudSpaceFile(ctx));
  } catch (e) {
    return '';
  }
}

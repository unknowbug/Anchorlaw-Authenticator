// 系统云空间（华为云空间）云备份扩展：备份范围由 backup_config.json 指定（files/cloudbackup）
import { BackupExtensionAbility, BundleVersion } from '@kit.CoreFileKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

export default class EntryBackupAbility extends BackupExtensionAbility {
  onBackup(): void {
    hilog.info(0x0000, 'AABackup', 'onBackup called');
  }

  onRestore(bundleVersion: BundleVersion): void {
    hilog.info(0x0000, 'AABackup', 'onRestore called code=%{public}d', bundleVersion.code);
  }
}

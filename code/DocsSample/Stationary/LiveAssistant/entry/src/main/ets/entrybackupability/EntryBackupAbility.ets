'use static'
import { hilog } from '@kit.PerformanceAnalysisKit';
import { BackupExtensionAbility, BundleVersion } from '@kit.CoreFileKit';

const DOMAIN: int = 0x0000;

export default class EntryBackupAbility extends BackupExtensionAbility {
  onBackup(): void {
    hilog.info(DOMAIN, 'testTag', 'onBackup ok');
  }

  onRestore(bundleVersion: BundleVersion): void {
    hilog.info(DOMAIN, 'testTag', 'onRestore ok %{public}s', JSON.stringify(bundleVersion));
  }
}

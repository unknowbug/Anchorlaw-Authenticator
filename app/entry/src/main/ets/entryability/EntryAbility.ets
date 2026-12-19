import { AbilityConstant, UIAbility, Want } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { window } from '@kit.ArkUI';

export default class EntryAbility extends UIAbility {
  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    hilog.info(0x0000, 'AAValid', 'EntryAbility onCreate');
  }

  onForeground(): void {
    AppStorage.setOrCreate('aa.fgSignal', Date.now());
  }

  onBackground(): void {
    AppStorage.setOrCreate('aa.lockSignal', Date.now());
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    windowStage.loadContent('pages/Index', (err) => {
      if (err.code) {
        hilog.error(0x0000, 'AAValid', 'loadContent failed: %{public}s', JSON.stringify(err));
        return;
      }
      hilog.info(0x0000, 'AAValid', 'loadContent ok');
    });
  }
}

import { AbilityConstant, UIAbility, Want, errorManager } from '@kit.AbilityKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { window } from '@kit.ArkUI';

export default class EntryAbility extends UIAbility {
  private writeCrash(msg: string): void {
    try {
      const path = this.context.filesDir + '/crash.log';
      const f = fs.openSync(path, fs.OpenMode.CREATE | fs.OpenMode.READ_WRITE | fs.OpenMode.APPEND);
      fs.writeSync(f.fd, new Date().toISOString() + ' ' + msg + '\n');
      fs.closeSync(f);
    } catch (e) {
      // 写崩溃日志失败不能再次抛出
    }
  }

  onUnhandledException(errMsg: string): void {
    this.writeCrash(errMsg);
  }

  onException(errObj: Error): void {
    this.writeCrash(errObj.message + '\n' + (errObj.stack ?? ''));
  }

  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    hilog.info(0x0000, 'AAValid', 'EntryAbility onCreate');
    try {
      const observer: errorManager.ErrorObserver = {
        onUnhandledException: (errMsg: string): void => { this.writeCrash(errMsg); },
        onException: (errObj: Error): void => { this.writeCrash(errObj.message + '\n' + (errObj.stack ?? '')); },
      };
      errorManager.on('error', observer);
    } catch (e) {
      // ignore
    }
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

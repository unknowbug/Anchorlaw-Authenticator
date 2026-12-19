// SystemSecurity —— 窗口隐私模式、防窥保护 dlpAntiPeep、超级隐私模式
import { window } from '@kit.ArkUI';
import { common } from '@kit.AbilityKit';
import { dlpAntiPeep, superPrivacyMode } from '@kit.DeviceSecurityKit';

export class SystemSecurity {
  private static win: window.Window | null = null;

  /** 开启/关闭窗口隐私模式（防截屏/录屏）。返回是否成功。 */
  static async setPrivacyMode(ctx: common.UIAbilityContext, on: boolean): Promise<boolean> {
    try {
      if (SystemSecurity.win === null) {
        SystemSecurity.win = await window.getLastWindow(ctx);
      }
      await SystemSecurity.win.setWindowPrivacyMode(on);
      return true;
    } catch (e) {
      return false;
    }
  }
}

export class AntiPeepMonitor {
  private active: boolean = false;
  private handler: ((status: dlpAntiPeep.DlpAntiPeepStatus) => void) | null = null;

  /** 启动防窥监听：先取初始状态再订阅。返回设备/系统开关是否可用。 */
  async start(onChange: (hidden: boolean) => void): Promise<boolean> {
    try {
      const on = await dlpAntiPeep.isDlpAntiPeepSwitchOn();
      if (!on) return false;
      const cb = (status: dlpAntiPeep.DlpAntiPeepStatus): void => {
        onChange(status === dlpAntiPeep.DlpAntiPeepStatus.HIDE);
      };
      this.handler = cb;
      try {
        const initial = dlpAntiPeep.getDlpAntiPeepInfo();
        onChange(initial === dlpAntiPeep.DlpAntiPeepStatus.HIDE);
      } catch (e) {
        // ignore initial failure
      }
      dlpAntiPeep.on('dlpAntiPeep', cb);
      this.active = true;
      return true;
    } catch (e) {
      return false;
    }
  }

  stop(): void {
    if (this.handler !== null) {
      try {
        dlpAntiPeep.off('dlpAntiPeep', this.handler);
      } catch (e) {
        // ignore
      }
      this.handler = null;
    }
    this.active = false;
  }
}

export class SuperPrivacyMonitor {
  private handler: ((mode: superPrivacyMode.SuperPrivacyMode) => void) | null = null;

  async isOn(): Promise<boolean> {
    try {
      const mode = await superPrivacyMode.getSuperPrivacyMode();
      return mode !== superPrivacyMode.SuperPrivacyMode.OFF;
    } catch (e) {
      return false;
    }
  }

  async start(onChange: (on: boolean) => void): Promise<void> {
    try {
      const cb = (mode: superPrivacyMode.SuperPrivacyMode): void => {
        onChange(mode !== superPrivacyMode.SuperPrivacyMode.OFF);
      };
      this.handler = cb;
      const initial = await superPrivacyMode.getSuperPrivacyMode();
      onChange(initial !== superPrivacyMode.SuperPrivacyMode.OFF);
      superPrivacyMode.on('superPrivacyModeChange', cb);
    } catch (e) {
      // device may not support
    }
  }

  stop(): void {
    if (this.handler !== null) {
      try {
        superPrivacyMode.off('superPrivacyModeChange', this.handler);
      } catch (e) {
        // ignore
      }
      this.handler = null;
    }
  }
}

import { common } from '@kit.AbilityKit';
import { userAuth } from '@kit.UserAuthenticationKit';
import { pasteboard } from '@kit.BasicServicesKit';
import { promptAction } from '@kit.ArkUI';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { scanBarcode, scanCore, detectBarcode } from '@kit.ScanKit';
import { photoAccessHelper } from '@kit.MediaLibraryKit';
import { util } from '@kit.ArkTS';
import { VaultStore } from '../service/vault-store';
import { KeyManager } from '../service/key-manager';
import { TotpItem, AppSettings, defaultSettings, OtpAlgorithm } from '../model/types';
import { generateTotp, remainingSeconds, decodeBase32, encodeBase32 } from '../core/totp';
import { hmacFn, randomBytes } from '../core/crypto-harmony';
import { L2Service } from '../service/l2-service';
import { MigrationItem, buildMigrationUris, buildMigrationUrisWithStats, parseMigrationUri, parseOtpAuthUri, formatOtpAuthUri, OtpAuthParam } from '../core/migration';
import { SystemSecurity, AntiPeepMonitor, SuperPrivacyMonitor } from '../service/system-security';
import { writeCloudSpaceBackup, hasCloudSpaceBackup, readCloudSpaceBackup } from '../service/cloud-space';
import { BackupContainer, validateContainer } from '../core/backup';
import { BackupController } from '../service/backup-controller';
import { t, initI18n, setTranslations } from '../core/i18n';
import { EN_DICT } from '../core/i18n-dict';


interface CodeView {
  id: string;
  code: string;
  remaining: number;
}

interface Recent {
  id: string;
  issuer: string;
  account: string;
}

@Component
struct CountdownRing {
  @Prop @Watch('onPropChange') remaining: number = 0;
  @Prop total: number = 30;
  @Prop diameter: number = 26;
  private settings: RenderingContextSettings = new RenderingContextSettings(true);
  private ctx: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.settings);

  onPropChange(): void {
    this.draw();
  }

  private draw(): void {
    const c = this.ctx;
    const w = this.diameter;
    const cx = w / 2;
    const cy = w / 2;
    const sw = this.diameter >= 100 ? 6 : 2.5;
    const r = cx - sw;
    const warn = this.remaining <= 5 && this.remaining > 0;
    const color = warn ? '#ED6F21' : '#0A59F7';
    c.clearRect(0, 0, w, w);
    c.lineWidth = sw;
    c.strokeStyle = '#DCE7FB';
    c.beginPath();
    c.arc(cx, cy, r, 0, Math.PI * 2);
    c.stroke();
    const total = this.total > 0 ? this.total : 30;
    let frac = this.remaining / total;
    if (frac < 0) frac = 0;
    if (frac > 1) frac = 1;
    const elapsed = 1 - frac;
    const start = -Math.PI / 2 + elapsed * Math.PI * 2;
    const end = -Math.PI / 2 + Math.PI * 2;
    c.strokeStyle = color;
    c.lineCap = 'round';
    c.beginPath();
    c.arc(cx, cy, r, start, end);
    c.stroke();
  }

  build() {
    Stack() {
      Canvas(this.ctx).width(this.diameter).height(this.diameter)
        .onReady(() => { this.draw(); })
      Column() {
        Text(this.remaining.toString())
          .fontSize(this.diameter >= 100 ? 40 : 10)
          .fontWeight(this.diameter >= 100 ? FontWeight.Bold : FontWeight.Normal)
          .fontColor((this.remaining <= 5 && this.remaining > 0) ? '#ED6F21' : '#0A59F7')
        if (this.diameter >= 100) {
          Text(t('秒')).fontSize(12).fontColor('#5E6670')
        }
      }.justifyContent(FlexAlign.Center)
    }.width(this.diameter).height(this.diameter)
  }
}

@Entry
@Component
struct Index {
  @State locked: boolean = true;
  @State page: string = 'vault';
  @State items: TotpItem[] = [];
  @State codes: CodeView[] = [];
  @State showCodes: boolean = false;
  @State settings: AppSettings = defaultSettings();
  @State gateBusy: boolean = false;
  @State gateError: string = '';
  @State now: number = Date.now();
  @State selectedId: string = '';
  @State fIssuer: string = '';
  @State fAccount: string = '';
  @State fSecret: string = '';
  @State formError: string = '';
  @State l2Enabled: boolean = false;
  @State l2Pass: string = '';
  @State l2Pass2: string = '';
  @State l2Error: string = '';
  @State l2Recovery: string = '';
  @State l2Unlocked: boolean = false;
  @State l2Busy: boolean = false;
  @State transferUris: string[] = [];
  @State transferIdx: number = 0;
  @State transferSkipped: number = 0;
  @State cloudSpaceHas: boolean = false;
  @State cloudSpacePending: boolean = false;
  @State antiPeepHidden: boolean = false;
  @State superPrivacyOn: boolean = false;
  @State searchOpen: boolean = false;
  @State query: string = '';
  @State sortMode: boolean = false;
  @State sortDraft: TotpItem[] = [];
  @StorageLink('aa.lockSignal') @Watch('onLockSignal') lockSignal: number = 0;
  @StorageLink('aa.fgSignal') @Watch('onFgSignal') fgSignal: number = 0;
  @State l2NewPass: string = '';
  @State l2RecoveryInput: string = '';
  @State l2Ack: boolean = false;
  @State l2Editing: boolean = false;
  @State l2CloseAsk: boolean = false;
  @State antiPeepEnabled: boolean = false;
  @State plusMenuOpen: boolean = false;
  @State dlgOpen: boolean = false;
  @State dlgTitle: string = '';
  @State dlgMessage: string = '';
  @State dlgConfirm: string = '';
  @State dlgAction: string = '';
  @State dlgDanger: boolean = false;
  @State fAlgorithm: OtpAlgorithm = 'SHA1';
  @State fDigits: number = 6;
  @State fPeriod: string = '30';
  @State singleUri: string = '';
  private store: VaultStore | null = null;
  private keys: KeyManager | null = null;
  private l2: L2Service | null = null;
  private vaultId: string = '';
  private deviceId: string = '';
  private cloudSpaceContainer: BackupContainer | null = null;
  private antiPeep: AntiPeepMonitor = new AntiPeepMonitor();
  private superPriv: SuperPrivacyMonitor = new SuperPrivacyMonitor();
  private backup: BackupController | null = null;
  private graceTimer: number = -1;
  private pendingLockAt: number = 0;
  private batchSeen: Map<number, number[]> = new Map();
  private lastBackPressed: number = 0;
  private pendingMigration: MigrationItem[] = [];
  private pendingBatchId: number = 0;
  private pendingBatchIndex: number = 0;
  private timer: number = -1;

  aboutToAppear(): void {
    initI18n();
    setTranslations(EN_DICT);
    const ctx = getContext(this) as common.UIAbilityContext;
    this.keys = new KeyManager(ctx);
    this.store = new VaultStore(ctx, this.keys);
    this.boot();
    setTimeout(() => { if (this.locked) this.startAuth(); }, 300);
  }

  aboutToDisappear(): void {
    if (this.timer >= 0) {
      clearInterval(this.timer);
      this.timer = -1;
    }
  }

  private async boot(): Promise<void> {
    // 认证前不加载任何条目/设置/密钥。
  }

  private async loadVaultData(): Promise<void> {
    if (this.store === null) return;
    try {
      this.items = await this.store.loadItems();
      this.settings = await this.store.loadSettings();
    } catch (e) {
      this.items = [];
      this.settings = defaultSettings();
      this.locked = true;
      this.gateError = t('本机数据读取失败，已锁定');
      promptAction.showToast({ message: t('本机数据读取失败，已锁定') });
      return;
    }
    this.vaultId = await this.store.getOrCreateVaultId();
    this.deviceId = await this.store.getOrCreateDeviceId();
    this.cloudSpaceHas = hasCloudSpaceBackup(getContext(this) as common.UIAbilityContext);
    if (this.keys !== null) {
      this.l2 = new L2Service(getContext(this) as common.UIAbilityContext, this.keys, this.vaultId);
      try {
        const st = await this.l2.loadState();
        this.l2Enabled = st !== null;
      } catch (e) {
        this.l2Enabled = false;
        promptAction.showToast({ message: t('L2 状态读取失败') });
      }
      this.backup = new BackupController(this.store, this.l2, this.vaultId, this.deviceId);
    }
    this.startTimer();
    await this.refreshCodes();
  }

  private startTimer(): void {
    if (this.timer >= 0) return;
    this.timer = setInterval(() => {
      this.now = Date.now();
      this.refreshCodes();
    }, 1000);
  }

  private async refreshCodes(): Promise<void> {
    const t = Date.now();
    const list: CodeView[] = [];
    for (const it of this.items) {
      try {
        const code = await generateTotp({
          secret: it.secret, algorithm: it.algorithm, digits: it.digits, period: it.period,
        }, t, hmacFn);
        list.push({ id: it.id, code, remaining: remainingSeconds(it.period, t) });
      } catch (e) {
        list.push({ id: it.id, code: '------', remaining: 0 });
      }
    }
    this.codes = list;
  }

  private groupCode(code: string, digits: number): string {
    if (code.length !== digits) return code;
    if (digits === 6) return code.substring(0, 3) + ' ' + code.substring(3);
    if (digits === 8) return code.substring(0, 4) + ' ' + code.substring(4);
    return code;
  }

  private codeFor(id: string): string {
    for (const c of this.codes) {
      if (c.id === id) return c.code;
    }
    return '------';
  }

  private remainingFor(id: string): number {
    for (const c of this.codes) {
      if (c.id === id) return c.remaining;
    }
    return 0;
  }

  private visibleItems(): TotpItem[] {
    const arr = this.sortedItems();
    const q = this.query.trim().toLowerCase();
    if (q.length === 0) return arr;
    const out: TotpItem[] = [];
    for (const it of arr) {
      if (it.issuer.toLowerCase().indexOf(q) >= 0 || it.account.toLowerCase().indexOf(q) >= 0) {
        out.push(it);
      }
    }
    return out;
  }

  private enterSort(): void {
    this.sortDraft = this.sortedItems();
    this.sortMode = true;
  }

  private moveSort(idx: number, delta: number): void {
    const j = idx + delta;
    if (idx < 0 || j < 0 || idx >= this.sortDraft.length || j >= this.sortDraft.length) return;
    const arr = this.sortDraft.slice();
    const tmp = arr[idx];
    arr[idx] = arr[j];
    arr[j] = tmp;
    this.sortDraft = arr;
  }

  private async finishSort(): Promise<void> {
    const order: string[] = [];
    for (const it of this.sortDraft) order.push(it.id);
    const next: TotpItem[] = [];
    for (const it of this.items) {
      const idx = order.indexOf(it.id);
      const copy: TotpItem = {
        id: it.id, issuer: it.issuer, account: it.account, secret: it.secret,
        algorithm: it.algorithm, digits: it.digits, period: it.period,
        sortOrder: idx >= 0 ? idx : it.sortOrder, createdAt: it.createdAt, updatedAt: it.updatedAt,
      };
      next.push(copy);
    }
    this.items = next;
    if (this.store !== null) await this.store.saveItems(next);
    this.sortMode = false;
    this.sortDraft = [];
    this.plusMenuOpen = false;
  }

  private sortedItems(): TotpItem[] {
    const arr = this.items.slice();
    arr.sort((a, b) => {
      if (a.sortOrder !== b.sortOrder) return a.sortOrder - b.sortOrder;
      const ai = a.issuer.toLowerCase();
      const bi = b.issuer.toLowerCase();
      if (ai !== bi) return ai < bi ? -1 : 1;
      const aa = a.account.toLowerCase();
      const ba = b.account.toLowerCase();
      return aa < ba ? -1 : (aa > ba ? 1 : 0);
    });
    return arr;
  }

  private selectedItem(): TotpItem | null {
    for (const it of this.items) {
      if (it.id === this.selectedId) return it;
    }
    return null;
  }

  private available(t: userAuth.UserAuthType, l: userAuth.AuthTrustLevel): boolean {
    try {
      userAuth.getAvailableStatus(t, l);
      return true;
    } catch (e) {
      hilog.warn(0x0000, 'AAAuth', 'unavailable type=%{public}d level=%{public}d err=%{public}s', t, l, (e as Error).message);
      return false;
    }
  }

  private chooseAuthTypes(): userAuth.UserAuthType[] {
    const types: userAuth.UserAuthType[] = [];
    try {
      const face = userAuth.getEnrolledState(userAuth.UserAuthType.FACE);
      if (face.credentialCount > 0 && this.available(userAuth.UserAuthType.FACE, userAuth.AuthTrustLevel.ATL4)) {
        types.push(userAuth.UserAuthType.FACE);
      }
    } catch (e) {
      // ignore
    }
    try {
      const fp = userAuth.getEnrolledState(userAuth.UserAuthType.FINGERPRINT);
      if (fp.credentialCount > 0) {
        types.push(userAuth.UserAuthType.FINGERPRINT);
      }
    } catch (e) {
      // ignore
    }
    types.push(userAuth.UserAuthType.PIN);
    return types;
  }

  private async startAuth(): Promise<void> {
    if (this.gateBusy) return;
    this.gateBusy = true;
    this.gateError = '';
    try {
      const types = this.chooseAuthTypes();
      let level = userAuth.AuthTrustLevel.ATL4;
      let anyOk = false;
      for (const t of types) {
        if (this.available(t, level)) {
          anyOk = true;
          break;
        }
      }
      if (!anyOk) {
        const lvls: userAuth.AuthTrustLevel[] = [
          userAuth.AuthTrustLevel.ATL3, userAuth.AuthTrustLevel.ATL2, userAuth.AuthTrustLevel.ATL1,
        ];
        for (const lv of lvls) {
          for (const t of types) {
            if (this.available(t, lv)) {
              level = lv;
              anyOk = true;
              break;
            }
          }
          if (anyOk) break;
        }
      }
      if (!anyOk) {
        this.gateBusy = false;
        this.gateError = t('当前设备没有可用的认证方式');
        hilog.warn(0x0000, 'AAAuth', 'no auth available, types=%{public}d', types.length);
        return;
      }
      const challenge = await randomBytes(32);
      const param: userAuth.AuthParam = {
        challenge: challenge,
        authType: types,
        authTrustLevel: level,
      };
      const widget: userAuth.WidgetParam = { title: t('验证身份') };
      const inst = userAuth.getUserAuthInstance(param, widget);
      const callback: userAuth.IAuthCallback = {
        onResult: (res: userAuth.UserAuthResult): void => {
          this.gateBusy = false;
          if (res.result === userAuth.UserAuthResultCode.SUCCESS) {
            this.locked = false;
            this.page = 'vault';
            this.startTimer();
            this.refreshCodes();
            this.onUnlocked();
          } else if (res.result === userAuth.UserAuthResultCode.CANCELED) {
            this.gateError = t('验证已取消，请重试');
          } else {
            this.gateError = t('验证未完成，请重试');
          }
        },
      };
      inst.on('result', callback);
      inst.start();
    } catch (e) {
      this.gateBusy = false;
      this.gateError = t('验证未完成，请重试');
    }
  }

  private async addItem(): Promise<void> {
    this.formError = '';
    const periodNum = Number(this.fPeriod);
    if (!Number.isInteger(periodNum) || periodNum < 15 || periodNum > 120) {
      this.formError = t('周期需为 15–120 之间的整数');
      return;
    }
    if (this.fDigits !== 6 && this.fDigits !== 8) {
      this.formError = t('仅支持 6 或 8 位验证码');
      return;
    }
    const secret = this.fSecret.replace(/\s/g, '').toUpperCase();
    try {
      const bytes = decodeBase32(secret);
      if (bytes.length < 1 || bytes.length > 64) {
        this.formError = t('密钥格式不正确（应为 Base32）');
        return;
      }
    } catch (e) {
      this.formError = t('密钥格式不正确（应为 Base32）');
      return;
    }
    const id = util.generateRandomUUID(false);
    const ts = Date.now();
    let maxOrder = -1;
    for (const it of this.items) {
      if (it.sortOrder > maxOrder) maxOrder = it.sortOrder;
    }
    const item: TotpItem = {
      id: id, issuer: this.fIssuer.trim(), account: this.fAccount.trim(), secret: secret,
      algorithm: this.fAlgorithm, digits: this.fDigits === 8 ? 8 : 6, period: periodNum,
      sortOrder: maxOrder + 1, createdAt: ts, updatedAt: ts,
    };
    const next = this.items.concat([item]);
    if (this.store !== null) {
      try {
        await this.store.saveItems(next);
      } catch (e) {
        hilog.error(0x0000, 'AAValid', 'saveItems failed: %{public}s', (e as Error).message);
        this.formError = t('保存失败：{0}', (e as Error).message);
        promptAction.showToast({ message: t('保存失败') });
        return;
      }
    }
    this.items = next;
    this.fIssuer = '';
    this.fAccount = '';
    this.fSecret = '';
    this.page = 'vault';
    await this.refreshCodes();
    promptAction.showToast({ message: t('已添加') });
  }

  private async deleteSelected(): Promise<void> {
    const id = this.selectedId;
    const next: TotpItem[] = [];
    for (const it of this.items) {
      if (it.id !== id) next.push(it);
    }
    this.items = next;
    if (this.store !== null) await this.store.saveItems(next);
    this.page = 'vault';
    this.selectedId = '';
    await this.refreshCodes();
  }

  private async copyCode(item: TotpItem): Promise<void> {
    const code = this.codeFor(item.id);
    if (code === '------') return;
    try {
      const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, code);
      await pasteboard.getSystemPasteboard().setData(data);
      hilog.info(0x0000, 'AAClip', 'copied len=%{public}d', code.length);
      promptAction.showToast({ message: t('已复制，30 秒后自动清空') });
      setTimeout(() => { this.clearClipboardIfSame(code); }, 30000);
    } catch (e) {
      promptAction.showToast({ message: t('复制失败') });
    }
  }

  private async clearClipboardIfSame(code: string): Promise<void> {
    try {
      const board = pasteboard.getSystemPasteboard();
      // READ_PASTEBOARD 是受限权限，普通应用无法读回内容比对；
      // 30 秒到后若无数据则跳过，否则清空（best-effort）。
      const had = board.hasDataSync();
      hilog.info(0x0000, 'AAClip', '30s timer hadData=%{public}s', had ? 'yes' : 'no');
      if (had) {
        board.clearDataSync();
        hilog.info(0x0000, 'AAClip', 'cleared');
      }
    } catch (e) {
      hilog.warn(0x0000, 'AAClip', 'clear failed %{public}s', (e as Error).message);
    }
  }

  private async scanQr(): Promise<void> {
    try {
      const ctx = getContext(this) as common.UIAbilityContext;
      const options: scanBarcode.ScanOptions = {
        scanTypes: [scanCore.ScanType.QR_CODE],
        enableMultiMode: false,
        enableAlbum: true,
      };
      const res = await scanBarcode.startScanForResult(ctx, options);
      await this.handleScanText(res.originalValue);
    } catch (e) {
      // 用户取消或扫码失败
    }
  }

  private async pickAlbumQr(): Promise<void> {
    try {
      const picker = new photoAccessHelper.PhotoViewPicker();
      const opt = new photoAccessHelper.PhotoSelectOptions();
      opt.MIMEType = photoAccessHelper.PhotoViewMIMETypes.IMAGE_TYPE;
      opt.maxSelectNumber = 1;
      const res = await picker.select(opt);
      if (res.photoUris.length === 0) return;
      const results = await detectBarcode.decode({ uri: res.photoUris[0] });
      if (results.length === 0 || results[0].originalValue.length === 0) {
        promptAction.showToast({ message: t('未识别到二维码') });
        return;
      }
      await this.handleScanText(results[0].originalValue);
    } catch (e) {
      promptAction.showToast({ message: t('相册识别失败') });
    }
  }

  private async handleScanText(text: string): Promise<void> {
    try {
      if (text.startsWith('otpauth-migration://')) {
        const dec = parseMigrationUri(text);
        const seen = this.batchSeen.get(dec.batchId);
        if (seen !== undefined && seen.indexOf(dec.batchIndex) >= 0) {
          promptAction.showToast({ message: t('该二维码已导入') });
          return;
        }
        if (dec.items.length === 0) {
          promptAction.showToast({ message: t('没有可导入的条目') });
          return;
        }
        let skipText = '';
        for (const sk of dec.skipped) {
          skipText += t('\n跳过 {0} 个（{1}）', sk.count, sk.reason);
        }
        this.pendingMigration = dec.items;
        this.pendingBatchId = dec.batchId;
        this.pendingBatchIndex = dec.batchIndex;
        this.openDialog(t('导入转移账户'),
          t('第 {0} / {1} 个二维码 · 扫描到 {2} 个条目{3}，是否导入？', dec.batchIndex + 1, dec.batchSize, dec.items.length, skipText),
          t('导入'), 'import_migration', false);
      } else if (text.startsWith('otpauth://')) {
        const p = parseOtpAuthUri(text);
        await this.addFromOtpAuth(p);
        promptAction.showToast({ message: t('已添加') });
      } else {
        promptAction.showToast({ message: t('无法识别的二维码') });
      }
    } catch (e) {
      promptAction.showToast({ message: t('无法导入：{0}', (e as Error).message) });
    }
  }

  private async addFromOtpAuth(p: OtpAuthParam): Promise<void> {
    const ts = Date.now();
    let maxOrder = -1;
    for (const it of this.items) {
      if (it.sortOrder > maxOrder) maxOrder = it.sortOrder;
    }
    const item: TotpItem = {
      id: util.generateRandomUUID(false), issuer: p.issuer, account: p.account, secret: p.secret,
      algorithm: p.algorithm, digits: p.digits, period: p.period,
      sortOrder: maxOrder + 1, createdAt: ts, updatedAt: ts,
    };
    const next = this.items.concat([item]);
    this.items = next;
    if (this.store !== null) await this.store.saveItems(next);
    await this.refreshCodes();
  }

  private async importMigration(items: MigrationItem[]): Promise<void> {
    const ts = Date.now();
    let maxOrder = -1;
    for (const it of this.items) {
      if (it.sortOrder > maxOrder) maxOrder = it.sortOrder;
    }
    let added = 0;
    let next = this.items.slice();
    for (const mi of items) {
      maxOrder++;
      const item: TotpItem = {
        id: util.generateRandomUUID(false), issuer: mi.issuer, account: mi.account,
        secret: encodeBase32(mi.secret), algorithm: mi.algorithm, digits: mi.digits,
        period: 30, sortOrder: maxOrder, createdAt: ts, updatedAt: ts,
      };
      next = next.concat([item]);
      added++;
    }
    this.items = next;
    if (this.store !== null) await this.store.saveItems(next);
    await this.refreshCodes();
    this.page = 'vault';
    promptAction.showToast({ message: t('已导入 {0} 个条目', added) });
  }

  private async onUnlocked(): Promise<void> {
    const ctx = getContext(this) as common.UIAbilityContext;
    const ok = await SystemSecurity.setPrivacyMode(ctx, true);
    if (!ok) {
      this.locked = true;
      this.gateError = t('无法开启隐私保护模式，已保持锁定');
      return;
    }
    await this.loadVaultData();
    this.antiPeepEnabled = await this.antiPeep.start((hidden: boolean) => { this.antiPeepHidden = hidden; });
    await this.superPriv.start((on: boolean) => { this.superPrivacyOn = on; });
    hilog.info(0x0000, 'AASec', 'antiPeep=%{public}s superPrivacy=%{public}s', this.antiPeepEnabled ? 'on' : 'off', this.superPrivacyOn ? 'on' : 'off');
  }

  private async authThen(types: userAuth.UserAuthType[], action: () => void): Promise<void> {
    try {
      let level = userAuth.AuthTrustLevel.ATL4;
      let ok = false;
      const lvls: userAuth.AuthTrustLevel[] = [
        userAuth.AuthTrustLevel.ATL4, userAuth.AuthTrustLevel.ATL3,
        userAuth.AuthTrustLevel.ATL2, userAuth.AuthTrustLevel.ATL1,
      ];
      for (const lv of lvls) {
        for (const t of types) {
          if (this.available(t, lv)) { level = lv; ok = true; break; }
        }
        if (ok) break;
      }
      if (!ok) { promptAction.showToast({ message: t('当前设备没有可用的认证方式') }); return; }
      const challenge = await randomBytes(32);
      const param: userAuth.AuthParam = { challenge: challenge, authType: types, authTrustLevel: level };
      const inst = userAuth.getUserAuthInstance(param, { title: t('验证身份') });
      const cb: userAuth.IAuthCallback = {
        onResult: (res: userAuth.UserAuthResult): void => {
          if (res.result === userAuth.UserAuthResultCode.SUCCESS) {
            action();
          } else {
            promptAction.showToast({ message: t('验证未完成') });
          }
        },
      };
      inst.on('result', cb);
      inst.start();
    } catch (e) {
      promptAction.showToast({ message: t('验证未完成') });
    }
  }

  private scheduleGraceLock(delayMs: number): void {
    if (this.graceTimer >= 0) clearTimeout(this.graceTimer);
    this.graceTimer = setTimeout(() => {
      this.graceTimer = -1;
      this.pendingLockAt = 0;
      this.lockNow();
      setTimeout(() => { if (this.locked) this.startAuth(); }, 250);
    }, delayMs);
  }

  private clearTransient(): void {
    this.showCodes = false;
    this.codes = [];
    this.transferUris = [];
    this.transferIdx = 0;
    this.singleUri = '';
    this.batchSeen.clear();
    this.dlgOpen = false;
    this.dlgAction = '';
    this.pendingMigration = [];
    this.plusMenuOpen = false;
  }

  onLockSignal(): void {
    if (this.locked) return;
    const grace = this.settings.graceSeconds;
    if (grace > 0) {
      this.clearTransient();
      this.pendingLockAt = Date.now() + grace * 1000;
      this.scheduleGraceLock(grace * 1000);
      return;
    }
    this.lockNow();
  }

  onFgSignal(): void {
    if (this.locked) {
      setTimeout(() => { if (this.locked) this.startAuth(); }, 250);
      return;
    }
    if (this.pendingLockAt <= 0) return;
    const left = this.pendingLockAt - Date.now();
    if (this.graceTimer >= 0) {
      clearTimeout(this.graceTimer);
      this.graceTimer = -1;
    }
    this.pendingLockAt = 0;
    if (left <= 0) {
      this.lockNow();
    }
  }

  private lockNow(): void {
    this.locked = true;
    this.page = 'vault';
    this.showCodes = false;
    this.codes = [];
    this.items = [];
    this.selectedId = '';
    this.transferUris = [];
    this.transferIdx = 0;
    this.singleUri = '';
    this.batchSeen.clear();
    this.l2Recovery = '';
    this.l2Pass = '';
    this.l2Pass2 = '';
    this.l2NewPass = '';
    this.l2RecoveryInput = '';
    this.sortMode = false;
    this.sortDraft = [];
    this.plusMenuOpen = false;
    this.dlgOpen = false;
    this.dlgAction = '';
    this.pendingMigration = [];
    this.searchOpen = false;
    this.query = '';
    this.fIssuer = '';
    this.fAccount = '';
    this.fSecret = '';
    this.fPeriod = '30';
    this.fAlgorithm = 'SHA1';
    this.fDigits = 6;
    this.formError = '';
    this.l2Ack = false;
    this.l2Editing = false;
    this.l2CloseAsk = false;
    this.antiPeepHidden = false;
    this.antiPeep.stop();
    this.superPriv.stop();
    if (this.l2 !== null) this.l2.lock();
    this.l2Unlocked = false;
    if (this.timer >= 0) {
      clearInterval(this.timer);
      this.timer = -1;
    }
    if (this.graceTimer >= 0) {
      clearTimeout(this.graceTimer);
      this.graceTimer = -1;
    }
    const ctx = getContext(this) as common.UIAbilityContext;
    SystemSecurity.setPrivacyMode(ctx, false);
  }

  @Builder
  gateView() {
    Column() {
      Stack() {
        Circle().width(96).height(96).fill('#E7F0FF')
        Image($r('app.media.ic_lock_gate')).width(56).height(56)
      }
      Text(t('AA验证器')).fontSize(26).fontWeight(FontWeight.Bold).fontColor('#182431').margin({ top: 38 })
      Text(t('需要验证身份后才能查看验证码')).fontSize(15).fontColor('#5E6670').margin({ top: 8 })
      Button(this.gateBusy ? t('验证中…') : t('验证身份'))
        .width(280).height(48).margin({ top: 56 }).fontSize(17).fontWeight(FontWeight.Medium)
        .borderRadius(24)
        .enabled(!this.gateBusy)
        .onClick(() => { this.startAuth(); })
      if (this.gateError.length > 0) {
        Text(this.gateError).fontSize(13).fontColor('#E84026').margin({ top: 16 })
      }
      Text(t('重新检测认证方式')).fontSize(14).fontColor('#0A59F7').margin({ top: 26 })
        .onClick(() => { this.startAuth(); })
    }
    .width('100%').height('100%').justifyContent(FlexAlign.Center).backgroundColor('#F1F3F5')
  }

  private avatarLetter(name: string): string {
    const s = name.trim();
    if (s.length === 0) return '?';
    return s.substring(0, 1).toUpperCase();
  }

  private avatarColor(name: string): string {
    const palette: string[] = ['#24292F', '#ED6F21', '#1A73E8', '#1B2838', '#333333', '#0A59F7', '#64BB5C', '#7A4DFF'];
    let h = 0;
    for (let i = 0; i < name.length; i++) {
      h = (h * 31 + name.charCodeAt(i)) & 0x7fffffff;
    }
    if (h === 0) h = name.length;
    return palette[h % palette.length];
  }

  @Builder
  itemCard(it: TotpItem) {
    Column() {
      Row() {
        Stack() {
          Circle().width(44).height(44).fill(this.avatarColor(it.issuer.length > 0 ? it.issuer : it.account))
          Text(this.avatarLetter(it.issuer.length > 0 ? it.issuer : it.account))
            .fontSize(19).fontWeight(FontWeight.Medium).fontColor('#FFFFFF')
        }.width(44).height(44)
        Column() {
          Text(it.issuer.length > 0 ? it.issuer : t('(未命名)')).fontSize(17).fontWeight(FontWeight.Medium).fontColor('#182431')
          Text(it.account).fontSize(13).fontColor('#5E6670').margin({ top: 2 })
        }.alignItems(HorizontalAlign.Start).layoutWeight(1).margin({ left: 12 })
        if (!this.showCodes) {
          Image($r('app.media.ic_chevron')).width(18).height(18)
        }
      }.width('100%').height(44).alignItems(VerticalAlign.Center)

      if (this.showCodes) {
        Row() {
          Text(this.groupCode(this.codeFor(it.id), it.digits)).fontSize(28).fontWeight(FontWeight.Medium)
            .fontFamily('monospace')
            .fontColor(this.remainingFor(it.id) <= 5 ? '#ED6F21' : '#182431')
          Blank()
          CountdownRing({ remaining: this.remainingFor(it.id), total: it.period, diameter: 26 })
        }.width('100%').padding({ left: 56, right: 8 }).margin({ top: 8 }).alignItems(VerticalAlign.Center)
      }
    }
    .width('100%').height(this.showCodes ? 116 : 76).padding({ left: 16, right: 16, top: 16 })
    .backgroundColor('#FFFFFF').borderRadius(18).margin({ bottom: 10 })
    .onClick(() => { this.selectedId = it.id; this.page = 'detail'; })
  }

  private async ackRecovery(goSettings: boolean): Promise<void> {
    this.l2Recovery = '';
    const ok = await SystemSecurity.setPrivacyMode(getContext(this) as common.UIAbilityContext, true);
    if (!ok) {
      promptAction.showToast({ message: t('隐私保护模式未能恢复，已锁定') });
      this.lockNow();
      return;
    }
    if (goSettings) this.page = 'settings';
  }

  private buildTransfer(): void {
    this.authThen([userAuth.UserAuthType.PIN], () => { this.buildTransferNow(); });
  }

  private async changeL2Pass(): Promise<void> {
    if (this.l2 === null) return;
    this.l2Error = '';
    try {
      const code = await this.l2.changePassphrase(this.l2NewPass);
      await SystemSecurity.setPrivacyMode(getContext(this) as common.UIAbilityContext, false);
      let grouped = '';
      for (let i = 0; i < code.length; i += 4) {
        if (i > 0) grouped += ' ';
        grouped += code.substring(i, i + 4);
      }
      this.l2Recovery = grouped;
      this.l2NewPass = '';
      promptAction.showToast({ message: t('口令已修改；云端旧备份仍由旧口令保护，请手动上传覆盖') });
    } catch (e) {
      const m = (e as Error).message;
      this.l2Error = m === 'L2_LOCKED' ? t('请先解锁当前口令') : m;
    }
  }

  private confirmEnableL2(): void {
    this.openDialog(t('启用隐私口令（L2）？'),
      t('启用后，写入系统云备份（华为云空间）的验证码备份会用隐私口令再加密一层。\n恢复备份时，如果隐私口令遗失，将无法恢复云端备份中的 2FA 数据。\n恢复码可代替口令；恢复码也遗失则永久无法恢复。\n下次写入系统云备份将使用 L2 加密容器。'),
      t('继续'), 'l2_enable', false);
  }

  private async cycleGrace(): Promise<void> {
    const seq = [0, 15, 30, 60];
    const idx = seq.indexOf(this.settings.graceSeconds);
    const next = seq[(idx + 1) % seq.length];
    this.settings.graceSeconds = next;
    if (this.store !== null) await this.store.saveSettings(this.settings);
  }

  private async enableL2(): Promise<void> {
    this.l2Error = '';
    if (this.l2Pass !== this.l2Pass2) { this.l2Error = t('两次输入不一致'); return; }
    if (this.l2 === null) return;
    this.l2Busy = true;
    try {
      const code = await this.l2.enable(this.l2Pass);
      let grouped = '';
      for (let i = 0; i < code.length; i += 4) {
        if (i > 0) grouped += ' ';
        grouped += code.substring(i, i + 4);
      }
      this.l2Recovery = grouped;
      this.l2Enabled = true;
      this.l2Unlocked = true;
      this.l2Pass = '';
      this.l2Pass2 = '';
      SystemSecurity.setPrivacyMode(getContext(this) as common.UIAbilityContext, false);
      this.settings.l2Enabled = true;
      if (this.store !== null) await this.store.saveSettings(this.settings);
      promptAction.showToast({ message: t('已启用隐私口令（L2），可写入系统云备份') });
    } catch (e) {
      const msg = (e as Error).message;
      this.l2Error = msg.length > 0 ? msg : t('启用失败');
    }
    this.l2Busy = false;
  }

  private openDialog(title: string, message: string, confirmText: string, action: string, danger: boolean): void {
    this.dlgTitle = title;
    this.dlgMessage = message;
    this.dlgConfirm = confirmText;
    this.dlgAction = action;
    this.dlgDanger = danger;
    this.dlgOpen = true;
  }

  private runDialogAction(): void {
    const a = this.dlgAction;
    this.dlgOpen = false;
    if (a === 'import_migration') {
      let arr = this.batchSeen.get(this.pendingBatchId);
      if (arr === undefined) { arr = []; }
      arr.push(this.pendingBatchIndex);
      this.batchSeen.set(this.pendingBatchId, arr);
      if (this.batchSeen.size > 8) this.batchSeen.clear();
      this.importMigration(this.pendingMigration);
    } else if (a === 'delete_item') {
      this.deleteSelected();
    } else if (a === 'clear_local') {
      this.clearLocal();
    } else if (a === 'l2_enable') {
      this.enableL2();
    } else if (a === 'l2_disable') {
      if (this.l2Pass.length === 0) {
        this.l2CloseAsk = true;
      } else {
        this.disableL2();
      }
    }
  }

  private showSingleQr(): void {
    const it = this.selectedItem();
    if (it === null) return;
    const p: OtpAuthParam = {
      issuer: it.issuer, account: it.account, secret: it.secret,
      algorithm: it.algorithm, digits: it.digits, period: it.period,
    };
    try {
      this.singleUri = formatOtpAuthUri(p, decodeBase32(it.secret));
      this.page = 'otpQr';
    } catch (e) {
      promptAction.showToast({ message: t('无法生成单条二维码') });
    }
  }

  private async unlockL2(): Promise<void> {
    if (this.l2 === null) return;
    this.l2Busy = true;
    this.l2Error = '';
    const wait = await this.l2.getBackoffRemaining();
    if (wait > 0) {
      this.l2Error = t('多次错误，请稍后再试（{0} 秒）', Math.ceil(wait / 1000));
      this.l2Busy = false;
      return;
    }
    const ok = await this.l2.unlock(this.l2Pass);
    if (!ok) {
      const left = await this.l2.getBackoffRemaining();
      this.l2Error = left > 0 ? t('多次错误，请稍后再试（{0} 秒）', Math.ceil(left / 1000)) : t('口令错误');
    }
    this.l2Unlocked = ok;
    this.l2Pass = '';
    this.l2Busy = false;
  }

  private async unlockL2ByRecovery(): Promise<void> {
    if (this.l2 === null) return;
    this.l2Error = '';
    const ok = await this.l2.unlockWithRecovery(this.l2RecoveryInput);
    if (!ok) this.l2Error = t('恢复码错误');
    this.l2Unlocked = ok;
    this.l2RecoveryInput = '';
  }


  private async disableL2(): Promise<void> {
    if (this.l2 === null) return;
    if (this.l2Pass.length === 0) {
      this.l2Error = t('请输入当前口令后再关闭 L2');
      promptAction.showToast({ message: t('请输入当前口令后再关闭 L2') });
      return;
    }
    const okNow = await this.l2.unlock(this.l2Pass);
    if (!okNow) {
      this.l2Error = t('口令错误');
      return;
    }
    await this.l2.disable();
    this.l2Enabled = false;
    this.l2Unlocked = false;
    this.l2Pass = '';
    this.l2Pass2 = '';
    this.l2NewPass = '';
    this.l2Recovery = '';
    this.l2CloseAsk = false;
    this.settings.l2Enabled = false;
    if (this.store !== null) await this.store.saveSettings(this.settings);
    promptAction.showToast({ message: t('已关闭隐私口令（L2）') });
  }

  @Builder
  tabBar(active: number) {
    Row() {
      Column() {
        Image(active === 0 ? $r('app.media.ic_key_brand') : $r('app.media.ic_key_gray')).width(24).height(24)
        Text(t('验证码')).fontSize(11).fontColor(active === 0 ? '#0A59F7' : '#8A9099').margin({ top: 2 })
      }.layoutWeight(1).height('100%').justifyContent(FlexAlign.Center)
      .onClick(() => { this.page = 'vault'; })
      Column() {
        Image(active === 1 ? $r('app.media.ic_gear_brand') : $r('app.media.ic_gear_gray')).width(24).height(24)
        Text(t('设置')).fontSize(11).fontColor(active === 1 ? '#0A59F7' : '#8A9099').margin({ top: 2 })
      }.layoutWeight(1).height('100%').justifyContent(FlexAlign.Center)
      .onClick(() => { this.page = 'settings'; })
    }.width('100%').height(72).backgroundColor('#FFFFFF').border({ width: { top: 0.5 }, color: '#E5E7EA' })
  }

  @Builder
  plusMenuPanel() {
    Column() {
      Row() {
        Image($r('app.media.ic_qr')).width(20).height(20)
        Text(t('扫描二维码')).fontSize(15).fontColor('#182431').margin({ left: 12 })
      }.width('100%').height(46).alignItems(VerticalAlign.Center)
      .onClick(() => {
        this.plusMenuOpen = false;
        if (this.superPrivacyOn) {
          promptAction.showToast({ message: t('超级隐私模式已开启：相机不可用') });
        } else {
          this.scanQr();
        }
      })
      Row() {
        Image($r('app.media.ic_pencil')).width(20).height(20)
        Text(t('手动输入密钥')).fontSize(15).fontColor('#182431').margin({ left: 12 })
      }.width('100%').height(46).alignItems(VerticalAlign.Center)
      .onClick(() => { this.plusMenuOpen = false; this.formError = ''; this.page = 'add'; })
      Row() {
        Image($r('app.media.ic_photo')).width(20).height(20)
        Text(t('从相册选择')).fontSize(15).fontColor('#182431').margin({ left: 12 })
      }.width('100%').height(46).alignItems(VerticalAlign.Center)
      .onClick(() => { this.plusMenuOpen = false; this.pickAlbumQr(); })
      Divider().color('#E5E7EA').margin({ top: 2, bottom: 2 })
      Row() {
        Text(t('显示一次性密码')).fontSize(15).fontColor('#182431')
        Blank()
        Toggle({ type: ToggleType.Switch, isOn: this.showCodes })
          .onChange((v: boolean) => { this.showCodes = v; })
      }.width('100%').height(46).alignItems(VerticalAlign.Center)
    }
    .width(220).padding({ left: 16, right: 16, top: 6, bottom: 6 })
    .backgroundColor('#FFFFFF').borderRadius(18)
    .margin({ top: 76, right: 16 })
    .onClick(() => {})
  }

  @Builder
  vaultView() {
    Column() {
      Row() {
        Text(t('验证码')).fontSize(28).fontWeight(FontWeight.Bold).fontColor('#182431')
        Blank()
        Image($r('app.media.ic_sort')).width(22).height(22)
          .onClick(() => { this.enterSort(); })
        Image($r('app.media.ic_search')).width(22).height(22).margin({ left: 20 })
          .onClick(() => { this.searchOpen = !this.searchOpen; if (!this.searchOpen) this.query = ''; })
        Image($r('app.media.ic_plus')).width(22).height(22).margin({ left: 20 })
          .onClick(() => { this.plusMenuOpen = !this.plusMenuOpen; })
      }.width('100%').padding({ left: 20, right: 20, top: 16, bottom: 10 }).alignItems(VerticalAlign.Center)

      if (this.searchOpen) {
        TextInput({ placeholder: t('搜索发行方或账号'), text: $$this.query })
          .onChange((v: string) => { this.query = v; })
          .width('92%').height(40).margin({ bottom: 6 })
      }

      if (this.sortMode) {
        Row() {
          Text(t('排序')).fontSize(13).fontColor('#8A9099').layoutWeight(1)
          Button(t('完成')).fontSize(13).height(32).onClick(() => { this.finishSort(); })
        }.width('100%').padding({ left: 20, right: 16, bottom: 6 })
        List() {
          ForEach(this.sortDraft, (it: TotpItem, index: number) => {
            ListItem() {
              Row() {
                Stack() {
                  Circle().width(44).height(44).fill(this.avatarColor(it.issuer.length > 0 ? it.issuer : it.account))
                  Text(this.avatarLetter(it.issuer.length > 0 ? it.issuer : it.account))
                    .fontSize(19).fontWeight(FontWeight.Medium).fontColor('#FFFFFF')
                }.width(44).height(44)
                Column() {
                  Text(it.issuer.length > 0 ? it.issuer : t('(未命名)')).fontSize(16).fontWeight(FontWeight.Medium).fontColor('#182431')
                  Text(it.account).fontSize(13).fontColor('#5E6670')
                }.alignItems(HorizontalAlign.Start).layoutWeight(1).margin({ left: 12 })
                Button('↑').width(36).height(36).onClick(() => { this.moveSort(index, -1); })
                Button('↓').width(36).height(36).margin({ left: 4 }).onClick(() => { this.moveSort(index, 1); })
              }.width('100%').padding(14).backgroundColor('#FFFFFF').borderRadius(18).margin({ bottom: 8 })
            }
          }, (it: TotpItem) => it.id)
        }.width('100%').layoutWeight(1).padding({ left: 16, right: 16, top: 4 }).backgroundColor('#F1F3F5')
      } else if (this.items.length === 0) {
        Column() {
          Text(t('还没有验证码')).fontSize(18).fontWeight(FontWeight.Medium).fontColor('#182431')
          Text(t('扫码或手动输入密钥')).fontSize(13).fontColor('#5E6670').margin({ top: 8 })
          Button(t('手动输入密钥')).width(200).margin({ top: 20 }).onClick(() => { this.page = 'add'; })
        }.width('100%').layoutWeight(1).justifyContent(FlexAlign.Center)
      } else if (this.visibleItems().length === 0) {
        Column() {
          Text(t('没有匹配「{0}」的条目', this.query)).fontSize(14).fontColor('#5E6670')
        }.width('100%').layoutWeight(1).justifyContent(FlexAlign.Center)
      } else {
        List() {
          ForEach(this.visibleItems(), (it: TotpItem) => {
            ListItem() {
              this.itemCard(it)
            }
          }, (it: TotpItem) => it.id)
        }
        .width('100%').layoutWeight(1).padding({ left: 16, right: 16, top: 4 }).backgroundColor('#F1F3F5')
      }

      this.tabBar(0)
    }
    .width('100%').height('100%').backgroundColor('#F1F3F5')
  }

  @Builder
  detailView() {
    Column() {
      Row() {
        Image($r('app.media.ic_back')).width(24).height(24).onClick(() => { this.page = 'vault'; })
        if (this.selectedItem() !== null) {
          Text(this.selectedItem()!.issuer.length > 0 ? this.selectedItem()!.issuer : t('(未命名)'))
            .fontSize(20).fontWeight(FontWeight.Medium).fontColor('#182431').margin({ left: 12 }).layoutWeight(1)
        } else {
          Blank()
        }
        Image($r('app.media.ic_more')).width(24).height(24).onClick(() => { this.page = 'itemMore'; })
      }.width('100%').padding({ left: 16, right: 16, top: 10, bottom: 6 }).height(56).alignItems(VerticalAlign.Center)

      if (this.selectedItem() !== null) {
        Column() {
          CountdownRing({ remaining: this.remainingFor(this.selectedItem()!.id), total: this.selectedItem()!.period, diameter: 150 })
            .margin({ top: 36 })

          Text(this.selectedItem()!.account).fontSize(14).fontColor('#5E6670').margin({ top: 16 })
          Text(this.groupCode(this.codeFor(this.selectedItem()!.id), this.selectedItem()!.digits))
            .fontSize(46).fontWeight(FontWeight.Bold).fontColor('#182431')
            .fontFamily('monospace').margin({ top: 4 })
            .onClick(() => { const it = this.selectedItem(); if (it !== null) { this.copyCode(it); } })
          Text(t('点击复制验证码')).fontSize(12).fontColor('#8A9099').margin({ top: 8 })
        }.width('100%').alignItems(HorizontalAlign.Center)
      }
    }
    .width('100%').height('100%').backgroundColor('#F1F3F5')
  }

  @Builder
  itemMoreView() {
    Column() {
      Row() {
        Image($r('app.media.ic_back')).width(24).height(24).onClick(() => { this.page = 'detail'; })
        Text(t('条目设置')).fontSize(20).fontWeight(FontWeight.Medium).fontColor('#182431').margin({ left: 12 })
      }.width('100%').padding({ left: 16, right: 16, top: 10, bottom: 6 }).height(56).alignItems(VerticalAlign.Center)

      Column() {
        Row() {
          Text(t('删除条目')).fontSize(16).fontColor('#E84026')
          Blank()
          Image($r('app.media.ic_chevron')).width(16).height(16)
        }.width('100%').height(56).padding({ left: 16, right: 16 }).alignItems(VerticalAlign.Center)
        .onClick(() => {
          this.openDialog(t('删除条目？'), t('删除后需重新添加或从备份恢复。'), t('删除'), 'delete_item', true);
        })
      }.backgroundColor('#FFFFFF').borderRadius(18).margin({ left: 16, right: 16, top: 10 })

      Text(t('删除后需重新添加，或从备份恢复。')).fontSize(12).fontColor('#8A9099').width('100%')
        .padding({ left: 20, right: 20, top: 12 })
    }
    .width('100%').height('100%').backgroundColor('#F1F3F5')
  }

  @Builder
  addView() {
    Column() {
      Row() {
        Image($r('app.media.ic_back')).width(24).height(24)
          .onClick(() => { this.page = 'vault'; })
        Text(t('手动输入密钥')).fontSize(20).fontWeight(FontWeight.Medium).fontColor('#182431').margin({ left: 12 })
      }.width('100%').padding({ left: 16, right: 16, top: 10, bottom: 6 }).height(56).alignItems(VerticalAlign.Center)

      Scroll() {
        Column() {
          Text(t('发行方')).fontSize(13).fontColor('#5E6670').width('100%')
          TextInput({ placeholder: t('如 GitHub'), text: $$this.fIssuer })
            .onChange((v: string) => { this.fIssuer = v; })
            .width('100%').height(44).margin({ top: 6 }).backgroundColor('#FFFFFF').borderRadius(12)
          Text(t('账号')).fontSize(13).fontColor('#5E6670').width('100%').margin({ top: 14 })
          TextInput({ placeholder: t('如 me@example.com'), text: $$this.fAccount })
            .onChange((v: string) => { this.fAccount = v; })
            .width('100%').height(44).margin({ top: 6 }).backgroundColor('#FFFFFF').borderRadius(12)
          Text(t('密钥（Base32）')).fontSize(13).fontColor('#5E6670').width('100%').margin({ top: 14 })
          TextInput({ placeholder: t('如 JBSWY3DPEHPK3PXP'), text: $$this.fSecret })
            .onChange((v: string) => { this.fSecret = v; })
            .width('100%').height(44).margin({ top: 6 }).backgroundColor('#FFFFFF').borderRadius(12).fontFamily('monospace')
          if (this.formError.length > 0) {
            Text(this.formError).fontSize(12).fontColor('#E84026').width('100%').margin({ top: 8 })
          }

          Row() {
            Text(t('高级')).fontSize(14).fontColor('#5E6670')
            Blank()
            Image($r('app.media.ic_chevron')).width(16).height(16)
          }.width('100%').margin({ top: 16 }).height(28).alignItems(VerticalAlign.Center)

          Text(t('算法')).fontSize(13).fontColor('#5E6670').width('100%').margin({ top: 8 })
          Row() {
            Button('SHA1').layoutWeight(1).height(32).fontSize(14).borderRadius(16)
              .backgroundColor(this.fAlgorithm === 'SHA1' ? '#FFFFFF' : Color.Transparent)
              .fontColor(this.fAlgorithm === 'SHA1' ? '#182431' : '#8A9099')
              .fontWeight(this.fAlgorithm === 'SHA1' ? FontWeight.Bold : FontWeight.Normal)
              .onClick(() => { this.fAlgorithm = 'SHA1'; })
            Button('SHA256').layoutWeight(1).height(32).fontSize(14).borderRadius(16)
              .backgroundColor(this.fAlgorithm === 'SHA256' ? '#FFFFFF' : Color.Transparent)
              .fontColor(this.fAlgorithm === 'SHA256' ? '#182431' : '#8A9099')
              .fontWeight(this.fAlgorithm === 'SHA256' ? FontWeight.Bold : FontWeight.Normal)
              .onClick(() => { this.fAlgorithm = 'SHA256'; })
            Button('SHA512').layoutWeight(1).height(32).fontSize(14).borderRadius(16)
              .backgroundColor(this.fAlgorithm === 'SHA512' ? '#FFFFFF' : Color.Transparent)
              .fontColor(this.fAlgorithm === 'SHA512' ? '#182431' : '#8A9099')
              .fontWeight(this.fAlgorithm === 'SHA512' ? FontWeight.Bold : FontWeight.Normal)
              .onClick(() => { this.fAlgorithm = 'SHA512'; })
          }.width('100%').margin({ top: 6 }).padding(2).backgroundColor('#F0F2F5').borderRadius(18)

          Text(t('位数')).fontSize(13).fontColor('#5E6670').width('100%').margin({ top: 12 })
          Row() {
            Button('6').layoutWeight(1).height(32).fontSize(14).borderRadius(16)
              .backgroundColor(this.fDigits === 6 ? '#FFFFFF' : Color.Transparent)
              .fontColor(this.fDigits === 6 ? '#182431' : '#8A9099')
              .fontWeight(this.fDigits === 6 ? FontWeight.Bold : FontWeight.Normal)
              .onClick(() => { this.fDigits = 6; })
            Button('8').layoutWeight(1).height(32).fontSize(14).borderRadius(16)
              .backgroundColor(this.fDigits === 8 ? '#FFFFFF' : Color.Transparent)
              .fontColor(this.fDigits === 8 ? '#182431' : '#8A9099')
              .fontWeight(this.fDigits === 8 ? FontWeight.Bold : FontWeight.Normal)
              .onClick(() => { this.fDigits = 8; })
          }.width('100%').margin({ top: 6 }).padding(2).backgroundColor('#F0F2F5').borderRadius(18)

          Text(t('周期（秒）')).fontSize(13).fontColor('#5E6670').width('100%').margin({ top: 12 })
          TextInput({ placeholder: '30', text: $$this.fPeriod })
            .type(InputType.Number).onChange((v: string) => { this.fPeriod = v; })
            .width('100%').height(44).margin({ top: 6 }).backgroundColor('#FFFFFF').borderRadius(12)

          Text(t('密钥只保存在本机加密存储，不会上传明文。')).fontSize(12).fontColor('#8A9099').width('100%').margin({ top: 14 })
        }.width('100%').padding({ left: 16, right: 16 })
      }.layoutWeight(1)

      Button(t('添加')).width('92%').height(48).borderRadius(24).fontSize(17).fontWeight(FontWeight.Medium).margin({ bottom: 16 })
        .onClick(() => { this.addItem(); })
    }
    .width('100%').height('100%').backgroundColor('#F1F3F5')
  }

  @Builder
  settingsRow(label: string, value: string, action: () => void) {
    Row() {
      Text(label).fontSize(16).fontColor('#182431')
      Blank()
      if (value.length > 0) {
        Text(value).fontSize(13).fontColor('#8A9099').margin({ right: 6 })
      }
      Image($r('app.media.ic_chevron')).width(16).height(16)
    }.width('100%').height(56).padding({ left: 16, right: 16 }).alignItems(VerticalAlign.Center)
    .onClick(action)
  }

  @Builder
  settingsView() {
    Column() {
      Row() {
        Text(t('设置')).fontSize(28).fontWeight(FontWeight.Bold).fontColor('#182431')
      }.width('100%').padding({ left: 20, top: 16, bottom: 10 })

      Scroll() {
        Column() {
          Column() {
            this.settingsRow(t('备份与恢复'), '', () => { this.page = 'backup'; })
            Divider().color('#E5E7EA').margin({ left: 16, right: 16 })
            this.settingsRow(t('转移账户'), '', () => { this.buildTransfer(); })
          }.backgroundColor('#FFFFFF').borderRadius(18).margin({ left: 16, right: 16 })

          Text(t('安全')).fontSize(13).fontColor('#8A9099').width('100%').padding({ left: 20, top: 18, bottom: 6 })
          Column() {
            this.settingsRow(t('隐私口令（L2）'), this.l2Enabled ? t('已开启') : t('未设置'), () => { this.l2Error = ''; this.l2Recovery = ''; this.page = 'l2'; })
            Divider().color('#E5E7EA').margin({ left: 16, right: 16 })
            this.settingsRow(t('免重复认证'), this.settings.graceSeconds === 0 ? t('关闭') : t('{0} 秒', this.settings.graceSeconds), () => { this.cycleGrace(); })
          }.backgroundColor('#FFFFFF').borderRadius(18).margin({ left: 16, right: 16 })

          Text(t('其他')).fontSize(13).fontColor('#8A9099').width('100%').padding({ left: 20, top: 18, bottom: 6 })
          Column() {
            this.settingsRow(t('关于验证器'), '1.0.0 (1)', () => { this.page = 'about'; })
            Divider().color('#E5E7EA').margin({ left: 16, right: 16 })
            this.settingsRow(t('隐私政策'), '', () => { this.page = 'about'; })
          }.backgroundColor('#FFFFFF').borderRadius(18).margin({ left: 16, right: 16 })

          Text(t('建议在系统设置中开启防窥保护（设置 > 隐私和安全 > 防窥保护）。开启超级隐私模式后，相机不可用，无法扫描二维码添加 2FA 条目；可改用手动输入或从相册选择。'))
            .fontSize(12).fontColor('#8A9099').lineHeight(18).width('100%').padding({ left: 20, right: 20, top: 20 })
          Text(t('清空本机数据')).fontSize(15).fontColor('#E84026').width('100%').textAlign(TextAlign.Center)
            .padding({ top: 14, bottom: 14 })
            .onClick(() => {
              this.openDialog(t('清空本机数据？'), t('将删除本机全部验证码条目与本地密钥。云端备份不受影响。此操作无法撤销。'), t('清空'), 'clear_local', true);
            })
        }.width('100%')
      }.layoutWeight(1)

      this.tabBar(1)
    }
    .width('100%').height('100%').backgroundColor('#F1F3F5')
  }

  @Builder
  otpQrView() {
    Column() {
      Row() {
        Image($r('app.media.ic_back')).width(24).height(24)
          .onClick(() => { this.singleUri = ''; this.page = 'detail'; })
        Text(t('单条二维码')).fontSize(20).fontWeight(FontWeight.Medium).fontColor('#182431').margin({ left: 12 })
      }.width('100%').padding({ left: 8, right: 8, top: 8 }).height(64).alignItems(VerticalAlign.Center)
      Column() {
        Text(t('用其他验证器（如 Microsoft Authenticator）扫描添加这一条')).fontSize(13).fontColor('#5E6670')
        QRCode(this.singleUri).width(220).height(220).margin({ top: 16 })
        Text(t('二维码包含明文密钥；离开本页立即失效。')).fontSize(12).fontColor('#8A9099').margin({ top: 16 })
      }.layoutWeight(1).justifyContent(FlexAlign.Center)
    }.width('100%').height('100%').backgroundColor('#F1F3F5')
  }

  private closeTransfer(): void {
    this.transferUris = [];
    this.transferIdx = 0;
    this.page = 'settings';
  }

  private async buildTransferNow(): Promise<void> {
    const arr: MigrationItem[] = [];
    for (const it of this.items) {
      arr.push({
        issuer: it.issuer, account: it.account, secret: decodeBase32(it.secret),
        algorithm: it.algorithm, digits: it.digits,
      });
    }
    const bid = Math.floor(Math.random() * 0xffffffff) >>> 0;
    const res = buildMigrationUrisWithStats(arr, bid);
    this.transferUris = res.uris;
    this.transferSkipped = res.skipped;
    this.transferIdx = 0;
    this.page = 'transfer';
    if (res.skipped > 0) {
      promptAction.showToast({ message: t('已跳过 {0} 个超长或非法条目', res.skipped) });
    }
    if (this.store !== null) {
      await this.store.appendAudit(JSON.stringify({
        t: Date.now(), op: 'transfer_qr', items: this.items.length, batches: this.transferUris.length,
      }));
    }
  }

  private async clearLocal(): Promise<void> {
    if (this.l2 !== null) { try { await this.l2.disable(); } catch (e) { /* ignore */ } }
    if (this.store !== null) await this.store.clearLocal();
    this.items = [];
    this.codes = [];
    this.settings = defaultSettings();
    this.l2Enabled = false;
    this.l2Unlocked = false;
    this.l2Recovery = '';
    this.vaultId = '';
    await this.loadVaultData();
    this.page = 'vault';
    promptAction.showToast({ message: t('已清空本机数据') });
  }

  private errText(m: string): string {
    if (m === 'L2_LOCKED') return t('请先在 L2 页面输入口令解锁');
    if (m === 'NO_BACKUP') return t('云端没有备份');
    if (m === 'BACKUP_EXISTS') return t('云端已存在备份');
    if (m === 'NO_L2_BACKUP') return t('云端没有 L2 备份');
    if (m === 'TIER_MISMATCH') return t('备份类型不匹配');
    if (m === 'VAULT_ID_MISMATCH') return t('备份不属于当前账户');
    if (m === 'INVALID_BODY') return t('备份数据无效');
    if (m === 'UNSUPPORTED_FORMAT') return t('备份格式不受支持');
    return m;
  }

  private async writeCloudSpace(): Promise<void> {
    if (this.l2 === null || this.backup === null) return;
    if (!this.l2Enabled) {
      promptAction.showToast({ message: t('请先启用隐私口令（L2）') });
      return;
    }
    if (this.l2.getDek() === null) {
      promptAction.showToast({ message: t('请先到 L2 页解锁隐私口令') });
      this.page = 'l2';
      return;
    }
    try {
      const c = await this.backup.buildCloudSpaceContainer();
      writeCloudSpaceBackup(getContext(this) as common.UIAbilityContext, JSON.stringify(c));
      this.cloudSpaceHas = true;
      promptAction.showToast({ message: t('已写入系统云备份目录，等待华为云空间自动备份') });
    } catch (e) {
      promptAction.showToast({ message: t('生成云备份失败：{0}', this.errText((e as Error).message)) });
    }
  }

  private async restoreFromCloudSpace(): Promise<void> {
    const ctx = getContext(this) as common.UIAbilityContext;
    const txt = readCloudSpaceBackup(ctx);
    if (txt.length === 0) {
      promptAction.showToast({ message: t('没有找到系统云备份') });
      return;
    }
    try {
      const c = JSON.parse(txt) as BackupContainer;
      validateContainer(c);
      if (this.l2 !== null && this.l2.getDek() !== null && this.backup !== null) {
        const n = await this.backup.restoreFromContainer(c);
        this.vaultId = await this.store!.getOrCreateVaultId();
        this.items = await this.store!.loadItems();
        await this.refreshCodes();
        promptAction.showToast({ message: t('已从系统云备份恢复 {0} 个条目', n) });
      } else {
        this.cloudSpaceContainer = c;
        this.cloudSpacePending = true;
        this.l2Error = '';
        this.page = 'l2';
      }
    } catch (e) {
      promptAction.showToast({ message: t('恢复失败：{0}', this.errText((e as Error).message)) });
    }
  }

  private async unlockCloudSpace(): Promise<void> {
    if (this.cloudSpaceContainer === null || this.l2 === null || this.backup === null) {
      return;
    }
    this.l2Busy = true;
    this.l2Error = '';
    try {
      const c = this.cloudSpaceContainer;
      const ok = await this.backup.unlockL2FromContainer(c, this.l2Pass);
      if (!ok) {
        this.l2Error = t('口令错误');
      } else {
        this.l2Enabled = true;
        this.l2Unlocked = true;
            this.cloudSpacePending = false;
        this.settings.l2Enabled = true;
        if (this.store !== null) await this.store.saveSettings(this.settings);
        this.l2Pass = '';
        const n = await this.backup.restoreFromContainer(c);
        this.vaultId = await this.store!.getOrCreateVaultId();
        this.items = await this.store!.loadItems();
        await this.refreshCodes();
        this.cloudSpaceContainer = null;
        promptAction.showToast({ message: t('已从系统云备份恢复 {0} 个条目', n) });
        this.page = 'vault';
      }
    } catch (e) {
      this.l2Error = t('解锁失败');
    }
    this.l2Busy = false;
  }

  @Builder
  backupView() {
    Column() {
      Row() {
        Image($r('app.media.ic_back')).width(24).height(24)
          .onClick(() => { this.page = 'settings'; })
        Text(t('备份与恢复')).fontSize(20).fontWeight(FontWeight.Medium).fontColor('#182431').margin({ left: 12 })
      }.width('100%').padding({ left: 16, right: 16, top: 10, bottom: 6 }).height(56).alignItems(VerticalAlign.Center)

      Scroll() {
        Column() {
          Text(t('系统云备份（华为云空间）')).fontSize(13).fontColor('#8A9099').width('100%').padding({ left: 20, top: 8, bottom: 6 })
          Column() {
            Text(t('把加密后的验证码备份写入云备份目录（需隐私口令 L2 已启用并解锁）。华为云空间在设备充电、连接 WLAN 并锁屏时自动备份到你的华为账号云空间；换机/重装后系统恢复应用数据，再在这里读回并输入隐私口令（或恢复码）解开。'))
              .fontSize(12).fontColor('#8A9099').lineHeight(18).width('100%')
            Button(t('写入系统云备份')).width('100%').height(48).borderRadius(24).fontSize(17).fontWeight(FontWeight.Medium)
              .margin({ top: 10 }).onClick(() => { this.writeCloudSpace(); })
            if (this.cloudSpaceHas) {
              Button(t('从系统云备份恢复')).width('100%').height(48).borderRadius(24).fontSize(17).fontWeight(FontWeight.Medium)
                .margin({ top: 8 }).onClick(() => { this.restoreFromCloudSpace(); })
            }
          }.backgroundColor('#FFFFFF').borderRadius(18).padding({ left: 16, right: 16, top: 14, bottom: 14 }).margin({ left: 16, right: 16 })

          Text(t('说明：备份文件由系统云备份（华为云空间）随设备数据自动上传，本应用不直接联网上传。系统云备份是否包含本应用由华为侧配置决定。'))
            .fontSize(12).fontColor('#8A9099').lineHeight(18).width('100%').padding({ left: 20, right: 20, top: 16 })
        }.width('100%')
      }.layoutWeight(1)
    }.width('100%').height('100%').backgroundColor('#F1F3F5')
  }

  @Builder
  aboutView() {
    Column() {
      Row() {
        Image($r('app.media.ic_back')).width(24).height(24)
          .onClick(() => { this.page = 'settings'; })
        Text(t('关于与隐私政策')).fontSize(20).fontWeight(FontWeight.Medium).fontColor('#182431').margin({ left: 12 })
      }.width('100%').padding({ left: 8, right: 8, top: 8 }).height(64).alignItems(VerticalAlign.Center)
      Scroll() {
        Column() {
          Text(t('AA验证器 · Anchorlaw-Authenticator')).fontSize(17).fontWeight(FontWeight.Medium).fontColor('#182431')
          Text(t('版本 1.0.0')).fontSize(12).fontColor('#8A9099').margin({ top: 4, bottom: 16 })
          Text(t('本机数据')).fontSize(14).fontWeight(FontWeight.Medium).fontColor('#182431')
          Text(t('验证码密钥加密保存在本机；不收集使用行为分析，不做广告追踪。')).fontSize(12).fontColor('#5E6670').margin({ bottom: 12 })
          Text(t('系统云备份（华为云空间）')).fontSize(14).fontWeight(FontWeight.Medium).fontColor('#182431')
          Text(t('只在你点击「写入系统云备份」后把 L2 加密的容器写入应用云备份目录，由系统云备份随设备数据上传到你的华为账号云空间；容器用隐私口令加密，服务端无法解密。')).fontSize(12).fontColor('#5E6670').margin({ bottom: 12 })
          Text(t('系统云备份')).fontSize(14).fontWeight(FontWeight.Medium).fontColor('#182431')
          Text(t('系统云备份只包含你手动写入的 L2 加密备份容器（files/cloudbackup），不含明文验证码与密钥。')).fontSize(12).fontColor('#5E6670').margin({ bottom: 12 })
          Text(t('权限')).fontSize(14).fontWeight(FontWeight.Medium).fontColor('#182431')
          Text(t('PRIVACY_WINDOW（防截屏）；INTERNET / GET_NETWORK_INFO（云备份）。不使用相机权限，扫码由系统扫码界面完成。')).fontSize(12).fontColor('#5E6670').margin({ bottom: 12 })
          Text(t('剪贴板')).fontSize(14).fontWeight(FontWeight.Medium).fontColor('#182431')
          Text(t('复制验证码 30 秒后自动清空剪贴板（best effort）；不写日志。')).fontSize(12).fontColor('#5E6670')
        }.width('100%').alignItems(HorizontalAlign.Start).padding(16)
      }.layoutWeight(1)
    }.width('100%').height('100%').backgroundColor('#F1F3F5')
  }

  @Builder
  l2View() {
    Column() {
      Row() {
        Image($r('app.media.ic_back')).width(24).height(24)
          .onClick(() => {
            if (this.l2Recovery.length > 0) {
              this.ackRecovery(true);
            } else {
              this.page = 'settings';
            }
          })
        Text(this.l2Enabled ? t('隐私口令（L2）') : t('设置隐私口令')).fontSize(20).fontWeight(FontWeight.Medium).fontColor('#182431').margin({ left: 12 })
      }.width('100%').padding({ left: 16, right: 16, top: 10, bottom: 6 }).height(56).alignItems(VerticalAlign.Center)

      if (this.l2Recovery.length > 0) {
        Column() {
          Text(t('恢复码 · 仅显示这一次')).fontSize(17).fontWeight(FontWeight.Medium).fontColor('#182431')
          Text(t('请抄下并离线保存；恢复备份时若隐私口令与恢复码都已遗失，云端备份将无法恢复。'))
            .fontSize(13).fontColor('#5E6670').margin({ top: 10 })
          Text(t('本页允许截屏保存。')).fontSize(12).fontColor('#8A9099').margin({ top: 6 })
          Text(this.l2Recovery).fontSize(20).fontWeight(FontWeight.Medium).fontColor('#182431')
            .margin({ top: 24, bottom: 24 })
          Button(t('我已抄写并妥善保存')).onClick(() => { this.ackRecovery(true); })
        }.width('100%').padding(24).alignItems(HorizontalAlign.Start)
      } else if (!this.l2Enabled && this.cloudSpacePending) {
        Column() {
          Text(t('系统云备份里有一个 L2 加密的备份。请输入当时的隐私口令解锁并恢复；成功后本机也将启用隐私口令（L2）。'))
            .fontSize(13).fontColor('#5E6670')
          TextInput({ placeholder: t('隐私口令'), text: $$this.l2Pass })
            .type(InputType.Password).onChange((v: string) => { this.l2Pass = v; }).margin({ top: 16 })
          if (this.l2Error.length > 0) {
            Text(this.l2Error).fontSize(12).fontColor('#E84026').margin({ top: 8 })
          }
          Button(this.l2Busy ? t('处理中…') : t('解锁并恢复')).width('100%').height(44).margin({ top: 16 })
            .enabled(!this.l2Busy).onClick(() => { this.unlockCloudSpace(); })
        }.width('100%').padding(16).alignItems(HorizontalAlign.Start)
      } else if (!this.l2Enabled) {
        Scroll() {
          Column() {
            Text(t('启用后，写入系统云备份的验证码备份会用你设置的口令再加密一层。'))
              .fontSize(14).fontColor('#5E6670').width('100%')
            Text(t('口令')).fontSize(13).fontColor('#5E6670').width('100%').margin({ top: 20 })
            TextInput({ placeholder: t('至少 10 位'), text: $$this.l2Pass })
              .type(InputType.Password).onChange((v: string) => { this.l2Pass = v; })
              .width('100%').height(44).margin({ top: 6 }).backgroundColor('#FFFFFF').borderRadius(12)
            Text(t('确认口令')).fontSize(13).fontColor('#5E6670').width('100%').margin({ top: 14 })
            TextInput({ placeholder: t('再次输入口令'), text: $$this.l2Pass2 })
              .type(InputType.Password).onChange((v: string) => { this.l2Pass2 = v; })
              .width('100%').height(44).margin({ top: 6 }).backgroundColor('#FFFFFF').borderRadius(12)
            Text(t('至少 10 位；简单或重复口令会被拒绝（如 1234567890、aaaaaaaaaa）'))
              .fontSize(12).fontColor('#8A9099').width('100%').margin({ top: 8 })
            Row() {
              Checkbox().select(this.l2Ack).selectedColor('#0A59F7').width(20).height(20)
                .onChange((v: boolean) => { this.l2Ack = v; })
              Text(t('我已知晓：恢复备份时，隐私口令遗失将无法恢复云端备份；恢复码可代替口令，恢复码也遗失则永久无法恢复。'))
                .fontSize(12).fontColor('#5E6670').layoutWeight(1).margin({ left: 8 })
            }.width('100%').margin({ top: 16 }).alignItems(VerticalAlign.Top)
            if (this.l2Error.length > 0) {
              Text(this.l2Error).fontSize(12).fontColor('#E84026').width('100%').margin({ top: 8 })
            }
          }.width('100%').padding({ left: 16, right: 16 })
        }.layoutWeight(1)

        Button(this.l2Busy ? t('处理中…') : t('下一步')).width('92%').height(48).borderRadius(24).fontSize(17).fontWeight(FontWeight.Medium)
          .margin({ bottom: 16 }).enabled(!this.l2Busy)
          .onClick(() => {
            this.l2Error = '';
            if (!this.l2Ack) { this.l2Error = t('请先勾选「我已知晓」'); return; }
            if (this.l2Pass !== this.l2Pass2) { this.l2Error = t('两次输入不一致'); return; }
            this.confirmEnableL2();
          })
      } else if (!this.l2Unlocked) {
        Column() {
          Text(t('系统云备份里的验证码备份使用隐私口令再加密一层；华为云空间侧无法解密。')).fontSize(14).fontColor('#5E6670').width('100%')
          TextInput({ placeholder: t('输入隐私口令'), text: $$this.l2Pass })
            .type(InputType.Password).onChange((v: string) => { this.l2Pass = v; })
            .width('100%').height(44).margin({ top: 16 }).backgroundColor('#FFFFFF').borderRadius(12)
          if (this.l2Error.length > 0) {
            Text(this.l2Error).fontSize(12).fontColor('#E84026').width('100%').margin({ top: 8 })
          }
          Button(this.l2Busy ? t('处理中…') : t('解锁')).width('100%').height(48).borderRadius(24).margin({ top: 16 })
            .enabled(!this.l2Busy).onClick(() => { this.unlockL2(); })
          TextInput({ placeholder: t('或输入 32 位恢复码'), text: $$this.l2RecoveryInput })
            .onChange((v: string) => { this.l2RecoveryInput = v; }).width('100%').height(44).margin({ top: 12 }).backgroundColor('#FFFFFF').borderRadius(12)
          Button(t('使用恢复码解锁')).width('100%').height(44).margin({ top: 8 }).onClick(() => { this.unlockL2ByRecovery(); })
        }.width('100%').padding(16).alignItems(HorizontalAlign.Start)

        Text(t('修改口令后，旧恢复码作废。关闭 L2 前需要输入当前口令；关闭后请重新写入系统云备份（无口令不会生成新的加密备份容器）。'))
          .fontSize(12).fontColor('#8A9099').width('100%').padding({ left: 16, right: 16, top: 8 })
        Text(t('关闭 L2')).fontSize(15).fontColor('#E84026').width('100%').textAlign(TextAlign.Center).margin({ top: 16 })
          .onClick(() => {
            this.openDialog(t('关闭隐私口令（L2）？'), t('关闭前需要输入当前口令。关闭后请重新写入系统云备份（无口令不会生成新的加密备份容器）。'), t('继续'), 'l2_disable', true);
          })
      } else {
        Column() {
          Text(t('系统云备份里的验证码备份使用隐私口令再加密一层；华为云空间侧无法解密。')).fontSize(14).fontColor('#5E6670').width('100%')
          Column() {
            Row() {
              Text(t('状态')).fontSize(15).fontColor('#5E6670')
              Blank()
              Text(t('已开启')).fontSize(15).fontColor('#182431')
            }.width('100%').height(48).alignItems(VerticalAlign.Center)
            Divider().color('#E5E7EA')
            Row() {
              Text(t('云端备份')).fontSize(15).fontColor('#5E6670')
              Blank()
              Text(t('L2（需口令）')).fontSize(15).fontColor('#182431')
            }.width('100%').height(48).alignItems(VerticalAlign.Center)
          }.width('100%').backgroundColor('#FFFFFF').borderRadius(18).padding({ left: 16, right: 16 }).margin({ top: 16 })

          Button(this.l2Editing ? t('取消修改') : t('修改口令')).width('100%').height(48).borderRadius(24).margin({ top: 20 })
            .onClick(() => { this.l2Editing = !this.l2Editing; })
          if (this.l2Editing) {
            TextInput({ placeholder: t('新口令（至少 10 位）'), text: $$this.l2NewPass })
              .type(InputType.Password).onChange((v: string) => { this.l2NewPass = v; })
              .width('100%').height(44).margin({ top: 12 }).backgroundColor('#FFFFFF').borderRadius(12)
            Button(t('确认修改')).width('100%').height(48).borderRadius(24).margin({ top: 10 })
              .onClick(() => { this.changeL2Pass(); this.l2Editing = false; })
          }
          if (this.l2Error.length > 0) {
            Text(this.l2Error).fontSize(12).fontColor('#E84026').width('100%').margin({ top: 8 })
          }
          Text(t('关闭 L2')).fontSize(15).fontColor('#E84026').width('100%').textAlign(TextAlign.Center).margin({ top: 16 })
            .onClick(() => {
              this.openDialog(t('关闭隐私口令（L2）？'), t('关闭前需要输入当前口令。关闭后请重新写入系统云备份（无口令不会生成新的加密备份容器）。'), t('继续'), 'l2_disable', true);
            })
          if (this.l2CloseAsk) {
            TextInput({ placeholder: t('当前口令'), text: $$this.l2Pass })
              .type(InputType.Password).onChange((v: string) => { this.l2Pass = v; })
              .width('100%').height(44).margin({ top: 10 }).backgroundColor('#FFFFFF').borderRadius(12)
            Button(t('确认关闭')).width('100%').height(44).margin({ top: 8 })
              .onClick(() => { this.disableL2(); })
          }
          Text(t('修改口令后，旧恢复码作废。关闭 L2 前需要输入当前口令；关闭后请重新写入系统云备份（无口令不会生成新的加密备份容器）。'))
            .fontSize(12).fontColor('#8A9099').width('100%').margin({ top: 16 })
        }.width('100%').padding(16).alignItems(HorizontalAlign.Start)
      }
    }.width('100%').height('100%').backgroundColor('#F1F3F5')
  }

  @Builder
  transferView() {
    Column() {
      Row() {
        Image($r('app.media.ic_back')).width(24).height(24)
          .onClick(() => { this.closeTransfer(); })
        Text(t('转移账户')).fontSize(20).fontWeight(FontWeight.Medium).fontColor('#182431').margin({ left: 12 })
      }.width('100%').padding({ left: 16, right: 16, top: 10, bottom: 6 }).height(56).alignItems(VerticalAlign.Center)

      if (this.transferUris.length === 0) {
        Column() {
          Text(t('没有可转移的条目')).fontSize(15).fontColor('#5E6670')
        }.layoutWeight(1).justifyContent(FlexAlign.Center)
      } else {
        Column() {
          Row() {
            Text(t('已禁止截屏与录屏')).fontSize(12).fontColor('#0A59F7').padding({ left: 10, right: 10, top: 5, bottom: 5 })
              .backgroundColor('#E7F0FF').borderRadius(13)
            if (this.antiPeepEnabled) {
              Text(t('防窥保护已开启')).fontSize(12).fontColor('#0A59F7').margin({ left: 8 })
                .padding({ left: 10, right: 10, top: 5, bottom: 5 }).backgroundColor('#E7F0FF').borderRadius(13)
            }
          }.width('100%').justifyContent(FlexAlign.Center).margin({ bottom: 6 })

          Text(t('用新设备扫描下方二维码')).fontSize(13).fontColor('#5E6670')

          Column() {
            QRCode(this.transferUris[this.transferIdx]).width(220).height(220)
          }.backgroundColor('#FFFFFF').borderRadius(18).padding(16).margin({ top: 14 })

          Text(t('第 {0} / {1} 个二维码 · 共 {2} 个条目', this.transferIdx + 1, this.transferUris.length, this.items.length - this.transferSkipped))
            .fontSize(12).fontColor('#8A9099').margin({ top: 16 })

          if (this.transferIdx + 1 < this.transferUris.length) {
            Button(t('下一个二维码')).width(200).height(40).margin({ top: 10 })
              .onClick(() => { this.transferIdx = this.transferIdx + 1; })
          }

          Text(t('导入后请在新旧设备上核对同一账户的验证码是否一致；不一致则该条目迁移失败。'))
            .fontSize(12).fontColor('#5E6670').margin({ top: 12 }).padding({ left: 24, right: 24 }).textAlign(TextAlign.Center)
          Text(t('二维码包含明文密钥；离开本页立即失效。')).fontSize(12).fontColor('#8A9099').margin({ top: 10 })
        }.layoutWeight(1)

        Button(t('关闭')).width('92%').height(48).borderRadius(24).fontSize(17).fontWeight(FontWeight.Medium)
          .margin({ bottom: 16 }).onClick(() => { this.closeTransfer(); })
      }
    }.width('100%').height('100%').backgroundColor('#F1F3F5')
  }

  onBackPress(): boolean {
    if (this.plusMenuOpen) {
      this.plusMenuOpen = false;
      return true;
    }
    if (this.dlgOpen) {
      this.dlgOpen = false;
      return true;
    }
    if (this.sortMode) {
      this.sortMode = false;
      this.sortDraft = [];
      return true;
    }
    if (this.searchOpen) {
      this.searchOpen = false;
      this.query = '';
      return true;
    }
    if (this.locked) {
      return this.handleExitBack();
    }
    if (this.page === 'transfer') {
      this.closeTransfer();
      return true;
    }
    if (this.page === 'backup' || this.page === 'about') {
      this.page = 'settings';
      return true;
    }
    if (this.page === 'l2') {
      if (this.l2Recovery.length > 0) {
        this.ackRecovery(true);
      } else {
        this.page = 'settings';
      }
      return true;
    }
    if (this.page === 'add' || this.page === 'detail') {
      this.page = 'vault';
      return true;
    }
    if (this.page === 'itemMore') {
      this.page = 'detail';
      return true;
    }
    if (this.page === 'otpQr') {
      this.singleUri = '';
      this.page = 'detail';
      return true;
    }
    if (this.page === 'settings') {
      this.page = 'vault';
      return true;
    }
    return this.handleExitBack();
  }

  private handleExitBack(): boolean {
    const now = Date.now();
    if (now - this.lastBackPressed < 2000) {
      this.lastBackPressed = 0;
      return false;
    }
    this.lastBackPressed = now;
    promptAction.showToast({ message: t('再按一次退出应用') });
    return true;
  }

  build() {
    Stack() {
      Column() {
        if (this.locked) {
          this.gateView()
        } else if (this.page === 'vault') {
          this.vaultView()
        } else if (this.page === 'detail') {
          this.detailView()
        } else if (this.page === 'itemMore') {
          this.itemMoreView()
        } else if (this.page === 'add') {
          this.addView()
        } else if (this.page === 'l2') {
          this.l2View()
        } else if (this.page === 'transfer') {
          this.transferView()
        } else if (this.page === 'backup') {
          this.backupView()
        } else if (this.page === 'otpQr') {
          this.otpQrView()
        } else if (this.page === 'about') {
          this.aboutView()
        } else {
          this.settingsView()
        }
      }.width('100%').height('100%')

      if (this.plusMenuOpen && !this.locked && this.page === 'vault') {
        Column() {
          this.plusMenuPanel()
        }
        .width('100%').height('100%').alignItems(HorizontalAlign.End)
        .onClick(() => { this.plusMenuOpen = false; })
      }

      if (this.dlgOpen && !this.locked) {
        Column() {
          Column() {
            Text(this.dlgTitle).fontSize(18).fontWeight(FontWeight.Medium).fontColor('#182431')
              .width('100%').textAlign(TextAlign.Start)
            Text(this.dlgMessage).fontSize(14).fontColor('#5E6670').lineHeight(22)
              .width('100%').textAlign(TextAlign.Start).margin({ top: 12 })
            Row() {
              Button(t('取消')).layoutWeight(1).height(42).backgroundColor('#F1F3F5').fontColor('#182431')
                .onClick(() => { this.dlgOpen = false; })
              Button(this.dlgConfirm).layoutWeight(1).height(42).margin({ left: 12 })
                .backgroundColor(this.dlgDanger ? '#E84026' : '#0A59F7').fontColor('#FFFFFF')
                .onClick(() => { this.runDialogAction(); })
            }.width('100%').margin({ top: 20 })
          }
          .width('86%').padding(24).backgroundColor('#FFFFFF').borderRadius(20).alignItems(HorizontalAlign.Start)
        }
        .width('100%').height('100%').justifyContent(FlexAlign.Center).alignItems(HorizontalAlign.Center)
        .backgroundColor('#66000000')
      }

      if (!this.locked && this.antiPeepHidden) {
        Column() {
          Text(t('检测到有人注视屏幕')).fontSize(18).fontWeight(FontWeight.Medium).fontColor('#182431')
          Text(t('二维码已隐藏，请确认安全后再查看。')).fontSize(13).fontColor('#5E6670').margin({ top: 8 })
        }.width('100%').height('100%').justifyContent(FlexAlign.Center).backgroundColor('#F1F3F5')
      }
    }.width('100%').height('100%')
  }
}

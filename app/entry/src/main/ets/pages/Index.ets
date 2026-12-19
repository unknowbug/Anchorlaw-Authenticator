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
import { StubCloudTransport, CloudTransport } from '../service/cloud-transport';
import { HttpCloudTransport } from '../service/cloud-http';
import { loginWithHuaweiID } from '../service/huawei-account';
import { BackupController } from '../service/backup-controller';

// 云端操作身份验证：false = 仅 PIN（D46，默认）；true 仅用于临时验证
const DEV_CLOUD_AUTH_ALL = false;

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
          Text('秒').fontSize(12).fontColor('#5E6670')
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
  @State accountLoginBusy: boolean = false;
  @State antiPeepHidden: boolean = false;
  @State superPrivacyOn: boolean = false;
  @State searchOpen: boolean = false;
  @State query: string = '';
  @State sortMode: boolean = false;
  @State sortDraft: TotpItem[] = [];
  @State cloudMeta: string = '未查询';
  @State cloudBusy: boolean = false;
  @StorageLink('aa.lockSignal') @Watch('onLockSignal') lockSignal: number = 0;
  @StorageLink('aa.fgSignal') @Watch('onFgSignal') fgSignal: number = 0;
  @State l2NewPass: string = '';
  @State l2RecoveryInput: string = '';
  @State cloudL2Pending: boolean = false;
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
  private devAccount: string = '';
  private antiPeep: AntiPeepMonitor = new AntiPeepMonitor();
  private superPriv: SuperPrivacyMonitor = new SuperPrivacyMonitor();
  private backup: BackupController | null = null;
  private graceTimer: number = -1;
  private pendingLockAt: number = 0;
  private batchSeen: Map<number, number[]> = new Map();
  private pendingMigration: MigrationItem[] = [];
  private pendingBatchId: number = 0;
  private pendingBatchIndex: number = 0;
  private timer: number = -1;

  aboutToAppear(): void {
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
      this.gateError = '本机数据读取失败，已锁定';
      promptAction.showToast({ message: '本机数据读取失败，已锁定' });
      return;
    }
    this.vaultId = await this.store.getOrCreateVaultId();
    this.deviceId = await this.store.getOrCreateDeviceId();
    this.devAccount = await this.store.getOrCreateDevOpenid();
    if (this.keys !== null) {
      this.l2 = new L2Service(getContext(this) as common.UIAbilityContext, this.keys, this.vaultId);
      try {
        const st = await this.l2.loadState();
        this.l2Enabled = st !== null;
      } catch (e) {
        this.l2Enabled = false;
        promptAction.showToast({ message: 'L2 状态读取失败' });
      }
      const ctx2 = getContext(this) as common.UIAbilityContext;
      let transport: CloudTransport = new StubCloudTransport(ctx2);
      const apiBase = await this.store.getApiBase();
      if (apiBase.length > 0) {
        const httpT = new HttpCloudTransport(apiBase);
        await httpT.loadSession(ctx2);
        transport = httpT;
      }
      this.backup = new BackupController(ctx2, this.store, this.l2, transport, this.vaultId, this.deviceId);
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
        this.gateError = '当前设备没有可用的认证方式';
        hilog.warn(0x0000, 'AAAuth', 'no auth available, types=%{public}d', types.length);
        return;
      }
      const challenge = await randomBytes(32);
      const param: userAuth.AuthParam = {
        challenge: challenge,
        authType: types,
        authTrustLevel: level,
      };
      const widget: userAuth.WidgetParam = { title: '验证身份' };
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
            this.gateError = '验证已取消，请重试';
          } else {
            this.gateError = '验证未完成，请重试';
          }
        },
      };
      inst.on('result', callback);
      inst.start();
    } catch (e) {
      this.gateBusy = false;
      this.gateError = '验证未完成，请重试';
    }
  }

  private async addItem(): Promise<void> {
    this.formError = '';
    const periodNum = Number(this.fPeriod);
    if (!Number.isInteger(periodNum) || periodNum < 15 || periodNum > 120) {
      this.formError = '周期需为 15–120 之间的整数';
      return;
    }
    if (this.fDigits !== 6 && this.fDigits !== 8) {
      this.formError = '仅支持 6 或 8 位验证码';
      return;
    }
    const secret = this.fSecret.replace(/\s/g, '').toUpperCase();
    try {
      const bytes = decodeBase32(secret);
      if (bytes.length < 1 || bytes.length > 64) {
        this.formError = '密钥格式不正确（应为 Base32）';
        return;
      }
    } catch (e) {
      this.formError = '密钥格式不正确（应为 Base32）';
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
        this.formError = '保存失败：' + (e as Error).message;
        promptAction.showToast({ message: '保存失败' });
        return;
      }
    }
    this.items = next;
    this.fIssuer = '';
    this.fAccount = '';
    this.fSecret = '';
    this.page = 'vault';
    await this.refreshCodes();
    promptAction.showToast({ message: '已添加' });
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
      promptAction.showToast({ message: '已复制，30 秒后自动清空' });
      setTimeout(() => { this.clearClipboardIfSame(code); }, 30000);
    } catch (e) {
      promptAction.showToast({ message: '复制失败' });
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
        promptAction.showToast({ message: '未识别到二维码' });
        return;
      }
      await this.handleScanText(results[0].originalValue);
    } catch (e) {
      promptAction.showToast({ message: '相册识别失败' });
    }
  }

  private async handleScanText(text: string): Promise<void> {
    try {
      if (text.startsWith('otpauth-migration://')) {
        const dec = parseMigrationUri(text);
        const seen = this.batchSeen.get(dec.batchId);
        if (seen !== undefined && seen.indexOf(dec.batchIndex) >= 0) {
          promptAction.showToast({ message: '该二维码已导入' });
          return;
        }
        if (dec.items.length === 0) {
          promptAction.showToast({ message: '没有可导入的条目' });
          return;
        }
        let skipText = '';
        for (const sk of dec.skipped) {
          skipText += '\n跳过 ' + sk.count.toString() + ' 个（' + sk.reason + '）';
        }
        this.pendingMigration = dec.items;
        this.pendingBatchId = dec.batchId;
        this.pendingBatchIndex = dec.batchIndex;
        this.openDialog('导入转移账户',
          '第 ' + (dec.batchIndex + 1).toString() + ' / ' + dec.batchSize.toString() + ' 个二维码 · 扫描到 ' + dec.items.length.toString() + ' 个条目' + skipText + '，是否导入？',
          '导入', 'import_migration', false);
      } else if (text.startsWith('otpauth://')) {
        const p = parseOtpAuthUri(text);
        await this.addFromOtpAuth(p);
        promptAction.showToast({ message: '已添加' });
      } else {
        promptAction.showToast({ message: '无法识别的二维码' });
      }
    } catch (e) {
      promptAction.showToast({ message: '无法导入：' + (e as Error).message });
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
    promptAction.showToast({ message: '已导入 ' + added.toString() + ' 个条目' });
  }

  private async onUnlocked(): Promise<void> {
    const ctx = getContext(this) as common.UIAbilityContext;
    const ok = await SystemSecurity.setPrivacyMode(ctx, true);
    if (!ok) {
      this.locked = true;
      this.gateError = '无法开启隐私保护模式，已保持锁定';
      return;
    }
    await this.loadVaultData();
    this.antiPeepEnabled = await this.antiPeep.start((hidden: boolean) => { this.antiPeepHidden = hidden; });
    await this.superPriv.start((on: boolean) => { this.superPrivacyOn = on; });
    hilog.info(0x0000, 'AASec', 'antiPeep=%{public}s superPrivacy=%{public}s', this.antiPeepEnabled ? 'on' : 'off', this.superPrivacyOn ? 'on' : 'off');
    await this.checkCloudOnUnlock();
  }

  private async checkCloudOnUnlock(): Promise<void> {
    if (this.backup === null) return;
    // 只在首次（新设备/首次登录本账号）做一次云端一致性检查；之后解锁不再弹窗。
    if (this.settings.cloudCheckDone) return;
    const m = await this.backup.getMeta(this.devOpenid());
    this.settings.cloudCheckDone = true;
    if (this.store !== null) await this.store.saveSettings(this.settings);
    if (m === null) return;
    if (this.items.length === 0) {
      if (m.tier === 'L2' && !this.l2Unlocked) {
        this.cloudL2Pending = true;
        this.l2Error = '';
        this.page = 'l2';
        promptAction.showToast({ message: '云端有 L2 备份：请输入隐私口令解锁并恢复' });
        return;
      }
      await this.doRestore();
    } else {
      this.openDialog('本机与云端都有数据',
        '本机：' + this.items.length.toString() + ' 个条目\n云端：' + m.itemCount.toString() + ' 个条目（' + m.tier + '）\n\n不会自动合并或覆盖。请选择如何处理：',
        '用云端覆盖', 'restore_overwrite', true);
    }
  }

  private cloudAuthTypes(): userAuth.UserAuthType[] {
    if (DEV_CLOUD_AUTH_ALL) return this.chooseAuthTypes();
    return [userAuth.UserAuthType.PIN];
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
      if (!ok) { promptAction.showToast({ message: '当前设备没有可用的认证方式' }); return; }
      const challenge = await randomBytes(32);
      const param: userAuth.AuthParam = { challenge: challenge, authType: types, authTrustLevel: level };
      const inst = userAuth.getUserAuthInstance(param, { title: '验证身份' });
      const cb: userAuth.IAuthCallback = {
        onResult: (res: userAuth.UserAuthResult): void => {
          if (res.result === userAuth.UserAuthResultCode.SUCCESS) {
            action();
          } else {
            promptAction.showToast({ message: '验证未完成' });
          }
        },
      };
      inst.on('result', cb);
      inst.start();
    } catch (e) {
      promptAction.showToast({ message: '验证未完成' });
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
    this.cloudL2Pending = false;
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
      Text('AA验证器').fontSize(26).fontWeight(FontWeight.Bold).fontColor('#182431').margin({ top: 38 })
      Text('需要验证身份后才能查看验证码').fontSize(15).fontColor('#5E6670').margin({ top: 8 })
      Button(this.gateBusy ? '验证中…' : '验证身份')
        .width(280).height(48).margin({ top: 56 }).fontSize(17).fontWeight(FontWeight.Medium)
        .borderRadius(24)
        .enabled(!this.gateBusy)
        .onClick(() => { this.startAuth(); })
      if (this.gateError.length > 0) {
        Text(this.gateError).fontSize(13).fontColor('#E84026').margin({ top: 16 })
      }
      Text('重新检测认证方式').fontSize(14).fontColor('#0A59F7').margin({ top: 26 })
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
          Text(it.issuer.length > 0 ? it.issuer : '(未命名)').fontSize(17).fontWeight(FontWeight.Medium).fontColor('#182431')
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

  @Builder
  tabBar(active: number) {
    Row() {
      Column() {
        Image(active === 0 ? $r('app.media.ic_key_brand') : $r('app.media.ic_key_gray')).width(24).height(24)
        Text('验证码').fontSize(11).fontColor(active === 0 ? '#0A59F7' : '#8A9099').margin({ top: 2 })
      }.layoutWeight(1).height('100%').justifyContent(FlexAlign.Center)
      .onClick(() => { this.page = 'vault'; })
      Column() {
        Image(active === 1 ? $r('app.media.ic_gear_brand') : $r('app.media.ic_gear_gray')).width(24).height(24)
        Text('设置').fontSize(11).fontColor(active === 1 ? '#0A59F7' : '#8A9099').margin({ top: 2 })
      }.layoutWeight(1).height('100%').justifyContent(FlexAlign.Center)
      .onClick(() => { this.page = 'settings'; })
    }.width('100%').height(72).backgroundColor('#FFFFFF').border({ width: { top: 0.5 }, color: '#E5E7EA' })
  }

  @Builder
  plusMenuPanel() {
    Column() {
      Row() {
        Image($r('app.media.ic_qr')).width(20).height(20)
        Text('扫描二维码').fontSize(15).fontColor('#182431').margin({ left: 12 })
      }.width('100%').height(46).alignItems(VerticalAlign.Center)
      .onClick(() => {
        this.plusMenuOpen = false;
        if (this.superPrivacyOn) {
          promptAction.showToast({ message: '超级隐私模式已开启：相机不可用' });
        } else {
          this.scanQr();
        }
      })
      Row() {
        Image($r('app.media.ic_pencil')).width(20).height(20)
        Text('手动输入密钥').fontSize(15).fontColor('#182431').margin({ left: 12 })
      }.width('100%').height(46).alignItems(VerticalAlign.Center)
      .onClick(() => { this.plusMenuOpen = false; this.formError = ''; this.page = 'add'; })
      Row() {
        Image($r('app.media.ic_photo')).width(20).height(20)
        Text('从相册选择').fontSize(15).fontColor('#182431').margin({ left: 12 })
      }.width('100%').height(46).alignItems(VerticalAlign.Center)
      .onClick(() => { this.plusMenuOpen = false; this.pickAlbumQr(); })
      Divider().color('#E5E7EA').margin({ top: 2, bottom: 2 })
      Row() {
        Text('显示一次性密码').fontSize(15).fontColor('#182431')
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
        Text('验证码').fontSize(28).fontWeight(FontWeight.Bold).fontColor('#182431')
        Blank()
        Image($r('app.media.ic_sort')).width(22).height(22)
          .onClick(() => { this.enterSort(); })
        Image($r('app.media.ic_search')).width(22).height(22).margin({ left: 20 })
          .onClick(() => { this.searchOpen = !this.searchOpen; if (!this.searchOpen) this.query = ''; })
        Image($r('app.media.ic_plus')).width(22).height(22).margin({ left: 20 })
          .onClick(() => { this.plusMenuOpen = !this.plusMenuOpen; })
      }.width('100%').padding({ left: 20, right: 20, top: 16, bottom: 10 }).alignItems(VerticalAlign.Center)

      if (this.searchOpen) {
        TextInput({ placeholder: '搜索发行方或账号', text: $$this.query })
          .onChange((v: string) => { this.query = v; })
          .width('92%').height(40).margin({ bottom: 6 })
      }

      if (this.sortMode) {
        Row() {
          Text('排序').fontSize(13).fontColor('#8A9099').layoutWeight(1)
          Button('完成').fontSize(13).height(32).onClick(() => { this.finishSort(); })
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
                  Text(it.issuer.length > 0 ? it.issuer : '(未命名)').fontSize(16).fontWeight(FontWeight.Medium).fontColor('#182431')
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
          Text('还没有验证码').fontSize(18).fontWeight(FontWeight.Medium).fontColor('#182431')
          Text('扫码或手动输入密钥').fontSize(13).fontColor('#5E6670').margin({ top: 8 })
          Button('手动输入密钥').width(200).margin({ top: 20 }).onClick(() => { this.page = 'add'; })
        }.width('100%').layoutWeight(1).justifyContent(FlexAlign.Center)
      } else if (this.visibleItems().length === 0) {
        Column() {
          Text('没有匹配「' + this.query + '」的条目').fontSize(14).fontColor('#5E6670')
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
          Text(this.selectedItem()!.issuer.length > 0 ? this.selectedItem()!.issuer : '(未命名)')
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
          Text('点击复制验证码').fontSize(12).fontColor('#8A9099').margin({ top: 8 })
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
        Text('条目设置').fontSize(20).fontWeight(FontWeight.Medium).fontColor('#182431').margin({ left: 12 })
      }.width('100%').padding({ left: 16, right: 16, top: 10, bottom: 6 }).height(56).alignItems(VerticalAlign.Center)

      Column() {
        Row() {
          Text('删除条目').fontSize(16).fontColor('#E84026')
          Blank()
          Image($r('app.media.ic_chevron')).width(16).height(16)
        }.width('100%').height(56).padding({ left: 16, right: 16 }).alignItems(VerticalAlign.Center)
        .onClick(() => {
          this.openDialog('删除条目？', '删除后需重新添加或从备份恢复。', '删除', 'delete_item', true);
        })
      }.backgroundColor('#FFFFFF').borderRadius(18).margin({ left: 16, right: 16, top: 10 })

      Text('删除后需重新添加，或从备份恢复。').fontSize(12).fontColor('#8A9099').width('100%')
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
        Text('手动输入密钥').fontSize(20).fontWeight(FontWeight.Medium).fontColor('#182431').margin({ left: 12 })
      }.width('100%').padding({ left: 16, right: 16, top: 10, bottom: 6 }).height(56).alignItems(VerticalAlign.Center)

      Scroll() {
        Column() {
          Text('发行方').fontSize(13).fontColor('#5E6670').width('100%')
          TextInput({ placeholder: '如 GitHub', text: $$this.fIssuer })
            .onChange((v: string) => { this.fIssuer = v; })
            .width('100%').height(44).margin({ top: 6 }).backgroundColor('#FFFFFF').borderRadius(12)
          Text('账号').fontSize(13).fontColor('#5E6670').width('100%').margin({ top: 14 })
          TextInput({ placeholder: '如 me@example.com', text: $$this.fAccount })
            .onChange((v: string) => { this.fAccount = v; })
            .width('100%').height(44).margin({ top: 6 }).backgroundColor('#FFFFFF').borderRadius(12)
          Text('密钥（Base32）').fontSize(13).fontColor('#5E6670').width('100%').margin({ top: 14 })
          TextInput({ placeholder: '如 JBSWY3DPEHPK3PXP', text: $$this.fSecret })
            .onChange((v: string) => { this.fSecret = v; })
            .width('100%').height(44).margin({ top: 6 }).backgroundColor('#FFFFFF').borderRadius(12).fontFamily('monospace')
          if (this.formError.length > 0) {
            Text(this.formError).fontSize(12).fontColor('#E84026').width('100%').margin({ top: 8 })
          }

          Row() {
            Text('高级').fontSize(14).fontColor('#5E6670')
            Blank()
            Image($r('app.media.ic_chevron')).width(16).height(16)
          }.width('100%').margin({ top: 16 }).height(28).alignItems(VerticalAlign.Center)

          Text('算法').fontSize(13).fontColor('#5E6670').width('100%').margin({ top: 8 })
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

          Text('位数').fontSize(13).fontColor('#5E6670').width('100%').margin({ top: 12 })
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

          Text('周期（秒）').fontSize(13).fontColor('#5E6670').width('100%').margin({ top: 12 })
          TextInput({ placeholder: '30', text: $$this.fPeriod })
            .type(InputType.Number).onChange((v: string) => { this.fPeriod = v; })
            .width('100%').height(44).margin({ top: 6 }).backgroundColor('#FFFFFF').borderRadius(12)

          Text('密钥只保存在本机加密存储，不会上传明文。').fontSize(12).fontColor('#8A9099').width('100%').margin({ top: 14 })
        }.width('100%').padding({ left: 16, right: 16 })
      }.layoutWeight(1)

      Button('添加').width('92%').height(48).borderRadius(24).fontSize(17).fontWeight(FontWeight.Medium).margin({ bottom: 16 })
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

  private backupTimeLabel(): string {
    if (this.settings.lastBackupAt <= 0) return '未备份';
    const d = new Date(this.settings.lastBackupAt);
    const pad = (n: number): string => n < 10 ? '0' + n.toString() : n.toString();
    return '上次成功 ' + pad(d.getMonth() + 1) + '-' + pad(d.getDate()) + ' ' + pad(d.getHours()) + ':' + pad(d.getMinutes());
  }

  @Builder
  settingsView() {
    Column() {
      Row() {
        Text('设置').fontSize(28).fontWeight(FontWeight.Bold).fontColor('#182431')
      }.width('100%').padding({ left: 20, top: 16, bottom: 10 })

      Scroll() {
        Column() {
          Column() {
            this.settingsRow('华为账号', this.settings.lastAccountOpenid.length > 0 ? '已登录' : '未绑定', () => { this.page = 'backup'; this.refreshBackupMeta(); })
            Divider().color('#E5E7EA').margin({ left: 16, right: 16 })
            this.settingsRow('备份与恢复', this.backupTimeLabel(), () => { this.page = 'backup'; this.refreshBackupMeta(); })
            Divider().color('#E5E7EA').margin({ left: 16, right: 16 })
            this.settingsRow('转移账户', '', () => { this.buildTransfer(); })
          }.backgroundColor('#FFFFFF').borderRadius(18).margin({ left: 16, right: 16 })

          Text('安全').fontSize(13).fontColor('#8A9099').width('100%').padding({ left: 20, top: 18, bottom: 6 })
          Column() {
            this.settingsRow('隐私口令（L2）', this.l2Enabled ? '已开启' : '未设置', () => { this.l2Error = ''; this.l2Recovery = ''; this.page = 'l2'; })
            Divider().color('#E5E7EA').margin({ left: 16, right: 16 })
            this.settingsRow('免重复认证', this.settings.graceSeconds === 0 ? '关闭' : this.settings.graceSeconds.toString() + ' 秒', () => { this.cycleGrace(); })
          }.backgroundColor('#FFFFFF').borderRadius(18).margin({ left: 16, right: 16 })

          Text('其他').fontSize(13).fontColor('#8A9099').width('100%').padding({ left: 20, top: 18, bottom: 6 })
          Column() {
            this.settingsRow('关于验证器', '1.0.0 (1)', () => { this.page = 'about'; })
            Divider().color('#E5E7EA').margin({ left: 16, right: 16 })
            this.settingsRow('隐私政策', '', () => { this.page = 'about'; })
          }.backgroundColor('#FFFFFF').borderRadius(18).margin({ left: 16, right: 16 })

          Text('建议在系统设置中开启防窥保护（设置 > 隐私和安全 > 防窥保护）。开启超级隐私模式后，相机不可用，无法扫描二维码添加 2FA 条目；可改用手动输入或从相册选择。')
            .fontSize(12).fontColor('#8A9099').lineHeight(18).width('100%').padding({ left: 20, right: 20, top: 20 })
          Text('清空本机数据').fontSize(15).fontColor('#E84026').width('100%').textAlign(TextAlign.Center)
            .padding({ top: 14, bottom: 14 })
            .onClick(() => {
              this.openDialog('清空本机数据？', '将删除本机全部验证码条目与本地密钥。云端备份不受影响。此操作无法撤销。', '清空', 'clear_local', true);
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
        Text('单条二维码').fontSize(20).fontWeight(FontWeight.Medium).fontColor('#182431').margin({ left: 12 })
      }.width('100%').padding({ left: 8, right: 8, top: 8 }).height(64).alignItems(VerticalAlign.Center)
      Column() {
        Text('用其他验证器（如 Microsoft Authenticator）扫描添加这一条').fontSize(13).fontColor('#5E6670')
        QRCode(this.singleUri).width(220).height(220).margin({ top: 16 })
        Text('二维码包含明文密钥；离开本页立即失效。').fontSize(12).fontColor('#8A9099').margin({ top: 16 })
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
      promptAction.showToast({ message: '已跳过 ' + res.skipped.toString() + ' 个超长或非法条目' });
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
    this.settings.cloudCheckDone = true;
    if (this.store !== null) await this.store.saveSettings(this.settings);
    this.page = 'vault';
    promptAction.showToast({ message: '已清空本机数据' });
  }

  private devOpenid(): string {
    return this.settings.lastAccountOpenid.length > 0 ? this.settings.lastAccountOpenid : this.devAccount;
  }

  private maskOpenid(): string {
    const o = this.settings.lastAccountOpenid;
    if (o.length <= 8) return o;
    return o.substring(0, 4) + '****' + o.substring(o.length - 4);
  }

  private async loginHuaweiAccount(): Promise<void> {
    if (this.accountLoginBusy) return;
    this.accountLoginBusy = true;
    try {
      const state = 'aa-' + Date.now().toString();
      const info = await loginWithHuaweiID(getContext(this) as common.UIAbilityContext, state);
      this.settings.lastAccountOpenid = info.openid;
      this.settings.cloudCheckDone = false;
      if (this.store !== null) await this.store.saveSettings(this.settings);
      const apiBase = this.store !== null ? await this.store.getApiBase() : '';
      if (apiBase.length > 0 && info.authCode.length > 0) {
        const http = new HttpCloudTransport(apiBase);
        await http.loadSession(getContext(this) as common.UIAbilityContext);
        await http.exchange(info.authCode, info.state, '');
      }
      promptAction.showToast({ message: '华为账号已登录' });
      await this.refreshBackupMeta();
      await this.checkCloudOnUnlock();
    } catch (e) {
      promptAction.showToast({ message: '登录失败：' + (e as Error).message });
    }
    this.accountLoginBusy = false;
  }

  private async logoutHuaweiAccount(): Promise<void> {
    const apiBase = this.store !== null ? await this.store.getApiBase() : '';
    if (apiBase.length > 0) {
      try {
        const http = new HttpCloudTransport(apiBase);
        await http.loadSession(getContext(this) as common.UIAbilityContext);
        await http.logout();
      } catch (e) {
        // ignore
      }
    }
    this.settings.lastAccountOpenid = '';
    if (this.store !== null) await this.store.saveSettings(this.settings);
    await this.refreshBackupMeta();
    promptAction.showToast({ message: '已退出华为账号（本机条目保留）' });
  }

  private async refreshBackupMeta(): Promise<void> {
    if (this.backup === null) return;
    const m = await this.backup.getMeta(this.devOpenid());
    if (m === null) {
      this.cloudMeta = '云端无备份';
    } else {
      this.cloudMeta = '云端备份：' + m.tier + ' · ' + m.itemCount.toString() + ' 个条目 · v' + m.version.toString();
    }
  }

  private errText(m: string): string {
    if (m === 'L2_LOCKED') return '请先在 L2 页面输入口令解锁';
    if (m === 'NO_BACKUP') return '云端没有备份';
    if (m === 'BACKUP_EXISTS') return '云端已存在备份';
    if (m === 'NO_L2_BACKUP') return '云端没有 L2 备份';
    if (m === 'TIER_MISMATCH') return '备份类型不匹配';
    if (m === 'VAULT_ID_MISMATCH') return '备份不属于当前账户';
    if (m === 'INVALID_BODY') return '备份数据无效';
    if (m === 'UNSUPPORTED_FORMAT') return '备份格式不受支持';
    return m;
  }

  private async doUpload(overwrite: boolean): Promise<void> {
    if (this.backup === null || this.cloudBusy) return;
    this.cloudBusy = true;
    try {
      const tier = await this.backup.upload(this.devOpenid(), overwrite);
      this.settings.lastBackupAt = Date.now();
      if (this.store !== null) await this.store.saveSettings(this.settings);
      promptAction.showToast({ message: '已上传备份（' + tier + '）' });
    } catch (e) {
      const m = (e as Error).message;
      promptAction.showToast({ message: '上传失败：' + this.errText(m) });
    }
    this.cloudBusy = false;
    await this.refreshBackupMeta();
  }

  private async doRestore(): Promise<void> {
    if (this.backup === null || this.cloudBusy) return;
    this.cloudBusy = true;
    try {
      const n = await this.backup.restore(this.devOpenid());
      this.vaultId = await this.store!.getOrCreateVaultId();
      this.items = await this.store!.loadItems();
      await this.refreshCodes();
      promptAction.showToast({ message: '已恢复 ' + n.toString() + ' 个条目' });
    } catch (e) {
      const m = (e as Error).message;
      promptAction.showToast({ message: '恢复失败：' + this.errText(m) });
    }
    this.cloudBusy = false;
  }

  private async doDeleteCloud(): Promise<void> {
    if (this.backup === null) return;
    try {
      await this.backup.deleteCloud(this.devOpenid());
      promptAction.showToast({ message: '已删除云端备份' });
    } catch (e) {
      promptAction.showToast({ message: '删除失败' });
    }
    await this.refreshBackupMeta();
  }

  private cloudMetaShort(): string {
    if (this.cloudMeta === '未查询') return '—';
    if (this.cloudMeta === '云端无备份') return '无备份';
    if (this.cloudMeta.indexOf('云端备份：') === 0) return this.cloudMeta.substring(5);
    return this.cloudMeta;
  }

  @Builder
  backupView() {
    Column() {
      Row() {
        Image($r('app.media.ic_back')).width(24).height(24)
          .onClick(() => { this.page = 'settings'; })
        Text('备份与恢复').fontSize(20).fontWeight(FontWeight.Medium).fontColor('#182431').margin({ left: 12 })
      }.width('100%').padding({ left: 16, right: 16, top: 10, bottom: 6 }).height(56).alignItems(VerticalAlign.Center)

      Scroll() {
        Column() {
          Text('华为账号').fontSize(13).fontColor('#8A9099').width('100%').padding({ left: 20, top: 8, bottom: 6 })
          Column() {
            if (this.settings.lastAccountOpenid.length > 0) {
              Row() {
                Column() {
                  Text('已登录').fontSize(16).fontWeight(FontWeight.Medium).fontColor('#182431')
                  Text('退出登录').fontSize(12).fontColor('#0A59F7').margin({ top: 2 })
                    .onClick(() => { this.logoutHuaweiAccount(); })
                }.alignItems(HorizontalAlign.Start).layoutWeight(1)
                Text(this.maskOpenid()).fontSize(13).fontColor('#5E6670')
              }.width('100%').height(68).alignItems(VerticalAlign.Center)
            } else {
              Row() {
                Text('未登录').fontSize(16).fontWeight(FontWeight.Medium).fontColor('#182431').layoutWeight(1)
                Button(this.accountLoginBusy ? '登录中…' : '登录华为账号').height(36).fontSize(14)
                  .enabled(!this.accountLoginBusy)
                  .onClick(() => { this.loginHuaweiAccount(); })
              }.width('100%').height(68).alignItems(VerticalAlign.Center)
            }
          }.backgroundColor('#FFFFFF').borderRadius(18).padding({ left: 16, right: 16 }).margin({ left: 16, right: 16 })

          Text('数据情况').fontSize(13).fontColor('#8A9099').width('100%').padding({ left: 20, top: 16, bottom: 6 })
          Column() {
            Row() {
              Text('本机条目').fontSize(15).fontColor('#182431')
              Blank()
              Text(this.items.length.toString() + ' 个').fontSize(13).fontColor('#8A9099')
            }.width('100%').height(44).alignItems(VerticalAlign.Center)
            Divider().color('#E5E7EA')
            Row() {
              Text('云端备份').fontSize(15).fontColor('#182431')
              Blank()
              Text(this.cloudMetaShort()).fontSize(13).fontColor('#8A9099')
            }.width('100%').height(44).alignItems(VerticalAlign.Center)
            Divider().color('#E5E7EA')
            Row() {
              Text('上次备份').fontSize(15).fontColor('#182431')
              Blank()
              Text(this.settings.lastBackupAt > 0 ? this.backupTimeLabel().replace('上次成功 ', '') : '—').fontSize(13).fontColor('#8A9099')
            }.width('100%').height(44).alignItems(VerticalAlign.Center)

            Button(this.cloudBusy ? '处理中…' : '上传备份').width('100%').height(48).borderRadius(24).fontSize(17).fontWeight(FontWeight.Medium)
              .margin({ top: 12 }).enabled(!this.cloudBusy)
              .onClick(() => {
                if (this.cloudMeta === '云端无备份') {
                  this.authThen(this.cloudAuthTypes(), () => { this.doUpload(false); });
                } else if (this.cloudMeta === '未查询') {
                  this.refreshBackupMeta().then(() => {
                    if (this.cloudMeta === '云端无备份') {
                      this.authThen(this.cloudAuthTypes(), () => { this.doUpload(false); });
                    } else {
                      this.openDialog('服务器上已存在备份', '覆盖后旧备份将被替换，且无法找回。是否覆盖？', '覆盖上传', 'upload_overwrite', true);
                    }
                  });
                } else {
                  this.openDialog('服务器上已存在备份', '覆盖后旧备份将被替换，且无法找回。是否覆盖？', '覆盖上传', 'upload_overwrite', true);
                }
              })
            Row() {
              Text('从云端恢复').fontSize(14).fontColor('#0A59F7').layoutWeight(1).textAlign(TextAlign.Center)
                .onClick(() => {
                  this.openDialog('用云端备份覆盖本机？', '本机现有条目将被删除并替换为云端的条目。此操作无法撤销。', '覆盖本机', 'restore_overwrite', true);
                })
              Text('删除云端备份').fontSize(14).fontColor('#E84026').layoutWeight(1).textAlign(TextAlign.Center)
                .onClick(() => {
                  this.openDialog('删除云端备份？', '将删除华为账号云端的备份。本机条目不受影响。删除后云端备份无法恢复。', '删除', 'delete_cloud', true);
                })
            }.width('100%').margin({ top: 12 })
          }.backgroundColor('#FFFFFF').borderRadius(18).padding({ left: 16, right: 16, top: 4, bottom: 14 }).margin({ left: 16, right: 16 })

          Text('不会自动上传。上传或恢复前都会先确认覆盖。仅当本机为空且已登录时自动下载云端备份。系统云备份只同步导出留痕。')
            .fontSize(12).fontColor('#8A9099').lineHeight(18).width('100%').padding({ left: 20, right: 20, top: 16 })
          Text('开发模拟云：当前使用本地存储模拟后端（未接入华为账号云端）。').fontSize(12).fontColor('#8A9099')
            .width('100%').padding({ left: 20, right: 20, top: 6 })
        }.width('100%')
      }.layoutWeight(1)
    }.width('100%').height('100%').backgroundColor('#F1F3F5')
  }

  private async cycleGrace(): Promise<void> {
    const seq = [0, 15, 30, 60];
    const idx = seq.indexOf(this.settings.graceSeconds);
    const next = seq[(idx + 1) % seq.length];
    this.settings.graceSeconds = next;
    if (this.store !== null) await this.store.saveSettings(this.settings);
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
    } else if (a === 'upload_overwrite') {
      this.authThen(this.cloudAuthTypes(), () => { this.doUpload(true); });
    } else if (a === 'restore_overwrite') {
      this.authThen(this.cloudAuthTypes(), () => { this.doRestore(); });
    } else if (a === 'delete_cloud') {
      this.authThen(this.cloudAuthTypes(), () => { this.doDeleteCloud(); });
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

  private confirmEnableL2(): void {
    this.openDialog('启用隐私口令（L2）？',
      '启用后，华为账号云空间的备份会用隐私口令再加密一层。\n恢复备份时，如果隐私口令遗失，将无法恢复云端备份中的 2FA 数据。\n恢复码可代替口令；恢复码也遗失则永久无法恢复。\n下次上传将覆盖云端现有备份并标记为 L2。',
      '继续', 'l2_enable', false);
  }

  private async enableL2(): Promise<void> {
    this.l2Error = '';
    if (this.l2Pass !== this.l2Pass2) { this.l2Error = '两次输入不一致'; return; }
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
      promptAction.showToast({ message: '已启用 L2；请手动上传备份覆盖云端' });
    } catch (e) {
      const msg = (e as Error).message;
      this.l2Error = msg.length > 0 ? msg : '启用失败';
    }
    this.l2Busy = false;
  }

  private async unlockL2(): Promise<void> {
    if (this.l2 === null) return;
    this.l2Busy = true;
    this.l2Error = '';
    const wait = await this.l2.getBackoffRemaining();
    if (wait > 0) {
      this.l2Error = '多次错误，请稍后再试（' + Math.ceil(wait / 1000).toString() + ' 秒）';
      this.l2Busy = false;
      return;
    }
    const ok = await this.l2.unlock(this.l2Pass);
    if (!ok) {
      const left = await this.l2.getBackoffRemaining();
      this.l2Error = left > 0 ? '多次错误，请稍后再试（' + Math.ceil(left / 1000).toString() + ' 秒）' : '口令错误';
    }
    this.l2Unlocked = ok;
    this.l2Pass = '';
    this.l2Busy = false;
  }

  private buildTransfer(): void {
    this.authThen([userAuth.UserAuthType.PIN], () => { this.buildTransferNow(); });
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
      promptAction.showToast({ message: '无法生成单条二维码' });
    }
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
      promptAction.showToast({ message: '口令已修改；云端旧备份仍由旧口令保护，请手动上传覆盖' });
    } catch (e) {
      const m = (e as Error).message;
      this.l2Error = m === 'L2_LOCKED' ? '请先解锁当前口令' : m;
    }
  }

  private async disableL2(): Promise<void> {
    if (this.l2 === null) return;
    if (this.l2Pass.length === 0) {
      this.l2Error = '请输入当前口令后再关闭 L2';
      promptAction.showToast({ message: '请输入当前口令后再关闭 L2' });
      return;
    }
    const okNow = await this.l2.unlock(this.l2Pass);
    if (!okNow) {
      this.l2Error = '口令错误';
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
    promptAction.showToast({ message: '已关闭 L2（之后上传为 L1）' });
  }

  private async unlockL2ByRecovery(): Promise<void> {
    if (this.l2 === null) return;
    this.l2Error = '';
    const ok = await this.l2.unlockWithRecovery(this.l2RecoveryInput);
    if (!ok) this.l2Error = '恢复码错误';
    this.l2Unlocked = ok;
    this.l2RecoveryInput = '';
  }

  private async ackRecoveryAndUpload(): Promise<void> {
    const ok = await SystemSecurity.setPrivacyMode(getContext(this) as common.UIAbilityContext, true);
    if (!ok) {
      promptAction.showToast({ message: '隐私保护模式未能恢复，已锁定' });
      this.lockNow();
      return;
    }
    this.l2Recovery = '';
    this.page = 'backup';
    await this.refreshBackupMeta();
    this.authThen(this.cloudAuthTypes(), () => { this.doUpload(true); });
  }

  private async ackRecovery(goSettings: boolean): Promise<void> {
    this.l2Recovery = '';
    const ok = await SystemSecurity.setPrivacyMode(getContext(this) as common.UIAbilityContext, true);
    if (!ok) {
      promptAction.showToast({ message: '隐私保护模式未能恢复，已锁定' });
      this.lockNow();
      return;
    }
    if (goSettings) this.page = 'settings';
  }

  private async unlockCloudL2ByRecovery(): Promise<void> {
    if (this.backup === null) return;
    this.l2Busy = true;
    this.l2Error = '';
    try {
      const ok = await this.backup.unlockL2FromCloudWithRecovery(this.devOpenid(), this.l2RecoveryInput);
      if (!ok) {
        this.l2Error = '恢复码错误';
      } else {
        this.l2Enabled = true;
        this.l2Unlocked = true;
        this.cloudL2Pending = false;
        this.settings.l2Enabled = true;
        if (this.store !== null) await this.store.saveSettings(this.settings);
        this.l2RecoveryInput = '';
        await this.doRestore();
        this.page = 'vault';
      }
    } catch (e) {
      this.l2Error = (e as Error).message === 'NO_L2_BACKUP' ? '云端没有 L2 备份' : '解锁失败';
    }
    this.l2Busy = false;
  }

  private async unlockCloudL2(): Promise<void> {
    if (this.backup === null) return;
    this.l2Busy = true;
    this.l2Error = '';
    try {
      const ok = await this.backup.unlockL2FromCloud(this.devOpenid(), this.l2Pass);
      if (!ok) {
        this.l2Error = '口令错误';
      } else {
        this.l2Enabled = true;
        this.l2Unlocked = true;
        this.cloudL2Pending = false;
        this.settings.l2Enabled = true;
        if (this.store !== null) await this.store.saveSettings(this.settings);
        this.l2Pass = '';
        await this.doRestore();
        this.page = 'vault';
      }
    } catch (e) {
      this.l2Error = (e as Error).message === 'NO_L2_BACKUP' ? '云端没有 L2 备份' : '解锁失败';
    }
    this.l2Busy = false;
  }

  @Builder
  aboutView() {
    Column() {
      Row() {
        Image($r('app.media.ic_back')).width(24).height(24)
          .onClick(() => { this.page = 'settings'; })
        Text('关于与隐私政策').fontSize(20).fontWeight(FontWeight.Medium).fontColor('#182431').margin({ left: 12 })
      }.width('100%').padding({ left: 8, right: 8, top: 8 }).height(64).alignItems(VerticalAlign.Center)
      Scroll() {
        Column() {
          Text('AA验证器 · Anchorlaw-Authenticator').fontSize(17).fontWeight(FontWeight.Medium).fontColor('#182431')
          Text('版本 1.0.0').fontSize(12).fontColor('#8A9099').margin({ top: 4, bottom: 16 })
          Text('本机数据').fontSize(14).fontWeight(FontWeight.Medium).fontColor('#182431')
          Text('验证码密钥加密保存在本机；不收集使用行为分析，不做广告追踪。').fontSize(12).fontColor('#5E6670').margin({ bottom: 12 })
          Text('华为账号云备份').fontSize(14).fontWeight(FontWeight.Medium).fontColor('#182431')
          Text('只在你手动点击「上传备份」时写入你的华为账号云空间。L1：密钥由服务端托管（服务端原则上可解密）；L2：整份云端备份用隐私口令再加密，服务端无法解密。').fontSize(12).fontColor('#5E6670').margin({ bottom: 12 })
          Text('系统云备份').fontSize(14).fontWeight(FontWeight.Medium).fontColor('#182431')
          Text('只同步导出留痕，不含验证码与密钥。').fontSize(12).fontColor('#5E6670').margin({ bottom: 12 })
          Text('权限').fontSize(14).fontWeight(FontWeight.Medium).fontColor('#182431')
          Text('PRIVACY_WINDOW（防截屏）；INTERNET / GET_NETWORK_INFO（云备份）。不使用相机权限，扫码由系统扫码界面完成。').fontSize(12).fontColor('#5E6670').margin({ bottom: 12 })
          Text('剪贴板').fontSize(14).fontWeight(FontWeight.Medium).fontColor('#182431')
          Text('复制验证码后 30 秒比对内容后主动清空；不写日志。').fontSize(12).fontColor('#5E6670')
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
        Text(this.l2Enabled ? '隐私口令（L2）' : '设置隐私口令').fontSize(20).fontWeight(FontWeight.Medium).fontColor('#182431').margin({ left: 12 })
      }.width('100%').padding({ left: 16, right: 16, top: 10, bottom: 6 }).height(56).alignItems(VerticalAlign.Center)

      if (this.l2Recovery.length > 0) {
        Column() {
          Text('恢复码 · 仅显示这一次').fontSize(17).fontWeight(FontWeight.Medium).fontColor('#182431')
          Text('请抄下并离线保存；恢复备份时若隐私口令与恢复码都已遗失，云端备份将无法恢复。')
            .fontSize(13).fontColor('#5E6670').margin({ top: 10 })
          Text('本页允许截屏保存。').fontSize(12).fontColor('#8A9099').margin({ top: 6 })
          Text(this.l2Recovery).fontSize(20).fontWeight(FontWeight.Medium).fontColor('#182431')
            .margin({ top: 24, bottom: 24 })
          Button('我已抄写并妥善保存').onClick(() => { this.ackRecovery(true); })
          Button('抄写后立即上传覆盖云端').backgroundColor('#E7F0FF').fontColor('#0A59F7').margin({ top: 10 })
            .onClick(() => { this.ackRecoveryAndUpload(); })
        }.width('100%').padding(24).alignItems(HorizontalAlign.Start)
      } else if (!this.l2Enabled && this.cloudL2Pending) {
        Column() {
          Text('云端存在 L2 加密备份。请输入当时的隐私口令解锁并恢复；成功后本机也将启用 L2。')
            .fontSize(13).fontColor('#5E6670')
          TextInput({ placeholder: '隐私口令', text: $$this.l2Pass })
            .type(InputType.Password).onChange((v: string) => { this.l2Pass = v; }).margin({ top: 16 })
          if (this.l2Error.length > 0) {
            Text(this.l2Error).fontSize(12).fontColor('#E84026').margin({ top: 8 })
          }
          Button(this.l2Busy ? '处理中…' : '解锁云端 L2 备份').width('100%').height(44).margin({ top: 16 })
            .enabled(!this.l2Busy).onClick(() => { this.unlockCloudL2(); })
          TextInput({ placeholder: '或输入 32 位恢复码', text: $$this.l2RecoveryInput })
            .onChange((v: string) => { this.l2RecoveryInput = v; }).width('100%').height(44).margin({ top: 10 }).backgroundColor('#FFFFFF').borderRadius(12)
          Button('用恢复码解锁云端备份').width('100%').height(44).margin({ top: 8 })
            .onClick(() => { this.unlockCloudL2ByRecovery(); })
        }.width('100%').padding(16).alignItems(HorizontalAlign.Start)
      } else if (!this.l2Enabled) {
        Scroll() {
          Column() {
            Text('启用后，云端备份会用你设置的口令再加密一层；服务端无法解密。')
              .fontSize(14).fontColor('#5E6670').width('100%')
            Text('口令').fontSize(13).fontColor('#5E6670').width('100%').margin({ top: 20 })
            TextInput({ placeholder: '至少 10 位', text: $$this.l2Pass })
              .type(InputType.Password).onChange((v: string) => { this.l2Pass = v; })
              .width('100%').height(44).margin({ top: 6 }).backgroundColor('#FFFFFF').borderRadius(12)
            Text('确认口令').fontSize(13).fontColor('#5E6670').width('100%').margin({ top: 14 })
            TextInput({ placeholder: '再次输入口令', text: $$this.l2Pass2 })
              .type(InputType.Password).onChange((v: string) => { this.l2Pass2 = v; })
              .width('100%').height(44).margin({ top: 6 }).backgroundColor('#FFFFFF').borderRadius(12)
            Text('至少 10 位；简单或重复口令会被拒绝（如 1234567890、aaaaaaaaaa）')
              .fontSize(12).fontColor('#8A9099').width('100%').margin({ top: 8 })
            Row() {
              Checkbox().select(this.l2Ack).selectedColor('#0A59F7').width(20).height(20)
                .onChange((v: boolean) => { this.l2Ack = v; })
              Text('我已知晓：恢复备份时，隐私口令遗失将无法恢复云端备份；恢复码可代替口令，恢复码也遗失则永久无法恢复。')
                .fontSize(12).fontColor('#5E6670').layoutWeight(1).margin({ left: 8 })
            }.width('100%').margin({ top: 16 }).alignItems(VerticalAlign.Top)
            if (this.l2Error.length > 0) {
              Text(this.l2Error).fontSize(12).fontColor('#E84026').width('100%').margin({ top: 8 })
            }
            Text('云端已有 L2 备份？输入口令解锁恢复').fontSize(13).fontColor('#0A59F7').width('100%').margin({ top: 16 })
              .onClick(() => { this.cloudL2Pending = true; this.l2Error = ''; this.l2Pass = ''; this.l2Pass2 = ''; })
          }.width('100%').padding({ left: 16, right: 16 })
        }.layoutWeight(1)

        Button(this.l2Busy ? '处理中…' : '下一步').width('92%').height(48).borderRadius(24).fontSize(17).fontWeight(FontWeight.Medium)
          .margin({ bottom: 16 }).enabled(!this.l2Busy)
          .onClick(() => {
            this.l2Error = '';
            if (!this.l2Ack) { this.l2Error = '请先勾选「我已知晓」'; return; }
            if (this.l2Pass !== this.l2Pass2) { this.l2Error = '两次输入不一致'; return; }
            this.confirmEnableL2();
          })
      } else if (!this.l2Unlocked) {
        Column() {
          Text('云端备份使用隐私口令再加密一层；服务端无法解密。').fontSize(14).fontColor('#5E6670').width('100%')
          TextInput({ placeholder: '输入隐私口令', text: $$this.l2Pass })
            .type(InputType.Password).onChange((v: string) => { this.l2Pass = v; })
            .width('100%').height(44).margin({ top: 16 }).backgroundColor('#FFFFFF').borderRadius(12)
          if (this.l2Error.length > 0) {
            Text(this.l2Error).fontSize(12).fontColor('#E84026').width('100%').margin({ top: 8 })
          }
          Button(this.l2Busy ? '处理中…' : '解锁').width('100%').height(48).borderRadius(24).margin({ top: 16 })
            .enabled(!this.l2Busy).onClick(() => { this.unlockL2(); })
          TextInput({ placeholder: '或输入 32 位恢复码', text: $$this.l2RecoveryInput })
            .onChange((v: string) => { this.l2RecoveryInput = v; }).width('100%').height(44).margin({ top: 12 }).backgroundColor('#FFFFFF').borderRadius(12)
          Button('使用恢复码解锁').width('100%').height(44).margin({ top: 8 }).onClick(() => { this.unlockL2ByRecovery(); })
        }.width('100%').padding(16).alignItems(HorizontalAlign.Start)

        Text('修改口令后，旧恢复码作废。关闭 L2 前需要输入当前口令；关闭后下一次上传将用 L1。')
          .fontSize(12).fontColor('#8A9099').width('100%').padding({ left: 16, right: 16, top: 8 })
        Text('关闭 L2').fontSize(15).fontColor('#E84026').width('100%').textAlign(TextAlign.Center).margin({ top: 16 })
          .onClick(() => {
            this.openDialog('关闭隐私口令（L2）？', '关闭前需要输入当前口令。关闭后下一次上传将用 L1。', '继续', 'l2_disable', true);
          })
      } else {
        Column() {
          Text('云端备份使用隐私口令再加密一层；服务端无法解密。').fontSize(14).fontColor('#5E6670').width('100%')
          Column() {
            Row() {
              Text('状态').fontSize(15).fontColor('#5E6670')
              Blank()
              Text('已开启').fontSize(15).fontColor('#182431')
            }.width('100%').height(48).alignItems(VerticalAlign.Center)
            Divider().color('#E5E7EA')
            Row() {
              Text('云端备份').fontSize(15).fontColor('#5E6670')
              Blank()
              Text('L2（需口令）').fontSize(15).fontColor('#182431')
            }.width('100%').height(48).alignItems(VerticalAlign.Center)
            Divider().color('#E5E7EA')
            Row() {
              Text('上次修改').fontSize(15).fontColor('#5E6670')
              Blank()
              Text(this.backupTimeLabel().replace('上次成功 ', '')).fontSize(15).fontColor('#182431')
            }.width('100%').height(48).alignItems(VerticalAlign.Center)
          }.width('100%').backgroundColor('#FFFFFF').borderRadius(18).padding({ left: 16, right: 16 }).margin({ top: 16 })

          Button(this.l2Editing ? '取消修改' : '修改口令').width('100%').height(48).borderRadius(24).margin({ top: 20 })
            .onClick(() => { this.l2Editing = !this.l2Editing; })
          if (this.l2Editing) {
            TextInput({ placeholder: '新口令（至少 10 位）', text: $$this.l2NewPass })
              .type(InputType.Password).onChange((v: string) => { this.l2NewPass = v; })
              .width('100%').height(44).margin({ top: 12 }).backgroundColor('#FFFFFF').borderRadius(12)
            Button('确认修改').width('100%').height(48).borderRadius(24).margin({ top: 10 })
              .onClick(() => { this.changeL2Pass(); this.l2Editing = false; })
          }
          if (this.l2Error.length > 0) {
            Text(this.l2Error).fontSize(12).fontColor('#E84026').width('100%').margin({ top: 8 })
          }
          Text('关闭 L2').fontSize(15).fontColor('#E84026').width('100%').textAlign(TextAlign.Center).margin({ top: 16 })
            .onClick(() => {
              this.openDialog('关闭隐私口令（L2）？', '关闭前需要输入当前口令。关闭后下一次上传将用 L1。', '继续', 'l2_disable', true);
            })
          if (this.l2CloseAsk) {
            TextInput({ placeholder: '当前口令', text: $$this.l2Pass })
              .type(InputType.Password).onChange((v: string) => { this.l2Pass = v; })
              .width('100%').height(44).margin({ top: 10 }).backgroundColor('#FFFFFF').borderRadius(12)
            Button('确认关闭').width('100%').height(44).margin({ top: 8 })
              .onClick(() => { this.disableL2(); })
          }
          Text('修改口令后，旧恢复码作废。关闭 L2 前需要输入当前口令；关闭后下一次上传将用 L1。')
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
        Text('转移账户').fontSize(20).fontWeight(FontWeight.Medium).fontColor('#182431').margin({ left: 12 })
      }.width('100%').padding({ left: 16, right: 16, top: 10, bottom: 6 }).height(56).alignItems(VerticalAlign.Center)

      if (this.transferUris.length === 0) {
        Column() {
          Text('没有可转移的条目').fontSize(15).fontColor('#5E6670')
        }.layoutWeight(1).justifyContent(FlexAlign.Center)
      } else {
        Column() {
          Row() {
            Text('已禁止截屏与录屏').fontSize(12).fontColor('#0A59F7').padding({ left: 10, right: 10, top: 5, bottom: 5 })
              .backgroundColor('#E7F0FF').borderRadius(13)
            if (this.antiPeepEnabled) {
              Text('防窥保护已开启').fontSize(12).fontColor('#0A59F7').margin({ left: 8 })
                .padding({ left: 10, right: 10, top: 5, bottom: 5 }).backgroundColor('#E7F0FF').borderRadius(13)
            }
          }.width('100%').justifyContent(FlexAlign.Center).margin({ bottom: 6 })

          Text('用新设备扫描下方二维码').fontSize(13).fontColor('#5E6670')

          Column() {
            QRCode(this.transferUris[this.transferIdx]).width(220).height(220)
          }.backgroundColor('#FFFFFF').borderRadius(18).padding(16).margin({ top: 14 })

          Text('第 ' + (this.transferIdx + 1).toString() + ' / ' + this.transferUris.length.toString() + ' 个二维码 · 共 ' + (this.items.length - this.transferSkipped).toString() + ' 个条目')
            .fontSize(12).fontColor('#8A9099').margin({ top: 16 })

          if (this.transferIdx + 1 < this.transferUris.length) {
            Button('下一个二维码').width(200).height(40).margin({ top: 10 })
              .onClick(() => { this.transferIdx = this.transferIdx + 1; })
          }

          Text('导入后请在新旧设备上核对同一账户的验证码是否一致；不一致则该条目迁移失败。')
            .fontSize(12).fontColor('#5E6670').margin({ top: 12 }).padding({ left: 24, right: 24 }).textAlign(TextAlign.Center)
          Text('二维码包含明文密钥；离开本页立即失效。').fontSize(12).fontColor('#8A9099').margin({ top: 10 })
        }.layoutWeight(1)

        Button('关闭').width('92%').height(48).borderRadius(24).fontSize(17).fontWeight(FontWeight.Medium)
          .margin({ bottom: 16 }).onClick(() => { this.closeTransfer(); })
      }
    }.width('100%').height('100%').backgroundColor('#F1F3F5')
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
              Button('取消').layoutWeight(1).height(42).backgroundColor('#F1F3F5').fontColor('#182431')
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
          Text('检测到有人注视屏幕').fontSize(18).fontWeight(FontWeight.Medium).fontColor('#182431')
          Text('二维码已隐藏，请确认安全后再查看。').fontSize(13).fontColor('#5E6670').margin({ top: 8 })
        }.width('100%').height('100%').justifyContent(FlexAlign.Center).backgroundColor('#F1F3F5')
      }
    }.width('100%').height('100%')
  }
}

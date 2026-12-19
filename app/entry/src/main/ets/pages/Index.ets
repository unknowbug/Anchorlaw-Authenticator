import { hmacFn } from '../core/crypto-harmony';
import { generateTotp } from '../core/totp';

@Entry
@Component
struct Index {
  @State message: string = 'AA验证器';
  @State code: string = '';

  aboutToAppear(): void {
    // 占位自检：稍后由 TotpService 取代
    generateTotp({ secret: 'JBSWY3DPEHPK3PXP', algorithm: 'SHA1', digits: 6, period: 30 }, Date.now(), hmacFn)
      .then((c: string) => { this.code = c; });
  }

  build() {
    Column() {
      Text(this.message)
        .fontSize(28)
        .fontWeight(FontWeight.Bold)
        .fontColor('#182431')
      Text(this.code || 'Hello, World')
        .fontSize(14)
        .fontColor('#5E6670')
        .margin({ top: 12 })
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .backgroundColor('#F1F3F5')
  }
}

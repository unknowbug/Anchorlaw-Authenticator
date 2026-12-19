@Entry
@Component
struct Index {
  @State message: string = 'AA验证器';

  build() {
    Column() {
      Text(this.message)
        .fontSize(28)
        .fontWeight(FontWeight.Bold)
        .fontColor('#182431')
      Text('Hello, World')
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

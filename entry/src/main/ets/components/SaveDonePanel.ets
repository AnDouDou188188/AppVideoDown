@Component
export struct SaveDonePanel {
  @Prop titleText: string = '视频保存完毕';
  @Prop subtitleText: string = '已存入手机相册，可在相册中查看';
  onClose: () => void = (): void => {};
  private closeTimer: number = -1;

  aboutToAppear(): void {
    this.closeTimer = setTimeout((): void => {
      this.closeTimer = -1;
      this.onClose();
    }, 3000);
  }

  aboutToDisappear(): void {
    if (this.closeTimer >= 0) {
      clearTimeout(this.closeTimer);
      this.closeTimer = -1;
    }
  }

  build() {
    Column({ space: 12 }) {
      Column() {
        Text('✓')
          .fontSize(40)
          .fontWeight(FontWeight.Bold)
          .fontColor(Color.White)
      }
      .width(76)
      .height(76)
      .borderRadius(38)
      .backgroundColor('#07C160')
      .justifyContent(FlexAlign.Center)
      .alignItems(HorizontalAlign.Center)

      Text(this.titleText)
        .fontSize(20)
        .fontWeight(FontWeight.Bold)
        .fontColor(Color.White)
        .textAlign(TextAlign.Center)

      Text(this.subtitleText)
        .fontSize(13)
        .fontColor('rgba(255,255,255,0.82)')
        .textAlign(TextAlign.Center)

      Text('点击任意位置关闭')
        .fontSize(11)
        .fontColor('rgba(255,255,255,0.55)')
    }
    .width('82%')
    .padding({ left: 24, right: 24, top: 28, bottom: 22 })
    .backgroundColor('#2B2B33')
    .borderRadius(24)
    .alignItems(HorizontalAlign.Center)
  }
}

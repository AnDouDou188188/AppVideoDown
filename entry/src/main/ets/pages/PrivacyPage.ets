@Entry
@Component
struct PrivacyPage {
  private policyLines: string[] = [
    '一、我们如何收集和使用信息',
    '本应用为本地工具，不提供账号注册或登录，不收集姓名、手机号、位置、通讯录、设备标识符等个人信息。您手动粘贴的视频分享链接仅用于本机解析与下载；保存视频时通过系统相册创建弹窗由您确认，视频直接写入系统相册，不上传至任何服务器。',
    '二、剪贴板说明',
    '仅在您点击系统「粘贴」按钮后，应用才会读取剪贴板文本用于提取链接。应用不会在后台、启动时或未操作时自动读取剪贴板。',
    '三、权限说明',
    '网络权限（INTERNET）：用于访问您主动提供的公开视频链接并下载视频。相册写入：使用系统提供的资源创建确认弹窗，不申请长期相册或存储权限。',
    '四、第三方服务与数据共享',
    '本应用不集成第三方广告、统计或推送 SDK，不向第三方出售、共享或转让您的个人信息。',
    '五、数据存储与删除',
    '应用仅使用系统缓存目录暂存下载中的视频，保存完成或失败后自动清理。您可卸载应用或清理应用缓存以删除本地数据。',
    '六、未成年人保护',
    '未成年人应在监护人指导下使用本应用，并遵守相关法律法规及平台规则。',
    '七、用户义务与版权声明',
    '本应用不提供自有视频内容，仅提供链接解析与本地保存功能。您应确保对解析、保存的内容拥有著作权或已获得合法授权，不得用于侵权、传播、商业使用或其他违法用途。',
    '八、政策更新与联系方式',
    '本政策随版本更新而调整，更新后将在本页面公布。如对本政策或应用有疑问，可通过首页底部「问题反馈」、应用市场详情页公示的联系方式，或项目主页 https://github.com/AnDouDou188188/AppVideoDown 与我们联系。'
  ];

  @Builder
  topBar() {
    Row({ space: 10 }) {
      Text('‹')
        .fontSize(26)
        .fontColor($r('app.color.text_primary'))
        .width(32)
        .textAlign(TextAlign.Center)
        .onClick(() => {
          this.getUIContext().getRouter().back();
        })
      Text('隐私政策与用户协议')
        .fontSize(17)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.text_primary'))
        .layoutWeight(1)
    }
    .width('100%')
    .padding({ left: 12, right: 12, top: 10, bottom: 8 })
    .alignItems(VerticalAlign.Center)
  }

  build() {
    Column() {
      this.topBar()
      Scroll() {
        Column({ space: 14 }) {
          Text('隐私政策')
            .fontSize(18)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.text_primary'))
            .width('100%')
          ForEach(this.policyLines, (line: string) => {
            Text(line)
              .fontSize(13)
              .lineHeight(21)
              .fontColor($r('app.color.text_secondary'))
              .width('100%')
          }, (line: string, index: number) => index.toString() + '_' + line.substring(0, Math.min(8, line.length)))
          Text('更新日期：2026年12月29日')
            .fontSize(12)
            .fontColor($r('app.color.text_tertiary'))
            .width('100%')
            .margin({ top: 8 })
        }
        .width('100%')
        .padding({ left: 20, right: 20, bottom: 32 })
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      .layoutWeight(1)
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.page_bg'))
  }
}

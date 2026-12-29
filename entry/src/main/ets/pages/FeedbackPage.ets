import { common, Want } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { pasteboard } from '@kit.BasicServicesKit';

@Entry
@Component
struct FeedbackPage {
  @State feedbackText: string = '';
  @State contactText: string = '';

  private toast(message: string): void {
    this.getUIContext().getPromptAction().showToast({ message: message, duration: 2500 });
  }

  private buildFeedbackBody(): string {
    let description: string = this.feedbackText.trim();
    if (description.length === 0) {
      description = '（请补充问题描述、复现步骤与期望结果）';
    }
    let contact: string = this.contactText.trim();
    let contactLine: string = contact.length > 0 ? contact : '未填写';
    return '【视频备份助手问题反馈】\n' +
      '应用版本：1.0.1（1000001）\n' +
      '应用包名：com.ayf.videodown\n' +
      '问题描述：' + description + '\n' +
      '联系方式：' + contactLine;
  }

  private async copyFeedback(): Promise<void> {
    if (this.feedbackText.trim().length === 0) {
      this.toast('请先填写问题描述');
      return;
    }
    try {
      let body: string = this.buildFeedbackBody();
      let data: pasteboard.PasteData =
        pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, body);
      await pasteboard.getSystemPasteboard().setData(data);
      this.toast('反馈内容已复制，可粘贴到 GitHub Issues 提交');
    } catch (error) {
      this.toast('复制失败，请重试');
    }
  }

  private openGithubIssue(): void {
    if (this.feedbackText.trim().length === 0) {
      this.toast('请先填写问题描述');
      return;
    }
    let body: string = this.buildFeedbackBody();
    let url: string = 'https://github.com/AnDouDou188188/AppVideoDown/issues/new?title=' +
      encodeURIComponent('视频备份助手问题反馈') + '&body=' + encodeURIComponent(body);
    let context: common.Context | undefined = this.getUIContext().getHostContext();
    if (!context) {
      this.toast('获取应用上下文失败');
      return;
    }
    let uiContext: common.UIAbilityContext = context as common.UIAbilityContext;
    let want: Want = {
      action: 'ohos.want.action.viewData',
      entities: ['entity.system.browsable'],
      uri: url,
      parameters: {
        'ohos.ability.params.showDefaultPicker': true
      }
    };
    uiContext.startAbility(want).catch((err: BusinessError): void => {
      this.toast('打开浏览器失败，请手动访问 GitHub Issues');
    });
  }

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
      Text('问题反馈')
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
        Column({ space: 16 }) {
          Column({ space: 8 }) {
            Text('问题描述')
              .fontSize(14)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.text_primary'))
              .width('100%')
            TextArea({
              text: this.feedbackText,
              placeholder: '请描述遇到的问题、复现步骤与期望结果，例如：粘贴链接后解析失败 / 保存提示异常…'
            })
              .fontSize(14)
              .fontColor($r('app.color.text_primary'))
              .placeholderColor($r('app.color.text_tertiary'))
              .backgroundColor($r('app.color.card_bg_soft'))
              .borderRadius(12)
              .padding(12)
              .width('100%')
              .height(160)
              .onChange((value: string) => {
                this.feedbackText = value;
              })

            Text('联系方式（可选）')
              .fontSize(14)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.text_primary'))
              .width('100%')
              .margin({ top: 6 })
            TextInput({ text: this.contactText, placeholder: '邮箱 / QQ / 微信，方便我们回复您' })
              .fontSize(14)
              .fontColor($r('app.color.text_primary'))
              .placeholderColor($r('app.color.text_tertiary'))
              .backgroundColor($r('app.color.card_bg_soft'))
              .borderRadius(12)
              .padding({ left: 12, right: 12 })
              .width('100%')
              .height(48)
              .onChange((value: string) => {
                this.contactText = value;
              })
          }
          .width('100%')
          .padding(16)
          .backgroundColor($r('app.color.card_bg'))
          .borderRadius(20)

          Button('前往 GitHub 提交 Issue')
            .width('100%')
            .height(50)
            .borderRadius(15)
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .fontColor(Color.White)
            .backgroundColor($r('app.color.brand'))
            .onClick(() => {
              this.openGithubIssue();
            })

          Button('复制反馈内容')
            .width('100%')
            .height(50)
            .borderRadius(15)
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.brand'))
            .backgroundColor($r('app.color.brand_soft'))
            .onClick(() => {
              this.copyFeedback();
            })

          Text('反馈将提交至项目 GitHub Issues：\nhttps://github.com/AnDouDou188188/AppVideoDown/issues\n如无法打开浏览器，可先复制反馈内容，再到 GitHub 手动提交。')
            .fontSize(12)
            .lineHeight(19)
            .fontColor($r('app.color.text_secondary'))
            .width('100%')
        }
        .width('100%')
        .padding({ left: 20, right: 20, top: 4, bottom: 32 })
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

import { common } from '@kit.AbilityKit';
import { pasteboard } from '@kit.BasicServicesKit';
import { router } from '@kit.ArkUI';
import { ProcessingRing } from '../components/ProcessingRing';
import { VideoInfo } from '../model/VideoInfo';
import { detectPlatform, extractUrl, parseVideoLink } from '../service/VideoParser';
import { saveVideoToGallery } from '../service/VideoSaver';

@Entry
@Component
struct Index {
  @State inputText: string = '';
  @State platform: string = '';
  @State isParsing: boolean = false;
  @State parsed: boolean = false;
  @State errorText: string = '';
  @State videoTitle: string = '';
  @State videoAuthor: string = '';
  @State coverUrl: string = '';
  @State videoUrl: string = '';
  @State videoReferer: string = '';
  @State resolution: string = '';
  @State durationText: string = '';
  @State isSaving: boolean = false;
  @State savePercent: number = 0;
  @State previewFailed: boolean = false;
  @State hasClipboardHint: boolean = false;
  @State showBoot: boolean = true;
  @State savedFx: boolean = false;
  private controller: VideoController = new VideoController();
  private scroller: Scroller = new Scroller();
  private lastChangeCount: number = -1;

  onPageShow(): void {
    this.checkClipboard();
  }

  private toast(message: string): void {
    this.getUIContext().getPromptAction().showToast({ message: message, duration: 2000 });
  }

  private checkClipboard(): void {
    if (this.inputText.length > 0 || this.parsed || this.isParsing) {
      this.hasClipboardHint = false;
      return;
    }
    try {
      let board: pasteboard.SystemPasteboard = pasteboard.getSystemPasteboard();
      let changeCount: number = board.getChangeCount();
      if (changeCount === this.lastChangeCount) {
        return;
      }
      this.lastChangeCount = changeCount;
      board.hasData().then((hasData: boolean): void => {
        if (this.inputText.length === 0 && !this.parsed) {
          this.hasClipboardHint = hasData;
        }
      }).catch((): void => {
        this.hasClipboardHint = false;
      });
    } catch (error) {
      this.hasClipboardHint = false;
    }
  }

  private updatePlatform(text: string): void {
    let url: string = extractUrl(text);
    if (url.length === 0) {
      this.platform = '';
      return;
    }
    this.platform = detectPlatform(url);
  }

  private platformLabel(): string {
    if (this.platform.length === 0) {
      return '自动识别平台';
    }
    if (this.platform === '通用') {
      return '通用链接';
    }
    return this.platform;
  }

  private platformColor(): string {
    if (this.platform === '抖音') {
      return '#FE2C55';
    }
    if (this.platform === '快手') {
      return '#FF6A00';
    }
    if (this.platform === '微信视频') {
      return '#07C160';
    }
    if (this.platform === '通用') {
      return '#8E8E93';
    }
    return '#B9BEC8';
  }

  private async readClipboard(): Promise<void> {
    try {
      let board: pasteboard.SystemPasteboard = pasteboard.getSystemPasteboard();
      let hasData: boolean = await board.hasData();
      if (!hasData) {
        this.toast('剪贴板为空');
        return;
      }
      let data: pasteboard.PasteData = await board.getData();
      let recordCount: number = data.getRecordCount();
      let content: string = '';
      for (let i = 0; i < recordCount; i++) {
        let text: string = data.getRecord(i).toPlainText();
        if (text.length > 0) {
          content = text;
          break;
        }
      }
      let url: string = extractUrl(content);
      if (url.length === 0) {
        this.toast('剪贴板中没有可用链接');
        return;
      }
      this.inputText = url;
      this.updatePlatform(url);
      this.hasClipboardHint = false;
      this.errorText = '';
      this.startParse();
    } catch (error) {
      this.toast('读取剪贴板失败，请长按输入框手动粘贴');
    }
  }

  private async startParse(): Promise<void> {
    if (this.isParsing) {
      return;
    }
    let url: string = extractUrl(this.inputText);
    if (url.length === 0) {
      this.errorText = '请先粘贴抖音、快手或微信视频分享链接';
      return;
    }
    this.isParsing = true;
    this.errorText = '';
    this.parsed = false;
    this.previewFailed = false;
    this.savePercent = 0;
    try {
      let info: VideoInfo = await parseVideoLink(this.inputText);
      if (info.videoUrl.length === 0) {
        throw new Error('未解析到可下载的视频地址');
      }
      this.videoTitle = info.title;
      this.videoAuthor = info.author;
      this.coverUrl = info.coverUrl;
      this.videoUrl = info.videoUrl;
      this.videoReferer = info.referer;
      this.platform = info.platform;
      this.resolution = this.buildResolution(info.width, info.height);
      this.durationText = this.buildDuration(info.durationMs);
      this.parsed = true;
      this.hasClipboardHint = false;
      setTimeout((): void => {
        this.scroller.scrollEdge(Edge.Bottom);
      }, 260);
    } catch (error) {
      if (error instanceof Error) {
        this.errorText = error.message;
      } else {
        this.errorText = '解析失败，请检查链接后重试';
      }
      let url: string = extractUrl(this.inputText);
      if (url.indexOf('weixin.qq.com/sph') >= 0 || url.indexOf('/sph/') >= 0) {
        AppStorage.setOrCreate('channelsLink', url);
        this.hasClipboardHint = false;
        router.pushUrl({ url: 'pages/ChannelsPage' });
      }
    } finally {
      this.isParsing = false;
    }
  }

  private buildResolution(width: number, height: number): string {
    if (width > 0 && height > 0) {
      return width + ' × ' + height;
    }
    return '';
  }

  private buildDuration(durationMs: number): string {
    if (durationMs <= 0) {
      return '';
    }
    let totalSeconds: number = Math.floor(durationMs / 1000);
    let minutes: number = Math.floor(totalSeconds / 60);
    let seconds: number = totalSeconds % 60;
    let secondText: string = seconds < 10 ? '0' + seconds : seconds.toString();
    return minutes + ':' + secondText;
  }

  private async copyDirectLink(): Promise<void> {
    if (this.videoUrl.length === 0) {
      return;
    }
    try {
      let data: pasteboard.PasteData =
        pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, this.videoUrl);
      await pasteboard.getSystemPasteboard().setData(data);
      this.toast('视频直链已复制');
    } catch (error) {
      this.toast('复制失败，请重试');
    }
  }

  private async saveVideo(): Promise<void> {
    if (this.isSaving || this.videoUrl.length === 0) {
      return;
    }
    let context: common.Context | undefined = this.getUIContext().getHostContext();
    if (!context) {
      this.toast('获取应用上下文失败');
      return;
    }
    this.isSaving = true;
    this.savePercent = 0;
    try {
      let saved: boolean = await saveVideoToGallery(
        context,
        this.videoUrl,
        this.videoTitle,
        this.videoReferer,
        (percent: number): void => {
          this.savePercent = percent;
        }
      );
      if (saved) {
        this.savedFx = true;
        this.toast('已保存到相册');
      } else {
        this.toast('已取消保存');
      }
    } catch (error) {
      if (error instanceof Error) {
        this.toast(error.message);
      } else {
        this.toast('保存失败，请重试');
      }
    } finally {
      this.isSaving = false;
      this.savePercent = 0;
    }
  }

  private saveHintText(): string {
    if (this.savePercent >= 99) {
      return '正在写入相册…';
    }
    return '正在下载 ' + this.savePercent + '%';
  }

  @Builder
  headerSection() {
    Row({ space: 12 }) {
      Image($r('app.media.app_logo'))
        .width(44)
        .height(44)
        .borderRadius(14)
      Column({ space: 3 }) {
        Text('视频提取器')
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.text_primary'))
          .width('100%')
        Text('粘贴链接，提取无水印原视频')
          .fontSize(12)
          .fontColor($r('app.color.text_secondary'))
          .width('100%')
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      Text('本地解析')
        .fontSize(11)
        .fontColor($r('app.color.brand'))
        .padding({ left: 8, right: 8, top: 4, bottom: 4 })
        .backgroundColor($r('app.color.brand_soft'))
        .borderRadius(8)
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
    .padding({ top: 8, bottom: 4 })
  }

  @Builder
  platformChip() {
    Row({ space: 6 }) {
      Circle({ width: 7, height: 7 })
        .fill(this.platformColor())
      Text(this.platformLabel())
        .fontSize(12)
        .fontColor(this.platform.length > 0 ? this.platformColor() : $r('app.color.text_secondary'))
    }
    .alignItems(VerticalAlign.Center)
    .padding({ left: 8, right: 8, top: 4, bottom: 4 })
    .backgroundColor($r('app.color.card_bg_soft'))
    .borderRadius(8)
  }

  @Builder
  inputCard() {
    Column({ space: 12 }) {
      Row() {
        Text('视频链接')
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
        Blank()
        this.platformChip()
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      TextArea({ text: this.inputText, placeholder: '在这里粘贴抖音 / 快手 / 微信视频分享链接' })
        .fontSize(14)
        .fontColor($r('app.color.text_primary'))
        .placeholderColor($r('app.color.text_tertiary'))
        .backgroundColor($r('app.color.card_bg_soft'))
        .borderRadius(12)
        .padding(12)
        .width('100%')
        .height(92)
        .onChange((value: string) => {
          this.inputText = value;
          this.updatePlatform(value);
          if (this.errorText.length > 0) {
            this.errorText = '';
          }
        })

      if (this.hasClipboardHint && this.inputText.length === 0) {
        Row({ space: 6 }) {
          Circle({ width: 6, height: 6 })
            .fill($r('app.color.brand'))
          Text('检测到剪贴板有新内容，点「粘贴」即可自动识别')
            .fontSize(12)
            .fontColor($r('app.color.brand'))
            .layoutWeight(1)
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
        .padding({ left: 10, right: 10, top: 8, bottom: 8 })
        .backgroundColor($r('app.color.brand_soft'))
        .borderRadius(10)
      }

      Row({ space: 10 }) {
        PasteButton({
          icon: PasteIconStyle.LINES,
          text: PasteDescription.PASTE,
          buttonType: ButtonType.Capsule
        })
          .fontSize(13)
          .fontColor($r('app.color.brand'))
          .backgroundColor($r('app.color.brand_soft'))
          .height(34)
          .onClick((event: ClickEvent, result: PasteButtonOnClickResult) => {
            if (result === PasteButtonOnClickResult.SUCCESS) {
              this.readClipboard();
            }
          })

        if (this.inputText.length > 0) {
          Text('清空')
            .fontSize(13)
            .fontColor($r('app.color.text_secondary'))
            .padding({ left: 12, right: 12, top: 6, bottom: 6 })
            .backgroundColor($r('app.color.card_bg_soft'))
            .borderRadius(10)
            .onClick(() => {
              this.inputText = '';
              this.platform = '';
              this.errorText = '';
              this.parsed = false;
              this.previewFailed = false;
            })
        }

        Blank()

        Text('粘贴后点右侧按钮解析')
          .fontSize(11)
          .fontColor($r('app.color.text_tertiary'))
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Button() {
        Row({ space: 8 }) {
          if (this.isParsing) {
            LoadingProgress()
              .width(18)
              .height(18)
              .color(Color.White)
          }
          Text(this.isParsing ? '正在解析…' : '解析视频')
            .fontSize(16)
            .fontWeight(FontWeight.Medium)
            .fontColor(Color.White)
        }
        .alignItems(VerticalAlign.Center)
      }
      .width('100%')
      .height(50)
      .borderRadius(14)
      .backgroundColor($r('app.color.brand'))
      .enabled(!this.isParsing)
      .opacity(this.isParsing ? 0.75 : 1)
      .onClick(() => {
        this.startParse();
      })
    }
    .width('100%')
    .padding(16)
    .backgroundColor($r('app.color.card_bg'))
    .borderRadius(20)
    .shadow({ radius: 20, color: '#0D000000', offsetX: 0, offsetY: 6 })
  }

  @Builder
  errorSection() {
    Column({ space: 10 }) {
      Row({ space: 8 }) {
        Text('!')
          .fontSize(13)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.error'))
          .width(20)
          .height(20)
          .textAlign(TextAlign.Center)
          .backgroundColor($r('app.color.error_bg'))
          .borderRadius(10)
        Text(this.errorText)
          .fontSize(13)
          .fontColor($r('app.color.error'))
          .layoutWeight(1)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      if (this.needsChannelsHelper()) {
        Row({ space: 6 }) {
          Text('用「视频号解析」下载短链视频 →')
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.brand'))
        }
        .width('100%')
        .justifyContent(FlexAlign.Center)
        .padding({ top: 8, bottom: 8 })
        .backgroundColor($r('app.color.brand_soft'))
        .borderRadius(10)
        .onClick(() => {
          router.pushUrl({ url: 'pages/ChannelsPage' });
        })
      }
    }
    .width('100%')
    .padding(12)
    .backgroundColor($r('app.color.error_bg'))
    .borderRadius(14)
  }

  private needsChannelsHelper(): boolean {
    let text: string = this.errorText;
    return text.indexOf('视频号') >= 0 || text.indexOf('token') >= 0 ||
      text.indexOf('短链') >= 0;
  }

  @Builder
  metaChip(text: string) {
    Text(text)
      .fontSize(11)
      .fontColor($r('app.color.text_secondary'))
      .padding({ left: 7, right: 7, top: 3, bottom: 3 })
      .backgroundColor($r('app.color.card_bg_soft'))
      .borderRadius(6)
  }

  @Builder
  previewCard() {
    Column() {
      Stack({ alignContent: Alignment.Center }) {
        Video({ src: this.videoUrl, previewUri: this.coverUrl, controller: this.controller })
          .width('100%')
          .height('100%')
          .objectFit(ImageFit.Contain)
          .controls(true)
          .autoPlay(false)
          .backgroundColor('#000000')
          .onError(() => {
            this.previewFailed = true;
          })

        Row() {
          Text(this.platformLabel())
            .fontSize(11)
            .fontWeight(FontWeight.Medium)
            .fontColor(Color.White)
            .padding({ left: 8, right: 8, top: 3, bottom: 3 })
            .backgroundColor('#66000000')
            .borderRadius(8)
          Blank()
          if (this.durationText.length > 0) {
            Text(this.durationText)
              .fontSize(11)
              .fontColor(Color.White)
              .padding({ left: 8, right: 8, top: 3, bottom: 3 })
              .backgroundColor('#66000000')
              .borderRadius(8)
          }
        }
        .width('100%')
        .padding(10)
        .position({ x: 0, y: 0 })

        if (this.previewFailed) {
          Text('预览加载失败，仍可保存到相册')
            .fontSize(12)
            .fontColor(Color.White)
            .padding(10)
            .backgroundColor('#99000000')
            .borderRadius(10)
        }
      }
      .width('100%')
      .aspectRatio(16 / 9)
      .backgroundColor('#000000')

      Column({ space: 10 }) {
        Text(this.videoTitle.length > 0 ? this.videoTitle : '视频已解析')
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')

        Row({ space: 8 }) {
          Text('@' + (this.videoAuthor.length > 0 ? this.videoAuthor : '未知作者'))
            .fontSize(12)
            .fontColor($r('app.color.text_secondary'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)
          if (this.resolution.length > 0) {
            this.metaChip(this.resolution)
          }
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
      }
      .width('100%')
      .padding(16)
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .backgroundColor($r('app.color.card_bg'))
    .borderRadius(20)
    .clip(true)
    .shadow({ radius: 20, color: '#0D000000', offsetX: 0, offsetY: 6 })
  }

  @Builder
  stepRow(index: string, title: string, desc: string) {
    Row({ space: 12 }) {
      Text(index)
        .fontSize(13)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.brand'))
        .width(26)
        .height(26)
        .textAlign(TextAlign.Center)
        .backgroundColor($r('app.color.brand_soft'))
        .borderRadius(13)
      Column({ space: 3 }) {
        Text(title)
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
          .width('100%')
        Text(desc)
          .fontSize(12)
          .fontColor($r('app.color.text_secondary'))
          .width('100%')
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  guideCard() {
    Column({ space: 16 }) {
      Text('使用方法')
        .fontSize(15)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.text_primary'))
        .width('100%')

      this.stepRow('1', '复制分享链接', '在抖音、快手、微信视频中复制视频链接')
      Divider().color($r('app.color.divider')).strokeWidth(0.5)
      this.stepRow('2', '粘贴并解析', '点「粘贴」读取剪贴板，自动解析原视频')
      Divider().color($r('app.color.divider')).strokeWidth(0.5)
      this.stepRow('3', '保存到相册', '预览确认后，一键保存无水印视频')

      Divider().color($r('app.color.divider')).strokeWidth(0.5)

      Column({ space: 10 }) {
        Text('支持平台')
          .fontSize(12)
          .fontColor($r('app.color.text_secondary'))
          .width('100%')
        Row({ space: 8 }) {
          this.metaChip('抖音')
          this.metaChip('快手')
          this.metaChip('微信视频')
          this.metaChip('通用直链')
        }
        .width('100%')
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .padding(18)
    .backgroundColor($r('app.color.card_bg'))
    .borderRadius(20)
    .shadow({ radius: 20, color: '#0D000000', offsetX: 0, offsetY: 6 })
  }

  @Builder
  bottomBar() {
    Column({ space: 10 }) {
      if (this.isSaving) {
        Column({ space: 6 }) {
          Progress({ value: this.savePercent, total: 100, type: ProgressType.Linear })
            .width('100%')
            .height(4)
            .color($r('app.color.brand'))
            .backgroundColor($r('app.color.divider'))
          Row() {
            Text(this.saveHintText())
              .fontSize(12)
              .fontColor($r('app.color.text_secondary'))
            Blank()
            Text(this.savePercent + '%')
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.brand'))
          }
          .width('100%')
        }
        .width('100%')
      }

      Row({ space: 12 }) {
        Button() {
          Row({ space: 6 }) {
            Text('↓')
              .fontSize(15)
              .fontWeight(FontWeight.Bold)
              .fontColor(Color.White)
            Text(this.isSaving ? '保存中…' : '保存到相册')
              .fontSize(15)
              .fontWeight(FontWeight.Medium)
              .fontColor(Color.White)
          }
          .alignItems(VerticalAlign.Center)
        }
        .layoutWeight(2)
        .height(50)
        .borderRadius(15)
        .backgroundColor($r('app.color.brand'))
        .enabled(!this.isSaving)
        .opacity(this.isSaving ? 0.72 : 1)
        .onClick(() => {
          this.saveVideo();
        })

        Button() {
          Text('复制直链')
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_primary'))
        }
        .layoutWeight(1)
        .height(50)
        .borderRadius(15)
        .backgroundColor($r('app.color.card_bg_soft'))
        .enabled(!this.isSaving)
        .onClick(() => {
          this.copyDirectLink();
        })
      }
      .width('100%')
    }
    .width('100%')
    .padding({ left: 20, right: 20, top: 12, bottom: 14 })
    .backgroundColor($r('app.color.card_bg'))
    .shadow({ radius: 18, color: '#1A000000', offsetX: 0, offsetY: -4 })
  }

  @Builder
  channelsEntry() {
    Row({ space: 10 }) {
      Text('微')
        .fontSize(13)
        .fontWeight(FontWeight.Bold)
        .fontColor(Color.White)
        .width(26)
        .height(26)
        .textAlign(TextAlign.Center)
        .backgroundColor('#07C160')
        .borderRadius(13)
      Column({ space: 2 }) {
        Text('视频号短链专用下载')
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
          .width('100%')
        Text('weixin.qq.com/sph 短链 → 直链 → 解密保存')
          .fontSize(11)
          .fontColor($r('app.color.text_secondary'))
          .width('100%')
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      Text('›')
        .fontSize(20)
        .fontColor($r('app.color.text_tertiary'))
    }
    .width('100%')
    .padding(14)
    .backgroundColor($r('app.color.card_bg'))
    .borderRadius(16)
    .alignItems(VerticalAlign.Center)
    .onClick(() => {
      router.pushUrl({ url: 'pages/ChannelsPage' });
    })
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor($r('app.color.page_bg'))

      Scroll(this.scroller) {
        Column({ space: 16 }) {
          this.headerSection()
          this.inputCard()
          this.channelsEntry()
          if (this.errorText.length > 0) {
            this.errorSection()
          }
          if (this.parsed) {
            this.previewCard()
          } else {
            this.guideCard()
          }
          Text('仅用于个人学习与备份，请尊重原作者版权')
            .fontSize(11)
            .fontColor($r('app.color.text_tertiary'))
            .textAlign(TextAlign.Center)
            .width('100%')
            .margin({ top: 4, bottom: this.parsed ? 110 : 28 })
        }
        .width('100%')
        .padding({ left: 20, right: 20 })
      }
      .width('100%')
      .height('100%')
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)

      if (this.parsed) {
        this.bottomBar()
      }

      if (this.isParsing) {
        Column() {
          ProcessingRing({ label: '解析中' })
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Center)
        .backgroundColor('rgba(0,0,0,0.42)')
        .hitTestBehavior(HitTestMode.Block)
      }

      if (this.savedFx) {
        Column() {
          ProcessingRing({
            label: '已保存',
            countdownFrom: 3,
            onDone: (): void => {
              this.savedFx = false;
            }
          })
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Center)
        .backgroundColor('rgba(0,0,0,0.55)')
        .hitTestBehavior(HitTestMode.Block)
      }

      if (this.showBoot) {
        Column() {
          ProcessingRing({
            label: '启动中',
            countdownFrom: 3,
            onDone: (): void => {
              this.showBoot = false;
            }
          })
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Center)
        .backgroundColor($r('app.color.page_bg'))
        .hitTestBehavior(HitTestMode.Block)
      }
    }
    .width('100%')
    .height('100%')
  }
}

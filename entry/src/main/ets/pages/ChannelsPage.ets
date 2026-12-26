import { common } from '@kit.AbilityKit';
import { pasteboard } from '@kit.BasicServicesKit';
import { router } from '@kit.ArkUI';
import { webview } from '@kit.ArkWeb';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { saveVideoToGallery } from '../service/VideoSaver';
import { ProcessingRing } from '../components/ProcessingRing';

const YUANBAO_HOME: string = 'https://yuanbao.tencent.com/';
const LOG_DOMAIN: number = 0x1024;
const LOG_TAG: string = 'ChannelsPage';
const TICK_MS: number = 800;
const MAX_TICKS: number = 90;

function jsStringLiteral(value: string): string {
  let out: string = '"';
  for (let i = 0; i < value.length; i++) {
    let ch: string = value.charAt(i);
    if (ch === '"' || ch === '\\') {
      out += '\\' + ch;
    } else if (ch === '\n') {
      out += '\\n';
    } else if (ch === '\r') {
      out += '\\r';
    } else {
      out += ch;
    }
  }
  out += '"';
  return out;
}

@Entry
@Component
struct ChannelsPage {
  @State statusText: string = '粘贴一次短链，点「一键自动」：自动填入元宝→发送→播放→抓取→保存';
  @State busy: boolean = false;
  @State saving: boolean = false;
  @State savePercent: number = 0;
  @State ready: boolean = false;
  @State savedFx: boolean = false;
  @State shareLink: string = '';
  private controller: webview.WebviewController = new webview.WebviewController();
  private videoUrl: string = '';
  private videoTitle: string = '视频号视频';
  private autoRequested: boolean = false;
  private pendingAuto: boolean = false;
  private autoActive: boolean = false;
  private autoFilled: boolean = false;
  private autoSent: boolean = false;
  private autoTicks: number = 0;
  private pollCount: number = 0;
  private autoUrl: string = '';
  private autoSeen: string[] = [];
  private noEditorTicks: number = 0;

  aboutToAppear(): void {
    let pending: string | undefined = AppStorage.get<string>('channelsLink');
    if (pending !== undefined && pending.length > 0) {
      this.shareLink = pending;
      this.autoRequested = true;
      AppStorage.setOrCreate('channelsLink', '');
    } else {
      this.readClipboard();
    }
  }

  aboutToDisappear(): void {
    this.autoActive = false;
    try {
      webview.WebCookieManager.saveCookieAsync();
    } catch (error) {
    }
  }

  private toast(message: string): void {
    this.getUIContext().getPromptAction().showToast({ message: message, duration: 2000 });
  }

  private async readClipboard(): Promise<void> {
    try {
      let board: pasteboard.SystemPasteboard = pasteboard.getSystemPasteboard();
      let hasData: boolean = await board.hasData();
      if (!hasData || this.shareLink.length > 0) {
        return;
      }
      let data: pasteboard.PasteData = await board.getData();
      let recordCount: number = data.getRecordCount();
      for (let i = 0; i < recordCount; i++) {
        let text: string = data.getRecord(i).toPlainText();
        if (text.length > 0) {
          let urlMatch: RegExpMatchArray | null = text.match(/https?:\/\/[^\s"'<>，。！？、）)】\]]+/);
          this.shareLink = urlMatch && urlMatch.length > 0 ? urlMatch[0].replace(/[.,;:]+$/, '') : text;
          return;
        }
      }
    } catch (error) {
    }
  }

  private helpersJs(): string {
    return 'function vis(e){var r;try{r=e.getBoundingClientRect();}catch(x){return false;}return r.width>1&&r.height>1;}'
      + 'function deepAll(sel){var out=[];function w(root){try{var a=root.querySelectorAll(sel);for(var i=0;i<a.length;i++)out.push(a[i]);}catch(e){}try{var all=root.querySelectorAll("*");for(var j=0;j<all.length;j++){var sr=all[j].shadowRoot;if(sr)w(sr);}}catch(e){}}w(document);return out;}'
      + 'function pickEditor(){var sels=["div.ql-editor",".ProseMirror","[contenteditable=true]","textarea","[role=textbox]"];'
      + 'for(var s=0;s<sels.length;s++){var es=deepAll(sels[s]);if(es.length>0)return es[es.length-1];}return null;}'
      + 'function fill(e,t){e.focus();var tag=e.tagName;'
      + 'if(tag!=="TEXTAREA"&&tag!=="INPUT"){try{var sel=window.getSelection();var rg=document.createRange();rg.selectNodeContents(e);sel.removeAllRanges();sel.addRange(rg);document.execCommand("delete");}catch(x){}}'
      + 'if(tag==="TEXTAREA"||tag==="INPUT"){try{var d=Object.getOwnPropertyDescriptor(e.constructor.prototype,"value");if(d&&d.set){d.set.call(e,t);}else{e.value=t;}}catch(x){try{e.value=t;}catch(y){}}'
      + 'e.dispatchEvent(new Event("input",{bubbles:true}));e.dispatchEvent(new Event("change",{bubbles:true}));return;}'
      + 'var ok=false;try{ok=document.execCommand("insertText",false,t);}catch(x){}if(!ok){try{e.textContent=t;}catch(x){}}'
      + 'e.dispatchEvent(new InputEvent("input",{bubbles:true,inputType:"insertText",data:t}));}'
      + 'function send(e){var bs=deepAll("button,[role=button]");'
      + 'for(var i=0;i<bs.length;i++){var t=(bs[i].innerText||bs[i].getAttribute("aria-label")||"").trim();if(t.indexOf("发送")>=0){bs[i].click();return true;}}'
      + 'try{e.focus();e.dispatchEvent(new KeyboardEvent("keydown",{key:"Enter",code:"Enter",keyCode:13,which:13,bubbles:true}));}catch(x){}return false;}';
  }

  private buildFillScript(url: string): string {
    return '(function(){try{' + this.helpersJs()
      + 'var url=' + jsStringLiteral(url) + ';var ed=pickEditor();if(!ed)return "NOEDITOR";fill(ed,url);return "FILLED";'
      + '}catch(e){return "NOEDITOR";}})();';
  }

  private buildSendScript(): string {
    return '(function(){try{' + this.helpersJs()
      + 'var ed=pickEditor();if(!ed)return "NOEDITOR";send(ed);return "SENT";'
      + '}catch(e){return "NOEDITOR";}})();';
  }

  private buildPollScript(): string {
    return '(function(){try{' + this.helpersJs()
      + 'var vs=deepAll("video");'
      + 'for(var k=0;k<vs.length;k++){try{var v=vs[k];if(!v.paused&&v.currentTime>0.2)continue;v.muted=true;if(v.play){var pr=v.play();if(pr&&pr.catch)pr.catch(function(){});}'
      + 'if(!v.__clicked){v.__clicked=true;try{v.click();var p=v.parentElement;for(var u=0;u<3&&p;u++){try{p.click();}catch(x2){}p=p.parentElement;}}catch(x){}}}catch(x){}}'
      + 'if(vs.length===0){try{var imgs=deepAll("img");for(var ii=0;ii<imgs.length;ii++){var im=imgs[ii];var src=(im.currentSrc||im.src||"");'
      + 'if((src.indexOf("finder.video.qq.com")>=0||src.indexOf("stodownload")>=0)&&!im.__clicked){var ir;try{ir=im.getBoundingClientRect();}catch(x){continue;}'
      + 'if(ir.width>60&&ir.height>40){im.__clicked=true;try{im.click();var pp=im.parentElement;for(var uu=0;uu<3&&pp;uu++){try{pp.click();}catch(x3){}pp=pp.parentElement;}}catch(x){}break;}}}}catch(x){}}'
      + 'var out=[];try{var rs=performance.getEntriesByType("resource");for(var q=0;q<rs.length;q++){var nm=rs[q].name||"";if(nm.indexOf("/20302/")>=0&&out.indexOf(nm)<0)out.push(nm);}}catch(x){}'
      + 'return JSON.stringify(out);'
      + '}catch(e){return "[]";}})();';
  }

  private startAuto(): void {
    if (this.busy || this.saving) {
      return;
    }
    let url: string = this.shareLink.trim();
    if (url.length === 0) {
      this.toast('请先在输入框粘贴视频号短链');
      return;
    }
    this.busy = true;
    this.ready = false;
    this.savedFx = false;
    this.autoActive = false;
    this.statusText = '正在重开元宝页面…（保持页面在前台）';
    this.pendingAuto = true;
    try {
      this.controller.loadUrl(YUANBAO_HOME);
      setTimeout((): void => {
        if (this.pendingAuto) {
          this.pendingAuto = false;
          this.beginAuto();
        }
      }, 3000);
    } catch (error) {
      this.pendingAuto = false;
      this.beginAuto();
    }
  }

  private beginAuto(): void {
    if (this.saving) {
      return;
    }
    let url: string = this.shareLink.trim();
    if (url.length === 0) {
      this.busy = false;
      return;
    }
    if (url.indexOf('http') !== 0) {
      url = 'https://weixin.qq.com/sph/' + url;
    }
    this.autoUrl = url;
    this.autoFilled = false;
    this.autoSent = false;
    this.autoTicks = 0;
    this.pollCount = 0;
    this.noEditorTicks = 0;
    this.autoSeen = [];
    this.ready = false;
    this.savedFx = false;
    this.busy = true;
    this.autoActive = true;
    this.statusText = '正在自动填入元宝并发送…（保持页面在前台）';
    hilog.info(LOG_DOMAIN, LOG_TAG, 'auto begin urlLen=%{public}d', url.length);
    try {
      this.controller.runJavaScript('try{performance.clearResourceTimings();}catch(e){}');
    } catch (error) {
    }
    this.autoTick();
  }

  private autoTick(): void {
    if (!this.autoActive) {
      return;
    }
    this.autoTicks++;
    let secs: number = Math.floor(this.autoTicks * TICK_MS / 1000);
    if (!this.ready) {
      if (!this.autoFilled) {
        let loginHint: string = this.autoTicks > 15 ? '，若未登录请先在下方页面登录元宝' : '';
        this.statusText = '正在把短链自动填入元宝…（已等待 ' + secs + ' 秒' + loginHint + '）';
      } else if (!this.autoSent) {
        this.statusText = '已填入短链，正在发送…（' + secs + ' 秒）';
      } else {
        this.statusText = '已发送，等待视频出现并自动播放、抓取直链…（' + secs + ' 秒）';
      }
    }
    if (this.autoTicks > MAX_TICKS) {
      this.autoActive = false;
      this.busy = false;
      this.statusText = '未抓到视频：请确认元宝已登录、视频已出现；可在元宝里手动发一次后点「抓取」';
      return;
    }
    let phase: string = !this.autoFilled ? 'fill' : (!this.autoSent ? 'send' : 'poll');
    let script: string;
    if (phase === 'fill') {
      script = this.buildFillScript(this.autoUrl);
    } else if (phase === 'send') {
      script = this.buildSendScript();
    } else {
      script = this.buildPollScript();
    }
    try {
      this.controller.runJavaScript(script, (err: Error, data: string) => {
        let dtext: string = (data === undefined || data === null) ? '' : data;
        hilog.info(LOG_DOMAIN, LOG_TAG, 'tick %{public}s d=%{public}s', phase, dtext.substring(0, 40));
        if (err === undefined || err === null) {
          this.handleTick(phase, dtext);
        }
        if (this.autoActive) {
          setTimeout((): void => {
            this.autoTick();
          }, TICK_MS);
        }
      });
    } catch (error) {
      setTimeout((): void => {
        this.autoTick();
      }, TICK_MS);
    }
  }

  private handleTick(phase: string, data: string): void {
    if (phase === 'fill') {
      if (data.indexOf('FILLED') >= 0) {
        this.autoFilled = true;
        this.statusText = '已填入短链，正在发送…';
      }
      return;
    }
    if (phase === 'send') {
      if (data.indexOf('SENT') >= 0) {
        this.autoSent = true;
        this.pollCount = 0;
        this.statusText = '已发送，等待视频出现并自动播放…';
      }
      return;
    }
    let urls: string[] = [];
    let re: RegExp = new RegExp('https?:[^"\\\\]+', 'g');
    let m: RegExpExecArray | null = re.exec(data);
    while (m !== null) {
      let u: string = m[0].replace(/\\\//g, '/').replace(/\\+$/, '');
      if (u.indexOf('/20302/') >= 0 && urls.indexOf(u) < 0) {
        urls.push(u);
      }
      m = re.exec(data);
    }
    if (this.pollCount === 0) {
      this.autoSeen = urls.slice();
      this.pollCount = 1;
      return;
    }
    let fresh: string[] = [];
    for (let i = 0; i < urls.length; i++) {
      if (this.autoSeen.indexOf(urls[i]) < 0) {
        fresh.push(urls[i]);
      }
    }
    if (urls.length > 0) {
      this.autoSeen = urls.slice();
    }
    if (fresh.length === 0) {
      return;
    }
    let picked: string = this.pickVideo(fresh);
    if (picked.length === 0) {
      return;
    }
    hilog.info(LOG_DOMAIN, LOG_TAG, 'auto picked len=%{public}d', picked.length);
    this.autoActive = false;
    this.busy = false;
    this.videoUrl = picked;
    this.ready = true;
    this.statusText = '已自动抓到视频，正在保存到相册…';
    this.saveVideo();
  }

  private isCover(url: string): boolean {
    let lower: string = url.toLowerCase();
    return lower.indexOf('picformat=') >= 0 || lower.indexOf('wxampicformat=') >= 0 ||
      lower.indexOf('/20304/') >= 0 || lower.indexOf('/20350/') >= 0 ||
      lower.indexOf('/20306/') >= 0 || lower.indexOf('/20308/') >= 0;
  }

  private pickVideo(urls: string[]): string {
    let segment: string = '';
    for (let i = 0; i < urls.length; i++) {
      let url: string = urls[i];
      let lower: string = url.toLowerCase();
      if (lower.indexOf('blob:') === 0 || !lower.startsWith('http')) {
        continue;
      }
      if (this.isCover(url)) {
        continue;
      }
      if (lower.indexOf('.mp4') >= 0 || lower.indexOf('/20302/') >= 0) {
        return url;
      }
      if ((lower.indexOf('.m4s') >= 0 || lower.indexOf('stodownload') >= 0) && segment.length === 0) {
        segment = url;
      }
    }
    return segment;
  }

  private async saveVideo(): Promise<void> {
    if (this.saving || this.videoUrl.length === 0) {
      return;
    }
    let context: common.Context | undefined = this.getUIContext().getHostContext();
    if (!context) {
      this.toast('获取应用上下文失败');
      return;
    }
    this.saving = true;
    this.savePercent = 0;
    try {
      let saved: boolean = await saveVideoToGallery(
        context,
        this.videoUrl,
        this.videoTitle,
        'https://yuanbao.tencent.com/',
        (percent: number): void => {
          this.savePercent = percent;
        }
      );
      hilog.info(LOG_DOMAIN, LOG_TAG, 'save result=%{public}s', saved ? 'ok' : 'cancel');
      if (saved) {
        this.savedFx = true;
      }
      this.toast(saved ? '已保存到相册' : '已取消保存');
    } catch (error) {
      let msg: string = error instanceof Error ? error.message : '保存失败，请重试';
      hilog.error(LOG_DOMAIN, LOG_TAG, 'save failed: %{public}s', msg);
      this.toast(msg);
    } finally {
      this.saving = false;
      this.savePercent = 0;
    }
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
          router.back();
        })
      Column({ space: 2 }) {
        Text('视频号抓取')
          .fontSize(17)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.text_primary'))
          .width('100%')
        Text('元宝登录态持久化 · 自动播放并抓取直链')
          .fontSize(11)
          .fontColor($r('app.color.text_secondary'))
          .width('100%')
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
    }
    .width('100%')
    .padding({ left: 12, right: 12, top: 10, bottom: 8 })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  linkBar() {
    Row({ space: 8 }) {
      TextArea({ text: this.shareLink, placeholder: '粘贴视频号短链 https://weixin.qq.com/sph/…' })
        .fontSize(12)
        .fontColor($r('app.color.text_primary'))
        .placeholderColor($r('app.color.text_tertiary'))
        .backgroundColor($r('app.color.card_bg_soft'))
        .borderRadius(10)
        .padding(8)
        .layoutWeight(1)
        .height(48)
        .onChange((value: string) => {
          this.shareLink = value;
        })
      Button('粘贴')
        .fontSize(12)
        .fontColor($r('app.color.brand'))
        .backgroundColor($r('app.color.brand_soft'))
        .height(44)
        .borderRadius(10)
        .onClick(() => {
          this.shareLink = '';
          this.readClipboard();
        })
    }
    .width('100%')
    .padding({ left: 12, right: 12, top: 4, bottom: 6 })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  bottomBar() {
    Column({ space: 8 }) {
      Text(this.statusText)
        .fontSize(12)
        .fontColor(this.ready ? $r('app.color.brand') : $r('app.color.text_secondary'))
        .width('100%')
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })

      if (this.saving) {
        Progress({ value: this.savePercent, total: 100, type: ProgressType.Linear })
          .width('100%')
          .height(4)
          .color($r('app.color.brand'))
          .backgroundColor($r('app.color.divider'))
      }

      Row({ space: 10 }) {
        Button() {
          Row({ space: 6 }) {
            if (this.busy) {
              LoadingProgress().width(16).height(16).color(Color.White)
            }
            Text(this.busy ? '处理中…' : '一键自动')
              .fontSize(15)
              .fontColor(Color.White)
          }
          .alignItems(VerticalAlign.Center)
        }
        .layoutWeight(1)
        .height(46)
        .borderRadius(14)
        .backgroundColor($r('app.color.brand'))
        .enabled(!this.busy && !this.saving)
        .opacity(this.busy || this.saving ? 0.7 : 1)
        .onClick(() => {
          this.startAuto();
        })

        Button(this.saving ? (this.savePercent + '%') : '保存到相册')
          .fontSize(15)
          .fontColor(Color.White)
          .layoutWeight(1)
          .height(46)
          .borderRadius(14)
          .backgroundColor(this.ready ? $r('app.color.brand') : $r('app.color.text_tertiary'))
          .enabled(this.ready && !this.saving)
          .onClick(() => {
            this.saveVideo();
          })
      }
      .width('100%')
    }
    .width('100%')
    .padding({ left: 12, right: 12, top: 8, bottom: 12 })
    .backgroundColor($r('app.color.card_bg'))
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      Column() {
        this.topBar()
        this.linkBar()
        Web({ src: YUANBAO_HOME, controller: this.controller })
          .width('100%')
          .layoutWeight(1)
          .javaScriptAccess(true)
          .domStorageAccess(true)
          .cacheMode(CacheMode.Default)
          .onPageEnd(() => {
            if (this.pendingAuto && this.shareLink.length > 0) {
              this.pendingAuto = false;
              setTimeout((): void => {
                this.beginAuto();
              }, 1200);
            } else if (this.autoRequested && this.shareLink.length > 0) {
              this.autoRequested = false;
              setTimeout((): void => {
                this.beginAuto();
              }, 1200);
            }
          })
        this.bottomBar()
      }
      .width('100%')
      .height('100%')
      .backgroundColor($r('app.color.page_bg'))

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
    }
    .width('100%')
    .height('100%')
  }
}

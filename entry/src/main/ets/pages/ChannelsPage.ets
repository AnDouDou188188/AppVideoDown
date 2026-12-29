import { common } from '@kit.AbilityKit';
import { pasteboard } from '@kit.BasicServicesKit';
import { router } from '@kit.ArkUI';
import { webview } from '@kit.ArkWeb';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { saveVideoToGallery } from '../service/VideoSaver';
import { SaveDonePanel } from '../components/SaveDonePanel';

const YUANBAO_HOME: string = 'https://yuanbao.tencent.com/';
const LOG_DOMAIN: number = 0x1024;
const LOG_TAG: string = 'ChannelsPage';
const TICK_MS: number = 800;
const MAX_TICKS: number = 90;
const FILL_TIMEOUT_TICKS: number = 15;
const SEND_TIMEOUT_TICKS: number = 10;
const POLL_TIMEOUT_TICKS: number = 50;
const VIDEO_NO_PLAY_TICKS: number = 30;
const REAL_NO_URL_TICKS: number = 10;
const STALE_ACCEPT_TICKS: number = 2;

class PollSnapshot {
  urls: string[] = [];
  srcs: string[] = [];
  hasVideo: boolean = false;
  real: boolean = false;
  playing: boolean = false;
  readyState: number = 0;
}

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
  private schemeHandler: webview.WebSchemeHandler = new webview.WebSchemeHandler();
  private snifferReady: boolean = false;
  private netUrls: string[] = [];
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
  private pollTicks: number = 0;
  private noVideoTicks: number = 0;
  private hasVideoTicks: number = 0;
  private realTicks: number = 0;
  private noUrlTicks: number = 0;
  private autoGen: number = 0;
  private jsSeq: number = 0;
  private jsPendingSeq: number = 0;

  aboutToAppear(): void {
    this.setupSniffer();
    let pending: string | undefined = AppStorage.get<string>('channelsLink');
    if (pending !== undefined && pending.length > 0) {
      this.shareLink = pending;
      this.autoRequested = true;
      AppStorage.setOrCreate('channelsLink', '');
    }
  }

  private setupSniffer(): void {
    try {
      this.schemeHandler.onRequestStart((request: webview.WebSchemeHandlerRequest,
        handler: webview.WebResourceHandler): boolean => {
        try {
          this.captureNetUrl(request.getRequestUrl());
        } catch (error) {
        }
        return false;
      });
      this.schemeHandler.onRequestStop((request: webview.WebSchemeHandlerRequest): void => {
      });
    } catch (error) {
      hilog.warn(LOG_DOMAIN, LOG_TAG, 'sniffer setup failed');
    }
  }

  private attachSniffer(): void {
    if (this.snifferReady) {
      return;
    }
    try {
      this.controller.setWebSchemeHandler('https', this.schemeHandler);
      this.controller.setWebSchemeHandler('http', this.schemeHandler);
      this.snifferReady = true;
      hilog.info(LOG_DOMAIN, LOG_TAG, 'sniffer attached');
    } catch (error) {
      hilog.warn(LOG_DOMAIN, LOG_TAG, 'sniffer attach failed');
    }
  }

  private captureNetUrl(raw: string): void {
    if (raw.length === 0) {
      return;
    }
    let lower: string = raw.toLowerCase();
    if (lower.indexOf('http') !== 0) {
      return;
    }
    if (this.isCover(raw)) {
      return;
    }
    if (lower.indexOf('/20302/') < 0 && lower.indexOf('stodownload') < 0 &&
      lower.indexOf('finder.video.qq.com') < 0 &&
      !/\.(mp4|m4s|mov|m4v|webm)(\?|#|$)/.test(lower)) {
      return;
    }
    if (this.netUrls.indexOf(raw) < 0) {
      this.netUrls.push(raw);
      if (this.netUrls.length > 40) {
        this.netUrls.shift();
      }
      hilog.info(LOG_DOMAIN, LOG_TAG, 'net url len=%{public}d auto=%{public}s',
        raw.length, this.autoActive ? '1' : '0');
    }
  }

  aboutToDisappear(): void {
    this.autoActive = false;
    this.autoGen++;
    this.jsPendingSeq = 0;
    try {
      webview.WebCookieManager.saveCookieAsync();
    } catch (error) {
    }
  }

  private docStartScripts(): ScriptItem[] {
    let items: ScriptItem[] = [
      { script: this.buildDocStartScript(), scriptRules: ['*'] }
    ];
    return items;
  }

  private toast(message: string, duration: number = 2000): void {
    this.getUIContext().getPromptAction().showToast({ message: message, duration: duration });
  }

  private async readClipboard(autoStart: boolean): Promise<void> {
    try {
      let board: pasteboard.SystemPasteboard = pasteboard.getSystemPasteboard();
      let hasData: boolean = await board.hasData();
      if (!hasData || (this.shareLink.length > 0 && !autoStart)) {
        return;
      }
      let data: pasteboard.PasteData = await board.getData();
      let recordCount: number = data.getRecordCount();
      let found: string = '';
      for (let i = 0; i < recordCount; i++) {
        let text: string = data.getRecord(i).toPlainText();
        if (text.length > 0) {
          let urlMatch: RegExpMatchArray | null = text.match(/https?:\/\/[^\s"'<>，。！？、）)】\]]+/);
          found = urlMatch && urlMatch.length > 0 ? urlMatch[0].replace(/[.,;:]+$/, '') : text.trim();
          break;
        }
      }
      if (found.length === 0) {
        return;
      }
      AppStorage.setOrCreate('pbAuthed', '1');
      if (autoStart) {
        if (found.indexOf('http') !== 0) {
          return;
        }
        if (found.indexOf('weixin.qq.com/sph') < 0 && found.indexOf('/sph/') < 0 &&
          found.indexOf('channels.weixin.qq.com') < 0) {
          return;
        }
        this.shareLink = found;
        if (!this.busy && !this.saving) {
          this.startAuto();
        }
        return;
      }
      this.shareLink = found;
    } catch (error) {
      hilog.warn(LOG_DOMAIN, LOG_TAG, 'clipboard read failed');
      if (autoStart) {
        this.toast('检测到剪贴板有新内容，点「粘贴」自动抓取并保存');
      }
    }
  }

  private helpersJs(): string {
    return 'function vis(e){var r;try{r=e.getBoundingClientRect();}catch(x){return false;}return r.width>1&&r.height>1;}'
      + 'function deepAll(sel){var out=[];function w(root){try{var a=root.querySelectorAll(sel);for(var i=0;i<a.length;i++)out.push(a[i]);}catch(e){}try{var all=root.querySelectorAll("*");for(var j=0;j<all.length;j++){var el=all[j];var sr=el.shadowRoot;if(sr)w(sr);if(el.tagName==="IFRAME"){try{var idoc=el.contentDocument;if(idoc)w(idoc);}catch(e2){}}}}catch(e){}}w(document);return out;}'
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

  private hookJs(): string {
    return 'if(!window.__vdHook){window.__vdHook=1;'
      + 'try{performance.setResourceTimingBufferSize(30000);}catch(e){}'
      + 'var U=window.__vdUrls=window.__vdUrls||[];'
      + 'function N(u){if(!u||typeof u!=="string")return "";try{u=u.replace(/\\\\\\//g,"/");u=u.replace(/\\\\u0026/gi,"&");u=u.replace(/\\\\u003d/gi,"=");u=u.replace(/\\\\u003f/gi,"?");u=u.replace(/&amp;/g,"&");}catch(e){}return u;}'
      + 'function M(u){if(!u)return false;var s=u.toLowerCase();if(s.indexOf("blob:")===0||s.indexOf("data:")===0)return false;'
      + 'if(s.indexOf("picformat=")>=0||s.indexOf("/20304/")>=0||s.indexOf("/20350/")>=0||s.indexOf("/20306/")>=0||s.indexOf("/20308/")>=0)return false;'
      + 'if(s.indexOf("/20302/")>=0||s.indexOf("stodownload")>=0||s.indexOf("finder.video.qq.com")>=0)return true;'
      + 'if(/\\.(mp4|m4s|mov|m4v|webm)(\\?|#|$)/.test(s))return true;return false;}'
      + 'function A(u){try{u=N(u);if(!u||!/^https?:/i.test(u))return;if(!M(u))return;if(U.indexOf(u)<0){U.push(u);if(U.length>40)U.shift();}}catch(e){}}'
      + 'window.__vdAdd=A;'
      + 'function S(t){try{if(!t||typeof t!=="string"||t.length<20||t.length>4000000)return;'
      + 'if(t.indexOf("20302")<0&&t.indexOf("stodownload")<0&&t.indexOf("finder.video")<0)return;'
      + 'var s=t.replace(/\\\\\\//g,"/");s=s.replace(/\\\\u0026/gi,"&");s=s.replace(/&amp;/g,"&");'
      + 'var re=/https?:[^"\\s<>\\\\]+/g;var m;var n=0;while((m=re.exec(s))!==null&&n<50){A(m[0]);n++;}}catch(e){}}'
      + 'try{var XP=XMLHttpRequest.prototype;var oo=XP.open;var os=XP.send;'
      + 'XP.open=function(m,u){try{this.__vdu=N(String(u));}catch(e){}return oo.apply(this,arguments);};'
      + 'XP.send=function(){var x=this;try{x.addEventListener("load",function(){try{if(x.__vdu)A(x.__vdu);'
      + 'if(x.responseType===""||x.responseType==="text")S(x.responseText);else if(x.responseType==="json"&&x.response)S(JSON.stringify(x.response));}catch(e){}});}catch(e){}return os.apply(this,arguments);};}catch(e){}'
      + 'try{if(window.fetch){var of=window.fetch;window.fetch=function(input,init){var u="";'
      + 'try{u=typeof input==="string"?input:(input&&input.url?input.url:"");}catch(e){}try{A(u);}catch(e){}'
      + 'var p=of.apply(this,arguments);try{if(p&&p.then)p.then(function(r){try{if(!r||!r.clone||!r.headers)return;'
      + 'var ct=r.headers.get("content-type")||"";if(ct.indexOf("json")<0)return;r.clone().text().then(S,function(){});}catch(e){}},function(){});}catch(e){}return p;};}}catch(e){}'
      + 'try{if(window.PerformanceObserver){var o=new PerformanceObserver(function(l){try{var es=l.getEntries();for(var i=0;i<es.length;i++)A(es[i].name||"");}catch(e){}});o.observe({entryTypes:["resource"]});}}catch(e){}'
      + 'try{var rs=performance.getEntriesByType("resource");for(var q=0;q<rs.length;q++)A(rs[q].name||"");}catch(e){}'
      + '}';
  }

  private buildDocStartScript(): string {
    return '(function(){try{' + this.hookJs() + '}catch(e){}})();';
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
    return '(function(){try{' + this.hookJs() + this.helpersJs()
      + 'var v=window.__vdVideo;'
      + 'if(!v||!v.isConnected||v.tagName!=="VIDEO"){v=null;var vs=deepAll("video");var best=-1;'
      + 'for(var k=0;k<vs.length;k++){try{var c=vs[k];if(!c.isConnected)continue;var sc=(c.readyState||0)*10;'
      + 'var cw=0;try{cw=c.videoWidth||0;}catch(e){}if(cw>0)sc+=5;if(sc>best){best=sc;v=c;}}catch(e){}}'
      + 'window.__vdVideo=v;}'
      + 'var U=window.__vdUrls||[];var srcs=[];var hasVideo=false;var real=false;var playing=false;var ready=0;'
      + 'if(v){hasVideo=true;try{'
      + 'var csrc=v.currentSrc||v.src||"";'
      + 'if(csrc&&csrc.indexOf("http")===0&&csrc.indexOf("blob:")!==0){if(srcs.indexOf(csrc)<0)srcs.push(csrc);if(window.__vdAdd)window.__vdAdd(csrc);}'
      + 'try{var ss=v.getElementsByTagName("source");for(var si=0;si<ss.length;si++){var su=ss[si].src||"";'
      + 'if(su&&su.indexOf("http")===0&&su.indexOf("blob:")!==0){if(srcs.indexOf(su)<0)srcs.push(su);if(window.__vdAdd)window.__vdAdd(su);}}}catch(e){}'
      + 'ready=v.readyState||0;'
      + 'var dur=0;try{dur=v.duration||0;}catch(e){}'
      + 'var vw=0;try{vw=v.videoWidth||0;}catch(e){}'
      + 'var cur=0;try{cur=v.currentTime||0;}catch(e){}'
      + 'var paused=true;try{paused=v.paused;}catch(e){}'
      + 'if(ready>=2&&vw>0&&dur>0)real=true;'
      + 'if(real&&!paused&&cur>0)playing=true;'
      + 'if(real){window.__vdRealTicks=(window.__vdRealTicks||0)+1;}else{window.__vdRealTicks=0;}'
      + 'if(real&&window.__vdRealTicks===2&&U.length===0&&!window.__vdRetry){window.__vdRetry=1;try{v.load();}catch(e){}}'
      + 'if(!playing){try{v.muted=true;}catch(e){}'
      + 'try{var pr=v.play();if(pr&&pr.catch)pr.catch(function(){});}catch(e){}'
      + 'if(!v.__vdClicked){v.__vdClicked=true;try{v.click();var p=v.parentElement;for(var u=0;u<3&&p;u++){try{p.click();}catch(e2){}p=p.parentElement;}}catch(e){}}}'
      + '}catch(e){}}'
      + 'if(!v){try{var imgs=deepAll("img");for(var ii=0;ii<imgs.length;ii++){var im=imgs[ii];var isrc=(im.currentSrc||im.src||"");'
      + 'if((isrc.indexOf("finder.video.qq.com")>=0||isrc.indexOf("stodownload")>=0)&&!im.__clicked){var ir;try{ir=im.getBoundingClientRect();}catch(e){continue;}'
      + 'if(ir.width>60&&ir.height>40){im.__clicked=true;try{im.click();var pp=im.parentElement;for(var uu=0;uu<3&&pp;uu++){try{pp.click();}catch(e3){}pp=pp.parentElement;}}catch(e){}break;}}}}catch(e){}}'
      + 'U=window.__vdUrls||[];'
      + 'return JSON.stringify({urls:U.slice(),srcs:srcs,hasVideo:hasVideo,real:real,playing:playing,readyState:ready});'
      + '}catch(e){return "{}";}})();';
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
    this.autoGen++;
    this.jsPendingSeq = 0;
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
    this.pollTicks = 0;
    this.noVideoTicks = 0;
    this.hasVideoTicks = 0;
    this.realTicks = 0;
    this.noUrlTicks = 0;
    this.autoSeen = [];
    this.netUrls = [];
    this.ready = false;
    this.savedFx = false;
    this.busy = true;
    this.autoActive = true;
    this.autoGen++;
    this.jsPendingSeq = 0;
    let gen: number = this.autoGen;
    this.statusText = '正在自动填入元宝并发送…（保持页面在前台）';
    hilog.info(LOG_DOMAIN, LOG_TAG, 'auto begin urlLen=%{public}d gen=%{public}d', url.length, gen);
    try {
      this.controller.runJavaScript(
        'try{window.__vdVideo=null;window.__vdRetry=0;window.__vdRealTicks=0;}catch(e){}');
    } catch (error) {
    }
    this.autoTick(gen);
  }

  private autoTick(gen: number): void {
    if (!this.autoActive || gen !== this.autoGen) {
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
      }
    }
    if (this.autoTicks > MAX_TICKS) {
      this.abortAuto('抓取超时：请确认元宝已登录且视频已出现后重新点「一键自动」');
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
    setTimeout((): void => {
      this.autoTick(gen);
    }, TICK_MS);
    if (this.jsPendingSeq !== 0) {
      return;
    }
    let seq: number = ++this.jsSeq;
    this.jsPendingSeq = seq;
    try {
      this.controller.runJavaScript(script, (err: Error, data: string) => {
        if (this.jsPendingSeq === seq) {
          this.jsPendingSeq = 0;
        }
        if (!this.autoActive || gen !== this.autoGen) {
          return;
        }
        let dtext: string = (data === undefined || data === null) ? '' : data;
        if (err === undefined || err === null) {
          this.handleTick(phase, dtext);
        } else {
          hilog.warn(LOG_DOMAIN, LOG_TAG, 'tick %{public}s err=%{public}s', phase, String(err));
        }
      });
    } catch (error) {
      this.jsPendingSeq = 0;
      hilog.warn(LOG_DOMAIN, LOG_TAG, 'tick %{public}s runJavaScript threw', phase);
    }
  }

  private abortAuto(message: string): void {
    this.autoActive = false;
    this.autoGen++;
    this.jsPendingSeq = 0;
    this.busy = false;
    this.pendingAuto = false;
    this.autoRequested = false;
    this.noEditorTicks = 0;
    this.statusText = message;
    hilog.info(LOG_DOMAIN, LOG_TAG, 'auto abort: %{public}s', message);
    this.toast('已停止等待，请查看下方提示');
  }

  private parseSnapshot(data: string): PollSnapshot {
    let snap: PollSnapshot = new PollSnapshot();
    if (data.length === 0 || data.indexOf('{') < 0) {
      return snap;
    }
    try {
      let raw: PollSnapshot = JSON.parse(data) as PollSnapshot;
      if (raw.urls !== undefined && Array.isArray(raw.urls)) {
        snap.urls = raw.urls;
      }
      if (raw.srcs !== undefined && Array.isArray(raw.srcs)) {
        snap.srcs = raw.srcs;
      }
      snap.hasVideo = raw.hasVideo === true;
      snap.real = raw.real === true;
      snap.playing = raw.playing === true;
      snap.readyState = typeof raw.readyState === 'number' ? raw.readyState : 0;
    } catch (error) {
      snap = new PollSnapshot();
    }
    return snap;
  }

  private handleTick(phase: string, data: string): void {
    if (phase === 'fill') {
      if (data.indexOf('FILLED') >= 0) {
        this.autoFilled = true;
        this.noEditorTicks = 0;
        this.statusText = '已填入短链，正在发送…';
      } else {
        this.noEditorTicks++;
        if (this.noEditorTicks >= FILL_TIMEOUT_TICKS) {
          this.abortAuto('未找到元宝输入框：请确认元宝已登录并正常加载后重试');
        }
      }
      return;
    }
    if (phase === 'send') {
      if (data.indexOf('SENT') >= 0) {
        this.autoSent = true;
        this.pollCount = 0;
        this.noEditorTicks = 0;
        this.netUrls = [];
        this.statusText = '已发送，等待视频出现并自动播放…';
      } else {
        this.noEditorTicks++;
        if (this.noEditorTicks >= SEND_TIMEOUT_TICKS) {
          this.abortAuto('短链已填入但发送失败：请在页面中手动发送后重新点「一键自动」');
        }
      }
      return;
    }
    let snap: PollSnapshot = this.parseSnapshot(data);
    let combined: string[] = snap.urls.slice();
    for (let i = 0; i < this.netUrls.length; i++) {
      if (combined.indexOf(this.netUrls[i]) < 0) {
        combined.push(this.netUrls[i]);
      }
    }
    let seenBefore: string[] = this.autoSeen.slice();
    let fresh: string[] = [];
    if (this.pollCount === 0) {
      this.pollCount = 1;
      for (let i = 0; i < this.netUrls.length; i++) {
        fresh.push(this.netUrls[i]);
      }
      this.autoSeen = combined.slice();
    } else {
      for (let i = 0; i < combined.length; i++) {
        if (seenBefore.indexOf(combined[i]) < 0) {
          fresh.push(combined[i]);
        }
      }
      if (combined.length > 0) {
        this.autoSeen = combined.slice();
      }
    }
    this.pollTicks++;
    if (snap.real) {
      this.realTicks++;
      this.hasVideoTicks = 0;
      this.noVideoTicks = 0;
    } else if (snap.hasVideo) {
      this.realTicks = 0;
      this.hasVideoTicks++;
      this.noVideoTicks = 0;
    } else {
      this.realTicks = 0;
      this.hasVideoTicks = 0;
      this.noVideoTicks++;
    }
    hilog.info(LOG_DOMAIN, LOG_TAG,
      'poll t=%{public}d hv=%{public}s real=%{public}s play=%{public}s urls=%{public}d fresh=%{public}d srcs=%{public}d',
      this.pollTicks, snap.hasVideo ? '1' : '0', snap.real ? '1' : '0', snap.playing ? '1' : '0',
      snap.urls.length, fresh.length, snap.srcs.length);

    let picked: string = '';
    if (fresh.length > 0) {
      picked = this.pickVideo(fresh);
    }
    if (picked.length === 0 && snap.srcs.length > 0) {
      picked = this.pickVideo(snap.srcs);
    }
    if (picked.length === 0 && snap.real && this.realTicks >= STALE_ACCEPT_TICKS) {
      picked = this.pickVideo(combined);
    }
    if (picked.length === 0 && this.netUrls.length > 0 && this.realTicks >= STALE_ACCEPT_TICKS) {
      picked = this.pickVideo(this.netUrls);
    }
    if (picked.length > 0) {
      hilog.info(LOG_DOMAIN, LOG_TAG, 'auto picked len=%{public}d real=%{public}s',
        picked.length, snap.real ? '1' : '0');
      this.autoActive = false;
      this.autoGen++;
      this.jsPendingSeq = 0;
      this.netUrls = [];
      this.busy = false;
      this.autoRequested = false;
      this.videoUrl = picked;
      this.ready = true;
      this.statusText = '已自动抓到视频，正在保存到相册…';
      this.saveVideo();
      return;
    }

    if (snap.real) {
      this.noUrlTicks++;
      let mode: string = snap.playing ? '视频正在播放' : '视频已加载';
      this.statusText = mode + '，正在提取真实直链…（已等待 ' + this.pollTicks + ' 轮）';
      if (this.noUrlTicks >= REAL_NO_URL_TICKS) {
        this.abortAuto('已检测到视频播放但未捕获到直链：请重新点「一键自动」重试');
      }
    } else if (snap.hasVideo) {
      this.noUrlTicks = 0;
      this.statusText = '检测到视频元素，等待画面加载完成…（已等待 ' + this.pollTicks + ' 轮）';
      if (this.hasVideoTicks >= VIDEO_NO_PLAY_TICKS) {
        this.abortAuto('视频未能加载播放，无法获取真实直链：请重新点「一键自动」重试');
      }
    } else {
      this.noUrlTicks = 0;
      this.statusText = '已发送，等待视频出现并自动抓取直链…（已等待 ' + this.pollTicks + ' 轮）';
      if (this.noVideoTicks >= POLL_TIMEOUT_TICKS) {
        this.abortAuto('未检测到视频画面：请确认元宝已登录且短链已发送，然后重新点「一键自动」');
      }
    }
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
      if (lower.indexOf('/20302/') < 0 &&
        /\.(jpg|jpeg|png|webp|gif|heic|bmp)(\?|#|$)/.test(lower)) {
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
      if (saved) {
        this.toast('视频保存完毕，已存入相册', 3000);
      } else {
        this.toast('已取消保存');
      }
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
      PasteButton({
        icon: PasteIconStyle.LINES,
        text: PasteDescription.PASTE,
        buttonType: ButtonType.Capsule
      })
        .fontSize(12)
        .fontColor($r('app.color.brand'))
        .backgroundColor($r('app.color.brand_soft'))
        .height(44)
        .onClick((event: ClickEvent, result: PasteButtonOnClickResult) => {
          if (result !== PasteButtonOnClickResult.SUCCESS) {
            return;
          }
          this.shareLink = '';
          this.readClipboard(false).then((): void => {
            if (this.shareLink.length > 0 && !this.busy && !this.saving) {
              this.startAuto();
            }
          });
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
          .javaScriptOnDocumentStart(this.docStartScripts())
          .cacheMode(CacheMode.Default)
          .onControllerAttached(() => {
            this.attachSniffer();
          })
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
          SaveDonePanel({
            titleText: '视频保存完毕',
            subtitleText: '已存入手机相册，可在相册中查看',
            onClose: (): void => {
              this.savedFx = false;
            }
          })
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Center)
        .backgroundColor('rgba(0,0,0,0.62)')
        .hitTestBehavior(HitTestMode.Block)
        .onClick(() => {
          this.savedFx = false;
        })
      }
    }
    .width('100%')
    .height('100%')
  }
}

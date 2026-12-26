import { http } from '@kit.NetworkKit';
import { VideoInfo } from '../model/VideoInfo';

const CHANNELS_ORIGIN: string = 'https://channels.weixin.qq.com';
const CHANNELS_REFERER: string = 'https://channels.weixin.qq.com/';
const PREVIEW_API: string = 'https://channels.weixin.qq.com/finder-preview/api/feed/get_feed_info';

const DESKTOP_UA: string =
  'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36';

class ChannelsRef {
  shortUri: string = '';
  token: string = '';
  exportId: string = '';
  objectId: string = '';
  error: string = '';

  usable(): boolean {
    return this.shortUri.length > 0 || this.exportId.length > 0 || this.objectId.length > 0;
  }
}

class ChannelsFeed {
  ok: boolean = false;
  title: string = '';
  author: string = '';
  coverUrl: string = '';
  videoUrl: string = '';
  decodeKey: string = '';
  width: number = 0;
  height: number = 0;
  message: string = '';
}

function jsonEscape(value: string): string {
  let out: string = '';
  for (let i = 0; i < value.length; i++) {
    let ch: string = value.charAt(i);
    let code: number = value.charCodeAt(i);
    if (ch === '"') {
      out += '\\"';
    } else if (ch === '\\') {
      out += '\\\\';
    } else if (ch === '\n') {
      out += '\\n';
    } else if (ch === '\r') {
      out += '\\r';
    } else if (ch === '\t') {
      out += '\\t';
    } else if (code < 0x20) {
      out += ' ';
    } else {
      out += ch;
    }
  }
  return out;
}

function decodeJsonText(value: string): string {
  if (value.length === 0) {
    return '';
  }
  let result: string = value;
  result = result.replace(/\\u([0-9a-fA-F]{4})/g, (match: string, hex: string): string => {
    return String.fromCharCode(parseInt(hex, 16));
  });
  result = result.replace(/\\\//g, '/');
  result = result.replace(/\\n/g, ' ');
  result = result.replace(/\\t/g, ' ');
  result = result.replace(/\\r/g, ' ');
  result = result.replace(/\\"/g, '"');
  result = result.replace(/\\u002F/gi, '/');
  result = result.replace(/\\u0026/gi, '&');
  result = result.replace(/&amp;/g, '&');
  return result.trim();
}

function queryParam(url: string, key: string): string {
  let matched: RegExpMatchArray | null =
    url.match(new RegExp('[?&]' + key + '=([^&#]+)'));
  if (matched && matched.length > 1) {
    try {
      return decodeURIComponent(matched[1]);
    } catch (error) {
      return matched[1];
    }
  }
  return '';
}

function parseRef(rawInput: string): ChannelsRef {
  let ref: ChannelsRef = new ChannelsRef();
  let url: string = rawInput.trim();
  if (url.length === 0) {
    ref.error = '未发现视频号链接';
    return ref;
  }

  ref.token = queryParam(url, 'token');
  if (ref.token.length === 0) {
    ref.token = queryParam(url, 'generalToken');
  }
  let eid: string = queryParam(url, 'eid');
  if (eid.length === 0) {
    eid = queryParam(url, 'exportId');
  }
  let queryId: string = queryParam(url, 'id');

  let shortMatch: RegExpMatchArray | null = url.match(/\/sph\/([A-Za-z0-9_\-]+)/i);
  if (shortMatch && shortMatch.length > 1) {
    ref.shortUri = shortMatch[1];
  }
  if (ref.shortUri.length === 0 && queryId.length > 0 &&
    /finder-preview\/pages\/sph/i.test(url)) {
    ref.shortUri = queryId;
  }

  let exportMatch: RegExpMatchArray | null = url.match(/export\/([A-Za-z0-9_\-+\/=]+)/i);
  if (exportMatch && exportMatch.length > 1) {
    ref.exportId = exportMatch[1];
  }
  if (ref.exportId.length === 0) {
    ref.exportId = eid;
  }

  if (ref.shortUri.length === 0 && ref.exportId.length === 0) {
    if (/^[0-9]{8,}$/.test(url)) {
      ref.objectId = url;
    } else if (/^[A-Za-z0-9_\-]{6,64}$/.test(url)) {
      ref.shortUri = url;
    }
  }

  if (!ref.usable()) {
    ref.error = '无法识别视频号标识，请粘贴完整的分享链接';
  }
  return ref;
}

function jsonStringValue(json: string, key: string): string {
  let pattern: RegExp = new RegExp('"' + key + '"\\s*:\\s*"((?:[^"\\\\]|\\\\.)*)"');
  let matched: RegExpMatchArray | null = json.match(pattern);
  if (matched && matched.length > 1) {
    return decodeJsonText(matched[1]);
  }
  return '';
}

function nestedString(json: string, nodeKey: string, field: string): string {
  let pattern: RegExp = new RegExp(
    '"' + nodeKey + '"\\s*:\\s*\\{[^{}]*?"' + field + '"\\s*:\\s*"([^"]*)"'
  );
  let matched: RegExpMatchArray | null = json.match(pattern);
  if (matched && matched.length > 1) {
    return decodeJsonText(matched[1]);
  }
  return '';
}

function nestedNumber(json: string, nodeKey: string, field: string): number {
  let pattern: RegExp = new RegExp(
    '"' + nodeKey + '"\\s*:\\s*\\{[^{}]*?"' + field + '"\\s*:\\s*(\\d+)'
  );
  let matched: RegExpMatchArray | null = json.match(pattern);
  if (matched && matched.length > 1) {
    return parseInt(matched[1], 10);
  }
  return 0;
}

function pickVideoUrl(json: string): string {
  let url: string = nestedString(json, 'h264VideoInfo', 'videoUrl');
  if (url.length === 0) {
    url = nestedString(json, 'h265VideoInfo', 'videoUrl');
  }
  if (url.length === 0) {
    url = jsonStringValue(json, 'videoUrl');
  }
  return url;
}

function pickDecodeKey(json: string): string {
  let key: string = nestedString(json, 'h264VideoInfo', 'decodeKey');
  if (key.length === 0) {
    key = nestedString(json, 'h265VideoInfo', 'decodeKey');
  }
  if (key.length === 0) {
    key = jsonStringValue(json, 'decodeKey');
  }
  return key;
}

async function fetchFeedInfo(ref: ChannelsRef): Promise<ChannelsFeed> {
  let feed: ChannelsFeed = new ChannelsFeed();

  let body: string = '{"baseReq":{"generalToken":"' + jsonEscape(ref.token) + '"';
  if (ref.shortUri.length > 0) {
    body += ',"shortUri":"' + jsonEscape(ref.shortUri) + '"';
  } else if (ref.exportId.length > 0) {
    body += ',"exportId":"' + jsonEscape(ref.exportId) + '"';
  } else {
    body += ',"objectId":"' + jsonEscape(ref.objectId) + '"';
  }
  body += '}';

  let headers: Record<string, string> = {
    'Content-Type': 'application/json',
    'Accept': 'application/json, text/plain, */*',
    'Origin': CHANNELS_ORIGIN,
    'Referer': CHANNELS_REFERER,
    'User-Agent': DESKTOP_UA
  };
  let options: http.HttpRequestOptions = {
    method: http.RequestMethod.POST,
    header: headers,
    extraData: body,
    expectDataType: http.HttpDataType.STRING,
    usingCache: false,
    connectTimeout: 12000,
    readTimeout: 20000,
    maxLimit: 1024 * 1024
  };

  let client: http.HttpRequest = http.createHttp();
  let response: http.HttpResponse;
  try {
    response = await client.request(PREVIEW_API, options);
  } catch (error) {
    client.destroy();
    throw new Error('网络连接失败，请检查网络后重试');
  }
  client.destroy();

  let text: string = typeof response.result === 'string' ? response.result : '';
  if (text.length === 0) {
    feed.message = '视频号接口无响应';
    return feed;
  }

  let rootCode: RegExpMatchArray | null = text.match(/^\s*\{\s*"errCode"\s*:\s*(-?\d+)/);
  if (rootCode && rootCode.length > 1 && parseInt(rootCode[1], 10) !== 0) {
    let msg: string = jsonStringValue(text, 'errMsg');
    feed.message = msg.length > 0 ? msg : ('errCode=' + rootCode[1]);
    return feed;
  }

  let typeMatch: RegExpMatchArray | null =
    text.match(/"errMsg"\s*:\s*\{[^{}]*?"type"\s*:\s*(-?\d+)/);
  let errType: number = 0;
  if (typeMatch && typeMatch.length > 1) {
    errType = parseInt(typeMatch[1], 10);
  }
  let messageMatch: RegExpMatchArray | null = text.match(/"message"\s*:\s*"([^"]*)"/);
  if (messageMatch && messageMatch.length > 1) {
    feed.message = decodeJsonText(messageMatch[1]);
  }

  feed.title = jsonStringValue(text, 'description');
  feed.author = jsonStringValue(text, 'nickname');
  feed.coverUrl = jsonStringValue(text, 'coverUrl');
  feed.videoUrl = pickVideoUrl(text);
  feed.decodeKey = pickDecodeKey(text);
  if (feed.videoUrl.length > 0) {
    feed.width = nestedNumber(text, 'h264VideoInfo', 'width');
    feed.height = nestedNumber(text, 'h264VideoInfo', 'height');
  }

  feed.ok = errType === 0 && (feed.videoUrl.length > 0 || feed.title.length > 0);
  if (errType !== 0 && feed.message.length === 0) {
    feed.message = '该内容在预览场景不可用（errMsg.type=' + errType + '）';
  }
  return feed;
}

export async function resolveChannelsVideo(rawUrl: string): Promise<VideoInfo> {
  let ref: ChannelsRef = parseRef(rawUrl);
  if (!ref.usable()) {
    throw new Error(ref.error.length > 0 ? ref.error : '无法识别视频号链接');
  }

  let feed: ChannelsFeed = await fetchFeedInfo(ref);

  if (feed.videoUrl.length > 0) {
    let info: VideoInfo = new VideoInfo();
    info.platform = '微信视频';
    info.referer = CHANNELS_REFERER;
    info.title = feed.title.length > 0 ? feed.title : '视频号视频';
    info.author = feed.author;
    info.coverUrl = feed.coverUrl;
    info.videoUrl = feed.videoUrl;
    info.decodeKey = feed.decodeKey;
    info.width = feed.width;
    info.height = feed.height;
    return info;
  }

  if (ref.token.length === 0) {
    let suffix: string = feed.message.length > 0 ? '（接口返回：' + feed.message + '）' : '';
    throw new Error('视频号短链不含授权令牌，服务端不会下发视频' + suffix +
      '。请在微信中打开该视频，点「…」→「复制链接」，得到形如 ' +
      'channels.weixin.qq.com/finder-preview/pages/feed?token=…&eid=… 的链接后再粘贴解析，' +
      '或直接粘贴视频直链。');
  }

  let reason: string = feed.message.length > 0 ? feed.message : '内容可能已删除或接口已变更';
  throw new Error('视频号接口未返回视频地址：' + reason);
}

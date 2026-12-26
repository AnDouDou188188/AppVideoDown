import { http } from '@kit.NetworkKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { VideoInfo } from '../model/VideoInfo';
import { resolveChannelsVideo } from './WechatChannels';

const MOBILE_UA: string =
  'Mozilla/5.0 (iPhone; CPU iPhone OS 16_6 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/16.6 Mobile/15E148 Safari/604.1';

function escapeRegExp(input: string): string {
  let escaped: string = input.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
  return escaped;
}

function buildHeaders(referer: string): Record<string, string> {
  let headers: Record<string, string> = {
    'User-Agent': MOBILE_UA,
    'Accept': 'text/html,application/xhtml+xml,application/xml;q=0.9,image/webp,*/*;q=0.8',
    'Accept-Language': 'zh-CN,zh;q=0.9',
    'Referer': referer,
    'Connection': 'keep-alive'
  };
  return headers;
}

function buildRequestOptions(referer: string): http.HttpRequestOptions {
  let options: http.HttpRequestOptions = {
    method: http.RequestMethod.GET,
    header: buildHeaders(referer),
    expectDataType: http.HttpDataType.STRING,
    usingCache: false,
    connectTimeout: 12000,
    readTimeout: 20000,
    maxLimit: 10 * 1024 * 1024
  };
  return options;
}

function extractLocation(header: Object): string {
  let headerText: string = JSON.stringify(header);
  let matched: RegExpMatchArray | null = headerText.match(/["']?location["']?\s*:\s*"([^"]+)"/i);
  if (matched && matched.length > 1) {
    return matched[1];
  }
  return '';
}

function resolveUrl(baseUrl: string, location: string): string {
  if (location.startsWith('http://') || location.startsWith('https://')) {
    return location;
  }
  if (location.startsWith('//')) {
    return 'https:' + location;
  }
  let originMatch: RegExpMatchArray | null = baseUrl.match(/^(https?:\/\/[^\/]+)/);
  if (originMatch && originMatch.length > 1) {
    if (location.startsWith('/')) {
      return originMatch[1] + location;
    }
    return originMatch[1] + '/' + location;
  }
  return location;
}

async function fetchText(url: string, referer: string): Promise<string> {
  let currentUrl: string = url;
  for (let i = 0; i < 6; i++) {
    let client: http.HttpRequest = http.createHttp();
    let response: http.HttpResponse;
    try {
      response = await client.request(currentUrl, buildRequestOptions(referer));
    } catch (error) {
      client.destroy();
      throw new Error('网络连接失败，请检查网络后重试');
    }
    client.destroy();
    let code: number = response.responseCode;
    if (code >= 300 && code < 400) {
      let location: string = extractLocation(response.header);
      if (location.length > 0) {
        currentUrl = resolveUrl(currentUrl, location);
        continue;
      }
    }
    if (typeof response.result === 'string') {
      return response.result;
    }
    return '';
  }
  return '';
}

async function tryFetch(url: string, referer: string): Promise<string> {
  try {
    return await fetchText(url, referer);
  } catch (error) {
    return '';
  }
}

export function extractUrl(text: string): string {
  let matched: RegExpMatchArray | null = text.match(/https?:\/\/[^\s"'<>，。！？、）)】\]]+/);
  if (matched && matched.length > 0) {
    let url: string = matched[0];
    url = url.replace(/[.,;:]+$/, '');
    return url;
  }
  return '';
}

export function detectPlatform(url: string): string {
  let lower: string = url.toLowerCase();
  if (lower.indexOf('douyin.com') >= 0 || lower.indexOf('iesdouyin.com') >= 0) {
    return '抖音';
  }
  if (lower.indexOf('kuaishou.com') >= 0 || lower.indexOf('kwai.com') >= 0 ||
    lower.indexOf('gifshow.com') >= 0) {
    return '快手';
  }
  if (lower.indexOf('weixin.qq.com') >= 0 || lower.indexOf('channels.weixin') >= 0 ||
    lower.indexOf('finder.video.qq.com') >= 0 || lower.indexOf('weixin.com') >= 0 ||
    lower.indexOf('wxapp.tc.qq.com') >= 0) {
    return '微信视频';
  }
  return '通用';
}

function isDirectMedia(url: string): boolean {
  let lower: string = url.toLowerCase();
  if (lower.indexOf('finder.video.qq.com') >= 0 || lower.indexOf('stodownload') >= 0 ||
    lower.indexOf('wxapp.tc.qq.com') >= 0) {
    return true;
  }
  return /\.(mp4|mov|m4v|webm|m3u8)(\?|#|$)/i.test(lower);
}

function isLikelyVideo(url: string): boolean {
  if (url.length === 0 || !url.startsWith('http')) {
    return false;
  }
  let lower: string = url.toLowerCase();
  if (lower.indexOf('picformat=') >= 0 || lower.indexOf('wxampicformat=') >= 0) {
    return false;
  }
  if (lower.indexOf('.mp4') >= 0 || lower.indexOf('.m3u8') >= 0 ||
    lower.indexOf('.mov') >= 0 || lower.indexOf('.webm') >= 0) {
    return true;
  }
  if (lower.indexOf('.jpg') >= 0 || lower.indexOf('.jpeg') >= 0 ||
    lower.indexOf('.png') >= 0 || lower.indexOf('.webp') >= 0 ||
    lower.indexOf('.gif') >= 0) {
    return false;
  }
  return true;
}

function unescapeUrl(value: string): string {
  let result: string = value;
  result = result.replace(/\\u002F/gi, '/');
  result = result.replace(/\\u0026/gi, '&');
  result = result.replace(/\\\//g, '/');
  result = result.replace(/&amp;/g, '&');
  result = result.replace(/&quot;/g, '"');
  result = result.replace(/&#39;/g, "'");
  return result.trim();
}

function decodeText(value: string): string {
  if (value.length === 0) {
    return '';
  }
  let result: string = value;
  result = result.replace(/\\u([0-9a-fA-F]{4})/g, (match: string, hex: string): string => {
    return String.fromCharCode(parseInt(hex, 16));
  });
  result = result.replace(/\\n/g, ' ');
  result = result.replace(/\\t/g, ' ');
  result = result.replace(/\\r/g, ' ');
  result = result.replace(/\\"/g, '"');
  result = result.replace(/<[^>]+>/g, '');
  result = result.replace(/&amp;/g, '&');
  result = result.replace(/&quot;/g, '"');
  result = result.replace(/&#39;/g, "'");
  result = result.replace(/&lt;/g, '<');
  result = result.replace(/&gt;/g, '>');
  return result.trim();
}

function metaContent(html: string, property: string): string {
  if (html.length === 0) {
    return '';
  }
  let tagPattern: RegExp = new RegExp(
    '<meta[^>]*(?:property|name)\\s*=\\s*["\']' + escapeRegExp(property) + '["\'][^>]*>',
    'i'
  );
  let tag: RegExpMatchArray | null = html.match(tagPattern);
  if (!tag || tag.length === 0) {
    return '';
  }
  let contentMatch: RegExpMatchArray | null = tag[0].match(/content\s*=\s*["']([^"']*)["']/i);
  if (contentMatch && contentMatch.length > 1) {
    return contentMatch[1];
  }
  return '';
}

function extractJsonString(json: string, key: string): string {
  if (json.length === 0) {
    return '';
  }
  let pattern: RegExp = new RegExp(
    '"' + escapeRegExp(key) + '"\\s*:\\s*"((?:[^"\\\\]|\\\\.)*)"'
  );
  let matched: RegExpMatchArray | null = json.match(pattern);
  if (matched && matched.length > 1) {
    return matched[1];
  }
  return '';
}

function extractUrlListUrl(json: string, key: string): string {
  if (json.length === 0) {
    return '';
  }
  let pattern: RegExp = new RegExp(
    '"' + escapeRegExp(key) + '"\\s*:\\s*\\{[^}]*?"url_list"\\s*:\\s*\\[\\s*"([^"]+)"'
  );
  let matched: RegExpMatchArray | null = json.match(pattern);
  if (matched && matched.length > 1) {
    return unescapeUrl(matched[1]);
  }
  return '';
}

function decodeRenderData(page: string): string {
  let matched: RegExpMatchArray | null =
    page.match(/<script[^>]*id=["']RENDER_DATA["'][^>]*>([\s\S]*?)<\/script>/i);
  if (!matched || matched.length < 2) {
    return '';
  }
  try {
    return decodeURIComponent(matched[1].trim());
  } catch (error) {
    return '';
  }
}

function extractDouyinId(text: string): string {
  let patterns: string[] = [
    'douyin\\.com/video/(\\d+)',
    'modal_id=(\\d+)',
    'item_ids=(\\d+)',
    'aweme_id=(\\d+)',
    '"aweme_id"\\s*:\\s*"?(\\d+)"?',
    '"awemeId"\\s*:\\s*"?(\\d+)"?'
  ];
  for (let i = 0; i < patterns.length; i++) {
    let matched: RegExpMatchArray | null = text.match(new RegExp(patterns[i]));
    if (matched && matched.length > 1 && matched[1].length >= 8) {
      return matched[1];
    }
  }
  return '';
}

function normalizeDouyinUrl(value: string): string {
  if (value.length === 0) {
    return '';
  }
  let result: string = unescapeUrl(value);
  result = result.replace('/playwm/', '/play/');
  result = result.replace('playwm', 'play');
  return result;
}

function fillDimensions(json: string, info: VideoInfo): void {
  let matched: RegExpMatchArray | null = json.match(/"width"\s*:\s*(\d+)\s*,\s*"height"\s*:\s*(\d+)/);
  if (matched && matched.length > 2) {
    info.width = parseInt(matched[1], 10);
    info.height = parseInt(matched[2], 10);
  }
  let durationMatch: RegExpMatchArray | null = json.match(/"duration"\s*:\s*(\d+)/);
  if (durationMatch && durationMatch.length > 1) {
    info.durationMs = parseInt(durationMatch[1], 10);
  }
}

function parseDouyinJson(json: string): VideoInfo {
  let info: VideoInfo = new VideoInfo();
  info.platform = '抖音';
  info.referer = 'https://www.douyin.com/';
  if (json.length === 0) {
    return info;
  }
  info.videoUrl = normalizeDouyinUrl(extractUrlListUrl(json, 'play_addr'));
  if (info.videoUrl.length === 0) {
    info.videoUrl = normalizeDouyinUrl(extractUrlListUrl(json, 'download_addr'));
  }
  if (info.videoUrl.length === 0) {
    info.videoUrl = normalizeDouyinUrl(extractUrlListUrl(json, 'play_addr_h264'));
  }
  info.coverUrl = extractUrlListUrl(json, 'cover');
  if (info.coverUrl.length === 0) {
    info.coverUrl = extractUrlListUrl(json, 'origin_cover');
  }
  info.title = decodeText(extractJsonString(json, 'desc'));
  info.author = decodeText(extractJsonString(json, 'nickname'));
  fillDimensions(json, info);
  return info;
}

function parseDouyinPage(page: string): VideoInfo {
  let info: VideoInfo = new VideoInfo();
  info.platform = '抖音';
  info.referer = 'https://www.douyin.com/';
  if (page.length === 0) {
    return info;
  }
  let renderData: string = decodeRenderData(page);
  let source: string = renderData.length > 0 ? renderData : page;
  info.videoUrl = normalizeDouyinUrl(extractUrlListUrl(source, 'play_addr'));
  if (info.videoUrl.length === 0) {
    info.videoUrl = normalizeDouyinUrl(extractUrlListUrl(source, 'download_addr'));
  }
  info.coverUrl = extractUrlListUrl(source, 'cover');
  info.title = decodeText(extractJsonString(source, 'desc'));
  if (info.title.length === 0) {
    info.title = decodeText(metaContent(page, 'og:title'));
  }
  info.author = decodeText(extractJsonString(source, 'nickname'));
  fillDimensions(source, info);
  return info;
}

async function parseDouyin(url: string): Promise<VideoInfo> {
  let page: string = await tryFetch(url, 'https://www.douyin.com/');
  let videoId: string = extractDouyinId(url);
  if (videoId.length === 0) {
    videoId = extractDouyinId(page);
  }
  if (videoId.length > 0) {
    let itemBody: string = await tryFetch(
      'https://www.iesdouyin.com/web/api/v2/aweme/iteminfo/?item_ids=' + videoId,
      'https://www.iesdouyin.com/'
    );
    let itemInfo: VideoInfo = parseDouyinJson(itemBody);
    if (itemInfo.videoUrl.length > 0) {
      return itemInfo;
    }
    let detailBody: string = await tryFetch(
      'https://www.douyin.com/aweme/v1/web/aweme/detail/?aweme_id=' + videoId + '&aid=6383',
      'https://www.douyin.com/'
    );
    let detailInfo: VideoInfo = parseDouyinJson(detailBody);
    if (detailInfo.videoUrl.length > 0) {
      return detailInfo;
    }
  }
  let pageInfo: VideoInfo = parseDouyinPage(page);
  if (pageInfo.videoUrl.length > 0) {
    return pageInfo;
  }
  let genericInfo: VideoInfo = parseOpenGraph(page, '抖音');
  if (genericInfo.videoUrl.length > 0) {
    return genericInfo;
  }
  throw new Error('抖音解析失败，链接可能已失效或需要登录，请重新复制分享链接');
}

function kuaishouMvUrl(page: string): string {
  let mainMatch: RegExpMatchArray | null =
    page.match(/"mainMvUrls"\s*:\s*\[\s*\{[^}]*?"url"\s*:\s*"([^"]+)"/);
  if (mainMatch && mainMatch.length > 1) {
    let candidate: string = unescapeUrl(mainMatch[1]);
    if (candidate.indexOf('http') === 0) {
      return candidate;
    }
  }
  let backupMatch: RegExpMatchArray | null =
    page.match(/"backupUrl"\s*:\s*\[\s*"(https?:[^"]+\.mp4[^"]*)"/);
  if (backupMatch && backupMatch.length > 1) {
    return unescapeUrl(backupMatch[1]);
  }
  let mp4Match: RegExpMatchArray | null =
    page.match(/(https?:\/\/[^"'\\\s<>]+\.mp4[^"'\\\s<>]*)/);
  if (mp4Match && mp4Match.length > 1) {
    return unescapeUrl(mp4Match[1]);
  }
  return '';
}

function parseKuaishouPage(page: string): VideoInfo {
  let info: VideoInfo = new VideoInfo();
  info.platform = '快手';
  info.referer = 'https://www.kuaishou.com/';
  if (page.length === 0) {
    return info;
  }
  info.videoUrl = kuaishouMvUrl(page);
  if (info.videoUrl.length === 0) {
    let videoKeys: string[] = ['srcNoMark', 'playUrl', 'photoUrl', 'play_url', 'video_url'];
    for (let i = 0; i < videoKeys.length; i++) {
      let candidate: string = unescapeUrl(extractJsonString(page, videoKeys[i]));
      if (isLikelyVideo(candidate)) {
        info.videoUrl = candidate;
        break;
      }
    }
  }
  info.title = decodeText(extractJsonString(page, 'caption'));
  if (info.title.length === 0) {
    info.title = decodeText(metaContent(page, 'og:title'));
  }
  info.coverUrl = unescapeUrl(extractJsonString(page, 'coverUrl'));
  if (info.coverUrl.length === 0) {
    info.coverUrl = metaContent(page, 'og:image');
  }
  info.author = decodeText(extractJsonString(page, 'userName'));
  if (info.author.length === 0) {
    info.author = decodeText(extractJsonString(page, 'name'));
  }
  let wMatch: RegExpMatchArray | null = page.match(/"width"\s*:\s*(\d+)\s*,\s*"height"\s*:\s*(\d+)/);
  if (wMatch && wMatch.length > 2) {
    info.width = parseInt(wMatch[1], 10);
    info.height = parseInt(wMatch[2], 10);
  }
  let dMatch: RegExpMatchArray | null = page.match(/"duration"\s*:\s*(\d+)/);
  if (dMatch && dMatch.length > 1) {
    info.durationMs = parseInt(dMatch[1], 10);
  }
  return info;
}

async function parseKuaishou(url: string): Promise<VideoInfo> {
  let page: string = await tryFetch(url, 'https://www.kuaishou.com/');
  hilog.info(0x1024, 'VideoParser', 'ks url=%{public}s len=%{public}d head=%{public}s',
    url.substring(0, 80), page.length, page.substring(0, Math.min(320, page.length)));
  let pageInfo: VideoInfo = parseKuaishouPage(page);
  if (pageInfo.videoUrl.length > 0) {
    return pageInfo;
  }
  let genericInfo: VideoInfo = parseOpenGraph(page, '快手');
  if (genericInfo.videoUrl.length > 0) {
    return genericInfo;
  }
  throw new Error('快手解析失败，请确认视频为公开状态，或重新复制分享链接');
}

function pickVideoUrl(text: string): string {
  if (text.length === 0) {
    return '';
  }
  let normalized: string = unescapeUrl(text);

  let finderRe: RegExp = new RegExp('https?://finder\\.video\\.qq\\.com[^"\'\\s<>]*', 'gi');
  let finderMatch: RegExpExecArray | null = finderRe.exec(normalized);
  while (finderMatch !== null) {
    let finderUrl: string = finderMatch[0].replace(/[\\"',;&)\]]+$/, '');
    if (isLikelyVideo(finderUrl)) {
      return finderUrl;
    }
    finderMatch = finderRe.exec(normalized);
  }

  let mediaRe: RegExp = new RegExp(
    'https?://[^"\'\\s<>]*?\\.(?:mp4|m3u8|mov|m4v|webm)(?:[?#&"\'\\s]|$)', 'gi');
  let mediaMatch: RegExpExecArray | null = mediaRe.exec(normalized);
  while (mediaMatch !== null) {
    let mediaUrl: string = mediaMatch[0].replace(/[\\"',;&)\]]+$/, '');
    if (isLikelyVideo(mediaUrl)) {
      return mediaUrl;
    }
    mediaMatch = mediaRe.exec(normalized);
  }

  let patterns: string[] = [
    '"url"\\s*:\\s*"([^"]*(?:mp4|m3u8|finder\\.video\\.qq\\.com|stodownload)[^"]*)"',
    '"urlList"\\s*:\\s*\\[\\s*"([^"]+)"',
    '"videoUrl"\\s*:\\s*"([^"]+)"',
    '"video_url"\\s*:\\s*"([^"]+)"',
    '"playUrl"\\s*:\\s*"([^"]+)"',
    '"src"\\s*:\\s*"([^"]+\\.(?:mp4|m3u8)[^"]*)"'
  ];
  for (let i = 0; i < patterns.length; i++) {
    let matched: RegExpMatchArray | null = normalized.match(new RegExp(patterns[i], 'i'));
    if (matched && matched.length > 1) {
      let candidate: string = unescapeUrl(matched[1]).replace(/[\\"',;&)\]]+$/, '');
      if (candidate.startsWith('//')) {
        candidate = 'https:' + candidate;
      }
      if (isLikelyVideo(candidate)) {
        return candidate;
      }
    }
  }
  return '';
}

function wechatPlayUrl(page: string): string {
  if (page.length === 0) {
    return '';
  }
  let patterns: string[] = [
    '<iframe[^>]+(?:data-src|src)=["\']([^"\']*get_mp_video_play_url[^"\']*)["\']',
    '(https?:[^"\'\\s<>]*get_mp_video_play_url[^"\'\\s<>]*)',
    '(https?:[^"\'\\s<>]*mp/videoplay\\?[^"\'\\s<>]*)'
  ];
  for (let i = 0; i < patterns.length; i++) {
    let matched: RegExpMatchArray | null = page.match(new RegExp(patterns[i], 'i'));
    if (matched && matched.length > 1) {
      let candidate: string = unescapeUrl(matched[1]);
      if (candidate.startsWith('//')) {
        candidate = 'https:' + candidate;
      }
      if (candidate.startsWith('http')) {
        return candidate;
      }
    }
  }
  return '';
}

function wechatVid(text: string): string {
  let matched: RegExpMatchArray | null =
    text.match(/(?:vid|videoId)["'=:\s]{1,3}(wxv_[0-9A-Za-z_-]+)/i);
  if (matched && matched.length > 1) {
    return matched[1];
  }
  let loose: RegExpMatchArray | null = text.match(/(wxv_[0-9A-Za-z_-]{8,})/);
  if (loose && loose.length > 1) {
    return loose[1];
  }
  return '';
}

function fillWechatMeta(page: string, info: VideoInfo): void {
  if (info.title.length === 0) {
    info.title = decodeText(metaContent(page, 'og:title'));
  }
  if (info.coverUrl.length === 0) {
    info.coverUrl = unescapeUrl(metaContent(page, 'og:image'));
  }
  if (info.author.length === 0 || info.author === '微信公众平台') {
    let nickname: string = decodeText(extractJsonString(page, 'nickname'));
    if (nickname.length === 0) {
      nickname = decodeText(extractJsonString(page, 'nick_name'));
    }
    if (nickname.length > 0) {
      info.author = nickname;
    }
  }
}

function isWechatChannelsPage(url: string): boolean {
  let lower: string = url.toLowerCase();
  if (lower.indexOf('channels.weixin.qq.com') >= 0) {
    return true;
  }
  if (lower.indexOf('finder-preview') >= 0) {
    return true;
  }
  if (/weixin\.qq\.com\/sph\//i.test(lower)) {
    return true;
  }
  if (/\/sph\/[0-9a-z_-]+/i.test(lower) && lower.indexOf('weixin') >= 0) {
    return true;
  }
  return false;
}

async function parseWechat(url: string): Promise<VideoInfo> {
  let referer: string = 'https://mp.weixin.qq.com/';
  let info: VideoInfo = new VideoInfo();
  info.platform = '微信视频';
  info.referer = referer;

  if (isDirectMedia(url)) {
    return makeDirectInfo(url, '微信视频');
  }

  if (isWechatChannelsPage(url)) {
    return await resolveChannelsVideo(url);
  }

  let page: string = await tryFetch(url, referer);
  if (page.length === 0) {
    throw new Error('微信页面加载失败，请确认网络后重试');
  }

  fillWechatMeta(page, info);
  info.videoUrl = pickVideoUrl(page);
  if (info.videoUrl.length > 0) {
    return info;
  }

  let playUrl: string = wechatPlayUrl(page);
  if (playUrl.length > 0) {
    let detail: string = await tryFetch(playUrl, referer);
    let candidate: string = pickVideoUrl(detail);
    if (candidate.length > 0) {
      info.videoUrl = candidate;
      fillWechatMeta(detail, info);
      return info;
    }
  }

  let vid: string = wechatVid(url);
  if (vid.length === 0) {
    vid = wechatVid(page);
  }
  if (vid.length > 0) {
    let playBody: string = await tryFetch(
      'https://mp.weixin.qq.com/mp/videoplay?action=get_mp_video_play_url&vid=' + vid,
      referer
    );
    let candidate: string = pickVideoUrl(playBody);
    if (candidate.length > 0) {
      info.videoUrl = candidate;
      return info;
    }
  }

  let genericInfo: VideoInfo = parseOpenGraph(page, '微信视频');
  if (genericInfo.videoUrl.length > 0) {
    genericInfo.referer = referer;
    if (genericInfo.title.length === 0) {
      genericInfo.title = info.title;
    }
    if (genericInfo.author.length === 0) {
      genericInfo.author = info.author;
    }
    return genericInfo;
  }

  throw new Error('未解析到微信视频地址，请复制视频直链后重试');
}


async function parseCustom(url: string): Promise<VideoInfo> {
  let page: string = await tryFetch(url, url);
  let genericInfo: VideoInfo = parseOpenGraph(page, '通用');
  if (genericInfo.videoUrl.length > 0) {
    return genericInfo;
  }
  let candidate: string = pickVideoUrl(page);
  if (candidate.length > 0) {
    genericInfo.videoUrl = candidate;
    return genericInfo;
  }
  let jsonInfo: VideoInfo = parseJsonVideo(page, '通用');
  if (jsonInfo.videoUrl.length > 0) {
    return jsonInfo;
  }
  throw new Error('未能解析到视频地址，请确认链接可以在浏览器中直接播放');
}

function parseOpenGraph(page: string, platform: string): VideoInfo {
  let info: VideoInfo = new VideoInfo();
  info.platform = platform;
  if (page.length === 0) {
    return info;
  }
  let properties: string[] = ['og:video', 'og:video:url', 'og:video:secure_url', 'twitter:player:stream'];
  for (let i = 0; i < properties.length; i++) {
    let candidate: string = unescapeUrl(metaContent(page, properties[i]));
    if (isLikelyVideo(candidate)) {
      info.videoUrl = candidate;
      break;
    }
  }
  if (info.videoUrl.length === 0) {
    let videoMatch: RegExpMatchArray | null = page.match(/<video[^>]+src=["']([^"']+)["']/i);
    if (videoMatch && videoMatch.length > 1) {
      let candidate: string = unescapeUrl(videoMatch[1]);
      if (isLikelyVideo(candidate)) {
        info.videoUrl = candidate;
      }
    }
  }
  info.title = decodeText(metaContent(page, 'og:title'));
  if (info.title.length === 0) {
    let titleMatch: RegExpMatchArray | null = page.match(/<title[^>]*>([^<]*)<\/title>/i);
    if (titleMatch && titleMatch.length > 1) {
      info.title = decodeText(titleMatch[1]);
    }
  }
  info.coverUrl = metaContent(page, 'og:image');
  info.author = decodeText(metaContent(page, 'og:site_name'));
  return info;
}

function parseJsonVideo(page: string, platform: string): VideoInfo {
  let info: VideoInfo = new VideoInfo();
  info.platform = platform;
  if (page.length === 0) {
    return info;
  }
  let keys: string[] = ['playUrl', 'play_url', 'video_url', 'videoUrl', 'srcNoMark', 'masterUrl'];
  for (let i = 0; i < keys.length; i++) {
    let candidate: string = unescapeUrl(extractJsonString(page, keys[i]));
    if (isLikelyVideo(candidate)) {
      info.videoUrl = candidate;
      break;
    }
  }
  info.title = decodeText(extractJsonString(page, 'title'));
  if (info.title.length === 0) {
    info.title = decodeText(metaContent(page, 'og:title'));
  }
  info.coverUrl = unescapeUrl(extractJsonString(page, 'cover'));
  if (info.coverUrl.length === 0) {
    info.coverUrl = metaContent(page, 'og:image');
  }
  return info;
}

function directReferer(url: string): string {
  let lower: string = url.toLowerCase();
  if (lower.indexOf('qq.com') >= 0 || lower.indexOf('weixin') >= 0) {
    return 'https://channels.weixin.qq.com/';
  }
  if (lower.indexOf('douyin') >= 0 || lower.indexOf('iesdouyin') >= 0) {
    return 'https://www.douyin.com/';
  }
  if (lower.indexOf('kuaishou') >= 0 || lower.indexOf('kwai.com') >= 0) {
    return 'https://www.kuaishou.com/';
  }
  return '';
}

function makeDirectInfo(url: string, platform: string): VideoInfo {
  let info: VideoInfo = new VideoInfo();
  info.platform = platform;
  info.videoUrl = url;
  info.referer = directReferer(url);
  info.title = '直接视频链接';
  let nameMatch: RegExpMatchArray | null = url.match(/\/([^\/?#]+)\.(mp4|mov|m4v|webm|m3u8)/i);
  if (nameMatch && nameMatch.length > 1) {
    info.title = decodeText(nameMatch[1].replace(/%20/g, ' '));
  }
  return info;
}

export async function parseVideoLink(rawInput: string): Promise<VideoInfo> {
  let url: string = extractUrl(rawInput);
  if (url.length === 0) {
    throw new Error('未发现有效链接，请粘贴完整的分享内容');
  }
  url = unescapeUrl(url);
  let platform: string = detectPlatform(url);
  if (isDirectMedia(url)) {
    return makeDirectInfo(url, platform);
  }
  if (platform === '抖音') {
    return await parseDouyin(url);
  }
  if (platform === '快手') {
    return await parseKuaishou(url);
  }
  if (platform === '微信视频') {
    return await parseWechat(url);
  }
  return await parseCustom(url);
}

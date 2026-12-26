import { common } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { photoAccessHelper } from '@kit.MediaLibraryKit';
import { http } from '@kit.NetworkKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { util } from '@kit.ArkTS';

const DOMAIN: number = 0x1024;
const TAG: string = 'VideoSaver';

const MOBILE_UA: string =
  'Mozilla/5.0 (iPhone; CPU iPhone OS 16_6 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/16.6 Mobile/15E148 Safari/604.1';

function buildDownloadOptions(referer: string): http.HttpRequestOptions {
  let headers: Record<string, string> = {
    'User-Agent': MOBILE_UA,
    'Accept': '*/*'
  };
  if (referer.length > 0) {
    headers['Referer'] = referer;
  }
  if (referer.indexOf('channels.weixin.qq.com') >= 0) {
    headers['Origin'] = 'https://channels.weixin.qq.com';
  }
  let options: http.HttpRequestOptions = {
    method: http.RequestMethod.GET,
    header: headers,
    usingCache: false,
    connectTimeout: 20000,
    readTimeout: 120000,
    maxLimit: 1024 * 1024 * 1024
  };
  return options;
}

function safeTitle(title: string): string {
  let cleaned: string = title.replace(/[\\/:*?"<>|\r\n\t]/g, ' ').trim();
  if (cleaned.length === 0) {
    return 'video_' + Date.now();
  }
  if (cleaned.length > 40) {
    return cleaned.substring(0, 40);
  }
  return cleaned;
}

async function ensureParentReady(path: string): Promise<void> {
  try {
    let stat: fs.Stat = await fs.stat(path);
    if (stat.size > 0) {
      await fs.unlink(path);
    }
  } catch (error) {
    // 文件不存在时无需处理
  }
}

async function downloadToFile(
  url: string,
  referer: string,
  savePath: string,
  onProgress: (percent: number) => void,
  xorKey: Uint8Array | null
): Promise<void> {
  await ensureParentReady(savePath);
  let file: fs.File = await fs.open(savePath, fs.OpenMode.CREATE | fs.OpenMode.READ_WRITE | fs.OpenMode.TRUNC);
  let client: http.HttpRequest = http.createHttp();

  return new Promise<void>((resolve, reject) => {
    let settled: boolean = false;
    let totalBytes: number = 0;
    let receivedBytes: number = 0;
    let lastPercent: number = -1;
    let xorPos: number = 0;
    let writeChain: Promise<void> = Promise.resolve();

    let closeQuietly = (): Promise<void> => {
      return fs.close(file).then((): void => {
      }).catch((): void => {
      });
    };

    let fail = (message: string): void => {
      if (settled) {
        return;
      }
      settled = true;
      try {
        client.destroy();
      } catch (error) {
      }
      writeChain.then(closeQuietly).then((): void => {
        reject(new Error(message));
      }).catch((): void => {
        reject(new Error(message));
      });
    };

    let finish = (): void => {
      if (settled) {
        return;
      }
      settled = true;
      try {
        client.destroy();
      } catch (error) {
      }
      writeChain.then(closeQuietly).then((): void => {
        resolve();
      }).catch((): void => {
        reject(new Error('视频写入失败，请清理存储空间后重试'));
      });
    };

    client.on('dataReceive', (data: ArrayBuffer) => {
      if (settled) {
        return;
      }
      receivedBytes += data.byteLength;
      let bytes: Uint8Array = new Uint8Array(data.byteLength);
      bytes.set(new Uint8Array(data));
      if (xorKey !== null && xorKey.length > 0 && xorPos < xorKey.length) {
        for (let i = 0; i < bytes.length && xorPos < xorKey.length; i++) {
          bytes[i] = bytes[i] ^ xorKey[xorPos];
          xorPos++;
        }
      }
      writeChain = writeChain.then((): Promise<void> => {
        return fs.write(file.fd, bytes.buffer).then((): void => {
        });
      });
      writeChain.catch((): void => {
        fail('写入临时文件失败，请检查存储空间');
      });
      if (totalBytes > 0) {
        let percent: number = Math.floor(receivedBytes * 100 / totalBytes);
        if (percent > lastPercent && percent < 100) {
          lastPercent = percent;
          onProgress(percent);
        }
      }
    });

    client.on('dataReceiveProgress', (info: http.DataReceiveProgressInfo) => {
      totalBytes = info.totalSize;
    });

    client.on('dataEnd', () => {
      finish();
    });

    client.requestInStream(url, buildDownloadOptions(referer),
      (err: BusinessError, code: number): void => {
        if (settled) {
          return;
        }
        if (err) {
          hilog.error(DOMAIN, TAG, 'requestInStream failed: %{public}s', JSON.stringify(err));
          fail('视频下载失败，请检查网络后重试');
          return;
        }
        if (code >= 400) {
          hilog.error(DOMAIN, TAG, 'download http code: %{public}d', code);
          fail('视频下载失败（HTTP ' + code + '）');
        }
      });
  });
}

async function writeToGallery(
  context: common.Context,
  tempPath: string,
  title: string
): Promise<boolean> {
  let helper: photoAccessHelper.PhotoAccessHelper = photoAccessHelper.getPhotoAccessHelper(context);
  let creationConfigs: Array<photoAccessHelper.PhotoCreationConfig> = [{
    fileNameExtension: 'mp4',
    photoType: photoAccessHelper.PhotoType.VIDEO,
    title: safeTitle(title)
  }];
  let sourceUris: Array<string> = [tempPath];
  let destinationUris: Array<string> = await helper.showAssetsCreationDialog(sourceUris, creationConfigs);
  if (destinationUris.length === 0 || destinationUris[0].length === 0) {
    return false;
  }
  let sourceFile: fs.File | null = null;
  let destinationFile: fs.File | null = null;
  try {
    sourceFile = await fs.open(tempPath, fs.OpenMode.READ_ONLY);
    destinationFile = await fs.open(destinationUris[0], fs.OpenMode.WRITE_ONLY);
    await fs.copyFile(sourceFile.fd, destinationFile.fd);
    return true;
  } finally {
    if (sourceFile !== null) {
      try {
        fs.closeSync(sourceFile);
      } catch (error) {
      }
    }
    if (destinationFile !== null) {
      try {
        fs.closeSync(destinationFile);
      } catch (error) {
      }
    }
  }
}

async function downloadAndSave(
  context: common.Context,
  videoUrl: string,
  title: string,
  referer: string,
  xorKey: Uint8Array | null,
  onProgress: (percent: number) => void
): Promise<boolean> {
  let fileName: string = 'tmp_' + Date.now() + '.mp4';
  let tempPath: string = context.cacheDir + '/' + fileName;
  onProgress(1);
  try {
    await downloadToFile(videoUrl, referer, tempPath, onProgress, xorKey);
    let stat: fs.Stat = await fs.stat(tempPath);
    if (stat.size <= 0) {
      throw new Error('下载内容为空，请重试');
    }
    onProgress(99);
    let saved: boolean = await writeToGallery(context, tempPath, title);
    if (saved) {
      onProgress(100);
    }
    return saved;
  } catch (error) {
    let message: string = '保存失败，请重试';
    let err: BusinessError = error as BusinessError;
    if (err !== undefined && err.code !== undefined) {
      hilog.error(DOMAIN, TAG, 'save error code: %{public}d msg: %{public}s', err.code, err.message);
      if (err.code === 13900042) {
        message = '已取消保存';
      }
    }
    if (message === '保存失败，请重试' && error instanceof Error && error.message.length > 0) {
      message = error.message;
    }
    throw new Error(message);
  } finally {
    try {
      await fs.unlink(tempPath);
    } catch (error) {
    }
  }
}

export async function saveVideoToGallery(
  context: common.Context,
  videoUrl: string,
  title: string,
  referer: string,
  onProgress: (percent: number) => void
): Promise<boolean> {
  return downloadAndSave(context, videoUrl, title, referer, null, onProgress);
}

export async function saveXorVideoToGallery(
  context: common.Context,
  videoUrl: string,
  title: string,
  referer: string,
  xorKeyBase64: string,
  onProgress: (percent: number) => void
): Promise<boolean> {
  let xorKey: Uint8Array | null = null;
  if (xorKeyBase64.length > 0) {
    try {
      xorKey = new util.Base64Helper().decodeSync(xorKeyBase64);
    } catch (error) {
      hilog.error(DOMAIN, TAG, 'invalid xor key base64');
      xorKey = null;
    }
  }
  return downloadAndSave(context, videoUrl, title, referer, xorKey, onProgress);
}

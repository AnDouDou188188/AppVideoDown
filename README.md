# AppVideoDown（视频提取器）

HarmonyOS（ArkTS / ArkUI）开发的视频链接解析与下载工具：粘贴分享链接，解析无水印原视频并保存到相册。

> 仅用于个人学习与备份，请尊重原作者版权。

## 截图

| 首页 | 视频号抓取 | 视频号抓取成功 |
| --- | --- | --- |
| ![首页](docs/screenshots/home.png) | ![视频号抓取](docs/screenshots/channels.png) | ![视频号抓取成功](docs/screenshots/channels-success.png) |

## 功能

- **自动识别平台**：粘贴链接后自动识别 抖音 / 快手 / 微信视频 / 通用直链
- **剪贴板粘贴**：支持系统安全粘贴按钮，检测到剪贴板新内容时给出提示并自动解析
- **视频预览**：解析后展示视频标题、作者、分辨率、时长，并内嵌播放器预览
- **保存到相册**：下载进度实时显示，一键保存无水印视频；支持复制视频直链
- **视频号短链专用下载**：针对 `weixin.qq.com/sph/…` 短链，点「一键自动」后在元宝 WebView 中自动填入短链 → 发送 → 自动播放 → 抓取视频直链 → 保存到相册（在系统弹窗点「允许」即可）

## 项目结构

```
entry/src/main/ets/
├── pages/
│   ├── Index.ets           # 首页：链接解析、预览、保存
│   └── ChannelsPage.ets    # 视频号短链专用抓取页
├── components/
│   └── ProcessingRing.ets  # 解析/保存/启动过渡动画
├── model/
│   └── VideoInfo.ets       # 视频信息模型
└── service/
    ├── VideoParser.ets     # 抖音/快手/微信视频/通用链接解析
    ├── VideoSaver.ets      # 视频下载与保存到相册
    └── WechatChannels.ets  # 视频号短链解析
```

## 环境要求

- DevEco Studio 26.0 及以上
- HarmonyOS SDK 26.0.0（API 26）
- 设备类型：phone
- 权限：`ohos.permission.INTERNET`（已在 `module.json5` 声明）

## 构建与运行

1. 使用 DevEco Studio 打开项目，等待同步完成。
2. 在 `File > Project Structure > Signing Configs` 中勾选 *Automatically generate signature*，使用自己的华为账号签名（仓库中不包含签名证书）。
3. 连接真机或启动模拟器，运行 `entry` 模块。

命令行方式：

```bash
devecocli build
devecocli run --skip-build --device <设备序列号>
```

## 说明

- `entry/src/main/resources/rawfile/enc.js` 与 `signer.html` 用于视频号直链解密与抓取辅助。
- 各平台接口可能随官方更新而变化，解析失败时会给出提示或跳转到视频号专用抓取页。

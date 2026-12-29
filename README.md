# AppVideoDown（视频备份助手）

HarmonyOS（ArkTS / ArkUI）开发的本地视频链接解析与个人备份工具：手动粘贴公开视频分享链接，解析并保存到相册；保存完成后给出明确提示。

> 仅用于个人学习与已获授权内容的备份，请勿传播或用于商业用途。应用不提供自有视频内容，不提供搜索、推荐或在线播放平台。

## 功能

- **链接解析**：手动粘贴公开视频分享链接，识别链接类型并解析标题、作者、封面、分辨率、时长
- **视频号短链提取**：首页「视频号短链专用下载」进入元宝 WebView，登录元宝后点「一键自动」完成短链填入、发送、自动播放、抓取直链并保存到相册（依赖 `rawfile/enc.js` 与 `signer.html`）
- **视频预览**：解析后内嵌播放器预览
- **保存到相册**：实时显示下载进度，通过系统弹窗确认后写入系统相册，完成后显示「视频保存完毕」全屏提示与 Toast
- **复制直链**：复制解析出的视频直链
- **隐私政策与用户协议**：应用内可查看（首页底部入口）
- **问题反馈**：首页底部「问题反馈」→ 填写描述 → 复制反馈内容或跳转 GitHub Issues 提交
- **隐私合规**：仅申请网络权限；仅在点击系统 `PasteButton` 后读取剪贴板；不集成第三方 SDK，不收集个人信息

## 官网与隐私政策

- 官网（GitHub Pages）：https://andoudou188188.github.io/AppVideoDown/
- 隐私政策：https://andoudou188188.github.io/AppVideoDown/privacy.html
- 用户协议：https://andoudou188188.github.io/AppVideoDown/terms.html
- 项目仓库：https://github.com/AnDouDou188188/AppVideoDown
- 网页源码位于 `docs/`（`index.html`、`privacy.html`、`terms.html`、`style.css`），在 GitHub 仓库 Settings > Pages 中启用 `main` 分支 `/docs` 目录即可发布。

## 应用市场资料

华为应用市场（AppGallery）完整上架资料见 [`docs/appgallery/README.md`](docs/appgallery/README.md)，包含商店字段、隐私政策、用户协议、权限说明、审核指引、真机截图、应用图标与过审风险应对。

## 项目结构

```
entry/src/main/ets/
├── pages/
│   ├── Index.ets           # 首页：链接解析、预览、保存
│   ├── ChannelsPage.ets    # 视频号短链专用抓取页（元宝登录/自动抓取/解密保存）
│   ├── PrivacyPage.ets     # 隐私政策与用户协议
│   └── FeedbackPage.ets    # 问题反馈
├── components/
│   ├── ProcessingRing.ets  # 解析/启动过渡动画
│   └── SaveDonePanel.ets   # 保存完毕明确提示卡片
├── model/
│   └── VideoInfo.ets       # 视频信息模型
└── service/
    ├── VideoParser.ets     # 链接解析
    ├── VideoSaver.ets      # 视频下载与保存到相册
    └── WechatChannels.ets  # 公开链接解析辅助
```

## 环境要求

- DevEco Studio 26.0 及以上
- HarmonyOS SDK 26.0.0（API 26）
- 设备类型：phone
- 权限：`ohos.permission.INTERNET`（已在 `module.json5` 声明）

## 构建与运行

```powershell
# 需保证 node 在 PATH 中（本机为 D:\DevEco Studio\tools\node）
$env:PATH = "D:\DevEco Studio\tools\node;" + $env:PATH

# 调试构建
devecocli build

# 发布构建（使用 D:\com.ayf.videodown.cer 与 D:\videodownRelease.p7b）
devecocli build --build-mode release --signing-config release --assemble-type assembleApp

# 真机运行
devecocli run --skip-build --device <设备序列号>
```

## 说明

- 应用名称：视频备份助手；包名：com.ayf.videodown；当前版本：1.0.1（versionCode 1000001）。
- `entry/src/main/resources/rawfile/enc.js` 与 `signer.html` 用于视频号直链解密与抓取辅助，`ChannelsPage.ets` 实现元宝登录态、WebView 抓包、自动填入/发送/播放/抓取/保存流程。
- 各平台接口可能随官方更新而变化，解析失败时会给出提示。

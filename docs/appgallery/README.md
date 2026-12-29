# 华为应用市场（AppGallery）上架资料包

应用：视频备份助手（Video Backup Assistant）
包名：com.ayf.videodown
版本：1.0.1（versionCode 1000001）
构建产物：`docs/appgallery/release/AppVideoDown-1.0.1-release-signed.app`（以及同名 `.hap`）

> 官网与隐私政策已同步到 GitHub Pages 路径：官网 `https://andoudou188188.github.io/AppVideoDown/`，隐私政策 `https://andoudou188188.github.io/AppVideoDown/privacy.html`，用户协议 `https://andoudou188188.github.io/AppVideoDown/terms.html`（需在仓库 Settings > Pages 启用 `main` 分支 `/docs`）。提交应用市场前仍需按 AGC 要求补齐：APP备案号、软件著作权登记号（如有）、开发者实名认证信息及平台强制的联系邮箱；占位符统一写作 `<请填写：...>`。

## 资料索引

| 文件 | 用途 |
| --- | --- |
| `01-应用基础信息.md` | 应用名称、简介、描述、关键词、分类、年龄分级等商店字段 |
| `02-隐私政策.md` / `02-隐私政策.html` | 隐私政策正文与可直接部署的网页版本 |
| `03-用户协议.md` | 用户协议 / 版权与免责声明 |
| `04-权限与合规说明.md` | 权限、敏感 API、剪贴板与相册写入说明，面试审核问询用 |
| `05-审核说明与测试指引.md` | 审核备注、测试路径、测试链接、测试账号说明 |
| `06-版本发布与签名信息.md` | 1.0.1 变更、签名材料、构建命令、上传包信息 |
| `07-截图与素材清单.md` | 已生成的真机截图清单、尺寸规范与应用图标说明 |
| `08-过审风险与应对.md` | 高风险点、已做的整改、被拒后的应对话术与降级方案 |

## 一页式提交流程

1. 在 AppGallery Connect 创建/进入应用，确认包名 `com.ayf.videodown`、应用名称「视频备份助手」。
2. 填写应用分类：应用 > 工具 > 实用工具（或最接近的文件管理/效率类，不要选影音娱乐、视频类）。
3. 粘贴 `01-应用基础信息.md` 中对应字段；上传 `docs/appgallery/screenshots/` 下 5 张 1080×1920 截图（已去状态栏/导航栏并带顶部说明）。
4. 在 GitHub 仓库启用 Pages（`main` 分支 `/docs`），将 `https://andoudou188188.github.io/AppVideoDown/privacy.html` 填入 AGC「隐私政策」，官网填写 `https://andoudou188188.github.io/AppVideoDown/`。
5. 填写 APP 备案号、软件著作权登记号（如有）、开发者实名认证信息。
6. 上传 `docs/appgallery/release/AppVideoDown-1.0.1-release-signed.app`。
7. 审核备注直接复制 `05-审核说明与测试指引.md` 的「审核备注」段落。
8. 提交审核前逐条核对 `08-过审风险与应对.md` 的提交前检查清单。

## 本次已同步完成的代码/配置整改

- 版本升级到 1.0.1，versionCode 1000001，vendor 改为 AYF，应用名称改为「视频备份助手」。
- 新增 1.0.1 发布签名配置 `release`，使用 `D:\com.ayf.videodown.cer` 与 `D:\videodownRelease.p7b`，已成功打出 release 签名 `.app`。
- 保存完成提示升级为明确的全屏成功卡片（「视频保存完毕 / 已存入手机相册，可在相册中查看」）+ 3 秒 Toast。
- 移除了启动/页面显示时自动读取剪贴板的行为，改为仅在用户点击系统 `PasteButton` 后读取。
- 保留/恢复「视频号短链抓取/解密」页面（`ChannelsPage.ets`）与 `rawfile/enc.js`、`signer.html`；该功能为审核高风险项，详见 `08-过审风险与应对.md`。
- 新增应用内《隐私政策与用户协议》页面与「问题反馈」页面：首页底部可进入反馈页，填写描述后复制反馈内容或前往 GitHub Issues 提交。
- 官网与隐私政策已发布到 GitHub Pages：`https://andoudou188188.github.io/AppVideoDown/`。

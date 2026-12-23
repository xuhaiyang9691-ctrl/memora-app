# Memora V4.0.0 iOS (.ipa) 免费云端打包指南

由于 Apple 限制 `.ipa` 必须在 macOS + Xcode 环境下构建，本项目已为您完成全部 iOS 原生配置（红底柴犬全套图标、相机/相册/麦克风/语音权限、中/日离线 OCR Podfile、官方 Gemini App 一键唤起通道）及 GitHub Actions 免费云端打包流水线。

---

## 3 步免费获取 `Memora-v4.0.0.ipa`

### 第 1 步：把项目推送到你的 GitHub 仓库（私有/公开均可）
在 GitHub 新建一个空仓库（例如 `memora-app`），然后在项目目录 `C:\Users\AZ-ID-068\.gemini\antigravity\scratch\vocab_deck` 打开终端执行：

```powershell
git init
git add .
git commit -m "Memora V4.0.0"
git branch -M main
git remote add origin https://github.com/你的用户名/memora-app.git
git push -u origin main
```

### 第 2 步：在 GitHub 网页一键启动云端 macOS 编译
1. 打开你的 GitHub 仓库页面 → 点击顶部 **Actions** 标签；
2. 左侧选中 **Build Memora iOS IPA**；
3. 点击右侧 **Run workflow** → 保持默认 `v4.0.0` → 点击绿色 **Run workflow** 按钮；
4. 等待约 **4–6 分钟**，全部步骤变绿即构建完成。

### 第 3 步：下载并安装 `Memora-v4.0.0.ipa`
1. 点进刚才变绿的构建记录，滑到底部 **Artifacts**，点击 **`Memora-v4.0.0.ipa`** 下载压缩包并解压出 `.ipa` 文件；
2. 安装到 iPhone / iPad：
   - **巨魔商店（TrollStore）设备**：直接用巨魔打开 `.ipa` 一键永久安装（永不掉签）；
   - **普通未越狱设备**：使用 **Sideloadly** / **AltStore** / **爱思助手**，登录你的 Apple ID 签名并安装到手机（免费 Apple ID 每 7 天需重签一次）。

---

## 安装后与安卓手机实时同步
在 iPhone 上打开 Memora → 点首页右上角云同步图标 → 填入你现有的 **飞牛 NAS WebDAV 地址、账号与密码**，即可与安卓手机无缝双向同步全部词库、SM-2 复习进度与每日更新进度！

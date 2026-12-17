<p align="center">
  <img src="assets/logo.svg" width="88" alt="Roomy logo">
</p>

<h1 align="center">Roomy for Mac（简体中文说明）</h1>

<p align="center">
  <b>给 Mac 腾空间，用大白话讲清楚每一项是什么，绝不乱动你的个人文件。</b>
</p>

<p align="center">
  <img src="docs/shots/01-home.svg" alt="Roomy macOS 首页" width="49%">
  <img src="docs/shots/03-results.svg" alt="Roomy macOS 扫描结果" width="49%">
</p>

`Roomy for Mac` 基于原版 Roomy 的产品理念，使用 **Swift 6 + SwiftUI + AppKit** 从零重写为纯原生 macOS 清理工具（零第三方依赖、完全离线、零遥测、MIT 开源）。

## 为什么做 Mac 专版

市面上常见的 Mac 清理工具要么闭源收费、常驻一堆后台守护进程，要么粗暴地把整个 `~/Library/Caches` 一锅端。Roomy 只做两件事：

1. **先把账算明白**：把真正吃掉 Mac 几十 GB 空间的大户（Xcode `DerivedData`、Homebrew / npm / pip / uv / Conda 安装包缓存、微信/飞书/Discord/Cursor/VS Code 运行缓存、旧 `.dmg`/`.pkg` 安装包、长期没打开的 Steam 游戏）逐项列出来，用人话写清楚删了会怎样。
2. **把决定权留给你**：严格区分 **「安全」**（默认勾选，删后应用会自动重建）和 **「自行决定」**（默认不勾选，删除前弹窗确认，且默认支持先移入废纸篓，后悔随时能在访达里「放回原处」）。

## 扫描与清理范围（共 13 类）

### 默认安全项（`安全`）
- **废纸篓**：`~/.Trash` 里还没清空的文件。
- **系统与应用临时文件**：当前用户临时目录（`/private/var/folders/.../T`）中超过 24 小时未动过的临时文件，自动避开 `launchd`、`ssh` 等活跃运行时目录。
- **浏览器网页缓存**：Safari、Chrome、Arc、Edge、Brave、Vivaldi、Firefox、Opera 的图片和脚本缓存。**绝不触碰书签、密码、Cookie 和登录状态。**
- **桌面应用缓存**：微信（仅清 `Library/Caches` 运行与网页缓存，**绝不碰聊天记录数据库**）、企业微信、飞书/Lark、钉钉、Telegram、Discord、Slack、Teams、Zoom、VS Code、Cursor、Windsurf、JetBrains、Spotify、网易云音乐、QQ 音乐、Figma、Notion、Adobe 媒体缓存。
- **开发包管理器缓存**：Homebrew 下载包、`npm`、`pnpm`、`Yarn`、`Bun`、`pip`、`uv`、`Poetry`、`Conda`、`SwiftPM`、`CocoaPods`、`Cargo`、`Go`、`Gradle`、Playwright、Cypress。
- **Xcode 编译缓存与预览**：`DerivedData` 编译产物、模块索引与 `CoreSimulator` 缓存。
- **崩溃报告与过期日志**：`DiagnosticReports` 闪退报告以及 `~/Library/Logs` 下超过 7 天的旧日志。
- **Metal 与游戏着色器缓存**（安全，但默认不勾选）：Steam 着色器缓存、Blender / Unity / Unreal 缓存。

### 需你确认项（`自行决定`，默认均不勾选）
- **旧版真机调试包与打包归档**：`iOS / watchOS / tvOS / visionOS DeviceSupport` 真机符号包，以及超过 30 天的旧 `.xcarchive`。
- **旧安装包镜像（DMG / PKG）**：「下载」文件夹顶层下载超过 7 天的 `.dmg`、`.pkg`、`.mpkg`。
- **久未动过的大体积下载**：「下载」文件夹中 >= 250 MB 且超过 30 天未访问/修改的大文件。
- **久未游玩的 Steam 游戏**：>= 1 GB 且超过 2 个月未打开的 Steam 游戏（点击按钮交由 Steam 官方卸载流程处理）。
- **已卸载应用的疑似残留**：`Application Support` 与 `Containers` 中不匹配任何已安装 `.app` 或 Homebrew Cask、体积 >= 50 MB 且超过 90 天未改动的文件夹。

## 空间地图（Space Map）的 Mac 专项适配

<p align="center">
  <img src="docs/shots/04-space-map.svg" alt="Roomy 空间地图" width="49%">
  <img src="docs/shots/06-share-card.svg" alt="Roomy 成果卡片" width="49%">
</p>

切换到 **「空间地图」** 标签页可以逐层点击查看任意磁盘的目录大小，右侧列出全盘最大的 40 个单文件：

- **APFS Firmlink 防重复统计**：针对 macOS 系统卷 `/` 与数据卷 `/System/Volumes/Data` 的双向挂载结构做了设备号校验，不会把 `/Users` 和 `/Applications` 重复算两遍，也不会把外接移动硬盘混进 `Macintosh HD`。
- **稀疏文件与 iCloud 云端占位识别**：按磁盘实际分配块（`st_blocks`）计算 `Docker.raw` 等稀疏镜像体积；仅在云端、未下载到本地的 iCloud 文件（`SF_DATALESS`）计为 0 字节。
- **大文件归属提示**：在「最大的文件」列表中自动标注 `Docker.raw`、OrbStack、Parallels/UTM/VMware 虚拟机磁盘、Ollama 本地大模型权重（`~/.ollama/models`）、HuggingFace 缓存、iPhone 本地备份（`MobileSync`）和系统 `sleepimage`，提醒到对应软件内管理，避免误删损坏镜像。

## 安全底线

- **只读扫描**：点「一键清理」之前不改磁盘上一个字节。
- **代码级目录硬保护（`FileOps.guardPath`）**：系统目录（`/`、`/System`、`/Applications`、`/Library`）、个人目录（桌面、文稿、图片、影片、音乐、「下载」根目录本身）以及隐私数据库（信息、邮件、钥匙串、iCloud 云盘、照片图库、iPhone 备份、Safari 书签、`~/.ssh`）在底层直接硬拦截，任何调用传入都会立即拒绝。
- **防软链接穿透（`SafeFs`）**：所有路径逐级 `lstat` 校验，配合 `O_NOFOLLOW`、`fcntl(F_GETPATH)` 与 `unlinkat` 基于内核文件描述符执行删除，遇到任何软链接一律跳过，绝不顺着软链接删到目标目录。
- **占用与锁定文件自动跳过**：正在被打开应用加锁（`O_EXLOCK`）或用户设为锁定（`UF_IMMUTABLE`）的文件自动跳过。
- **无需管理员（`sudo`）权限**：全程普通用户权限运行；支持顶部菜单栏常驻、开机登录自启、低空间提醒与每周空闲（键鼠空闲满 5 分钟且接通电源时）后台缓存提醒。

## 安装与首次打开说明

系统要求：**macOS 14 Sonoma 及以上**（原生支持 Apple Silicon `arm64`）。

1. 从 [Releases](https://github.com/yichensunjoe/roomy/releases) 下载 `.dmg` 或 `.zip`，将 `Roomy.app` 拖入「应用程序」（`/Applications`）。
2. 由于开源构建采用本地 ad-hoc 签名，首次打开若遇到 macOS Gatekeeper 拦截弹窗，可在 **系统设置 → 隐私与安全性** 底部点击 **「仍要打开」**，或在终端执行一条命令放行：

```bash
xattr -dr com.apple.quarantine /Applications/Roomy.app
open /Applications/Roomy.app
```

3. *（可选）* 如需一并扫描「废纸篓」和 Safari 缓存，可在 **系统设置 → 隐私与安全性 → 完全磁盘访问权限** 中勾选 `Roomy`。不开启也不影响其余所有清理功能。

## 本地编译与自检

无需安装 30 GB 的完整 Xcode，仅安装系统自带的 Command Line Tools（`xcode-select --install`）即可编译和测试：

```bash
# 运行全部 20 项安全与功能单元测试
swift test

# 直接运行（加 --demo 可使用内置演示数据体验全部界面）
swift run Roomy
swift run Roomy --demo

# 打包生成 dist/Roomy.app 及发布压缩包
./scripts/bundle.sh --package

# 执行六项无头安装与只读实扫核对
./scripts/verify-install.sh dist/Roomy.app
```

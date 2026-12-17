# Changelog

## 0.2.0 — macOS Native Edition (2026-12-17)

Complete native macOS rewrite (**Swift 6 + SwiftUI + AppKit**, zero external dependencies) replacing the upstream Windows/.NET WPF implementation:

- **13 macOS-native cleanup categories**:
  - **Safe**: Trash (`~/.Trash`), user temp files (`/private/var/folders`, >24h), Browser caches (Safari, Chrome, Arc, Edge, Brave, Vivaldi, Firefox, Opera), Desktop app caches (WeChat caches-only, WeCom, Feishu/Lark, DingTalk, Telegram, Discord, Slack, Teams, Zoom, VS Code, Cursor, Windsurf, JetBrains, Spotify, NetEase/QQ Music, Figma, Notion, Adobe), Developer package caches (Homebrew, npm, pnpm, Yarn, Bun, pip, uv, Poetry, Conda, SwiftPM, CocoaPods, Cargo, Go, Gradle, Playwright, Cypress), Xcode build & preview caches (`DerivedData`, `CoreSimulator` caches), Crash reports & old logs (`DiagnosticReports`, >7d app logs), and Graphics/game shader caches.
  - **Your call (unticked by default, confirmation-protected)**: iOS/watchOS/tvOS/visionOS `DeviceSupport` & old Xcode `Archives`, old `.dmg`/`.pkg` installers in `~/Downloads`, untouched big downloads (>=250 MB, >30d), unplayed Steam Mac games (>=1 GB, >60d), and orphan folders in `Application Support` / `Containers` (>=50 MB, >90d) matching no installed Mac app or Homebrew Cask.
- **Darwin descriptor-pinned safety engine (`SafeFs` & `FileOps.guardPath`)**:
  - Component-by-component `lstat` + `O_NOFOLLOW` + `fcntl(F_GETPATH)` + `unlinkat` deletion that never traverses symlinks.
  - Hard-blocks macOS system directories, personal folders (`Desktop`, `Documents`, `Pictures`, `Movies`, `Music`, `Downloads` root), and sensitive vaults (`Messages`, `Mail`, `Keychains`, `MobileSync` iOS backups, `Mobile Documents` iCloud Drive, `Photos`, `Safari` bookmarks, `~/.ssh`).
  - Native **Move to Trash** (`FileManager.trashItem`) option for "Your call" files so items can be restored in Finder.
- **APFS-aware Space Map & Big File Labels**:
  - Deduplicates `/` and `/System/Volumes/Data` APFS firmlinks, skips external volume mounts when scanning `/`, respects sparse file physical allocation (`st_blocks`), and ignores evicted iCloud dataless placeholders (`SF_DATALESS`).
  - Plain-language annotations for `Docker.raw`, OrbStack, Parallels/UTM/VMware virtual disks, Ollama & HuggingFace local LLM weights, iPhone backups, and `sleepimage`.
- **macOS Menu Bar & Idle Monitor**:
  - Optional `NSStatusItem` menu bar residence, user `LaunchAgent` start-at-login, low-space alerts, and weekly cache checks gated on 5 minutes of HID idle (`CGEventSource`) + AC wall power (`IOKit.ps`).
- **Bilingual UI & Tooling**:
  - Built-in **简体中文** and **English** UI with live language switching in Settings, Retina share card export, headless `--scan-report`, `--shots`, `--export-icon`, `scripts/bundle.sh`, `scripts/verify-install.sh`, and 20 automated Swift Testing checks.

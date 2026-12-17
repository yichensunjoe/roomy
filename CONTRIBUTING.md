# Contributing to Roomy for Mac

Roomy's top priority is **safety**: people trust it with their disk, so every cache path and cleanup rule must be verifiable and conservative.

## Principles

1. **Read-only by default**: Scanning must never write, move, or delete anything.
2. **Never delete irreplaceable user data**: Any folder that could contain chat history, logins, bookmarks, save games, local AI models, virtual machines, or project documents does not belong in `Safe`.
3. **Zero external packages**: Roomy builds with standard macOS system frameworks (`Foundation`, `Darwin`, `AppKit`, `SwiftUI`, `CoreGraphics`, `IOKit`, `UserNotifications`) and Swift Package Manager.

## Local Development

```bash
# 1. Run all safety & unit tests
swift test

# 2. Test UI in demo mode or against your Mac
swift run Roomy --demo
swift run Roomy

# 3. Package & run 6-point verification
./scripts/bundle.sh
./scripts/verify-install.sh dist/Roomy.app
```

Before opening a pull request that adds a new app cache path, verify on a real Mac that deleting that folder does **not** sign the user out, erase preferences, or delete user-created content.

# 1001SSH iOS

iOS / iPadOS client for **1001SSH** (`iOS 16.0+`, Universal iPhone & iPad) with the unified **如玉似冰** frosted light grayscale-jade UI.

## Installation
Download the latest IPA (`1001SSH-iOS-v<version>-release.ipa` or `1001SSH-iOS-v<version>-unsigned.ipa` for TrollStore / AltStore / SideStore / Sideloadly) from [GitHub Releases](https://github.com/yellowdking/1001SSH-iOS/releases/latest).

## Features
- **iPadOS Adaptation**: `NavigationSplitView` sidebar with quick session switcher, multi-column grids, `.page`/`.form` adaptive sheets, floating-keyboard-aware layout, trackpad I-beam cursor & context menu, Stage Manager DPI resync, landscape QR camera rotation handling, and Magic Keyboard shortcuts (`Cmd+1..9`, `Cmd+W`, `Cmd+=/−/0`, `Cmd+O/E/F/K`, Option/Alt, `F1–F12`).
- **SSH & Terminal**: Multi-tab CoreText VT100/xterm-256color terminal, Touchpad cursor engine, Ed25519 / RSA-4096 key generator, deployer & password-recovery unlock, IPv6 + Jump Host & SOCKS5/HTTP proxy, Paste Guard, Keyword Highlighting, and Autocomplete.
- **Docker & Ops**: Auto update check summary popup, direct & proxy container pulls, Compose full-stack updates, post-update container health warning banners, port/process inspection, session proxy acceleration, and `setip` v3 regional access control (31 provinces).
- **SFTP & Multi-Device Sync**: Inline UTF-8 editor, batch execution, tunnel forwarding, local snapshots, Face ID / Touch ID vault lock, and cross-device sync across Windows, macOS, Android, and iOS.

## Self-Hosted Sync Relay (Optional)
```bash
docker run --rm -v synctool_data:/data bbplin/synctool:latest init --public-host <公网IP>
docker run -d --name synctool-relay --restart unless-stopped -p 54843:54843 -e SYNCTOOL_SPOOL_EPHEMERAL_WRAP=true -v synctool_data:/data bbplin/synctool:latest
```

## Build (macOS / Xcode 16)
```bash
bash scripts/build_xcframework.sh
python3 scripts/gen_ios_icons.py
xcodegen generate
xcodebuild test -project Ssh1001.xcodeproj -scheme Ssh1001 -destination "platform=iOS Simulator,name=iPhone 16" CODE_SIGNING_ALLOWED=NO
```

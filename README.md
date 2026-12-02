# Sift

Sift is a native macOS file workbench. The left side is a Finder-style browser —
places, a file list with name / size / modified date, and the usual navigation.
The right side is an LLM chat pane that can list, search, read and organize the
same files through agent tools, so you can ask questions — or say "move the
screenshots to the Desktop" — instead of clicking around.

Sift was extracted from [Wharf](https://github.com/CofficLab/Wharf), which in
turn was extracted from [Folio](https://github.com/CofficLab/Folio) and
[Lode](https://github.com/CofficLab/Lode) and [Lumi](https://github.com/CofficLab/Lumi),
and keeps the Kernel / Provider / Plugin architecture: the kernel owns lifecycle
and dependency wiring, providers expose host capabilities, and plugins implement
features. Like its sibling apps, Sift keeps no Factory package of its own —
`SiftApp/SiftHostManifest.swift` declares the host differences and the shared
`LumiFactory` engine interprets them.

[![CI](https://github.com/CofficLab/Sift/actions/workflows/ci.yml/badge.svg)](https://github.com/CofficLab/Sift/actions/workflows/ci.yml)
[![CodeQL](https://github.com/CofficLab/Sift/actions/workflows/codeql.yml/badge.svg)](https://github.com/CofficLab/Sift/actions/workflows/codeql.yml)
[![Hygiene](https://github.com/CofficLab/Sift/actions/workflows/hygiene.yml/badge.svg)](https://github.com/CofficLab/Sift/actions/workflows/hygiene.yml)
[![Swift](https://img.shields.io/badge/Swift-6.0+-orange.svg)](https://swift.org)
[![macOS](https://img.shields.io/badge/macOS-14.0+-blue.svg)](https://developer.apple.com/macos/)
[![License](https://img.shields.io/badge/License-GPLv3-blue.svg)](LICENSE)

## Download

Download the latest DMG from the [Releases](https://github.com/CofficLab/Sift/releases)
page, or grab it from the [product page](https://www.coffic.cn/zh-cn/products/sift).

## Features

- **Finder-style browser** — places sidebar (Home, Desktop, Documents,
  Downloads, Pictures, Applications, root), back / forward / up navigation,
  folder-first sorting by name, size or modified date, hidden-file toggle, and
  quick filtering of the current folder.
- **File handling** — double-click to enter folders or open files, reveal in
  Finder, copy path, rename, new folder, and move to Trash.
- **Read tools** — `fs_list_directory`, `fs_file_info`, `fs_read_text` and
  `fs_search`, all `.safe` and run in parallel. `fs_reveal_in_app` navigates the
  browser to a path you ask about.
- **Write tools** — `fs_create_folder`, `fs_rename` and `fs_copy` (`.medium`);
  `fs_move`, `fs_write_text` and `fs_trash` (`.high`, explicit approval
  required). Writes run serially and report the resulting path.
- **Safety rails** — root and the home directory are protected from rename /
  move / trash; `fs_trash` uses the macOS Trash (recoverable), and overwrites
  require an explicit `overwrite=true`.
- **Chat** — the shared Lumi chat stack: conversations, streaming, provider
  selection (OpenAI-compatible, Anthropic, DeepSeek, Zhipu, Kimi, MLX, …).
- **Themes** — the shared LumiUI theme system and theme packs.

## Architecture

```
SiftApp/                      Host manifest, provider assembly, SwiftUI entry
SiftTests/                    Manifest, tool registration and file-service tests
SiftUITests/                  Launch smoke test
Packages/PluginFileManager/   The file plugin: service, model, views, agent tools
Packages/PluginRootView/      Workbench shell (Rail + content + chat tail pane)
Packages/KitShell/            Shell helpers
Packages/Provider*/           Thin local wrappers over shared LumiProviders
```

`PluginFileManager` contributes an ActivityBar entry, a Rail tab with the
"Places" sidebar, and the main content view. Agent tools are registered into the
host `ToolManagerProviding`, and an `AgentRuleContributing` rule teaches the
model the safety conventions above.

## Development

Single-architecture build (required; the ACP executable checks architecture):

```sh
cd Sift
xcodebuild -project Sift.xcodeproj -scheme Sift -configuration Debug \
  -destination 'platform=macOS,arch=arm64' ARCHS=arm64 ONLY_ACTIVE_ARCH=YES \
  CODE_SIGNING_ALLOWED=NO build
```

Tests:

```sh
xcodebuild test -project Sift.xcodeproj -scheme Sift \
  -destination 'platform=macOS,arch=arm64' ARCHS=arm64 ONLY_ACTIVE_ARCH=YES \
  CODE_SIGNING_ALLOWED=NO
```

Package-level tests for the file plugin (service and tools are covered by the
app test bundle as well):

```sh
swift test --package-path Packages/PluginFileManager
```

## Requirements

- macOS 14.0+
- Xcode 16+ (Swift 6)

## License

GPL-3.0. See [LICENSE](LICENSE).

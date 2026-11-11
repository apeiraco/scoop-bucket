# Changelog

This history covers package additions, retirements, migrations and fixes. It omits routine checks and version bumps.

## 2027-01-01

### Added

- Added Argus for x64 and ARM64 with persistent settings and history.
- Added LightC for x64 with portable configuration, data and WebView storage.
- Added par2cmdline-turbo for x64 and ARM64, available as `par2`.
- Added rustyfiles for x64 and ARM64 with portable settings preserved across updates.

## 2026-12-26

### Fixed

- Fixed Cheat Engine installation after the public download link began serving a web installer. Scoop now gets the full installer URL and SHA256 from Chocolatey, verifies the publisher and extracts the files with Windows Sandbox or Sandboxie Plus.
- Enabled Cheat Engine installation over SSH with Sandboxie Plus when the same user has an active console or RDP session. A temporary task runs in that session and reports the result to Scoop.
- Fixed stale hashes when publishers replace GitHub release assets without changing the version. Excavator now uses the SHA256 reported by GitHub for an exact, unique asset match. It skips deprecated and discontinued packages.

## 2026-12-25

### Added

- Added `Impulse`, a standalone client for Wand trainers and Cheat Engine tables. It preserves its local data across updates.

### Discontinued

- Stopped updates and new installations of `Wand-Enhancer` after upstream removed files required to build it. Existing installations remain in place. Install `apeiraco/Impulse` separately to use the new client.

## 2026-12-12 to 2026-12-13

### Fixed

- Linked MoonlightWeb's saved data before setup starts the server so it reuses the existing identity and avoids locking files during migration.
- Improved MoonlightWeb installation errors to point to the setup log when available and explain what to do if elevation fails before logging starts.

## 2026-09-25

### Added

- Added `devduo` for testing iPhone Duo layouts in desktop WebKit.

### Fixed

- Fixed prompts in Windows PowerShell 5.1 when replacing or removing nonempty directory links. The persistence helpers leave the target data intact.

## 2026-09-19 to 2026-09-23

### Added

- Added `moonlight-web` for browser-based game streaming on x64 and ARM64.

### Changed

- Switched MoonlightWeb to the upstream installer so its elevated helpers run from Program Files. Scoop preserves application data and keeps the native installation in place during updates.

### Fixed

- Fixed MoonlightWeb setup after a computer rename, junction removal in Windows PowerShell 5.1 and helper loading when the bucket has a custom name.
- Initialized a Git worktree in the Wand Enhancer source archive so upstream documentation tests could find the source files.

## 2026-07-28

### Changed

- Migrated LinguaGacha settings to the new `userdata` directory and adjusted extraction for the Windows x64 archive.
- Switched WSL Dashboard to the portable x64 archive.
- Switched Wand Enhancer to local builds from tagged source using Visual Studio and mise from PATH.

### Deprecated

- Froze the local llama.cpp variants in favor of [ScoopInstaller/Versions](https://github.com/ScoopInstaller/Versions). Use `versions/llama.cpp-hip-radeon` for the former `llama.cpp-hip-gfx1101` package.

### Fixed

- Fixed release detection for Dango Translator's `Ver.` tags, MoveEpicGamesGames prereleases and the download metadata used by LM Studio and MTool.
- Updated LunaTranslator and calibre-web to find renamed or revisioned Windows downloads.

## 2026-05

- Replaced `Wemod-Patcher` with `Wand-Enhancer`, added a Start menu shortcut and kept the old package name as a deprecated migration entry.

## 2026-04

- Added `wsl-dashboard`, `rebased` and `cockpit-tools`.
- Published the English and Chinese documentation site on GitHub Pages.

## 2026-03

- Added the `Source-Han-Sans-SC` font package.
- Fixed JHenTai release detection when the Windows archive includes a build number.

## 2026-02

- Added `LMStudio`, `LinkEase`, `cherry-studio` and `dandanplay`.
- Introduced shared persistence helpers for applications that store data outside Scoop. The generated restore script resolves user paths on the machine where it runs.

## 2026-01

- Added `Sakura-Launcher-GUI`, eight llama.cpp packages for different backends, `BaiduNetdisk`, `calibre-web` and `qianji`.
- Added `LunaTranslator`, `MTool`, `Game-Save-Manager`, `LinguaGacha`, `MoveEpicGamesGames`, `HikariFieldClient`, `DLsiteNest`, `Dango-Translator`, `animeko` and `bilibili`.
- Made architecture selection explicit for existing packages and corrected license metadata.
- Fixed MTool's first-run storage initialization, Dango Translator's extraction path and the handling of bilibili's nested installer.

## 2025-11

- Added `ContextMenuManager`, `Wemod-Patcher`, `dismplusplus`, `fresh`, `ut`, `UEFIExtract`, `UEFIFind` and `UEFITool`.
- Added archived builds of `minio` and `minio-client`.
- Fixed Dism++ archive detection and preserved its configuration across updates.

## 2025-08

- Added `seaweedfs` and `seaweedfs-large-disk`.

## 2025-02 to 2025-04

- Added `Game-Cheats-Manager` and `cheat-engine`.
- Fixed Game Cheats Manager installer extraction and preserved its `apps` directory. Updated Cheat Engine shortcuts to use its architecture-selecting launcher.

## 2025-01

- Launched the bucket with `JHenTai` and `Watt-Toolkit`.

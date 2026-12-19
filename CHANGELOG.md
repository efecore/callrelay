# Changelog

All notable changes to CallRelay will be documented in this file.

## [1.0.0] - 2026-12-19

### Added
- Real-time incoming call relay (`SpringBoard` injection) via `TUCallCenterCallStatusChangedNotification` and `TUCallCenterVideoCallStatusChangedNotification` with `0.20s` Contacts resolution wait.
- Zero idle RAM networking (`ephemeralSessionConfiguration`, caches/cookies/credentials disabled, `finishTasksAndInvalidate` on completion).
- Lazy auto-purging deduplication cache (30-second TTL, 50-key cap cleared before insertion).
- Zero-NAND privacy mode (detailed logging disabled by default, manual RAM & NAND purge button).
- Apple-HIG 3-Step Setup Wizard in `Settings > CallRelay` with 128-bit CSPRNG topic generation, offline `CoreImage` QR code pairing, and live SpringBoard test verification with haptic feedback.
- Home Screen **Deep Sleep** toggle app (`/Applications/CallRelaySleep.app`, `UIApplicationExitsOnSuspend = true`, exits immediately leaving 0 KB RAM) with Airplane Mode, Low Power Mode, Wi-Fi/BT toggles, and screen lock (`_simulateLockButtonPress` → `SBSLockDevice` fallback).
- Optional `Authorization: Bearer` token support and configurable Device Name.
- Automatic bilingual UI (English & Turkish) across tweak, Settings, Setup Wizard, and Deep Sleep app.
- Self-contained Apple-design GitHub Pages showcase & setup guide (`docs/index.html`, EN/TR).
- Portable macOS build script (`scripts/build.sh`) targeting pinned iOS 12.4 SDK with `-Oz -Wall -Werror`, GNU tar `0:0`, `ar -rcS`, `postinst`/`postrm` `uicache`, and SHA256 checksum output.

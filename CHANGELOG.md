# Changelog

All notable changes to CallRelay / AramaBildir will be documented in this file.

## [1.1.2] - 2026-12-22

### Added
- **1-Tap Lock Screen Home Screen App (`/Applications/CallRelayLock.app`):** Minimal padlock icon that locks the screen instantly via `SpringBoard` (no power button needed) and exits with `exit(0)` (`UIApplicationExitsOnSuspend = true`, 0 KB idle RAM).

### Fixed (Independent Security & Code Audit)
- **ARC Data Race:** Guarded `gDeviceName` and `gBearerToken` reads/writes with `gPrefsLock` (`@synchronized`) to prevent concurrent `objc_storeStrong`/`objc_retain` crashes in `SpringBoard`.
- **Retain Cycles (5 alert handlers):** Captured `__weak` `UIAlertController` and `self` references in all alert action blocks so Settings controllers deallocate properly.
- **Non-ASCII HTTP `Title` & Header Safety:** Stripped embedded `\r`/`\n` in `safeString()` and RFC 2047 UTF-8 Base64-encoded non-ASCII `Title` headers (fixes curly apostrophes `’` and Turkish characters).
- **Observer Lifecycle:** Moved `CFNotificationCenter` observers from `viewDidLoad`/`dealloc` to `viewWillAppear:`/`viewWillDisappear:`.
- **Hotspot Keep-Alive Polish:** Cached `MobileWiFi` `dlsym` pointers once via `dispatch_once`, reported `Unavailable` (`-1`) instead of getting stuck on `Checking...`, and reset `gLastHotspotMIS` when stopping the timer.
- **Deep Sleep Toggle Sync:** Enabling CallRelay from Settings while in Deep Sleep now properly posts `normalmode` to restore Airplane Mode, Wi-Fi, and Low Power Mode.
- **Setup Wizard & Packaging:** Tracked `currentCard` explicitly to prevent orphaned cards on rapid taps, unified clipboard copy format (`crTopicShareValue`), and added legacy `uicache` fallback in `postinst`/`postrm`.

## [1.1.1] - 2026-12-22

### Fixed
- **Walltime Hotspot Timer (`45s`):** Switched the hotspot keep-alive timer from `DISPATCH_TIME_NOW` (`mach_absolute_time`, which pauses when the CPU sleeps) to `DISPATCH_WALLTIME_NOW` at a safer `45s` interval (`3s` leeway) so brief lock-screen sleeps don't miss the 90s `wifid` timeout.
- **Deep Sleep Wake Race:** Delayed the initial hotspot check by `3.0s` when waking from Deep Sleep so Wi-Fi/cellular interfaces come up before reading `mis` state (avoids false `Off in iOS Settings` status).
- **Deep Sleep Guard & Cache Reset:** Blocked manual `hotspotcheck` re-arm during Deep Sleep (in both tweak and Settings UI), and reset `gLastHotspotMIS` on `purgeRuntimeAndDiskData` / `disableHotspotDiscovery` so Settings status never gets stuck on `Checking...`.

## [1.1.0] - 2026-12-22

### Added
- **Keep Hotspot Alive (`Erisim Noktasini Acik Tut`):** Dedicated **Personal Hotspot / Kisisel Erisim Noktasi** management section in **Settings → CallRelay / AramaBildir** with live status (`Broadcasting (60s)` / `Off in iOS Settings` / `Paused (Deep Sleep)`), toggle (default **OFF** for 0 RAM / 0 timer overhead), and **Re-arm Hotspot Now** button. Uses the proven `misctl` pattern from `maliv2/ios-hotspot-vpn-keepalive` (`MobileWiFi.framework` `WiFiManagerClientGetMISState` / `SetMISDiscoveryState`, `CFRelease` after each call): re-arms discovery every `60s` (`5s` leeway) and on lock state change **only when Personal Hotspot is already ON (`mis != 0`)**, never forcing it on when disabled. Automatically pauses and disables discovery during **Deep Sleep**, and resumes on **Wake to Normal Mode**.

## [1.0.2] - 2026-12-19

### Added
- **Official Sileo / Zebra APT Repository (GitHub Pages):** Auto-generated `docs/Release`, `docs/Packages`, `docs/Packages.gz`, `docs/Packages.bz2`, `docs/CydiaIcon.png`, and `docs/debs/CallRelay_1.0.2_iphoneos-arm.deb` via `scripts/build.sh`. Future releases appear automatically inside Sileo & Zebra.
- **1-Tap Add to Sileo & Zebra Buttons** on `docs/index.html` and badges in `README.md` / `README.tr.md`.
- **Plain-Text QR Code + Share / AirDrop Button:** Setup Wizard Step 2 now encodes the plain `callrelay-...` topic name for `ntfy.sh` (so iOS Camera offers Copy instead of launching Safari) and adds a native `UIActivityViewController` **Share / AirDrop** button.

## [1.0.1] - 2026-12-19

### Added
- **Dual Branding (`CallRelay` / `AramaBildir`):** Automatic Turkish brand name **AramaBildir** across iOS Settings, Setup Wizard, test alerts, `README.tr.md`, and the GitHub Pages web page (`?lang=tr` ↔ `?lang=en` with live URL state sync).
- **Zero-Jargon Beginner Setup Guide:** Rewrote `docs/index.html`, `README.md`, and `README.tr.md` into a dead-simple 4-step guide (no terminal, no coding) with FAQ and direct download CTA.
- **Forum Launch Pack:** Added `docs/FORUM_POSTS.md` with ready-to-paste posts for Reddit (`r/jailbreak` / `r/LegacyJailbreak`) and Turkish forums (Technopat / DonanımHaber / ShiftDelete).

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

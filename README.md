# CallRelay

[![Platform](https://img.shields.io/badge/platform-iOS%2012%20(arm64)-0071e3.svg)](#installation)
[![License](https://img.shields.io/badge/license-MIT-22a853.svg)](LICENSE)
[![Build](https://img.shields.io/badge/compiler--Oz%20--Wall%20--Werror-555555.svg)](#building-from-source)

[Türkçe Dokümantasyon](README.tr.md) · [Interactive Setup Guide (GitHub Pages)](docs/index.html)

An ultra-lightweight, privacy-first **iOS 12 jailbreak tweak** that relays incoming cellular, FaceTime, and CallKit calls (caller name + phone number) to any **ntfy** HTTPS endpoint in real time — engineered for 1 GB RAM devices with **zero idle RAM**, **Zero-NAND flash writes by default**, an **Apple-HIG 3-Step Setup Wizard** (with offline QR code pairing), and a one-tap **Deep Sleep** Home Screen toggle for devices with broken power buttons.

## Features

- **Apple-HIG 3-Step Setup Wizard (`Settings > CallRelay > Setup Wizard`):**
  1. Generate a 128-bit random `https://ntfy.sh/callrelay-...` topic (`arc4random_buf`, `chmod 0600`), enter a custom HTTPS URL, or add an optional `Bearer` token.
  2. Pair your primary device using an **offline, locally rendered QR code** (`CoreImage` `CIQRCodeGenerator`) or one-tap copy.
  3. Run a live end-to-end test through `SpringBoard` with latency display (`HTTP 200 (ms)`) and haptic feedback.
- **Zero Idle RAM:** No persistent `NSURLSession`, `URLCache`, `HTTPCookieStorage`, or `URLCredentialStorage` stays in `SpringBoard` between calls. Every session is created ephemerally and released via `finishTasksAndInvalidate`.
- **Zero-NAND Privacy Mode (Default):** Detailed logging and caller history are **disabled by default** (`debugLog = NO`). Dedup keys auto-purge from memory 30 seconds after the last call.
- **Deep Sleep Home Screen Toggle (`/Applications/CallRelaySleep.app`):**
  - One-tap Home Screen icon enables Airplane Mode + Low Power Mode, disables Wi-Fi/Bluetooth/CallRelay, locks the screen without the hardware power button (`_simulateLockButtonPress` → `SBSLockDevice` fallback), and exits (`exit(0)`) leaving **0 KB in RAM**.
  - Tapping it again restores **Normal Mode**.
- **Automatic Bilingual UI (EN / TR):** Switches automatically between English and Turkish based on iOS system language.

## Architecture

| Component | Path / Target | Purpose |
|---|---|---|
| `src/CallRelayTweak.m` | `/Library/MobileSubstrate/DynamicLibraries/CallRelay.dylib` (`com.apple.springboard`) | Call listener, `0.20s` Contacts wait, on-demand HTTPS relay, Deep Sleep & screen lock |
| `src/CallRelayPrefs.m` | `/Library/PreferenceBundles/CallRelayPrefs.bundle` | `Settings > CallRelay` UI, 3-Step Setup Wizard (QR + Test), topic/token manager, monospace log viewer |
| `src/CallRelaySleep.m` | `/Applications/CallRelaySleep.app` (`UIApplicationExitsOnSuspend = true`) | Zero-RAM Home Screen toggle for Deep Sleep / Normal Mode |
| `docs/index.html` | GitHub Pages | Self-contained Apple-design showcase & interactive setup guide (EN/TR) |

## Installation

1. Download or build `dist/CallRelay_1.0.0_iphoneos-arm.deb` (verify SHA256 using the `.sha256` file).
2. Transfer to your jailbroken iOS 12 device and install via **Sileo**, **Zebra**, or `dpkg -i`.
3. Respring (`sbreload`).
4. Open **Settings > CallRelay > Setup Wizard (QR & Test)**.

## Security & Privacy

See [SECURITY.md](SECURITY.md) for the threat model, Zero-NAND hygiene, `chmod 0600` file permissions, and responsible disclosure guidelines.

- **Fail-Closed:** No hardcoded fallback topic exists.
- **HTTPS Only:** Plain `http://` URLs are rejected. iOS 12 natively includes **ISRG Root X1**, so TLS verification remains fully enabled.
- **Optional Bearer Token:** Supports authenticated self-hosted or protected `ntfy` topics.

## Building from Source (macOS)

Requires Xcode Command Line Tools (`clang`, `codesign`, `tar`, `ar`, `shasum`) and `python3`.

```bash
chmod +x scripts/build.sh
./scripts/build.sh
```

The script fetches the pinned iOS 12.4 SDK (`theos/sdks` `master-146e41f`), compiles all three `arm64` binaries with `-Oz -Wall -Werror`, generates `Icon@2x.png` (120×120 PNG), and builds a legacy-`dpkg`-compatible `.deb` (GNU tar format, `0:0 root:wheel`, `ar -rcS` without `__.SYMDEF`) plus SHA256 checksum in `dist/`.

## Troubleshooting

- **`Inactive (Respring required)`:** Run `sbreload`. If your jailbreak's AMFI/CoreTrust rejects ad-hoc `codesign`, sign on-device with `ldid -S`:
  ```sh
  ldid -S /Library/MobileSubstrate/DynamicLibraries/CallRelay.dylib
  ldid -S /Library/PreferenceBundles/CallRelayPrefs.bundle/CallRelayPrefs
  ldid -S /Applications/CallRelaySleep.app/CallRelaySleep
  sbreload
  ```
- **No cellular alert while ringing:** Enable **Settings > Cellular > Cellular Data Options > Enable LTE > Voice & Data** (VoLTE).

## License

MIT — see [LICENSE](LICENSE).

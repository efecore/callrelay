# CallRelay *(Turkish name: AramaBildir)*

[![Platform](https://img.shields.io/badge/platform-iOS%2012%20(arm64)-0071e3.svg)](#super-easy-setup-2-minutes)
[![License](https://img.shields.io/badge/license-MIT-22a853.svg)](LICENSE)
[![Release](https://img.shields.io/badge/release-v1.1.2-0a84ff.svg)](https://github.com/efecore/callrelay/releases/latest)
[![Sileo Repo](https://img.shields.io/badge/Sileo%20Repo-Add%20Source-1d9a4a.svg)](sileo://source/https://efecore.github.io/callrelay)

[Türkçe Rehber (AramaBildir)](README.tr.md) · [Interactive Web Guide (EN)](https://efecore.github.io/callrelay/?lang=en) · [Web Rehberi (TR)](https://efecore.github.io/callrelay/?lang=tr) · [Forum Launch Posts](docs/FORUM_POSTS.md)

**When your old iPhone rings, your main phone knows immediately.**

CallRelay is an ultra-lightweight, open-source **iOS 12 jailbreak tweak** that forwards incoming caller name & phone number to any **ntfy** HTTPS channel — engineered for 1 GB RAM devices with **0 KB idle network RAM**, **Zero-NAND privacy by default**, an **Apple-HIG 3-Step Setup Wizard** (with offline QR code), and a one-tap **Deep Sleep** Home Screen toggle for broken power buttons.

---

## Super Easy Setup (2 Minutes — No Terminal!)

1. **What you need:**
   - Your old jailbroken **iOS 12** iPhone (with Sileo or Zebra).
   - Your main phone (iPhone or Android) with the free **ntfy** app installed. *(No account needed.)*
2. **Install via Sileo / Zebra Repo (Automatic Updates!):**
   - Add this source URL to **Sileo** or **Zebra**: `https://efecore.github.io/callrelay` *(or tap **Add to Sileo** on the [web guide](https://efecore.github.io/callrelay/?lang=en))*.
   - Install **CallRelay** → **Restart SpringBoard**. *(Future updates appear automatically in Sileo!)*
   - *(Manual alternative: download `CallRelay_1.1.2_iphoneos-arm.deb` from [GitHub Releases](https://github.com/efecore/callrelay/releases/latest).)*
3. **Run the Setup Wizard:**
   - Open **Settings → CallRelay → Setup Wizard (QR & Test)**.
   - Tap **Generate 128-bit Topic**, then tap **Continue**. A plain-text QR code (`callrelay-...`) and **Share / AirDrop** button appear.
4. **Copy Topic Name & Test:**
   - Scan the QR code (Camera offers **Copy** without opening Safari) or tap **Share / AirDrop** to send the topic name to your main phone.
   - Open **ntfy** on your main phone → tap **`+`** → paste the topic name → **Subscribe**.
   - Back on the old iPhone, tap **Send Test Notification**. If your main phone buzzes, you're done!

> **Tip (Broken Power Button):** Two 0 KB RAM Home Screen icons are included: **Lock Screen** (padlock — locks the screen instantly without touching the power button) and **Deep Sleep** (moon — enables Airplane Mode + Low Power Mode, disables Wi-Fi/BT/CallRelay/Hotspot, locks the screen, and exits). Tap Deep Sleep again to restore Normal Mode.
>
> **Tip (Keep Personal Hotspot Alive):** Open **Settings → CallRelay → Personal Hotspot** to toggle **Keep Hotspot Alive** (default OFF). Uses the proven `misctl` pattern (`mis != 0` only, 45s walltime re-arm) to reset iOS 12's 90-second timeout without forcing hotspot on or dropping connected clients. Automatically pauses in Deep Sleep.

---

## Why Is It Safe? (No Trust Required)

1. **No developer server & zero telemetry:** CallRelay never contacts any server owned by the author. Alerts go straight from your old iPhone to your own 128-bit random `ntfy` channel (or your self-hosted server).
2. **100% open source (MIT) + SHA256:** The entire codebase is just 3 small Objective-C files (`src/*.m`). Read every line in minutes, build the `.deb` yourself with `./scripts/build.sh`, or verify the release `.sha256` checksum.
3. **Full HTTPS/TLS verification:** Plain `http://` URLs are rejected and SSL checks are never disabled (uses iOS 12's built-in `ISRG Root X1` trust store). Optional `Authorization: Bearer` token support is included.
4. **Zero-NAND & 30s RAM wipe:** Logging is **OFF** by default (`debugLog = NO`). Caller names and numbers are never written to flash and auto-purge from RAM 30 seconds after the call. All local files use `chmod 0600`.
5. **Crash-safe & jailbreak-safe:** All hooks are wrapped in `@try/@catch` to prevent `SpringBoard` Safe Mode. Zero idle `NSURLSession` RAM is kept between calls, and **Deep Sleep** locks the screen without rebooting your jailbreak.

For the full threat model, see [SECURITY.md](SECURITY.md).

---

## Why It's Safe & Fast

- **Zero Idle RAM:** No persistent `NSURLSession` or caches stay in `SpringBoard`. Every session is ephemeral and torn down immediately via `finishTasksAndInvalidate`.
- **Zero-NAND Default:** Logging and caller history are **OFF** by default (`debugLog = NO`). Dedup keys auto-purge from RAM 30 seconds after the last ring.
- **Fail-Closed & HTTPS-Only:** No hardcoded public channel exists. iOS 12 natively trusts `ISRG Root X1`, so full TLS verification stays enabled.
- **Strict Permissions:** Topic, preferences, optional Bearer token, and optional logs are saved with `chmod 0600`. See [SECURITY.md](SECURITY.md).
- **Automatic Bilingual UI:** Displays **CallRelay** in English and **AramaBildir** in Turkish automatically based on device language.

## Architecture

| File | Install Path | Role |
|---|---|---|
| `src/CallRelayTweak.m` | `/Library/MobileSubstrate/DynamicLibraries/CallRelay.dylib` (`com.apple.springboard`) | Call listener (`0.20s` Contacts wait), ephemeral HTTPS relay, Deep Sleep & screen lock |
| `src/CallRelayPrefs.m` | `/Library/PreferenceBundles/CallRelayPrefs.bundle` | `Settings > CallRelay` UI, 3-Step Setup Wizard (offline QR + live test), log viewer |
| `src/CallRelaySleep.m` | `/Applications/CallRelaySleep.app` | Zero-RAM Home Screen toggle (`UIApplicationExitsOnSuspend = true`) |
| `docs/index.html` | GitHub Pages | Apple-design landing & beginner guide (`?lang=en` / `?lang=tr`) |

## Building from Source (macOS)

Requires Xcode Command Line Tools (`clang`, `codesign`, `tar`, `ar`, `shasum`) and `python3`:

```bash
chmod +x scripts/build.sh
./scripts/build.sh
```

Output: `dist/CallRelay_1.1.2_iphoneos-arm.deb`, `.sha256`, and updated Sileo/Zebra APT metadata in `docs/` (`-Oz -Wall -Werror`, pinned iOS 12.4 SDK, GNU tar `0:0`, `ar -rcS`).

## Troubleshooting

- **`Inactive (Respring required)`:** Run `sbreload`. If AMFI/CoreTrust rejects ad-hoc `codesign`, run `ldid -S` on-device on the 3 binaries and `sbreload`.
- **No cellular alert while ringing:** Enable **Settings → Cellular → Cellular Data Options → Enable LTE → Voice & Data** (VoLTE).

## Bug Reports & Contact

- **Bugs / Feature Requests / Help:** Open an issue on [GitHub Issues](https://github.com/efecore/callrelay/issues/new) with your iOS version, jailbreak name, and logs copied from **Settings → CallRelay → View Detailed Logs** *(logs never include phone numbers or secret topics)*.
- **Direct Email:** [efe@efedemir.tr](mailto:efe@efedemir.tr)
- **Security Vulnerabilities:** Please follow [SECURITY.md](SECURITY.md) (use GitHub Security Advisories or email `efe@efedemir.tr` privately).

## License

MIT — see [LICENSE](LICENSE).

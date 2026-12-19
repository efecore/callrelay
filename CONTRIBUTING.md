# Contributing to CallRelay

Contributions are welcome! Please keep the project **ultra-lightweight**, **dependency-free**, and **privacy-first**.

## Development Requirements

- macOS with Xcode Command Line Tools (`clang`, `codesign`, `tar`, `ar`, `shasum`)
- `python3` (standard library only)
- Jailbroken iOS 12 `arm64` device for runtime testing

## Standards

1. **Zero warnings:** All three binaries must compile cleanly with `-Oz -Wall -Werror`.
2. **iOS 12 compatibility:** Avoid iOS 13+-only APIs (e.g., `systemBackgroundColor`, `UIBlurEffectStyleSystemMaterial`, `secondaryLabelColor`).
3. **Zero-RAM / Zero-NAND:** Never introduce persistent idle sessions or write caller PII to disk by default.
4. **No secrets or personal data:** Keep all strings, prefixes, and defaults universal.
5. **Bilingual UI:** Add both English and Turkish strings via `CRLoc(en, tr)`.

## Build & Verify Before Opening a PR

```bash
./scripts/build.sh
(cd dist && shasum -a 256 -c CallRelay_1.0.0_iphoneos-arm.deb.sha256)
ar -tv dist/CallRelay_1.0.0_iphoneos-arm.deb
```

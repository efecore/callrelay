# CallRelay

[![Platform](https://img.shields.io/badge/platform-iOS%2012%20(arm64)-0071e3.svg)](#kurulum)
[![License](https://img.shields.io/badge/license-MIT-22a853.svg)](LICENSE)
[![Build](https://img.shields.io/badge/compiler--Oz%20--Wall%20--Werror-555555.svg)](#kaynaktan-derleme)

[English Documentation](README.md) · [İnteraktif Kurulum Rehberi (GitHub Pages)](docs/index.html)

Gelen hücresel, FaceTime ve CallKit aramalarını (kişi adı + telefon numarası) anında herhangi bir **ntfy** HTTPS adresine ileten, 1 GB RAM cihazlar için tasarlanmış ultra hafif ve gizlilik odaklı **iOS 12 jailbreak tweak'i**. Boşta **sıfır RAM**, varsayılan **Sıfır NAND** modu, çevrimdışı QR kodlu **Apple-HIG 3 Adımlı Kurulum Sihirbazı** ve güç tuşu bozuk cihazlar için tek dokunuşlu **Derin Uyku** ana ekran butonu içerir.

## Özellikler

- **Apple-HIG 3 Adımlı Kurulum Sihirbazı (`Ayarlar > CallRelay > Kurulum Sihirbazi`):**
  1. 128-bit rastgele `https://ntfy.sh/callrelay-...` konusu üret (`arc4random_buf`, `chmod 0600`), özel HTTPS URL veya isteğe bağlı `Bearer` token ekle.
  2. **Çevrimdışı, yerel QR kod** (`CoreImage` `CIQRCodeGenerator`) veya tek dokunuşla kopyalama ile ana telefonunu bağla.
  3. `SpringBoard` üzerinden canlı test gönder, gecikmeyi (`HTTP 200 (ms)`) ve dokunsal onayı anında gör.
- **Boşta Sıfır RAM:** Aramalar arasında `SpringBoard` içinde hiçbir kalıcı `NSURLSession`, `URLCache`, `HTTPCookieStorage` veya `URLCredentialStorage` tutulmaz; istek bitince `finishTasksAndInvalidate` ile bellek anında boşaltılır.
- **Sıfır NAND Gizlilik Modu (Varsayılan):** Detaylı loglama ve arama geçmişi varsayılan kapalıdır (`debugLog = NO`). Dedup anahtarları son aramadan 30 saniye sonra RAM'den silinir.
- **Ana Ekran Derin Uyku İkonu (`/Applications/CallRelaySleep.app`):**
  - Dokununca Uçak Modu + Düşük Güç Modu açılır, Wi-Fi/Bluetooth/CallRelay kapanır, güç tuşuna basmadan ekran kilitlenir (`_simulateLockButtonPress` → `SBSLockDevice` yedek) ve uygulama `exit(0)` ile kapanır (**0 KB RAM**).
  - Tekrar dokununca **Normal Mod**'a döner.
- **Otomatik Çift Dil (TR / EN):** Cihaz diline göre otomatik Türkçe/İngilizce çalışır.

## Mimari

| Bileşen | Yol / Hedef | Görev |
|---|---|---|
| `src/CallRelayTweak.m` | `/Library/MobileSubstrate/DynamicLibraries/CallRelay.dylib` (`com.apple.springboard`) | Arama dinleyici, `0.20s` rehber bekleme, geçici HTTPS iletimi, Derin Uyku ve ekran kilidi |
| `src/CallRelayPrefs.m` | `/Library/PreferenceBundles/CallRelayPrefs.bundle` | `Ayarlar > CallRelay` arayüzü, 3 Adımlı Kurulum Sihirbazı (QR + Test), topic/token yönetimi, log görüntüleyici |
| `src/CallRelaySleep.m` | `/Applications/CallRelaySleep.app` (`UIApplicationExitsOnSuspend = true`) | Sıfır RAM ana ekran Derin Uyku / Normal Mod anahtarı |
| `docs/index.html` | GitHub Pages | Tek dosyalık Apple-design tanıtım ve interaktif kurulum sayfası (TR/EN) |

## Kurulum

1. `dist/CallRelay_1.0.0_iphoneos-arm.deb` paketini indir veya derle (`.sha256` ile doğrula).
2. Jailbreak'li iOS 12 cihazına gönderip **Sileo**, **Zebra** veya `dpkg -i` ile kur.
3. Respring yap (`sbreload`).
4. **Ayarlar > CallRelay > Kurulum Sihirbazi (QR & Test)** ekranını aç.

## Güvenlik ve Gizlilik

Detaylar için [SECURITY.md](SECURITY.md) dosyasına bakın.

- **Fail-Closed:** Sabitlenmiş herkese açık fallback topic yoktur.
- **Sadece HTTPS:** Düz `http://` adresleri reddedilir. iOS 12 **ISRG Root X1** kök sertifikasını yerleşik içerdiği için TLS doğrulaması tamamen açık kalır.
- **İsteğe Bağlı Bearer Token:** Korumalı/kendi barındırdığın `ntfy` sunucularını destekler.

## Kaynaktan Derleme (macOS)

Xcode Command Line Tools (`clang`, `codesign`, `tar`, `ar`, `shasum`) ve `python3` gerektirir.

```bash
chmod +x scripts/build.sh
./scripts/build.sh
```

Sabitlenmiş iOS 12.4 SDK (`theos/sdks` `master-146e41f`) kullanılır; 3 `arm64` binary `-Oz -Wall -Werror` ile derlenir, `120×120` PNG ikon üretilir ve legacy-`dpkg` uyumlu `.deb` + SHA256 özeti `dist/` klasörüne yazılır.

## Sorun Giderme

- **`Pasif (Respring gerekli)`:** `sbreload` çalıştır. Jailbreak AMFI/CoreTrust ad-hoc `codesign` imzasını reddederse cihazda `ldid -S` ile imzala:
  ```sh
  ldid -S /Library/MobileSubstrate/DynamicLibraries/CallRelay.dylib
  ldid -S /Library/PreferenceBundles/CallRelayPrefs.bundle/CallRelayPrefs
  ldid -S /Applications/CallRelaySleep.app/CallRelaySleep
  sbreload
  ```
- **Hücresel aramada bildirim gelmiyor:** **Ayarlar > Hücresel > Hücresel Veri Seçenekleri > LTE'yi Etkinleştir > Ses ve Veri** (VoLTE) açık olmalıdır.

## Lisans

MIT — bkz. [LICENSE](LICENSE).

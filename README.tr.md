# AramaBildir *(Global adı: CallRelay)*

[![Platform](https://img.shields.io/badge/platform-iOS%2012%20(arm64)-0071e3.svg)](#çok-basit-kurulum-2-dakika)
[![License](https://img.shields.io/badge/license-MIT-22a853.svg)](LICENSE)
[![Release](https://img.shields.io/badge/release-v1.0.1-0a84ff.svg)](https://github.com/MineMover/CallRelay/releases/latest)

[English Documentation (CallRelay)](README.md) · [Web Rehberi (TR)](https://minemover.github.io/CallRelay/?lang=tr) · [Web Guide (EN)](https://minemover.github.io/CallRelay/?lang=en) · [Forum Tanıtım Metinleri](docs/FORUM_POSTS.md)

**Eski iPhone'un çaldığında, yeni telefonun anında bilsin.**

**AramaBildir**, jailbreak'li **iOS 12** cihazına gelen aramaları (kişi adı + telefon numarası) anında yeni telefonuna (**iPhone veya Android**) ileten açık kaynaklı ve ultra hafif bir tweaktir. 1 GB RAM'li eski telefonlar için **boşta sıfır RAM**, **varsayılan Sıfır NAND gizliliği**, çevrimdışı QR kodlu **Apple-HIG 3 Adımlı Kurulum Sihirbazı** ve güç tuşu bozuk cihazlar için tek dokunuşlu **Derin Uyku** ana ekran butonu içerir.

---

## Çok Basit Kurulum (2 Dakika — Terminal Yok!)

1. **Sadece ne lazım?**
   - Eski **iOS 12** iPhone (jailbreak'li, **Sileo** veya **Zebra** kurulu).
   - Yeni telefonun (iPhone veya Android) + App Store / Google Play'den ücretsiz **ntfy** uygulaması. *(Hesap açmana gerek yok.)*
2. **Paketi eski iPhone'a kur:**
   - [GitHub Releases](https://github.com/MineMover/CallRelay/releases/latest) sayfasından `CallRelay_1.0.1_iphoneos-arm.deb` dosyasını indir.
   - AirDrop ile eski iPhone'a gönder → dosyaya dokun → **Sileo** ile aç → **Kur** → **Restart SpringBoard**.
3. **Kurulum Sihirbazı'nı aç:**
   - Eski iPhone'da **Ayarlar → AramaBildir** *(İngilizce cihazda CallRelay)* → **Kurulum Sihirbazı (QR & Test)**.
   - **128-bit Rastgele Topic Oluştur** butonuna bas → **İleri** de. Ekranda QR kod çıkacak.
4. **Okut ve Test Et:**
   - Yeni telefonundaki **ntfy** uygulamasını aç → **`+`** butonuna bas → kopyalanan linki yapıştır (veya QR kodu okut).
   - Eski iPhone'da **Test Bildirimi Gönder** butonuna bas. Yeni telefonuna bildirim düştüyse bitti!

> **Güç tuşun bozuk mu?** Kurulumla birlikte ana ekrana hilal simgeli **Deep Sleep** ikonu eklenir. Dokununca Uçak Modu + Düşük Güç Modu açılır, Wi-Fi/BT/AramaBildir kapanır, ekran kilitlenir ve uygulama kapanır (**0 KB RAM**). Tekrar dokununca Normal Mod'a döner.

---

## Neden Güvenli? (Kimseye Güvenmeniz Gerekmiyor)

1. **Geliştirici sunucusu yok, sıfır telemetri:** AramaBildir bana veya başka bir sunucuya hiçbir veri göndermez. Bildirim doğrudan eski iPhone'undan senin 128-bit rastgele `ntfy` kanalına (veya kendi sunucuna) gider.
2. **%100 açık kaynak (MIT) + SHA256:** Tüm proje 5 dakikada okuyabileceğin sadece 3 küçük Objective-C dosyasından (`src/*.m`) oluşur. İstersen `./scripts/build.sh` ile kendin derle veya `.sha256` özetini doğrula.
3. **Tam HTTPS/TLS doğrulaması:** Düz `http://` adresleri reddedilir ve SSL doğrulaması asla kapatılmaz (iOS 12 yerleşik `ISRG Root X1` kök sertifikasına güvenir). İsteğe bağlı `Bearer` token desteği vardır.
4. **Sıfır NAND ve 30 sn RAM temizliği:** Loglama varsayılan **KAPALI** (`debugLog = NO`). Arayan kişi adı ve numarası diske hiç yazılmaz; aramadan 30 saniye sonra RAM'den silinir. Tüm yerel dosyalar `chmod 0600` izinlidir.
5. **Çökme korumalı ve jailbreak dostu:** Tüm hook'lar `@try/@catch` içindedir; `SpringBoard`'u Safe Mode'a düşürmez. Boşta 0 KB ağ RAM'i harcar ve **Derin Uyku** jailbreak'i bozmadan ekranı kilitler.

Detaylı tehdit modeli için bkz. [SECURITY.md](SECURITY.md).

---

## Neden Güvenli ve Çok Hafif?

- **Boşta Sıfır RAM:** `SpringBoard` içinde kalıcı `NSURLSession` veya önbellek tutulmaz. Bildirim biter bitmez `finishTasksAndInvalidate` ile bellek boşaltılır.
- **Sıfır NAND (Varsayılan):** Loglama ve arama geçmişi varsayılan kapalıdır (`debugLog = NO`). Dedup anahtarları aramadan 30 saniye sonra RAM'den silinir.
- **Fail-Closed & Sadece HTTPS:** Sabitlenmiş herkese açık kanal yoktur. iOS 12 yerleşik `ISRG Root X1` kök sertifikasına güvendiği için TLS doğrulaması tamamen açıktır.
- **Sıkı İzinler:** Topic, tercihler, isteğe bağlı Bearer token ve isteğe bağlı loglar `chmod 0600` ile saklanır. Detaylar: [SECURITY.md](SECURITY.md).
- **Otomatik Çift Dil:** Cihaz diline göre otomatik **AramaBildir** (TR) / **CallRelay** (EN) olarak açılır.

## Mimari

| Dosya | Kurulum Yolu | Görev |
|---|---|---|
| `src/CallRelayTweak.m` | `/Library/MobileSubstrate/DynamicLibraries/CallRelay.dylib` (`com.apple.springboard`) | Arama dinleyici (`0.20s` rehber bekleme), geçici HTTPS iletimi, Derin Uyku ve ekran kilidi |
| `src/CallRelayPrefs.m` | `/Library/PreferenceBundles/CallRelayPrefs.bundle` | `Ayarlar > AramaBildir` arayüzü, 3 Adımlı Kurulum Sihirbazı (QR + Test), log görüntüleyici |
| `src/CallRelaySleep.m` | `/Applications/CallRelaySleep.app` | Sıfır RAM ana ekran butonu (`UIApplicationExitsOnSuspend = true`) |
| `docs/index.html` | GitHub Pages | Apple-design tanıtım ve sıfır jargonlu kurulum rehberi (`?lang=tr` / `?lang=en`) |

## Kaynaktan Derleme (Geliştiriciler — macOS)

Xcode Command Line Tools (`clang`, `codesign`, `tar`, `ar`, `shasum`) ve `python3` yeterlidir:

```bash
chmod +x scripts/build.sh
./scripts/build.sh
```

Çıktı: `dist/CallRelay_1.0.1_iphoneos-arm.deb` ve `.sha256` (`-Oz -Wall -Werror`, sabit iOS 12.4 SDK, GNU tar `0:0`, `ar -rcS`).

## Sorun Giderme

- **`Pasif (Respring gerekli)`:** `sbreload` çalıştır. AMFI/CoreTrust ad-hoc `codesign` imzasını reddederse cihazda 3 binary için `ldid -S` yapıp `sbreload` at.
- **Wi-Fi kapalıyken hücresel aramada bildirim gelmiyor:** **Ayarlar → Hücresel → Hücresel Veri Seçenekleri → LTE'yi Etkinleştir → Ses ve Veri** (VoLTE) açık olmalı.

## Lisans

MIT — bkz. [LICENSE](LICENSE).

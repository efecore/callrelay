# AramaBildir *(Global adı: CallRelay)*

[![Platform](https://img.shields.io/badge/platform-iOS%2012%20(arm64)-0071e3.svg)](#çok-basit-kurulum-2-dakika)
[![License](https://img.shields.io/badge/license-MIT-22a853.svg)](LICENSE)
[![Release](https://img.shields.io/badge/release-v1.1.2-0a84ff.svg)](https://github.com/efecore/callrelay/releases/latest)
[![Sileo Repo](https://img.shields.io/badge/Sileo%20Repo-Kayna%C4%9F%C4%B1%20Ekle-1d9a4a.svg)](sileo://source/https://efecore.github.io/callrelay)

[English Documentation (CallRelay)](README.md) · [Web Rehberi (TR)](https://efecore.github.io/callrelay/?lang=tr) · [Web Guide (EN)](https://efecore.github.io/callrelay/?lang=en) · [Forum Tanıtım Metinleri](docs/FORUM_POSTS.md)

**Eski iPhone'un çaldığında, yeni telefonun anında bilsin.**

**AramaBildir**, jailbreak'li **iOS 12** cihazına gelen aramaları (kişi adı + telefon numarası) anında yeni telefonuna (**iPhone veya Android**) ileten açık kaynaklı ve ultra hafif bir tweaktir. 1 GB RAM'li eski telefonlar için **boşta sıfır RAM**, **varsayılan Sıfır NAND gizliliği**, çevrimdışı QR kodlu **Apple-HIG 3 Adımlı Kurulum Sihirbazı** ve güç tuşu bozuk cihazlar için tek dokunuşlu **Derin Uyku** ana ekran butonu içerir.

---

## Çok Basit Kurulum (2 Dakika — Terminal Yok!)

1. **Sadece ne lazım?**
   - Eski **iOS 12** iPhone (jailbreak'li, **Sileo** veya **Zebra** kurulu).
   - Yeni telefonun (iPhone veya Android) + App Store / Google Play'den ücretsiz **ntfy** uygulaması. *(Hesap açmana gerek yok.)*
2. **Sileo / Zebra Kaynağından Kur (Otomatik Güncellemeli!):**
   - **Sileo** veya **Zebra** → **Kaynaklar → `+`** kısmına şunu ekle: `https://efecore.github.io/callrelay` *(veya [web rehberinde](https://efecore.github.io/callrelay/?lang=tr) **Sileo'ya Ekle**'ye bas)*.
   - **CallRelay** paketini kur → **Restart SpringBoard**. *(Yeni güncellemeler direkt Sileo'ya düşer!)*
   - *(Manuel alternatif: [GitHub Releases](https://github.com/efecore/callrelay/releases/latest) üzerinden `CallRelay_1.1.2_iphoneos-arm.deb` indir.)*
3. **Kurulum Sihirbazı'nı aç:**
   - Eski iPhone'da **Ayarlar → CallRelay** *(Türkçe başlık: **AramaBildir**)* → **Kurulum Sihirbazi (QR & Test)**.
   - **128-bit Rastgele Topic Olustur** → **Ileri**. Ekranda düz metin QR kod (`callrelay-...`) ve **Paylas / AirDrop** butonu çıkacak.
4. **Kopyala ve Test Et:**
   - QR kodu kamerayla okut *(Safari açmaz, doğrudan Kopyala çıkarır)* veya **Paylas / AirDrop** ile yeni telefonuna gönder.
   - Yeni telefonundaki **ntfy** uygulamasında **`+`** → topic adını yapıştır → **Subscribe**.
   - Eski iPhone'da **Test Bildirimi Gonder** butonuna bas — bildirim düştüyse bitti!

> **Güç tuşun bozuk mu?** Ana ekrana 0 KB RAM harcayan 2 ikon eklenir: **Lock Screen** (kilit simgesi — hiçbir ayarı değiştirmeden ekranı anında kilitler) ve **Deep Sleep** (hilal simgesi — Uçak Modu + Düşük Güç Modu açar, Wi-Fi/BT/AramaBildir/Erişim Noktasını kapatır, ekranı kilitler ve kapanır). Tekrar dokununca Normal Mod'a döner.
>
> **Kişisel Erişim Noktası kopuyor mu?** **Ayarlar → AramaBildir → Kisisel Erisim Noktasi** panelinden **Erisim Noktasini Acik Tut** anahtarını açabilirsin (varsayılan kapalıdır). Doğrulanmış `misctl` mantığıyla (`mis != 0` iken 45 sn'de bir `walltime` + `disc = 1`) iOS 12'nin 90 saniyelik kapanma sayacını sıfırlar; elle kapattığında zorla açmaz ve Derin Uyku'da otomatik durur.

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

Çıktı: `dist/CallRelay_1.1.2_iphoneos-arm.deb`, `.sha256` ve `docs/` altında güncel Sileo/Zebra repo dosyaları (`-Oz -Wall -Werror`, sabit iOS 12.4 SDK, GNU tar `0:0`, `ar -rcS`).

## Sorun Giderme

- **`Pasif (Respring gerekli)`:** `sbreload` çalıştır. AMFI/CoreTrust ad-hoc `codesign` imzasını reddederse cihazda 3 binary için `ldid -S` yapıp `sbreload` at.
- **Wi-Fi kapalıyken hücresel aramada bildirim gelmiyor:** **Ayarlar → Hücresel → Hücresel Veri Seçenekleri → LTE'yi Etkinleştir → Ses ve Veri** (VoLTE) açık olmalı.

## Hata Bildirimi ve İletişim

- **Hata / Özellik İsteği / Destek:** [GitHub Issues](https://github.com/efecore/callrelay/issues/new) üzerinden iOS sürümünüz, jailbreak adınız ve **Ayarlar → AramaBildir → Detayli Loglari Gor** ekranından kopyaladığınız loglarla birlikte konu açabilirsiniz *(loglarda telefon numarası veya gizli topic yer almaz)*.
- **E-posta:** [efe@efedemir.tr](mailto:efe@efedemir.tr)
- **Güvenlik Açıkları:** Lütfen açık issue açmadan önce [SECURITY.md](SECURITY.md) dosyasını takip edin (GitHub Security Advisories veya `efe@efedemir.tr`).

## Lisans

MIT — bkz. [LICENSE](LICENSE).

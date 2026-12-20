# Forum Launch Posts (Ready to Copy-Paste)

---

## 1. Reddit (`r/jailbreak` & `r/LegacyJailbreak`) — English

**Title:**
`[Release] CallRelay — Ultra-light iOS 12 tweak that forwards incoming calls to ntfy (0 KB idle RAM, Zero-NAND, QR Setup Wizard, Deep Sleep app)`

**Body:**
```markdown
Hey everyone!

I had an old jailbroken **iPhone 6 (iOS 12, 1 GB RAM)** with a **broken power button** sitting on a secondary SIM, and I wanted incoming caller names & numbers forwarded instantly to my main phone anywhere (not just same-Wi-Fi Apple Continuity) — without running heavy Activator/Flipswitch scripts or draining the battery.

So I built and open-sourced **CallRelay** (MIT license):

### Highlights
- **Real-time call relay (`SpringBoard` native):** Hooks `TUCallCenter` directly so alerts work even with Do Not Disturb, blocked calls, or quick one-ring hangups. Waits `0.20s` for Contacts to resolve the caller's name.
- **0 KB idle network RAM:** No persistent `NSURLSession`, no URL cache, no cookies. Each alert opens a minimal ephemeral session and immediately calls `finishTasksAndInvalidate`.
- **Zero-NAND privacy by default:** Logging & caller history are OFF by default. Dedup keys auto-purge from RAM 30 seconds after the last call.
- **Apple-HIG 3-Step Setup Wizard (no terminal needed!):**
  1. Generate a 128-bit random HTTPS `ntfy` topic (`chmod 0600`) + optional Bearer token.
  2. Scan an **offline, locally rendered QR code** (`CoreImage`) on your main phone (iPhone or Android).
  3. Send a live test notification with HTTP latency & haptic confirmation.
- **One-Tap Deep Sleep Home Screen Icon (`/Applications/CallRelaySleep.app`):** Perfect for broken power buttons — toggles Airplane Mode + Low Power Mode, kills Wi-Fi/BT/CallRelay, locks the screen (`_simulateLockButtonPress` → `SBSLockDevice`), and immediately calls `exit(0)`.
- **Security:** Fail-closed (no hardcoded public topic), HTTPS-only (uses iOS 12's built-in `ISRG Root X1` trust store — zero TLS bypass).
- **Bilingual:** Auto-switches EN/TR (`CallRelay` / `AramaBildir`).

### Why is it safe? (No trust required)
1. **No developer server / zero telemetry:** Nothing is ever sent to me — alerts go straight from your device to your own 128-bit random `ntfy` URL (or your self-hosted server).
2. **Tiny, auditable MIT codebase:** Just 3 small `.m` files in `src/`. Build the `.deb` yourself on macOS with `./scripts/build.sh` or verify the attached SHA256.
3. **Full HTTPS/TLS verification:** Plain `http://` is rejected and SSL checks are never bypassed. Supports optional `Bearer` token auth.
4. **Zero-NAND & 30s RAM wipe:** Logging is OFF by default, caller PII is never written to flash, dedup keys vanish from RAM after 30s, and config files are `chmod 0600`.
5. **Crash-safe & jailbreak-safe:** All hooks are `@try/@catch` guarded (no Safe Mode loops), 0 KB idle session RAM, and Deep Sleep locks the screen without rebooting.

### Links
- **Sileo / Zebra Repo (auto-updates!):** `https://efecore.github.io/callrelay`
- **Beginner Web Guide (1-tap Add to Sileo):** https://efecore.github.io/callrelay/?lang=en
- **Download `.deb` + SHA256:** https://github.com/efecore/callrelay/releases/latest
- **Source Code (MIT):** https://github.com/efecore/callrelay
- **Bug Reports / Contact:** https://github.com/efecore/callrelay/issues/new · `efe@efedemir.tr`

All three `arm64` binaries compile cleanly with `-Oz -Wall -Werror` using `scripts/build.sh` on macOS. Feedback, PRs, and iOS 12 device test reports are very welcome!
```

---

## 2. Technopat Sosyal / DonanımHaber / ShiftDelete — Türkçe

**Başlık:**
`[Açık Kaynak] AramaBildir (CallRelay) — Eski iPhone'a gelen aramaları anında yeni telefonunuza bildirin (Sıfır RAM/NAND + QR Kurulum + Tek Tuş Derin Uyku)`

**İçerik:**
```markdown
Selamlar,

Kenarda duran **güç tuşu bozuk, iOS 12 (1 GB RAM) jailbreak'li eski iPhone 6** cihazımdaki hatta gelen aramaları (evde/dışarıda fark etmeksizin) yeni telefonuma **anında** bildirecek hafif bir çözüm arıyordum. Activator/Flipswitch gibi ağır araçlar yerine sıfırdan yazıp **AramaBildir** (global adı: **CallRelay**) olarak açık kaynak (MIT) yayınladım.

### Neler yapıyor?
- **Anlık arama bildirimi:** Arayan kişinin **adını ve numarasını** yeni telefonunuza (iPhone veya Android — ücretsiz **ntfy** uygulamasıyla) anında gönderir. Rahatsız Etme açıkken veya tek çalışta kapandığında bile çalışır.
- **Boşta sıfır RAM & Sıfır NAND:** Arka planda sürekli açık bekleyen bağlantı yoktur. İstek biter bitmez oturum bellekten silinir. Loglama varsayılan kapalıdır; arayan verisi diske yazılmaz.
- **Terminalsiz 3 adımlı Kurulum Sihirbazı:**
  1. Tek dokunuşla **128-bit gizli HTTPS topic** üretir (`chmod 0600`).
  2. Ekranda **çevrimdışı QR kod** çıkar — yeni telefonunuzla okutup abone olursunuz.
  3. **Test Bildirimi Gönder** ile anlık gecikmeyi (`HTTP 200 (ms)`) görürsünüz.
- **Güç tuşu bozuk cihazlar için tek tuş "Deep Sleep" (Derin Uyku) ikonu:** Ana ekrandaki hilal ikonuna basınca Uçak Modu + Düşük Güç Modu açılır, Wi-Fi/BT kapanır, ekran kilitlenir ve uygulama `exit(0)` ile kapanır (0 KB RAM). Tekrar basınca her şey geri açılır.
- **Gizlilik:** Sabit herkese açık kanal yok, TLS kapatma yok (iOS 12 `ISRG Root X1`'e yerleşik güveniyor), isteğe bağlı Bearer token desteği var.

### Neden güvenli? (Kimseye güvenmeniz gerekmiyor)
1. **Geliştirici sunucusu yok, sıfır telemetri:** Bana veya üçüncü bir sunucuya hiçbir veri gitmez; bildirim doğrudan sizin 128-bit rastgele `ntfy` kanalınıza (veya kendi sunucunuza) gider.
2. **%100 açık kaynak (MIT) + SHA256:** Tüm proje `src/` altındaki sadece 3 küçük dosyadan ibaret. İsterseniz `./scripts/build.sh` ile kendiniz derleyebilir ya da `.sha256` özetini doğrulayabilirsiniz.
3. **Tam HTTPS/TLS doğrulaması:** Düz `http://` engellenir, SSL kontrolü asla kapatılmaz. İsteğe bağlı `Bearer` token desteği vardır.
4. **Sıfır NAND & 30 sn RAM temizliği:** Loglama varsayılan kapalıdır; arayan adı/numarası diske yazılmaz ve 30 sn sonra RAM'den silinir. Dosya izinleri `chmod 0600`.
5. **Çökme korumalı & jailbreak dostu:** Tüm hook'lar `@try/@catch` içinde (Safe Mode riski yok), boşta 0 KB ağ RAM'i, Derin Uyku jailbreak'i bozmadan ekranı kilitler.

### 2 Dakikada Kurulum (Sıfır Teknik Bilgi)
1. Eski iPhone'da **Sileo → Kaynaklar → `+`** içine `https://efecore.github.io/callrelay` ekleyin → **CallRelay** kurun → **Restart SpringBoard**. *(Tüm güncellemeler otomatik Sileo'ya düşer!)*
2. **Ayarlar → AramaBildir → Kurulum Sihirbazi**'ndan gizli topic üretin → QR kodu okutun (Safari açmaz, doğrudan kopyalatır) veya **Paylaş / AirDrop** ile yeni telefonunuza gönderin.
3. Yeni telefonunuzda **ntfy → `+`** → topic adını yapıştırın → **Test Bildirimi Gönder**'e basın!

### Bağlantılar
- **Sileo / Zebra Kaynağı (Otomatik Güncelleme):** `https://efecore.github.io/callrelay`
- **Görsel Kurulum Rehberi (Tek Tuş Sileo'ya Ekle):** https://efecore.github.io/callrelay/?lang=tr
- **`.deb` İndir (v1.0.2 + SHA256):** https://github.com/efecore/callrelay/releases/latest
- **Açık Kaynak Kod (GitHub / MIT):** https://github.com/efecore/callrelay
- **Hata Bildirimi / İletişim:** https://github.com/efecore/callrelay/issues/new · `efe@efedemir.tr`

Geliştirmek veya incelemek isteyenler için her şey GitHub'da açık. Yorumlarınızı ve farklı iOS 12 cihaz testlerinizi beklerim!
```

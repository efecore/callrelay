#!/bin/bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
BUILD="$ROOT/build"
DIST="$ROOT/dist"
PKG="$BUILD/pkg"
DEB="$BUILD/deb"
APP="$PKG/Applications/CallRelaySleep.app"
LOCK_APP="$PKG/Applications/CallRelayLock.app"
VERSION="${VERSION:-1.1.2}"
DEB_NAME="CallRelay_${VERSION}_iphoneos-arm.deb"

SDK_URL="https://github.com/theos/sdks/releases/download/master-146e41f/iPhoneOS12.4.sdk.tar.xz"
if [ -n "${SDK_PATH:-}" ] && [ -d "$SDK_PATH" ]; then
  SDK="$SDK_PATH"
elif [ -d "$BUILD/iPhoneOS12.4.sdk" ]; then
  SDK="$BUILD/iPhoneOS12.4.sdk"
elif [ -d "/tmp/arama-tweak/iPhoneOS12.4.sdk" ]; then
  SDK="/tmp/arama-tweak/iPhoneOS12.4.sdk"
else
  mkdir -p "$BUILD"
  echo "[*] Downloading pinned iPhoneOS12.4.sdk..."
  curl -L --fail -o "$BUILD/iPhoneOS12.4.sdk.tar.xz" "$SDK_URL"
  tar -xf "$BUILD/iPhoneOS12.4.sdk.tar.xz" -C "$BUILD"
  SDK="$BUILD/iPhoneOS12.4.sdk"
fi

rm -rf "$PKG" "$DEB"
mkdir -p "$PKG/Library/MobileSubstrate/DynamicLibraries"
mkdir -p "$PKG/Library/PreferenceBundles/CallRelayPrefs.bundle"
mkdir -p "$PKG/Library/PreferenceLoader/Preferences"
mkdir -p "$APP"
mkdir -p "$LOCK_APP"
mkdir -p "$DEB/DEBIAN"
mkdir -p "$DIST"

echo "[*] Compiling CallRelay v${VERSION} binaries (-Oz -Wall -Werror)..."
clang -target arm64-apple-ios12.0 -isysroot "$SDK" \
  -dynamiclib -fobjc-arc -Oz -Wall -Werror -framework Foundation \
  -install_name /Library/MobileSubstrate/DynamicLibraries/CallRelay.dylib \
  -o "$PKG/Library/MobileSubstrate/DynamicLibraries/CallRelay.dylib" \
  "$ROOT/src/CallRelayTweak.m"

clang -target arm64-apple-ios12.0 -isysroot "$SDK" \
  -bundle -fobjc-arc -Oz -Wall -Werror \
  -F"$SDK/System/Library/PrivateFrameworks" \
  -framework Foundation -framework UIKit -framework CoreGraphics -framework CoreImage -framework QuartzCore -framework Preferences \
  -o "$PKG/Library/PreferenceBundles/CallRelayPrefs.bundle/CallRelayPrefs" \
  "$ROOT/src/CallRelayPrefs.m"

clang -target arm64-apple-ios12.0 -isysroot "$SDK" \
  -fobjc-arc -Oz -Wall -Werror \
  -framework Foundation -framework UIKit -framework CoreGraphics \
  -o "$APP/CallRelaySleep" \
  "$ROOT/src/CallRelaySleep.m"

clang -target arm64-apple-ios12.0 -isysroot "$SDK" \
  -fobjc-arc -Oz -Wall -Werror \
  -framework Foundation -framework UIKit \
  -o "$LOCK_APP/CallRelayLock" \
  "$ROOT/src/CallRelayLock.m"

codesign -f -s - "$PKG/Library/MobileSubstrate/DynamicLibraries/CallRelay.dylib"
codesign -f -s - "$PKG/Library/PreferenceBundles/CallRelayPrefs.bundle/CallRelayPrefs"
codesign -f -s - "$APP/CallRelaySleep"
codesign -f -s - "$LOCK_APP/CallRelayLock"

# Generate 120x120 PNG icon (midnight blue + crisp crescent moon)
python3 - "$APP/Icon@2x.png" << 'PYEOF'
import math, struct, sys, zlib

W = H = 120
bg = (20, 30, 48)
fg = (232, 238, 247)
cx, cy, r_out = 60.0, 60.0, 34.0
ix, iy, r_in = 72.0, 50.0, 27.0

rows = []
for y in range(H):
    row = bytearray([0])
    for x in range(W):
        cov = 0.0
        for sy in (0.25, 0.75):
            for sx in (0.25, 0.75):
                px = x + sx
                py = y + sy
                if math.hypot(px - cx, py - cy) <= r_out and math.hypot(px - ix, py - iy) >= r_in:
                    cov += 0.25
        r = int(round(bg[0] * (1.0 - cov) + fg[0] * cov))
        g = int(round(bg[1] * (1.0 - cov) + fg[1] * cov))
        b = int(round(bg[2] * (1.0 - cov) + fg[2] * cov))
        row.extend((r, g, b, 255))
    rows.append(bytes(row))

def chunk(tag, data):
    return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)

ihdr = struct.pack(">IIBBBBB", W, H, 8, 6, 0, 0, 0)
idat = zlib.compress(b"".join(rows), 9)
png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", idat) + chunk(b"IEND", b"")
with open(sys.argv[1], "wb") as f:
    f.write(png)
PYEOF

# Generate 120x120 PNG padlock icon for CallRelayLock.app
python3 - "$LOCK_APP/Icon@2x.png" << 'PYEOF'
import math, struct, sys, zlib

W = H = 120
bg = (28, 28, 30)
fg = (235, 238, 245)

def in_rounded_rect(px, py, x0, y0, x1, y1, r):
    cx = min(max(px, x0 + r), x1 - r)
    cy = min(max(py, y0 + r), y1 - r)
    return math.hypot(px - cx, py - cy) <= r

def in_lock(px, py):
    # Lock body
    if in_rounded_rect(px, py, 33, 52, 87, 94, 8):
        # Keyhole cutout
        if math.hypot(px - 60, py - 69) <= 5.5 or (57.2 <= px <= 62.8 and 69 <= py <= 82):
            return False
        return True
    # Shackle arc + legs
    d = math.hypot(px - 60, py - 46)
    if py <= 46 and 12.5 <= d <= 20.5:
        return True
    if 46 <= py <= 56 and (39.5 <= px <= 47.5 or 72.5 <= px <= 80.5):
        return True
    return False

rows = []
for y in range(H):
    row = bytearray([0])
    for x in range(W):
        cov = 0.0
        for sy in (0.25, 0.75):
            for sx in (0.25, 0.75):
                if in_lock(x + sx, y + sy):
                    cov += 0.25
        r = int(round(bg[0] * (1.0 - cov) + fg[0] * cov))
        g = int(round(bg[1] * (1.0 - cov) + fg[1] * cov))
        b = int(round(bg[2] * (1.0 - cov) + fg[2] * cov))
        row.extend((r, g, b, 255))
    rows.append(bytes(row))

def chunk(tag, data):
    return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)

ihdr = struct.pack(">IIBBBBB", W, H, 8, 6, 0, 0, 0)
idat = zlib.compress(b"".join(rows), 9)
png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", idat) + chunk(b"IEND", b"")
with open(sys.argv[1], "wb") as f:
    f.write(png)
PYEOF

cat << 'EOF' > "$PKG/Library/MobileSubstrate/DynamicLibraries/CallRelay.plist"
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Filter</key>
  <dict>
    <key>Bundles</key>
    <array>
      <string>com.apple.springboard</string>
    </array>
  </dict>
</dict>
</plist>
EOF

cat << EOF > "$PKG/Library/PreferenceBundles/CallRelayPrefs.bundle/Info.plist"
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key>
  <string>en</string>
  <key>CFBundleExecutable</key>
  <string>CallRelayPrefs</string>
  <key>CFBundleIdentifier</key>
  <string>com.callrelay.prefs</string>
  <key>CFBundleInfoDictionaryVersion</key>
  <string>6.0</string>
  <key>CFBundlePackageType</key>
  <string>BNDL</string>
  <key>CFBundleShortVersionString</key>
  <string>${VERSION}</string>
  <key>CFBundleVersion</key>
  <string>${VERSION}</string>
  <key>NSPrincipalClass</key>
  <string>CallRelayPrefsController</string>
</dict>
</plist>
EOF

cat << 'EOF' > "$PKG/Library/PreferenceLoader/Preferences/CallRelay.plist"
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>entry</key>
  <dict>
    <key>bundle</key>
    <string>CallRelayPrefs</string>
    <key>cell</key>
    <string>PSLinkCell</string>
    <key>detail</key>
    <string>CallRelayPrefsController</string>
    <key>isController</key>
    <true/>
    <key>label</key>
    <string>CallRelay</string>
  </dict>
</dict>
</plist>
EOF

cat << EOF > "$APP/Info.plist"
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key>
  <string>en</string>
  <key>CFBundleDisplayName</key>
  <string>Deep Sleep</string>
  <key>CFBundleExecutable</key>
  <string>CallRelaySleep</string>
  <key>CFBundleIconFiles</key>
  <array>
    <string>Icon@2x.png</string>
  </array>
  <key>CFBundleIdentifier</key>
  <string>com.callrelay.sleep</string>
  <key>CFBundleInfoDictionaryVersion</key>
  <string>6.0</string>
  <key>CFBundleName</key>
  <string>Deep Sleep</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>CFBundleShortVersionString</key>
  <string>${VERSION}</string>
  <key>CFBundleVersion</key>
  <string>${VERSION}</string>
  <key>LSRequiresIPhoneOS</key>
  <true/>
  <key>MinimumOSVersion</key>
  <string>12.0</string>
  <key>UIApplicationExitsOnSuspend</key>
  <true/>
  <key>UIDeviceFamily</key>
  <array>
    <integer>1</integer>
    <integer>2</integer>
  </array>
</dict>
</plist>
EOF

cat << EOF > "$LOCK_APP/Info.plist"
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key>
  <string>en</string>
  <key>CFBundleDisplayName</key>
  <string>Lock Screen</string>
  <key>CFBundleExecutable</key>
  <string>CallRelayLock</string>
  <key>CFBundleIconFiles</key>
  <array>
    <string>Icon@2x.png</string>
  </array>
  <key>CFBundleIdentifier</key>
  <string>com.callrelay.lock</string>
  <key>CFBundleInfoDictionaryVersion</key>
  <string>6.0</string>
  <key>CFBundleName</key>
  <string>Lock Screen</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>CFBundleShortVersionString</key>
  <string>${VERSION}</string>
  <key>CFBundleVersion</key>
  <string>${VERSION}</string>
  <key>LSRequiresIPhoneOS</key>
  <true/>
  <key>MinimumOSVersion</key>
  <string>12.0</string>
  <key>UIApplicationExitsOnSuspend</key>
  <true/>
  <key>UIDeviceFamily</key>
  <array>
    <integer>1</integer>
    <integer>2</integer>
  </array>
</dict>
</plist>
EOF

cat << 'EOF' > "$DEB/DEBIAN/postinst"
#!/bin/sh
if [ -x /usr/bin/uicache ]; then
  if ! /usr/bin/uicache -p /Applications/CallRelaySleep.app 2>/dev/null; then
    /usr/bin/uicache 2>/dev/null || true
  else
    /usr/bin/uicache -p /Applications/CallRelayLock.app 2>/dev/null || /usr/bin/uicache 2>/dev/null || true
  fi
fi
exit 0
EOF

cat << 'EOF' > "$DEB/DEBIAN/postrm"
#!/bin/sh
if [ "$1" = "remove" ] || [ "$1" = "purge" ]; then
  if [ -x /usr/bin/uicache ]; then
    if ! /usr/bin/uicache -u /Applications/CallRelaySleep.app 2>/dev/null; then
      /usr/bin/uicache 2>/dev/null || true
    else
      /usr/bin/uicache -u /Applications/CallRelayLock.app 2>/dev/null || /usr/bin/uicache 2>/dev/null || true
    fi
  fi
fi
exit 0
EOF

cat << EOF > "$DEB/DEBIAN/control"
Package: com.callrelay.tweak
Name: CallRelay
Version: ${VERSION}
Architecture: iphoneos-arm
Depends: mobilesubstrate | com.ex.substitute | org.coolstar.libhooker, preferenceloader
Description: Ultra-light iOS 12 incoming call relay to ntfy (CallRelay / AramaBildir) with Apple-HIG setup wizard, Zero-RAM/Zero-NAND design, and Deep Sleep toggle
Maintainer: CallRelay Contributors
Author: CallRelay Contributors
Section: Tweaks
EOF

find "$PKG" -type d -exec chmod 755 {} +
chmod 755 "$PKG/Library/MobileSubstrate/DynamicLibraries/CallRelay.dylib"
chmod 755 "$PKG/Library/PreferenceBundles/CallRelayPrefs.bundle/CallRelayPrefs"
chmod 755 "$APP/CallRelaySleep"
chmod 755 "$LOCK_APP/CallRelayLock"
chmod 644 "$PKG/Library/MobileSubstrate/DynamicLibraries/CallRelay.plist"
chmod 644 "$PKG/Library/PreferenceBundles/CallRelayPrefs.bundle/Info.plist"
chmod 644 "$PKG/Library/PreferenceLoader/Preferences/CallRelay.plist"
chmod 644 "$APP/Info.plist" "$APP/Icon@2x.png"
chmod 644 "$LOCK_APP/Info.plist" "$LOCK_APP/Icon@2x.png"
chmod 644 "$DEB/DEBIAN/control"
chmod 755 "$DEB/DEBIAN/postinst" "$DEB/DEBIAN/postrm"

cd "$DEB/DEBIAN" && tar --format gnutar --no-xattrs --no-mac-metadata --uid 0 --gid 0 --uname root --gname wheel -czf "$BUILD/control.tar.gz" ./control ./postinst ./postrm
cd "$PKG" && tar --format gnutar --no-xattrs --no-mac-metadata --uid 0 --gid 0 --uname root --gname wheel -czf "$BUILD/data.tar.gz" ./Library ./Applications
cd "$BUILD" && printf '2.0\n' > debian-binary
rm -f "$DIST/$DEB_NAME" "$DIST/$DEB_NAME.sha256"
ar -rcS "$DIST/$DEB_NAME" debian-binary control.tar.gz data.tar.gz
(cd "$DIST" && shasum -a 256 "$DEB_NAME" > "$DEB_NAME.sha256")

echo "[+] Built: $DIST/$DEB_NAME"
ls -lh "$DIST/$DEB_NAME" "$DIST/$DEB_NAME.sha256"
cat "$DIST/$DEB_NAME.sha256"

echo "[*] Generating Sileo / Zebra APT repository metadata in docs/..."
DOCS="$ROOT/docs"
mkdir -p "$DOCS/debs"
rm -f "$DOCS"/debs/*.deb
cp "$DIST/$DEB_NAME" "$DOCS/debs/$DEB_NAME"
cp "$APP/Icon@2x.png" "$DOCS/CydiaIcon.png"

python3 - "$DOCS" "$DEB/DEBIAN/control" "$DEB_NAME" << 'PYEOF'
import bz2, gzip, hashlib, os, sys

docs, control_path, deb_name = sys.argv[1], sys.argv[2], sys.argv[3]
deb_path = os.path.join(docs, "debs", deb_name)
with open(deb_path, "rb") as f:
    deb_bytes = f.read()

deb_size = len(deb_bytes)
deb_md5 = hashlib.md5(deb_bytes).hexdigest()
deb_sha256 = hashlib.sha256(deb_bytes).hexdigest()

with open(control_path, "r", encoding="utf-8") as f:
    control = f.read().strip()

packages = (
    f"{control}\n"
    f"Filename: debs/{deb_name}\n"
    f"Size: {deb_size}\n"
    f"MD5sum: {deb_md5}\n"
    f"SHA256: {deb_sha256}\n"
    f"Depiction: https://efecore.github.io/callrelay/\n"
    f"Icon: https://efecore.github.io/callrelay/CydiaIcon.png\n"
    f"\n"
).encode("utf-8")

pkg_plain = os.path.join(docs, "Packages")
pkg_gz = os.path.join(docs, "Packages.gz")
pkg_bz2 = os.path.join(docs, "Packages.bz2")

with open(pkg_plain, "wb") as f:
    f.write(packages)
with gzip.open(pkg_gz, "wb", compresslevel=9) as f:
    f.write(packages)
with bz2.open(pkg_bz2, "wb", compresslevel=9) as f:
    f.write(packages)

md5_lines = []
sha256_lines = []
for name in ("Packages", "Packages.gz", "Packages.bz2"):
    with open(os.path.join(docs, name), "rb") as f:
        data = f.read()
    md5_lines.append(f" {hashlib.md5(data).hexdigest()} {len(data)} {name}")
    sha256_lines.append(f" {hashlib.sha256(data).hexdigest()} {len(data)} {name}")

release = (
    "Origin: CallRelay\n"
    "Label: CallRelay\n"
    "Suite: stable\n"
    "Version: 1.0\n"
    "Codename: ios\n"
    "Architectures: iphoneos-arm\n"
    "Components: main\n"
    "Description: CallRelay / AramaBildir official Sileo & Zebra repository\n"
    "MD5Sum:\n" + "\n".join(md5_lines) + "\n"
    "SHA256:\n" + "\n".join(sha256_lines) + "\n"
)

with open(os.path.join(docs, "Release"), "w", encoding="utf-8") as f:
    f.write(release)

print("[+] APT repo metadata updated:", docs)
PYEOF

#!/bin/bash
# ============================================================
# Linux 上交叉编译 iOS App（arm64），不需要 Mac
#   依赖：clang、lld、ldid、iPhoneOS SDK
# ============================================================
set -e

SRC="${SRC:-$(pwd)}"
OUT="${OUT:-$SRC/build}"
SDK="${SDK:-}"

echo "== 1. 准备 SDK =="
if [ -z "$SDK" ]; then
    if [ ! -d "$OUT/sdks" ]; then
        mkdir -p "$OUT"
        curl -fsSL -o "$OUT/sdks.tgz" \
          https://github.com/theos/sdks/archive/refs/heads/master.tar.gz
        tar -xzf "$OUT/sdks.tgz" -C "$OUT"
        mv "$OUT/sdks-master" "$OUT/sdks"
    fi
    SDK=$(ls -d "$OUT"/sdks/*.sdk 2>/dev/null | sort -V | tail -1)
fi
echo "   SDK = $SDK"
[ -d "$SDK" ] || { echo "SDK 不存在"; exit 1; }

echo "== 2. 准备 ldid =="
if ! command -v ldid >/dev/null 2>&1; then
    mkdir -p "$OUT/bin"
    curl -fsSL -o "$OUT/bin/ldid" \
      https://github.com/ProcursusTeam/ldid/releases/download/v2.1.5-procursus7/ldid_linux_x86_64
    chmod +x "$OUT/bin/ldid"
    export PATH="$OUT/bin:$PATH"
fi
ldid -h >/dev/null 2>&1 || true
echo "   ldid = $(command -v ldid)"

echo "== 3. 编译 =="
cd "$SRC"
mkdir -p "$OUT/obj"
ARCH=arm64
TARGET="$ARCH-apple-ios14.0"

OBJS=""
for f in main.m AppDelegate.m ViewController.m SandboxEscape.m; do
    echo "   cc $f"
    clang -c -target "$TARGET" -isysroot "$SDK" \
        -fobjc-arc -fmodules -fblocks \
        -O2 -Wall -Wno-unused-variable \
        -I"$SRC" \
        -o "$OUT/obj/${f%.m}.o" "$f"
    OBJS="$OBJS $OUT/obj/${f%.m}.o"
done

echo "== 4. 链接 =="
clang -target "$TARGET" -isysroot "$SDK" \
    -fuse-ld=lld \
    -Wl,-platform_version -Wl,ios,14.0,14.0 \
    -Wl,-arch -Wl,"$ARCH" \
    -Wl,-dead_strip \
    -framework UIKit -framework Foundation -framework CoreGraphics \
    -framework Security -framework CoreFoundation \
    -o "$OUT/DeltaForceImporter" $OBJS

echo "   生成: $(file "$OUT/DeltaForceImporter" 2>/dev/null || ls -l "$OUT/DeltaForceImporter")"

echo "== 5. 组装 .app =="
APP="$OUT/Payload/DeltaForceImporter.app"
rm -rf "$OUT/Payload"
mkdir -p "$APP"
cp "$OUT/DeltaForceImporter" "$APP/DeltaForceImporter"
cp "$SRC/Info.plist" "$APP/Info.plist"
chmod +x "$APP/DeltaForceImporter"

echo "== 6. 注入 entitlements =="
if [ -f "$SRC/DeltaForceImporter.entitlements" ]; then
    ldid -S"$SRC/DeltaForceImporter.entitlements" "$APP/DeltaForceImporter" && \
      echo "   ✓ 已签名" || echo "   ⚠ ldid 失败（侧载时会重签）"
    ldid -e "$APP/DeltaForceImporter" | head -20 || true
fi

echo "== 7. 打包 ipa =="
cd "$OUT"
rm -f DeltaForceImporter.ipa
zip -qr DeltaForceImporter.ipa Payload
ls -lh DeltaForceImporter.ipa
echo "完成: $OUT/DeltaForceImporter.ipa"

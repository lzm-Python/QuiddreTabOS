#!/usr/bin/env bash
# ============================================================
#  Quiddre Tab OS - Linux / CI 构建脚本
#  需要: JDK 17, Android SDK (build-tools 34.0.0, platforms;android-34)
# ============================================================
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SDK="${ANDROID_SDK_ROOT:-${ANDROID_HOME:-}}"
BT="$SDK/build-tools/34.0.0"
AJAR="$SDK/platforms/android-34/android.jar"
BUILD="$ROOT/build"
DIST="$ROOT/dist"
APK_NAME="QuiddreTabOS-1.0.apk"

echo "=== Quiddre Tab OS build (linux) ==="
echo "SDK: $SDK"

rm -rf "$BUILD"
mkdir -p "$BUILD/dex" "$BUILD/classes" "$DIST"

# 1. 同步 H5 资源（assets 目录不在仓库中，需先创建）
mkdir -p "$ROOT/android/assets"
cp "$ROOT/web/index.html" "$ROOT/android/assets/index.html"

# 2. 资源编译
cd "$ROOT/android"
"$BT/aapt2" compile --dir res -o "$BUILD/res.zip"
"$BT/aapt2" link -o "$BUILD/base.apk" \
    -I "$AJAR" \
    --manifest AndroidManifest.xml \
    -A assets \
    --min-sdk-version 11 --target-sdk-version 34 \
    --java "$BUILD/gen" \
    "$BUILD/res.zip"

# 3. Java 编译
find src -name "*.java" > "$BUILD/sources.txt"
javac -encoding UTF-8 -source 8 -target 8 -nowarn \
    -bootclasspath "$AJAR" -d "$BUILD/classes" @"$BUILD/sources.txt"

# 4. dex
find "$BUILD/classes" -name "*.class" > "$BUILD/classes.txt"
"$BT/d8" --lib "$AJAR" --min-api 11 --output "$BUILD/dex" @"$BUILD/classes.txt"

# 5. 把 classes.dex 打进 APK
python3 - "$BUILD/base.apk" "$BUILD/dex/classes.dex" <<'PY'
import sys, zipfile
apk, dex = sys.argv[1], sys.argv[2]
with zipfile.ZipFile(apk, "a", zipfile.ZIP_DEFLATED) as z:
    try:
        z.getinfo("classes.dex")
    except KeyError:
        z.write(dex, "classes.dex")
print("classes.dex added")
PY

# 6. 对齐
"$BT/zipalign" -f -p 4 "$BUILD/base.apk" "$BUILD/aligned.apk"

# 7. 签名
KS="$BUILD/debug.keystore"
keytool -genkeypair -v -keystore "$KS" -storepass android -alias androiddebugkey \
    -keypass android -keyalg RSA -keysize 2048 -validity 10000 \
    -dname "CN=Quiddre Debug,O=Quiddre,C=CN" > /dev/null 2>&1

"$BT/apksigner" sign --ks "$KS" --ks-pass pass:android --ks-key-alias androiddebugkey \
    --key-pass pass:android --out "$DIST/$APK_NAME" "$BUILD/aligned.apk"

"$BT/apksigner" verify --print-certs "$DIST/$APK_NAME" | head -3

echo "OK -> $DIST/$APK_NAME ($(du -h "$DIST/$APK_NAME" | cut -f1))"
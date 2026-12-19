#!/usr/bin/env bash
# 一键构建 kids_learn 的 Android Release APK。
# 前置：已安装 Flutter SDK（含 Android SDK + JDK 17），且 flutter 在 PATH 中。
# 用法：bash build_apk.sh
set -euo pipefail

cd "$(dirname "$0")"

echo "==> [1/6] 检查 Flutter 环境"
if ! command -v flutter >/dev/null 2>&1; then
  echo "ERROR: 未找到 flutter 命令，请先安装 Flutter SDK 并加入 PATH" >&2
  exit 1
fi
flutter --version
flutter doctor -v

echo "==> [2/6] 生成 Android 平台脚手架（若已存在则跳过）"
if [ ! -d android ]; then
  flutter create --org com.kidslearn --platforms=android .
else
  echo "android/ 已存在，跳过 create"
fi

MANIFEST="android/app/src/main/AndroidManifest.xml"
GRADLE="android/app/build.gradle"

echo "==> [3/6] 注入相机/相册权限"
if ! grep -q "android.permission.CAMERA" "$MANIFEST"; then
  sed -i 's#</manifest>#    <uses-permission android:name="android.permission.CAMERA"/>\n    <uses-permission android:name="android.permission.READ_MEDIA_IMAGES"/>\n    <uses-permission android:name="android.permission.READ_EXTERNAL_STORAGE" android:maxSdkVersion="32"/>\n</manifest>#' "$MANIFEST"
fi
grep "uses-permission" "$MANIFEST" || true

echo "==> [4/6] 调整 minSdkVersion 至 21（sqflite / fl_chart 需要）"
if [ -f "$GRADLE" ]; then
  sed -i -E 's/minSdkVersion [0-9]+/minSdkVersion 21/; s/minSdkVersion = [0-9]+/minSdkVersion = 21/' "$GRADLE"
  grep -n "minSdkVersion" "$GRADLE" || true
fi

echo "==> [5/6] 拉取依赖并做静态分析"
flutter pub get
flutter analyze || echo "WARN: analyze 有告警，继续构建以收集完整信息"

echo "==> [6/6] 构建 Release APK"
flutter build apk --release

APK="build/app/outputs/flutter-apk/app-release.apk"
if [ -f "$APK" ]; then
  echo "SUCCESS: APK 已生成 -> $(pwd)/$APK"
  ls -lh "$APK"
else
  echo "ERROR: 未找到构建产物 $APK" >&2
  exit 1
fi

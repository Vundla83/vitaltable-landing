#!/usr/bin/env bash
# Vercel "Install Command": puts Flutter in .flutter-sdk/ and fetches the
# console's packages. Vercel's build image (Amazon Linux 2023) has no Flutter.
set -euo pipefail

# Keep in step with the Flutter version the console is built and tested with.
FLUTTER_VERSION="3.41.2"
SDK_DIR="$PWD/.flutter-sdk"

# Flutter's own setup needs these tools; add any the build image lacks.
missing=""
for pair in unzip:unzip xz:xz which:which find:findutils tar:tar gzip:gzip curl:curl git:git; do
  tool="${pair%%:*}"; pkg="${pair##*:}"
  command -v "$tool" >/dev/null 2>&1 || missing="$missing $pkg"
done
if [ -n "$missing" ]; then
  echo "Installing:$missing"
  dnf install -y $missing >/dev/null
fi

if [ ! -x "$SDK_DIR/bin/flutter" ]; then
  git clone --depth 1 --branch "$FLUTTER_VERSION" https://github.com/flutter/flutter.git "$SDK_DIR"
fi
export PATH="$SDK_DIR/bin:$PATH"

git config --global --add safe.directory "$SDK_DIR"
flutter config --no-analytics >/dev/null
flutter config --enable-web >/dev/null
flutter --version
flutter precache --web --no-android --no-ios --no-linux --no-windows --no-macos --no-fuchsia

(cd admin_console && flutter pub get)

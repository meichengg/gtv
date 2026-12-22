#!/bin/bash
# Cài XcodeGen trên máy của GitHub (workflow CI, Release, IME Lab). Máy ARM: Homebrew. Máy Intel: Homebrew không còn gói đóng sẵn, `brew install`
# ở đó biên dịch cả chuỗi công cụ từ mã nguồn và hết giờ của lượt chạy — lấy đúng bản đã ghim ở đây.
set -euo pipefail
if [ "$(uname -m)" = arm64 ]; then
  brew install xcodegen >/dev/null
else
  version=2.49.1
  sha256=85a9fc411a8d0c1679093b9cd56f6cc4d6b360758eb8a0819cc730e10730f63b
  dir="$(mktemp -d)"
  curl -sSfL --retry 6 --retry-all-errors --retry-delay 15 \
    "https://github.com/yonaskolb/XcodeGen/releases/download/$version/xcodegen.zip" -o "$dir/xcodegen.zip"
  echo "$sha256  $dir/xcodegen.zip" | shasum -a 256 -c -
  ditto -x -k "$dir/xcodegen.zip" "$dir"
  sudo mkdir -p /usr/local/bin /usr/local/share
  sudo cp "$dir/xcodegen/bin/xcodegen" /usr/local/bin/
  sudo cp -R "$dir/xcodegen/share/xcodegen" /usr/local/share/
fi
xcodegen --version

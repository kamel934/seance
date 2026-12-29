#!/bin/bash
# Crée Velvo.xcodeproj avec XcodeGen, pris directement chez son auteur et vérifié : plus rapide et plus sûr que Homebrew sur les Mac de GitHub.
set -e
cd "$(dirname "$0")"
if ! command -v xcodegen > /dev/null; then
  d=$(mktemp -d)
  curl -sSfL --retry 4 -o "$d/x.zip" https://github.com/yonaskolb/XcodeGen/releases/download/2.49.1/xcodegen.zip
  echo "85a9fc411a8d0c1679093b9cd56f6cc4d6b360758eb8a0819cc730e10730f63b  $d/x.zip" | shasum -a 256 -c -
  unzip -q "$d/x.zip" -d "$d"
  export PATH="$d/xcodegen/bin:$PATH"
fi
xcodegen generate

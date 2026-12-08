#!/usr/bin/env bash
# Downloads the design's fonts (SIL Open Font License) into assets/fonts, like tool/flutter-check.ps1
# does on Windows. Used by CI; safe to run again (existing files are kept).
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p assets/fonts

fetch() { # family weight file
  local target="assets/fonts/$3"
  [ -f "$target" ] && return
  # Without a browser user agent, the Google Fonts CSS API answers with plain .ttf links.
  local url
  url=$(curl -fsS -A 'curl/8' "https://fonts.googleapis.com/css2?family=${1// /+}:wght@$2" | grep -o 'https://[^)]*\.ttf' | head -1)
  [ -n "$url" ] || { echo "no .ttf link for $1 $2" >&2; exit 1; }
  curl -fsSL -o "$target" "$url"
  echo "downloaded $3"
}

fetch 'Noto Kufi Arabic' 500 NotoKufiArabic-Medium.ttf
fetch 'Noto Kufi Arabic' 600 NotoKufiArabic-SemiBold.ttf
fetch 'Noto Kufi Arabic' 700 NotoKufiArabic-Bold.ttf
fetch 'Noto Kufi Arabic' 800 NotoKufiArabic-ExtraBold.ttf
fetch 'Tajawal' 400 Tajawal-Regular.ttf
fetch 'Tajawal' 500 Tajawal-Medium.ttf
fetch 'Tajawal' 700 Tajawal-Bold.ttf
fetch 'Tajawal' 800 Tajawal-ExtraBold.ttf

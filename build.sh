#!/usr/bin/env bash
# Render build: Python kutubxonalari + static FFmpeg (+ ffprobe).
#
# Nega bunchalik "urintirilgan": avval bitta manzil ishlatilardi va u ba'zi
# kuni arxiv o'rniga kichik HTML xato sahifasi (7 KB) qaytaradi — tar/xz
# yiqilib, butun build "Build failed" bo'lardi. Endi har bir manba:
#   1) 20 MB dan katta bo'lishi,
#   2) haqiqiy arxiv (yoki binar) ekani,
#   3) ffmpeg -version ishlashi
# tekshiriladi. Bittasi ishlamasa keyingisiga o'tadi.
set -o errexit

pip install -r requirements.txt

FFMPEG_ARCHIVE="ffmpeg.tar.xz"
FFMPEG_URLS=(
  "https://github.com/BtbN/FFmpeg-Builds/releases/download/latest/ffmpeg-master-latest-linux64-gpl.tar.xz"
  "https://johnvansickle.com/ffmpeg/releases/ffmpeg-release-amd64-static.tar.xz"
)
# Oxirgi chora: tayyor statik binar (arxiv emas) — ikki alohida fayl.
FFMPEG_BIN_URL="https://github.com/eugeneware/ffmpeg-static/releases/download/b6.0/ffmpeg-linux-x64"
FFPROBE_BIN_URL="https://github.com/eugeneware/ffmpeg-static/releases/download/b6.0/ffprobe-linux-x64"
MIN_ARCHIVE_BYTES=20000000   # 20 MB — undan kichigi xato sahifasi

download() {  # download <url> <fayl>
  curl -fsSL --retry 3 --retry-delay 2 --retry-all-errors --max-time 600 \
    -A "Mozilla/5.0 (compatible; RenderBuild/1.0)" \
    -o "$2" "$1"
}

file_size() {  # file_size <fayl>
  wc -c < "$1" 2>/dev/null | tr -d ' '
}

check_ffmpeg() {
  [ -x ffmpeg_bin/ffmpeg ] || return 1
  ./ffmpeg_bin/ffmpeg -version >/dev/null 2>&1 || return 1
  echo "--- FFmpeg tayyor: $(./ffmpeg_bin/ffmpeg -version | head -n1)"
  if [ -x ffmpeg_bin/ffprobe ] && ./ffmpeg_bin/ffprobe -version >/dev/null 2>&1; then
    echo "--- ffprobe tayyor"
  else
    echo "--- OGOHLANTIRISH: ffprobe yo'q (davomiylik ffmpeg orqali olinadi)"
  fi
  return 0
}

if check_ffmpeg >/dev/null 2>&1; then
  echo "--- FFmpeg allaqachon mavjud ---"
  check_ffmpeg
  exit 0
fi

# --- 1) Arxivlar ---
for url in "${FFMPEG_URLS[@]}"; do
  echo "--- FFmpeg yuklab olinmoqda: $url"
  rm -rf ffmpeg_bin ffmpeg_tmp "$FFMPEG_ARCHIVE"
  if ! download "$url" "$FFMPEG_ARCHIVE"; then
    echo "--- yuklab bo'lmadi, keyingi manba ---"
    continue
  fi
  size="$(file_size "$FFMPEG_ARCHIVE")"
  if [ -z "$size" ] || [ "$size" -lt "$MIN_ARCHIVE_BYTES" ]; then
    echo "--- juda kichik fayl ($size bayt = xato sahifasi), keyingi manba ---"
    continue
  fi
  if ! tar -tf "$FFMPEG_ARCHIVE" >/dev/null 2>&1; then
    echo "--- arxiv emas ($size bayt), keyingi manba ---"
    continue
  fi
  mkdir -p ffmpeg_tmp
  if ! tar -xf "$FFMPEG_ARCHIVE" -C ffmpeg_tmp; then
    echo "--- arxivni ochib bo'lmadi, keyingi manba ---"
    continue
  fi
  rm -f "$FFMPEG_ARCHIVE"
  # Arxiv ichidagi tuzilish turlicha (ffmpeg yoki bin/ffmpeg) — topib olamiz.
  found_ffmpeg="$(find ffmpeg_tmp -type f -name ffmpeg | head -n1)"
  found_probe="$(find ffmpeg_tmp -type f -name ffprobe | head -n1)"
  if [ -z "$found_ffmpeg" ]; then
    echo "--- arxiv ichida ffmpeg topilmadi, keyingi manba ---"
    continue
  fi
  mkdir -p ffmpeg_bin
  cp "$found_ffmpeg" ffmpeg_bin/ffmpeg
  if [ -n "$found_probe" ]; then
    cp "$found_probe" ffmpeg_bin/ffprobe
  fi
  rm -rf ffmpeg_tmp
  chmod +x ffmpeg_bin/ffmpeg
  [ -f ffmpeg_bin/ffprobe ] && chmod +x ffmpeg_bin/ffprobe
  if check_ffmpeg; then
    exit 0
  fi
  echo "--- yuklangan ffmpeg ishga tushmadi, keyingi manba ---"
done

# --- 2) Tayyor statik binar (arxivsiz) ---
echo "--- FFmpeg statik binar sifatida yuklab olinmoqda ---"
rm -rf ffmpeg_bin ffmpeg_tmp "$FFMPEG_ARCHIVE"
mkdir -p ffmpeg_bin
bin_ok=""
if download "$FFMPEG_BIN_URL" ffmpeg_bin/ffmpeg; then
  size="$(file_size ffmpeg_bin/ffmpeg)"
  if [ -n "$size" ] && [ "$size" -gt "$MIN_ARCHIVE_BYTES" ] &&
     [ "$(head -c 4 ffmpeg_bin/ffmpeg)" = "$(printf '\177ELF')" ]; then
    chmod +x ffmpeg_bin/ffmpeg
    bin_ok="1"
  else
    echo "--- binar noto'g'ri ($size bayt) ---"
    rm -f ffmpeg_bin/ffmpeg
  fi
fi
if [ -n "$bin_ok" ] && download "$FFPROBE_BIN_URL" ffmpeg_bin/ffprobe; then
  chmod +x ffmpeg_bin/ffprobe
else
  rm -f ffmpeg_bin/ffprobe
fi
if [ -n "$bin_ok" ] && check_ffmpeg; then
  exit 0
fi

rm -rf ffmpeg_bin ffmpeg_tmp "$FFMPEG_ARCHIVE"
echo "--- OGOHLANTIRISH: FFmpeg yuklanmadi. Bot ishlaydi, video amallari ishlamaydi."
echo "--- Render Environment'ga FFMPEG_URL qo'shib o'z manzilingizni bering."
exit 0

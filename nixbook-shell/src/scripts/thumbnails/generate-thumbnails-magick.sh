#!/usr/bin/env bash

# Generate thumbnails for files using ImageMagick, following Freedesktop spec
# Usage:
#   ./generate-thumbnails-magick.sh --file <path>
#   ./generate-thumbnails-magick.sh --directory <path>

set -e

# Thumbnail sizes mapping
get_thumbnail_size() {
  case "$1" in
  normal) echo 128 ;;
  large) echo 256 ;;
  x-large) echo 512 ;;
  xx-large) echo 1024 ;;
  *) echo 128 ;;
  esac
}

usage() {
  echo "Usage: $0 --file <path> | --directory <path>"
  exit 1
}

md5() {
  # Calculate md5 hash of the file's absolute path
  echo -n "$1" | md5sum | awk '{print $1}'
}

urlencode() {
  # Percent-encode a string for use in a URI, but do not encode slashes.
  # Byte by byte (LC_ALL=C), the literal characters those of JavaScript's
  # encodeURIComponent: ThumbnailImage.qml looks for the same file name.
  local LC_ALL=C
  local str="$1"
  local encoded=""
  local c
  for ((i = 0; i < ${#str}; i++)); do
    c="${str:i:1}"
    case "$c" in
    [a-zA-Z0-9.~_-] | / | '(' | ')' | '*' | '!' | "'") encoded+="$c" ;;
    *)
      printf -v hex '%%%02X' "'${c}'"
      encoded+="$hex"
      ;;
    esac
  done
  echo "$encoded"
}

generate_thumbnail() {
  local src="$1"
  local abs_path
  abs_path="$(realpath "$src")"
  local video=""
  case "${abs_path,,}" in
  *.gif) return ;; # several frames
  *.mp4 | *.webm | *.mkv | *.avi | *.mov) video=1 ;; # live wallpapers: a frame
  esac
  local encoded_path
  encoded_path="$(urlencode "$abs_path")"
  local uri
  uri="file://$encoded_path"
  local hash
  hash="$(md5 "$uri")"
  local out="$CACHE_DIR/$hash.png"
  mkdir -p "$CACHE_DIR"
  if [ -f "$out" ]; then
    return
  fi
  # Written beside it, then renamed: an interrupted run used to leave a
  # truncated PNG that, existing, was never made again.
  local tmp="$out.$BASHPID.tmp"
  if [ -n "$video" ]; then
    if ffmpeg -v error -y -i "$abs_path" -frames:v 1 \
      -vf "scale='min($THUMBNAIL_SIZE,iw)':'min($THUMBNAIL_SIZE,ih)':force_original_aspect_ratio=decrease" \
      -f image2 -vcodec png "$tmp" </dev/null; then
      mv -f "$tmp" "$out"
    else
      rm -f "$tmp"
      return 1
    fi
  elif magick "$abs_path" -resize "${THUMBNAIL_SIZE}x${THUMBNAIL_SIZE}" "png:$tmp"; then
    mv -f "$tmp" "$out"
  else
    rm -f "$tmp"
    return 1
  fi
}

# Parse arguments
SIZE_NAME="normal"
MODE=""
TARGET=""
while [[ $# -gt 0 ]]; do
  case "$1" in
  --file | -f)
    MODE="file"
    TARGET="$2"
    shift 2
    ;;
  --directory | -d)
    MODE="dir"
    TARGET="$2"
    shift 2
    ;;
  --size | -s)
    SIZE_NAME="$2"
    shift 2
    ;;
  *)
    usage
    ;;
  esac
done

THUMBNAIL_SIZE="$(get_thumbnail_size "$SIZE_NAME")"
CACHE_DIR="$HOME/.cache/thumbnails/$SIZE_NAME"

if [ -z "$MODE" ] || [ -z "$TARGET" ]; then
  usage
fi

case "$MODE" in
file)
  if [ ! -f "$TARGET" ]; then
    echo "File not found: $TARGET"
    exit 2
  fi
  generate_thumbnail "$TARGET"
  ;;
dir)
  if [ ! -d "$TARGET" ]; then
    echo "Directory not found: $TARGET"
    exit 2
  fi
  # A few at a time (one per CPU): one magick per file at once started
  # thousands of decoders on a big folder and could run out of memory.
  max_jobs="$(nproc 2>/dev/null || echo 4)"
  running=0
  files=()
  for f in "$TARGET"/*; do
    [ -f "$f" ] && files+=("$f")
  done
  started=0
  for f in "${files[@]}"; do
    # (Wallpapers.qml: the bar, and that file's tile shown at once.)
    generate_thumbnail "$f" && echo "FILE $f" &
    started=$((started + 1))
    echo "PROGRESS $started/${#files[@]}"
    running=$((running + 1))
    if [ "$running" -ge "$max_jobs" ]; then
      wait -n || true
      running=$((running - 1))
    fi
  done
  wait
  ;;
*)
  usage
  ;;
esac

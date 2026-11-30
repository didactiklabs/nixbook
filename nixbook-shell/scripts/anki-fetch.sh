# shellcheck shell=bash
# nixbook-anki-fetch REPO OUT: the .apkg of a GitHub repository's latest
# release (a deck its author publishes there, e.g. donkuri/kaishi) into OUT,
# for services/Anki.qml to import. Never AnkiWeb: its terms allow only a
# browser and Anki's own apps. Prints, one per line:
#   INFO <bytes> <tag> <file name>
#   SIZE <bytes so far>     (about once a second)
#   DONE <OUT>
#   ERROR <why>             (exit 1)
# NIXBOOK_ANKI_GITHUB_API: another API base (tests).
set -uo pipefail

repo=${1:-}
out=${2:-}
if ! [[ $repo =~ ^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$ ]] || [ -z "$out" ]; then
  echo "ERROR usage: nixbook-anki-fetch OWNER/REPO OUT"
  exit 1
fi
api=${NIXBOOK_ANKI_GITHUB_API:-https://api.github.com}
mkdir -p "${out%/*}" || {
  echo "ERROR can't write ${out%/*}"
  exit 1
}

release=$(curl -fsSL --max-time 30 -H "Accept: application/vnd.github+json" "$api/repos/$repo/releases/latest") || {
  echo "ERROR GitHub didn't answer"
  exit 1
}
asset=$(jq -c '[.assets[]? | select(.name | test("\\.apkg$"; "i"))][0] // empty' <<<"$release")
if [ -z "$asset" ]; then
  echo "ERROR no .apkg in the latest release of $repo"
  exit 1
fi
url=$(jq -r .browser_download_url <<<"$asset")
size=$(jq -r '.size // 0' <<<"$asset")
name=$(jq -r .name <<<"$asset")
tag=$(jq -r '.tag_name // ""' <<<"$release")
case $url in
https://*) ;;
*)
  if [ -z "${NIXBOOK_ANKI_GITHUB_API:-}" ]; then
    echo "ERROR not an https link"
    exit 1
  fi
  ;;
esac
echo "INFO $size $tag $name"

part="$out.part"
rm -f "$part"
curl -fsSL --retry 2 --max-time 3600 -o "$part" "$url" &
pid=$!
trap 'kill "$pid" 2>/dev/null; rm -f "$part"' EXIT
while kill -0 "$pid" 2>/dev/null; do
  echo "SIZE $(stat -c %s "$part" 2>/dev/null || echo 0)"
  sleep 1
done
if ! wait "$pid"; then
  echo "ERROR the download failed"
  exit 1
fi
trap - EXIT
mv -f "$part" "$out"
echo "DONE $out"

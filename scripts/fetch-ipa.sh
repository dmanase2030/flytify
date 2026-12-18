#!/usr/bin/env bash
# Downloads a decrypted Spotify IPA and proves it is one, or explains why it is not.
#
#   scripts/fetch-ipa.sh <url> <dest.ipa>   download, then validate
#   scripts/fetch-ipa.sh --check <file>     validate a file already on disk
#
# Validation is by structure, never by mime type: some real IPAs sniff as
# application/octet-stream, and some file hosts serve an HTML landing page
# with a 200 and an .ipa name. A file passes when it starts with the zip
# magic and its central directory lists Payload/<App>.app/Info.plist.
# The URL is never printed: in CI it is a masked secret.
set -uo pipefail

UA="Mozilla/5.0 (iPhone; CPU iPhone OS 26_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Mobile/15E148 Safari/604.1"

size_of() { wc -c < "$1" | tr -d ' '; }
mime_of() { file --mime-type -b "$1" 2>/dev/null || echo unknown; }

# What the first bytes look like, for the failure message: zip, html or other.
head_kind() {
  local magic
  magic="$(head -c 4 "$1" | od -An -tx1 | tr -d ' \n')"
  case "$magic" in
    504b0304) echo zip; return ;;
  esac
  if head -c 512 "$1" | grep -iE '<!doctype|<html|<head' >/dev/null; then echo html; else echo other; fi
}

diagnose() { # file
  echo "  downloaded: $(size_of "$1") bytes, mime $(mime_of "$1"), starts with: $(head_kind "$1")" >&2
}

# Lists a zip's entries, one per line; fails if the central directory is unreadable.
zip_list() {
  if command -v unzip >/dev/null 2>&1; then
    unzip -Z1 "$1" 2>/dev/null
  else
    python3 -c 'import sys, zipfile; print("\n".join(zipfile.ZipFile(sys.argv[1]).namelist()))' "$1" 2>/dev/null
  fi
}

check_ipa() { # file -> 0 if a real IPA, else prints why and returns 1
  local f="$1" size kind list
  [ -f "$f" ] || { echo "Not an IPA: no such file: $f" >&2; return 1; }
  size="$(size_of "$f")"
  if [ "$size" -eq 0 ]; then
    echo "Not an IPA: the download is empty (0 bytes). The link probably expired or needs a login." >&2
    diagnose "$f"; return 1
  fi
  kind="$(head_kind "$f")"
  if [ "$kind" = html ]; then
    echo "Not an IPA: the link returned a web page, not the IPA file." >&2
    echo "Use a direct-download link (one that starts downloading the file itself)." >&2
    echo "Google Drive: share as 'anyone with the link', then use https://drive.google.com/uc?export=download&id=FILE_ID" >&2
    echo "Dropbox: the link must end in dl=1, not dl=0." >&2
    diagnose "$f"; return 1
  fi
  if [ "$kind" != zip ]; then
    echo "Not an IPA: the file is not a zip archive (an IPA is a zip with a Payload folder)." >&2
    diagnose "$f"; return 1
  fi
  list="$(zip_list "$f" | tr -d '\r')"
  if [ -z "$list" ]; then
    echo "Not an IPA: the zip directory cannot be read, so the download is truncated or corrupted ($size bytes)." >&2
    echo "Download it again; if the size keeps changing, the host is cutting the transfer." >&2
    diagnose "$f"; return 1
  fi
  if ! printf '%s\n' "$list" | grep -E '^Payload/[^/]+\.app/Info\.plist$' >/dev/null; then
    echo "Not an IPA: it is a zip, but there is no Payload/<App>.app/Info.plist inside." >&2
    echo "That is some other zip, not a decrypted Spotify IPA." >&2
    diagnose "$f"; return 1
  fi
  # The Info.plist entry itself must decompress: catches a download cut short
  # after the central directory was written.
  if command -v unzip >/dev/null 2>&1; then
    local plist
    plist="$(printf '%s\n' "$list" | grep -E '^Payload/[^/]+\.app/Info\.plist$' | head -1)"
    unzip -p "$f" "$plist" >/dev/null 2>&1 || {
      echo "Not an IPA: $plist does not decompress, so the download is truncated or corrupted ($size bytes)." >&2
      diagnose "$f"; return 1
    }
  fi
  echo "IPA ok: $size bytes, $(printf '%s\n' "$list" | grep -oE '^Payload/[^/]+\.app' | head -1)"
}

# Turns share-page links into direct-download links where the shape is known.
normalize_url() {
  local url="$1" id
  case "$url" in
    *drive.google.com/file/d/*)
      id="$(printf '%s' "$url" | sed -E 's#.*drive\.google\.com/file/d/([^/?#]+).*#\1#')"
      [ -n "$id" ] && [ "$id" != "$url" ] && url="https://drive.google.com/uc?export=download&id=$id" ;;
    *drive.google.com/open?id=*|*drive.google.com/uc?id=*)
      id="$(printf '%s' "$url" | sed -E 's#.*[?&]id=([^&#]+).*#\1#')"
      [ -n "$id" ] && [ "$id" != "$url" ] && url="https://drive.google.com/uc?export=download&id=$id" ;;
    *dropbox.com/*dl=0*)
      url="$(printf '%s' "$url" | sed 's/dl=0/dl=1/')" ;;
    *dropbox.com/*)
      case "$url" in
        *dl=1*) ;;
        *\?*) url="$url&dl=1" ;;
        *) url="$url?dl=1" ;;
      esac ;;
    *drive.google.com/uc?export=view*)
      url="$(printf '%s' "$url" | sed 's/export=view/export=download/')" ;;
    *1drv.ms/*|*onedrive.live.com/*)
      case "$url" in
        *download=1*) ;;
        *\?*) url="$url&download=1" ;;
        *) url="$url?download=1" ;;
      esac ;;
  esac
  printf '%s' "$url"
}

COOKIE_JAR=""
download() { # url dest -- resumable: a big IPA over a flaky link continues, not restarts
  local attempt
  for attempt in 1 2 3 4 5; do
    if curl -fsSL -C - --retry 3 --retry-all-errors --retry-delay 3 \
         --connect-timeout 20 --speed-limit 10240 --speed-time 60 \
         ${COOKIE_JAR:+-b "$COOKIE_JAR" -c "$COOKIE_JAR"} \
         -A "$UA" -o "$2" "$1"; then
      return 0
    fi
    # A resumed range the server rejects (416) means start over clean.
    [ "$attempt" = 2 ] && rm -f "$2"
    sleep 3
  done
  return 1
}

main() {
  if [ "${1:-}" = "--check" ]; then
    [ -n "${2:-}" ] || { echo "usage: fetch-ipa.sh --check <file>" >&2; exit 2; }
    check_ipa "$2"
    exit $?
  fi
  local url="${1:-}" dest="${2:-}"
  [ -n "$url" ] && [ -n "$dest" ] || { echo "usage: fetch-ipa.sh <url> <dest.ipa>" >&2; exit 2; }
  url="$(normalize_url "$url")"
  mkdir -p "$(dirname "$dest")"
  COOKIE_JAR="$(mktemp)"
  trap 'rm -f "$COOKIE_JAR"' EXIT
  if ! download "$url" "$dest.part"; then
    rm -f "$dest.part"
    echo "IPA download failed: the link did not return a file (HTTP error or network failure)." >&2
    echo "Check the link is a direct download and has not expired." >&2
    exit 1
  fi
  # Google Drive puts a virus-scan warning in front of big files: an HTML
  # form whose action is on drive.usercontent.google.com with hidden
  # id/export/confirm/uuid fields. Replay that form exactly (with cookies);
  # confirm=t variants are the fallback. A plain confirm=t is not enough
  # when Drive wants the uuid from the page.
  if [ "$(head_kind "$dest.part")" = html ]; then
    case "$url" in
      *drive.google.com/uc*|*drive.usercontent.google.com/*)
        local form_url candidate
        form_url="$(python3 - "$dest.part" <<'PYEOF'
import html.parser, sys, urllib.parse
class P(html.parser.HTMLParser):
    def __init__(self):
        super().__init__(); self.action=None; self.fields={}
    def handle_starttag(self, tag, attrs):
        a=dict(attrs)
        if tag=="form" and a.get("action"): self.action=a["action"]
        if tag=="input" and a.get("name"): self.fields[a["name"]]=a.get("value","")
p=P()
try: p.feed(open(sys.argv[1],errors="ignore").read())
except Exception: pass
if p.action and p.fields:
    print(p.action + ("&" if "?" in p.action else "?") + urllib.parse.urlencode(p.fields))
PYEOF
)"
        for candidate in "$form_url" "$url&confirm=t" \
          "https://drive.usercontent.google.com/download?id=$(printf '%s' "$url" | sed -E 's#.*[?&]id=([^&#]+).*#\1#')&export=download&confirm=t"; do
          [ -n "$candidate" ] || continue
          if download "$candidate" "$dest.part.confirm" && [ "$(head_kind "$dest.part.confirm")" = zip ]; then
            mv "$dest.part.confirm" "$dest.part"
            break
          fi
          rm -f "$dest.part.confirm"
        done ;;
    esac
  fi
  mv "$dest.part" "$dest"
  check_ipa "$dest"
}

main "$@"

#!/usr/bin/env bash
# Install sops, age, age-plugin-yubikey and the pinentry wrapper into ~/.local.
# Safe to re-run. Linux x86_64/arm64. Does not touch the YubiKey or any keys.
set -euo pipefail

HERE="$(cd "$(dirname "$(realpath "${BASH_SOURCE[0]}")")" && pwd)"
BIN="$HOME/.local/bin"
LIBEXEC="$HOME/.local/libexec"

SOPS=3.13.3 AGE=1.4.0 PLUGIN=0.6.0
case "$(uname -m)" in
  x86_64)
    GOARCH=amd64 PARCH=x86_64
    SOPS_SHA=e5bec3346a873ae91d871550f3e698c1aad962aff462a080e40f25fde17fef6b
    AGE_SHA=63d2f666efd5456eff86c956449ecb322f2b6eb6c5a5af4714ebb318650867cd
    PLUGIN_SHA=dfe9977e0f66933860b744f1ba5b486fa25bb169805a9cfd00897164e5673656 ;;
  aarch64|arm64)
    GOARCH=arm64 PARCH=arm64
    SOPS_SHA=53b0abacd38ef1b12a66d6c100956691b9cefce018d91f81e73ddf7438b94d77
    AGE_SHA=2d6f8a8c3eb30f365103993601a71fce71e57eeccf6a4c43c42192f899eab436
    PLUGIN_SHA=893d6faac66113ece23fc6e491baf3b74d72eb7cd8dc0e98493e800570d7bd28 ;;
  *) echo "[!] no pinned builds for $(uname -m)"; exit 1 ;;
esac

TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
mkdir -p "$BIN" "$LIBEXEC"

fetch() { # url sha256 dest
  curl -fsSL --retry 2 -o "$3" "$1"
  echo "$2  $3" | sha256sum -c --quiet - || { echo "[!] checksum mismatch: $1"; exit 1; }
}

if command -v sops >/dev/null; then echo "[=] sops already installed"; else
  fetch "https://github.com/getsops/sops/releases/download/v$SOPS/sops-v$SOPS.linux.$GOARCH" "$SOPS_SHA" "$TMP/sops"
  install -m755 "$TMP/sops" "$BIN/sops"; echo "[+] sops $SOPS"
fi

if command -v age-keygen >/dev/null; then echo "[=] age already installed"; else
  fetch "https://github.com/FiloSottile/age/releases/download/v$AGE/age-v$AGE-linux-$GOARCH.tar.gz" "$AGE_SHA" "$TMP/age.tgz"
  tar -xzf "$TMP/age.tgz" -C "$TMP"
  install -m755 "$TMP/age/age" "$TMP/age/age-keygen" "$BIN/"; echo "[+] age $AGE"
fi

if [ -x "$LIBEXEC/age-plugin-yubikey" ]; then echo "[=] age-plugin-yubikey already installed"; else
  fetch "https://github.com/str4d/age-plugin-yubikey/releases/download/v$PLUGIN/age-plugin-yubikey-v$PLUGIN-$PARCH-linux.tar.gz" "$PLUGIN_SHA" "$TMP/plugin.tgz"
  tar -xzf "$TMP/plugin.tgz" -C "$TMP"
  install -m755 "$TMP/age-plugin-yubikey/age-plugin-yubikey" "$LIBEXEC/"; echo "[+] age-plugin-yubikey $PLUGIN"
fi

# The wrapper takes the plugin's name; sops looks for it as tagpq when encrypting.
ln -sfn "$HERE/age-plugin-yubikey" "$BIN/age-plugin-yubikey"
ln -sfn age-plugin-yubikey "$BIN/age-plugin-tagpq"
echo "[+] pinentry wrapper linked"

case ":$PATH:" in *":$BIN:"*) ;; *) echo "[!] $BIN is not on PATH" ;; esac
command -v pinentry >/dev/null || echo "[!] no pinentry: apt install pinentry-gnome3"
[ -e /usr/sbin/pcscd ] || command -v pcscd >/dev/null || echo "[!] no pcscd: apt install pcscd"

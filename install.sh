#!/usr/bin/env bash
set -euo pipefail

# --- CONFIG ---
DOTFILES_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LOCAL_BIN="$HOME/.local/bin"

# --- FLAGS ---
INSTALL_BUILD_TOOLS=false
INSTALL_BUILD_EXTRAS=false
INSTALL_DOTFILES=false
INSTALL_PACKAGES=false
INSTALL_EXTRAS=false
INSTALL_GRAPHICAL=false
INSTALL_YUBIKEY=false

while [[ $# -gt 0 ]]; do
  case "$1" in
    --dotfiles) INSTALL_DOTFILES=true ;;
    --packages) INSTALL_PACKAGES=true ;;
    --extras)   INSTALL_EXTRAS=true ;;
    --build-tools) INSTALL_BUILD_TOOLS=true ;;
    --graphical) INSTALL_GRAPHICAL=true ;;
    --yubikey) INSTALL_YUBIKEY=true ;;
    --build-extras) INSTALL_BUILD_EXTRAS=true ;;
    --all)
            INSTALL_DOTFILES=true
            INSTALL_PACKAGES=true
            INSTALL_BUILD_TOOLS=true
            INSTALL_BUILD_EXTRAS=true
            INSTALL_EXTRAS=true
            INSTALL_GRAPHICAL=true
            INSTALL_YUBIKEY=true
            ;;
    --help|-h)
      echo "Usage: ./install.sh [--dotfiles] [--packages] [--build-tools] [--build-extras] [--extras] [--graphical] [--yubikey] [--all] "
      exit 0
      ;;
    *)
      echo "Unknown option: $1"
      exit 1
      ;;
  esac
  shift
done

# --- INCLUDE SCRIPTS ---
source "$DOTFILES_DIR/scripts/link_dotfiles.sh"
source "$DOTFILES_DIR/scripts/install_build_essentials.sh"
source "$DOTFILES_DIR/scripts/install_packages.sh"
source "$DOTFILES_DIR/scripts/install_yubikey.sh"


# --- RUN ---
echo "[*] Starting installation..."

if $INSTALL_BUILD_TOOLS; then
	install_build_essentials
fi

if $INSTALL_BUILD_EXTRAS; then
	install_build_extras
fi

set +e
if $INSTALL_DOTFILES; then
  link_dotfiles
fi
set -e

if $INSTALL_PACKAGES; then
  install_fzf
  build_gitui
  install_extras
  install_nodejs_nvm
  install_antigravity

  # nvim
  install_ctags
  install_nvim
fi

if $INSTALL_EXTRAS; then
        install_quality_of_life
fi

if $INSTALL_GRAPHICAL; then
        install_graphical
fi

if $INSTALL_YUBIKEY; then
        install_yubikey_touch
fi

echo "[✔] All done."


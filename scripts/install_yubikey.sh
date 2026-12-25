#!/usr/bin/env bash
set -e

# YubiKey touch alerts: tmux statusbar badge + pane/window highlight, and a
# clickable desktop notification when tmux isn't focused.
#   yubikey-touch-detector (apt)   -> unix socket events (GPG/SSH/U2F/HMAC)
#   yubikey/yubikey-touch-notify   -> routes them to tmux / notify-send
# Needs link_dotfile from link_dotfiles.sh.
install_yubikey_touch() {
  echo "[*] Setting up YubiKey touch alerts..."

  if command -v yubikey-touch-detector >/dev/null; then
    echo "[✔] yubikey-touch-detector already installed"
  elif [ -f /etc/debian_version ]; then
    sudo apt install -y yubikey-touch-detector
  elif [ -f /etc/arch-release ]; then
    sudo pacman -Sy --noconfirm yubikey-touch-detector
  else
    echo "[!] Install yubikey-touch-detector manually, skipping"
    return
  fi

  link_dotfile yubikey/yubikey-touch-notify ~/.local/bin/yubikey-touch-notify
  link_dotfile yubikey/yubikey-touch-notify.service ~/.config/systemd/user/yubikey-touch-notify.service
  link_dotfile yubikey/service.conf ~/.config/yubikey-touch-detector/service.conf

  systemctl --user daemon-reload
  systemctl --user enable --now \
    yubikey-touch-detector.socket \
    yubikey-touch-detector.service \
    yubikey-touch-notify.service
  # pick up script/config changes on re-runs
  systemctl --user restart yubikey-touch-detector.service yubikey-touch-notify.service

  echo "[✔] YubiKey touch alerts enabled."
}

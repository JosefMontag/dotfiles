#!/usr/bin/env bash
# Idempotent dotfiles installer / re-linker for fresh installs & multi-machine sync.
# Usage: ./install.sh [hp-laptop|dell-office|lenovo-x1|lenovo-x260|lenovo-x210]
set -euo pipefail

DOTFILES="$HOME/dotfiles"

detect_host() {
  if [ -n "${1:-}" ]; then
    echo "$1"
    return
  fi
  if [ -f "$HOME/.config/dotfile-host" ]; then
    tr -d '[:space:]' < "$HOME/.config/dotfile-host"
    return
  fi
  local hn
  hn="$(cat /etc/hostname 2>/dev/null || hostname)"
  case "$hn" in
    hp)    echo "hp-laptop" ;;
    jm-x1) echo "lenovo-x1" ;;
    *)     echo "$hn" ;;
  esac
}

HOST_NAME="$(detect_host "${1:-}")"
HOST_DIR="$DOTFILES/hosts/$HOST_NAME"

if [ ! -d "$HOST_DIR" ]; then
  echo "Unknown host '$HOST_NAME'. Available hosts:"
  ls -1 "$DOTFILES/hosts"
  exit 1
fi

mkdir -p "$HOME/.config" "$HOME/.config/gtk-3.0" "$HOME/.config/systemd/user" "$HOME/.local/bin" "$HOME/.local/share/applications"
echo "$HOST_NAME" > "$HOME/.config/dotfile-host"
echo "==> Linking dotfiles for host: $HOST_NAME"

link_item() {
  local src="$1" dst="$2"
  if [ -e "$dst" ] && [ ! -L "$dst" ]; then
    echo "  backing up existing $dst -> ${dst}.bak"
    mv "$dst" "${dst}.bak"
  fi
  ln -sfn "$src" "$dst"
  echo "  $dst -> $src"
}

# 1. Home dotfiles
for f in .Xresources .p10k.zsh .Rprofile .xinitrc .zshrc .gitconfig; do
  [ -f "$DOTFILES/home/$f" ] && link_item "$DOTFILES/home/$f" "$HOME/$f"
done

# 2. Shared ~/.config directories
for d in kanata nvim rofi wallpaper wezterm yazi zathura; do
  [ -d "$DOTFILES/$d/.config/$d" ] && link_item "$DOTFILES/$d/.config/$d" "$HOME/.config/$d"
done

# 3. User systemd units
for u in kanata.service dunst.service.d nautilus-bookmarks-pin.path nautilus-bookmarks-pin.service; do
  if [ -e "$DOTFILES/systemd/.config/systemd/user/$u" ]; then
    link_item "$DOTFILES/systemd/.config/systemd/user/$u" "$HOME/.config/systemd/user/$u"
  fi
done

# 3b. Nautilus pinned bookmarks helper
link_item "$DOTFILES/nautilus/.local/bin/pin-nautilus-bookmarks" "$HOME/.local/bin/pin-nautilus-bookmarks"
link_item "$DOTFILES/nautilus/.config/gtk-3.0/pinned-bookmarks" "$HOME/.config/gtk-3.0/pinned-bookmarks"

# 3c. Vivaldi UI sync helper
link_item "$DOTFILES/vivaldi/.local/bin/vivaldi-ui-sync" "$HOME/.local/bin/vivaldi-ui-sync"

# 4. Desktop entries
for f in "$DOTFILES"/desktop/.local/share/applications/*.desktop; do
  [ -f "$f" ] && link_item "$f" "$HOME/.local/share/applications/$(basename "$f")"
done

# 5. Host-specific autorandr (if present for this host)
if [ -d "$HOST_DIR/autorandr" ]; then
  link_item "$HOST_DIR/autorandr" "$HOME/.config/autorandr"
fi

echo ""
echo "Done! Next steps on a fresh machine or after dwm/dwmblocks updates:"
echo "  1. (cd ~/dotfiles/src/dwm && make clean && make && sudo make install)"
echo "  2. (cd ~/dotfiles/src/dwmblocks && make clean && make && sudo make install)"
echo "  3. systemctl --user daemon-reload && systemctl --user enable --now kanata.service"

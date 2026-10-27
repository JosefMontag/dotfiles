#!/bin/sh
# Install OpenCode session sync on this machine.
# Safe to run more than once.
set -eu

PACKAGE=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
DOTFILES=$(CDPATH= cd -- "$PACKAGE/.." && pwd)

if ! command -v stow >/dev/null 2>&1; then
  echo "stow is not installed. Link the files by hand:" >&2
  echo "  ln -sf $PACKAGE/.local/bin/opencode-session-sync ~/.local/bin/opencode-session-sync" >&2
  echo "  ln -sf $PACKAGE/.config/systemd/user/opencode-session-sync.service ~/.config/systemd/user/opencode-session-sync.service" >&2
  exit 1
fi

mkdir -p "$HOME/.local/bin" "$HOME/.config/systemd/user"
stow -d "$DOTFILES" -t "$HOME" -R opencode
systemctl --user daemon-reload
exec "$HOME/.local/bin/opencode-session-sync" --install

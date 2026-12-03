# Resolve host profile (supports ~/.config/dotfile-host or /etc/hostname aliases)
if [ -f "$HOME/.config/dotfile-host" ]; then
  DOTFILE_HOST="$(tr -d '[:space:]' < "$HOME/.config/dotfile-host")"
else
  case "$(cat /etc/hostname 2>/dev/null || hostname)" in
    hp)    DOTFILE_HOST="hp-laptop" ;;
    jm-x1) DOTFILE_HOST="lenovo-x1" ;;
    *)     DOTFILE_HOST="$(cat /etc/hostname 2>/dev/null || hostname)" ;;
  esac
fi
HOST_DIR="$HOME/dotfiles/hosts/$DOTFILE_HOST"

# Host-specific display setup (autorandr / xrandr)
if [ -f "$HOST_DIR/xinitrc" ]; then
  . "$HOST_DIR/xinitrc"
elif command -v autorandr >/dev/null 2>&1; then
  autorandr --change || true
fi

xrdb -merge ~/.Xresources
[ -f "$HOST_DIR/Xresources" ] && xrdb -merge "$HOST_DIR/Xresources"
feh --bg-scale ~/dotfiles/wallpaper/simple.png

# Let xautolock (smart-lock) handle idle locking; keep DPMS at 15 min so it doesn't race at 10 min
xset s off
xset dpms 900 900 900

# Make DISPLAY/XAUTHORITY visible to systemd --user (file pickers, portals)
if command -v systemctl >/dev/null 2>&1; then
  systemctl --user import-environment DISPLAY XAUTHORITY
  dbus-update-activation-environment --systemd DISPLAY XAUTHORITY 2>/dev/null || true
  systemctl --user restart xdg-desktop-portal.service 2>/dev/null || true
  systemctl --user reset-failed xdg-desktop-portal-gtk.service 2>/dev/null || true
  systemctl --user start xdg-desktop-portal-gtk.service 2>/dev/null || true
fi

# Session bus needs DISPLAY so dbus-activated apps (dunst) can reach X.
dbus-update-activation-environment DISPLAY XAUTHORITY 2>/dev/null || true

# Insync aborts in libnotify if nothing owns org.freedesktop.Notifications.
systemctl --user start dunst.service
picom --vsync &
blueman-applet &
arandr-indicator &

# Clipboard history daemon (keeps X11 clipboard + primary alive after closing windows)
export CM_LAUNCHER=rofi
export CM_SELECTIONS="clipboard primary"
export CM_OWN_CLIPBOARD=1
export CM_MAX_CLIPS=100
export CM_HISTLENGTH=12
export CM_IGNORE_WINDOW="Bitwarden"
command -v clipmenud >/dev/null 2>&1 && clipmenud &

exec dwm

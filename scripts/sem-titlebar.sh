#!/usr/bin/env bash
#
# sem-titlebar — remove the title bar of ALL windows (Cinnamon / X11)
#
# Usage:
#   sem-titlebar.sh --install     copy to ~/.local/bin and start on every login
#   sem-titlebar.sh --uninstall   remove the autostart entry and the script
#   sem-titlebar.sh --restore     give the title bar back to the open windows
#   sem-titlebar.sh               run in the foreground (useful for testing)
#
# How it works: it watches the window manager's client list (_NET_CLIENT_LIST)
# and applies the _MOTIF_WM_HINTS hint to every new window.
#
# Dependencies: xprop (package x11-utils) and flock (util-linux).

set -u

HINT_OFF='0x2, 0x0, 0x2, 0x0, 0x0'   # no decoration
HINT_ON='0x2, 0x0, 0x1, 0x0, 0x0'    # with decoration

# Window classes (WM_CLASS) that keep their title bar.
# Find a window's class with: xprop WM_CLASS  (then click the window)
EXCLUDE_CLASSES=( "zen" )

BIN_DIR="$HOME/.local/bin"
BIN_PATH="$BIN_DIR/sem-titlebar"
AUTOSTART_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/autostart"
DESKTOP_FILE="$AUTOSTART_DIR/sem-titlebar.desktop"

list_windows() {
  xprop -root _NET_CLIENT_LIST 2>/dev/null | grep -oE '0x[0-9a-f]+'
}

apply_hint() {
  xprop -id "$1" -f _MOTIF_WM_HINTS 32c -set _MOTIF_WM_HINTS "$2" 2>/dev/null
}

# Returns 0 (= skip the window) for panels, docks, menus, etc. and excluded classes.
should_skip() {
  local id=$1 type class c
  type=$(xprop -id "$id" _NET_WM_WINDOW_TYPE 2>/dev/null) || return 0
  case "$type" in
    *"not found"*|*_NET_WM_WINDOW_TYPE_NORMAL*|*_NET_WM_WINDOW_TYPE_DIALOG*) ;;
    *) return 0 ;;
  esac
  if ((${#EXCLUDE_CLASSES[@]})); then
    class=$(xprop -id "$id" WM_CLASS 2>/dev/null)
    for c in "${EXCLUDE_CLASSES[@]}"; do
      [[ $class == *"\"$c\""* ]] && return 0
    done
  fi
  return 1
}

watch_windows() {
  # Make sure only one instance runs
  exec 9>"${XDG_RUNTIME_DIR:-/tmp}/sem-titlebar.lock"
  flock -n 9 || { echo "sem-titlebar is already running."; exit 0; }

  # Wait for the X server / window manager to be ready
  until xprop -root _NET_CLIENT_LIST >/dev/null 2>&1; do sleep 1; done

  declare -A seen=()
  # -spy prints the current list right away (covers windows that are already
  # open) and again on every change
  xprop -root -spy _NET_CLIENT_LIST | while read -r line; do
    declare -A cur=()
    for id in $(grep -oE '0x[0-9a-f]+' <<<"$line"); do
      cur[$id]=1
      if [[ -z ${seen[$id]:-} ]]; then
        # short delay: some apps set their own hints right after opening
        ( sleep 0.3; should_skip "$id" || apply_hint "$id" "$HINT_OFF" ) &
      fi
    done
    seen=()
    for id in "${!cur[@]}"; do seen[$id]=1; done
  done
}

install_self() {
  mkdir -p "$BIN_DIR" "$AUTOSTART_DIR"
  if [[ $(readlink -f "$0") != "$(readlink -f "$BIN_PATH")" ]]; then
    install -m 755 "$0" "$BIN_PATH"
  fi
  cat > "$DESKTOP_FILE" <<EOF
[Desktop Entry]
Type=Application
Name=No title bar
Comment=Remove the title bar of all windows
Exec=$BIN_PATH
X-GNOME-Autostart-enabled=true
NoDisplay=true
EOF
  if ! pgrep -u "$USER" -f "$BIN_PATH" >/dev/null; then
    setsid nohup "$BIN_PATH" >/dev/null 2>&1 &
  fi
  echo "Installed. It is active now and will start on every login."
}

restore_all() {
  local id
  for id in $(list_windows); do
    apply_hint "$id" "$HINT_ON"
  done
  echo "Title bars restored on the open windows."
}

uninstall_self() {
  pkill -u "$USER" -f "$BIN_PATH" 2>/dev/null
  rm -f "$DESKTOP_FILE" "$BIN_PATH"
  restore_all
  echo "Removed."
}

case "${1:-}" in
  --install)   install_self ;;
  --uninstall) uninstall_self ;;
  --restore)   restore_all ;;
  "")          watch_windows ;;
  *)           sed -n '3,12p' "$0"; exit 1 ;;
esac

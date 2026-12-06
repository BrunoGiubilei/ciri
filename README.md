# Ciri

**Make Cinnamon behave like niri.**

A small rice for Linux Mint (Cinnamon, X11) that brings the niri-style mouse workflow to a traditional desktop: scroll to switch workspaces, scroll with a modifier to carry the focused window along, drag windows with Super + click, and close windows or recall recent clipboard entries from the keyboard. Optionally, it also makes windows frameless, with rounded corners and a colored border on the focused one.

## What you get

| Shortcut | Action |
|---|---|
| `Super` + scroll down / up | Next / previous workspace |
| `Ctrl` + `Super` + scroll down / up | Move the focused window to the next / previous workspace and follow it |
| `Super` + left click + drag | Move a window |
| `Super` + right click + drag | Resize a window |
| `Super` + `Q` | Close the focused window |
| `Super` + `V` | Open clipboard history |
| `Super` + `D` | Open the Rofi application launcher |
| `Super` + `X` | Open Catppuccin Mocha Power Menu (Poweroff, Reboot, Lock, Suspend, Logout) |

Workspace switching wraps around: scrolling down on the last workspace goes to the first, and scrolling up on the first goes to the last. Any number of workspaces works.

## Requirements

- Linux Mint with Cinnamon
- An **X11** session (not Wayland). Check with:

```bash
echo $XDG_SESSION_TYPE   # must print: x11
```

- `xbindkeys`, `xdotool`, `xfce4-clipman`, `rofi`, and `python3-pyqt6` (power menu)

```bash
sudo apt install xbindkeys xdotool xfce4-clipman rofi python3-pyqt6
```

`xfce4-clipman` is only needed for the `Super+V` clipboard history. It is XFCE software, but it runs standalone on Cinnamon and pulls only a few XFCE libraries.

`python3-pyqt6` is only needed for the `Super+X` power menu. Skip it (and that shortcut) if you do not want the menu.

The optional look (sections 8 and 9) also uses `xprop` (package `x11-utils`) and `flock` (`util-linux`), both installed by default on Mint.

## Automated install

`scripts/install.sh` applies the whole guide automatically. It is idempotent: it checks each item and only changes what is out of date. Required packages are installed with `apt`, and before touching a file or a `gsettings` key it saves a backup under `~/.local/state/ciri/backup`.

```bash
# preview everything that would change, without touching the system
./scripts/install.sh --dry-run

# interactive install
./scripts/install.sh

# unattended install
./scripts/install.sh --yes
```

It must run as your desktop user inside the Cinnamon (X11) session. Running it through `sudo -u otheruser` strips `DISPLAY`, `XAUTHORITY`, `XDG_SESSION_TYPE` and `DBUS_SESSION_BUS_ADDRESS`; if you need that (for example to test in a throwaway account), pass them explicitly:

```bash
sudo -u ciritester env \
  HOME=/home/ciritester \
  DISPLAY=:0 \
  XAUTHORITY=/home/ciritester/.Xauthority \
  XDG_RUNTIME_DIR=/run/user/1001 \
  DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/1001/bus \
  XDG_SESSION_TYPE=x11 \
  XDG_CURRENT_DESKTOP=X-Cinnamon \
  DESKTOP_SESSION=cinnamon \
  bash -c 'cd ~/ciri && ./scripts/install.sh --yes'
```

The manual sections below mirror what the installer does, in case you prefer to apply everything by hand or want to understand each step.


## Setup

### 1. Stop the Super key from opening the menu

Cinnamon opens the application menu when you release `Super` without pressing any *key* in between. Mouse wheel events count as buttons, not keys, so the menu pops open after every scroll. The cleanest fix is to move the menu shortcut elsewhere:

Right-click the menu icon → **Configure** → **General** → **Keyboard shortcut**, and change it to something like `Super+Space`.

> Alternative: have each binding also send a dummy key (`xdotool key F24`). It works but is noticeably slow, so the shortcut change is recommended.

### 2. Create the window-moving script

Save as `~/.local/bin/move-window-workspace.sh`:

```bash
#!/bin/bash
# Usage: move-window-workspace.sh 1   (next workspace)
#        move-window-workspace.sh -1  (previous workspace)
step="$1"
w=$(xdotool getactivewindow)
cur=$(xdotool get_desktop)
total=$(xdotool get_num_desktops)
new=$(( (cur + step + total) % total ))

xdotool set_desktop_for_window "$w" "$new"
sleep 0.05
xdotool set_desktop "$new"
sleep 0.05
xdotool windowactivate "$w"
```

Make it executable:

```bash
mkdir -p ~/.local/bin
chmod +x ~/.local/bin/move-window-workspace.sh
```

The two `sleep 0.05` calls matter. Without them the window manager sometimes moves the window but leaves focus on the old workspace (a timing race). See [Troubleshooting](#troubleshooting).

### 3. Configure xbindkeys

Create `~/.xbindkeysrc`:

```
# Super + scroll: switch workspace
"xdotool set_desktop --relative -- 1"
  Mod4 + b:5

"xdotool set_desktop --relative -- -1"
  Mod4 + b:4

# Ctrl + Super + scroll: carry the focused window along
"$HOME/.local/bin/move-window-workspace.sh 1"
  Control + Mod4 + b:5

"$HOME/.local/bin/move-window-workspace.sh -1"
  Control + Mod4 + b:4
```

`Mod4` is Super, `b:5` is scroll down, `b:4` is scroll up. If `$HOME` is not expanded, use the full path (for example `/home/youruser/.local/bin/move-window-workspace.sh 1`).

Start it:

```bash
xbindkeys
```

After editing the file later, reload with:

```bash
killall xbindkeys && xbindkeys
```

### 4. Start xbindkeys on login

**Menu → Startup Applications → Add**, with the command `xbindkeys`.

### 5. Drag windows with Super + click

This is a built-in Cinnamon setting. Through the GUI: **System Settings → Windows → Behavior → Special key to move windows**, then pick `Super`.

Or from the terminal:

```bash
gsettings set org.cinnamon.desktop.wm.preferences mouse-button-modifier '<Super>'
```

To resize with the same modifier plus the right mouse button:

```bash
gsettings set org.cinnamon.desktop.wm.preferences resize-with-right-button true
```

To go back to the default (`Alt`):

```bash
gsettings set org.cinnamon.desktop.wm.preferences mouse-button-modifier '<Alt>'
```

These do not conflict with the scroll bindings: xbindkeys uses buttons 4 and 5, dragging uses button 1.

### 6. Close the focused window with Super + Q

Cinnamon already has a native "close window" action, so no script or extra daemon is needed. Add `Super+Q` while keeping the default `Alt+F4`:

```bash
gsettings set org.cinnamon.desktop.keybindings.wm close "['<Alt>F4', '<Super>q']"
```

Check the result:

```bash
gsettings get org.cinnamon.desktop.keybindings.wm close
# ['<Alt>F4', '<Super>q']
```

Through the GUI: **System Settings → Keyboard → Shortcuts → Windows → Close window**. The GUI may replace `Alt+F4` instead of adding a second shortcut; the command above keeps both.

To undo:

```bash
gsettings set org.cinnamon.desktop.keybindings.wm close "['<Alt>F4']"
```

`Super+Q` closes the focused window. When the desktop itself is focused, nothing happens. Like any window-manager shortcut, it takes precedence over application shortcuts that use the same keys.

### 7. Clipboard history with Super + V and Application Launcher with Super + D

Cinnamon does not ship a clipboard history. This guide uses Xfce's Clipman because it is small, available in the Mint repositories, and its history window can search and paste directly into the previous window.

Install and start it:

```bash
sudo apt install xfce4-clipman
xfce4-clipman &
```

Add it to **Menu → Startup Applications → Add** with the command `xfce4-clipman`, so the daemon runs on every login.

Open the settings:

```bash
xfce4-clipman-settings
```

- **Behavior → Paste instantly**: pressing `Enter` on an entry pastes it into the previously focused window.
- **History → Remember history**: keep it enabled.
- **History → Size of the history**: set it to `100` (the default is 10).

The same options from the terminal:

```bash
xfconf-query -c xfce4-panel -p /plugins/clipman/tweaks/paste-on-activate -s 1
xfconf-query -c xfce4-panel -p /plugins/clipman/settings/max-texts-in-history -s 100
```

If a property does not exist yet, add `-n -t uint` before `-s` (for example, `... -n -t uint -s 100`).

Bind the history window and rofi in `~/.xbindkeysrc`:

```
# Super + V: open clipboard history
"xfce4-clipman-history"
  Mod4 + v

# Super + D: open rofi application launcher
"rofi -show drun"
  Mod4 + d
```

Reload xbindkeys:

```bash
killall xbindkeys && xbindkeys
```

`rofi -show drun` opens the application launcher. For a window switcher, bind `rofi -show window` instead.

Usage: copy a few things, press `Super+V`, type to filter the list, and press `Enter` to paste. Hold `Ctrl` and press `Enter` to copy without pasting. `Escape` closes the window.

Notes:

- The searchable history window lists text only. Images copied to the clipboard appear in Clipman's tray menu, not in this window.
- The daemon must be running; otherwise `xfce4-clipman-history` shows a warning.
- Clipman stores the history as plain text in `~/.cache/xfce4/clipman/textsrc`. See [Limitations](#limitations).

### 8. Remove window title bars (optional)

niri windows have no title bars. On X11 you can ask the window manager to drop a window's decoration with the `_MOTIF_WM_HINTS` property. By hand, for a single window (run the command, then click the window):

```bash
# hide the title bar
xprop -f _MOTIF_WM_HINTS 32c -set _MOTIF_WM_HINTS "0x2, 0x0, 0x2, 0x0, 0x0"

# show it again
xprop -f _MOTIF_WM_HINTS 32c -set _MOTIF_WM_HINTS "0x2, 0x0, 0x1, 0x0, 0x0"
```

This is temporary: the title bar comes back when the app is reopened or the session restarts. To make it automatic for every window, use a small watcher that applies the hint to each new window. Save as `sem-titlebar.sh`:

```bash
#!/usr/bin/env bash
#
# sem-titlebar - remove the title bar of ALL windows (Cinnamon / X11)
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

# Window classes (WM_CLASS) that keep their title bar. Example: ( "Pavucontrol" )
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
```

Install it (this also starts it immediately and adds it to the login autostart):

```bash
chmod +x sem-titlebar.sh
./sem-titlebar.sh --install
```

Notes:

- It only touches normal windows and dialogs, so the panel, menus and docks are left alone.
- To keep the title bar on specific apps, list their class in `EXCLUDE_CLASSES` at the top of `~/.local/bin/sem-titlebar`, for example `( "zen" )`. Find a window's class with `xprop WM_CLASS` and clicking the window. Then restart it: `pkill -u "$USER" -f sem-titlebar; setsid nohup ~/.local/bin/sem-titlebar >/dev/null 2>&1 &`.
- Without title bars, moving, resizing and closing windows relies on the shortcuts from sections 5 and 6: `Super` + drag, `Super` + right-drag, `Super+Q` and `Alt+F4`.
- Apps that draw their own title bar (client-side decorations) ignore the hint. In Firefox, turn it off under **Customize toolbar → Title bar**.

### 9. Rounded corners and a focus border (optional)

Corner rounding is not consistent on a stock Cinnamon: each app is decorated differently (by the window manager, by GTK, or by the app itself), and windows without a title bar (section 8) get no rounding from the theme at all. Editing the Cinnamon theme does not fix it either: `cinnamon.css` styles the shell (panel, menus, notifications, Alt+Tab), and its `.window-border` rule only applies in the Expo/overview, not to real windows.

The **Rounded Corners** extension from Cinnamon Spices handles this on the compositor side. It rounds the top and bottom corners of any window and lets you draw a custom border, with a different one for the focused window.

1. Open **System Settings → Extensions → Download** and install **Rounded Corners**.
2. Enable it, then click the gear icon next to it to open its settings.
3. Set a radius (for example `12`).
4. Set the focused-window border to a Catppuccin violet. In Mocha, Mauve is `#cba6f7` (Lavender, `#b4befe`, is a bluer alternative). Keep the unfocused border transparent or subtle.

Notes:

- The extension removes the stock window shadows from the windows it rounds and recreates them.
- The author warns about some visual side effects on Cinnamon versions before 6.8.
- The "Match the window's own border" option tries to imitate the window's natural border; turn it off if something looks odd.
- Apps that already draw their own rounded corners can end up with doubled corners. Check the extension's settings for a per-app option.

### 10. Catppuccin Mocha power menu (optional)

A small PyQt6 window with power actions, opened with `Super+X`: Poweroff, Reboot, Lock, Suspend, and Logout. Install the dependency and the script:

```bash
sudo apt install python3-pyqt6
install -m 755 scripts/cinnamon-powermenu.py ~/.local/bin/cinnamon-powermenu
```

Bind it through Cinnamon's own custom shortcuts (System Settings → Keyboard → Shortcuts → Custom Shortcuts → Add):

- **Name**: `Catppuccin Power Menu`
- **Command**: `~/.local/bin/cinnamon-powermenu`
- **Keyboard shortcut**: `Super+X`

Do not also add it to `~/.xbindkeysrc`: two handlers for the same key fight over the X grab and can open two menus. `Escape` closes the menu, and each action calls the standard Cinnamon/logind command (`systemctl poweroff`, `systemctl reboot`, `cinnamon-screensaver-command -l`, `systemctl suspend`, `cinnamon-session-quit --logout`).

`scripts/install.sh` installs both the script and the Cinnamon shortcut for you.

## Backup and restore the panel

Cinnamon has no "export panel" button. The layout lives in the dconf database, and every applet keeps its own settings in a JSON file:

| What | Where |
|---|---|
| Panel layout: position, height, auto-hide, icon sizes, and which applets sit in which zone | dconf schema `org.cinnamon`, path `/org/cinnamon/` (binary database at `~/.config/dconf/user`) |
| Settings of each applet (menu, calendar, weather, notes, ...) | `~/.config/cinnamon/spices/<applet-uuid>/<instance>.json` |
| Third-party applets, desklets and extensions (the code) | `~/.local/share/cinnamon/{applets,desklets,extensions}/` |
| Theme, icon and cursor files | `~/.themes`, `~/.icons`, `~/.local/share/{themes,icons}` |
| Legacy path (Cinnamon < 5.x) | `~/.cinnamon/configs/` (empty on current releases) |

The keys that define the panel itself are `panels-enabled`, `panels-height`, `panels-autohide`, `panel-zone-icon-sizes`, `panel-zone-symbolic-icon-sizes`, `panel-zone-text-sizes`, `enabled-applets`, `next-applet-id`, `panel-launchers`, `panels-show-delay`, `panels-hide-delay` and `no-adjacent-panel-barriers`.

### Export

Full backup: the panel plus every Cinnamon preference (theme, shortcuts, wallpaper, hot corners):

```bash
mkdir -p ~/.local/state/ciri/backup
dconf dump /org/cinnamon/ > ~/.local/state/ciri/backup/cinnamon.dconf
cp -a ~/.config/cinnamon/spices ~/.local/state/ciri/backup/
```

Only the panel layout:

```bash
mkdir -p ~/.local/state/ciri/backup
dconf dump /org/cinnamon/ \
  | grep -E '^(panels-|panel-|enabled-applets|next-applet-id)' \
  > ~/.local/state/ciri/backup/panel.dconf
```

To carry third-party applets and extensions as well, add:

```bash
cp -a ~/.local/share/cinnamon ~/.local/state/ciri/backup/
```

### Restore

```bash
dconf load /org/cinnamon/ < ~/.local/state/ciri/backup/cinnamon.dconf
cp -a ~/.local/state/ciri/backup/spices/. ~/.config/cinnamon/spices/
```

Then restart Cinnamon: `Alt+F2`, type `r`, Enter.

### Notes

- Install the applets before restoring. `enabled-applets` references each applet's UUID and instance id; an applet that is not installed shows Cinnamon's "problem loading applet" placeholder on the panel.
- `dconf dump /org/cinnamon/` also captures the theme, shortcuts, wallpaper and hot corners, so restoring it overwrites those preferences. Use the filtered `panel.dconf` dump to move only the panel.
- Keep `enabled-applets` and `next-applet-id` together. Restoring one without the other can make Cinnamon reuse applet ids and duplicate entries on the panel.
- To watch the keys change while you edit the panel by hand: `dconf watch /org/cinnamon/`.
- The installer's automatic backups (see [Automated install](#automated-install)) are meant for undoing a single run; this section is for moving the panel to another machine or rebuilding it after a reinstall.

## Troubleshooting

**Nothing happens when I scroll.**
Make sure you are on X11 (`echo $XDG_SESSION_TYPE`). xbindkeys does not work on Wayland. Then test the command alone: `xdotool set_desktop --relative -- 1`. If that switches workspaces, the problem is the binding.

**I want to see what xbindkeys sees.**

```bash
killall xbindkeys
xbindkeys -mk      # hold Super and scroll over the small window
xbindkeys -n -v    # verbose mode, prints events
```

If `-mk` prints something like `m:0x50`, use that exact modifier line instead of `Mod4`. NumLock state can change how the modifier is read.

**The binding works only with some modifiers.**
Try `Alt` or `Control+Alt` instead of `Mod4` to rule out a conflict with Cinnamon.

**Switching feels slow.**
Each scroll tick spawns processes, and one wheel click can generate several events. Use direct `xdotool` calls in `.xbindkeysrc` (as above) instead of wrapping them in `sh -c`, and check `~/.xbindkeysrc` for duplicated entries for the same shortcut.

**The window moves, but focus stays on the old workspace.**
A timing issue between the move, the switch and the activation. The short `sleep 0.05` calls in the script fix it. If it still happens, raise them slightly (for example to `0.1`).

**Debugging the window-move script.**
Add logging with timestamps around each `xdotool` call (window name, workspace before and after, focused window) and read the log after reproducing the issue. Rapid scrolling tends to expose race conditions, such as two script instances running at once. If that is the cause, serialize runs with `flock`.

**`Super+Q` does nothing.**
Check the binding with `gsettings get org.cinnamon.desktop.keybindings.wm close`. Make sure a window, not the desktop, has focus, and check that no application grabbed `Super+Q` first.

**`Super+V` says the clipboard manager daemon is not running.**
Start `xfce4-clipman` (or add it to **Startup Applications**). `xfce4-clipman-history` only shows the history; the daemon is what collects it.

**`Super+V` does nothing.**
Run `xfce4-clipman-history` in a terminal. If it opens, the problem is the binding: check `xbindkeys -mk`, then look for duplicated or conflicting entries in `~/.xbindkeysrc`, and reload with `killall xbindkeys && xbindkeys`.

**`Super+V` copies the entry but does not paste it.**
Enable **Paste instantly** in `xfce4-clipman-settings`. Some terminals still ignore the synthetic `Ctrl+V`; switch Clipman to `Shift+Insert` with:

```bash
xfconf-query -c xfce4-panel -p /plugins/clipman/tweaks/paste-on-activate -s 2
```

Or hold `Ctrl` and press `Enter` to copy without pasting, then paste manually.

**Clipboard history is empty or disappears after login.**
Check that `xfce4-clipman` is in **Startup Applications** and that **Remember history** is enabled. If the daemon is not running, new copies are not collected.

**The Clipman tray icon is missing.**
The daemon still works. Run `xfce4-popup-clipman` to open its menu (settings, clear history) or `xfce4-clipman-settings` for the settings window.

**A window still has its title bar.**
The app draws its own decoration (client-side decorations), or its class is in `EXCLUDE_CLASSES`. Check the class with `xprop WM_CLASS`. If the watcher is not running, start it again: `setsid nohup ~/.local/bin/sem-titlebar >/dev/null 2>&1 &`.

**An app shows a strange shadow after its title bar was removed.**
Apps that draw their own rounded corners and shadows (Zen Browser, for example) can show a rectangular shadow around them. Add the app's class to `EXCLUDE_CLASSES`, restart the watcher, and restore the open window with `xprop -f _MOTIF_WM_HINTS 32c -set _MOTIF_WM_HINTS "0x2, 0x0, 0x1, 0x0, 0x0"` (or just reopen the app).

**I want my title bars back.**
Run `sem-titlebar --restore` for the windows that are open now, or `sem-titlebar --uninstall` to remove the watcher and its autostart entry.

## Limitations

- Cinnamon treats workspaces as a **linear list**, not a 2D grid, so there is no native vertical workspace movement like niri's. The slide animation stays horizontal and the Expo view (`Ctrl+Alt+Up`) shows workspaces side by side.
- niri's infinite scrolling tiling layout is not replicated. This guide covers the *input workflow*, not the layout model.
- Wayland sessions are not supported.
- `Super+Q` and `Super+V` are global shortcuts: they take precedence over application shortcuts that use the same keys.
- Clipman's history is stored **unencrypted** as plain text in `~/.cache/xfce4/clipman/textsrc`. Anything you copy, including passwords, can end up there. Clear it from the Clipman tray menu (or `xfce4-popup-clipman`) when needed.
- Clipman's searchable history window is text-only. Images appear only in its tray menu. Use [CopyQ](#optional-copyq-instead-of-clipman) if you need images or rich text in the history.
- Title bar removal uses an X11 hint. Apps with client-side decorations ignore it, and the hint is lost when a window is reopened, which is why the watcher reapplies it.
- Rounded corners and the focus border come from a third-party Cinnamon extension, and it replaces the stock window shadows.

## Optional: emulate a grid (untested)

If you want `Shift+Super+scroll` to move vertically, you can treat the workspace list as a grid in a script. For example, with 9 workspaces in 3 columns, horizontal movement is ±1 and vertical movement is ±3. Create `~/.local/bin/area.sh`:

```bash
#!/bin/bash
# Usage: area.sh h|v 1|-1 [mover]
COLS=3   # number of columns in the grid

dir="$1"; step="$2"; move="$3"
cur=$(xdotool get_desktop)
total=$(xdotool get_num_desktops)
rows=$(( total / COLS ))
row=$(( cur / COLS ))
col=$(( cur % COLS ))

if [ "$dir" = "h" ]; then
  col=$(( (col + step + COLS) % COLS ))
else
  row=$(( (row + step + rows) % rows ))
fi
new=$(( row * COLS + col ))

if [ "$move" = "mover" ]; then
  w=$(xdotool getactivewindow)
  xdotool set_desktop_for_window "$w" "$new"
  sleep 0.05
  xdotool set_desktop "$new"
  sleep 0.05
  xdotool windowactivate "$w"
else
  xdotool set_desktop "$new"
fi
```

Then bind it in `~/.xbindkeysrc`, for example `Shift + Mod4 + b:5` → `area.sh v 1`, and `Control + Shift + Mod4 + b:5` → `area.sh v 1 mover`. Make the total number of workspaces a multiple of `COLS`, otherwise the leftover workspaces are unreachable. This extra is optional and not part of the tested core setup.

## Optional: CopyQ instead of Clipman

If you need images, rich text, or scripting in the clipboard history, CopyQ is the heavier but more capable alternative. It pulls Qt/KF5 dependencies and opens a full window instead of a small search dialog.

```bash
sudo apt install copyq
```

Start `copyq` and add it to **Startup Applications**, then replace the Clipman binding in `~/.xbindkeysrc` with:

```
"copyq toggle"
  Mod4 + v
```

Reload with `killall xbindkeys && xbindkeys`. Disable CopyQ's own global shortcut for the same action, otherwise both handlers may fire. CopyQ's clipboard data is also stored unencrypted.

## Credits

Inspired by [niri](https://github.com/YaLTeR/niri) and the Linux rice community.

The `_MOTIF_WM_HINTS` title bar trick comes from [Bonnie Simon's post](https://bonniesimon.in/blog/remove-application-title-bar-in-linux-mint-cinnamon). Rounded corners and the focus border use the Rounded Corners extension from Cinnamon Spices.

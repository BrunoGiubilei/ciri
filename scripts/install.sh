#!/usr/bin/env bash
#
# Ciri — Automated installer for niri-style workflow on Cinnamon (Linux Mint, X11)
#
# This script applies the complete setup described in Ciri.md:
#   - Workspace switching with Super + scroll
#   - Move window with workspace (Ctrl + Super + scroll)
#   - Super + click drag to move/resize windows
#   - Super + Q to close window
#   - Super + V for clipboard history (xfce4-clipman)
#   - Frameless windows (sem-titlebar watcher)
#   - Custom Cinnamon theme (cinnamon.css) + Orchis GTK theme
#
# Run with: ./install.sh
# For unattended install: ./install.sh --yes
#
# Requirements: Linux Mint with Cinnamon on X11

set -euo pipefail

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
UNATTENDED=false

# Parse arguments
for arg in "$@"; do
    case $arg in
        --yes|-y) UNATTENDED=true ;;
        --help|-h)
            echo "Usage: $0 [--yes] [--help]"
            echo "  --yes, -y    Run without confirmation prompts"
            echo "  --help, -h   Show this help"
            exit 0
            ;;
        *) echo "Unknown option: $arg"; exit 1 ;;
    esac
done

# Helper functions
log_info() { echo -e "${BLUE}[INFO]${NC} $*"; }
log_ok() { echo -e "${GREEN}[OK]${NC} $*"; }
log_warn() { echo -e "${YELLOW}[WARN]${NC} $*"; }
log_error() { echo -e "${RED}[ERROR]${NC} $*"; }

# Track changes for summary
CHANGES_MADE=()
CHECKS_PASSED=()

confirm() {
    if [[ "$UNATTENDED" == true ]]; then
        return 0
    fi
    local prompt="${1:-Continue?}"
    read -rp "$prompt [y/N] " reply
    [[ "$reply" =~ ^[Yy]$ ]]
}

# Check if a gsettings value matches expected
check_gsettings() {
    local schema="$1" key="$2" expected="$3"
    local current
    current=$(gsettings get "$schema" "$key" 2>/dev/null || echo "")
    [[ "$current" == "$expected" ]]
}

# Set gsetting only if different
set_gsettings_if_needed() {
    local schema="$1" key="$2" expected="$3" description="$4"
    if check_gsettings "$schema" "$key" "$expected"; then
        CHECKS_PASSED+=("$description")
        return 0
    fi
    gsettings set "$schema" "$key" "$expected"
    CHANGES_MADE+=("$description")
    return 1
}

# Check if file exists and has expected content (simplified: just existence for now)
check_file_exists() {
    local file="$1" description="$2"
    if [[ -f "$file" ]]; then
        CHECKS_PASSED+=("$description")
        return 0
    fi
    return 1
}

# Check if command exists
check_command() {
    local cmd="$1" description="$2"
    if command -v "$cmd" >/dev/null 2>&1; then
        CHECKS_PASSED+=("$description")
        return 0
    fi
    return 1
}

# Check if autostart file exists
check_autostart() {
    local name="$1" description="$2"
    local file="$HOME/.config/autostart/$name.desktop"
    if [[ -f "$file" ]]; then
        CHECKS_PASSED+=("$description")
        return 0
    fi
    return 1
}

check_environment() {
    log_info "Checking environment..."

    # Check Linux Mint
    if ! grep -qi "linux mint" /etc/os-release 2>/dev/null; then
        log_warn "This script is designed for Linux Mint. Proceed anyway?"
        confirm || exit 1
    fi

    # Check Cinnamon
    if [[ "${XDG_CURRENT_DESKTOP:-}" != *"Cinnamon"* && "${DESKTOP_SESSION:-}" != *"cinnamon"* ]]; then
        log_warn "Cinnamon desktop not detected. Proceed anyway?"
        confirm || exit 1
    fi

    # Check X11
    if [[ "${XDG_SESSION_TYPE:-}" != "x11" ]]; then
        log_error "Wayland session detected. This setup requires X11."
        log_error "Log out, select 'Cinnamon (X11)' at the login screen, and log in again."
        exit 1
    fi

    log_ok "Environment checks passed (Linux Mint, Cinnamon, X11)"
}

install_packages() {
    log_info "Checking and installing required packages..."

    local packages=(
        xbindkeys
        xdotool
        xfce4-clipman
        x11-utils
        util-linux
        git
        sassc
        libglib2.0-dev-bin
        libxml2-utils
        python3-pyqt6
    )

    local to_install=()
    for pkg in "${packages[@]}"; do
        if dpkg -l "$pkg" 2>/dev/null | grep -q "^ii"; then
            CHECKS_PASSED+=("Package: $pkg")
        else
            to_install+=("$pkg")
        fi
    done

    if [[ ${#to_install[@]} -gt 0 ]]; then
        sudo apt update
        sudo apt install -y "${to_install[@]}"
        CHANGES_MADE+=("Installed packages: ${to_install[*]}")
    else
        log_ok "All required packages already installed"
    fi
}

create_window_move_script() {
    log_info "Checking window move script..."

    local script_path="$HOME/.local/bin/move-window-workspace.sh"
    mkdir -p "$HOME/.local/bin"

    if [[ -f "$script_path" && -x "$script_path" ]]; then
        CHECKS_PASSED+=("Window move script exists and is executable")
        return 0
    fi

    cat > "$script_path" <<'EOF'
#!/usr/bin/env bash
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
EOF

    chmod +x "$script_path"
    CHANGES_MADE+=("Created window move script: $script_path")
}

configure_xbindkeys() {
    log_info "Checking xbindkeys configuration..."

    local xbindkeysrc="$HOME/.xbindkeysrc"
    local expected_content
    expected_content=$(cat <<'EOF'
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

# Super + V: open clipboard history
"xfce4-clipman-history"
  Mod4 + v

# Super + X: open Catppuccin Mocha Power Menu
"$HOME/.local/bin/cinnamon-powermenu"
  Mod4 + x
EOF
)

    if [[ -f "$xbindkeysrc" ]] && diff -u <(echo "$expected_content") "$xbindkeysrc" >/dev/null 2>&1; then
        CHECKS_PASSED+=("xbindkeys configuration matches expected")
    else
        echo "$expected_content" > "$xbindkeysrc"
        CHANGES_MADE+=("Updated xbindkeys configuration")
    fi

    # Reload xbindkeys if running
    if pgrep -x xbindkeys >/dev/null; then
        killall xbindkeys && xbindkeys
        log_ok "xbindkeys reloaded"
    else
        xbindkeys
        log_ok "xbindkeys started"
    fi
}

setup_xbindkeys_autostart() {
    log_info "Checking xbindkeys autostart..."

    local autostart_file="$HOME/.config/autostart/xbindkeys.desktop"
    local expected_content
    expected_content=$(cat <<EOF
[Desktop Entry]
Type=Application
Name=xbindkeys
Comment=Keyboard shortcut daemon
Exec=xbindkeys
X-GNOME-Autostart-enabled=true
NoDisplay=true
EOF
)

    mkdir -p "$HOME/.config/autostart"

    if [[ -f "$autostart_file" ]] && diff -u <(echo "$expected_content") "$autostart_file" >/dev/null 2>&1; then
        CHECKS_PASSED+=("xbindkeys autostart configured")
    else
        echo "$expected_content" > "$autostart_file"
        CHANGES_MADE+=("Created/updated xbindkeys autostart")
    fi
}

configure_cinnamon_shortcuts() {
    log_info "Checking Cinnamon shortcuts and mouse behavior..."

    set_gsettings_if_needed \
        org.cinnamon.desktop.keybindings.wm \
        close \
        "['<Alt>F4', '<Super>q']" \
        "Super+Q close window (keeps Alt+F4)"

    set_gsettings_if_needed \
        org.cinnamon.desktop.wm.preferences \
        mouse-button-modifier \
        "'<Super>'" \
        "Super+click to move window"

    set_gsettings_if_needed \
        org.cinnamon.desktop.wm.preferences \
        resize-with-right-button \
        "true" \
        "Super+right-click to resize window"
}

configure_clipman() {
    log_info "Checking xfce4-clipman configuration..."

    # Start clipman daemon if not running (the panel applet also starts it on login)
    if ! pgrep -x xfce4-clipman >/dev/null; then
        xfce4-clipman &
        sleep 1
        CHANGES_MADE+=("Started clipman daemon")
    else
        CHECKS_PASSED+=("Clipman daemon running")
    fi

    # Check and set paste-on-activate
    local paste_val
    paste_val=$(xfconf-query -c xfce4-panel -p /plugins/clipman/tweaks/paste-on-activate 2>/dev/null || echo "")
    if [[ "$paste_val" == "1" ]]; then
        CHECKS_PASSED+=("Clipman paste-on-activate enabled")
    else
        xfconf-query -c xfce4-panel -p /plugins/clipman/tweaks/paste-on-activate -n -t uint -s 1 2>/dev/null || \
        xfconf-query -c xfce4-panel -p /plugins/clipman/tweaks/paste-on-activate -s 1
        CHANGES_MADE+=("Enabled clipman paste-on-activate")
    fi

    # Check and set history size
    local history_val
    history_val=$(xfconf-query -c xfce4-panel -p /plugins/clipman/settings/max-texts-in-history 2>/dev/null || echo "")
    if [[ "$history_val" == "100" ]]; then
        CHECKS_PASSED+=("Clipman history size = 100")
    else
        xfconf-query -c xfce4-panel -p /plugins/clipman/settings/max-texts-in-history -n -t uint -s 100 2>/dev/null || \
        xfconf-query -c xfce4-panel -p /plugins/clipman/settings/max-texts-in-history -s 100
        CHANGES_MADE+=("Set clipman history size to 100")
    fi

    # Remove any old autostart file (the panel applet handles autostart)
    if [[ -f "$HOME/.config/autostart/xfce4-clipman.desktop" ]]; then
        rm -f "$HOME/.config/autostart/xfce4-clipman.desktop"
        CHANGES_MADE+=("Removed obsolete clipman autostart (panel applet handles it)")
    else
        CHECKS_PASSED+=("No obsolete clipman autostart file")
    fi
}

install_sem_titlebar() {
    log_info "Checking sem-titlebar (frameless windows watcher)..."

    local bin_path="$HOME/.local/bin/sem-titlebar"
    local autostart_file="${XDG_CONFIG_HOME:-$HOME/.config}/autostart/sem-titlebar.desktop"
    local expected_script
    expected_script=$(cat <<'SCRIPTEOF'
#!/usr/bin/env bash
#
# sem-titlebar — remove the title bar of ALL windows (Cinnamon / X11)
#
# Usage:
#   sem-titlebar --install     copy to ~/.local/bin and start on every login
#   sem-titlebar --uninstall   remove the autostart entry and the script
#   sem-titlebar --restore     give the title bar back to the open windows
#   sem-titlebar               run in the foreground (useful for testing)
#
# How it works: it watches the window manager's client list (_NET_CLIENT_LIST)
# and applies the _MOTIF_WM_HINTS hint to every new window.
#
# Dependencies: xprop (package x11-utils) and flock (util-linux).

set -u

HINT_OFF='0x2, 0x0, 0x2, 0x0, 0x0'   # no decoration
HINT_ON='0x2, 0x0, 0x1, 0x0, 0x0'    # with decoration

# Window classes (WM_CLASS) that keep their title bar. Example: ( "zen" )
EXCLUDE_CLASSES=( "zen" "com.github.johnfactotum.Foliate" )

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
  cat > "$DESKTOP_FILE" <<EODESK
[Desktop Entry]
Type=Application
Name=No title bar
Comment=Remove the title bar of all windows
Exec=$BIN_PATH
X-GNOME-Autostart-enabled=true
NoDisplay=true
EODESK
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
SCRIPTEOF
)

    mkdir -p "$HOME/.local/bin"
    mkdir -p "${XDG_CONFIG_HOME:-$HOME/.config}/autostart"

    local script_changed=false
    local autostart_changed=false

    # Check script
    if [[ -f "$bin_path" && -x "$bin_path" ]] && diff -u <(echo "$expected_script") "$bin_path" >/dev/null 2>&1; then
        CHECKS_PASSED+=("sem-titlebar script up to date")
    else
        echo "$expected_script" > "$bin_path"
        chmod +x "$bin_path"
        script_changed=true
        CHANGES_MADE+=("Updated sem-titlebar script")
    fi

    # Check autostart
    local expected_autostart
    expected_autostart=$(cat <<EOF
[Desktop Entry]
Type=Application
Name=No title bar
Comment=Remove the title bar of all windows
Exec=$bin_path
X-GNOME-Autostart-enabled=true
NoDisplay=true
EOF
)
    if [[ -f "$autostart_file" ]] && diff -u <(echo "$expected_autostart") "$autostart_file" >/dev/null 2>&1; then
        CHECKS_PASSED+=("sem-titlebar autostart configured")
    else
        echo "$expected_autostart" > "$autostart_file"
        autostart_changed=true
        CHANGES_MADE+=("Updated sem-titlebar autostart")
    fi

    # Run --install if anything changed or if not running
    if [[ "$script_changed" == true || "$autostart_changed" == true ]] || ! pgrep -u "$USER" -f "$bin_path" >/dev/null; then
        "$bin_path" --install
        if [[ "$script_changed" == false && "$autostart_changed" == false ]]; then
            CHANGES_MADE+=("Restarted sem-titlebar daemon")
        fi
    else
        CHECKS_PASSED+=("sem-titlebar daemon running")
    fi
}

install_orchis_theme() {
    log_info "Checking Orchis GTK theme..."

    local theme_dir="$HOME/.local/share/themes/Orchis-Purple-Dark"
    local gtk_theme_current
    gtk_theme_current=$(gsettings get org.cinnamon.desktop.interface gtk-theme 2>/dev/null | tr -d "'")
    local cinnamon_theme_current
    cinnamon_theme_current=$(gsettings get org.cinnamon.theme name 2>/dev/null | tr -d "'")

    if [[ -d "$theme_dir" && "$gtk_theme_current" == "Orchis-Purple-Dark" && "$cinnamon_theme_current" == "Orchis-Purple-Dark" ]]; then
        CHECKS_PASSED+=("Orchis-Purple-Dark theme installed and applied")
        return 0
    fi

    log_info "Installing/updating Orchis GTK theme..."
    git clone --depth=1 https://github.com/vinceliuice/Orchis-theme.git /tmp/Orchis-theme
    cd /tmp/Orchis-theme
    ./install.sh -d "$HOME/.local/share/themes" --theme all --color purple --tweaks "darker"
    cd -
    rm -rf /tmp/Orchis-theme

    # Apply the theme via gsettings
    gsettings set org.cinnamon.desktop.interface gtk-theme "Orchis-Purple-Dark"
    gsettings set org.cinnamon.theme name "Orchis-Purple-Dark"

    CHANGES_MADE+=("Installed/updated Orchis-Purple-Dark theme")
}

apply_cinnamon_css() {
    log_info "Checking custom Cinnamon theme (cinnamon.css)..."

    local theme_dir="$HOME/.local/share/themes/Orchis-Purple-Dark/cinnamon"
    local target_css="$theme_dir/cinnamon.css"
    local source_css="$SCRIPT_DIR/cinnamon.css"

    mkdir -p "$theme_dir"

    if [[ -f "$target_css" ]] && diff -u "$source_css" "$target_css" >/dev/null 2>&1; then
        CHECKS_PASSED+=("Custom cinnamon.css up to date")
    else
        cp "$source_css" "$target_css"
        CHANGES_MADE+=("Updated custom cinnamon.css")
        log_warn "Cinnamon theme changed — restart Cinnamon (Alt+F2, type 'r', Enter) to apply"
    fi
}

install_powermenu() {
    log_info "Checking Catppuccin Mocha Power Menu..."

    local src_script="$SCRIPT_DIR/cinnamon-powermenu.py"
    local bin_path="$HOME/.local/bin/cinnamon-powermenu"

    mkdir -p "$HOME/.local/bin"

    if [[ ! -f "$src_script" ]]; then
        log_error "Power menu source script not found at $src_script"
        return 1
    fi

    cp "$src_script" "$bin_path"
    chmod +x "$bin_path"

    python3 -c "
import subprocess, ast

current = subprocess.check_output(['gsettings', 'get', 'org.cinnamon.desktop.keybindings', 'custom-list']).decode('utf-8').strip()
lst = ast.literal_eval(current.replace('@as', ''))

target_item = None
for item in lst:
    base_path = f'/org/cinnamon/desktop/keybindings/custom-list/{item}/'
    name = subprocess.check_output(['gsettings', 'get', f'org.cinnamon.desktop.keybindings.custom-keybinding:{base_path}', 'name']).decode('utf-8').strip()
    if 'Power Menu' in name:
        target_item = item
        break

if not target_item:
    new_idx = len(lst)
    target_item = f'custom{new_idx}'
    lst.append(target_item)
    subprocess.run(['gsettings', 'set', 'org.cinnamon.desktop.keybindings', 'custom-list', str(lst).replace(\"'\", '\"')])

base_path = f'/org/cinnamon/desktop/keybindings/custom-list/{target_item}/'
subprocess.run(['gsettings', 'set', f'org.cinnamon.desktop.keybindings.custom-keybinding:{base_path}', 'name', 'Catppuccin Power Menu'])
subprocess.run(['gsettings', 'set', f'org.cinnamon.desktop.keybindings.custom-keybinding:{base_path}', 'command', '$HOME/.local/bin/cinnamon-powermenu'])
subprocess.run(['gsettings', 'set', f'org.cinnamon.desktop.keybindings.custom-keybinding:{base_path}', 'binding', \"['<Super>x']\"])
"
    CHANGES_MADE+=("Installed Cinnamon Power Menu and bound to Super+x")
}

print_summary() {
    echo
    echo -e "${GREEN}========================================${NC}"
    echo -e "${GREEN}  Ciri installation complete!${NC}"
    echo -e "${GREEN}========================================${NC}"
    echo

    if [[ ${#CHANGES_MADE[@]} -eq 0 ]]; then
        echo -e "${GREEN}✓ System already fully configured — no changes needed${NC}"
        echo
        echo "All checks passed (${#CHECKS_PASSED[@]} items verified):"
        for check in "${CHECKS_PASSED[@]}"; do
            echo "  ✓ $check"
        done
    else
        echo -e "${YELLOW}Changes made (${#CHANGES_MADE[@]}):${NC}"
        for change in "${CHANGES_MADE[@]}"; do
            echo "  → $change"
        done
        echo
        if [[ ${#CHECKS_PASSED[@]} -gt 0 ]]; then
            echo -e "${GREEN}Checks passed (${#CHECKS_PASSED[@]}):${NC}"
            for check in "${CHECKS_PASSED[@]}"; do
                echo "  ✓ $check"
            done
        fi
    fi

    echo
    echo "Configured features:"
    echo "  • Super + scroll           → Switch workspace"
    echo "  • Ctrl + Super + scroll    → Move window with workspace"
    echo "  • Super + left-drag        → Move window"
    echo "  • Super + right-drag       → Resize window"
    echo "  • Super + Q                → Close window"
    echo "  • Super + V                → Clipboard history (xfce4-clipman)"
    echo "  • Super + X                → Catppuccin Mocha Power Menu"
    echo "  • Frameless windows        → sem-titlebar watcher (autostart enabled)"
    echo "  • Orchis GTK theme         → Purple-Dark variant installed"
    echo "  • Custom Cinnamon CSS      → Applied to Orchis-Purple-Dark (includes panel Material Design tweaks)"
    echo
    echo "Next steps (manual):"
    echo "  1. Change the Menu shortcut from Super to Super+Space:"
    echo "     Right-click menu → Configure → General → Keyboard shortcut → Super+Space"
    echo "  2. Install 'Rounded Corners' extension from Cinnamon Spices:"
    echo "     System Settings → Extensions → Download → Rounded Corners"
    echo "     Enable it, set radius (e.g., 12), focused border color: #cba6f7 (Catppuccin Mauve)"
    echo "  3. For Firefox: disable client-side title bar (Customize toolbar → Title bar → off)"
    echo "  4. Restart Cinnamon to apply theme: Alt+F2 → type 'r' → Enter"
    echo
    echo "sem-titlebar management:"
    echo "  • Uninstall: ~/.local/bin/sem-titlebar --uninstall"
    echo "  • Restore title bars now: ~/.local/bin/sem-titlebar --restore"
    echo
    log_info "Enjoy your niri-style workflow on Cinnamon!"
}

main() {
    echo -e "${BLUE}"
    echo "  _____ "
    echo " |_   _|__  __ _ _ __  _ __  _   _ "
    echo "   | |/ _ \/ _\` | '_ \| '_ \| | | |"
    echo "   | |  __/ (_| | |_) | |_) | |_| |"
    echo "   |_|\___|\__,_| .__/| .__/ \__, |"
    echo "               |_|   |_|    |___/ "
    echo -e "${NC}"
    echo "Ciri — niri-style workflow for Cinnamon (Linux Mint, X11)"
    echo

    check_environment

    if ! confirm "Proceed with installation?"; then
        echo "Aborted."
        exit 0
    fi

    install_packages
    create_window_move_script
    configure_xbindkeys
    setup_xbindkeys_autostart
    configure_cinnamon_shortcuts
    configure_clipman
    install_sem_titlebar
    install_orchis_theme
    apply_cinnamon_css
    install_powermenu

    print_summary
}

main "$@"
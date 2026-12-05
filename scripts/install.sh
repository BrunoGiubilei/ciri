#!/usr/bin/env bash
#
# Ciri — Automated installer for niri-style workflow on Cinnamon (Linux Mint, X11)
#
# This script applies the complete setup described in README.md:
#   - Workspace switching with Super + scroll
#   - Move window with workspace (Ctrl + Super + scroll)
#   - Super + click drag to move/resize windows
#   - Super + Q to close window
#   - Super + V for clipboard history (xfce4-clipman)
#   - Frameless windows (sem-titlebar watcher)
#   - Custom Cinnamon theme (cinnamon.css) + Orchis GTK theme
#   - Catppuccin Mocha power menu (Super + X)
#
# Run with: ./install.sh
# For unattended install: ./install.sh --yes
# To preview changes without touching the system: ./install.sh --dry-run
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
DRY_RUN=false

usage() {
    echo "Usage: $0 [--yes] [--dry-run] [--help]"
    echo "  --yes, -y      Run without confirmation prompts"
    echo "  --dry-run, -n  Show what would change without touching the system"
    echo "  --help, -h     Show this help"
}

# Parse arguments
for arg in "$@"; do
    case $arg in
        --yes|-y) UNATTENDED=true ;;
        --dry-run|-n) DRY_RUN=true ;;
        --help|-h) usage; exit 0 ;;
        *) echo "Unknown option: $arg"; usage; exit 1 ;;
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

# Where to keep backups of user files/settings before changing them
STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/ciri"
BACKUP_DIR="$STATE_DIR/backup"

# Internationalization
load_translations() {
    local lang="${LANG:-${LC_ALL:-${LC_MESSAGES:-}}}"
    lang="${lang%%_*}"
    lang="${lang,,}"  # lowercase

    local project_root="$(dirname "$SCRIPT_DIR")"
    local locale_file="$project_root/locales/${lang}.sh"

    if [[ -f "$locale_file" ]]; then
        source "$locale_file"
    elif [[ -f "$project_root/locales/en.sh" ]]; then
        source "$project_root/locales/en.sh"
    else
        # Hardcoded fallback (Portuguese - current behavior)
        ROFI_DISPLAY_NAME="Aplicativos"
        ROFI_PLACEHOLDER="pesquisar…"
        POWERMENU_LOGOUT="Encerrar Sessão"
    fi
}

# Load translations early so they're available to all functions
load_translations

confirm() {
    if [[ "$UNATTENDED" == true ]]; then
        return 0
    fi
    local prompt="${1:-Continue?}"
    read -rp "$prompt [y/N] " reply
    [[ "$reply" =~ ^[Yy]$ ]]
}

# Copy a file out of the way before modifying it
backup_file() {
    local file="$1"
    [[ -e "$file" ]] || return 0
    [[ "$DRY_RUN" == true ]] && return 0

    mkdir -p "$BACKUP_DIR"
    local stamp dest
    stamp="$(date +%Y%m%d-%H%M%S)"
    dest="$BACKUP_DIR/$(basename "$file").$stamp.bak"
    cp -a -- "$file" "$dest"
    log_info "Backup saved: $dest"
}

# Dump the current dconf database so gsettings changes can be reverted
backup_dconf() {
    command -v dconf >/dev/null 2>&1 || return 0
    [[ "$DRY_RUN" == true ]] && return 0

    mkdir -p "$BACKUP_DIR"
    local dest
    dest="$BACKUP_DIR/dconf.$(date +%Y%m%d-%H%M%S).dump"
    if dconf dump / > "$dest" 2>/dev/null; then
        log_info "Backup saved: $dest"
    else
        rm -f "$dest"
        log_warn "Could not back up dconf settings"
    fi
}

# Detect the session type. An empty XDG_SESSION_TYPE (common when running
# through sudo -u) must NOT be treated as Wayland.
detect_session_type() {
    if [[ -n "${XDG_SESSION_TYPE:-}" ]]; then
        printf '%s\n' "$XDG_SESSION_TYPE"
    elif [[ -n "${WAYLAND_DISPLAY:-}" ]]; then
        printf 'wayland\n'
    elif [[ -n "${DISPLAY:-}" ]]; then
        printf 'x11\n'
    elif command -v loginctl >/dev/null 2>&1 && [[ -n "${XDG_SESSION_ID:-}" ]]; then
        loginctl show-session "$XDG_SESSION_ID" -p Type 2>/dev/null | cut -d= -f2
    fi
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
    if [[ "$DRY_RUN" == true ]]; then
        CHANGES_MADE+=("[dry-run] $description")
        return 0
    fi
    gsettings set "$schema" "$key" "$expected"
    CHANGES_MADE+=("$description")
    return 0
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

    # Check X11 (an empty XDG_SESSION_TYPE is not Wayland)
    local session_type
    session_type="$(detect_session_type)"

    if [[ "$session_type" == "wayland" ]]; then
        log_error "Wayland session detected. This setup requires X11."
        log_error "Log out, select 'Cinnamon (X11)' at the login screen, and log in again."
        exit 1
    fi

    if [[ -z "${DISPLAY:-}" ]]; then
        log_error "No X11 display found: DISPLAY is not set."
        log_error "Run the installer from a terminal inside the Cinnamon (X11) session."
        log_error "When using 'sudo -u', pass DISPLAY, XAUTHORITY and DBUS_SESSION_BUS_ADDRESS."
        exit 1
    fi

    if [[ "$session_type" != "x11" ]]; then
        log_warn "Could not detect the session type; DISPLAY is set, assuming X11."
    fi

    # gsettings needs a working DBus session (missing DBUS/XDG_RUNTIME_DIR under sudo)
    if ! command -v gsettings >/dev/null 2>&1 || \
       ! gsettings get org.cinnamon.desktop.interface gtk-theme >/dev/null 2>&1; then
        log_error "Cannot reach the Cinnamon settings daemon (gsettings failed)."
        log_error "DBUS_SESSION_BUS_ADDRESS/XDG_RUNTIME_DIR are probably missing."
        log_error "Run the installer from a terminal inside the graphical session."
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
        rofi
    )

    local to_install=()
    for pkg in "${packages[@]}"; do
        if dpkg -l "$pkg" 2>/dev/null | grep -q "^ii"; then
            CHECKS_PASSED+=("Package: $pkg")
        else
            to_install+=("$pkg")
        fi
    done

    if [[ ${#to_install[@]} -eq 0 ]]; then
        log_ok "All required packages already installed"
    elif [[ "$DRY_RUN" == true ]]; then
        log_warn "Would install: ${to_install[*]}"
        CHANGES_MADE+=("[dry-run] Install packages: ${to_install[*]}")
    else
        sudo apt update
        sudo apt install -y "${to_install[@]}"
        CHANGES_MADE+=("Installed packages: ${to_install[*]}")
    fi
}

configure_rofi() {
    log_info "Checking Rofi configuration..."

    local rofi_dir="${XDG_CONFIG_HOME:-$HOME/.config}/rofi"
    local config_file="$rofi_dir/config.rasi"

    local expected_config
    expected_config=$(cat <<EOF
@theme "catppuccin-default"

window {
    width: 400px;
    height: 400px;
    border-radius: 20px;
}

inputbar {
    border-radius: 20px;
}

element {
    border-radius: 20px;
    padding: 8px 12px;
}

configuration {
    show-icons: true;
    icon-theme: "Papirus-Dark";
    drun {
        display-name: "${ROFI_DISPLAY_NAME}";
        display-format: "{icon} {name}";
    }
}

entry {
    placeholder: "${ROFI_PLACEHOLDER}";
}
EOF
)

    if [[ -f "$config_file" ]] && diff -u <(echo "$expected_config") "$config_file" >/dev/null 2>&1; then
        CHECKS_PASSED+=("Rofi configuration matches expected")
    elif [[ "$DRY_RUN" == true ]]; then
        CHANGES_MADE+=("[dry-run] Update Rofi configuration ($config_file)")
    else
        mkdir -p "$rofi_dir"
        backup_file "$config_file"
        echo "$expected_config" > "$config_file"
        CHANGES_MADE+=("Updated Rofi configuration")
    fi
}

create_window_move_script() {
    log_info "Checking window move script..."

    local script_path="$HOME/.local/bin/move-window-workspace.sh"
    local expected_script
    expected_script=$(cat <<'EOF'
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
)

    if [[ -f "$script_path" && -x "$script_path" ]] && \
       diff -u <(echo "$expected_script") "$script_path" >/dev/null 2>&1; then
        CHECKS_PASSED+=("Window move script up to date")
        return 0
    fi

    if [[ "$DRY_RUN" == true ]]; then
        CHANGES_MADE+=("[dry-run] Create/update window move script: $script_path")
        return 0
    fi

    mkdir -p "$HOME/.local/bin"
    echo "$expected_script" > "$script_path"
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

# Super + D: open rofi application launcher
"rofi -show drun"
  Mod4 + d

# Super + X is handled by Cinnamon's own custom keybinding (see install_powermenu)
EOF
)

    if [[ -f "$xbindkeysrc" ]] && \
       diff -u <(echo "$expected_content") "$xbindkeysrc" >/dev/null 2>&1; then
        CHECKS_PASSED+=("xbindkeys configuration matches expected")
    elif [[ "$DRY_RUN" == true ]]; then
        CHANGES_MADE+=("[dry-run] Update xbindkeys configuration ($xbindkeysrc)")
    else
        backup_file "$xbindkeysrc"
        echo "$expected_content" > "$xbindkeysrc"
        CHANGES_MADE+=("Updated xbindkeys configuration")
    fi

    if [[ "$DRY_RUN" == true ]]; then
        return 0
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

    if [[ -f "$autostart_file" ]] && \
       diff -u <(echo "$expected_content") "$autostart_file" >/dev/null 2>&1; then
        CHECKS_PASSED+=("xbindkeys autostart configured")
    elif [[ "$DRY_RUN" == true ]]; then
        CHANGES_MADE+=("[dry-run] Create/update xbindkeys autostart")
    else
        mkdir -p "$HOME/.config/autostart"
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

    # Start clipman daemon if not running
    if pgrep -x xfce4-clipman >/dev/null; then
        CHECKS_PASSED+=("Clipman daemon running")
    elif [[ "$DRY_RUN" == true ]]; then
        CHANGES_MADE+=("[dry-run] Start clipman daemon")
    else
        xfce4-clipman &
        sleep 1
        CHANGES_MADE+=("Started clipman daemon")
    fi

    if ! command -v xfconf-query >/dev/null 2>&1; then
        log_warn "xfconf-query not found (xfce4-clipman not installed yet); skipping settings"
        return 0
    fi

    # Check and set paste-on-activate
    local paste_val
    paste_val=$(xfconf-query -c xfce4-panel -p /plugins/clipman/tweaks/paste-on-activate 2>/dev/null || echo "")
    if [[ "$paste_val" == "1" ]]; then
        CHECKS_PASSED+=("Clipman paste-on-activate enabled")
    elif [[ "$DRY_RUN" == true ]]; then
        CHANGES_MADE+=("[dry-run] Enable clipman paste-on-activate")
    elif xfconf-query -c xfce4-panel -p /plugins/clipman/tweaks/paste-on-activate -n -t uint -s 1 2>/dev/null || \
         xfconf-query -c xfce4-panel -p /plugins/clipman/tweaks/paste-on-activate -s 1 2>/dev/null; then
        CHANGES_MADE+=("Enabled clipman paste-on-activate")
    else
        log_warn "Could not enable clipman paste-on-activate (set it in xfce4-clipman-settings)"
    fi

    # Check and set history size
    local history_val
    history_val=$(xfconf-query -c xfce4-panel -p /plugins/clipman/settings/max-texts-in-history 2>/dev/null || echo "")
    if [[ "$history_val" == "100" ]]; then
        CHECKS_PASSED+=("Clipman history size = 100")
    elif [[ "$DRY_RUN" == true ]]; then
        CHANGES_MADE+=("[dry-run] Set clipman history size to 100")
    elif xfconf-query -c xfce4-panel -p /plugins/clipman/settings/max-texts-in-history -n -t uint -s 100 2>/dev/null || \
         xfconf-query -c xfce4-panel -p /plugins/clipman/settings/max-texts-in-history -s 100 2>/dev/null; then
        CHANGES_MADE+=("Set clipman history size to 100")
    else
        log_warn "Could not set clipman history size (set it in xfce4-clipman-settings)"
    fi

    # Autostart: the packaged entry has Hidden=true on Cinnamon, so clipman does
    # not start on login unless there is an override or our own entry.
    local autostart_file="$HOME/.config/autostart/xfce4-clipman.desktop"
    local plugin_override="$HOME/.config/autostart/xfce4-clipman-plugin-autostart.desktop"

    if [[ -f "$plugin_override" ]] && ! grep -qE '^Hidden=true' "$plugin_override"; then
        CHECKS_PASSED+=("Clipman autostart configured (system override)")
        return 0
    fi

    local expected_autostart
    expected_autostart=$(cat <<EOF
[Desktop Entry]
Type=Application
Name=Clipman
Comment=Clipboard manager
Exec=xfce4-clipman
X-GNOME-Autostart-enabled=true
NoDisplay=true
EOF
)

    if [[ -f "$autostart_file" ]] && \
       diff -u <(echo "$expected_autostart") "$autostart_file" >/dev/null 2>&1; then
        CHECKS_PASSED+=("Clipman autostart configured")
    elif [[ "$DRY_RUN" == true ]]; then
        CHANGES_MADE+=("[dry-run] Create Clipman autostart entry")
    else
        mkdir -p "$HOME/.config/autostart"
        echo "$expected_autostart" > "$autostart_file"
        CHANGES_MADE+=("Created Clipman autostart entry")
    fi
}

install_sem_titlebar() {
    log_info "Checking sem-titlebar (frameless windows watcher)..."

    local src_script="$SCRIPT_DIR/sem-titlebar.sh"
    local bin_path="$HOME/.local/bin/sem-titlebar"
    local autostart_file="${XDG_CONFIG_HOME:-$HOME/.config}/autostart/sem-titlebar.desktop"

    if [[ ! -f "$src_script" ]]; then
        log_error "sem-titlebar source not found at $src_script"
        return 1
    fi

    local script_changed=false
    local autostart_changed=false

    # Check script
    if [[ -f "$bin_path" ]] && diff -q "$src_script" "$bin_path" >/dev/null 2>&1; then
        CHECKS_PASSED+=("sem-titlebar script up to date")
    elif [[ "$DRY_RUN" == true ]]; then
        CHANGES_MADE+=("[dry-run] Update sem-titlebar script")
        script_changed=true
    else
        mkdir -p "$HOME/.local/bin"
        install -m 755 "$src_script" "$bin_path"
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
    if [[ -f "$autostart_file" ]] && \
       diff -u <(echo "$expected_autostart") "$autostart_file" >/dev/null 2>&1; then
        CHECKS_PASSED+=("sem-titlebar autostart configured")
    elif [[ "$DRY_RUN" == true ]]; then
        CHANGES_MADE+=("[dry-run] Update sem-titlebar autostart")
        autostart_changed=true
    else
        mkdir -p "${XDG_CONFIG_HOME:-$HOME/.config}/autostart"
        echo "$expected_autostart" > "$autostart_file"
        autostart_changed=true
        CHANGES_MADE+=("Updated sem-titlebar autostart")
    fi

    # Start it if anything changed or if it is not running
    if [[ "$DRY_RUN" == true ]]; then
        if [[ "$script_changed" == true || "$autostart_changed" == true ]] || \
           ! pgrep -u "$USER" -f "$bin_path" >/dev/null; then
            CHANGES_MADE+=("[dry-run] Start/restart sem-titlebar daemon")
        else
            CHECKS_PASSED+=("sem-titlebar daemon running")
        fi
    elif [[ "$script_changed" == true || "$autostart_changed" == true ]] || \
         ! pgrep -u "$USER" -f "$bin_path" >/dev/null; then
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

    if [[ ! -d "$theme_dir" ]]; then
        if [[ "$DRY_RUN" == true ]]; then
            CHANGES_MADE+=("[dry-run] Install Orchis-Purple-Dark GTK/Cinnamon theme")
        else
            log_info "Installing Orchis GTK theme (Orchis-Purple-Dark)..."
            local tmp_dir
            tmp_dir="$(mktemp -d "${TMPDIR:-/tmp}/ciri-orchis.XXXXXX")"

            if ! git clone --depth=1 https://github.com/vinceliuice/Orchis-theme.git \
                 "$tmp_dir/theme" >/dev/null 2>&1; then
                rm -rf "$tmp_dir"
                log_warn "Could not clone Orchis-theme (offline?). Skipping the GTK theme."
                return 0
            fi

            if ! "$tmp_dir/theme/install.sh" -d "$HOME/.local/share/themes" -t purple -c dark; then
                rm -rf "$tmp_dir"
                log_warn "Orchis theme installation failed. Skipping the GTK theme."
                return 0
            fi

            rm -rf "$tmp_dir"
            CHANGES_MADE+=("Installed Orchis-Purple-Dark theme")
        fi
    else
        CHECKS_PASSED+=("Orchis-Purple-Dark theme files present")
    fi

    if [[ "$DRY_RUN" == true && ! -d "$theme_dir" ]]; then
        CHANGES_MADE+=("[dry-run] Apply Orchis-Purple-Dark GTK/Cinnamon theme")
        return 0
    fi

    set_gsettings_if_needed \
        org.cinnamon.desktop.interface \
        gtk-theme \
        "'Orchis-Purple-Dark'" \
        "Applied Orchis-Purple-Dark GTK theme"

    set_gsettings_if_needed \
        org.cinnamon.theme \
        name \
        "'Orchis-Purple-Dark'" \
        "Applied Orchis-Purple-Dark Cinnamon theme"
}

apply_cinnamon_css() {
    log_info "Checking custom Cinnamon theme (cinnamon.css)..."

    local theme_root="$HOME/.local/share/themes/Orchis-Purple-Dark"
    local theme_dir="$theme_root/cinnamon"
    local target_css="$theme_dir/cinnamon.css"
    local source_css="$SCRIPT_DIR/cinnamon.css"

    if [[ ! -f "$source_css" ]]; then
        log_error "cinnamon.css not found at $source_css"
        return 1
    fi

    if [[ ! -d "$theme_root" ]]; then
        log_warn "Orchis-Purple-Dark is not installed; skipping the Cinnamon shell CSS."
        return 0
    fi

    if [[ -f "$target_css" ]] && diff -q "$source_css" "$target_css" >/dev/null 2>&1; then
        CHECKS_PASSED+=("Custom cinnamon.css up to date")
    elif [[ "$DRY_RUN" == true ]]; then
        CHANGES_MADE+=("[dry-run] Update custom cinnamon.css")
    else
        mkdir -p "$theme_dir"
        cp "$source_css" "$target_css"
        CHANGES_MADE+=("Updated custom cinnamon.css")
        log_warn "Cinnamon theme changed — restart Cinnamon (Alt+F2, type 'r', Enter) to apply"
    fi
}

install_powermenu() {
    log_info "Checking Catppuccin Mocha Power Menu..."

    local src_script="$SCRIPT_DIR/cinnamon-powermenu.py"
    local bin_path="$HOME/.local/bin/cinnamon-powermenu"

    if [[ ! -f "$src_script" ]]; then
        log_error "Power menu source script not found at $src_script"
        return 1
    fi

    if [[ -f "$bin_path" ]] && diff -q "$src_script" "$bin_path" >/dev/null 2>&1; then
        CHECKS_PASSED+=("Power menu script up to date")
    elif [[ "$DRY_RUN" == true ]]; then
        CHANGES_MADE+=("[dry-run] Install power menu script: $bin_path")
    else
        mkdir -p "$HOME/.local/bin"
        install -m 755 "$src_script" "$bin_path"
        CHANGES_MADE+=("Installed power menu script: $bin_path")
    fi

    local result
    if ! result=$(CIRI_DRY_RUN="$DRY_RUN" python3 - <<'PY'
import ast
import os
import subprocess

SCHEMA = "org.cinnamon.desktop.keybindings"
DRY = os.environ.get("CIRI_DRY_RUN") == "true"
COMMAND = os.path.join(os.environ["HOME"], ".local", "bin", "cinnamon-powermenu")


def gget(schema, key):
    return subprocess.check_output(["gsettings", "get", schema, key]).decode().strip()


def gset(schema, key, value):
    if not DRY:
        subprocess.run(["gsettings", "set", schema, key, value], check=True)


def same(schema, key, expected):
    return gget(schema, key) == expected


changed = False

raw = gget(SCHEMA, "custom-list").replace("@as", "").strip()
lst = ast.literal_eval(raw)

target = None
for item in lst:
    base = f"/org/cinnamon/desktop/keybindings/custom-list/{item}/"
    name = gget(f"org.cinnamon.desktop.keybindings.custom-keybinding:{base}", "name")
    if "Power Menu" in name:
        target = item
        break

if target is None:
    target = f"custom{len(lst)}"
    lst.append(target)
    gset(SCHEMA, "custom-list", str(lst))
    changed = True

base = f"/org/cinnamon/desktop/keybindings/custom-list/{target}/"
schema = f"org.cinnamon.desktop.keybindings.custom-keybinding:{base}"

if not same(schema, "name", "'Catppuccin Power Menu'"):
    gset(schema, "name", "Catppuccin Power Menu")
    changed = True

if not same(schema, "command", f"'{COMMAND}'"):
    gset(schema, "command", COMMAND)
    changed = True

if not same(schema, "binding", "['<Super>x']"):
    gset(schema, "binding", "['<Super>x']")
    changed = True

print("changed" if changed else "unchanged")
PY
    ); then
        log_error "Failed to configure the power menu keybinding"
        return 1
    fi

    if [[ "$result" == "changed" ]]; then
        if [[ "$DRY_RUN" == true ]]; then
            CHANGES_MADE+=("[dry-run] Configure power menu keybinding (Super+X)")
        else
            CHANGES_MADE+=("Configured Cinnamon Power Menu keybinding (Super+X)")
        fi
    else
        CHECKS_PASSED+=("Power menu keybinding configured")
    fi
}

print_summary() {
    echo
    echo -e "${GREEN}========================================${NC}"
    echo -e "${GREEN}  Ciri installation complete!${NC}"
    echo -e "${GREEN}========================================${NC}"
    echo

    if [[ "$DRY_RUN" == true ]]; then
        echo -e "${YELLOW}DRY-RUN: nothing was changed on this system.${NC}"
        echo
    fi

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
    echo "  • Super + D                → Application launcher (Rofi)"
    echo "  • Super + X                → Catppuccin Mocha Power Menu"
    echo "  • Frameless windows        → sem-titlebar watcher (autostart enabled)"
    echo "  • Orchis GTK theme         → Purple-Dark variant installed"
    echo "  • Custom Cinnamon CSS      → Applied to Orchis-Purple-Dark (includes panel Material Design tweaks)"
    echo

    if [[ "$DRY_RUN" != true ]]; then
        echo "Backups of touched files/settings (if any): $BACKUP_DIR"
        echo
    fi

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
    if [[ "$DRY_RUN" == true ]]; then
        echo -e "${YELLOW}(dry-run mode: no changes will be applied)${NC}"
    fi
    echo

    check_environment

    if ! confirm "Proceed with installation?"; then
        echo "Aborted."
        exit 0
    fi

    backup_dconf

    install_packages
    configure_rofi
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

# Allow sourcing the file for tests without running the installer
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    main "$@"
fi

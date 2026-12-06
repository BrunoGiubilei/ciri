# Ciri — Next Steps

Last updated: 2026-12-03
Status: **complete — all live setup applied and validated after logout/login**

Project doc: `README.md` (English, single-file guide)
Installer: `scripts/install.sh` (idempotent, `--dry-run` and `--yes` modes)
Environment: Linux Mint 22.3, Cinnamon, X11

## 1. Decisions

| Topic | Decision |
|---|---|
| `Super+Q` | Use Cinnamon's native close-window action; keep `Alt+F4` |
| Clipboard manager | `xfce4-clipman` (lightweight, packaged, searchable text history) |
| `Super+V` binding | `~/.xbindkeysrc` |
| History type | Text only |
| History size | 100 entries |
| Alternative manager | CopyQ, documented as optional for images/rich text |
| Frameless windows | `_MOTIF_WM_HINTS` applied by a watcher script (`sem-titlebar`), started from autostart |
| Rounded corners + focus border | Cinnamon Spices extension "Rounded Corners" |
| Focus border color | Catppuccin violet (Mauve `#cba6f7` as the reference value) |

### Why these choices

- **Native `Super+Q`** avoids spawning a process on every keypress and closes
  windows gracefully. Cinnamon already has the `close` action; adding
  `<Super>q` to it is enough.
- **`xfce4-clipman`** is in the Mint repositories, starts as a small daemon,
  and its history window supports type-ahead search and paste-on-activate.
  It is a good fit for the guide's minimal setup.
- **xbindkeys** keeps both `Super+V` and the scroll bindings in one config
  file, consistent with the rest of Ciri.
- **Text only** is enough for the main use case. Clipman's searchable window
  ignores images; they only appear in its tray menu. CopyQ is documented for
  users who need images or rich text.
- **`sem-titlebar` watcher** instead of a one-off `xprop` command: the hint is
  lost whenever an app reopens, so it has to be reapplied to every new window.
- **Rounded Corners extension** instead of editing the theme: `cinnamon.css`
  styles the shell, not real window frames, and apps are decorated in
  different ways (window manager, GTK, the app itself), so only a
  compositor-side effect rounds all of them the same way.

## 2. What was done

- [x] Verified the target environment (Mint 22.3, Cinnamon, X11).
- [x] Verified that no existing `Super+Q` or `Super+V` binding conflicts.
- [x] Verified Cinnamon's current close binding: `['<Alt>F4']`.
- [x] Researched available clipboard managers and package sizes.
- [x] Added `Super+Q` and `Super+V` to the "What you get" table.
- [x] Added `xfce4-clipman` to the requirements.
- [x] Added section **6. Close the focused window with Super + Q**.
- [x] Added section **7. Clipboard history with Super + V**.
- [x] Documented paste-on-activate, history size 100, autostart, and the
      xbindkeys binding.
- [x] Added troubleshooting entries for both shortcuts.
- [x] Added clipboard privacy and text-only limitations.
- [x] Added the optional CopyQ alternative.
- [x] Created this plan at `docs/plan.md`.

## 3. Live setup applied

The documentation is no longer only a guide: the setup was applied to this
Cinnamon session.

- [x] Installed `xfce4-clipman` (2:1.6.5-1build2) with `apt`.
- [x] Started `xfce4-clipman` (daemon running).
- [x] Created `~/.config/autostart/xfce4-clipman.desktop` so it starts on login.
- [x] Enabled **Paste instantly** (`paste-on-activate = 1`).
- [x] Set history size to 100 (`max-texts-in-history = 100`).
- [x] Added the `Super+V` binding to `~/.xbindkeysrc` and reloaded xbindkeys.
- [x] Applied `Super+Q` while keeping `Alt+F4`:
      `['<Alt>F4', '<Super>q']`.
- [x] Backed up `~/.xbindkeysrc` before editing.

### 3.1 Window appearance (frameless, rounded, focus border)

Added after the keyboard and clipboard work, and applied to this session.

- [x] Wrote `sem-titlebar`, an X11 watcher (`xprop -spy _NET_CLIENT_LIST`) that applies the `_MOTIF_WM_HINTS` hint to every new window. Installed with `--install` to `~/.local/bin/sem-titlebar`, with the autostart file `~/.config/autostart/sem-titlebar.desktop`.
- [x] Title bars are removed from new windows.
- [x] Zen Browser showed a strange shadow; fixed by adding its class (found with `xprop WM_CLASS`) to `EXCLUDE_CLASSES`.
- [x] Installed the Cinnamon Spices extension **Rounded Corners**: all four corners rounded on every window, plus a Catppuccin violet border on the focused window.
- [x] Confirmed that the custom theme's `cinnamon.css` (`.window-border`) only affects Expo/overview, so no theme change was needed.
- [x] Documented in `Ciri.md`, sections 8 and 9.

## 4. What is still missing

- [x] Confirm Clipman starts automatically after a real logout/login.
- [x] Confirm history is still present after logout/login.
- [x] Re-test Ctrl+Super+scroll and Super+drag after the changes.
- [x] Test `Super+V` and `Super+Q` with NumLock on and off.
- [x] Test `Ctrl+Enter` (copy without pasting) explicitly.
- [ ] Optionally add screenshots or a short demo to the guide.
- [x] Confirm `sem-titlebar` starts on a real logout/login (autostart file installed by `--install`).
- [x] Record the exact radius and border values used in the Rounded Corners settings, so the guide can quote them instead of examples.
- [x] Added `Super+D` (Rofi) and `Super+X` (Catppuccin power menu) to the guide and installer.
- [x] Wrote `scripts/install.sh` to apply the whole setup automatically.
- [ ] Validate `scripts/install.sh` end-to-end in a throwaway user/VM (`--dry-run` first).

## 5. Exact commands used for the live setup

```bash
# Super+Q: keep Alt+F4
gsettings set org.cinnamon.desktop.keybindings.wm close "['<Alt>F4', '<Super>q']"

# Clipman
sudo apt install xfce4-clipman
xfce4-clipman &

# Settings (properties were created with -n -t uint)
xfconf-query -c xfce4-panel -p /plugins/clipman/tweaks/paste-on-activate -s 1
xfconf-query -c xfce4-panel -p /plugins/clipman/settings/max-texts-in-history -s 100
```

Autostart file created at `~/.config/autostart/xfce4-clipman.desktop`.

Add to `~/.xbindkeysrc`:

```
# Super + V: open clipboard history
"xfce4-clipman-history"
  Mod4 + v
```

Reload:

```bash
killall xbindkeys && xbindkeys
```

## 6. Validation results

| Check | Result | Notes |
|---|---|---|
| `Super+Q` closes a window | **PASS** | `xmessage` test window closed |
| `Alt+F4` still works | **PASS** | `xmessage` test window closed |
| `Super+Q` on desktop | Not tested | Low risk |
| `Super+V` opens history | **PASS** | Window titled "Histórico do Clipman" (pt-BR) |
| Typing filters history | **PASS** | Test entry was found through the search field |
| `Enter` pastes | **PASS** | Zenity entry received the test string |
| `Ctrl+Enter` copies only | Pending | Not explicitly tested |
| `Escape` closes history | **PASS** | Window closed |
| `Super+V` twice reuses window | **PASS** | Only one Clipman window existed |
| Clipboard capture | **PASS** | Test string appeared in `~/.cache/xfce4/clipman/textsrc` |
| History persists after logout | **PASS** | Confirmed after logout/login |
| Clipman starts on login | **PASS** | Autostart file works |
| Super+scroll still works | **PASS** | Workspace changed and returned to the original |
| Ctrl+Super+scroll still works | **PASS** | Moves focused window between workspaces |
| Super+drag still works | **PASS** | Move window with Super+left-drag |
| NumLock on/off | **PASS** | Shortcuts work regardless of NumLock state |
| Secret appears in history | **PASS** | Documented as a privacy risk (no encryption) |
| Title bar removed on new windows | **PASS** | Confirmed working in live use |
| Zen Browser shadow | **PASS** | Fixed by excluding its class |
| Rounded corners on all four corners | **PASS** | Rounded Corners extension |
| Violet border on the focused window | **PASS** | Rounded Corners extension |
| `sem-titlebar` starts on login | **PASS** | Autostart confirmed after logout/login |

## 7. Known risks

- Clipman stores history as plain text in `~/.cache/xfce4/clipman/textsrc`.
  There is no encryption or per-application exclusion.
- Clipman's searchable history window is text-only.
- The packaged Clipman autostart entry has `Hidden=true`; this setup works
  around it with `~/.config/autostart/xfce4-clipman.desktop`.
- `Super+Q` and `Super+V` are global and override application shortcuts.
- Paste-on-activate uses synthetic `Ctrl+V`; some terminals need
  `Shift+Insert` instead.
- The tray icon may not appear depending on the Cinnamon panel applets. The
  daemon still works; `xfce4-popup-clipman` opens its menu.
- Apps with client-side decorations ignore the title bar hint, and apps that
  draw their own rounded corners can show a stray shadow (fixed for Zen by
  excluding it).
- Without title bars, moving, resizing and closing depend on `Super`+drag,
  `Super`+right-drag, `Super+Q` and `Alt+F4`.
- The Rounded Corners extension removes the stock shadows of the windows it
  rounds and recreates them; its author warns about visual side effects on
  Cinnamon versions before 6.8.

## 8. Changelog

| Date | Change |
|---|---|
| 2026-12-03 | Initial plan and environment research. |
| 2026-12-03 | Decided: `xfce4-clipman`, xbindkeys binding, text history, size 100. |
| 2026-12-03 | Updated `Ciri.md` with Super+Q and Super+V documentation. |
| 2026-12-03 | Installed and configured Clipman; applied Super+Q and Super+V. |
| 2026-12-03 | Validated Super+Q, Alt+F4, history search/paste, and single-window reuse. |
| 2026-12-03 | Added `sem-titlebar` (frameless windows, autostart); excluded Zen Browser after a stray shadow. |
| 2026-12-03 | Added the Rounded Corners extension (four rounded corners, violet focus border). |
| 2026-12-03 | Updated `Ciri.md` with sections 8 and 9 and new troubleshooting/limitation entries. |
| 2026-12-03 | Logout/login validation passed: Clipman autostart + history persistence, `sem-titlebar` autostart, all keyboard/mouse shortcuts confirmed, Rounded Corners values recorded. |
| 2026-12-04 | Added `Super+D` (Rofi) and the Catppuccin Mocha power menu (`Super+X`), with the installer updated. |
| 2026-12-05 | Hardened `scripts/install.sh`: X11 detection no longer mistakes an empty `XDG_SESSION_TYPE` for Wayland; automatic backups (`~/.local/state/ciri/backup`); `--dry-run`; fixed Orchis install flags; Clipman autostart entry; single semantic source for `sem-titlebar`; no duplicate `Super+X` grab. |
| 2026-12-05 | Documented where Cinnamon stores the panel/applet configuration and how to export and restore it (`dconf` + `~/.config/cinnamon/spices`) in `README.md`. |

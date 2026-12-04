#!/usr/bin/env bash
#
# sem-titlebar — remove a barra de título de TODAS as janelas (Cinnamon / X11)
#
# Uso:
#   sem-titlebar.sh --install     copia para ~/.local/bin e ativa a cada login
#   sem-titlebar.sh --uninstall   remove o autostart e o script
#   sem-titlebar.sh --restore     devolve a barra às janelas abertas agora
#   sem-titlebar.sh               roda em primeiro plano (útil para testar)
#
# Como funciona: observa a lista de janelas do gerenciador (_NET_CLIENT_LIST)
# e aplica o hint _MOTIF_WM_HINTS em cada janela nova, o mesmo truque do
# `xprop` do tutorial, só que automático.
#
# Dependências: xprop (pacote x11-utils) e flock (util-linux).

set -u

HINT_OFF='0x2, 0x0, 0x2, 0x0, 0x0' # sem decoração
HINT_ON='0x2, 0x0, 0x1, 0x0, 0x0'  # com decoração

# Classes (WM_CLASS) que devem manter a barra de título. Ex.: ( "Pavucontrol" )
EXCLUDE_CLASSES=("zen","com.github.johnfactotum.Foliate")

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

# Retorna 0 (= pular a janela) para barras, docks, menus etc. e classes excluídas.
should_skip() {
  local id=$1 type class c
  type=$(xprop -id "$id" _NET_WM_WINDOW_TYPE 2>/dev/null) || return 0
  case "$type" in
  *"not found"* | *_NET_WM_WINDOW_TYPE_NORMAL* | *_NET_WM_WINDOW_TYPE_DIALOG*) ;;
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
  # Garante uma única instância
  exec 9>"${XDG_RUNTIME_DIR:-/tmp}/sem-titlebar.lock"
  flock -n 9 || {
    echo "sem-titlebar já está rodando."
    exit 0
  }

  # Espera o servidor X / gerenciador de janelas ficarem prontos
  until xprop -root _NET_CLIENT_LIST >/dev/null 2>&1; do sleep 1; done

  declare -A seen=()
  # -spy imprime a lista atual na hora (cobre janelas já abertas) e a cada mudança
  xprop -root -spy _NET_CLIENT_LIST | while read -r line; do
    declare -A cur=()
    for id in $(grep -oE '0x[0-9a-f]+' <<<"$line"); do
      cur[$id]=1
      if [[ -z ${seen[$id]:-} ]]; then
        # pequeno atraso: alguns apps definem os próprios hints logo após abrir
        (
          sleep 0.3
          should_skip "$id" || apply_hint "$id" "$HINT_OFF"
        ) &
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
  cat >"$DESKTOP_FILE" <<EOF
[Desktop Entry]
Type=Application
Name=Sem barra de título
Comment=Remove a barra de título de todas as janelas
Exec=$BIN_PATH
X-GNOME-Autostart-enabled=true
NoDisplay=true
EOF
  if ! pgrep -u "$USER" -f "$BIN_PATH" >/dev/null; then
    setsid nohup "$BIN_PATH" >/dev/null 2>&1 &
  fi
  echo "Instalado. Já está ativo agora e vai iniciar a cada login."
}

restore_all() {
  local id
  for id in $(list_windows); do
    apply_hint "$id" "$HINT_ON"
  done
  echo "Barra de título restaurada nas janelas abertas."
}

uninstall_self() {
  pkill -u "$USER" -f "$BIN_PATH" 2>/dev/null
  rm -f "$DESKTOP_FILE" "$BIN_PATH"
  restore_all
  echo "Removido."
}

case "${1:-}" in
--install) install_self ;;
--uninstall) uninstall_self ;;
--restore) restore_all ;;
"") watch_windows ;;
*)
  sed -n '3,12p' "$0"
  exit 1
  ;;
esac

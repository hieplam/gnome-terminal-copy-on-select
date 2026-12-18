#!/usr/bin/env bash
#
# Installs the Terminal Copy on Select GNOME Shell extension for the current
# user and turns it on. GNOME Shell loads new extensions only when it starts,
# so log out and back in afterwards.
#
# Usage:  ./install.sh              install, or update an installed copy
#         ./install.sh --uninstall  turn it off and remove it
#
set -euo pipefail

UUID="gnome-terminal-copy-on-select@hieplam.github.io"
SRC="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)/extension"
DEST="${XDG_DATA_HOME:-$HOME/.local/share}/gnome-shell/extensions/$UUID"

info() { printf '\033[1;34m==>\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m!! \033[0m%s\n' "$*"; }
die()  { printf '\033[1;31mxx \033[0m%s\n' "$*" >&2; exit 1; }

# The enabled-extensions list without $1, as a GVariant string array.
enabled_without() {
  local raw item items=() out=()
  raw="$(gsettings get org.gnome.shell enabled-extensions)"
  raw="${raw#@as }"; raw="${raw#[}"; raw="${raw%]}"
  IFS=',' read -ra items <<< "$raw"
  for item in "${items[@]}"; do
    item="${item# }"
    [[ -z "$item" || "$item" == "'$1'" ]] || out+=("$item")
  done
  local IFS=','
  printf '[%s]\n' "${out[*]}"
}

# True when the running GNOME Shell has loaded the extension.
shell_knows_it() {
  command -v gnome-extensions >/dev/null 2>&1 && gnome-extensions info "$UUID" >/dev/null 2>&1
}

command -v gsettings >/dev/null 2>&1 || die "gsettings not found: this needs a GNOME desktop."
gsettings list-keys org.gnome.shell >/dev/null 2>&1 || die "GNOME Shell settings not found: this needs GNOME Shell."

if [[ "${1:-}" == "--uninstall" ]]; then
  shell_knows_it && gnome-extensions disable "$UUID" 2>/dev/null || true
  gsettings set org.gnome.shell enabled-extensions "$(enabled_without "$UUID")"
  rm -rf "$DEST"
  info "Removed $UUID. Selecting text no longer touches the clipboard."
  exit 0
fi
[[ $# -eq 0 ]] || die "usage: ./install.sh [--uninstall]"

info "Copying the extension to $DEST"
rm -rf "$DEST"
mkdir -p "$DEST"
cp "$SRC/metadata.json" "$SRC/extension.js" "$DEST/"

info "Turning it on"
list="$(enabled_without "$UUID")"
if [[ "$list" == "[]" ]]; then list="['$UUID']"; else list="${list%]},'$UUID']"; fi
gsettings set org.gnome.shell enabled-extensions "$list"

if [[ "$(gsettings get org.gnome.shell disable-user-extensions)" == "true" ]]; then
  warn "User extensions are switched off (Extensions app, or org.gnome.shell disable-user-extensions)."
  warn "Switch them on, or this extension will not run."
fi

if shell_knows_it; then
  info "Updated. Log out and back in to load the new version."
else
  info "Installed. Log out and back in, then select text in a terminal and press Ctrl+V."
fi

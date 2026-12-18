#!/usr/bin/env bash
#
# End-to-end test. For each case it starts a throwaway headless GNOME Shell
# (own D-Bus, own settings, own extension folder: your session and settings
# are not touched), installs the extension with ./install.sh, opens an app,
# drags the mouse across its text with a virtual pointer, and checks what the
# CLIPBOARD holds afterwards.
#
#   terminal      Ptyxis          the selection must be on the clipboard
#   non-terminal  Zenity text     the clipboard must stay as it was
#   uninstalled   Ptyxis, after ./install.sh --uninstall
#                                 the clipboard must stay as it was, and the
#                                 extension folder and setting must be gone
#
# Usage:  test/e2e.sh [case...]      (default: all three)
#
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
REPO_DIR="$(dirname "$HERE")"
UUID="gnome-terminal-copy-on-select@hieplam.github.io"
DRIVER="driver@hieplam.github.io"
MARKER="copy-on-select-marker"

for cmd in gnome-shell ptyxis zenity dbus-run-session python3; do
  command -v "$cmd" >/dev/null 2>&1 || { echo "SKIP: $cmd not installed"; exit 2; }
done

# run_case NAME — prints PASS or FAIL lines, returns non-zero on FAIL.
run_case() {
  local name="$1" tmp
  tmp="$(mktemp -d)"
  [[ -n "${KEEP:-}" ]] && echo "  ($name: files kept in $tmp)"
  mkdir -p "$tmp/data/gnome-shell/extensions" "$tmp/config"
  printf '%s\n' $(seq 1 300 | sed "s/.*/$MARKER/") > "$tmp/text.txt"
  ln -s "$HERE/$DRIVER" "$tmp/data/gnome-shell/extensions/$DRIVER"

  local app wm_class
  case "$name" in
    terminal|uninstalled)
      wm_class="org.gnome.Ptyxis"
      app="ptyxis -s --new-window -- sh -c 'cat \"$tmp/text.txt\"; sleep 120'" ;;
    non-terminal)
      wm_class="zenity"
      app="zenity --text-info --width=600 --height=500 --filename=\"$tmp/text.txt\"" ;;
    *) echo "unknown case: $name"; return 1 ;;
  esac
  local steps="\"$REPO_DIR/install.sh\""
  [[ "$name" == "uninstalled" ]] && steps="$steps && \"$REPO_DIR/install.sh\" --uninstall"

  (
    export XDG_DATA_HOME="$tmp/data" XDG_CONFIG_HOME="$tmp/config" GSETTINGS_BACKEND=keyfile
    export COPY_TEST_OUT="$tmp/out.json" COPY_TEST_WM_CLASS="$wm_class"
    export DISPLAY_NAME="copy-test-$$-$name" STEPS="$steps" APP="$app" DRIVER
    unset DISPLAY WAYLAND_DISPLAY
    # Everything, install.sh included, runs on the private D-Bus, so
    # install.sh can never reach the shell of your real session.
    dbus-run-session -- bash -c '
      eval "$STEPS" > "$COPY_TEST_OUT.install.log" 2>&1
      list="$(gsettings get org.gnome.shell enabled-extensions)"
      list="${list#@as }"
      if [[ "$list" == "[]" ]]; then list="['"'"'$DRIVER'"'"']"; else list="${list%]}, '"'"'$DRIVER'"'"']"; fi
      gsettings set org.gnome.shell enabled-extensions "$list"
      gsettings set org.gnome.shell welcome-dialog-last-shown-version "'"'"'999'"'"'"
      gnome-shell --headless --wayland --no-x11 --virtual-monitor 1280x800 \
        --wayland-display "$DISPLAY_NAME" > "$COPY_TEST_OUT.shell.log" 2>&1 &
      shell=$!
      sleep 3
      WAYLAND_DISPLAY="$DISPLAY_NAME" GDK_BACKEND=wayland eval "$APP" >> "$COPY_TEST_OUT.shell.log" 2>&1 &
      for _ in $(seq 60); do [[ -s "$COPY_TEST_OUT" ]] && break; sleep 1; done
      kill "$shell" 2>/dev/null || true
      wait "$shell" 2>/dev/null || true
    ' > "$tmp/dbus.log" 2>&1 || true
  )

  local status=0
  python3 - "$name" "$tmp" "$UUID" "$MARKER" <<'PY' || status=1
import json, os, sys
name, tmp, uuid, marker = sys.argv[1:]
out = os.path.join(tmp, "out.json")
def fail(why):
    sys.exit(f"FAIL {name}: {why}")
if not os.path.exists(out):
    log = open(out + ".shell.log", errors="replace").read()[-2000:] if os.path.exists(out + ".shell.log") else ""
    fail("the driver wrote no result\n" + log)
r = json.load(open(out))
if "error" in r:
    fail(r["error"])
if not r["primary"] or marker not in r["primary"]:
    fail(f"the drag selected no text (PRIMARY is {r['primary']!r}), so this case proves nothing")
lines = r["primary"].count("\n") + 1
if name == "terminal":
    if r["clipboard"] != r["primary"]:
        fail(f"CLIPBOARD holds {r['clipboard']!r:.60}, not the {lines}-line selection")
    print(f"PASS {name}: the {lines}-line mouse selection in Ptyxis is on the clipboard")
else:
    if r["clipboard"] != r["sentinel"]:
        fail(f"the clipboard changed to {r['clipboard']!r:.60}")
    if name == "uninstalled":
        ext_dir = os.path.join(tmp, "data", "gnome-shell", "extensions", uuid)
        if os.path.exists(ext_dir):
            fail(f"{ext_dir} still exists")
        keyfile = open(os.path.join(tmp, "config", "glib-2.0", "settings", "keyfile")).read()
        if uuid in keyfile:
            fail("the extension is still in enabled-extensions")
        print(f"PASS {name}: after --uninstall the folder and setting are gone, and a {lines}-line selection leaves the clipboard alone")
    else:
        print(f"PASS {name}: a {lines}-line selection in Zenity leaves the clipboard alone")
PY
  [[ -n "${KEEP:-}" ]] || rm -rf "$tmp"
  return $status
}

cases=("$@")
[[ ${#cases[@]} -gt 0 ]] || cases=(terminal non-terminal uninstalled)
failed=0
for c in "${cases[@]}"; do run_case "$c" || failed=1; done
exit $failed

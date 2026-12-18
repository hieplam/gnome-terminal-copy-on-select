# gnome-terminal-copy-on-select

A GNOME Shell extension: **text you select with the mouse in a terminal also goes to the clipboard**, so Ctrl+V (or Ctrl+Shift+V) pastes it. That's how iTerm2, PuTTY and Windows Terminal behave.

It only acts while a terminal has focus. Selecting text in a browser or an editor leaves your clipboard alone, so selecting something to replace it doesn't wipe what you copied.

Works on Wayland and X11. Tested on GNOME Shell 50 (Ubuntu) with Ptyxis. Written for GNOME Shell 45 and later.

## Why

On Linux, selecting text fills the PRIMARY selection, which you paste with the middle mouse button. Ctrl+V pastes the CLIPBOARD, which is a separate buffer. GNOME's terminals (Ptyxis, GNOME Terminal, Console) have no copy-on-select setting. On Wayland, `wl-paste --watch` tricks don't work under GNOME, because Mutter doesn't offer the data-control protocol they need. A GNOME Shell extension can see every selection change, so this one copies PRIMARY to CLIPBOARD when the selection comes from a terminal.

## Install

```bash
git clone https://github.com/hieplam/gnome-terminal-copy-on-select.git
cd gnome-terminal-copy-on-select
./install.sh
```

Then **log out and back in**. GNOME Shell only loads new extensions when it starts, and on Wayland it can't be restarted in place. After that, select text in a terminal and press Ctrl+V anywhere.

`install.sh` copies `extension/` to `~/.local/share/gnome-shell/extensions/gnome-terminal-copy-on-select@hieplam.github.io` and adds it to `org.gnome.shell enabled-extensions`. To update, `git pull && ./install.sh`, then log out and back in.

## Uninstall

```bash
./install.sh --uninstall
```

It turns the extension off right away and removes the files.

## Terminals it knows

Ptyxis, GNOME Terminal, GNOME Console, kitty, Alacritty, Ghostty, WezTerm, foot and xterm. The list is `TERMINALS` in [`extension/extension.js`](extension/extension.js). It holds Wayland app ids (or X11 WM classes). The app id is usually the name of the app's `.desktop` file without `.desktop`, e.g. `org.gnome.Ptyxis`. You can also open Looking Glass (Alt+F2, `lg`) and look at the *Windows* tab. Pull requests that add a terminal are welcome.

## Good to know

- **Apps that take over the mouse** inside the terminal (tmux with `mouse on`, vim with `mouse=a`, Claude Code, htop…) get the drag themselves, so the terminal never selects anything. Hold **Shift** while you drag to make the terminal select instead, and the text is copied as usual.
- Any way of selecting in the terminal counts: drag, double-click (word), triple-click (line), Select All.
- Passwords that a password manager marks as secret (`x-kde-passwordManagerHint`, e.g. KeePassXC or `wl-copy --sensitive`) are never copied.

## Tests

```bash
test/e2e.sh
```

For each case it starts a throwaway headless GNOME Shell with its own D-Bus, settings and extension folder, so your session isn't touched. It installs the extension with `./install.sh`, opens an app, drags the mouse across its text with a virtual pointer, and checks the clipboard:

| Case | App | Expected |
|---|---|---|
| `terminal` | Ptyxis | the selection is on the clipboard |
| `non-terminal` | Zenity text window | the clipboard is unchanged |
| `uninstalled` | Ptyxis, after `./install.sh --uninstall` | the clipboard is unchanged, and the folder and setting are gone |

It needs `gnome-shell`, `ptyxis`, `zenity` and `python3`, and takes about 30 seconds.

## Credits

The selection handling (skipping secrets, cleared selections and stale reads) follows [Primary/Clipboard Sync](https://github.com/kirxkirx/gnome-wayland-clipboard-sync) by kirxkirx. That extension syncs PRIMARY and CLIPBOARD in every app. Use it if you want that everywhere rather than in terminals only.

## License

GPL-2.0-or-later. See [LICENSE](LICENSE).

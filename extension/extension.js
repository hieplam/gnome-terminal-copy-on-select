// SPDX-License-Identifier: GPL-2.0-or-later
//
// Selecting text with the mouse sets the PRIMARY selection (middle-click
// paste). While a terminal has focus, copy it to the CLIPBOARD as well, so
// Ctrl+V and Ctrl+Shift+V paste it too. Other apps are left alone: selecting
// text in a browser or an editor to replace it must not overwrite what you
// copied.
//
// The selection handling follows Primary/Clipboard Sync
// (https://github.com/kirxkirx/gnome-wayland-clipboard-sync, GPL-2.0-or-later).
import Meta from 'gi://Meta';
import St from 'gi://St';

import {Extension} from 'resource:///org/gnome/shell/extensions/extension.js';

// Wayland app ids and X11 WM classes of the terminals this applies to.
const TERMINALS = new Set([
    'org.gnome.Ptyxis',
    'org.gnome.Ptyxis.Devel',
    'org.gnome.Terminal',
    'gnome-terminal-server',
    'org.gnome.Console',
    'kitty',
    'Alacritty',
    'com.mitchellh.ghostty',
    'org.wezfurlong.wezterm',
    'foot',
    'xterm',
    'XTerm',
]);

// Password managers mark secrets with this type; never copy those.
const SECRET_HINT = 'x-kde-passwordManagerHint';

export default class TerminalCopyOnSelect extends Extension {
    _serial = 0;

    enable() {
        this._clipboard = St.Clipboard.get_default();
        this._selection = global.display.get_selection();
        this._ownerChangedId = this._selection.connect('owner-changed',
            this._onOwnerChanged.bind(this));
    }

    disable() {
        this._selection.disconnect(this._ownerChangedId);
        this._ownerChangedId = 0;
        this._selection = null;
        this._clipboard = null;
        // get_text() cannot be cancelled: make reads still in flight drop
        // their result.
        this._serial++;
    }

    _onOwnerChanged(_selection, type, source) {
        if (type !== Meta.SelectionType.SELECTION_PRIMARY || !source)
            return;
        const mimetypes = source.get_mimetypes();
        // An empty selection is a cleared one, not new text.
        if (!mimetypes.length)
            return;
        // A newer selection makes any read still in flight stale.
        this._serial++;
        if (mimetypes.includes(SECRET_HINT))
            return;
        const wmClass = global.display.focus_window?.get_wm_class();
        if (!TERMINALS.has(wmClass ?? ''))
            return;
        this._copyPrimaryToClipboard(this._serial);
    }

    async _copyPrimaryToClipboard(serial) {
        // get_text() calls back synchronously when there is no text, and a
        // clipboard call made inside that callback can crash GJS, so wait
        // for a Promise instead of working inside the callback.
        const text = await new Promise(resolve => {
            this._clipboard.get_text(St.ClipboardType.PRIMARY, (_clipboard, t) => resolve(t));
        });
        if (serial === this._serial && text)
            this._clipboard.set_text(St.ClipboardType.CLIPBOARD, text);
    }
}

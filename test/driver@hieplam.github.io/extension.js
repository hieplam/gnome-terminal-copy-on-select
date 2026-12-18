// Test only, loaded by e2e.sh into a throwaway headless shell, never into a
// real session. It plays real mouse input on the window under test through a
// virtual pointer, then writes what PRIMARY and CLIPBOARD hold to the file
// named by $COPY_TEST_OUT.
import Clutter from 'gi://Clutter';
import GLib from 'gi://GLib';
import St from 'gi://St';
import * as Main from 'resource:///org/gnome/shell/ui/main.js';
import {Extension} from 'resource:///org/gnome/shell/extensions/extension.js';

const SENTINEL = 'clipboard-before-the-drag';
const OUT = GLib.getenv('COPY_TEST_OUT');
const wait = ms => new Promise(resolve => GLib.timeout_add(GLib.PRIORITY_DEFAULT, ms, () => {
    resolve();
    return GLib.SOURCE_REMOVE;
}));
const readText = (clipboard, type) => new Promise(resolve => clipboard.get_text(type, (_c, text) => resolve(text)));

function writeResult(result) {
    GLib.file_set_contents(OUT, JSON.stringify(result, null, 2));
}

async function findWindow(wmClass) {
    for (let i = 0; i < 60; i++) {
        const window = global.display.list_all_windows().find(w => w.get_wm_class() === wmClass);
        if (window)
            return window;
        await wait(500);
    }
    return null;
}

async function run() {
    const clipboard = St.Clipboard.get_default();
    clipboard.set_text(St.ClipboardType.CLIPBOARD, SENTINEL);
    Main.overview.hide();

    const window = await findWindow(GLib.getenv('COPY_TEST_WM_CLASS'));
    if (!window) {
        const seen = global.display.list_all_windows().map(w => w.get_wm_class());
        writeResult({error: `no ${GLib.getenv('COPY_TEST_WM_CLASS')} window appeared; windows: ${seen.join(', ')}`});
        return;
    }
    await wait(3000);
    window.activate(global.get_current_time());
    await wait(500);

    const seat = Clutter.get_default_backend().get_default_seat();
    const pointer = seat.create_virtual_device(Clutter.InputDeviceType.POINTER_DEVICE);
    const now = () => GLib.get_monotonic_time();
    const rect = window.get_frame_rect();

    // Start PRIMARY from a known value, so text in it can only come from the
    // drag below. Then drag in small steps, like a hand: one jump from the
    // press point to the end point does not start a selection in VTE.
    clipboard.set_text(St.ClipboardType.PRIMARY, 'primary-before-the-drag');
    await wait(300);
    pointer.notify_absolute_motion(now(), rect.x + 60, rect.y + 100);
    await wait(300);
    pointer.notify_button(now(), Clutter.BUTTON_PRIMARY, Clutter.ButtonState.PRESSED);
    for (let i = 0; i < 20; i++) {
        await wait(30);
        pointer.notify_relative_motion(now(), 5, 3);
    }
    await wait(100);
    pointer.notify_button(now(), Clutter.BUTTON_PRIMARY, Clutter.ButtonState.RELEASED);
    await wait(1000);

    writeResult({
        focusWmClass: global.display.focus_window?.get_wm_class() ?? null,
        primary: await readText(clipboard, St.ClipboardType.PRIMARY),
        clipboard: await readText(clipboard, St.ClipboardType.CLIPBOARD),
        sentinel: SENTINEL,
    });
}

export default class Driver extends Extension {
    enable() {
        run().catch(e => writeResult({error: String(e), stack: e.stack}));
    }

    disable() {}
}

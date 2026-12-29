#!/usr/bin/env python3
"""Keyboard map overlay for Ksucala.

A small JIS keyboard drawn in a corner of the screen (Wayland layer-shell,
so it floats above windows and never steals focus). Pressing a physical
key highlights the matching key on the map.

Key events are read from /dev/input/event* (evdev). That requires read
permission on those devices, normally via the `input` group:
    sudo usermod -aG input $USER   # then log in again
Note this is the same mechanism a keylogger would use; the program only
lights up keys locally and records nothing.

Usage:
    keyboard_map.py [--position bottom-right|bottom-left|top-right|top-left]
                    [--scale 1.0] [--demo]
Toggle visibility with SIGUSR1 (bound to Super+Ctrl+K in the Sway config).
"""

import argparse
import glob
import os
import signal
import struct
import sys

import gi

gi.require_version("Gtk", "3.0")
from gi.repository import GLib, Gtk  # noqa: E402

try:
    gi.require_version("GtkLayerShell", "0.1")
    from gi.repository import GtkLayerShell

    HAS_LAYER_SHELL = True
except (ImportError, ValueError):
    HAS_LAYER_SHELL = False

# JIS layout: rows of (label, evdev keycode, width in key units).
# Every key is the same square size (width 1), including Space,
# Backspace and Shift, per the owner's preference.
# Keycodes are Linux input-event-codes (KEY_*).
ROWS = [
    [("半/全", 85, 1), ("1", 2, 1), ("2", 3, 1), ("3", 4, 1), ("4", 5, 1),
     ("5", 6, 1), ("6", 7, 1), ("7", 8, 1), ("8", 9, 1), ("9", 10, 1),
     ("0", 11, 1), ("-", 12, 1), ("^", 13, 1), ("¥", 124, 1), ("⌫", 14, 1)],
    [("Tab", 15, 1), ("Q", 16, 1), ("W", 17, 1), ("E", 18, 1), ("R", 19, 1),
     ("T", 20, 1), ("Y", 21, 1), ("U", 22, 1), ("I", 23, 1), ("O", 24, 1),
     ("P", 25, 1), ("@", 26, 1), ("[", 27, 1), ("Enter", 28, 1)],
    [("英数", 58, 1), ("A", 30, 1), ("S", 31, 1), ("D", 32, 1), ("F", 33, 1),
     ("G", 34, 1), ("H", 35, 1), ("J", 36, 1), ("K", 37, 1), ("L", 38, 1),
     (";", 39, 1), (":", 40, 1), ("]", 43, 1)],
    [("Shift", 42, 1), ("Z", 44, 1), ("X", 45, 1), ("C", 46, 1), ("V", 47, 1),
     ("B", 48, 1), ("N", 49, 1), ("M", 50, 1), (",", 51, 1), (".", 52, 1),
     ("/", 53, 1), ("ろ", 89, 1), ("Shift", 54, 1)],
    [("Ctrl", 29, 1), ("Super", 125, 1), ("Alt", 56, 1),
     ("無変換", 94, 1), ("Space", 57, 1), ("変換", 92, 1),
     ("かな", 93, 1), ("Alt", 100, 1), ("Ctrl", 97, 1)],
]

EV_KEY = 0x01
EVENT_STRUCT = struct.Struct("llHHi")  # struct input_event on 64-bit Linux

CSS = """
window { background: transparent; }
#board {
    background: rgba(18, 22, 31, 0.92);
    border: 1px solid #333c4f;
    border-radius: 12px;
    padding: 8px;
}
.key {
    background: #1c2333;
    color: #c9d4e8;
    border: 1px solid #333c4f;
    border-radius: 6px;
    font-family: "Noto Sans CJK JP", sans-serif;
    font-size: 11px;
    transition: background-color 120ms ease-out, color 120ms ease-out;
}
.key.small { font-size: 8px; }
.key.pressed {
    background: #5b8def;
    color: #ffffff;
    border-color: #7aa5f5;
}
.key.recent {
    background: #2c4472;
    color: #e6ebf5;
}
"""


class KeyboardMap(Gtk.Window):
    def __init__(self, position="bottom-right", scale=1.0, extra_devices=()):
        super().__init__(title="Keyboard Map")
        self.keys = {}          # keycode -> [widgets] (e.g. two Shifts)
        self.devices = {}       # path -> fd
        self.extra_devices = list(extra_devices)
        self.visible = True

        self.set_decorated(False)
        self.set_resizable(False)
        screen = self.get_screen()
        visual = screen.get_rgba_visual()
        if visual:
            self.set_visual(visual)
        self.set_app_paintable(True)

        provider = Gtk.CssProvider()
        provider.load_from_data(CSS.encode())
        Gtk.StyleContext.add_provider_for_screen(
            screen, provider, Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION)

        board = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=4)
        board.set_name("board")
        unit = int(32 * scale)
        for row in ROWS:
            line = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=4)
            line.set_halign(Gtk.Align.CENTER)
            for label, code, width in row:
                key = Gtk.Label(label=label)
                key.set_size_request(int(unit * width), unit)
                ctx = key.get_style_context()
                ctx.add_class("key")
                if len(label) > 2:
                    ctx.add_class("small")
                line.pack_start(key, False, False, 0)
                self.keys.setdefault(code, []).append(key)
            board.pack_start(line, False, False, 0)
        self.add(board)

        if HAS_LAYER_SHELL:
            GtkLayerShell.init_for_window(self)
            GtkLayerShell.set_namespace(self, "keyboard-map")
            GtkLayerShell.set_layer(self, GtkLayerShell.Layer.OVERLAY)
            GtkLayerShell.set_keyboard_mode(
                self, GtkLayerShell.KeyboardMode.NONE)
            GtkLayerShell.set_exclusive_zone(self, -1)
            vertical, horizontal = position.split("-")
            GtkLayerShell.set_anchor(
                self, GtkLayerShell.Edge.TOP, vertical == "top")
            GtkLayerShell.set_anchor(
                self, GtkLayerShell.Edge.BOTTOM, vertical == "bottom")
            GtkLayerShell.set_anchor(
                self, GtkLayerShell.Edge.LEFT, horizontal == "left")
            GtkLayerShell.set_anchor(
                self, GtkLayerShell.Edge.RIGHT, horizontal == "right")
            for edge in (GtkLayerShell.Edge.TOP, GtkLayerShell.Edge.BOTTOM,
                         GtkLayerShell.Edge.LEFT, GtkLayerShell.Edge.RIGHT):
                GtkLayerShell.set_margin(self, edge, 12)
        else:
            self.set_keep_above(True)

        GLib.unix_signal_add(GLib.PRIORITY_DEFAULT, signal.SIGUSR1,
                             self._toggle_visible)
        self._scan_devices()
        GLib.timeout_add_seconds(3, self._rescan_devices)

    # ---- key highlighting ----
    def set_key(self, code, pressed):
        for widget in self.keys.get(code, []):
            ctx = widget.get_style_context()
            if pressed:
                ctx.remove_class("recent")
                ctx.add_class("pressed")
            else:
                ctx.remove_class("pressed")
                ctx.add_class("recent")
                GLib.timeout_add(350, self._clear_recent, widget)

    @staticmethod
    def _clear_recent(widget):
        widget.get_style_context().remove_class("recent")
        return False

    def _toggle_visible(self):
        self.visible = not self.visible
        if self.visible:
            self.show_all()
        else:
            self.hide()
        return True

    # ---- evdev input ----
    def _scan_devices(self):
        opened = 0
        for path in sorted(glob.glob("/dev/input/event*")) + self.extra_devices:
            if path in self.devices:
                continue
            try:
                fd = os.open(path, os.O_RDONLY | os.O_NONBLOCK)
            except OSError:
                continue
            self.devices[path] = fd
            GLib.io_add_watch(fd, GLib.IO_IN, self._on_input, path)
            opened += 1
        return opened

    def _rescan_devices(self):
        self._scan_devices()  # pick up hot-plugged keyboards
        return True

    def _on_input(self, fd, condition, path):
        try:
            data = os.read(fd, EVENT_STRUCT.size * 64)
        except OSError:
            data = b""
        if not data:
            os.close(fd)
            self.devices.pop(path, None)
            return False
        for offset in range(0, len(data) - EVENT_STRUCT.size + 1,
                            EVENT_STRUCT.size):
            _, _, ev_type, code, value = EVENT_STRUCT.unpack_from(data, offset)
            if ev_type == EV_KEY and value in (0, 1):  # 2 = autorepeat
                self.set_key(code, pressed=(value == 1))
        return True

    # ---- demo (for screenshots / trying without a keyboard) ----
    def run_demo(self):
        # Hold Super, tap H J K L, then type "ksucala" and Enter.
        script = [
            (300, 125, True), (600, 35, True), (900, 35, False),
            (1100, 36, True), (1400, 36, False),
            (1600, 37, True), (1900, 37, False),
            (2100, 38, True), (2400, 38, False), (2600, 125, False),
            (3000, 50, True), (3250, 50, False),   # M
            (3400, 21, True), (3650, 21, False),   # Y
            (3800, 24, True), (4050, 24, False),   # O
            (4200, 31, True), (4450, 31, False),   # S
            (4700, 28, True), (5100, 28, False),   # Enter
        ]
        for delay, code, pressed in script:
            GLib.timeout_add(delay, self._demo_key, code, pressed)

    def _demo_key(self, code, pressed):
        self.set_key(code, pressed)
        return False


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--position", default="bottom-right",
                        choices=["bottom-right", "bottom-left",
                                 "top-right", "top-left"])
    parser.add_argument("--scale", type=float, default=1.0)
    parser.add_argument("--demo", action="store_true",
                        help="animate a sample key sequence")
    parser.add_argument("--device", action="append", default=[],
                        help="extra evdev device path to read (repeatable)")
    args = parser.parse_args()

    window = KeyboardMap(position=args.position, scale=args.scale,
                         extra_devices=args.device)
    window.connect("destroy", Gtk.main_quit)
    window.show_all()
    if not window.devices and not args.demo:
        print("keyboard-map: no readable /dev/input/event* devices. "
              "Add your user to the 'input' group and log in again.",
              file=sys.stderr)
    if args.demo:
        window.run_demo()
    Gtk.main()


if __name__ == "__main__":
    main()

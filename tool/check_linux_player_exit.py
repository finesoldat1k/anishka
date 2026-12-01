#!/usr/bin/env python3
"""Check real X11 input, rendered pixels and repeated native player teardown.

Build tool/player_exit_smoke.dart, then run this script under xvfb-run with
the executable and a short MP4 path. See third_party/media_kit_video/PATCHES.md.
"""

import argparse
import ctypes as C
import ctypes.util
import os
from pathlib import Path
import re
import selectors
import signal
import subprocess
import time


class WindowInput:
    def __init__(self):
        self.x = x = C.CDLL(ctypes.util.find_library("X11"))
        self.test = t = C.CDLL(ctypes.util.find_library("Xtst"))
        ptr, win = C.c_void_p, C.c_ulong
        x.XOpenDisplay.argtypes = [C.c_char_p]
        x.XOpenDisplay.restype = ptr
        x.XDefaultRootWindow.argtypes = [ptr]
        x.XDefaultRootWindow.restype = win
        x.XQueryTree.argtypes = [ptr, win, C.POINTER(win), C.POINTER(win), C.POINTER(C.POINTER(win)), C.POINTER(C.c_uint)]
        x.XFetchName.argtypes = [ptr, win, C.POINTER(C.c_char_p)]
        x.XGetGeometry.argtypes = [ptr, win, C.POINTER(win), C.POINTER(C.c_int), C.POINTER(C.c_int), C.POINTER(C.c_uint), C.POINTER(C.c_uint), C.POINTER(C.c_uint), C.POINTER(C.c_uint)]
        x.XSetInputFocus.argtypes = [ptr, win, C.c_int, win]
        x.XKeysymToKeycode.argtypes = [ptr, win]
        x.XKeysymToKeycode.restype = C.c_uint
        x.XFlush.argtypes = [ptr]
        x.XFree.argtypes = [ptr]
        x.XCloseDisplay.argtypes = [ptr]
        x.XGetImage.argtypes = [ptr, win, C.c_int, C.c_int, C.c_uint, C.c_uint, win, C.c_int]
        x.XGetImage.restype = ptr
        x.XGetPixel.argtypes = [ptr, C.c_int, C.c_int]
        x.XGetPixel.restype = C.c_ulong
        x.XDestroyImage.argtypes = [ptr]
        t.XTestFakeMotionEvent.argtypes = [ptr, C.c_int, C.c_int, C.c_int, win]
        t.XTestFakeButtonEvent.argtypes = [ptr, C.c_uint, C.c_int, win]
        t.XTestFakeKeyEvent.argtypes = [ptr, C.c_uint, C.c_int, win]
        self.display = x.XOpenDisplay(None)
        if not self.display:
            raise RuntimeError("Run this check under xvfb-run")
        self.root = x.XDefaultRootWindow(self.display)

    def focus(self):
        parent, root, count = C.c_ulong(), C.c_ulong(), C.c_uint()
        children = C.POINTER(C.c_ulong)()
        self.x.XQueryTree(self.display, self.root, C.byref(root), C.byref(parent), C.byref(children), C.byref(count))
        candidate = None
        try:
            for i in range(count.value):
                title = C.c_char_p()
                self.x.XFetchName(self.display, children[i], C.byref(title))
                if title:
                    name = title.value.decode(errors="replace")
                    self.x.XFree(title)
                    if name == "анишка":
                        candidate = children[i]
                        break
                # XFetchName may return a legacy STRING encoding for the
                # Cyrillic title. This display is isolated by xvfb-run.
                gx, gy = C.c_int(), C.c_int()
                width, height, border, depth = (C.c_uint() for _ in range(4))
                self.x.XGetGeometry(self.display, children[i], C.byref(root), C.byref(gx), C.byref(gy), C.byref(width), C.byref(height), C.byref(border), C.byref(depth))
                if (width.value, height.value) == (1280, 720):
                    candidate = children[i]
        finally:
            self.x.XFree(children)
        if candidate is not None:
            self.x.XSetInputFocus(self.display, candidate, 2, 0)
            self.x.XFlush(self.display)
            return
        raise RuntimeError("Application window not found")

    def click(self, at):
        self.test.XTestFakeMotionEvent(self.display, -1, *at, 0)
        self.test.XTestFakeButtonEvent(self.display, 1, 1, 0)
        self.test.XTestFakeButtonEvent(self.display, 1, 0, 0)
        self.x.XFlush(self.display)

    def key(self, symbol):
        code = self.x.XKeysymToKeycode(self.display, symbol)
        self.test.XTestFakeKeyEvent(self.display, code, 1, 0)
        self.test.XTestFakeKeyEvent(self.display, code, 0, 0)
        self.x.XFlush(self.display)

    def check_frame(self, taps):
        # Allow the accepted input to reach the compositor before reading the
        # marker. This detects a frozen raster thread even if Dart accepts taps.
        time.sleep(0.25)
        image = self.x.XGetImage(self.display, self.root, 100, 100, 1, 1, C.c_ulong(-1), 2)
        if not image:
            raise RuntimeError("Cannot read the window's frame")
        try:
            pixel = self.x.XGetPixel(image, 0, 0) & 0xFFFFFF
        finally:
            self.x.XDestroyImage(image)
        expected = 0x00FF00 if taps % 2 == 0 else 0xFF0000
        if pixel != expected:
            raise RuntimeError(f"Screen frozen after tap {taps}: {pixel:06x}, expected {expected:06x}")
        print(f"Frame updated after tap {taps}", flush=True)

    def close(self):
        self.x.XCloseDisplay(self.display)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("executable", type=Path)
    parser.add_argument("video", type=Path)
    parser.add_argument("--cycles", type=int, default=4)
    args = parser.parse_args()
    if args.cycles < 2:
        parser.error("At least two cycles are required to check both exit paths")
    input = WindowInput()
    env = os.environ | {"GDK_BACKEND": "x11", "ANISHKA_PLAYER_EXIT_VIDEO": str(args.video.resolve())}
    app = subprocess.Popen([str(args.executable.resolve())], env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, start_new_session=True)
    selector = selectors.DefaultSelector()
    selector.register(app.stdout, selectors.EVENT_READ)
    buffer = b""

    def receive(pattern, timeout=8):
        nonlocal buffer
        deadline = time.monotonic() + timeout
        while True:
            while b"\n" in buffer:
                line, buffer = buffer.split(b"\n", 1)
                text = line.decode(errors="replace")
                print(text, flush=True)
                if "Failed to bind EGL context" in text or "No render context set" in text:
                    raise RuntimeError(text)
                match = re.search(pattern, text)
                if match:
                    return match
            remaining = deadline - time.monotonic()
            if remaining <= 0 or not selector.select(remaining):
                raise RuntimeError(f"Timed out waiting for {pattern}")
            chunk = os.read(app.stdout.fileno(), 65536)
            if not chunk:
                raise RuntimeError(f"Application exited before {pattern}")
            buffer += chunk

    def home():
        return list(map(int, receive(r"SMOKE HOME (\d+) (\d+) (\d+) (\d+)", 20).groups()))

    def tap_received(count):
        receive(rf"SMOKE TAP {count}$")
        input.check_frame(count)

    try:
        coords = home()
        input.focus()
        input.click(coords[:2])
        tap_received(1)
        for cycle in range(args.cycles):
            input.click(coords[2:])
            receive(r"SMOKE PLAYING", 20)
            if cycle % 2 == 0:
                input.key(0xFF1B)  # Escape
            else:
                input.click((38, 32))  # Player's back button.
            coords = home()
            input.click(coords[:2])
            tap_received(cycle * 2 + 2)
            input.key(0xFF09)  # Tab
            if receive(r"SMOKE FOCUS (probe|opener)")[1] != "probe":
                input.key(0xFF09)
                receive(r"SMOKE FOCUS probe")
            input.key(0xFF0D)  # Enter
            tap_received(cycle * 2 + 3)
        # Include libmpv's delayed destruction before the last physical click.
        for _ in range(3):
            receive(r"SMOKE TICK", 3)
        input.click(coords[:2])
        tap_received(args.cycles * 2 + 2)
        print(f"PASS: {args.cycles} play/exit cycles, native mouse and keyboard, rendered frames and delayed disposal")
    finally:
        if app.poll() is None:
            os.killpg(app.pid, signal.SIGTERM)
        try:
            app.wait(timeout=5)
        except subprocess.TimeoutExpired:
            os.killpg(app.pid, signal.SIGKILL)
            app.wait(timeout=5)
        selector.close()
        app.stdout.close()
        input.close()


if __name__ == "__main__":
    main()

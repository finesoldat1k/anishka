#!/usr/bin/env python3
"""Check the packaged application's actual X11 window under xvfb-run."""

import os
from pathlib import Path
import re
import signal
import subprocess
import sys


executable = Path(sys.argv[1]).resolve()
environment = os.environ | {
    "GDK_BACKEND": "x11",
    "LIBGL_ALWAYS_SOFTWARE": "1",
    "APPIMAGE_EXTRACT_AND_RUN": "1",
    "LC_ALL": "C.UTF-8",
    "LANG": "C.UTF-8",
}
process = subprocess.Popen(
    [str(executable)],
    env=environment,
    stdout=subprocess.PIPE,
    stderr=subprocess.STDOUT,
    text=True,
    start_new_session=True,
)
try:
    try:
        output = process.communicate(timeout=8)[0]
        raise RuntimeError(f"Application exited with {process.returncode}:\n{output}")
    except subprocess.TimeoutExpired:
        windows = subprocess.check_output(
            ["xwininfo", "-root", "-tree"], env=environment, text=True
        )
        if not re.search(r'"анишка".*\d+x\d+\+', windows):
            raise RuntimeError(f"Application window was not created:\n{windows}")
        print(f"Window created successfully: {executable.name}")
finally:
    if process.poll() is None:
        os.killpg(process.pid, signal.SIGTERM)
    try:
        output = process.communicate(timeout=5)[0]
    except subprocess.TimeoutExpired:
        os.killpg(process.pid, signal.SIGKILL)
        output = process.communicate()[0]
    print(output)

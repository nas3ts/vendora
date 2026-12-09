#!/usr/bin/env python3
"""Show the Plasma OSD for Touch Bar brightness changes.

The root t1-touchbar daemon cannot reach the per-user D-Bus session: the
session socket lives in a 0700 runtime directory and dbus-broker rejects
connections from another uid. So the daemon publishes "screen NN" / "kbd NN"
to /run/t1-touchbar-osd, and this watcher -- started inside the desktop
session by t1-osd-relay.service -- turns each change into the matching
org.kde.osdService call.

Polling a one-line file a few times a second is cheaper and far less fragile
than running a privilege-dropping D-Bus relay inside the root daemon.
"""

import subprocess
import time

PATH = "/run/t1-touchbar-osd"
INTERVAL = 0.2
METHODS = {
    "screen": "brightnessChanged",
    "kbd": "keyboardBrightnessChanged",
}


def log(msg):
    print(f"t1-osd-relay: {msg}", flush=True)


def main():
    last = None
    warned = False
    while True:
        try:
            with open(PATH) as f:
                line = f.read().strip()
        except OSError:
            # Daemon is not running with --osd (or just restarted).
            last = None
            time.sleep(INTERVAL)
            continue

        if line and line != last:
            last = line
            try:
                kind, percent = line.split()
                percent = max(0, min(100, int(percent)))
                method = METHODS[kind]
            except (ValueError, KeyError):
                continue

            try:
                subprocess.run(
                    ["dbus-send", "--session", "--type=method_call",
                     "--dest=org.kde.plasmashell", "/org/kde/osdService",
                     "org.kde.osdService." + method,
                     "int32:%d" % percent],
                    timeout=2, check=False,
                    stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
                warned = False
            except (OSError, subprocess.SubprocessError) as e:
                if not warned:
                    log(f"cannot call plasmashell: {e}")
                    warned = True

        time.sleep(INTERVAL)


if __name__ == "__main__":
    try:
        main()
    except KeyboardInterrupt:
        pass

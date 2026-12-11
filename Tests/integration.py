#!/usr/bin/env python3
"""Check expiry, cleanup, crash recovery, and preference ownership without changing system preferences."""
import json
import os
from pathlib import Path
import re
import select
import signal
import subprocess
import sys
import tempfile
import time

EXECUTABLE = Path(sys.argv[1]).resolve()
ROOT = Path(tempfile.mkdtemp(prefix="awake-tests-", dir=Path(__file__).parent))
checks = []


def check(condition, message):
    if not condition:
        raise AssertionError(message)
    checks.append(message)
    print("PASS", message, flush=True)


def launch(name, value=300, seconds=30, extras=None, mode="--guard"):
    directory = ROOT / name
    directory.mkdir(exist_ok=True)
    prefs = directory / "preferences.json"
    if not prefs.exists():
        initial = {} if value is None else {"idleTime": value}
        initial.update(extras or {})
        prefs.write_text(json.dumps(initial))
    process = subprocess.Popen(
        [str(EXECUTABLE), mode, str(directory), str(prefs), str(seconds)],
        stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
        text=True, bufsize=1,
    )
    assert select.select([process.stdout], [], [], 10)[0], "guard readiness timed out"
    first = json.loads(process.stdout.readline())
    return process, prefs, first


def read(prefs):
    return json.loads(prefs.read_text()).get("idleTime")


def stop(process):
    process.stdin.close()
    process.wait(timeout=10)
    assert process.returncode == 0, process.stderr.read()


def assertions(pid):
    output = subprocess.check_output(["/usr/bin/pmset", "-g", "assertions"], text=True)
    return "\n".join(line for line in output.splitlines() if re.search(rf"pid {pid}\(", line))


def eventually(predicate, seconds=6):
    end = time.monotonic() + seconds
    while time.monotonic() < end:
        if predicate():
            return True
        time.sleep(0.1)
    return False


p, prefs, ready = launch("normal")
check(ready["state"] == "ready" and read(prefs) == 0, "start pauses the screen saver")
pid = ready["caffeinatePID"]
check(eventually(lambda: "PreventUserIdleSystemSleep" in assertions(pid)
                 and "PreventUserIdleDisplaySleep" in assertions(pid)),
      "real caffeinate holds system and display sleep assertions")
stop(p)
check(read(prefs) == 300, "toggle off restores the original 300-second setting")
check(eventually(lambda: not assertions(pid)), "toggle off removes its own power assertions")

p, prefs, _ = launch("expiry", seconds=2)
p.wait(timeout=8)
check(p.returncode == 0 and read(prefs) == 300, "deadline automatically restores the setting")

p, prefs, _ = launch("absent", value=None)
stop(p)
check(read(prefs) is None, "an originally absent preference stays absent after cleanup")

p, prefs, _ = launch("manual-edit")
prefs.write_text(json.dumps({"idleTime": 120}))
stop(p)
check(read(prefs) == 120, "cleanup preserves a screen saver setting changed by the user")

p, prefs, _ = launch("term")
p.send_signal(signal.SIGTERM)
p.wait(timeout=8)
check(p.returncode == 0 and read(prefs) == 300, "SIGTERM restores the original setting")

p, prefs, ready = launch("crash")
p.kill()
p.wait(timeout=5)
check(eventually(lambda: not assertions(ready["caffeinatePID"])),
      "caffeinate exits when the owning guard is killed")
recovery, _, recovered = launch("crash", mode="--recover")
recovery.wait(timeout=5)
check(recovered["state"] == "recovered" and read(prefs) == 300,
      "relaunch recovers the saved setting after an uncatchable guard crash")

p, prefs, _ = launch("exclusive")
second, _, failed = launch("exclusive")
second.wait(timeout=5)
check(second.returncode == 1 and failed["state"] == "error" and read(prefs) == 0,
      "a second session cannot overwrite the first session's backup")
stop(p)
check(read(prefs) == 300, "exclusive session still restores the true original value")

p, prefs, ready = launch("managed", extras={"managed": 1})
check(ready["state"] == "ready" and not ready["screenSaverPaused"] and read(prefs) == 300,
      "managed policy is preserved and explicitly reported in keep-awake-only mode")
stop(p)

p, prefs, failed = launch("write-failure", extras={"failDisable": 1})
p.wait(timeout=5)
check(p.returncode == 1 and failed["state"] == "error" and read(prefs) == 300,
      "a failed screen saver write rolls back activation")

p, prefs, ready = launch("lid-close")
prefs.write_text(json.dumps({"idleTime": 0, "lidClosed": 1}))
p.wait(timeout=6)
check(p.returncode == 0 and read(prefs) == 300,
      "closing the lid automatically stops the session and restores preferences")
check(eventually(lambda: not assertions(ready["caffeinatePID"])),
      "closing the lid removes the real caffeinate assertions")
prefs.write_text(json.dumps({"idleTime": 300, "lidClosed": 0}))
check(p.poll() == 0 and not (prefs.parent / "session.plist").exists(),
      "opening the lid leaves the completed session off")

p, prefs, stopped = launch("initially-closed", extras={"lidClosed": 1})
p.wait(timeout=5)
check(p.returncode == 0 and stopped["state"] == "stopped" and read(prefs) == 300,
      "a closed lid prevents a new session from starting")

p, prefs, _ = launch("managed-lid-close", extras={"managed": 1})
prefs.write_text(json.dumps({"idleTime": 300, "managed": 1, "lidClosed": 1}))
p.wait(timeout=6)
check(p.returncode == 0 and read(prefs) == 300,
      "lid-close auto-off also works with managed screen saver preferences")

p, prefs, ready = launch("eight-hour-preset", seconds=28800)
remaining = ready["expiresAt"] + 978307200 - time.time()
check(28790 < remaining <= 28800, "eight-hour session uses a real eight-hour guard deadline")
stop(p)
check(read(prefs) == 300, "leaving the eight-hour preset restores the original preferences")

print(f"\n{len(checks)} lifecycle checks passed. Test data: {ROOT}")

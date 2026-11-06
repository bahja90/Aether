"""Run the actual packaged macOS executable; fail if it quits during startup.

This supplements model tests. It is not a substitute for testing on the
customer's macOS version or checking interactive Settings transitions.
"""
import pathlib
import subprocess
import sys
import tempfile

binary = pathlib.Path(sys.argv[1]).resolve()
if not binary.is_file():
    raise SystemExit(f"Missing app binary: {binary}")

for appearance, menu_bar in [("System", "YES"), ("Dark", "NO")]:
    with tempfile.TemporaryFile(mode="w+") as log:
        process = subprocess.Popen([
            str(binary),
            "-Aether.CompletedOnboarding", "YES",
            "-Aether.RestoreOnLaunch", "NO",
            "-Aether.Appearance", appearance,
            "-Aether.ShowMenuBar", menu_bar,
        ], stdout=log, stderr=subprocess.STDOUT)
        try:
            try:
                code = process.wait(timeout=20)
            except subprocess.TimeoutExpired:
                print(f"PASS: packaged app survived 20s, theme={appearance}, menu={menu_bar}", flush=True)
            else:
                log.seek(0)
                print(log.read(), file=sys.stderr)
                raise SystemExit(f"App exited during startup: {code}, theme={appearance}, menu={menu_bar}")
        finally:
            if process.poll() is None:
                process.terminate()
                try:
                    process.wait(timeout=5)
                except subprocess.TimeoutExpired:
                    process.kill()
                    process.wait()

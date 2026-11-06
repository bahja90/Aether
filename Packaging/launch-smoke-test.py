"""Run the actual packaged macOS executable; fail if it quits during startup.

This supplements model tests. It is not a substitute for testing on the
customer's macOS version or checking interactive Settings transitions.
"""
import pathlib
import subprocess
import sys
import tempfile
import os
import time

binary = pathlib.Path(sys.argv[1]).resolve()
if not binary.is_file():
    raise SystemExit(f"Missing app binary: {binary}")

for appearance, menu_bar in [("System", "YES"), ("Dark", "NO")]:
    with tempfile.TemporaryDirectory(prefix="aether-smoke-") as directory, tempfile.TemporaryFile(mode="w+") as log:
        heartbeat = pathlib.Path(directory) / "heartbeat"
        environment = dict(os.environ, AETHER_SMOKE_HEARTBEAT=str(heartbeat))
        process = subprocess.Popen([
            str(binary),
            "-Aether.CompletedOnboarding", "YES",
            "-Aether.RestoreOnLaunch", "NO",
            "-Aether.Appearance", appearance,
            "-Aether.ShowMenuBar", menu_bar,
        ], stdout=log, stderr=subprocess.STDOUT, env=environment)
        try:
            try:
                started = time.monotonic()
                previous = None
                observed = 0
                while time.monotonic() - started < 30:
                    time.sleep(1)
                    if process.poll() is not None:
                        raise RuntimeError(f"App exited during startup: {process.returncode}")
                    if heartbeat.exists():
                        stamp = heartbeat.read_text()
                        if stamp != previous:
                            observed += 1
                            previous = stamp
                        age = time.time() - heartbeat.stat().st_mtime
                        if age > 5:
                            raise RuntimeError(f"Main run loop unresponsive for {age:.1f}s")
                    elif time.monotonic() - started > 10:
                        raise RuntimeError("App never produced a main-run-loop heartbeat")
                if observed < 15:
                    raise RuntimeError(f"Too few responsive main-loop samples: {observed}")
                print(f"PASS: main loop responsive for 30s ({observed} samples), theme={appearance}, menu={menu_bar}", flush=True)
            except RuntimeError as error:
                log.seek(0)
                print(log.read(), file=sys.stderr)
                raise SystemExit(str(error))
        finally:
            if process.poll() is None:
                process.terminate()
                try:
                    process.wait(timeout=5)
                except subprocess.TimeoutExpired:
                    process.kill()
                    process.wait()

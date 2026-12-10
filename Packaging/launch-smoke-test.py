"""Run the actual packaged macOS executable; fail if it quits during startup.

This supplements model tests. It is not a substitute for testing on the
customer's macOS version or checking interactive Settings transitions.

Also samples resident memory once per second. The run fails if the peak
exceeds AETHER_MAX_RSS_MB (default 1024) or memory keeps growing by more than
AETHER_MAX_RSS_GROWTH_MB (default 256) between the 10 s and 30 s marks, which
would indicate the runaway-UI-update pattern seen in 0.39 (2.3 GB footprint).
"""
import pathlib
import subprocess
import sys
import tempfile
import os
import time

MAX_RSS_MB = float(os.environ.get("AETHER_MAX_RSS_MB", "1024"))
MAX_GROWTH_MB = float(os.environ.get("AETHER_MAX_RSS_GROWTH_MB", "256"))


def resident_mb(pid):
    """Resident set size in MB from ps (KB units on macOS); None if unavailable."""
    try:
        out = subprocess.run(["ps", "-o", "rss=", "-p", str(pid)], capture_output=True, text=True, timeout=5).stdout.strip()
        return int(out) / 1024 if out else None
    except (subprocess.SubprocessError, ValueError):
        return None


binary = pathlib.Path(sys.argv[1]).resolve()
if not binary.is_file():
    raise SystemExit(f"Missing app binary: {binary}")

for appearance, menu_bar in [("System", "YES"), ("Dark", "NO")]:
    with tempfile.TemporaryDirectory(prefix="aether-smoke-") as directory, tempfile.TemporaryFile(mode="w+") as log:
        heartbeat = pathlib.Path(directory) / "heartbeat"
        # Isolated data (#38): a fresh Application Support folder and an in-memory catalog key, so
        # the run never reads or rewrites the developer's library and never shows a keychain prompt.
        environment = dict(os.environ, AETHER_SMOKE_HEARTBEAT=str(heartbeat),
                           AETHER_SMOKE_DATA_DIRECTORY=str(pathlib.Path(directory) / "Application Support"))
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
                memory = []
                while time.monotonic() - started < 30:
                    time.sleep(1)
                    if process.poll() is not None:
                        raise RuntimeError(f"App exited during startup: {process.returncode}")
                    rss = resident_mb(process.pid)
                    if rss is not None:
                        memory.append((time.monotonic() - started, rss))
                        if rss > MAX_RSS_MB:
                            raise RuntimeError(f"Resident memory {rss:.0f} MB exceeds {MAX_RSS_MB:.0f} MB")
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
                if len(memory) < 15:
                    raise RuntimeError(f"Too few memory samples: {len(memory)}")
                early = min(rss for t, rss in memory if 8 <= t <= 12) if any(8 <= t <= 12 for t, _ in memory) else memory[0][1]
                late = memory[-1][1]
                peak = max(rss for _, rss in memory)
                if late - early > MAX_GROWTH_MB:
                    raise RuntimeError(f"Memory grew {late - early:.0f} MB between 10s and 30s (limit {MAX_GROWTH_MB:.0f} MB)")
                print(f"PASS: main loop responsive for 30s ({observed} samples), theme={appearance}, menu={menu_bar}; "
                      f"memory peak {peak:.0f} MB, 10s {early:.0f} MB -> 30s {late:.0f} MB", flush=True)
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

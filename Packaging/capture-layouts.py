"""Capture actual native SwiftUI layouts inside one approved macOS build.

Generated PNGs require human review; file existence alone is not visual correctness.
Uses a separate temporary media library, never the operator's real imports.
"""
import json
import os
import pathlib
import subprocess
import sys
import tempfile

binary = pathlib.Path(sys.argv[1]).resolve()
output = pathlib.Path(sys.argv[2]).resolve()
output.mkdir(parents=True, exist_ok=True)
with tempfile.TemporaryDirectory(prefix="aether-layout-fixtures-") as fixtures:
    environment = dict(os.environ, AETHER_LAYOUT_CAPTURE_DIRECTORY=str(output), AETHER_TEST_LIBRARY_PATH=fixtures)
    result = subprocess.run([
        str(binary), "-Aether.CompletedOnboarding", "YES", "-Aether.RestoreOnLaunch", "NO",
        "-Aether.ShowMenuBar", "NO", "-Aether.AnimatePreviews", "NO",
    ], env=environment, timeout=600, check=True)
if os.environ.get("AETHER_STORE_SCREENSHOTS") == "YES":
    report = json.loads((output / "store-complete.json").read_text())
    assert len(report["files"]) == 7
    for name in report["files"]:
        assert (output / name).stat().st_size > 1000
    print(json.dumps(report, indent=2))
    raise SystemExit(0)
report_path = output / "complete.json"
if not report_path.exists():
    failure = output / "failure.json"
    raise SystemExit(failure.read_text() if failure.exists() else "Native capture did not complete")
report = json.loads(report_path.read_text())
assert len(report["captures"]) == 80, "Missing native layout captures"
for capture in report["captures"]:
    assert (output / capture["file"]).stat().st_size > 1000, capture["file"]
too_big = [c["file"] for c in report["macBooks"]
           if float(c["windowWidth"]) > float(c["screenWidth"]) or float(c["windowHeight"]) > float(c["visibleHeight"])]
too_big += [p["file"] for p in report["panels"] if float(p["height"]) > float(p["visibleHeight"])]
assert len(report["macBooks"]) == 13 * 9 and report["panels"], "Missing MacBook captures"
assert not too_big, f"Does not fit the screen: {too_big}"
print(f"PASS: {len(report['macBooks'])} main-window captures at 13 MacBook screen sizes and {len(report['panels'])} sheets and windows fit.")
print("PASS: generated 80 native Light/Dark layout captures. Human visual review is still required.")

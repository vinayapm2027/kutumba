"""Choose only the generated test file on the disposable Actions emulator."""
import os
import re
import subprocess
import time
import xml.etree.ElementTree as ET


def shell(*args):
    return subprocess.check_output(
        ["adb", "-s", "emulator-5554", "shell", *args],
        text=True, timeout=30,
    )


def documents_open():
    return re.search(
        r"mCurrentFocus=.*com\.(?:google\.)?android\.documentsui/",
        shell("dumpsys", "window"),
    )


def main():
    if os.environ.get("GITHUB_ACTIONS") != "true" or not any(
        shell("getprop", prop).strip() == "1"
        for prop in ("ro.boot.qemu", "ro.kernel.qemu")
    ):
        raise RuntimeError("This helper is only for the disposable Actions emulator.")
    picked = 0
    deadline = time.monotonic() + 800
    # Flutter tests cannot themselves tap the native Android DocumentsUI.
    while time.monotonic() < deadline:
        time.sleep(2)
        if not documents_open():
            continue
        try:
            shell("uiautomator", "dump", "/data/local/tmp/selection.xml")
            root = ET.fromstring(shell("cat", "/data/local/tmp/selection.xml"))
        except (ET.ParseError, subprocess.SubprocessError):
            continue
        for item in root.iter("node"):
            if item.get("package") not in ("com.android.documentsui",
                                           "com.google.android.documentsui"):
                continue
            name = item.get("text", "") + " " + item.get("content-desc", "")
            if not re.search(r"\bKutumbaFund(?:\.png)?\b", name, re.I):
                continue
            bounds = [int(v) for v in re.findall(r"\d+", item.get("bounds", ""))]
            if len(bounds) != 4 or not documents_open():
                continue
            x1, y1, x2, y2 = bounds
            shell("input", "tap", str((x1 + x2) // 2), str((y1 + y2) // 2))
            picked += 1
            print(f"Selected the generated fund in Android DocumentsUI ({picked}).", flush=True)
            if picked == 2:
                return
            break
        else:
            # Only log system view identifiers, never user content.
            ids = {e.get("resource-id") for e in root.iter("node") if e.get("resource-id")}
            print("Awaiting generated image", sorted(ids)[:20], flush=True)
    raise RuntimeError("The generated image was not selected twice.")


if __name__ == "__main__":
    main()

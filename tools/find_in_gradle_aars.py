#!/usr/bin/env python3
"""Prints the Google Play services / UMP artifacts in the Gradle cache whose
classes contain a byte string (AAR -> classes.jar -> *.class, nested zips
read in memory). Used to prove where a string found in the app's dex comes
from (export_release.sh). usage: find_in_gradle_aars.py <string> [cache_dir]"""
import io
import os
import sys
import zipfile


def contains(data: bytes, needle: bytes, depth: int = 0) -> bool:
    if needle in data:
        return True
    if depth > 2 or data[:2] != b"PK":
        return False
    try:
        with zipfile.ZipFile(io.BytesIO(data)) as z:
            return any(contains(z.read(i), needle, depth + 1) for i in z.infolist() if not i.is_dir())
    except zipfile.BadZipFile:
        return False


def main() -> int:
    needle = sys.argv[1].encode()
    root = sys.argv[2] if len(sys.argv) > 2 else os.path.expanduser("~/.gradle/caches/modules-2/files-2.1")
    hits = 0
    for d, _, files in os.walk(root):
        if not any(g in d for g in ("com.google.android.gms", "com.google.android.ump")):
            continue
        for f in files:
            if f.endswith((".aar", ".jar")):
                p = os.path.join(d, f)
                with open(p, "rb") as fh:
                    if contains(fh.read(), needle):
                        print(os.path.relpath(p, root))
                        hits += 1
    return 0 if hits else 1


if __name__ == "__main__":
    sys.exit(main())

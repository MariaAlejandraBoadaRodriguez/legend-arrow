#!/usr/bin/env python3
"""Lists every AdMob app/unit ID inside a bundle or APK, per zip entry
(uncompressed). Prints "<entry>\t<id>"; the owner's IDs are shown as
OWNER:<app|unit> (they are not printed in CI logs). Used by export_release.sh.

usage: scan_ad_ids.py <archive> [--owner-publisher ca-app-pub-...]"""
import re
import sys
import zipfile

ID = re.compile(rb"ca-app-pub-[0-9]{16}[~/][0-9]+")


def main() -> int:
    path = sys.argv[1]
    owner = sys.argv[sys.argv.index("--owner-publisher") + 1] if "--owner-publisher" in sys.argv else ""
    with zipfile.ZipFile(path) as z:
        for info in z.infolist():
            if info.is_dir():
                continue
            data = z.read(info)
            for m in sorted(set(ID.findall(data))):
                s = m.decode()
                if owner and s.startswith(owner):
                    s = "OWNER:" + ("app" if s[len(owner)] == "~" else "unit")
                print(f"{info.filename}\t{s}")
    return 0


if __name__ == "__main__":
    sys.exit(main())

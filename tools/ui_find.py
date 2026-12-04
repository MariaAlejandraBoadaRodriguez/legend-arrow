#!/usr/bin/env python3
"""Find a node in a `uiautomator dump` XML by text / content-desc / resource-id.

    ui_find.py dump.xml REGEX [REGEX ...]

Each REGEX is tried in order (case-insensitive, full match against the
node's text, then content-desc, then the last part of its resource-id).
Prints "<x> <y> <label>" (centre of the node's bounds) for the first match
and exits 0; exits 1 when nothing matches or the XML is unreadable. Used by
scripts/android_e2e.sh to answer Google's consent forms and close test ads,
which are native/WebView UI outside the Godot surface.
"""
import re
import sys
import xml.etree.ElementTree as ET


def nodes(path):
    try:
        root = ET.parse(path).getroot()
    except (ET.ParseError, OSError):
        return []
    return list(root.iter("node"))


def centre(bounds):
    m = re.match(r"\[(\d+),(\d+)\]\[(\d+),(\d+)\]", bounds or "")
    if not m:
        return None
    x1, y1, x2, y2 = map(int, m.groups())
    if x2 <= x1 or y2 <= y1:
        return None
    return (x1 + x2) // 2, (y1 + y2) // 2


def main(argv):
    if len(argv) < 3:
        print(__doc__, file=sys.stderr)
        return 2
    ns = nodes(argv[1])
    for pattern in argv[2:]:
        rx = re.compile(pattern, re.IGNORECASE)
        for n in ns:
            rid = (n.get("resource-id") or "").split("/")[-1]
            for label in (n.get("text"), n.get("content-desc"), rid):
                label = (label or "").strip()
                if label and rx.fullmatch(label):
                    c = centre(n.get("bounds"))
                    if c:
                        print(f"{c[0]} {c[1]} {re.sub(r'[^A-Za-z0-9 _-]', '_', label)[:40]}")
                        return 0
    return 1


if __name__ == "__main__":
    sys.exit(main(sys.argv))

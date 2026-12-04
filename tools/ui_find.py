#!/usr/bin/env python3
"""Find a node in a `uiautomator dump` XML by text / content-desc / resource-id.

    ui_find.py dump.xml REGEX [REGEX ...]
    ui_find.py dump.xml --list      (all labels, "[c]" = clickable; diagnostics)
    ui_find.py dump.xml --focused   (label of the focused node)
    ui_find.py dump.xml --has REGEX...  (exit 0 if any label matches, any bounds)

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
    # Degenerate boxes: Google's privacy-options WebView sometimes reports
    # [0,0][2,2] or zero-width bounds for real buttons (CI run 47300756262);
    # tapping there hits nothing. Treat them as "not located yet".
    if x2 - x1 < 8 or y2 - y1 < 8:
        return None
    return (x1 + x2) // 2, (y1 + y2) // 2


def listing(ns):
    """Every labelled node: "label [clickable]" (diagnostics, no tap)."""
    out = []
    for n in ns:
        for label in (n.get("text"), n.get("content-desc")):
            label = (label or "").strip()
            if label:
                out.append(re.sub(r"[^A-Za-z0-9 _-]", "_", label)[:50]
                           + (" [c " + (n.get("bounds") or "") + "]" if n.get("clickable") == "true" else ""))
    return out


def main(argv):
    if len(argv) >= 4 and argv[2] == "--has":
        # Exit 0 if a node's text/content-desc fully matches a REGEX, whatever
        # its bounds (the button exists even if it cannot be located).
        rxs = [re.compile(p, re.IGNORECASE) for p in argv[3:]]
        for n in nodes(argv[1]):
            for label in (n.get("text"), n.get("content-desc")):
                if any(rx.fullmatch((label or "").strip()) for rx in rxs):
                    return 0
        return 1
    if len(argv) == 3 and argv[2] == "--focused":
        # Label of the node with input focus ("" if none): keyboard fallback
        # when a WebView reports unusable bounds.
        for n in nodes(argv[1]):
            if n.get("focused") == "true":
                for label in (n.get("text"), n.get("content-desc")):
                    if (label or "").strip():
                        print(label.strip())
                        return 0
        return 1
    if len(argv) == 3 and argv[2] == "--list":
        print(" | ".join(listing(nodes(argv[1]))))
        return 0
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

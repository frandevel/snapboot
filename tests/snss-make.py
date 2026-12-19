#!/usr/bin/env python3
"""Writes a synthetic Chromium session file (SNSS) for the tests. No real session is used.

Usage: snss-make.py OUT SPEC_JSON
SPEC: {"windows": [{"tabs": [{"url": ..., "title": ..., "back": [[url, title], ...]}], "active": 0,
                    "closed": false}], "closed_tabs": [[window, tab]]}
"back" adds earlier navigations of the tab (the last one is the current page).
"""
import json
import struct
import sys


def pickle(*fields):
    body = b""
    for kind, v in fields:
        if kind == "i":
            body += struct.pack("<i", v)
        elif kind == "s":
            b = v.encode("utf-8")
            body += struct.pack("<i", len(b)) + b + b"\0" * ((4 - len(b) % 4) % 4)
        elif kind == "s16":
            b = v.encode("utf-16-le")
            body += struct.pack("<i", len(v)) + b + b"\0" * ((4 - len(b) % 4) % 4)
    return struct.pack("<I", len(body)) + body


def cmd(cid, payload):
    return struct.pack("<H", len(payload) + 1) + bytes([cid]) + payload


def main():
    out, spec = sys.argv[1], json.loads(sys.argv[2])
    data = b"SNSS" + struct.pack("<i", 3)
    tab_id = 100
    closed_tabs = []
    for w, win in enumerate(spec["windows"], start=1):
        for idx, tab in enumerate(win["tabs"]):
            tab_id += 1
            data += cmd(0, struct.pack("<ii", w, tab_id))           # tab -> window
            data += cmd(2, struct.pack("<ii", tab_id, idx))         # position in the window
            navs = [tuple(x) for x in tab.get("back", [])] + [(tab["url"], tab["title"])]
            for n, (url, title) in enumerate(navs):
                # tab, index, url, title, then fields this reader does not use
                data += cmd(6, pickle(("i", tab_id), ("i", n), ("s", url), ("s16", title), ("s", "state"), ("i", 1)))
            data += cmd(7, struct.pack("<ii", tab_id, len(navs) - 1))
            if tab.get("closed"):
                closed_tabs.append(tab_id)
        data += cmd(8, struct.pack("<ii", w, win.get("active", 0)))  # active tab
        data += cmd(9, struct.pack("<ii", w, 0))                      # window type (ignored)
        if win.get("closed"):
            data += cmd(17, struct.pack("<iq", w, 0))
    for t in closed_tabs:
        data += cmd(16, struct.pack("<iq", t, 0))
    with open(out, "wb") as f:
        f.write(data)


if __name__ == "__main__":
    main()

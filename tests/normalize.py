#!/usr/bin/env python3
"""Normalize a Dolet-exported MusicXML file so exports can be diffed.

- Accepts UTF-16 (with BOM, as Sibelius writes) or UTF-8; writes UTF-8 without BOM.
- CRLF -> LF. Lone CRs inside text are kept (they are real content).
- Rewrites the XML declaration's encoding to UTF-8 so xmllint can parse it.
- Drops volatile lines: <software>Sibelius x.y</software> and <encoding-date>.
- With --mask-layout, also drops whole <defaults>, <print>, <system-layout> and
  <staff-layout> elements. Their contents come from the Sibelius version and the
  score's house style rather than from Dolet, so a Sibelius upgrade would otherwise
  fail every case at once. Dolet writes one element per line, so masking is done
  on lines: a masked element runs from its opening tag line to its closing tag line.

Usage: normalize.py [--mask-layout] <in.musicxml> [out.musicxml]   (stdout if no out)
"""
import re
import sys

VOLATILE = re.compile(r"^\s*<(software>Sibelius \d|encoding-date>)")
LAYOUT_ELEMENTS = ("defaults", "print", "system-layout", "staff-layout")
LAYOUT_OPEN = re.compile(r"^\s*<(%s)(\s[^>]*?)?(/?)>" % "|".join(LAYOUT_ELEMENTS))


def mask_layout(lines):
    """Drop every line belonging to a layout element (see LAYOUT_ELEMENTS)."""
    out = []
    closing = None
    for line in lines:
        if closing is not None:
            if re.match(r"^\s*</%s>" % closing, line):
                closing = None
            continue
        m = LAYOUT_OPEN.match(line)
        if m:
            if m.group(3) != "/":
                closing = m.group(1)
            continue
        out.append(line)
    return out


def normalize(data: bytes, mask: bool = False) -> str:
    if data[:2] in (b"\xff\xfe", b"\xfe\xff"):
        text = data.decode("utf-16")
    else:
        text = data.decode("utf-8-sig")
    text = text.lstrip("﻿").replace("\r\n", "\n")
    lines = text.split("\n")
    if lines and "encoding='UTF-16'" in lines[0]:
        lines[0] = lines[0].replace("encoding='UTF-16'", "encoding='UTF-8'")
    lines = [l for l in lines if not VOLATILE.match(l)]
    if mask:
        lines = mask_layout(lines)
    out = "\n".join(lines)
    if not out.endswith("\n"):
        out += "\n"
    return out


def main() -> int:
    args = sys.argv[1:]
    mask = False
    if args and args[0] == "--mask-layout":
        mask = True
        args = args[1:]
    if not args:
        print(__doc__, file=sys.stderr)
        return 2
    result = normalize(open(args[0], "rb").read(), mask)
    if len(args) > 1:
        with open(args[1], "w", encoding="utf-8", newline="\n") as f:
            f.write(result)
    else:
        sys.stdout.write(result)
    return 0


if __name__ == "__main__":
    sys.exit(main())

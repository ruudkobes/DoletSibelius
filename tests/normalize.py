#!/usr/bin/env python3
"""Normalize a Dolet-exported MusicXML file so exports can be diffed.

- Accepts UTF-16 (with BOM, as Sibelius writes) or UTF-8; writes UTF-8 without BOM.
- CRLF -> LF. Lone CRs inside text are kept (they are real content).
- Rewrites the XML declaration's encoding to UTF-8 so xmllint can parse it.
- Drops volatile lines: <software>Sibelius x.y</software> and <encoding-date>.

Usage: normalize.py <in.musicxml> [out.musicxml]   (stdout if no out)
"""
import re
import sys

VOLATILE = re.compile(r"^\s*<(software>Sibelius \d|encoding-date>)")


def normalize(data: bytes) -> str:
    if data[:2] in (b"\xff\xfe", b"\xfe\xff"):
        text = data.decode("utf-16")
    else:
        text = data.decode("utf-8-sig")
    text = text.lstrip("﻿").replace("\r\n", "\n")
    lines = text.split("\n")
    if lines and "encoding='UTF-16'" in lines[0]:
        lines[0] = lines[0].replace("encoding='UTF-16'", "encoding='UTF-8'")
    lines = [l for l in lines if not VOLATILE.match(l)]
    out = "\n".join(lines)
    if not out.endswith("\n"):
        out += "\n"
    return out


def main() -> int:
    if len(sys.argv) < 2:
        print(__doc__, file=sys.stderr)
        return 2
    result = normalize(open(sys.argv[1], "rb").read())
    if len(sys.argv) > 2:
        with open(sys.argv[2], "w", encoding="utf-8", newline="\n") as f:
            f.write(result)
    else:
        sys.stdout.write(result)
    return 0


if __name__ == "__main__":
    sys.exit(main())

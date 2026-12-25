#!/usr/bin/env python3
"""Prepend the vendor FSBL's BL33 header to a raw U-Boot image."""

import argparse
import struct
from pathlib import Path

HEADER_SIZE = 32


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("input", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--text-base", type=lambda value: int(value, 0), required=True)
    args = parser.parse_args()

    payload = args.input.read_bytes()
    if not payload or args.text_base < HEADER_SIZE:
        parser.error("U-Boot must be nonempty and its text base must fit the header")
    # FSBL enters at run address + 32, so the linked image starts at text-base.
    header = struct.pack("<I4sIIQII", 0, b"BL33", 0, len(payload) + HEADER_SIZE,
                         args.text_base - HEADER_SIZE, 0, 0)
    args.output.write_bytes(header + payload)


if __name__ == "__main__":
    main()

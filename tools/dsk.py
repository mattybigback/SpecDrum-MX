"""CPC disc images: a standard DSK in the DATA format, holding files with
AMSDOS headers.

    write_disc("amdrum.dsk", [binary_file("MX.BIN", code, 0x40, 0x40)])
"""
from __future__ import annotations

import struct
from pathlib import Path
from typing import NamedTuple

TRACKS, SECTORS_A_TRACK, SECTOR_BYTES = 40, 9, 512
FIRST_SECTOR_ID = 0xC1                  # the DATA format's
BLOCK_BYTES = 1024
DIRECTORY_BLOCKS, DIRECTORY_ENTRY_BYTES = 2, 32
BLOCKS_AN_ENTRY, RECORD_BYTES = 16, 128
EMPTY_BYTE = 0xE5
HEADER_BYTES = 128
BINARY_FILE_TYPE = 2


class File(NamedTuple):
    name: str                           # as AMSDOS shows it: "NAME.EXT"
    contents: bytes                     # with its header


def _name_fields(name: str) -> bytes:
    base, _, extension = name.upper().partition(".")
    if not 0 < len(base) <= 8 or len(extension) > 3:
        raise ValueError(f"{name!r} is not an 8.3 name")
    return base.ljust(8).encode("ascii") + extension.ljust(3).encode("ascii")


def binary_file(name: str, data: bytes, load_address: int = 0, entry_address: int = 0) -> File:
    """A binary file: AMSDOS's 128-byte header, then the data."""
    header = bytearray(HEADER_BYTES)
    header[1:12] = _name_fields(name)
    header[18] = BINARY_FILE_TYPE
    header[21:23] = struct.pack("<H", load_address)
    header[24:26] = struct.pack("<H", len(data))
    header[26:28] = struct.pack("<H", entry_address)
    header[64:67] = len(data).to_bytes(3, "little")
    header[67:69] = struct.pack("<H", sum(header[:67]))
    return File(name, bytes(header) + data)


def disc_image(files: list[File]) -> bytes:
    capacity = TRACKS * SECTORS_A_TRACK * SECTOR_BYTES
    data = bytearray([EMPTY_BYTE]) * capacity
    entries = []
    next_block = DIRECTORY_BLOCKS
    for name, contents in files:
        records = (len(contents) + RECORD_BYTES - 1) // RECORD_BYTES
        padded = contents.ljust(records * RECORD_BYTES, b"\x1a")
        blocks = []
        for start in range(0, len(padded), BLOCK_BYTES):
            block = padded[start:start + BLOCK_BYTES]
            if (next_block + 1) * BLOCK_BYTES > capacity:
                raise ValueError("the disc is full")
            data[next_block * BLOCK_BYTES:next_block * BLOCK_BYTES + len(block)] = block
            blocks.append(next_block)
            next_block += 1
        records_an_entry = BLOCKS_AN_ENTRY * BLOCK_BYTES // RECORD_BYTES
        for extent, first in enumerate(range(0, len(blocks), BLOCKS_AN_ENTRY)):
            here = min(records - extent * records_an_entry, records_an_entry)
            used = bytes(blocks[first:first + BLOCKS_AN_ENTRY]).ljust(BLOCKS_AN_ENTRY, b"\0")
            entries.append(bytes(1) + _name_fields(name) + bytes([extent, 0, 0, here]) + used)
    directory = b"".join(entries)
    if len(directory) > DIRECTORY_BLOCKS * BLOCK_BYTES:
        raise ValueError("the directory is full")
    data[:len(directory)] = directory

    track_bytes = SECTORS_A_TRACK * SECTOR_BYTES
    header = (b"MV - CPCEMU Disk-File\r\nDisk-Info\r\n".ljust(34, b"\0")
              + b"SpecDrum MX".ljust(14, b"\0")
              + struct.pack("<BBH", TRACKS, 1, 0x100 + track_bytes))
    image = bytearray(header.ljust(0x100, b"\0"))
    for track in range(TRACKS):
        information = bytearray(b"Track-Info\r\n".ljust(16, b"\0"))
        information += bytes([track, 0, 0, 0, 2, SECTORS_A_TRACK, 0x4E, EMPTY_BYTE])
        for sector in range(SECTORS_A_TRACK):
            information += bytes([track, 0, FIRST_SECTOR_ID + sector, 2, 0, 0, 0, 0])
        image += information.ljust(0x100, b"\0")
        image += data[track * track_bytes:(track + 1) * track_bytes]
    return bytes(image)


def write_disc(path: str | Path, files: list[File]) -> None:
    Path(path).write_bytes(disc_image(files))

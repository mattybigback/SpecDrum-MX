"""Write CPC tape files (.cdt) the firmware can load: RUN" and LOAD".

    write_binary_tape("signal.cdt", "SIGNAL", code, load_address=0x8000, entry_address=0x8000)

A CDT is a TZX file, so its pulse lengths are in T-states of a 3.5 MHz clock.
The firmware saves a file as blocks of up to 2,048 bytes. Each block is two
recordings, a header and the data, and each recording is a leader of 1 bits,
one 0 bit, a sync byte, 256-byte segments with a CRC each, and a trailer.
"""
from __future__ import annotations

import struct
from pathlib import Path

BINARY_FILE_TYPE = 2
FILE_BLOCK_BYTES = 2048
SEGMENT_BYTES = 256
HEADER_SYNC = 0x2C
DATA_SYNC = 0x16
TRAILER = b"\xFF" * 4
ZERO_BIT_PULSE = 583            # 2,000 baud on average, the firmware's SPEED WRITE 1
ONE_BIT_PULSE = 2 * ZERO_BIT_PULSE
LEADER_PULSES = 4096
HEADER_PAUSE_MS = 15
DATA_PAUSE_MS = 2000
TZX_SIGNATURE = b"ZXTape!\x1A\x01\x14"
TZX_TURBO_BLOCK = 0x11
TZX_PAUSE_BLOCK = 0x20
MOTOR_START_MS = 2000           # the firmware lets the motor reach speed before it listens


def segment_crc(segment: bytes) -> int:
    """The firmware's CRC of a segment: CCITT, inverted."""
    crc = 0xFFFF
    for byte in segment:
        crc ^= byte << 8
        for _ in range(8):
            crc = (crc << 1 ^ 0x1021 if crc & 0x8000 else crc << 1) & 0xFFFF
    return crc ^ 0xFFFF


def recording(sync: int, data: bytes) -> bytes:
    """The bytes of one recording, from the sync byte to the trailer."""
    recorded = bytes([sync])
    for start in range(0, len(data), SEGMENT_BYTES):
        segment = data[start:start + SEGMENT_BYTES].ljust(SEGMENT_BYTES, b"\0")
        recorded += segment + struct.pack(">H", segment_crc(segment))
    return recorded + TRAILER


def tape_block(recorded: bytes, pause_ms: int) -> bytes:
    return struct.pack("<BHHHHHHBH", TZX_TURBO_BLOCK, ONE_BIT_PULSE, ZERO_BIT_PULSE,
                       ZERO_BIT_PULSE, ZERO_BIT_PULSE, ONE_BIT_PULSE, LEADER_PULSES, 8,
                       pause_ms) + len(recorded).to_bytes(3, "little") + recorded


def binary_tape(name: str, code: bytes, load_address: int, entry_address: int) -> bytes:
    """A tape holding one machine code file."""
    tape = TZX_SIGNATURE + struct.pack("<BH", TZX_PAUSE_BLOCK, MOTOR_START_MS)
    blocks = [code[start:start + FILE_BLOCK_BYTES]
              for start in range(0, len(code), FILE_BLOCK_BYTES)]
    for index, block in enumerate(blocks):
        header = struct.pack("<16sBBBHHBHH", name.upper().encode("ascii"), index + 1,
                             0xFF if index == len(blocks) - 1 else 0, BINARY_FILE_TYPE,
                             len(block), load_address + index * FILE_BLOCK_BYTES,
                             0xFF if index == 0 else 0, len(code), entry_address)
        tape += tape_block(recording(HEADER_SYNC, header), HEADER_PAUSE_MS)
        tape += tape_block(recording(DATA_SYNC, block), DATA_PAUSE_MS)
    return tape


def joined_tapes(tapes: list[bytes]) -> bytes:
    """One tape holding the files of several, in order."""
    return TZX_SIGNATURE + b"".join(tape[len(TZX_SIGNATURE):] for tape in tapes)


def write_binary_tape(path: str | Path, name: str, code: bytes, load_address: int,
                      entry_address: int) -> None:
    Path(path).write_bytes(binary_tape(name, code, load_address, entry_address))

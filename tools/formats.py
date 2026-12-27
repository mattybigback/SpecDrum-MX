"""Reference parsers/writers for the original Cheetah SpecDrum tape formats.

The Z80 program produces byte-identical blocks to the ``to_*`` functions
here.

Tape blocks are standard Spectrum ROM blocks (flag byte + payload + XOR
checksum).  SpecDrum uses these payloads:

=========  ======  =====================================================
flag       length  payload
=========  ======  =====================================================
0x00       57      kit names:  'c' + 8 x 7-char voice names (voice 1..8)
0xFF       21504   kit audio:  voices 2..8 then 1 (see KIT_LAYOUT)
0x00       8       voice hdr:  group byte 0x81..0x84 + 7-char name
0xFF       2048/   voice audio (length set by the group)
           3072
0xFF       10      song hdr:   0x20, load addr (LE), length (LE), 5-char name
0xFF       n       song data   (see Song)
=========  ======  =====================================================

MX's SD card files are the ``to_file`` and
``from_file`` functions: a song (.MXS) or a kit (.MXK) is its two tape
payloads joined, and a drum (.MXD) has a header of its own (see Drum).
"""
from __future__ import annotations

import struct
from dataclasses import dataclass, field

# --------------------------------------------------------------------------
# Constants
# --------------------------------------------------------------------------

SAMPLE_RATE = 20000          # Hz: 8 samples per "pass", 2500 passes/s
SAMPLES_PER_PASS = 8
PASSES_PER_MINUTE = 150000   # BPM = 150000 / (passes_per_division * div)
T_STATES_PER_SAMPLE = 175    # 3.5 MHz / 20 kHz
SONG_BASE = 0xD800           # where the original keeps song 1
SONG_STORE_END = 0xF800      # first byte after the original song store
KIT_BASE = 0x8400
KIT_SIZE = 21504
SILENCE_ADDR = 0xFE7F        # original points idle channels here

HDR_SONG = 0x20
HDR_KIT = 0x63               # 'c'
HDR_DRUM = 0x64              # 'd': MX's own, on SD cards only
KIT_HEADER_LENGTH = 57
SONG_HEADER_LENGTH = 10
DRUM_HEADER_LENGTH = 10

# Voice number -> (group byte, address in original RAM, length).
# Engine channels: A = voice 1, B = voices 2-4, C = voices 5-8.
VOICES = {
    1: (0x81, 0xD000, 2048),
    2: (0x82, 0x8400, 3072),
    3: (0x82, 0x9000, 3072),
    4: (0x82, 0x9C00, 3072),
    5: (0x83, 0xA800, 2048),
    6: (0x83, 0xB000, 2048),
    7: (0x84, 0xB800, 3072),
    8: (0x84, 0xC400, 3072),
}
GROUP_LENGTH = {0x81: 2048, 0x82: 3072, 0x83: 2048, 0x84: 3072}
GROUP_VOICES = {0x81: (1,), 0x82: (2, 3, 4), 0x83: (5, 6), 0x84: (7, 8)}

# Order of voices inside the 21504-byte kit audio block.
KIT_LAYOUT = (2, 3, 4, 5, 6, 7, 8, 1)

# Pattern byte encoding (one byte per division).
END_BIT = 0x80
CH_A_MASK, CH_B_MASK, CH_C_MASK = 0x01, 0x0E, 0x70
VOICE_CODE = {1: 0x01, 2: 0x02, 3: 0x08, 4: 0x0E,
              5: 0x10, 6: 0x20, 7: 0x30, 8: 0x40}
CODE_VOICE_B = {0x02: 2, 0x08: 3, 0x0E: 4}
CODE_VOICE_C = {0x10: 5, 0x20: 6, 0x30: 7, 0x40: 8}


def channel_of(voice: int) -> int:
    """Engine channel (0=A, 1=B, 2=C) that a voice plays on."""
    return 0 if voice == 1 else 1 if voice <= 4 else 2


def decode_division(b: int) -> list[int]:
    """Voices sounding in a division byte (end bit ignored)."""
    voices = []
    if b & CH_A_MASK:
        voices.append(1)
    if b & CH_B_MASK:
        voices.append(CODE_VOICE_B.get(b & CH_B_MASK, -1))
    if b & CH_C_MASK:
        voices.append(CODE_VOICE_C.get(b & CH_C_MASK, -1))
    return voices


def encode_division(voices) -> int:
    b = 0
    for v in voices:
        mask = (CH_A_MASK, CH_B_MASK, CH_C_MASK)[channel_of(v)]
        b = (b & ~mask) | VOICE_CODE[v]
    return b


def _round_half_up(num: int, den: int) -> int:
    """num / den rounded to the nearest integer, halves up: what the ROM's
    FP-TO-BC does with the original's floating-point tempo maths."""
    return (2 * num + den) // (2 * den)


def bpm(passes_per_division: int, div: int) -> int:
    """BPM as the original displays it: 150000 / (passes x div), rounded."""
    if passes_per_division == 0:
        return 0                     # the original prints nothing
    return _round_half_up(PASSES_PER_MINUTE, passes_per_division * div)


def passes_for_bpm(bpm_value: int, div: int) -> int:
    """Passes the original stores for a typed BPM (1-999), rounded.

    The original's FP-TO-BC overflows above 65535 (BPM x div <= 2) and stores
    junk; MX stores 65535 instead."""
    return min(_round_half_up(PASSES_PER_MINUTE, bpm_value * div), 0xFFFF)


NEW_SONG_BPM = 125
NEW_SONG_NAME = "Song."              # with the full stop, as the original names it


# --------------------------------------------------------------------------
# Tape containers
# --------------------------------------------------------------------------

def checksum(data: bytes) -> int:
    c = 0
    for b in data:
        c ^= b
    return c


@dataclass
class TapeBlock:
    flag: int
    payload: bytes

    @property
    def raw(self) -> bytes:
        body = bytes([self.flag]) + self.payload
        return body + bytes([checksum(body)])

    @classmethod
    def from_raw(cls, raw: bytes) -> "TapeBlock":
        if checksum(raw[:-1]) != raw[-1]:
            raise ValueError("bad tape block checksum")
        return cls(raw[0], bytes(raw[1:-1]))


def read_tzx(data: bytes) -> list[TapeBlock]:
    """Standard-speed data blocks from a TZX (other block types skipped)."""
    if data[:8] != b"ZXTape!\x1a":
        raise ValueError("not a TZX file")
    p, out = 10, []
    while p < len(data):
        t = data[p]
        p += 1
        if t == 0x10:
            _pause, ln = struct.unpack_from("<HH", data, p)
            out.append(TapeBlock.from_raw(data[p + 4:p + 4 + ln]))
            p += 4 + ln
        elif t == 0x20:
            p += 2
        elif t in (0x21, 0x30):
            p += 1 + data[p]
        elif t == 0x22:
            pass
        elif t == 0x32:
            p += 2 + struct.unpack_from("<H", data, p)[0]
        else:
            raise ValueError(f"unsupported TZX block 0x{t:02x}")
    return out


def write_tzx(blocks: list[TapeBlock], pause_ms: int = 1000) -> bytes:
    out = bytearray(b"ZXTape!\x1a\x01\x14")
    for b in blocks:
        raw = b.raw
        out += struct.pack("<BHH", 0x10, pause_ms, len(raw)) + raw
    return bytes(out)


def read_tap(data: bytes) -> list[TapeBlock]:
    p, out = 0, []
    while p < len(data):
        ln = struct.unpack_from("<H", data, p)[0]
        out.append(TapeBlock.from_raw(data[p + 2:p + 2 + ln]))
        p += 2 + ln
    return out


def write_tap(blocks: list[TapeBlock]) -> bytes:
    out = bytearray()
    for b in blocks:
        raw = b.raw
        out += struct.pack("<H", len(raw)) + raw
    return bytes(out)


def read_tape(path: str) -> list[TapeBlock]:
    data = open(path, "rb").read()
    return read_tzx(data) if data[:8] == b"ZXTape!\x1a" else read_tap(data)


# --------------------------------------------------------------------------
# Kits and voices
# --------------------------------------------------------------------------

def _name(raw: bytes) -> str:
    return raw.decode("latin-1")


def _joined_payloads(blocks: list[TapeBlock]) -> bytes:
    return b"".join(block.payload for block in blocks)


@dataclass
class Kit:
    names: list[str]                 # 8 x 7 chars, voice 1..8
    samples: dict[int, bytes]        # voice -> signed 8-bit sample bytes

    @classmethod
    def from_blocks(cls, names_blk: TapeBlock, audio_blk: TapeBlock) -> "Kit":
        p = names_blk.payload
        if names_blk.flag != 0x00 or len(p) != 57 or p[0] != HDR_KIT:
            raise ValueError("not a kit names block")
        a = audio_blk.payload
        if audio_blk.flag != 0xFF or len(a) != KIT_SIZE:
            raise ValueError("not a kit audio block")
        names = [_name(p[1 + 7 * i:8 + 7 * i]) for i in range(8)]
        samples, off = {}, 0
        for v in KIT_LAYOUT:
            ln = VOICES[v][2]
            samples[v] = bytes(a[off:off + ln])
            off += ln
        return cls(names, samples)

    def to_blocks(self) -> list[TapeBlock]:
        names = bytes([HDR_KIT]) + b"".join(
            n.encode("latin-1")[:7].ljust(7) for n in self.names)
        audio = b"".join(self.samples[v] for v in KIT_LAYOUT)
        return [TapeBlock(0x00, names), TapeBlock(0xFF, audio)]

    @classmethod
    def from_file(cls, contents: bytes) -> "Kit":
        """A .MXK file."""
        return cls.from_blocks(TapeBlock(0x00, contents[:KIT_HEADER_LENGTH]),
                               TapeBlock(0xFF, contents[KIT_HEADER_LENGTH:]))

    def to_file(self) -> bytes:
        return _joined_payloads(self.to_blocks())


@dataclass
class Voice:
    group: int
    name: str
    sample: bytes

    @classmethod
    def from_blocks(cls, hdr: TapeBlock, audio: TapeBlock) -> "Voice":
        p = hdr.payload
        if hdr.flag != 0x00 or len(p) != 8 or p[0] not in GROUP_LENGTH:
            raise ValueError("not a voice header")
        if audio.flag != 0xFF or len(audio.payload) != GROUP_LENGTH[p[0]]:
            raise ValueError("voice audio length does not match group")
        return cls(p[0], _name(p[1:8]), bytes(audio.payload))

    def to_blocks(self) -> list[TapeBlock]:
        hdr = bytes([self.group]) + self.name.encode("latin-1")[:7].ljust(7)
        return [TapeBlock(0x00, hdr), TapeBlock(0xFF, self.sample)]


@dataclass
class Drum:
    """A .MXD file: MX's own format for one drum on an SD card.

    ::

        +0   'd'
        +1   name      7 chars, padded with spaces
        +8   length    (word) of the samples: 2,048 or 3,072
        +10  signed 8-bit samples

    It has no group, unlike a Voice: it goes into any voice of its length.
    """
    name: str
    sample: bytes

    @classmethod
    def from_file(cls, contents: bytes) -> "Drum":
        if len(contents) < DRUM_HEADER_LENGTH or contents[0] != HDR_DRUM:
            raise ValueError("not a drum file")
        length = struct.unpack_from("<H", contents, 8)[0]
        if length not in GROUP_LENGTH.values():
            raise ValueError(f"no voice is {length} bytes long")
        if len(contents) != DRUM_HEADER_LENGTH + length:
            raise ValueError("drum length mismatch")
        return cls(_name(contents[1:8]), bytes(contents[DRUM_HEADER_LENGTH:]))

    def to_file(self) -> bytes:
        if len(self.sample) not in GROUP_LENGTH.values():
            raise ValueError(f"no voice is {len(self.sample)} bytes long")
        return (bytes([HDR_DRUM]) + self.name.encode("latin-1")[:7].ljust(7)
                + struct.pack("<H", len(self.sample)) + self.sample)

    def voices(self) -> list[int]:
        """The voices it can be loaded into."""
        return [voice for voice in sorted(VOICES) if VOICES[voice][2] == len(self.sample)]


# --------------------------------------------------------------------------
# Songs
# --------------------------------------------------------------------------

@dataclass
class Pattern:
    """One filed pattern.

    ``divisions`` holds one byte per division (bit 7 clear).  The pattern is
    followed in memory by a terminator byte with bit 7 set.  The engine only
    tests bit 7 of it; the low 7 bits are left-over editor state that we keep
    verbatim so round trips are byte-exact (new patterns use 0x80).
    """
    divisions: bytes
    end: int = END_BIT

    def raw(self) -> bytes:
        return bytes(self.divisions) + bytes([self.end])


@dataclass
class Song:
    """A song as stored by the original program.

    Memory image (all pointers absolute, relative to the load ``addr``)::

        +0  dir_ptr   (word)  -> pattern directory
        +2  passes    (word)  8-sample passes per division (tempo)
        +4  div       (byte)  divisions per beat, 1..32
        +5  count     (byte)  pattern-directory entries (= highest pattern no.)
        +6  patterns: division bytes (bit 7 clear) + terminator (bit 7 set)
            directory: count x (pattern ptr word, beats/bar byte);
                       beats/bar 0 = empty slot (ptr = insertion point)
            song list: (loops byte, pattern ptr word)*, terminated by 0;
                       it starts at dir_ptr + 3 * count
    """
    name: str
    passes: int
    div: int
    patterns: list[Pattern]          # in memory order
    directory: list[tuple[int, int]]  # (position in patterns, beats/bar)
    song_list: list[tuple[int, int]]  # (position in patterns, loops)

    # ---- parsing -------------------------------------------------------
    @classmethod
    def from_image(cls, name: str, addr: int, data: bytes) -> "Song":
        dir_ptr, passes, div, count = struct.unpack_from("<HHBB", data, 0)
        dir_off = dir_ptr - addr
        if not 6 <= dir_off <= len(data):
            raise ValueError("song header inconsistent")
        patterns, pos, p = [], {}, 6
        while p < dir_off:
            start = p
            while not data[p] & END_BIT:
                p += 1
            pos[addr + start] = len(patterns)
            patterns.append(Pattern(bytes(data[start:p]), data[p]))
            p += 1
        if p != dir_off:
            raise ValueError("pattern data overruns directory")
        pos[addr + dir_off] = len(patterns)
        directory = []
        for i in range(count):
            ptr, bpb = struct.unpack_from("<HB", data, dir_off + 3 * i)
            directory.append((pos[ptr], bpb))
        song_list, q = [], dir_off + 3 * count
        while data[q] != 0:
            loops, ptr = struct.unpack_from("<BH", data, q)
            song_list.append((pos[ptr], loops))
            q += 3
        if q + 1 != len(data):
            raise ValueError(f"{len(data) - q - 1} trailing bytes after song list")
        return cls(name, passes, div, patterns, directory, song_list)

    @classmethod
    def from_blocks(cls, hdr: TapeBlock, body: TapeBlock) -> "Song":
        p = hdr.payload
        if not is_song_header(hdr):
            raise ValueError("not a song header")
        addr, ln = struct.unpack_from("<HH", p, 1)
        if len(body.payload) != ln:
            raise ValueError("song length mismatch")
        return cls.from_image(_name(p[5:10]), addr, body.payload)

    # ---- serialising ---------------------------------------------------
    def image(self, addr: int) -> bytes:
        ptrs, p = [], addr + 6
        for pat in self.patterns:
            ptrs.append(p)
            p += len(pat.divisions) + 1
        ptrs.append(p)                      # insertion point at the end
        out = bytearray(struct.pack("<HHBB", p, self.passes, self.div,
                                    len(self.directory)))
        for pat in self.patterns:
            out += pat.raw()
        for idx, bpb in self.directory:
            out += struct.pack("<HB", ptrs[idx], bpb)
        for idx, loops in self.song_list:
            out += struct.pack("<BH", loops, ptrs[idx])
        out.append(0)
        return bytes(out)

    def to_blocks(self, addr: int) -> list[TapeBlock]:
        img = self.image(addr)
        hdr = struct.pack("<BHH", HDR_SONG, addr, len(img)) + \
            self.name.encode("latin-1")[:5].ljust(5)
        return [TapeBlock(0xFF, hdr), TapeBlock(0xFF, img)]

    @classmethod
    def from_file(cls, contents: bytes) -> "Song":
        """A .MXS file, whatever address its pointers are based at."""
        try:
            return cls.from_blocks(TapeBlock(0xFF, contents[:SONG_HEADER_LENGTH]),
                                   TapeBlock(0xFF, contents[SONG_HEADER_LENGTH:]))
        except (IndexError, KeyError, struct.error) as error:
            raise ValueError("damaged song data") from error

    def to_file(self, addr: int = SONG_BASE) -> bytes:
        return _joined_payloads(self.to_blocks(addr))

    # ---- convenience ---------------------------------------------------
    @property
    def bpm(self) -> int:
        return bpm(self.passes, self.div)

    def filed(self) -> dict[int, int]:
        """Pattern-file number (1..64) -> position, for non-empty slots."""
        return {n: idx for n, (idx, bpb) in enumerate(self.directory, 1) if bpb}


def song_dump_blocks(songs: list[Song]) -> list[TapeBlock]:
    """Pack an original-format dump independently of MX's one-song store."""
    blocks = []
    address = SONG_BASE
    for song in songs:
        size = len(song.image(0))
        if address + size > SONG_STORE_END:
            raise ValueError("the songs don't fit in the original's 8,192-byte store")
        blocks.extend(song.to_blocks(address))
        address += size
    return blocks


def is_song_header(block: TapeBlock) -> bool:
    return block.flag == 0xFF and len(block.payload) == 10 and block.payload[0] == HDR_SONG


def read_song_dump(blocks: list[TapeBlock]) -> list[tuple[Song, int]]:
    """Every (song, load address) pair in a run of tape blocks."""
    out, i = [], 0
    while i + 1 < len(blocks):
        h = blocks[i]
        if is_song_header(h):
            addr = struct.unpack_from("<H", h.payload, 1)[0]
            out.append((Song.from_blocks(h, blocks[i + 1]), addr))
            i += 2
        else:
            i += 1
    return out


def classify(blocks: list[TapeBlock]) -> list[str]:
    """Human-readable description of each SpecDrum block on a tape."""
    out, i = [], 0
    while i < len(blocks):
        b = blocks[i]
        p = b.payload
        if is_song_header(b):
            out.append(f"song header '{_name(p[5:10])}'")
        elif b.flag == 0x00 and len(p) == 57 and p[0] == HDR_KIT:
            out.append("kit names")
        elif b.flag == 0x00 and len(p) == 8 and p[0] in GROUP_LENGTH:
            out.append(f"voice header group 0x{p[0]:02X} '{_name(p[1:8])}'")
        elif b.flag == 0x00 and len(p) == 17:
            out.append(f"ROM header '{_name(p[1:11])}'")
        else:
            out.append(f"data flag 0x{b.flag:02X} len {len(p)}")
        i += 1
    return out


if __name__ == "__main__":
    import sys
    for path in sys.argv[1:]:
        print(path)
        blocks = read_tape(path)
        for desc in classify(blocks):
            print("  ", desc)
        for song, addr in read_song_dump(blocks):
            print(f"   {song.name!r:8} @{addr:04X} bpm={song.bpm:3} div={song.div:2} "
                  f"patterns={len(song.patterns):2} steps={len(song.song_list)}")

"""Decoder for FL26 / PES 2021 pesdb Player.bin (WESYS-wrapped zlib, 312-byte records).

Ability bit offsets were derived by matching 81 unedited players against the EDIT file
(all 25 abilities matched 100%): stored value = ability - 40, 6 bits, LSB-first.
"""
import csv
import struct
import zlib

REC = 312

ABILITY_BITS = {
    'atk': 370, 'ball_ctrl': 281, 'drib': 352, 'tight_pos': 416, 'lowpass': 263,
    'loftpass': 402, 'finish': 396, 'header': 288, 'place_kick': 250, 'swerve': 332,
    'speed': 306, 'exp_pwr': 344, 'body_ctrl': 376, 'phys_cont': 390, 'kick_pwr': 358,
    'jump': 294, 'stamina': 338, 'ball_win': 312, 'aggres': 384, 'def': 275,
    'gk': 326, 'catching': 364, 'clearing': 269, 'reflex': 320, 'cover': 300,
}
# (bit, width, offset) fields; other fields are filled in by refine_fields()
OTHER_BITS = {
    'reg_pos': (434, 4, 0), 'form': (438, 3, 0), 'weak_use': (454, 2, 0),
    'weak_acc': (462, 2, 0), 'injury': (273, 2, 0), 'strong_foot': (514, 1, 0),
}
POS_BITS = {'GK': 273, 'CB': 468, 'LB': 318, 'RB': 474, 'DMF': 414, 'CMF': 456, 'LMF': 466,
            'RMF': 460, 'AMF': 464, 'LWF': 472, 'RWF': 476, 'SS': 478, 'CF': 470}
REG_POS = ['GK', 'CB', 'LB', 'RB', 'DMF', 'CMF', 'LMF', 'RMF', 'AMF', 'LWF', 'RWF', 'SS', 'CF']


def load_raw(path):
    raw = open(path, 'rb').read()
    if raw[3:8] != b'WESYS':
        raise ValueError('not a WESYS file')
    return raw[:16], bytearray(zlib.decompress(raw[16:]))


def save_raw(path, header16, data):
    comp = zlib.compress(bytes(data), 9)
    hdr = bytearray(header16)
    struct.pack_into('<II', hdr, 8, len(comp), len(data))
    open(path, 'wb').write(bytes(hdr) + comp)


def rec_int(data, i):
    return int.from_bytes(data[i * REC:(i + 1) * REC], 'little')


def get_bits(v, bit, width):
    return (v >> bit) & ((1 << width) - 1)


def set_bits(data, i, bit, width, value):
    if not 0 <= value < (1 << width):
        raise ValueError(f'value {value} does not fit in {width} bits')
    v = rec_int(data, i)
    mask = ((1 << width) - 1) << bit
    v = (v & ~mask) | (value << bit)
    data[i * REC:(i + 1) * REC] = v.to_bytes(REC, 'little')


def player_name(data, i):
    rec = data[i * REC:(i + 1) * REC]
    # display name is the last non-empty string in the record
    parts = [p for p in bytes(rec[70:]).split(b'\0') if p]
    return parts[-1].decode('utf8', 'replace') if parts else ''


def decode(data, i):
    v = rec_int(data, i)
    p = {'idx': i, 'id': struct.unpack_from('<I', data, i * REC + 8)[0], 'name': player_name(data, i)}
    for k, b in ABILITY_BITS.items():
        p[k] = get_bits(v, b, 6) + 40
    for k, (b, w, off) in OTHER_BITS.items():
        p[k] = get_bits(v, b, w) + off
    p['pos'] = REG_POS[p['reg_pos']] if p['reg_pos'] < 13 else '?'
    p['playable'] = {k: get_bits(v, b, 2) for k, b in POS_BITS.items()}
    return p


def load_csv(path):
    out = {}
    with open(path, encoding='utf-8-sig') as f:
        for row in csv.DictReader(f, delimiter=';'):
            out[int(row['Id'])] = row
    return out

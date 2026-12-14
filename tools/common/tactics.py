"""Parse/write EDIT team tactics blocks (PES 2021, layout from 4ccEditor fill_team_tactics20)."""
import struct

TACT_BASE, TACT_SIZE, N_TEAMS = 0xA09880, 0x274, 704
POS = ['GK', 'CB', 'LB', 'RB', 'DMF', 'CMF', 'LMF', 'RMF', 'AMF', 'LWF', 'RWF', 'SS', 'CF']
PRESET_SIZE = 3 * 33 + 7 + 2 + 16 + 16 + 5 + 0xB + 1 + 3   # 160


def preset_offset(p):
    return 4 + p * PRESET_SIZE


def formation(block, p, f):
    o = preset_offset(p) + f * 33
    pos = list(block[o:o + 11])
    yx = block[o + 11:o + 33]
    return [(POS[pos[k]] if pos[k] < 13 else pos[k], yx[2 * k + 1], yx[2 * k]) for k in range(11)]  # (pos, x, y)


def lineup_offset():
    return 4 + 3 * PRESET_SIZE


def parse(ed, t):
    b = TACT_BASE + t * TACT_SIZE
    blk = bytes(ed[b:b + TACT_SIZE])
    lo = lineup_offset()
    return {
        'team_id': struct.unpack_from('<I', blk, 0)[0],
        'start11': list(blk[lo:lo + 11]),
        'bench': list(blk[lo + 11:lo + 32]),
        'bench_extra': list(blk[lo + 32:lo + 40]),
        'takers': list(blk[lo + 40:lo + 46]),
        'join_attack': list(blk[lo + 46:lo + 49]),
        'captain': blk[lo + 49],
        'block': blk,
    }

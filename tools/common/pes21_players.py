"""Read/write PES 2021 player entries in a decrypted EDIT data block.

Field layout ported from 4ccEditor (pes20.cpp, fill_player_entry20 / extract_player_entry20).
"""
import struct

PLAYER_BASE = 0x7C

# (name, start_bit, bits). A name of None marks an unknown field, read but kept as-is.
# 'SKIP n' entries advance current_byte by n.
STAT_FIELDS = [
    ('nation', 0, 16), ('height', 0, 8), ('weight', 0, 8), ('gc1', 0, 8), ('gc2', 0, 8),
    ('atk', 0, 7), ('ball_ctrl', 7, 7), ('weak_use', 6, 2),
    ('tight_pos', 0, 7), ('lowpass', 7, 7), ('loftpass', 6, 7), ('finish', 5, 7), ('mo_armd', 4, 4),
    ('place_kick', 0, 7), ('swerve', 7, 7), ('speed', 6, 7), ('exp_pwr', 5, 7), ('mo_armr', 4, 4),
    ('jump', 0, 7), ('phys_cont', 7, 7), ('body_ctrl', 6, 7), ('stamina', 5, 7), ('mo_ck', 4, 4),
    ('ball_win', 0, 7), ('aggres', 7, 7), ('gk', 6, 7), ('catching', 5, 7), ('form', 4, 3),
    ('b_edit_player', 7, 1),
    ('cover', 0, 7), ('age', 7, 6), ('reg_pos', 5, 4), ('play_style', 2, 5), ('mo_fk', 7, 5),
    ('star', 4, 3), ('b_edit_basicset', 7, 1),
    ('def', 0, 7), ('clearing', 7, 7), ('header', 6, 7), ('mo_hunchd', 5, 3),
    ('mo_hunchr', 0, 3), ('mo_pk', 3, 3), ('weak_acc', 6, 2),
    ('drib', 0, 7), ('injury', 7, 2), ('play_attit', 1, 2), ('mo_drib', 3, 2),
    ('pos_GK', 5, 2), ('pos_CB', 7, 2), ('pos_LB', 1, 2), ('pos_RB', 3, 2),
    ('pos_DMF', 5, 2), ('pos_CMF', 7, 2), ('pos_LMF', 1, 2), ('pos_RMF', 3, 2),
    ('pos_AMF', 5, 2), ('b_edit_regpos', 7, 1),
    ('pos_RWF', 0, 2), ('pos_SS', 2, 2), ('pos_CF', 4, 2), ('reflex', 6, 7), ('kick_pwr', 5, 7),
    ('pos_LWF', 4, 2), ('b_edit_playpos', 6, 1), ('b_edit_ability', 7, 1),
    ('b_edit_skill', 0, 1), ('b_edit_style', 1, 1), ('b_edit_com', 2, 1), ('b_edit_motion', 3, 1),
    ('strong_foot', 5, 1), ('strong_hand', 6, 1),
] + [(f'com_{i}', b, 1) for i, b in enumerate([7, 0, 1, 2, 3, 4, 5])] + [
    (f'skill_{i}', b, 1) for i, b in zip(
        [0, 28, 1, 2, 3, 29, 4, 5, 30, 6, 7, 31, 39, 8, 32, 33, 9, 10, 11, 12, 40, 13, 14, 15, 16,
         34, 17, 18, 35, 19, 20, 36, 37, 21, 22, 23, 38, 24, 25, 26, 27],
        [6, 7, 0, 1, 2, 3, 4, 5, 6, 7, 0, 1, 2, 3, 4, 5, 6, 7, 0, 1, 2, 3, 4, 5, 6,
         7, 0, 1, 2, 3, 4, 5, 6, 7, 0, 1, 2, 3, 4, 5, 6])
]

ABILITIES = ['atk', 'ball_ctrl', 'drib', 'tight_pos', 'lowpass', 'loftpass', 'finish', 'header',
             'place_kick', 'swerve', 'speed', 'exp_pwr', 'body_ctrl', 'phys_cont', 'kick_pwr',
             'jump', 'stamina', 'ball_win', 'aggres', 'def', 'gk', 'catching', 'clearing',
             'reflex', 'cover']

SKILL_NAMES = {
    0: 'Scissors Feint', 1: 'Flip Flap', 2: 'Marseille Turn', 3: 'Sombrero', 4: 'Cut Behind & Turn',
    5: 'Scotch Move', 6: 'Heading', 7: 'Long Range Drive', 8: 'Knuckle Shot', 9: 'Acrobatic Finishing',
    10: 'Heel Trick', 11: 'First-time Shot', 12: 'One-touch Pass', 13: 'Weighted Pass',
    14: 'Pinpoint Crossing', 15: 'Outside Curler', 16: 'Rabona', 17: 'Low Lofted Pass',
    18: 'Low Punt Trajectory', 19: 'Long Throw', 20: 'GK Long Throw', 21: 'Malicia',
    22: 'Man Marking', 23: 'Track Back', 24: 'Acrobatic Clear', 25: 'Captaincy', 26: 'Super-sub',
    27: 'Fighting Spirit', 28: 'Double Touch', 29: 'Crossover Turn', 30: 'Step On Skill Control',
    31: 'Chip Shot Control', 32: 'Dipping Shot', 33: 'Rising Shot', 34: 'No Look Pass',
    35: 'GK High Punt', 36: 'Penalty Specialist', 37: 'GK Penalty Saver', 38: 'Interception',
    39: 'Long-Range Shooting', 40: 'Through Passing',
}

REG_POS = ['GK', 'CB', 'LB', 'RB', 'DMF', 'CMF', 'LMF', 'RMF', 'AMF', 'LWF', 'RWF', 'SS', 'CF']


class BitCursor:
    """Mirrors 4ccEditor's read_data/write_data byte-advance semantics exactly."""

    def __init__(self, data, pos):
        self.data, self.pos = data, pos

    def read(self, start_bit, nbits):
        out, bit = 0, start_bit
        for ii in range(nbits):
            if bit == 8:
                bit = 0
                self.pos += 1
            out |= ((self.data[self.pos] >> bit) & 1) << ii
            bit += 1
        if bit == 8:
            self.pos += 1
        return out

    def write(self, value, start_bit, nbits):
        bit = start_bit
        for ii in range(nbits):
            if bit == 8:
                bit = 0
                self.pos += 1
            b = self.data[self.pos]
            self.data[self.pos] = (b & ~(1 << bit) & 0xFF) | (((value >> ii) & 1) << bit)
            bit += 1
        if bit == 8:
            self.pos += 1


def _field_offsets(data):
    """Return {field: (byte_pos_relative, start_bit, bits)} and stats block length."""
    c = BitCursor(data, 8)
    layout = {}
    for name, sb, nb in STAT_FIELDS:
        rel = c.pos
        c.read(sb, nb)
        layout[name] = (rel, sb, nb)
    return layout, c.pos


def entry_size(data):
    _, stats_end = _field_offsets(data)
    # +1 unknown D byte, name 61, shirt 61, print name 64, then appearance block
    return stats_end + 1 + 61 + 61 + 64


def read_players(data):
    n = struct.unpack_from('<H', data, 96)[0]
    return n


def parse_player(data, base, layout):
    p = {'_base': base, 'id': struct.unpack_from('<I', data, base)[0]}
    for name, (rel, sb, nb) in layout.items():
        c = BitCursor(data, base + rel)
        p[name] = c.read(sb, nb)
    return p

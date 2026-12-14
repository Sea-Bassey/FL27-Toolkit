"""Tactics library: shapes, systems and per-club game plans, encoded into EDIT tactics blocks.

Pitch: x 0-104 (left to right touchline, right side = high x), y 0-48 (own goal at 0).
Each plan has three shapes with the same 11 slots (slot k = start11[k] player):
kick-off, attacking (in possession) and defending (out of possession).
"""
import tactics as T

POS = T.POS
CODE = {p: i for i, p in enumerate(POS)}

# ---------- position band rules (learned from all FL formations, game-enforced) ----------
def valid(pos, x, y):
    if pos == 'GK':
        return (x, y) == (52, 3)
    if 7 <= y <= 15:
        return (pos == 'LB' and 5 <= x <= 20) or (pos == 'RB' and 84 <= x <= 99) or (pos == 'CB' and 14 <= x <= 92)
    if 16 <= y <= 34:
        if pos == 'LMF':
            return 5 <= x <= 20
        if pos == 'RMF':
            return 84 <= x <= 99
        if pos == 'CMF':
            return 18 <= x <= 91
        if pos == 'DMF':
            return 27 <= x <= 80 and y <= 25
        if pos == 'AMF':
            return 21 <= x <= 83 and y >= 26
        return False
    if 35 <= y <= 47:
        if pos == 'LWF':
            return 5 <= x <= 20
        if pos == 'RWF':
            return 84 <= x <= 99
        if pos == 'SS':
            return 8 <= x <= 97
        if pos == 'CF':
            return 22 <= x <= 82 and y >= 40
    return False


GK = ('GK', 52, 3)

# ---------- back-four slots: GK RCB LCB RB LB M1 M2 M3 RW LW ST ----------
# M1 = anchor / right pivot, M2 = right 8 or the 10, M3 = left 8 / left pivot
B4 = {
    # kick-off
    '433':   [GK, ('CB', 64, 11), ('CB', 40, 11), ('RB', 88, 13), ('LB', 16, 13), ('DMF', 52, 20),
              ('CMF', 67, 28), ('CMF', 37, 28), ('RWF', 90, 37), ('LWF', 14, 37), ('CF', 52, 43)],
    '4231':  [GK, ('CB', 64, 11), ('CB', 40, 11), ('RB', 88, 13), ('LB', 16, 13), ('DMF', 62, 21),
              ('AMF', 52, 32), ('DMF', 42, 21), ('RWF', 88, 36), ('LWF', 16, 36), ('CF', 52, 43)],
    '4231m': [GK, ('CB', 64, 11), ('CB', 40, 11), ('RB', 88, 13), ('LB', 16, 13), ('DMF', 62, 21),
              ('AMF', 52, 32), ('DMF', 42, 21), ('RMF', 88, 31), ('LMF', 16, 31), ('CF', 52, 43)],
    '442':   [GK, ('CB', 64, 11), ('CB', 40, 11), ('RB', 88, 13), ('LB', 16, 13), ('CMF', 62, 23),
              ('SS', 58, 38), ('CMF', 42, 23), ('RMF', 88, 28), ('LMF', 16, 28), ('CF', 46, 42)],
    '4141':  [GK, ('CB', 64, 11), ('CB', 40, 11), ('RB', 88, 13), ('LB', 16, 13), ('DMF', 52, 18),
              ('CMF', 64, 28), ('CMF', 40, 28), ('RMF', 88, 30), ('LMF', 16, 30), ('CF', 52, 42)],
    # in possession
    '325L':  [GK, ('CB', 52, 12), ('CB', 28, 14), ('CB', 76, 14), ('DMF', 42, 23), ('DMF', 60, 22),   # RB 3rd CB, LB inverts
              ('AMF', 68, 34), ('AMF', 36, 34), ('RWF', 96, 41), ('LWF', 8, 41), ('CF', 52, 46)],
    '325R':  [GK, ('CB', 76, 14), ('CB', 52, 12), ('DMF', 62, 23), ('CB', 28, 14), ('DMF', 44, 22),   # LB 3rd CB, RB inverts
              ('AMF', 68, 34), ('AMF', 36, 34), ('RWF', 96, 41), ('LWF', 8, 41), ('CF', 52, 46)],
    '235':   [GK, ('CB', 64, 12), ('CB', 40, 12), ('DMF', 67, 23), ('DMF', 37, 23), ('DMF', 52, 19),  # both FBs invert
              ('AMF', 66, 34), ('AMF', 38, 34), ('RWF', 97, 41), ('LWF', 7, 41), ('CF', 52, 46)],
    '325W':  [GK, ('CB', 70, 13), ('CB', 48, 12), ('RWF', 97, 39), ('CB', 26, 14), ('DMF', 60, 22),   # LB tucks, RB high wide,
              ('AMF', 40, 34), ('DMF', 44, 22), ('AMF', 72, 34), ('LWF', 8, 41), ('CF', 54, 46)],    # RW into half-space
    '325I':  [GK, ('CB', 74, 13), ('CB', 30, 13), ('RWF', 97, 38), ('LWF', 7, 38), ('DMF', 44, 22),  # pivot drops, both FBs
              ('CMF', 60, 27), ('CB', 52, 11), ('SS', 70, 38), ('SS', 34, 38), ('CF', 52, 45)],      # high, wingers inside
    '3241':  [GK, ('CB', 72, 13), ('CB', 50, 11), ('RMF', 95, 31), ('CB', 28, 13), ('DMF', 58, 22),   # Emery front box
              ('AMF', 38, 34), ('DMF', 44, 22), ('AMF', 70, 34), ('LMF', 9, 31), ('CF', 52, 46)],
    '424d':  [GK, ('CB', 66, 13), ('CB', 38, 13), ('RMF', 92, 22), ('LMF', 12, 22), ('DMF', 60, 22),  # direct
              ('SS', 58, 38), ('DMF', 44, 22), ('RWF', 92, 40), ('LWF', 12, 40), ('CF', 48, 45)],
    '4231b': [GK, ('CB', 64, 12), ('CB', 40, 12), ('RMF', 90, 25), ('LMF', 14, 25), ('DMF', 58, 22),  # wide triangles
              ('AMF', 54, 34), ('CMF', 44, 27), ('RWF', 88, 39), ('LWF', 16, 39), ('CF', 52, 45)],
    # out of possession
    '442h':  [GK, ('CB', 62, 12), ('CB', 42, 12), ('RB', 86, 13), ('LB', 18, 13), ('DMF', 58, 22),   # high press, M2 steps up
              ('SS', 60, 37), ('CMF', 44, 24), ('RMF', 86, 27), ('LMF', 18, 27), ('CF', 46, 41)],
    '442n':  [GK, ('CB', 62, 12), ('CB', 42, 12), ('RB', 86, 13), ('LB', 18, 13), ('DMF', 60, 21),   # narrow cage
              ('SS', 58, 37), ('DMF', 44, 21), ('CMF', 76, 27), ('CMF', 28, 27), ('CF', 46, 41)],
    '442m':  [GK, ('CB', 62, 11), ('CB', 42, 11), ('RB', 86, 12), ('LB', 18, 12), ('DMF', 58, 20),   # mid block
              ('SS', 56, 36), ('DMF', 46, 20), ('RMF', 86, 24), ('LMF', 18, 24), ('CF', 48, 40)],
    '4411l': [GK, ('CB', 62, 9), ('CB', 42, 9), ('RB', 86, 10), ('LB', 18, 10), ('DMF', 58, 17),     # low block
              ('AMF', 52, 28), ('DMF', 46, 17), ('RMF', 86, 21), ('LMF', 18, 21), ('CF', 52, 40)],
    '4141l': [GK, ('CB', 62, 9), ('CB', 42, 9), ('RB', 86, 10), ('LB', 18, 10), ('DMF', 52, 16),
              ('CMF', 62, 22), ('CMF', 42, 22), ('RMF', 86, 22), ('LMF', 18, 22), ('CF', 52, 40)],
    # extra kick-off shapes (slot semantics change: see notes)
    # diamond: RW slot = right 8, LW slot = second striker
    'dia':   [GK, ('CB', 64, 11), ('CB', 40, 11), ('RB', 88, 13), ('LB', 16, 13), ('DMF', 52, 19),
              ('AMF', 52, 32), ('CMF', 38, 26), ('CMF', 66, 26), ('CF', 44, 42), ('CF', 60, 42)],
    # 4-2-2-2: RW/LW slots = narrow 10s, M2 = second striker
    '4222':  [GK, ('CB', 64, 11), ('CB', 40, 11), ('RB', 88, 13), ('LB', 16, 13), ('DMF', 60, 21),
              ('CF', 44, 42), ('DMF', 44, 21), ('AMF', 66, 32), ('AMF', 38, 32), ('CF', 60, 42)],
    'diaA':  [GK, ('CB', 64, 12), ('CB', 40, 12), ('RMF', 94, 28), ('LMF', 10, 28), ('DMF', 52, 21),
              ('AMF', 52, 34), ('CMF', 34, 30), ('CMF', 70, 30), ('CF', 42, 45), ('CF', 62, 45)],
    'diaD':  [GK, ('CB', 62, 11), ('CB', 42, 11), ('RB', 86, 12), ('LB', 18, 12), ('DMF', 52, 18),
              ('AMF', 52, 30), ('CMF', 38, 23), ('CMF', 66, 23), ('CF', 44, 40), ('CF', 60, 40)],
    '4222A': [GK, ('CB', 66, 12), ('CB', 38, 12), ('RMF', 94, 28), ('LMF', 10, 28), ('DMF', 58, 22),
              ('CF', 44, 45), ('DMF', 46, 22), ('AMF', 68, 34), ('AMF', 36, 34), ('CF', 60, 45)],
    '4222D': [GK, ('CB', 62, 12), ('CB', 42, 12), ('RB', 86, 13), ('LB', 18, 13), ('DMF', 58, 21),
              ('CF', 44, 41), ('DMF', 46, 21), ('AMF', 66, 30), ('AMF', 38, 30), ('CF', 60, 41)],
    '4141h': [GK, ('CB', 62, 12), ('CB', 42, 12), ('RB', 86, 13), ('LB', 18, 13), ('DMF', 52, 19),
              ('CMF', 62, 27), ('CMF', 42, 27), ('RMF', 86, 27), ('LMF', 18, 27), ('CF', 52, 41)],
}

# ---------- back-three slots: GK RCB LCB RWB LWB CCB M1 M2 RAM LAM ST ----------
# 3-5-2 uses M1 = holding 6, M2 = left 8, RAM = right 8, LAM = second striker
B3 = {
    '3421':  [GK, ('CB', 70, 12), ('CB', 34, 12), ('RMF', 90, 24), ('LMF', 14, 24), ('CB', 52, 10),
              ('DMF', 60, 21), ('DMF', 44, 21), ('AMF', 66, 33), ('AMF', 38, 33), ('CF', 52, 43)],
    '343':   [GK, ('CB', 70, 12), ('CB', 34, 12), ('RMF', 90, 24), ('LMF', 14, 24), ('CB', 52, 10),
              ('DMF', 60, 21), ('DMF', 44, 21), ('RWF', 86, 37), ('LWF', 18, 37), ('CF', 52, 43)],
    '352':   [GK, ('CB', 70, 12), ('CB', 34, 12), ('RMF', 90, 25), ('LMF', 14, 25), ('CB', 52, 10),
              ('DMF', 52, 20), ('CMF', 38, 27), ('CMF', 66, 27), ('CF', 44, 42), ('CF', 60, 42)],
    # in possession
    '325wb': [GK, ('CB', 72, 13), ('CB', 32, 13), ('RWF', 97, 39), ('LWF', 7, 39), ('CB', 52, 11),
              ('DMF', 60, 22), ('DMF', 44, 22), ('AMF', 68, 34), ('AMF', 36, 34), ('CF', 52, 46)],
    '325c':  [GK, ('CB', 72, 13), ('CB', 32, 13), ('RMF', 95, 30), ('LMF', 9, 30), ('CB', 52, 11),   # central column,
              ('DMF', 56, 22), ('CMF', 48, 29), ('SS', 64, 38), ('SS', 40, 38), ('CF', 52, 46)],      # late wing-backs
    '352a':  [GK, ('CB', 72, 13), ('CB', 32, 13), ('RWF', 96, 38), ('LWF', 8, 38), ('CB', 52, 11),
              ('DMF', 52, 21), ('CMF', 38, 30), ('AMF', 66, 33), ('CF', 44, 44), ('CF', 60, 44)],
    # out of possession
    '541':   [GK, ('CB', 66, 9), ('CB', 38, 9), ('RB', 88, 11), ('LB', 16, 11), ('CB', 52, 8),
              ('DMF', 60, 18), ('DMF', 44, 18), ('RMF', 84, 23), ('LMF', 20, 23), ('CF', 52, 40)],
    '523':   [GK, ('CB', 68, 11), ('CB', 36, 11), ('RB', 88, 12), ('LB', 16, 12), ('CB', 52, 10),
              ('DMF', 60, 21), ('DMF', 44, 21), ('SS', 66, 36), ('SS', 38, 36), ('CF', 52, 41)],
    '532':   [GK, ('CB', 68, 10), ('CB', 36, 10), ('RB', 88, 11), ('LB', 16, 11), ('CB', 52, 9),
              ('DMF', 52, 19), ('CMF', 40, 23), ('CMF', 64, 23), ('CF', 44, 40), ('CF', 60, 40)],
    # 5-3-2 with deep wing-backs at kick-off, and 3-3-2-2 (M2 and RAM = two 10s)
    '532k':  [GK, ('CB', 68, 11), ('CB', 36, 11), ('RB', 88, 13), ('LB', 16, 13), ('CB', 52, 10),
              ('DMF', 52, 20), ('CMF', 38, 26), ('CMF', 66, 26), ('CF', 44, 42), ('CF', 60, 42)],
    '3322':  [GK, ('CB', 70, 12), ('CB', 34, 12), ('RMF', 88, 22), ('LMF', 16, 22), ('CB', 52, 10),
              ('DMF', 52, 20), ('AMF', 40, 31), ('AMF', 64, 31), ('CF', 44, 42), ('CF', 60, 42)],

}

# ---------- advanced instructions (value as stored in FL / PES21 EDIT) ----------
# Attacking list matches 4ccEditor's comments; the defensive list sits one higher than 4cc says
# (Gegenpress is stored as 13 on Arsenal, City, Barca, Bayern; Atlético/Getafe hold 11).
ATK = {'hug': 1, 'false9': 2, 'ffb': 3, 'afb': 4, 'wingrot': 5, 'tiki': 6, 'cross': 7}
DEF = {'swarm': 11, 'deep': 12, 'gegen': 13}

# style flags in storage order
STYLE_ORDER = ['atk', 'build', 'zone', 'posn', 'defs', 'contain', 'press']
STYLE_VAL = {'atk': {'counter': 0, 'poss': 1}, 'build': {'long': 0, 'short': 1}, 'zone': {'center': 0, 'wide': 1},
             'posn': {'maintain': 0, 'flex': 1}, 'defs': {'front': 0, 'allout': 1},
             'contain': {'middle': 0, 'wide': 1}, 'press': {'aggr': 0, 'cons': 1}}


def S(atk, build, zone, posn, defs, contain, press, sr, na, dl, cp, nd, ai=(), di=(), fbw=False):
    # fbw: full-backs may go all the way to the wing (only where the club really plays that way)
    return dict(fbw=fbw, atk=atk, build=build, zone=zone, posn=posn, defs=defs, contain=contain, press=press,
                sr=sr, na=na, dl=dl, cp=cp, nd=nd, ai=list(ai), di=list(di))


PROTECT = S('counter', 'long', 'wide', 'maintain', 'allout', 'middle', 'cons', 6, 1, 3, 9, 3)

# ---------- Premier League 2026/27 ----------
# plan = (kick-off, in possession, out of possession, settings)
PL = {
    101: ('Arsenal (Arteta)', 'B4', [
        ('433', '325L', '442h', S('poss', 'short', 'wide', 'flex', 'front', 'middle', 'aggr', 4, 2, 8, 7, 2, ['ffb'], ['gegen'])),
        ('4231', '325L', '442h', S('poss', 'short', 'wide', 'flex', 'front', 'middle', 'aggr', 4, 2, 8, 7, 2, ['ffb'], ['gegen'])),
        ('4141', '4231b', '4141l', PROTECT)]),
    173: ('Man City (Maresca)', 'B4', [
        ('433', '325R', '442h', S('poss', 'short', 'wide', 'flex', 'front', 'wide', 'aggr', 3, 2, 9, 8, 2, ['ffb', 'tiki'], ['gegen'])),
        ('4231', '325R', '442h', S('poss', 'short', 'wide', 'flex', 'front', 'wide', 'aggr', 3, 2, 9, 8, 2, ['ffb'], ['gegen'])),
        ('4141', '4231b', '4141l', PROTECT)]),
    103: ('Liverpool (Iraola)', 'B4', [
        ('4231', '325I', '442h', S('counter', 'short', 'wide', 'flex', 'front', 'middle', 'aggr', 5, 3, 8, 7, 2, ['afb'], ['gegen'], fbw=True)),
        ('433', '325L', '442h', S('counter', 'short', 'wide', 'flex', 'front', 'middle', 'aggr', 5, 3, 8, 7, 2, ['afb'], ['gegen'])),
        ('4231', '424d', '4411l', PROTECT)]),
    102: ('Chelsea (Xabi Alonso)', 'B3', [
        ('3421', '325c', '523', S('counter', 'short', 'center', 'flex', 'front', 'middle', 'aggr', 4, 2, 7, 8, 2, [], ['gegen'])),
        ('343', '325wb', '541', S('counter', 'short', 'wide', 'flex', 'front', 'middle', 'aggr', 4, 2, 6, 8, 2)),
        ('3421', '325wb', '541', PROTECT)]),
    100: ('Man Utd (Carrick)', 'B4', [
        ('4231', '325W', '442m', S('poss', 'short', 'wide', 'flex', 'front', 'middle', 'aggr', 5, 2, 6, 7, 2)),
        ('433', '325L', '442h', S('poss', 'short', 'wide', 'flex', 'front', 'middle', 'aggr', 5, 2, 7, 7, 2, [], ['gegen'])),
        ('4231', '4231b', '4411l', PROTECT)]),
    107: ('Aston Villa (Emery)', 'B4', [
        ('4231', '3241', '442m', S('poss', 'short', 'center', 'flex', 'front', 'middle', 'aggr', 4, 2, 10, 9, 2)),
        ('442', '424d', '442m', S('counter', 'short', 'wide', 'maintain', 'front', 'middle', 'aggr', 5, 2, 9, 9, 2)),
        ('4141', '4231b', '4141l', PROTECT)]),
    179: ('Tottenham (De Zerbi)', 'B4', [
        ('4231', '235', '442h', S('poss', 'short', 'center', 'flex', 'front', 'middle', 'aggr', 3, 2, 8, 8, 2, ['ffb', 'tiki'], ['gegen'])),
        ('433', '235', '442h', S('poss', 'short', 'center', 'flex', 'front', 'middle', 'aggr', 3, 2, 8, 8, 2, ['ffb'], ['gegen'])),
        ('4231', '4231b', '4411l', PROTECT)]),
    106: ('Newcastle (Jaissle)', 'B4', [
        ('4231', '325W', '442n', S('counter', 'long', 'wide', 'flex', 'front', 'middle', 'aggr', 6, 3, 8, 9, 2, [], ['gegen'])),
        ('433', '325L', '442h', S('counter', 'short', 'wide', 'flex', 'front', 'middle', 'aggr', 6, 3, 8, 8, 2, [], ['gegen'])),
        ('4231', '424d', '4411l', PROTECT)]),
    4071: ('Bournemouth (Marco Rose)', 'B4', [
        ('4231', '424d', '442m', S('counter', 'short', 'center', 'flex', 'front', 'middle', 'aggr', 4, 3, 8, 8, 2, [], ['gegen'])),
        ('442', '424d', '442h', S('counter', 'short', 'center', 'flex', 'front', 'middle', 'aggr', 4, 3, 8, 8, 2, [], ['gegen'])),
        ('4231', '4231b', '4411l', PROTECT)]),
    377: ('Brighton (Hürzeler)', 'B4', [
        ('433', '235', '442h', S('poss', 'short', 'wide', 'flex', 'front', 'middle', 'aggr', 3, 2, 8, 8, 2, ['ffb'], ['gegen'])),
        ('4231', '235', '442h', S('poss', 'short', 'wide', 'flex', 'front', 'middle', 'aggr', 3, 2, 8, 8, 2, ['ffb'], ['gegen'])),
        ('4231', '4231b', '4411l', PROTECT)]),
    4180: ('Brentford (Keith Andrews)', 'B4', [
        ('4231', '424d', '442m', S('counter', 'long', 'center', 'maintain', 'front', 'middle', 'cons', 6, 3, 6, 7, 2, ['cross'])),
        ('442', '424d', '442m', S('counter', 'long', 'wide', 'maintain', 'front', 'middle', 'cons', 6, 3, 6, 7, 2, ['cross'])),
        ('4141', '424d', '4141l', PROTECT)]),
    389: ('Nottingham Forest (Glasner)', 'B3', [
        ('3421', '325wb', '523', S('counter', 'long', 'wide', 'flex', 'front', 'wide', 'cons', 5, 2, 6, 8, 2)),
        ('343', '325wb', '541', S('counter', 'long', 'wide', 'flex', 'front', 'wide', 'cons', 5, 2, 5, 8, 2)),
        ('3421', '325wb', '541', PROTECT)]),
    382: ('Crystal Palace (Pierre Sage)', 'B3', [
        ('343', '325wb', '523', S('poss', 'short', 'wide', 'flex', 'front', 'middle', 'aggr', 4, 2, 7, 7, 2, [], ['gegen'])),
        ('3421', '325wb', '523', S('poss', 'short', 'wide', 'flex', 'front', 'middle', 'aggr', 4, 2, 7, 7, 2)),
        ('3421', '325wb', '541', PROTECT)]),
    177: ('Everton (Moyes)', 'B4', [
        ('4231m', '424d', '4411l', S('counter', 'long', 'wide', 'maintain', 'front', 'middle', 'cons', 6, 2, 4, 8, 3, ['cross'])),
        ('4141', '4231b', '4141l', S('counter', 'short', 'wide', 'maintain', 'front', 'middle', 'cons', 5, 2, 5, 8, 3)),
        ('4141', '424d', '4141l', PROTECT)]),
    178: ('Fulham (Arbeloa)', 'B4', [
        ('4231', '4231b', '442m', S('poss', 'short', 'wide', 'flex', 'front', 'middle', 'cons', 5, 2, 6, 7, 2)),
        ('433', '325L', '442h', S('poss', 'short', 'wide', 'flex', 'front', 'middle', 'aggr', 5, 2, 7, 7, 2)),
        ('4141', '424d', '4141l', PROTECT)]),
    4183: ('Coventry (Lampard)', 'B4', [
        ('4231', '424d', '442m', S('poss', 'short', 'wide', 'flex', 'front', 'middle', 'aggr', 5, 3, 6, 6, 2, ['afb'])),
        ('433', '424d', '442h', S('poss', 'short', 'wide', 'flex', 'front', 'middle', 'aggr', 5, 3, 7, 6, 2, ['afb'])),
        ('4141', '4231b', '4141l', PROTECT)]),
    1589: ('Hull City (Jakirović)', 'B3', [
        ('3421', '325wb', '541', S('counter', 'long', 'wide', 'maintain', 'front', 'middle', 'cons', 6, 2, 4, 9, 3)),
        ('343', '325wb', '523', S('counter', 'long', 'wide', 'maintain', 'front', 'middle', 'cons', 6, 2, 5, 8, 2)),
        ('3421', '325wb', '541', PROTECT)]),
    386: ('Ipswich (Gary O\'Neil)', 'B4', [
        ('4231', '424d', '442m', S('counter', 'short', 'wide', 'flex', 'front', 'middle', 'cons', 5, 2, 6, 8, 2)),
        ('433', '424d', '4141l', S('counter', 'short', 'wide', 'flex', 'front', 'middle', 'cons', 5, 2, 5, 8, 2)),
        ('4141', '424d', '4141l', PROTECT)]),
    104: ('Leeds (Farke)', 'B3', [
        ('352', '352a', '532', S('counter', 'short', 'wide', 'maintain', 'front', 'middle', 'cons', 5, 2, 5, 9, 2)),
        ('3421', '325wb', '541', S('counter', 'short', 'wide', 'maintain', 'front', 'middle', 'cons', 5, 2, 5, 9, 2)),
        ('352', '352a', '532', PROTECT)]),
    396: ('Sunderland (Le Bris)', 'B4', [
        ('4231', '4231b', '442m', S('poss', 'short', 'wide', 'flex', 'front', 'middle', 'aggr', 5, 2, 6, 7, 2, ['afb'])),
        ('433', '4231b', '442h', S('poss', 'short', 'wide', 'flex', 'front', 'middle', 'aggr', 5, 2, 7, 7, 2, ['afb'])),
        ('4141', '424d', '4141l', PROTECT)]),
}

# ---------- role movement between phases (user rule) ----------
# A player may only move one step from his kick-off role: CMF->AMF (not SS), AMF->SS, wingers/CF->SS.
CENTRAL = ['CB', 'DMF', 'CMF', 'AMF', 'SS', 'CF']
WIDE = {'L': ['LB', 'LMF', 'LWF'], 'R': ['RB', 'RMF', 'RWF']}
CROSS = {('LB', 'CB'), ('LB', 'DMF'), ('LB', 'CMF'), ('LMF', 'CMF'), ('LMF', 'AMF'), ('LWF', 'AMF'), ('LWF', 'SS'),
         ('RB', 'CB'), ('RB', 'DMF'), ('RB', 'CMF'), ('RMF', 'CMF'), ('RMF', 'AMF'), ('RWF', 'AMF'), ('RWF', 'SS')}
BAND = {'CB': (7, 15), 'DMF': (16, 25), 'CMF': (16, 34), 'AMF': (26, 34), 'SS': (35, 47), 'CF': (40, 47),
        'LB': (7, 15), 'RB': (7, 15), 'LMF': (16, 34), 'RMF': (16, 34), 'LWF': (35, 47), 'RWF': (35, 47)}


def side(p):
    return next((s for s, l in WIDE.items() if p in l), None)


def step_ok(a, b, fbw=False):
    if fbw and (a, b) in {('LB', 'LWF'), ('RB', 'RWF')}:
        return True
    if a == b:
        return True
    if a in CENTRAL and b in CENTRAL:
        return abs(CENTRAL.index(a) - CENTRAL.index(b)) == 1 and {a, b} != {'SS', 'CF'} or {a, b} == {'SS', 'CF'}
    if side(a) and side(a) == side(b):
        l = WIDE[side(a)]
        return abs(l.index(a) - l.index(b)) == 1
    return (a, b) in CROSS or (b, a) in CROSS


def adapt(src, tgt, fbw=False):
    """Pull a phase role back to one step from the kick-off role, keeping the spot as close as possible."""
    a, (b, x, y) = src[0], tgt
    if step_ok(a, b, fbw):
        return tgt
    if a in CENTRAL and b in CENTRAL:
        i, j = CENTRAL.index(a), CENTRAL.index(b)
        b = CENTRAL[i + (1 if j > i else -1)]
    elif side(a):                                   # wide player: stay in his lane, one step up/down
        l = WIDE[side(a)]
        rank = {'CB': 0, 'DMF': 1, 'CMF': 1, 'AMF': 1, 'SS': 2, 'CF': 2}.get(b, l.index(b) if b in l else 1)
        i = l.index(a)
        b = l[i + (1 if rank > i else -1)]
        x = min(x, 20) if side(a) == 'L' else max(x, 84)
    else:                                           # central player pushed wide: nearest central step
        b = CENTRAL[CENTRAL.index(a) + 1] if y > BAND[a][1] else CENTRAL[max(CENTRAL.index(a) - 1, 0)]
        x = min(max(x, 21), 83)
    lo, hi = BAND[b]
    y = min(max(y, lo), hi if b != 'DMF' else 25)
    assert step_ok(a, b) and valid(b, x, y), (a, tgt, b, x, y)
    return (b, x, y)


def plan_shapes(schema, plan):
    ko, att, de, _ = plan
    k = shapes(schema, ko)
    return [k] + [[adapt(k[i], s[i], plan[3].get('fbw', False)) for i in range(11)] for s in (shapes(schema, att), shapes(schema, de))]


SPECS = {**PL}


MIRROR = {'B4': [0, 2, 1, 4, 3, 7, 6, 5, 9, 8, 10], 'B3': [0, 2, 1, 4, 3, 5, 7, 6, 9, 8, 10]}
FLIP = {'LB': 'RB', 'RB': 'LB', 'LMF': 'RMF', 'RMF': 'LMF', 'LWF': 'RWF', 'RWF': 'LWF'}


def shapes(schema, key):
    lib = B4 if schema == 'B4' else B3
    if key.endswith('~'):                     # mirror image: swap left/right slots and reflect x
        base = lib[key[:-1]]
        s = [(FLIP.get(base[j][0], base[j][0]), 104 - base[j][1], base[j][2]) for j in MIRROR[schema]]
        s[0] = GK
    else:
        s = lib[key]
    assert len(s) == 11, key
    return s


def check_spec(tid, spec):
    name, schema, plans = spec
    errs = []
    for p, (ko, att, de, st) in enumerate(plans):
        sh = plan_shapes(schema, (ko, att, de, st))
        for phase, shp in zip(('ko', 'att', 'def'), sh):
            for k, (pos, x, y) in enumerate(shp):
                if not valid(pos, x, y):
                    errs.append(f'{name} plan{p + 1} {phase} slot{k} {pos}({x},{y})')
                if not step_ok(sh[0][k][0], pos, st.get('fbw', False)):
                    errs.append(f'{name} plan{p + 1} {phase} slot{k} {sh[0][k][0]}->{pos}')
            if len({(x, y) for _, x, y in shp}) < 11:
                errs.append(f'{name} plan{p + 1} {phase}: two players on one spot')
        for a in st['ai']:
            assert a in ATK
        for d in st['di']:
            assert d in DEF
    return errs


def encode(blk, spec):
    """Write all 3 presets of one team into a bytearray tactics block (0x274)."""
    _, schema, plans = spec
    for p, (ko, att, de, st) in enumerate(plans):
        o = T.preset_offset(p)
        for f, sh in enumerate(plan_shapes(schema, (ko, att, de, st))):
            fo = o + f * 33
            for k, (pos, x, y) in enumerate(sh):
                blk[fo + k] = CODE[pos]
                blk[fo + 11 + 2 * k] = y
                blk[fo + 11 + 2 * k + 1] = x
        so = o + 99
        for i, key in enumerate(STYLE_ORDER):
            blk[so + i] = STYLE_VAL[key][st[key]]
        io = so + 9
        ai = [ATK[a] for a in st['ai']] + [0, 0]
        di = [DEF[d] for d in st['di']] + [0, 0]
        for k, v in enumerate(ai[:2] + di[:2]):
            blk[io + 8 * k] = v
            blk[io + 8 * k + 4] = 0
        sl = io + 32
        blk[sl:sl + 5] = bytes([st['sr'], st['na'], st['dl'], st['cp'], st['nd']])
        blk[sl + 5 + 0xB] = 1          # fluid formation on, so the in/out-of-possession shapes are used
    return blk


if __name__ == '__main__':
    for tid, (name, schema, plans) in SPECS.items():
        for p, pl in enumerate(plans):
            k = shapes(schema, pl[0])
            for ph, key in zip(('att', 'def'), pl[1:3]):
                for i, (t, a) in enumerate(zip(shapes(schema, key), plan_shapes(schema, pl)[1 if ph == 'att' else 2])):
                    if t != a:
                        print(f'{name} plan{p + 1} {ph} slot{i}: {k[i][0]} -> {t} became {a}')
    bad = [e for tid, s in SPECS.items() for e in check_spec(tid, s)]
    print('\n'.join(bad) if bad else f'all {len(SPECS)} clubs valid')

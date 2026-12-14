# The hidden potential table

From the regens work. Found by disassembly of `FL_2027.exe` on 20 Nov 2026, verified live on 22 Nov 2026 (GigaPack world).

## Live results
- Values are real and sane: Haaland 90 (overall 90), Yamal 90 (87), J. Bellingham 89 (87), Mainoo 86 (82), Wirtz 87 (85), Musiala 86 (84). Potentials 56 to 90, on average 9.1 above the current overall. Rate B was 70 for every player read.
- Only 25,001 slots. In the GigaPack world 109,483 of 134,484 players have no own entry, mostly the pack's added players. In stock FL27 almost every player has one.
- Writes persist: a written potential and rate survived save, reload and a full game restart. The save stores the table.
- In the GigaPack world the table moves to cx + 0x4142AA4. Reading the offset from the exe (base + 0x1534D1C) gives the right value in both worlds, because fl26caps patches that instruction too.

## Where it is
```
cx    = [[base + 0x3705E10] + 0x48]
side  = cx + [base + 0x1534D1C]         (stock 0x1676324, GigaPack 0x4142AA4)
cap   = [base + 0x1534D29] = 25001      (hard-coded in the exe)
idx   = u16 at player record + 0x2C     (record stride 0x17C; this is not the player id)
entry = side + idx * 4                  (only if idx < 25001; otherwise the game falls back to entry 0)
```

## Bit layout of one entry
| Bits | Width | Meaning |
|---|---|---|
| 0-8 | 9 | Rate A: growth rate x100, read by the growth code in phases 0 and 1. Regens get clamp((pot - overall) / years, 0.5, 2.0) x 100. |
| 9-16 | 8 | Rate B: second rate x100, used in phase 2 (likely peak/decline). 70 for every player read. |
| 17-23 | 7 | Potential: `(d >> 17) & 0x7F` |
| 24-27 | 4 | Type: weighted random by player category; 0xF = none. Not decoded. |

## Who writes it
1. A general writer (base + 0x12DBE20): potential from the current overall plus a projected growth figure, clamped by age group, then rate A. Called from the save loader (base + 0x12E5EB0) and database setup. Saved entries were not recomputed on load.
2. The regen function (base + 0x1534CC0): builds a new regen's stats from the potential the game rolled, writes rate A, rate B = 70 and the type.

The growth code reads rate A and rate B, not the potential bits: write rate A together with potential if development should change.

## Lua recipe
```lua
local SIDE_OFF = ffi.cast("uint32_t*", base + 0x1534D1C)[0]
local SIDE_CAP = ffi.cast("uint32_t*", base + 0x1534D29)[0]

local function side_entry(cx, rec)
  local idx = ffi.cast("uint16_t*", rec + 0x2C)[0]
  if idx >= SIDE_CAP then return nil end              -- no own entry
  return ffi.cast("uint32_t*", cx + SIDE_OFF + idx * 4)
end

local function read_potential(cx, rec)
  local p = side_entry(cx, rec); if not p then return nil end
  local d = p[0]
  return bit.band(bit.rshift(d, 17), 0x7F), bit.band(d, 0x1FF), bit.band(bit.rshift(d, 9), 0xFF)
end
```

## Still open
- Whether the Development Sheet shows a written potential.
- Whether a written rate A changes growth (simulate two months against an untouched twin).

-- FL27 tactics record decoder (Tactics chat, 2026-11-24). Read only. For the Transfer AI chat to add to
-- ctx.fl27.transfers as tactics(team_id); see claude/fl27-tactics-log-20.md for the proof of the layout.
--
-- Where the record is (proven on 4 caps-world dumps, every club slot):
--   OFF_TACTICS = OFF_TEAMS + TEAM_CAPACITY * 0x690 + 60, one 600-byte slot per team-table slot, same order.
--   Caps world (GigaPack): OFF_TEAMS 0x4942170, capacity 8000 -> OFF_TACTICS 0x56135AC.
--   Carabao layout (old careers): OFF_TEAMS 0x1877070, capacity 1600 -> 0x1B074AC (proven 11-17, log 9).
--   Stock layout: never verified. Return nil there.
-- Bytes 0..539 of a slot are the club's tactics; bytes 540..599 belong to the NEXT slot's manager block.
-- Never read or write past the club count.

local POS = { [0]="GK","CB","LB","RB","DMF","CMF","LMF","RMF","AMF","LWF","RWF","SS","CF" }
local STYLE = {
  { "attacking_style",  "counter_attack", "possession" },
  { "build_up",         "long_pass",      "short_pass" },
  { "attacking_area",   "wide",           "centre" },   -- 0 = wide, 1 = centre (proven 2026-11-25)
  { "positioning",      "maintain",       "flexible" },
  { "defensive_style",  "frontline_pressure", "all_out_defence" },
  { "containment_area", "centre",         "wide" },
  { "pressuring",       "aggressive",     "conservative" },
}
local SLIDER = { "support_range", "attack_numbers", "defensive_line", "compactness", "defence_numbers" }
local PHASE = { "kick_off", "in_possession", "out_of_possession" }

-- raw: string of at least 540 bytes (the slot as read from memory). Returns a table, or nil + reason.
local function tactics_decode(raw)
  if type(raw) ~= "string" or #raw < 540 then return nil, "record too short" end
  local function b(off) return string.byte(raw, off + 1) end   -- string.byte is 1-based
  local t = { presets = {}, raw_hex = nil }
  for p = 0, 2 do
    local o = 4 + 160 * p
    local pr = { formations = {}, styles = {}, instructions = {}, sliders = {} }
    for f = 0, 2 do
      local fo = o + 33 * f
      local slots = {}
      for s = 0, 10 do
        local code = b(fo + s)
        slots[s + 1] = { code = code, position = POS[code] or "?", y = b(fo + 11 + 2 * s), x = b(fo + 12 + 2 * s) }
      end
      pr.formations[PHASE[f + 1]] = slots
    end
    for i, d in ipairs(STYLE) do
      local v = b(o + 99 + i - 1)
      pr.styles[d[1]] = { value = v, name = d[v + 2] or "?" }
    end
    for k = 0, 3 do
      local io = o + 108 + 8 * k
      local bytes8 = {}
      for j = 0, 7 do bytes8[j + 1] = b(io + j) end
      pr.instructions[k + 1] = { id = bytes8[1], kind = (k < 2) and "attacking" or "defensive", bytes = bytes8 }
    end
    for i, nm in ipairs(SLIDER) do pr.sliders[nm] = b(o + 140 + i - 1) end
    pr.fluid_formation = b(o + 156)
    t.presets[p + 1] = pr
  end
  t.lineup = {}
  for i = 0, 39 do t.lineup[i + 1] = b(484 + i) end      -- squad indices, XI first; 255 = empty
  t.takers = {}
  for i = 0, 5 do t.takers[i + 1] = b(524 + i) end
  t.join_attack = { b(530), b(531), b(532) }              -- squad indices, 255 = none
  t.captain = b(533)
  t.switch_preset_tactics = b(537)
  local hx = {}
  for i = 1, 600 do hx[i] = string.format("%02x", string.byte(raw, i) or 0) end
  t.raw_hex = table.concat(hx)
  return t
end

-- Wrapper the Transfer chat can adapt to its own helpers (rd, OFF_TEAMS, TEAM_STRIDE, team count, layout name).
-- tactics_offset: 0x56135AC in the caps layout, 0x1B074AC in the Carabao layout, nil otherwise.
local function make_tactics(rd, cx, OFF_TEAMS, TEAM_STRIDE, team_count, tactics_offset)
  return function(team_id)
    if not tactics_offset then return nil, "tactics offset not verified for this layout" end
    local n = team_count()
    if not n or n < 1 then return nil, "no career loaded" end
    for i = 0, n - 1 do
      local s = rd(cx + OFF_TEAMS + i * TEAM_STRIDE, 4)
      local ident = string.byte(s, 1) + 256 * (string.byte(s, 2) + 256 * (string.byte(s, 3) + 256 * string.byte(s, 4)))
      if math.floor(ident / 16384) == team_id and ident % 16384 == i then
        local t, err = tactics_decode(rd(cx + tactics_offset + i * 600, 600))
        if t then t.team_id = team_id; t.slot = i end
        return t, err
      end
    end
    return nil, "team not in this career"
  end
end

return { tactics_decode = tactics_decode, make_tactics = make_tactics }

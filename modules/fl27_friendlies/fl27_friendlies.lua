-- fl27_friendlies.lua: put the user's club into one of the game's own pre-season tour groups.
--
-- The game draws two summer tour groups each season (competitions 105 and 107, four clubs, 2/5/8 Aug). When the
-- user's club is drawn, the game offers its three matches as playable "Pre-season friendly Cup" matches. Once per
-- ML day this module checks for a summer group whose matches are all still to come; if the user is in no tour,
-- it swaps the user's club in for a random club of a random group (one with no clash: no user match within a
-- day of a tour date). The winter tour (106) is left alone.
-- Findings: claude/fl27-friendlies-findings-2.md and -3.md in the FL 20XX project.
--
-- For other modules (Technical Area): ctx.fl27.friendlies
--   enabled() -> bool          automatic join on or off (default on, kept in modules\fl27_friendlies.cfg)
--   set_enabled(on)            switch it, saved at once
--   last_join() -> nil or { day, comp, comp_name, opponents = { names }, text }   text is the invitation line in the
--                              player's language (string table below, English fallback)
--
-- Commands, one per line in modules\fl27_friendlies_cmd.txt (read every ~2 s, emptied after); answers go to
-- modules\fl27_friendlies.log:
--   tours                  list the tour groups and the user's tour rows in the calendar
--   joindry|<comp>|<id>    show what a join would write (comp 105 or 107; id = team id of the club to replace)
--   join|<comp>|<id>       do it
--
-- GigaPack world (Mod Studio caps layout) only. Reads with ReadProcessMemory, writes with ffi.copy.
-- Log lines are for us. The only text the player sees is in STRINGS (shown by Technical Area).

local m = {}
local X = {}
local VERSION = "0.5.4"

local RVA_GLOBAL, OFF_CX, OFF_BLK = 0x3705E10, 0x48, 0x78
-- the tour tables (Standings screen) live in a second block, [root + OFF_BLK]: one object per competition
local TABLE_OBJ = { [105] = 0x486F1C, [107] = 0x488798 }
local TABLE_ENTRANTS, ENTRANT_ROW, ENTRANT_ROWS = 0x14, 0x10, 48
local TABLE_ROWS, TABLE_ROW, TABLE_ROW_IDENT = 0x314, 0x14, 4
local TABLE_DRAW_COUNT, TABLE_DRAW, DRAW_ROW = 0x6D8, 0x6DC, 0x14
local OFF_DATE, OFF_HUMAN = 0x49145EC, 0x49145F4
local OFF_HUMAN_ALT = { 0x4265230, 0x4254254, 0x4914634 }
local OFF_TEAM_COUNT, OFF_TEAMS, TEAM_STRIDE = 0xB6C3CD0, 0x4942170, 0x690
local OFF_SLOTS, SLOT_SIZE, SLOT_COUNT = 0x2EC, 0x14, 8
local OFF_RECORDS, REC_SIZE, REC_FIRST, REC_END = 0x5D4CF20, 596, 65536, 90000
local OFF_CAL, CAL_ROW, CAL_BUCKET_ROWS = 0x42EDCEC, 0x20, 16
local FIX_FROM, FIX_LEN = 0xA7E2750, 0x400000
local MEMBERS_FROM, MEMBERS_LEN = 0x5BD0000, 0x20000
local SUMMER = { [105] = true, [107] = true }
local ALL_TOURS = { 105, 106, 107 }
local NONE = 0xFFFFFFFF
local FRAMES_PER_POLL = 120
local CLASH_DAYS = 1

-- the All-Star team lives in the game's empty "World Selection" club
local WS_TEAM_ID = 5129
local SQUAD_OFF, SQUAD_ROWS, NUMBERS_OFF = 0x14C, 40, 0x29A
local FORMATION_OFF, FORMATION_LEN, ORDER_OFF, TAKERS_OFF = 0x460, 0x140, 0x5A0, 0x5C8
local AS_FILE = "fl27_friendlies_allstar.txt"

-- player-visible text, by language; English is the fallback. %s = the opponents.
local LANG = "en"
local STRINGS = {
    en = {
        tour = "Pre-season friendly Cup",
        invited = "Your club has been invited to the Pre-season friendly Cup: %s, on 2nd, 5th and 8th August.",
        allstar = "To mark your trophy, a World All-Star XI has asked to play you in next summer's Pre-season friendly Cup.",
    },
}
local function text(key) return (STRINGS[LANG] or STRINGS.en)[key] or STRINGS.en[key] end

local dir, proc, base
local frames = 0
local last_problem
local auto_on = true
local last_day, last_join
local allstar_on, allstar_rule = true, "overall"
local pending        -- an All-Star invite waiting for the transfers index: "tour"
local offer          -- the All-Star offer waiting for an answer: { user, day, when, text, players }
local fl27           -- ctx.fl27, for the transfers module's best_players

ffi.cdef [[
    void* FRN_GetCurrentProcess(void) __asm__("GetCurrentProcess");
    int FRN_ReadProcessMemory(void* h, const void* a, void* b, size_t n, size_t* got) __asm__("ReadProcessMemory");
]]

function X.say(fmt, ...)
    local s = string.format(fmt, ...)
    log("friendlies: " .. s)
    local f = io.open(dir .. "fl27_friendlies.log", "a")
    if f then f:write(os.date("%Y-%m-%d %H:%M:%S "), s, "\n") f:close() end
end

-- memory --------------------------------------------------------------------------------------------

-- n bytes at addr as a Lua string, or nil when the range is not readable
function X.read(addr, n)
    local b = ffi.new("uint8_t[?]", n)
    local got = ffi.new("size_t[1]")
    if ffi.C.FRN_ReadProcessMemory(proc, ffi.cast("const void*", addr), b, n, got) == 0 or tonumber(got[0]) ~= n then
        return nil
    end
    return ffi.string(b, n)
end

function X.write(addr, s)
    ffi.copy(ffi.cast("void*", addr), s, #s)
end

local function u8(s, o) return s:byte(o + 1) end
local function u16(s, o) local a, b = s:byte(o + 1, o + 2) return a + b * 256 end
local function u32(s, o) local a, b, c, d = s:byte(o + 1, o + 4) return a + b * 256 + c * 65536 + d * 16777216 end
local function p16(v) return string.char(v % 256, math.floor(v / 256) % 256) end
local function p32(v) return p16(v % 65536) .. p16(math.floor(v / 65536)) end

function X.ptr(addr)
    local s = X.read(addr, 8)
    if not s then return nil end
    return u32(s, 0) + u32(s, 4) * 4294967296
end

-- the ML context, checked against the caps layout (sane team count and date), and the tour table block
function X.context()
    local g = X.ptr(base + RVA_GLOBAL)
    local cx = g and g ~= 0 and X.ptr(g + OFF_CX)
    if not cx or cx == 0 then return nil, "no Master League loaded" end
    local blk = X.ptr(g + OFF_BLK)
    if not blk or blk == 0 then return nil, "tour table block not found" end
    local s = X.read(cx + OFF_TEAM_COUNT, 4)
    local d = X.read(cx + OFF_DATE, 4)
    if not s or not d then return nil, "ML block not readable" end
    local teams, y, mo = u32(s, 0), u16(d, 0), u8(d, 2)
    if teams < 1000 or teams > 20000 or y < 2000 or y > 2100 or mo < 1 or mo > 12 then
        return nil, string.format("not the GigaPack caps layout (teams %d, date %d-%d)", teams, y, mo)
    end
    return cx, blk
end

function X.today(cx)
    local d = X.read(cx + OFF_DATE, 4)
    return u16(d, 0) * 10000 + u8(d, 2) * 100 + u8(d, 3)
end

-- the user's club identity: the main field, else two of the three backups that agree (main is 0xFFFFFFFF on day one)
function X.user_club(cx)
    local main = u32(X.read(cx + OFF_HUMAN, 4), 0)
    if main ~= NONE then return main end
    local v = {}
    for i, off in ipairs(OFF_HUMAN_ALT) do v[i] = u32(X.read(cx + off, 4), 0) end
    if v[1] ~= NONE and (v[1] == v[2] or v[1] == v[3]) then return v[1] end
    if v[2] ~= NONE and v[2] == v[3] then return v[2] end
    return nil
end

-- data ----------------------------------------------------------------------------------------------

-- team table as one string; names and record offsets by identity
function X.teams(cx)
    local n = u32(X.read(cx + OFF_TEAM_COUNT, 4), 0)
    local s = X.read(cx + OFF_TEAMS, n * TEAM_STRIDE)
    local t = { raw = s, at = {}, name = {} }
    for k = 0, n - 1 do
        local o = k * TEAM_STRIDE
        local ident = u32(s, o)
        t.at[ident] = o
        t.name[ident] = s:sub(o + 5, o + 68):match("^[^%z]*")
    end
    return t
end

function X.name(t, ident) return t.name[ident] or string.format("0x%X", ident) end

-- every match record of the tour competitions: { [comp] = { {idx, comp, round, date, home, away}, ... } }
function X.tour_records(cx)
    local s = X.read(cx + OFF_RECORDS + REC_FIRST * REC_SIZE, (REC_END - REC_FIRST) * REC_SIZE)
    local out = {}
    for _, c in ipairs(ALL_TOURS) do out[c] = {} end
    for i = 0, REC_END - REC_FIRST - 1 do
        local o = i * REC_SIZE
        local comp = u16(s, o + 20)
        local y = u16(s, o + 24)
        if out[comp] and y >= 2000 and y <= 2100 then
            local list = out[comp]
            list[#list + 1] = { idx = REC_FIRST + i, comp = comp, round = u8(s, o + 22),
                date = y * 10000 + u8(s, o + 26) * 100 + u8(s, o + 27), home = u32(s, o + 36), away = u32(s, o + 40) }
        end
    end
    return out
end

function X.cal_rows(cx)
    local s = X.read(cx + OFF_CAL, CAL_BUCKET_ROWS * CAL_ROW)
    local rows = {}
    for r = 0, CAL_BUCKET_ROWS - 1 do rows[r + 1] = s:sub(r * CAL_ROW + 1, (r + 1) * CAL_ROW) end
    return rows
end

local function row_type(row) return u8(row, 0) end
local function row_date(row) return u16(row, 4) * 10000 + u8(row, 6) * 100 + u8(row, 7) end

-- commands ------------------------------------------------------------------------------------------

function X.tours(cx)
    local t = X.teams(cx)
    local user = X.user_club(cx)
    X.say("tours: today %d, your club %s", X.today(cx), user and X.name(t, user) or "unknown")
    local recs = X.tour_records(cx)
    for _, c in ipairs(ALL_TOURS) do
        for _, r in ipairs(recs[c]) do
            X.say("  comp %d round %d %d  %s v %s  (record %d)", c, r.round, r.date, X.name(t, r.home), X.name(t, r.away), r.idx)
        end
    end
    for i, row in ipairs(X.cal_rows(cx)) do
        if row_type(row) == 4 then
            X.say("  calendar row %d: %d record %d comp %d v %s", i - 1, row_date(row), u32(row, 8), u32(row, 12), X.name(t, u32(row, 24)))
        end
    end
end

-- 6. the tour table object: the old club's identity in its entrants, standings and draw lists.
-- Each list must hold every group member once, or the layout is not what we know.
function X.table_plan(blk, comp, old, user, members)
    local h = blk + TABLE_OBJ[comp]
    local s = X.read(h, TABLE_DRAW + 4 * DRAW_ROW)
    if not s then return nil, "tour table not readable" end
    if u16(s, 0) ~= comp or u32(s, 4) ~= comp then return nil, "tour table header is not competition " .. comp end
    if u32(s, TABLE_DRAW_COUNT) ~= 4 then return nil, "tour table draw count is not 4" end
    local lists = {
        { "entrants", TABLE_ENTRANTS, ENTRANT_ROW, ENTRANT_ROWS },
        { "standings", TABLE_ROWS + TABLE_ROW_IDENT, TABLE_ROW, 4 },
        { "draw", TABLE_DRAW, DRAW_ROW, 4 },
    }
    local w = {}
    for _, l in ipairs(lists) do
        local name, from, step, rows = l[1], l[2], l[3], l[4]
        local seen, at = {}, nil
        for k = 0, rows - 1 do
            local ident = u32(s, from + k * step)
            if ident ~= NONE then
                if not members[ident] or seen[ident] then return nil, "tour table " .. name .. " list does not match the group" end
                seen[ident] = true
                if ident == old then at = from + k * step end
            end
        end
        for ident in pairs(members) do
            if not seen[ident] then return nil, "tour table " .. name .. " list does not match the group" end
        end
        w[#w + 1] = { addr = h + at, bytes = p32(user), what = string.format("tour table %s list (block+0x%X)", name, h + at - blk) }
    end
    return w
end

-- everything a join would write, as a list of { addr, bytes, what }; nil and a reason when a check fails
-- newcomer: the identity that takes the old club's place (the user's club unless given, e.g. World Selection)
function X.plan(cx, blk, comp, team_id, newcomer)
    if not SUMMER[comp] then return nil, "only the summer tours (105, 107) for now" end
    local t = X.teams(cx)
    local user = X.user_club(cx)
    if not user then return nil, "your club is not known yet (wait one ML day)" end
    local new = newcomer or user
    if not t.at[new] then return nil, string.format("newcomer 0x%X is not a team", new) end
    local recs = X.tour_records(cx)
    local group = recs[comp]
    if #group == 0 then return nil, "no records for competition " .. comp end

    local old
    local members = {}
    for _, r in ipairs(group) do
        members[r.home], members[r.away] = true, true
        if math.floor(r.home / 16384) == team_id then old = r.home end
        if math.floor(r.away / 16384) == team_id then old = r.away end
    end
    if not old then return nil, string.format("team %d is not in competition %d", team_id, comp) end
    if old == user then return nil, "the club to replace is your own" end
    for _, c in ipairs(ALL_TOURS) do
        for _, r in ipairs(recs[c]) do
            if r.home == new or r.away == new then return nil, X.name(t, new) .. " is already in tour " .. c end
        end
    end
    local today = X.today(cx)
    local mine = {}
    for _, r in ipairs(group) do
        if r.date <= today then return nil, string.format("the tour has started (record %d on %d)", r.idx, r.date) end
        if r.home == old or r.away == old then mine[#mine + 1] = r end
    end
    table.sort(mine, function(a, b) return a.date < b.date end)

    local w = {}
    local function add(addr, bytes, what) w[#w + 1] = { addr = addr, bytes = bytes, what = what } end

    -- 1. match records and 2. the fixture index: the old club's identity -> the newcomer's
    local fix = X.read(cx + FIX_FROM, FIX_LEN)
    if not fix then return nil, "fixture index not readable" end
    for _, r in ipairs(mine) do
        local rec = cx + OFF_RECORDS + r.idx * REC_SIZE
        local side = r.home == old and 36 or 40
        add(rec + side, p32(new), string.format("record %d %s", r.idx, side == 36 and "home" or "away"))
        -- the byte after comp is round + 0x40 for the second match of a round, so it is left out of the pattern
        local pat = p32(r.home) .. p32(r.away) .. p16(r.idx % 65536) .. "\255\255" .. p16(comp)
        local at = fix:find(pat, 1, true)
        if not at then return nil, "fixture index entry not found for record " .. r.idx end
        if fix:find(pat, at + 1, true) then return nil, "fixture index entry not unique for record " .. r.idx end
        add(cx + FIX_FROM + at - 1 + (side - 36), p32(new), string.format("fixture index of record %d", r.idx))
    end

    -- 3. the group's member list: the old club's u32 with the other members next to it
    local ms = X.read(cx + MEMBERS_FROM, MEMBERS_LEN)
    local found
    local pos = ms:find(p32(old), 1, true)
    while pos do
        local near = ms:sub(math.max(1, pos - 12), pos + 15)
        local all = true
        for ident in pairs(members) do
            if not near:find(p32(ident), 1, true) then all = false end
        end
        if all then
            if found then return nil, "group member list not unique" end
            found = pos
        end
        pos = ms:find(p32(old), pos + 1, true)
    end
    if not found then return nil, "group member list not found" end
    add(cx + MEMBERS_FROM + found - 1, p32(new), "group member list")

    -- 4. competition slots in the team records: move the tour slot from the old club to the newcomer's first free one
    local oo, uo = t.at[old], t.at[new]
    local old_slot, user_slot
    for j = 0, SLOT_COUNT - 1 do
        local c = u16(t.raw, oo + OFF_SLOTS + j * SLOT_SIZE)
        if c == comp then old_slot = j elseif old_slot and c ~= 0xFFFF then return nil, "old club has slots after the tour slot" end
    end
    for j = 0, SLOT_COUNT - 1 do
        local c = u16(t.raw, uo + OFF_SLOTS + j * SLOT_SIZE)
        if c == 0xFFFF then user_slot = j break end
    end
    if not old_slot then return nil, "old club has no slot for competition " .. comp end
    if not user_slot then return nil, X.name(t, new) .. " has no free competition slot" end
    local slot_bytes = t.raw:sub(oo + OFF_SLOTS + old_slot * SLOT_SIZE + 1, oo + OFF_SLOTS + (old_slot + 1) * SLOT_SIZE)
    local empty_slot = t.raw:sub(uo + OFF_SLOTS + user_slot * SLOT_SIZE + 1, uo + OFF_SLOTS + (user_slot + 1) * SLOT_SIZE)
    add(cx + OFF_TEAMS + uo + OFF_SLOTS + user_slot * SLOT_SIZE, slot_bytes, "newcomer's slot " .. user_slot)
    add(cx + OFF_TEAMS + oo + OFF_SLOTS + old_slot * SLOT_SIZE, empty_slot, "old club's slot " .. old_slot .. " emptied")

    -- 5. the user's calendar list. For the user: three type-4 rows, merged by date into the first bucket.
    -- For another newcomer: the user's rows against the old club (when the user is in this group) name the newcomer.
    local rows = X.cal_rows(cx)
    if new ~= user then
        local ours = {}
        for _, r in ipairs(mine) do ours[r.idx] = true end
        for i, row in ipairs(rows) do
            if row_type(row) == 4 and ours[u32(row, 8)] and u32(row, 24) == old then
                add(cx + OFF_CAL + (i - 1) * CAL_ROW + 24, p32(new), "your calendar row " .. (i - 1) .. " opponent")
            end
        end
        local tw, why = X.table_plan(blk, comp, old, new, members)
        if not tw then return nil, why end
        for _, e in ipairs(tw) do w[#w + 1] = e end
        return w, string.format("%s replaces %s in competition %d (%d matches)", X.name(t, new), X.name(t, old), comp, #mine)
    end
    local used, empty_row = {}, nil
    for _, row in ipairs(rows) do
        if row_type(row) == 0 then empty_row = empty_row or row else used[#used + 1] = row end
    end
    if #used + #mine > CAL_BUCKET_ROWS or not empty_row then return nil, "calendar bucket has no room" end
    for _, r in ipairs(mine) do
        local y, mo, d = math.floor(r.date / 10000), math.floor(r.date / 100) % 100, r.date % 100
        local opp = r.home == old and r.away or r.home
        used[#used + 1] = string.char(4, 0, 0, 0) .. p16(y) .. string.char(mo, d) .. p32(r.idx) .. p32(comp)
            .. p32(r.round) .. p32(2) .. p32(opp) .. p32(0)
    end
    for k, row in ipairs(used) do used[k] = { row = row, date = row_date(row), k = k } end
    table.sort(used, function(a, b) if a.date ~= b.date then return a.date < b.date end return a.k < b.k end)
    local bucket = {}
    for k = 1, CAL_BUCKET_ROWS do bucket[k] = used[k] and used[k].row or empty_row end
    add(cx + OFF_CAL, table.concat(bucket), string.format("calendar bucket (%d rows used)", #used))

    local tw, why = X.table_plan(blk, comp, old, user, members)
    if not tw then return nil, why end
    for _, e in ipairs(tw) do w[#w + 1] = e end

    return w, string.format("%s replaces %s in competition %d (%d matches)", X.name(t, user), X.name(t, old), comp, #mine)
end

function X.join(cx, blk, comp, team_id, really, newcomer)
    local w, msg = X.plan(cx, blk, comp, team_id, newcomer)
    if not w then X.say("join %d|%d refused: %s", comp, team_id, msg) return false end
    X.say("%s %s", really and "join:" or "joindry:", msg)
    for _, e in ipairs(w) do
        local before = X.read(e.addr, #e.bytes)
        X.say("  %s at 0x%X: %d bytes%s", e.what, e.addr, #e.bytes, before == e.bytes and " (already so)" or "")
        if really then X.write(e.addr, e.bytes) end
    end
    if really then
        for _, e in ipairs(w) do
            if X.read(e.addr, #e.bytes) ~= e.bytes then X.say("  CHECK FAILED at 0x%X (%s)", e.addr, e.what) return false end
        end
        X.say("join: written and read back; open the Schedule to see the matches")
    end
    return true
end

-- automatic join ---------------------------------------------------------------------------------------

-- days since 2000-01-01 for a yyyymmdd number (enough for "within a day" checks across month ends)
local function day_number(d)
    local y, mo, dd = math.floor(d / 10000), math.floor(d / 100) % 100, d % 100
    if mo < 3 then y, mo = y - 1, mo + 12 end
    return 365 * y + math.floor(y / 4) - math.floor(y / 100) + math.floor(y / 400) + math.floor((153 * (mo - 3) + 2) / 5) + dd
end

-- every match record date of the user's club, as day numbers
function X.user_days(cx, user)
    local s = X.read(cx + OFF_RECORDS + REC_FIRST * REC_SIZE, (REC_END - REC_FIRST) * REC_SIZE)
    local days = {}
    for i = 0, REC_END - REC_FIRST - 1 do
        local o = i * REC_SIZE
        local y = u16(s, o + 24)
        if y >= 2000 and y <= 2100 and (u32(s, o + 36) == user or u32(s, o + 40) == user) then
            days[#days + 1] = day_number(y * 10000 + u8(s, o + 26) * 100 + u8(s, o + 27))
        end
    end
    return days
end

-- once per ML day: join a summer group if the user is in none and one is open and clash-free
function X.auto(cx, blk)
    local user = X.user_club(cx)
    if not user then return end
    local recs = X.tour_records(cx)
    local today = X.today(cx)
    for c in pairs(SUMMER) do
        for _, r in ipairs(recs[c]) do
            if r.home == user or r.away == user then X.auto_allstar(cx, blk, c, recs[c], today) return end
        end
    end
    local mine = X.user_days(cx, user)
    local open = {}
    for c in pairs(SUMMER) do
        local group, ok = recs[c], #recs[c] == 6
        for _, r in ipairs(group) do
            if r.date <= today then ok = false end
            for _, d in ipairs(mine) do
                if math.abs(d - day_number(r.date)) <= CLASH_DAYS then ok = false end
            end
        end
        if ok then open[#open + 1] = c end
    end
    if #open == 0 then return end
    table.sort(open)
    local comp = open[math.random(#open)]
    local clubs = {}
    for _, r in ipairs(recs[comp]) do
        clubs[r.home], clubs[r.away] = true, true
    end
    local list = {}
    for ident in pairs(clubs) do list[#list + 1] = ident end
    table.sort(list)
    local old = list[math.random(#list)]
    X.say("auto: today %d, joining competition %d in place of team %d", today, comp, math.floor(old / 16384))
    if not X.join(cx, blk, comp, math.floor(old / 16384), true) then return end
    local t = X.teams(cx)
    local names = {}
    for _, ident in ipairs(list) do
        if ident ~= old then names[#names + 1] = X.name(t, ident) end
    end
    last_join = { day = today, comp = comp, comp_name = text("tour"), opponents = names, text = string.format(text("invited"), table.concat(names, ", ")) }
    X.auto_allstar(cx, blk, comp, X.tour_records(cx)[comp], today)
end

-- an accepted All-Star match joins the user's group while none of its matches has been played
function X.auto_allstar(cx, blk, comp, group, today)
    local a = X.as_load()
    if not a or not allstar_on then return end
    for _, r in ipairs(group) do
        if r.date <= today then return end
    end
    if X.allstar_join(cx, blk, comp, a) then X.as_save(nil) end
end

-- All-Star match -----------------------------------------------------------------------------------------

function X.ws_ident(t)
    for ident in pairs(t.at) do
        if math.floor(ident / 16384) == WS_TEAM_ID then return ident end
    end
end

-- the club row index of player pid in team club_id's squad list (national teams reuse it the same way)
local function club_row(t, club_id, pid)
    for ident, o in pairs(t.at) do
        if math.floor(ident / 16384) == club_id then
            for j = 0, SQUAD_ROWS - 1 do
                local a = u32(t.raw, o + SQUAD_OFF + j * 8)
                if a == 0xFFFF then break end
                if u32(t.raw, o + SQUAD_OFF + j * 8 + 4) == pid then return a end
            end
        end
    end
end

-- a random club's formation (11 position codes) to play in, from clubs with a full squad
function X.template(t)
    local list = {}
    for ident, o in pairs(t.at) do
        if math.floor(ident / 16384) ~= WS_TEAM_ID and u32(t.raw, o + SQUAD_OFF + 17 * 8) ~= 0xFFFF then list[#list + 1] = ident end
    end
    table.sort(list)
    return list[math.random(#list)]
end

-- the eleven and eleven substitutes (second best for each place): { { player_id, name, club_id, club, position } }
function X.allstar_pick(cx, t, user, template)
    local T = fl27 and fl27.transfers
    if not (T and T.best_players) then return nil, "the transfers module has no best_players yet" end
    local o = t.at[template]
    local roles = {}
    for k = 0, 10 do roles[k + 1] = u8(t.raw, o + FORMATION_OFF + k) end
    local taken, first, second = {}, {}, {}
    for pass = 1, 2 do
        for k, pos in ipairs(roles) do
            local rows, why = T.best_players(pos, 30, allstar_rule, math.floor(user / 16384))
            if not rows then return nil, why end
            local got
            for _, r in ipairs(rows or {}) do
                if not taken[r.player_id] and club_row(t, r.club_id, r.player_id) then got = r break end
            end
            if not got then return nil, "no free player for position " .. pos end
            taken[got.player_id] = true
            if pass == 1 then first[k] = got else second[k] = got end
        end
    end
    for _, r in ipairs(second) do first[#first + 1] = r end
    return first
end

-- the writes that make World Selection this squad, playing in the template club's formation
function X.allstar_plan(cx, t, ws, template, players)
    local o, so = t.at[ws], t.at[template]
    local base = cx + OFF_TEAMS + o
    local rows, nums, order = {}, {}, {}
    for j = 1, SQUAD_ROWS do
        local p = players[j]
        if p then
            local idx = club_row(t, p.club_id, p.player_id)
            if not idx then return nil, string.format("player %d is not in club %d's squad any more", p.player_id, p.club_id) end
            rows[j], nums[j], order[j] = p32(idx) .. p32(p.player_id), p16(j), string.char(j - 1)
        else
            rows[j], nums[j], order[j] = p32(0xFFFF) .. p32(0), p16(0), "\255"
        end
    end
    return {
        { addr = base + SQUAD_OFF, bytes = table.concat(rows), what = "World Selection squad (" .. #players .. " players)" },
        { addr = base + NUMBERS_OFF, bytes = table.concat(nums), what = "World Selection shirt numbers" },
        { addr = base + FORMATION_OFF, bytes = t.raw:sub(so + FORMATION_OFF + 1, so + FORMATION_OFF + FORMATION_LEN),
          what = "World Selection formation, from " .. X.name(t, template) },
        { addr = base + ORDER_OFF, bytes = table.concat(order), what = "World Selection line-up order" },
        { addr = base + TAKERS_OFF, bytes = string.rep(string.char(10), 6), what = "World Selection captain and set pieces" },
    }
end

function X.write_all(w)
    for _, e in ipairs(w) do X.write(e.addr, e.bytes) end
    for _, e in ipairs(w) do
        if X.read(e.addr, #e.bytes) ~= e.bytes then X.say("  CHECK FAILED at 0x%X (%s)", e.addr, e.what) return false end
    end
    return true
end

-- the accepted All-Star match, kept on disk until next summer: line 1 "user|template", then "player_id|club_id"
function X.as_load()
    local f = io.open(dir .. AS_FILE, "r")
    if not f then return nil end
    local head = f:read("*l")
    local user, template = (head or ""):match("^(%d+)|(%d+)$")
    local players = {}
    for line in f:lines() do
        local pid, club = line:match("^(%d+)|(%d+)$")
        if pid then players[#players + 1] = { player_id = tonumber(pid), club_id = tonumber(club) } end
    end
    f:close()
    if not user then return nil end
    return { user = tonumber(user), template = tonumber(template), players = players }
end

function X.as_save(a)
    local f = io.open(dir .. AS_FILE, "w")
    if not f then return end
    if a then
        f:write(a.user, "|", a.template, "\n")
        for _, p in ipairs(a.players) do f:write(p.player_id, "|", p.club_id, "\n") end
    end
    f:close()
end

-- TA asks after a trophy. when = "tour" (next summer's Pre-season friendly Cup); "june" is not possible yet.
function X.allstar_invite(cx, when)
    if not allstar_on then return nil, "All-Star match is switched off" end
    if when ~= "tour" then return nil, "only \"tour\" is possible so far" end
    local t = X.teams(cx)
    local user = X.user_club(cx)
    if not user then return nil, "your club is not known yet" end
    local ws = X.ws_ident(t)
    if not ws then return nil, "World Selection not found" end
    local template = X.template(t)
    local players, why = X.allstar_pick(cx, t, user, template)
    if why == "building" then
        pending = when
        X.say("allstar: waiting for the transfers index")
        return nil, "building"
    end
    if not players then return nil, why end
    local list = {}
    for _, p in ipairs(players) do
        list[#list + 1] = { player_id = p.player_id, club_id = p.club_id, name = p.name, club = p.club, position = p.position }
    end
    offer = { user = user, template = template, day = X.today(cx), when = when, text = text("allstar"), players = list }
    X.say("allstar: offer made (%d players, formation of %s)", #list, X.name(t, template))
    return offer
end

-- TA's calendar: the user's match against World Selection once it is in a tour (read from the game, so it
-- lasts through saves and restarts), else the accepted offer waiting on disk with the summer window it will use
function X.allstar_scheduled(cx)
    local user = X.user_club(cx)
    if not user then return nil end
    local ws = X.ws_ident(X.teams(cx))
    local recs = X.tour_records(cx)
    for c in pairs(SUMMER) do
        for _, r in ipairs(recs[c]) do
            if (r.home == user and r.away == ws) or (r.home == ws and r.away == user) then
                return { accepted = true, joined = true, day = r.date, comp = c, comp_name = text("tour") }
            end
        end
    end
    local a = X.as_load()
    if not a or a.user ~= user then return nil end
    local today = X.today(cx)
    local y = math.floor(today / 10000)
    if today % 10000 > 802 then y = y + 1 end
    return { accepted = true, joined = false, day = nil, from = y * 10000 + 802, to = y * 10000 + 808, comp_name = text("tour") }
end

-- the All-Star join: World Selection gets the squad and takes a club's place in the user's summer group
function X.allstar_join(cx, blk, comp, a)
    local t = X.teams(cx)
    local user = X.user_club(cx)
    local ws = X.ws_ident(t)
    if not ws or user ~= a.user then return false end
    local tw, why = X.allstar_plan(cx, t, ws, a.template, a.players)
    if not tw then X.say("allstar: refused: %s", why) return false end
    local recs = X.tour_records(cx)
    local list = {}
    for _, r in ipairs(recs[comp]) do
        for _, ident in ipairs({ r.home, r.away }) do
            if ident ~= user and ident ~= ws then list[ident] = true end
        end
    end
    local clubs = {}
    for ident in pairs(list) do clubs[#clubs + 1] = ident end
    table.sort(clubs)
    local old = clubs[math.random(#clubs)]
    local jw, msg = X.plan(cx, blk, comp, math.floor(old / 16384), ws)
    if not jw then X.say("allstar: join refused: %s", msg) return false end
    X.say("allstar: %s", msg)
    if not X.write_all(tw) or not X.write_all(jw) then return false end
    X.say("allstar: World Selection written and joined, read back")
    return true
end

function X.load_cfg()
    local f = io.open(dir .. "fl27_friendlies.cfg", "r")
    if not f then return end
    local s = f:read("*a")
    f:close()
    auto_on = not s:find("auto%s*=%s*0")
    allstar_on = not s:find("allstar%s*=%s*0")
    allstar_rule = s:find("rule%s*=%s*match_rating") and "match_rating" or "overall"
end

function X.save_cfg()
    local f = io.open(dir .. "fl27_friendlies.cfg", "w")
    if f then
        f:write("auto = ", auto_on and "1" or "0", "\n", "allstar = ", allstar_on and "1" or "0", "\n", "rule = ", allstar_rule, "\n")
        f:close()
    end
end

function X.commands(cx, blk)
    local path = dir .. "fl27_friendlies_cmd.txt"
    local f = io.open(path, "r")
    if not f then return end
    local text = f:read("*a")
    f:close()
    if not text or not text:find("%S") then return end
    f = io.open(path, "w")
    if f then f:close() end
    for line in text:gmatch("[^\r\n]+") do
        local cmd = line:match("^%s*(.-)%s*$")
        local verb, comp, id = cmd:match("^(%a+)|(%d+)|(%d+)$")
        if cmd == "tours" then
            X.tours(cx)
        elseif verb == "join" or verb == "joindry" then
            X.join(cx, blk, tonumber(comp), tonumber(id), verb == "join")
        elseif cmd == "allstaroffer" then
            -- research: make an offer now and leave it for Technical Area's letter (Accept / Decline)
            local o, why = X.allstar_invite(cx, "tour")
            if not o then X.say("allstar: no offer yet: %s", why) end
        elseif cmd == "allstar" then
            -- research: make and accept an offer now, then join it if the user is in an unstarted group
            local o, why = X.allstar_invite(cx, "tour")
            if o then
                X.as_save(o)
                offer = nil
                X.say("allstar: accepted (research command)")
                X.auto(cx, blk)
            else
                X.say("allstar: no offer: %s", why)
            end
        elseif cmd ~= "" then
            X.say("unknown command %q (tours, allstar, allstaroffer, joindry|<comp>|<team id>, join|<comp>|<team id>)", cmd)
        end
    end
end

-- Sider ---------------------------------------------------------------------------------------------

function m.display_frame(ctx)
    frames = frames + 1
    if frames % FRAMES_PER_POLL ~= 0 then return end
    local cx, blk = X.context()
    local why = blk
    if not cx then
        if why ~= "no Master League loaded" and why ~= last_problem then X.say("%s", why) end
        last_problem = why
        last_day = nil
        return
    end
    last_problem = nil
    X.commands(cx, blk)
    local today = X.today(cx)
    if today ~= last_day then
        last_day = today
        if auto_on then X.auto(cx, blk) end
    end
    if pending and fl27.transfers.best_players_ready() then
        local when = pending
        pending = nil
        local _, why = X.allstar_invite(cx, when)
        if why then X.say("allstar: no offer: %s", why) end
    end
end

function m.init(ctx)
    dir = ctx.sider_dir .. "modules\\"
    proc = ffi.C.FRN_GetCurrentProcess()
    local b = memory.get_process_info().base
    base = tonumber(memory.unpack("u64", memory.pack("u64", b)))
    X.load_cfg()
    math.randomseed(os.time())
    ctx.fl27 = ctx.fl27 or {}
    fl27 = ctx.fl27
    ctx.fl27.friendlies = {
        version = VERSION,
        enabled = function() return auto_on end,
        set_enabled = function(on) auto_on = on and true or false X.save_cfg() X.say("automatic join %s", auto_on and "on" or "off") end,
        last_join = function() return last_join end,
        allstar_enabled = function() return allstar_on end,
        allstar_set_enabled = function(on) allstar_on = on and true or false X.save_cfg() end,
        allstar_set_rule = function(rule)
            if rule ~= "overall" and rule ~= "match_rating" then return false end
            allstar_rule = rule
            X.save_cfg()
            return true
        end,
        allstar_invite = function(when)
            local cx = X.context()
            if not cx then return nil, "no Master League loaded" end
            return X.allstar_invite(cx, when or "tour")
        end,
        allstar_offer = function() return offer end,
        allstar_accept = function()
            if not offer then return false end
            X.as_save(offer)
            X.say("allstar: accepted, plays in the next summer tour")
            offer = nil
            return true
        end,
        allstar_decline = function() offer = nil return true end,
        allstar_scheduled = function()
            local cx = X.context()
            if not cx then return nil end
            return X.allstar_scheduled(cx)
        end,
    }
    ctx.register("display_frame", m.display_frame)
    X.say("v%s ready, automatic join %s (research commands in modules\\fl27_friendlies_cmd.txt)", VERSION, auto_on and "on" or "off")
end

m.X = X
return m

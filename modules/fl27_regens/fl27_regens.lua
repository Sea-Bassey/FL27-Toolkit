--[[
fl27_regens.lua  (v1, report only)

In Master League the game never creates players. On 1 July it turns each retiring player back
into a 16-year-old in the same slot: same player id, name, nationality, club and face, with his
abilities only a few points lower (see claude/fl27-regens-findings.md). This module will give
those players a new identity. Version 1 changes nothing in the game: it only finds them and writes
what it would do.

  * every day in June: a copy of the player table goes to modules\fl27_regens_june.bin
  * on the first day of July it sees: the live table is compared with that copy. A player whose age
    went down is a regen. For each one the report gives the new name and nationality it would get,
    a target rating and potential (a few gems), or "restore" when the retirement looks too early
    (fl27_regens.ini, early retirement).
  * report: modules\fl27_regens_report_<year>_<club>.txt, journal: modules\fl27_regens.log

Settings: modules\fl27_regens.ini. Read-only: no memory writes, no hooks.
--]]

local m = {}
if not memory then return m end

local floor = math.floor
local S = 0x17C                                  -- player record size
local RVA_MANAGER_GLOBAL, OFF_MANAGER_CONTEXT = 0x3705E10, 0x48
local OFF_DATE, OFF_HUMAN = 0x1642A24, 0x1642A2C
local OFF_PLAYER_COUNT, OFF_TEAM_COUNT, OFF_TEAMS = 0xD0BCE8, 0xD0BCEC, 0xADF4BC
local TEAM_STRIDE = 0x690
local NO_CLUB = 0xFFFFFFFF

local CFG = {
    enabled = true,
    home_share = 0.70,          -- share of a club's regens from the club's own country
    db_share = 0.15,            -- share of given/family names taken from real players of the nationality
    youth_base = 52,            -- rating at 16 for a club whose best 11 average 60
    youth_club_factor = 0.35,   -- plus this per point of the club's best-11 average above 60
    youth_spread = 4,           -- standard deviation of that rating
    youth_min = 40, youth_max = 68,
    potential_gap = 18,         -- potential = rating + this + potential_club_factor * (xi - 70)
    potential_club_factor = 0.4,
    potential_spread = 5,
    potential_max = 88,
    potential_own_tier = 0.35,  -- share of a regen's potential drawn from his own club's level
    gem_chance = 0.01,          -- (not used since v1.18: see gem_chance_early / gem_chance_late)
    gem_chance_early = 0.015,   -- share of regens that are gems in a career's first youth_gap_seasons seasons
    gem_chance_late = 0.007,    -- ... and afterwards (transfer chat 25-season simulation, 15 Nov)
    youth_gap_seasons = 8,      -- seasons from first_season with the youth-gap fill and early gem rate
    youth_gap_share = 0.5,      -- share of new regens aged 18-21 in those seasons
    youth_gap_per_year = 1.8,   -- rating per year of age above 16 for those
    potential_bonus_share = 0.5, -- share of normal regens with +1 potential (= +0.5 on average)
    gem_rating_bonus = 6, gem_potential_min = 84, gem_potential_max = 93, gem_max = 75, gem_squeeze = 0.7,
    gem_high = 76, gem_high_min = 1, gem_high_max = 3,   -- v1.20: at most 1-3 gems a season start above 76
    salary_factor = 3,          -- a new regen's salary = the game's x this, at most salary_max a year
    salary_max = 15600,         -- units of 100 EUR a year (15600 = EUR 30,000 a week)
    keep_early = true,          -- restore a player the game retired too early
    keep_max_age = 32,          -- ... aged this or younger
    keep_gap = 5,               -- ... rated within this of his club's best-11 average
    faces = true,               -- give regens library faces at launch (career last played)
    capture_batch = 0,          -- 1-5: portrait capture, library faces on the capture squad
    map_batch = 0,
    pack_share = 0.25,          -- chance a regen (whose player had a real face) gets a free pack face of his group
    hair_mix = 0.5,             -- chance a regen takes his hair style and colour from another face of his group
    fa_share = 0.35,            -- chance a regen gets a young free agent's real face
    visible_leagues = "17,18,19,20,50,79",  -- real faces go here first (plus your own league)
    visible_real = 1.0,         -- chance of a real face for a regen in a visible league
    other_real = 0.05,          -- ... elsewhere
    names = true,               -- write the regens' new names into the loaded career
    body = true,                -- ... and a height and weight of their own
    contracts = true,           -- regens at clubs without a contract get one (salary shown, 2-5 years)
    ratings = true,             -- regens get the report's target rating (abilities shaped like a real young player)
    nationality = true,         -- ... and the nationality their new name comes from
    restore = true,             -- early retirements come back as the real player (age, abilities, value)
    skills = true,
    styles = true,              -- new regens get the playing style and COM styles of a real young player
    accessories = true,         -- regens with a new face get sleeves, socks, tape, gloves like a real player              -- new regens get 0-2 skills instead of the retired player's
    per_save = true,            -- each save gets its own regen files (club + which players retired there)
    -- saves whose regens were done before v1.10: their regens get the new value and 3x salary once
    upgrade_keys = "1327_1898256422",
    first_season = 2027,        -- first July with regens (catch-up reports start here)
    -- v1.21 (20 Nov): the game also makes about as many regens on 1-3 January (contracts that
    -- end 31 Dec). A December copy is kept like the June one and a January report does the same work.
    winter = true,
    gem_season_share = 0.5,     -- with two reports a season each gets this share of the gem odds, so the
                                -- gems a season stay as agreed (and the 1-3 gems above 76 are a season's)
    dbages = "modules\\fl27_regens_dbages.txt",  -- id|age at the database start: finds regens missed before v1.21
    beard_mix = 0.15,           -- chance a regen takes his facial hair from another face of his group              -- n > 0: appearance mapping test, reads modules\fl27_regens_map_<n>.txt
}
local function next_id_of(t) for k in pairs(t) do return k end return nil end
-- test: player ids whose real face and portrait are hidden (the game then draws a generated face)
local HIDE = {}
local FACE_TEST = {}
local DONOR_OF, PORTRAIT_OK = {}, {}   -- regen id -> library donor; donors with a portrait file   -- ini face_test = <player id>:<donor id> ... (test of the appearance file)

local sider_dir
local function journal(fmt, ...)
    local s = string.format(fmt, ...)
    log(s)
    local f = io.open(sider_dir .. "modules\\fl27_regens.log", "a")
    if f then f:write(os.date("%Y-%m-%d %H:%M:%S "), s, "\n") f:close() end
end

local function read_settings()
    local f = io.open(sider_dir .. "modules\\fl27_regens.ini", "r")
    if not f then journal("regens: no fl27_regens.ini, using the defaults") return end
    for line in f:lines() do
        local k, v = line:match("^%s*([%w_]+)%s*=%s*([^;]-)%s*$")
        if k == "hide_faces" then
            for x in v:gmatch("%d+") do HIDE[tonumber(x)] = true end
        elseif k == "face_test" then
            for a, b in v:gmatch("(%d+)%s*:%s*(%d+)") do FACE_TEST[tonumber(a)] = tonumber(b) end
        elseif k and CFG[k] ~= nil then
            if type(CFG[k]) == "boolean" then
                v = v:lower()
                CFG[k] = (v == "yes" or v == "on" or v == "true" or v == "1")
            elseif type(CFG[k]) == "string" then
                CFG[k] = v
            else
                local n = tonumber(v)
                if n then CFG[k] = n else journal("regens: ini %s: not a number (%s), default kept", k, v) end
            end
        end
    end
    f:close()
end

-- ---------------------------------------------------------------------------------------------
-- byte helpers on record strings (offsets 0-based)

local function u8(s, o) return s:byte(o + 1) end
local function u16s(s, o) local a, b = s:byte(o + 1, o + 2) return a + b * 256 end
local function u32s(s, o) local a, b, c, d = s:byte(o + 1, o + 4) return a + b * 256 + c * 65536 + d * 16777216 end
local function bits(s, off, start, width)
    local size = floor((start + width + 7) / 8)
    local v = 0
    for i = size - 1, 0, -1 do v = v * 256 + s:byte(off + i + 1) end
    return floor(v / 2 ^ start) % 2 ^ width
end
local function name_of(r) return r:sub(0x39, 0x39 + 45):match("^[^%z]*") end
local function age_of(r) return bits(r, 0x1C, 0, 6) end

-- ---------------------------------------------------------------------------------------------
-- PES 2021 overall (same formula as fl27_ai_transfers.lua)

local ABIL = {
    { 0x03, 0 }, { 0x06, 5 }, { 0x05, 6 }, { 0x08, 0 }, { 0x09, 6 }, { 0x0A, 5 }, { 0x08, 7 },
    { 0x0C, 0 }, { 0x0E, 5 }, { 0x10, 0 }, { 0x14, 7 }, { 0x18, 7 }, { 0x18, 0 }, { 0x19, 6 },
    { 0x15, 6 }, { 0x16, 5 }, { 0x1A, 5 }, { 0x04, 0 }, { 0x0C, 7 }, { 0x0D, 6 },
    { 0x04, 7 }, { 0x10, 7 }, { 0x11, 6 }, { 0x12, 5 }, { 0x14, 0 },
}
local POS = { "GK", "CB", "LB", "RB", "DMF", "CMF", "LMF", "RMF", "AMF", "LWF", "RWF", "SS", "CF" }
local OVR_W = {
    { 0, 0, 6, 6, 7, 5, 7, 7, 14, 17, 17, 15, 31 }, { 0, 0, 9, 9, 18, 23, 15, 15, 23, 19, 19, 19, 23 },
    { 0, 0, 9, 9, 10, 16, 17, 17, 17, 15, 15, 13, 9 }, { 0, 0, 5, 5, 5, 8, 8, 8, 7, 7, 7, 6, 5 },
    { 0, 0, 0, 0, 18, 23, 7, 7, 21, 5, 5, 9, 0 }, { 0, 0, 14, 14, 19, 21, 12, 12, 14, 9, 9, 9, 0 },
    { 0, 0, 0, 0, 0, 0, 0, 0, 17, 11, 11, 14, 36 }, { 0, 22, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 3 },
    { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 }, { 0, 0, 0, 0, 12, 0, 4, 4, 0, 0, 0, 0, 0 },
    { 0, 10, 16, 16, 3, 4, 24, 24, 5, 15, 15, 9, 5 }, { 0, 0, 14, 14, 3, 6, 21, 21, 7, 15, 15, 21, 5 },
    { 0, 0, 0, 0, 0, 0, 0, 0, 0, 5, 5, 6, 3 }, { 11, 19, 11, 11, 5, 0, 0, 0, 0, 0, 0, 0, 3 },
    { 11, 19, 8, 8, 9, 3, 0, 0, 2, 2, 2, 2, 8 }, { 0, 0, 4, 4, 4, 2, 0, 0, 3, 4, 4, 5, 2 },
    { 0, 9, 14, 14, 14, 17, 13, 13, 3, 6, 6, 4, 0 }, { 0, 25, 14, 14, 7, 3, 0, 0, 0, 0, 0, 0, 0 },
    { 0, 17, 8, 8, 3, 0, 0, 0, 0, 0, 0, 0, 0 }, { 0, 8, 5, 5, 1, 0, 0, 0, 0, 0, 0, 0, 0 },
}
local OVR_BONUS = { 8, 8, 9, 9, 9, 8, 8, 8, 8, 10, 10, 9, 8 }
local OVR_WF = { 0, 23, 56, 56, 23, 23, 56, 56, 37, 47, 47, 37, 38 }

local function curve(a)
    if a <= 61 then return a - 9 end
    local adj = { [62] = -6, [63] = -4, [64] = -2, [65] = 0, [66] = 1, [67] = 3, [68] = 5, [69] = 6, [70] = 7, [71] = 8 }
    if adj[a] then return a + adj[a] end
    if a <= 73 then return a + 10 elseif a <= 75 then return a + 12 elseif a <= 77 then return a + 13 end
    return a + 14
end

-- overall of a record, or nil when the record does not look like a player
local function overall_of(r)
    local pi = bits(r, 0x07, 4, 4) + 1
    if pi > 13 then return nil end
    local ab = {}
    for k = 1, 25 do
        local v = bits(r, ABIL[k][1], ABIL[k][2], 7)
        if v < 40 or v > 99 then return nil end
        ab[k] = v
    end
    local wf = bits(r, 0x22, 4, 2) + 1
    local s = 0
    for k = 1, 20 do s = s + (ab[k] - 25) * OVR_W[k][pi] end
    local gka = floor((ab[21] + ab[25]) / 2)
    local gkr = floor((ab[22] + ab[23] + ab[24]) / 3)
    if pi == 1 then s = s + (gka - 25) * 50 + (gkr - 25) * 48 end
    s = s + (wf - 1) * OVR_WF[pi]
    local base = floor((s + 50) / 100) + OVR_BONUS[pi]
    if pi == 1 then return math.max(40, base), pi end
    local tot = 0
    for k = 1, 20 do tot = tot + ab[k] end
    local avg = floor((floor((tot + gka + gkr) * 100 / 22) + 50) / 100)
    return math.max(40, floor((base * 60 + curve(avg) * 40 + 50) / 100)), pi
end

-- ---------------------------------------------------------------------------------------------
-- random numbers: Park-Miller, seeded per player and season so a report is the same every time

local function rng(id, year, salt)
    local st = (id * 31 + year * 7919 + salt * 104729) % 2147483646 + 1
    local r = {}
    function r.unit()
        st = (st * 16807) % 2147483647
        return st / 2147483647
    end
    function r.normal(sd)
        local u1, u2 = r.unit(), r.unit()
        return math.sqrt(-2 * math.log(u1)) * math.cos(2 * math.pi * u2) * sd
    end
    function r.pick(t) return t[floor(r.unit() * #t) + 1] end
    return r
end

local function clampn(v, lo, hi) if v < lo then return lo elseif v > hi then return hi end return v end

-- ---------------------------------------------------------------------------------------------
-- live memory

ffi.cdef[[ int IsBadReadPtr(const void *p, size_t n); ]]
local base

local function num(p) return tonumber(memory.unpack("u64", memory.pack("u64", p))) end
local function rd(addr, n)
    if addr < 0x10000 or ffi.C.IsBadReadPtr(ffi.cast("void *", addr), n) ~= 0 then return nil end
    return memory.read(addr, n)
end
local function u64(a) local s = rd(a, 8) return s and tonumber(memory.unpack("u64", s)) end
local function u32(a) local s = rd(a, 4) return s and memory.unpack("u32", s) end

-- Layouts of the ML block. "caps": FL Mod Studio's fl26caps.lua (GigaPack world, set
-- teams8000/m131000, block 0x1877068 -> 0xb877f68) moves every table; offsets taken from its
-- patch list in sider.log (20 Nov 2026). A layout counts only if its counts and its date look right.
local layout_seen
local function detect_layout(cx)
    local function sane(pc, tc, dt)
        local p, t, d = u32(cx + pc), u32(cx + tc), rd(cx + dt, 2)
        if not (p and t and d and p > 1000 and p < 400000 and t > 100 and t < 20000) then return false end
        local y = memory.unpack("u16", d)
        return y >= 2020 and y <= 2070
    end
    local name
    if sane(0xB6C3CCC, 0xB6C3CD0, 0x49145EC) then
        OFF_PLAYER_COUNT, OFF_TEAM_COUNT, OFF_TEAMS = 0xB6C3CCC, 0xB6C3CD0, 0x4942170
        OFF_DATE, OFF_HUMAN = 0x49145EC, 0x49145F4  -- verified live 21 Nov: Club Brugge 0x43424D (0xFFFFFFFF until the first ML day after a load)
        name = "Mod Studio caps (GigaPack world)"
    elseif sane(0xD0BCE8, 0xD0BCEC, 0x1642A24) then
        OFF_PLAYER_COUNT, OFF_TEAM_COUNT, OFF_TEAMS = 0xD0BCE8, 0xD0BCEC, 0xADF4BC
        OFF_DATE, OFF_HUMAN = 0x1642A24, 0x1642A2C
        name = "stock FL27"
    elseif sane(0x3B2087C, 0x3B20880, 0x1642A24) then
        OFF_PLAYER_COUNT, OFF_TEAM_COUNT, OFF_TEAMS = 0x3B2087C, 0x3B20880, 0x1877070
        OFF_DATE, OFF_HUMAN = 0x1642A24, 0x1642A2C
        name = "older Mod Studio"
    else
        return false
    end
    if layout_seen ~= name then layout_seen = name journal("%s layout: %s, %d players, %d clubs", "regens:", name, u32(cx + OFF_PLAYER_COUNT), u32(cx + OFF_TEAM_COUNT)) end
    return true
end

-- v1.26: when no layout fits and modules\\fl27_regens_diag.txt exists, log what is there and scan the block for the player count u32 next to the team count (research, read only)
local diag_n, diag_t = 0, 0
local function layout_diag(cx, mgr, rawcx)
    if os.time() - diag_t < 5 then return end
    diag_t = os.time()
    local df = io.open(sider_dir .. "modules\\fl27_regens_diag.txt", "r")
    if not df then return end
    local want = df:read("*a") df:close()
    if not want or not want:match("%S") then return end
    df = io.open(sider_dir .. "modules\\fl27_regens_diag.txt", "w") if df then df:close() end
    diag_n = diag_n + 1
    local function h(v) return v and string.format("0x%X", v) or "nil" end
    if not cx then
        journal("regens: diag %d: base %s, manager [base+0x%X] = %s, its +0x%X = %s: no ML block there", diag_n, h(base), RVA_MANAGER_GLOBAL, h(mgr), OFF_MANAGER_CONTEXT, h(rawcx))
        for k = 0, 0x100, 8 do
            local v = mgr and mgr >= 0x10000 and u64(mgr + k)
            if v and v > 0x10000 then
                local c1, c2, y = u32(v + 0xB6C3CCC), u32(v + 0xD0BCE8), rd(v + 0x49145EC, 2)
                if c1 or c2 then journal("regens: diag:   mgr+0x%X = %s: caps count %s, stock count %s, caps year %s", k, h(v), h(c1), h(c2), y and memory.unpack("u16", y) or "nil") end
            end
        end
        return
    end
    local function y16(o) local d = rd(cx + o, 4) return d and string.format("%d-%d-%d", memory.unpack("u16", d:sub(1, 2)), d:byte(3), d:byte(4)) or "nil" end
    journal("regens: diag %d: cx %s; caps counts %s %s date %s; stock counts %s %s date %s; old-mod counts %s %s",
        diag_n, h(cx), h(u32(cx + 0xB6C3CCC)), h(u32(cx + 0xB6C3CD0)), y16(0x49145EC),
        h(u32(cx + 0xD0BCE8)), h(u32(cx + 0xD0BCEC)), y16(0x1642A24), h(u32(cx + 0x3B2087C)), h(u32(cx + 0x3B20880)))
    local hits, off, CH = 0, 0, 0x100000
    while off < 0xC000000 and hits < 12 do
        local s = rd(cx + off, CH + 8)
        if not s then journal("regens: diag scan stopped at %s (not readable)", h(off)) break end
        local pos = 1
        while true do
            local i = s:find("\182\15\2\0", pos, true)
            if not i or i > CH then break end
            local t = memory.unpack("u32", s:sub(i + 4, i + 7))
            journal("regens: diag: 135094 at %s, next u32 %d", h(off + i - 1), t)
            hits = hits + 1
            pos = i + 1
            if hits >= 12 then break end
        end
        off = off + CH
    end
    journal("regens: diag scan done (%d hits)", hits)
end

local function find_context()
    local mgr = u64(base + RVA_MANAGER_GLOBAL)
    if not mgr or mgr < 0x10000 then layout_diag(nil, mgr) return nil end
    local cx = u64(mgr + OFF_MANAGER_CONTEXT)
    if not cx or cx < 0x10000 then layout_diag(nil, mgr, cx) return nil end
    if not detect_layout(cx) then layout_diag(cx) return nil end
    local d = rd(cx + OFF_DATE, 4)
    if not d then return nil end
    local y = memory.unpack("u16", d:sub(1, 2))
    return cx, y, d:byte(3), d:byte(4)
end

-- the whole player table as one string, read in 1 MB pieces
local function read_players(cx)
    local np = u32(cx + OFF_PLAYER_COUNT)
    if not np then return nil end
    local total, parts, off = np * S, {}, 0
    while off < total do
        local n = math.min(1048576, total - off)
        local s = rd(cx + off, n)
        if not s then return nil end
        parts[#parts + 1] = s
        off = off + n
    end
    return table.concat(parts), np
end

local function read_teams(cx)
    local tc = u32(cx + OFF_TEAM_COUNT)
    local raw = tc and rd(cx + OFF_TEAMS, tc * TEAM_STRIDE)
    if not raw then return nil end
    local teams = {}
    for i = 0, tc - 1 do
        local o = i * TEAM_STRIDE
        local ident = u32s(raw, o)
        teams[ident] = {
            name = raw:sub(o + 5, o + 50):match("^[^%z]*"),
            country = u8(raw, o + 0x418),
            league = u16s(raw, o + 0x2EC),
        }
    end
    return teams
end

-- ---------------------------------------------------------------------------------------------
-- June snapshot: "FLRG", u16 year, u8 month, u8 day, u32 player count, u32 human club, then the table

local SNAP = "modules\\fl27_regens_june.bin"

local function le(v, n) local t = {} for i = 1, n do t[i] = string.char(v % 256) v = floor(v / 256) end return table.concat(t) end

local SNAP_DEC = "modules\\fl27_regens_dec.bin"   -- v1.21: the December copy, for the January report

local function write_snapshot(cx, y, mo, d, file)
    file = file or SNAP
    local what = (file == SNAP) and "June" or "December"
    local tab, np = read_players(cx)
    if not tab then journal("regens: %s copy failed (player table unreadable)", what) return end
    -- written in place: Sider's Lua has no os.remove / os.rename
    local f = io.open(sider_dir .. file, "wb")
    if not f then journal("regens: cannot write %s", file) return end
    f:write("FLRG", le(y, 2), le(mo, 1), le(d, 1), le(np, 4), le(u32(cx + OFF_HUMAN) or 0, 4), tab)
    f:close()
    journal("regens: %s copy %04d-%02d-%02d, %d players", what, y, mo, d, np)
end

local function read_snapshot(file)
    local f = io.open(sider_dir .. (file or SNAP), "rb")
    if not f then return nil end
    local s = f:read("*a")
    f:close()
    if #s < 16 or s:sub(1, 4) ~= "FLRG" then return nil end
    return { year = u16s(s, 4), month = u8(s, 6), day = u8(s, 7), np = u32s(s, 8), human = u32s(s, 12), tab = s:sub(17) }
end

-- ---------------------------------------------------------------------------------------------
-- name banks: harvested from the database's own players, per nationality
-- (a researched bank file will be added in v2)

local function build_names(tab, np)
    local bank = {}
    local taken = {}
    for i = 0, np - 1 do
        local r = tab:sub(i * S + 1, (i + 1) * S)
        local nm = name_of(r)
        if #nm > 0 then
            taken[nm] = true
            local nat = u8(r, 0x144)
            local b = bank[nat]
            if not b then b = { first = {}, last = {}, mono = {}, seen = {}, n = 0, abbr = 0, single = 0 } bank[nat] = b end
            b.n = b.n + 1
            -- split on plain spaces only: on Windows %s also matches byte 0xA0, the second byte of
            -- "à" in UTF-8, and cut "Adrià" in half
            local given, family = nm:match("^(.-) +([^ ]+)$")
            if not given then
                b.single = b.single + 1
                if not b.seen["m" .. nm] then b.seen["m" .. nm] = true b.mono[#b.mono + 1] = nm end
            else
                if not b.seen["l" .. family] then b.seen["l" .. family] = true b.last[#b.last + 1] = family end
                if given:find("%.") then
                    b.abbr = b.abbr + 1
                else
                    -- the first word only ("Mohamed El Shenawy" gives "Mohamed", not "Mohamed El")
                    given = given:match("^(%S+)")
                    if not b.seen["f" .. given] then
                        b.seen["f" .. given] = true
                        b.first[#b.first + 1] = given
                    end
                end
            end
        end
    end
    return bank, taken
end

-- researched name banks (modules\fl27_regens_names.txt): [group] sections with nations, first, last,
-- single_names, abbreviate, single, order
local groups_by_nat = {}
local function load_groups()
    local f = io.open(sider_dir .. "modules\\fl27_regens_names.txt", "r")
    if not f then journal("regens: no fl27_regens_names.txt, names come from the database only") return end
    local g, n = nil, 0
    local function list(v) local t = {} for x in v:gmatch("[^,]+") do x = x:match("^%s*(.-)%s*$") if #x > 0 then t[#t + 1] = x end end return t end
    for line in f:lines() do
        local head = line:match("^%s*%[([%w_]+)%]")
        if head then
            g = { name = head, first = {}, last = {}, single_names = {}, abbreviate = 0, single = 0, order = "given_family" }
            n = n + 1
        elseif g then
            local k, v = line:match("^%s*([%w_]+)%s*=%s*(.-)%s*$")
            if k == "nations" then for _, x in ipairs(list(v)) do groups_by_nat[tonumber(x)] = g end
            elseif k == "first" or k == "last" or k == "single_names" then g[k] = list(v)
            elseif k == "abbreviate" or k == "single" then g[k] = tonumber(v) or 0
            elseif k == "order" then g.order = v end
        end
    end
    f:close()
    journal("regens: %d name groups loaded", n)
end

local used_names = {}
local function load_used()
    local f = io.open(sider_dir .. "modules\\fl27_regens_names_used.txt", "r")
    if not f then return end
    for line in f:lines() do used_names[line] = true end
    f:close()
end

-- a new name of the nationality's own style (share of "J. Smith" and one-word names as in the
-- database), never one a player has or had
local function initial_of(s) return (s:match("^[%z\1-\127\194-\244][\128-\191]*") or s:sub(1, 1)) .. "." end

local function db_name(bank, taken, nat, r)
    local b = bank[nat]
    if not b or #b.last < 5 or #b.first < 5 then return nil end
    for _ = 1, 60 do
        local u = r.unit()
        local nm
        if u < b.single / b.n and #b.mono >= 20 then
            nm = r.pick(b.mono)
        else
            local first, last = r.pick(b.first), r.pick(b.last)
            if r.unit() < b.abbr / b.n then
                -- first letter (a UTF-8 character can take several bytes)
                local initial = first:match("^[%z\1-\127\194-\244][\128-\191]*") or first:sub(1, 1)
                nm = initial .. ". " .. last
            else
                nm = first .. " " .. last
            end
        end
        if not taken[nm] and not used_names[nm] then return nm end
    end
    return nil
end

-- a new name: from the nationality's researched group (mixed with real names of that nationality at
-- db_share), else from the database alone; never a name a player has or had
local function new_name(bank, taken, nat, r)
    local g = groups_by_nat[nat]
    if not g or #g.first < 5 or #g.last < 5 then return db_name(bank, taken, nat, r) end
    local b = bank[nat]
    local dbf = b and #b.first >= 5 and b.first
    local dbl = b and #b.last >= 5 and b.last
    for _ = 1, 60 do
        local nm
        if g.single > 0 and #g.single_names > 0 and r.unit() < g.single then
            nm = r.pick(g.single_names)
        else
            local first = (dbf and r.unit() < CFG.db_share) and r.pick(dbf) or r.pick(g.first)
            local last = (dbl and r.unit() < CFG.db_share) and r.pick(dbl) or r.pick(g.last)
            if r.unit() < g.abbreviate then first = initial_of(first) end
            if g.order == "family_given" then nm = last .. " " .. first else nm = first .. " " .. last end
        end
        if not taken[nm] and not used_names[nm] then return nm end
    end
    return db_name(bank, taken, nat, r)
end

-- ---------------------------------------------------------------------------------------------
-- face library (modules\fl27_regens_faces.txt: group|donor id|name|nationality) and the per-career
-- list of regen faces (modules\fl27_regens_faces_<career club id>.txt: player id|donor id|season)

-- later additions live here (a Lua file may hold 200 top-level locals at most)
local X = {}

-- upper case for shirt names: ASCII, Latin-1 (C3 xx) and Latin Extended-A (C4/C5 xx) letters
function X.upper(s)
    s = s:gsub("[a-z]", string.upper)
    s = s:gsub("\195([\160-\190])", function(c) if c:byte() == 183 then return nil end return "\195" .. string.char(c:byte() - 32) end)
    s = s:gsub("([\196\197])([\128-\191])", function(a, b)
        local cp = (a:byte() - 192) * 64 + (b:byte() - 128)
        local low = ((cp >= 0x100 and cp <= 0x137) or (cp >= 0x14A and cp <= 0x177)) and cp % 2 == 1
            or ((cp >= 0x139 and cp <= 0x148) or (cp >= 0x179 and cp <= 0x17E)) and cp % 2 == 0
        if not low then return nil end
        cp = cp - 1
        return string.char(192 + floor(cp / 64), 128 + cp % 64)
    end)
    return s
end

-- the name on the shirt: the family name (first word for family-given cultures), one-word names as they are
function X.shirt_of(nm, order)
    local w = {}
    for x in nm:gmatch("[^ ]+") do w[#w + 1] = x end
    if #w == 0 then return "" end
    return X.upper(order == "family_given" and w[1] or w[#w])
end

-- body: height (record +0x00, cm) and weight (+0x01, kg) by position, from the database's own
-- players (mean and spread of height; weight follows height). Index = position (GK, CB, LB ... CF).
X.BODY_H = { {188.5, 5.2}, {186.2, 4.9}, {178.2, 5.2}, {178.2, 5.2}, {180.3, 5.9}, {178.6, 5.7}, {176.6, 5.5},
    {176.2, 5.6}, {176.4, 5.8}, {176.6, 5.4}, {176.4, 5.8}, {177.2, 5.8}, {183.0, 6.0} }
X.BODY_W = { 80.2, 78.3, 71.6, 71.7, 73.4, 71.7, 70.4, 70.1, 69.9, 70.0, 70.2, 71.5, 76.3 }
function X.body(pi, r)
    local b = X.BODY_H[pi] or X.BODY_H[6]
    local h = floor(clampn(b[1] + r.normal(b[2]), 162, 202) + 0.5)
    local w = floor(clampn((X.BODY_W[pi] or 71.7) + 0.75 * (h - b[1]) + r.normal(3.5), 55, 98) + 0.5)
    return h, w
end

-- abilities: read all 25 (ABIL order) from a record string, and write them back into the record's
-- first 0x1C bytes bit by bit (position, weak foot and other bits in those bytes stay as they are)
function X.abilities(r)
    local ab = {}
    for k = 1, 25 do ab[k] = bits(r, ABIL[k][1], ABIL[k][2], 7) end
    return ab
end
function X.pack(head, ab)
    local by = { head:byte(1, 0x1C) }
    for k = 1, 25 do
        local off, st = ABIL[k][1], ABIL[k][2]
        for bit = 0, 6 do
            local pos = st + bit
            local i = off + floor(pos / 8) + 1
            local m = 2 ^ (pos % 8)
            local want = floor(ab[k] / 2 ^ bit) % 2
            local has = floor(by[i] / m) % 2
            if want ~= has then by[i] = by[i] + (want - has) * m end
        end
    end
    local out = {}
    for i = 1, 0x1C do out[i] = string.char(by[i]) end
    return table.concat(out)
end
function X.ovr(ab, pi, wf)
    local s = 0
    for k = 1, 20 do s = s + (ab[k] - 25) * OVR_W[k][pi] end
    local gka = floor((ab[21] + ab[25]) / 2)
    local gkr = floor((ab[22] + ab[23] + ab[24]) / 3)
    if pi == 1 then s = s + (gka - 25) * 50 + (gkr - 25) * 48 end
    s = s + (wf - 1) * OVR_WF[pi]
    local base = floor((s + 50) / 100) + OVR_BONUS[pi]
    if pi == 1 then return math.max(40, base) end
    local tot = 0
    for k = 1, 20 do tot = tot + ab[k] end
    local avg = floor((floor((tot + gka + gkr) * 100 / 22) + 50) / 100)
    return math.max(40, floor((base * 60 + curve(avg) * 40 + 50) / 100))
end
-- move abilities to a target overall: the ones that count for the position first (heaviest first),
-- the rest for fine steps (same method as the transfer module's retarget)
function X.retarget(ab, pi, wf, target)
    local out = {}
    for k = 1, 25 do out[k] = ab[k] end
    local keys = {}
    for k = 1, 20 do if OVR_W[k][pi] > 0 then keys[#keys + 1] = k end end
    table.sort(keys, function(a, b) if OVR_W[a][pi] ~= OVR_W[b][pi] then return OVR_W[a][pi] > OVR_W[b][pi] end return a < b end)
    if pi == 1 then keys = { 21, 24, 22, 25, 23, 14, 15 } end
    local fine, heavy = {}, {}
    for _, k in ipairs(keys) do heavy[k] = true end
    for k = 1, 20 do if not heavy[k] then fine[#fine + 1] = k end end
    local cur = X.ovr(out, pi, wf)
    for _ = 1, 600 do
        if cur == target then break end
        local dir = (target > cur) and 1 or -1
        local moved = false
        for _, list in ipairs({ keys, fine }) do
            for _, k in ipairs(list) do
                local v = out[k] + dir
                if v >= 40 and v <= 99 then
                    out[k] = v
                    local now = X.ovr(out, pi, wf)
                    if (now - target) * dir > 0 then out[k] = v - dir
                    else cur, moved = now, true if cur == target then break end end
                end
            end
            if moved or cur == target then break end
        end
        if not moved then break end
    end
    return out, cur
end
-- market value (units of 100 EUR) from overall and age: fit of the database's own club players aged
-- 21 or younger (2,610 players, log10 residual sd 0.32), times 3 for a gem
-- regen value (units of 100 EUR), set mostly by potential (13 Nov): potential 70 about
-- 1M, 80 about 5M, 90 about 10M (log scale between, same slope above 90, gentler below 70), times a
-- factor for the current rating (54 = 1.0, 4% a point, 0.7 to 2.0)
function X.value(ovr, pot)
    local l
    if pot <= 70 then l = 6 + (pot - 70) * 0.03
    elseif pot <= 80 then l = 6 + (pot - 70) * 0.069897
    else l = 6.69897 + (pot - 80) * 0.030103 end
    local v = 10 ^ l * clampn(1 + 0.04 * (ovr - 54), 0.7, 2.0) / 100
    return floor(clampn(v, 100, 5000000) + 0.5)
end
function X.hex(ab) local t = {} for k = 1, 25 do t[k] = string.format("%02x", ab[k]) end return table.concat(t) end
-- playing style: 5 bits at +0x1D bits 3-7 (22 values; van Dijk and Djitte/Egan "Build Up" = 15).
-- COM playing styles: 7 bits from bit 284 (+0x23 bit 4 to +0x24 bit 2), in screen order Trickster,
-- Mazing Run, Speeding Bullet, Incisive Run, Long Ball Expert, Early Cross, Long Ranger. Mapped
-- 16 Nov from the five star screenshots. The game's regens keep the retired player's.
function X.styles_of(rec)
    local ps = floor(rec:byte(0x1D + 1) / 8)
    local w = rec:byte(0x23 + 1) + rec:byte(0x24 + 1) * 256
    local com = floor(w / 16) % 128
    return ps, com
end
function X.styles_bytes(cur, ps, com)
    -- cur = bytes +0x1D..+0x24 (8 bytes); returns them with the style bits replaced
    local b = { cur:byte(1, 8) }
    b[1] = b[1] % 8 + ps * 8
    local w = b[7] + b[8] * 256
    w = w - (floor(w / 16) % 128) * 16 + com * 16
    b[7], b[8] = w % 256, floor(w / 256)
    return string.char(unpack(b))
end
-- player skills: 41 bits from bit 291 of the record (+0x24 bit 3 to +0x29 bit 3), mapped 15 Nov
-- from Messi, Haaland, van Dijk, Courtois and De Bruyne. The game's regens keep the retired
-- player's skills (Djitte, ex-Egan, had 6), so new regens get theirs replaced.
function X.skills_of(rec)
    local out = {}
    for k = 0, 40 do
        local bit = 291 + k
        local byte = rec:byte(floor(bit / 8) + 1)
        if byte and floor(byte / 2 ^ (bit % 8)) % 2 == 1 then out[#out + 1] = k end
    end
    return out
end
-- bytes +0x24..+0x29 with the skill bits replaced by the given list, other bits kept
function X.skills_bytes(cur, list)
    local b = { cur:byte(1, 6) }
    local on = {}
    for _, k in ipairs(list) do on[k] = true end
    for k = 0, 40 do
        local bit = 3 + k
        local i, m = floor(bit / 8) + 1, 2 ^ (bit % 8)
        local set = floor(b[i] / m) % 2 == 1
        if on[k] and not set then b[i] = b[i] + m elseif set and not on[k] then b[i] = b[i] - m end
    end
    return string.char(unpack(b))
end
-- 0-2 skills for a new regen: first from the real young player his abilities come from, then
-- drawn by how common each skill is at his position. 49% none, 40% one, 10% two, 1% three (15 Nov).
function X.pick_skills(rr, src, freq, gem)
    rr.unit()                      -- the first draw of a fresh seed is not spread evenly
    local u = rr.unit()
    local want = (u < 0.49 and 0) or (u < 0.89 and 1) or (u < 0.99 and 2) or 3
    local got, have = {}, {}
    local own = X.skills_of(src)
    while #got < want and #own > 0 do
        local j = floor(rr.unit() * #own) + 1
        local k = table.remove(own, j)
        got[#got + 1] = k have[k] = true
    end
    for _ = 1, 20 do
        if #got >= want or not freq then break end
        local tot = 0
        for k, c in pairs(freq) do if not have[k] then tot = tot + c end end
        if tot <= 0 then break end
        local x = rr.unit() * tot
        for k, c in pairs(freq) do
            if not have[k] then
                x = x - c
                if x <= 0 then got[#got + 1] = k have[k] = true break end
            end
        end
    end
    table.sort(got)
    return got
end
function X.unhex(h)
    if not h or #h ~= 50 then return nil end
    local ab = {}
    for k = 1, 25 do ab[k] = tonumber(h:sub(2 * k - 1, 2 * k), 16) end
    return ab
end

-- per career: modules\fl27_regens_regennames_<club>.txt, lines id|season|old name|new name|shirt name|height|weight
function X.names_file(key) return string.format("%smodules\\fl27_regens_regennames_%s.txt", sider_dir, tostring(key)) end

local LIB, LIB_ALL = {}, {}
local PACK = {}               -- pack faces (real face files of obscure players), installed id -> true
local PACK_SKIN = {}          -- pack face id -> skin tone 1-6 for the body (appearance byte 37, bits 0-2)
local PACK_BY_GROUP = {}      -- name group -> list of pack face ids
local REALFACE = nil          -- player ids with a real face in the game (loaded when needed)
local VISIBLE = {}
local FA, FA_BY_GROUP, FA_PORTRAIT = nil, {}, {}   -- young free agents whose real face regens may wear
local function load_fa()
    if FA then return end
    FA = {}
    local f = io.open(sider_dir .. "modules\\fl27_regens_fafaces.txt", "r")
    if not f then return end
    for line in f:lines() do
        local id, g, pt = line:match("^(%d+)|[^|]*|%d+|([%w_]+)|(%d)")
        if id then
            id = tonumber(id)
            FA[id] = true
            FA_BY_GROUP[g] = FA_BY_GROUP[g] or {}
            table.insert(FA_BY_GROUP[g], id)
            if pt == "1" then FA_PORTRAIT[id] = true end
        end
    end
    f:close()
end
local function load_library()
    if #LIB_ALL > 0 then return end
    local f = io.open(sider_dir .. "modules\\fl27_regens_faces.txt", "r")
    if not f then return end
    for line in f:lines() do
        local g, id = line:match("^([%w_]+)|(%d+)|")
        if g then
            LIB[g] = LIB[g] or {}
            LIB[g][#LIB[g] + 1] = tonumber(id)
            LIB_ALL[#LIB_ALL + 1] = tonumber(id)
        end
    end
    f:close()
    -- pack faces go after the library, so the last capture batch shows them (not yet given to regens)
    f = io.open(sider_dir .. "modules\\fl27_regens_packfaces.txt", "r")
    if not f then return end
    for line in f:lines() do
        local id = line:match("^(%d+)|")
        if id then
            id = tonumber(id)
            PACK[id] = true
            LIB_ALL[#LIB_ALL + 1] = id
            PACK_SKIN[id] = tonumber(line:match("^%d+|%d+|[^|]*|(%d)") or "")
            local g = line:match("^%d+|%d+|[^|]*|%d|([%w_]+)")
            if g then PACK_BY_GROUP[g] = PACK_BY_GROUP[g] or {} table.insert(PACK_BY_GROUP[g], id) end
        end
    end
    f:close()
end

local function career_file(key) return string.format("%smodules\\fl27_regens_faces_%s.txt", sider_dir, tostring(key)) end

local function read_career_faces(key)
    local t = {}
    local f = io.open(career_file(key), "r")
    if not f then return t end
    for line in f:lines() do
        -- id|donor|season[|hair donor|beard donor]
        local a, b, se, h, bd = line:match("^(%d+)|(%d+)|(%d+)|?(%d*)|?(%d*)")
        if a then t[tonumber(a)] = { donor = tonumber(b), season = tonumber(se), hair = tonumber(h), beard = tonumber(bd) } end
    end
    f:close()
    return t
end

-- library faces with light facial hair only (stubble, goatee): the only beards a 16-18 regen gets
local LIGHT, LIGHT_ALL = nil, {}
local function load_light()
    if LIGHT then return end
    LIGHT = {}
    local f = io.open(sider_dir .. "modules\\fl27_regens_lightbeard.txt", "r")
    if not f then return end
    for line in f:lines() do
        local g, id = line:match("^([%w_]+)|(%d+)")
        if g then
            LIGHT[g] = LIGHT[g] or {}
            table.insert(LIGHT[g], tonumber(id))
            LIGHT_ALL[#LIGHT_ALL + 1] = tonumber(id)
        end
    end
    f:close()
end

local function load_realfaces()
    if REALFACE then return end
    REALFACE = {}
    local f = io.open(sider_dir .. "modules\\fl27_regens_realfaces.txt", "r")
    if not f then return end
    for line in f:lines() do local id = tonumber(line) if id then REALFACE[id] = true end end
    f:close()
end

-- appearance bytes (60-byte record), mapped 2026-11-12 with in-game screenshots
local HAIR_BYTES = { 52, 53, 56, 57 }     -- hair style (52-53) and hair colour (56-57)
local BEARD_BYTES = { 38, 39, 54, 55 }    -- facial hair needs both pairs
local CLEAN_FACE = 92208                   -- library face with no facial hair (mapping base)

-- ---------------------------------------------------------------------------------------------
-- the report

local function club_xi(players)
    local by = {}
    for _, p in ipairs(players) do
        if p.club ~= NO_CLUB then
            local t = by[p.club]
            if not t then t = {} by[p.club] = t end
            t[#t + 1] = p.ovr
        end
    end
    local xi = {}
    for club, t in pairs(by) do
        table.sort(t, function(a, b) return a > b end)
        local n, s = math.min(11, #t), 0
        for k = 1, n do s = s + t[k] end
        xi[club] = n > 0 and s / n or 60
    end
    return xi
end

local function run_report(cx, y, snap, opts)
    opts = opts or {}
    local live, np = read_players(cx)
    if not live then journal("regens: live table unreadable, try again later") return false end
    if np ~= snap.np then journal("regens: player count %d differs from the June copy (%d), skipped", np, snap.np) return true end
    local teams = read_teams(cx) or {}

    -- the June table: overalls, clubs, a sanity check that this copy belongs to this career
    -- v1.30: ages first (cheap); the overalls of the copy only once there are regens. With 134,484
    -- players and the JIT off, overalls for every player cost 20-40 s on each January retry day
    local before, same, older = {}, 0, 0
    local regens = {}
    local st, lv = snap.tab, live
    for i = 0, np - 1 do
        local o = i * S
        local id = u32s(st, o + 0x30)
        if id ~= 0 and id == u32s(lv, o + 0x30) then
            local aa, ab = u8(st, o + 0x1C) % 64, u8(lv, o + 0x1C) % 64
            if ab < aa and not (opts.skip and opts.skip[id]) then
                regens[#regens + 1] = { slot = i, a = st:sub(o + 1, o + S), b = lv:sub(o + 1, o + S), id = id }
            elseif ab == aa then same = same + 1
            else older = older + 1 end
        end
    end
    if #regens > 0 then
        for i = 0, np - 1 do
            local a = st:sub(i * S + 1, (i + 1) * S)
            if u32s(a, 0x30) ~= 0 and u32s(a, 0x30) == u32s(lv, i * S + 0x30) then
                local ova = overall_of(a)
                if ova then before[#before + 1] = { ovr = ova, club = u32s(a, 0x12C), age = age_of(a) } end
            end
        end
    end
    -- in a different career most ages would not match the copy
    if same + older < 0.9 * (np - #regens) then
        journal("regens: the June copy does not match this career (%d of %d ages fit), skipped", same + older, np)
        return true
    end
    -- the game makes its regens some time on or after 1 July (13 Nov: a 2028 report on the first
    -- July day found none, and 190 regens without contracts appeared minutes later); try again
    -- the next ML day instead of writing an empty report
    if #regens == 0 then
        if opts.final then journal("regens: %s: no regens found", opts.what or "report") return true end
        journal("regens: no regens yet on %d-%02d, trying again on the next ML day", (opts.month == 1) and (y + 1) or y, opts.month or 7)
        return false
    end

    local xi = club_xi(before)
    -- potential from real data: the ratings of players aged 25-29 now, by their club's level. A new
    -- regen's potential is one of those, from his club's level (35%) or from everyone (65%), so the
    -- regens as a whole peak like the real players they replace (15 Nov: base it on real data)
    local PEAK, PEAK_ALL = {}, {}
    local function tier(x) return (x < 71 and 1) or (x < 74 and 2) or (x < 77 and 3) or (x < 81 and 4) or 5 end
    for _, p in ipairs(before) do
        if p.age >= 25 and p.age <= 29 then
            PEAK_ALL[#PEAK_ALL + 1] = p.ovr
            local x = xi[p.club]
            if p.club ~= NO_CLUB and x then
                local t = tier(x)
                PEAK[t] = PEAK[t] or {}
                table.insert(PEAK[t], p.ovr)
            end
        end
    end
    -- ability profiles for new regens: real players aged 17-21 of each position in the copy
    local is_regen, TPL, SKF = {}, {}, {}
    for _, g in ipairs(regens) do is_regen[g.slot] = true end
    for i = 0, np - 1 do
        if not is_regen[i] then
            local a = snap.tab:sub(i * S + 1, (i + 1) * S)
            local ag = age_of(a)
            local ov, p = overall_of(a)
            if ov and ag >= 17 and ag <= 21 then TPL[p] = TPL[p] or {} table.insert(TPL[p], i) end
            -- how often each skill appears per position (players aged 17+), for regen skills
            if ov and ag >= 17 then
                SKF[p] = SKF[p] or {}
                for _, k in ipairs(X.skills_of(a)) do SKF[p][k] = (SKF[p][k] or 0) + 1 end
            end
        end
    end
    local bank, taken = build_names(live, np)
    load_used()
    load_groups()
    load_library()
    load_realfaces()
    load_light()
    load_fa()
    VISIBLE = {}
    for x in tostring(CFG.visible_leagues):gmatch("%d+") do VISIBLE[tonumber(x)] = true end
    local ht = teams[floor(snap.human / 16384)]
    local human_league = ht and ht.league or -1
    local faces_out = {}
    -- pack faces already given in this career
    local pack_used = {}
    for _, e in pairs(read_career_faces(X.cur_key)) do
        if PACK[e.donor] or FA[e.donor] then pack_used[e.donor] = true end
    end

    -- nationalities per league, for the foreign share
    local league_nats = {}
    for i = 0, np - 1 do
        local r = live:sub(i * S + 1, (i + 1) * S)
        local t = teams[u32s(r, 0x12C)]
        if t then
            local l = t.league ~= 0xFFFF and t.league or (100000 + t.country)
            local L = league_nats[l]
            if not L then L = {} league_nats[l] = L end
            L[#L + 1] = u8(r, 0x144)
        end
    end

    local career = X.cur_key
    local club_key = career
    local have = read_career_faces(career)
    local named, names_out = {}, {}
    local nf0 = io.open(X.names_file(career), "r")
    if nf0 then for line in nf0:lines() do local i, o = line:match("^(%d+)|%d+|([^|]*)|") if i then named[i .. "|" .. o] = true end end nf0:close() end
    local path = string.format("%smodules\\fl27_regens_report_%d%s_%s.txt", sider_dir, y, opts.tag or "", club_key)
    local f = io.open(path, "w")
    if not f then journal("regens: cannot write the report") return false end
    f:write("# fl27_regens v1 report (nothing was changed in the game)\n")
    f:write("# action|id|old name|old age|old ovr|club|club best11|old nat|new name|new nat|pos|target ovr|potential|gem|face donor\n")
    local n_new, n_keep, n_gem, n_noname, n_free = 0, 0, 0, 0, 0
    -- v1.20 (17 Nov): an older (youth-gap) gem can start at 77-80; at most 1-3 of those a season
    local n_high, high_limit = 0, CFG.gem_high_min + floor(rng(1, y, 41).unit() * (CFG.gem_high_max - CFG.gem_high_min + 1))
    -- v1.21: the limit is a season's; a later report of the same season counts the earlier one's
    for _, tg in ipairs({ "", "w", "c" }) do
        if tg ~= (opts.tag or "") then
            local pf = io.open(string.format("%smodules\\fl27_regens_report_%d%s_%s.txt", sider_dir, y, tg, X.cur_key), "r")
            if pf then
                for l in pf:lines() do
                    local t = {}
                    for x in (l .. "|"):gmatch("([^|]*)|") do t[#t + 1] = x end
                    if t[1] == "new" and t[14] == "gem" and (tonumber(t[12]) or 0) > CFG.gem_high then n_high = n_high + 1 end
                end
                pf:close()
            end
        end
    end
    local ratings = {}
    for _, g in ipairs(regens) do
        local a, b, id = g.a, g.b, g.id
        local old_ovr, pi = overall_of(a)
        local club = u32s(b, 0x12C)
        local t = teams[club]
        local cxi = xi[club] or 60
        local old_age, old_nat = age_of(a), u8(a, 0x144)
        local r = rng(id, y, 1)
        local cname = t and t.name or "(no club)"
        if CFG.keep_early and t and old_age <= CFG.keep_max_age and old_ovr and old_ovr >= cxi - CFG.keep_gap then
            n_keep = n_keep + 1
            f:write(string.format("restore|%d|%s|%d|%d|%s|%.1f|%d||||||\n", id, name_of(a), old_age, old_ovr, cname, cxi, old_nat))
            -- restore: the real player back as he was in the copy (age, abilities, body, value)
            if not named[id .. "|" .. name_of(a)] then
                names_out[#names_out + 1] = string.format("%d|%d|%s|%s||%d|%d|%d|r|%d|%s|%d|%d|0", id, y, name_of(a), name_of(a),
                    u8(a, 0), u8(a, 1), old_nat, old_ovr, X.hex(X.abilities(a)), u32s(a, 0x174), old_age)
            end
        else
            -- nationality: the club's country most of the time, otherwise someone from its league;
            -- club-less regens keep theirs
            local nat = old_nat
            if t then
                if r.unit() < CFG.home_share then nat = t.country
                else
                    local L = league_nats[t.league ~= 0xFFFF and t.league or (100000 + t.country)]
                    if L and #L > 0 then nat = r.pick(L) end
                end
            else
                n_free = n_free + 1
            end
            local line
            local nm = new_name(bank, taken, nat, r)
            if not nm then nm = new_name(bank, taken, old_nat, r) if nm then nat = old_nat end end
            -- neither nationality has names (2 club-less regens a season): a nationality that has them
            if not nm then
                local keys = {}
                for k in pairs(groups_by_nat) do keys[#keys + 1] = k end
                table.sort(keys)
                for _ = 1, 10 do
                    if #keys == 0 then break end
                    local k2 = keys[floor(r.unit() * #keys) + 1]
                    nm = new_name(bank, taken, k2, r)
                    if nm then nat = k2 break end
                end
            end
            if nm then taken[nm] = true else n_noname = n_noname + 1 nm = "" end
            if #nm > 0 and not named[id .. "|" .. name_of(a)] then
                local gg = groups_by_nat[nat]
                local bh, bw = X.body(pi or 6, rng(id, y, 7))
                -- the apply step tells "already done" by height and weight, so they must differ from now
                if bh == u8(b, 0) and bw == u8(b, 1) then bw = bw + 1 end
                line = { id, y, name_of(a), nm, X.shirt_of(nm, gg and gg.order), bh, bw, nat }
            end
            -- face: a library donor of his new nationality's name group
            local g = groups_by_nat[nat]
            local lib = g and LIB[g.name]
            local donor = lib and lib[floor(r.unit() * #lib) + 1] or nil
            local hair, beard = 0, 0
            -- a pack face (real 3D face of an obscure player) only where the game draws a real face
            local vis = t and (VISIBLE[t.league] or t.league == human_league)
            local want_real = r.unit() < (vis and CFG.visible_real or CFG.other_real)
            local packs = g and PACK_BY_GROUP[g.name]
            if packs and want_real and r.unit() < CFG.pack_share then
                local free = {}
                for _, pid in ipairs(packs) do if not pack_used[pid] then free[#free + 1] = pid end end
                if #free > 0 then donor = free[floor(r.unit() * #free) + 1] pack_used[donor] = true end
            end
            if not PACK[donor or 0] and want_real then
                local fas, free = FA_BY_GROUP[g and g.name or ""], {}
                for _, fid in ipairs(fas or {}) do if not pack_used[fid] then free[#free + 1] = fid end end
                if #free > 0 then donor = free[floor(r.unit() * #free) + 1] pack_used[donor] = true end
            end
            if donor and lib and not PACK[donor] and not FA[donor] then
                if r.unit() < CFG.hair_mix then hair = lib[floor(r.unit() * #lib) + 1] end
                if r.unit() < CFG.beard_mix then
                    local lt = LIGHT[g.name] or LIGHT_ALL
                    if #lt > 0 then beard = lt[floor(r.unit() * #lt) + 1] end
                end
            end
            if donor and not have[id] then faces_out[#faces_out + 1] = string.format("%d|%d|%d|%d|%d", id, donor, y, hair, beard) end
            -- rating and potential, shaped by the club (club-less: as a club rated 60)
            local base_xi = t and cxi or 60
            -- gems: more while the database's missing youth generation is being replaced (transfer chat
            -- simulation, 15 Nov): seasons 1-8 of a career gem_chance_early, then gem_chance_late
            local sidx = y - CFG.first_season + 1
            local gem = r.unit() < ((sidx <= CFG.youth_gap_seasons) and CFG.gem_chance_early or CFG.gem_chance_late) * (CFG.winter and CFG.gem_season_share or 1)
            local ovr = CFG.youth_base + CFG.youth_club_factor * (base_xi - 60) + r.normal(CFG.youth_spread)
            local pot
            do
                local list = (r.unit() < CFG.potential_own_tier) and t and PEAK[tier(cxi)] or PEAK_ALL
                if not list or #list == 0 then list = PEAK_ALL end
                if #list > 0 then pot = list[floor(r.unit() * #list) + 1] + r.unit() * 2 - 1
                else pot = ovr + CFG.potential_gap + CFG.potential_club_factor * (base_xi - 70) + r.normal(CFG.potential_spread) end
            end
            if gem then
                n_gem = n_gem + 1
                ovr = ovr + CFG.gem_rating_bonus
                -- skewed low: most gems 84-88, 90-91 less often
                pot = CFG.gem_potential_min + (CFG.gem_potential_max - 1 - CFG.gem_potential_min) * r.unit() ^ 1.6
            end
            -- gems: most stay at 69 or under; the top end is a lottery per gem (about 30 gems a season,
            -- 15 Nov): 74-75 one in 5 seasons, 73 one in 4, 72 one in 3, 70-71 the rest of
            -- about 2 a season at 70+. A top gem's potential rises with his rating.
            if gem then
                local u = r.unit()
                -- odds per gem x3 since gems went from 3% to 1%, so the counts per season stay as agreed
                if u < 0.0200 then ovr = 74 + floor(r.unit() * 2)
                elseif u < 0.0450 then ovr = 73
                elseif u < 0.0783 then ovr = 72
                elseif u < 0.2000 then ovr = 70 + floor(r.unit() * 2)
                else
                    if ovr > 66 then ovr = 66 + (ovr - 66) * CFG.gem_squeeze end
                    ovr = math.min(ovr, 69)
                end
                -- a top gem: potential 8-15 above his rating, the low end more likely
                if ovr >= 70 then pot = ovr + 8 + 7 * r.unit() ^ 1.3 end
                -- 92+ is hard: a 6% chance of 2-7 more, and every point above 91 counts 0.6
                if r.unit() < 0.06 then pot = pot + 2 + r.unit() * 5 end
                if pot > 91 then pot = 91 + (pot - 91) * 0.6 end
            end
            ovr = floor(clampn(ovr, CFG.youth_min, gem and CFG.gem_max or CFG.youth_max) + 0.5)
            -- normal regens: +0.5 potential on average (half get +1), as the new growth model does not
            -- always take a player all the way to his potential
            local rp = rng(id, y, 31)
            rp.unit()
            if not gem and rp.unit() < CFG.potential_bonus_share then pot = pot + 1 end
            -- age 15, 16 or 17 (a quarter, a half, a quarter); in a career's first seasons half of the
            -- new regens are 18-21 instead (the database has almost no players of those ages), rated
            -- +1.8 a year above 16 (never above potential - 2) with +1 potential
            local ra = rng(id, y, 29)
            ra.unit()
            local ua = ra.unit()
            local age_new = (ua < 0.25) and 15 or ((ua < 0.75) and 16 or 17)
            local gap = false
            local ug = ra.unit()
            if opts.keep_age then
                -- a regen missed in an earlier window keeps the age the game has given him since
                age_new = math.max(15, math.min(21, age_of(b)))
                if age_new >= 18 then
                    gap = true
                    pot = pot + 1
                    ovr = math.min(ovr + CFG.youth_gap_per_year * (age_new - 16), pot - 2)
                end
            elseif sidx <= CFG.youth_gap_seasons and ug < CFG.youth_gap_share then
                gap = true
                age_new = 18 + floor(ra.unit() * 4)
                pot = pot + 1
                ovr = math.min(ovr + CFG.youth_gap_per_year * (age_new - 16), pot - 2)
            end
            ovr = floor(clampn(ovr, CFG.youth_min, 80) + 0.5)
            pot = floor(clampn(pot, ovr + (gap and 2 or 5), gem and 99 or CFG.potential_max + 1) + 0.5)
            if gap then ovr = math.min(ovr, pot - 2) end
            if gem and ovr > CFG.gem_high then
                if n_high < high_limit then n_high = n_high + 1 else ovr = CFG.gem_high end
            end
            ratings[#ratings + 1] = ovr
            -- abilities: a real young player of the same position as the profile, moved to the target
            if line then
                local rr = rng(id, y, 13)
                local list = TPL[pi or 6] or {}
                local src = (#list > 0) and snap.tab:sub(list[floor(rr.unit() * #list) + 1] * S + 1) or b
                local wf = bits(b, 0x22, 4, 2) + 1
                local ab, got = X.retarget(X.abilities(src), pi or 6, wf, ovr)
                pot = math.max(pot, got + 2)   -- the rating reached can be a point off the target
                local sk = X.pick_skills(rng(id, y, 19), src, SKF[pi or 6], gem)
                -- playing style and COM playing styles: those of the same real young player
                local ps, com = X.styles_of(src)
                local l = line
                names_out[#names_out + 1] = string.format("%d|%d|%s|%s|%s|%d|%d|%d|n|%d|%s|%d|%d|%d|%s|%d|%d", l[1], l[2], l[3], l[4], l[5], l[6], l[7], l[8],
                    got, X.hex(ab), X.value(got, pot), age_new, pot, table.concat(sk, ","), ps, com)
            end
            n_new = n_new + 1
            f:write(string.format("new|%d|%s|%d|%d|%s|%.1f|%d|%s|%d|%s|%d|%d|%s|%s\n", id, name_of(a), old_age, old_ovr or 0,
                cname, cxi, old_nat, nm, nat, POS[pi or 1] or "?", ovr, pot, gem and "gem" or "", donor or ""))
        end
    end
    f:close()
    -- the career's face list (its club now, after the rollover): applied from the next launch
    local cf = io.open(career_file(career), "a")
    if cf then for _, l in ipairs(faces_out) do cf:write(l, "\n") end cf:close() end
    journal("regens: %d regen faces added to %s (shown from the next launch)", #faces_out, career_file(career))
    local nf = io.open(X.names_file(career), "a")
    if nf then for _, l in ipairs(names_out) do nf:write(l, "\n") end nf:close() end
    journal("regens: %d regen names added to %s", #names_out, X.names_file(career))
    X.names_club = nil   -- reload the list
    X.api_report = nil   -- v1.32: the interface reads the new report
    table.sort(ratings)
    local med = #ratings > 0 and ratings[floor(#ratings / 2) + 1] or 0
    journal("regens: %d-%02d report: %d regens (%d new players, %d club-less, %d gems, %d without a name; %d would be restored), median target rating %d -> %s",
        (opts.month == 1) and (y + 1) or y, opts.month or 7, #regens, n_new, n_free, n_gem, n_noname, n_keep, med, path)
    return true
end


-- ---------------------------------------------------------------------------------------------

local frames, last_day, done_key, last_career = 0, nil, nil, nil
-- ---------------------------------------------------------------------------------------------
-- v1.23 research commands (modules\fl27_regens_cmd.txt, one per line, read every 2 s, file emptied
-- after). The hidden potential table (claude/fl27-hidden-potential-table.md): one u32 per player at
-- cx + [base+0x1534D1C] + idx*4, idx = u16 at record +0x2C, only idx < [base+0x1534D29].
--   potdump              every player to modules\fl27_regens_potdump.txt (read only)
--   potread|<id>         one player to the log
--   potset|<id>|<pot>    write potential bits 17-23 of one player (test only)
--   potset|<id>|<pot>|<rateA>   same, and rate A (bits 0-8, growth rate x100)

function X.side(cx)
    local off, cap = u32(base + 0x1534D1C), u32(base + 0x1534D29)
    if not off or not cap or off < 0x100000 or off > 0x10000000 or cap < 1000 or cap > 70000 then return nil end
    return cx + off, cap
end

function X.side_row(cx, side, cap, i)
    local rec = cx + i * S
    local r = rd(rec, S)
    if not r then return nil end
    local idx = u16s(r, 0x2C)
    local o = { id = u32s(r, 0x30), idx = idx, name = name_of(r), age = age_of(r), ovr = overall_of(r) }
    if idx < cap then
        local d = u32(side + idx * 4)
        if d then
            o.d = d
            o.pot = bit.band(bit.rshift(d, 17), 0x7F)
            o.a = bit.band(d, 0x1FF)
            o.b = bit.band(bit.rshift(d, 9), 0xFF)
            o.t = bit.band(bit.rshift(d, 24), 0xF)
        end
    end
    return o
end

function X.find_player(cx, np, id)
    for i = 0, np - 1 do
        local s = rd(cx + i * S + 0x30, 4)
        if s and u32s(s, 0) == id then return i end
    end
    return nil
end

function X.side_line(o)
    if not o.d then return string.format("%d|%d|%s|%d|%s|no entry", o.id, o.idx, o.name, o.age, tostring(o.ovr)) end
    return string.format("%d|%d|%s|%d|%s|%d|%d|%d|%d|%08x", o.id, o.idx, o.name, o.age, tostring(o.ovr), o.pot, o.a, o.b, o.t, o.d)
end

function X.commands(cx)
    local f = io.open(sider_dir .. "modules\\fl27_regens_cmd.txt", "r")
    if not f then return end
    local txt = f:read("*a") f:close()
    if not txt:match("%S") then return end
    f = io.open(sider_dir .. "modules\\fl27_regens_cmd.txt", "w") if f then f:close() end
    local side, cap = X.side(cx)
    if not side then journal("regens: cmd: potential table offsets not readable, nothing done") return end
    local np = u32(cx + OFF_PLAYER_COUNT) or 0
    for line in txt:gmatch("[^\r\n]+") do
        local cmd = line:match("^%s*(.-)%s*$")
        if cmd == "potdump" then
            local out = io.open(sider_dir .. "modules\\fl27_regens_potdump.txt", "w")
            if out then
                out:write("id|idx|name|age|overall|potential|rateA|rateB|type|raw\n")
                local n, none, hist = 0, 0, {}
                for i = 0, np - 1 do
                    local o = X.side_row(cx, side, cap, i)
                    if o and o.id > 0 then
                        out:write(X.side_line(o), "\n")
                        n = n + 1
                        if o.pot then hist[o.pot] = (hist[o.pot] or 0) + 1 else none = none + 1 end
                    end
                end
                out:close()
                local h = {}
                for p = 0, 127 do if hist[p] then h[#h + 1] = p .. ":" .. hist[p] end end
                journal("regens: cmd: potdump: %d players (%d without an own entry, cap %d), potentials %s", n, none, cap, table.concat(h, " "))
            end
        else
            local id, pot, ra = cmd:match("^potset|(%d+)|(%d+)|?(%d*)$")
            local rid = cmd:match("^potread|(%d+)$")
            local want = tonumber(id or rid)
            if want then
                local i = X.find_player(cx, np, want)
                local o = i and X.side_row(cx, side, cap, i)
                if not o then journal("regens: cmd: %s: player %d not found", cmd, want)
                elseif not o.d then journal("regens: cmd: %s: %s", cmd, X.side_line(o))
                elseif rid then journal("regens: cmd: potread %s", X.side_line(o))
                else
                    local d = bit.bor(bit.band(o.d, 0xFF01FFFF), bit.lshift(bit.band(tonumber(pot), 0x7F), 17))
                    if ra ~= "" then d = bit.bor(bit.band(d, 0xFFFFFE00), bit.band(tonumber(ra), 0x1FF)) end
                    local p = ffi.cast("uint32_t *", side + o.idx * 4)
                    p[0] = d
                    local after = X.side_row(cx, side, cap, i)
                    journal("regens: cmd: potset before %s", X.side_line(o))
                    journal("regens: cmd: potset after  %s", X.side_line(after))
                end
            elseif cmd:match("^find|") then
                -- find|<u32 hex>|<from hex>|<to hex>: block offsets holding that u32 (research, read only)
                local v, a1, a2 = cmd:match("^find|(%x+)|(%x+)|(%x+)$")
                v, a1, a2 = tonumber(v or "", 16), tonumber(a1 or "", 16), tonumber(a2 or "", 16)
                if v and a1 and a2 and a2 > a1 and a2 - a1 <= 0x10000000 then
                    local pat, hits, off, CH = memory.pack("u32", v), 0, a1, 0x100000
                    while off < a2 and hits < 40 do
                        local sz = math.min(CH, a2 - off)
                        local sdata = rd(cx + off, sz + 3)
                        if not sdata then journal("regens: cmd: find: %X not readable", off) break end
                        local pos = 1
                        while hits < 40 do
                            local i = sdata:find(pat, pos, true)
                            if not i or i > sz then break end
                            journal("regens: cmd: find %X at +0x%X", v, off + i - 1)
                            hits, pos = hits + 1, i + 1
                        end
                        off = off + CH
                    end
                    journal("regens: cmd: find %X done, %d hits", v, hits)
                end
            elseif cmd:match("^peek|") then
                -- peek|<off hex>|<count>: u32 values from that block offset (research, read only)
                local o, n = cmd:match("^peek|(%x+)|(%d+)$")
                o, n = tonumber(o or "", 16), math.min(tonumber(n or "0") or 0, 64)
                local t = {}
                for k = 0, n - 1 do t[#t + 1] = string.format("%X", u32(cx + o + k * 4) or 0) end
                journal("regens: cmd: peek +0x%X: %s", o or 0, table.concat(t, " "))
            elseif cmd ~= "" then
                journal("regens: cmd: unknown %q (potdump, potread|<id>, potset|<id>|<pot>[|<rateA>], find, peek)", cmd)
            end
        end
    end
end


-- Reference copy of the player table on 30 Jun 2027 (modules\fl27_regens_ref.bin, same format as
-- the June copy). A save that passed 1 July without this module seeing June (a career already under
-- way) is checked against it instead: a player younger now than in the reference is a regen.
function X.read_reference()
    local f = io.open(sider_dir .. "modules\\fl27_regens_ref.bin", "rb")
    if not f then return nil end
    local s = f:read("*a")
    f:close()
    if #s < 16 or s:sub(1, 4) ~= "FLRG" then return nil end
    return { year = u16s(s, 4), month = u8(s, 6), day = u8(s, 7), np = u32s(s, 8), human = u32s(s, 12), tab = s:sub(17), ref = true }
end

-- regen names: the game keeps the retired player's name on a regen. The career's list is written
-- into the loaded save's player records (name, shirt names) whenever the record still shows the old
-- name and the player is at regen age there, so another save where he never retired is left alone.
-- Saves may or may not keep the names; they are simply written again after a load.
local NAME_LEN = 61                      -- +0x38 name, +0x75 and +0xB2 shirt names, 61 bytes each
function X.load_names(club)
    X.names, X.names_club = {}, club
    local f = io.open(X.names_file(club), "r")
    if not f then return end
    for line in f:lines() do
        -- id|season|old|new|shirt|height|weight[|nat|kind|ovr|abilities|value|age|potential]
        local t = {}
        for x in (line .. "|"):gmatch("([^|]*)|") do t[#t + 1] = x end
        if #t >= 4 and tonumber(t[1]) and #t[4] > 0 then
            X.names[#X.names + 1] = { id = tonumber(t[1]), season = tonumber(t[2]), old = t[3], new = t[4], shirt = t[5] or "",
                h = tonumber(t[6] or ""), w = tonumber(t[7] or ""), nat = tonumber(t[8] or ""), kind = t[9] or "n",
                ovr = tonumber(t[10] or ""), ab = X.unhex(t[11]), value = tonumber(t[12] or ""), age = tonumber(t[13] or ""),
                pot = tonumber(t[14] or ""), skills = t[15], ps = tonumber(t[16] or ""), com = tonumber(t[17] or "") }
        end
    end
    f:close()
end

function X.pad(s) s = s:sub(1, NAME_LEN - 1) return s .. string.rep("\0", NAME_LEN - #s) end
function X.put(addr, bytes) ffi.copy(ffi.cast("uint8_t *", addr), bytes, #bytes) end

function X.apply_names(cx, club, y, mo)
    if X.names_club ~= club then X.load_names(club) end
    if #X.names == 0 then return end
    if X.slot_cx ~= cx then
        local raw, np = read_players(cx)
        if not raw then return end
        X.slot_of, X.slot_cx = {}, cx
        -- 48 player ids appear twice (a second copy at a special team further down the table, which
        -- never ages): the first slot is the real one, so a later copy must not replace it
        for i = 0, np - 1 do
            local pid = u32s(raw, i * S + 0x30)
            if not X.slot_of[pid] then X.slot_of[pid] = i end
        end
    end
    local n, nr, nup = 0, 0, 0
    X.upgrade = (("," .. CFG.upgrade_keys .. ","):find("," .. tostring(club) .. ",", 1, true)) ~= nil
    for _, e in ipairs(X.names) do
        local slot = X.slot_of[e.id]
        if slot and (e.kind ~= "r" or CFG.restore) then
            local a = cx + slot * S
            local cur = rd(a + 0x38, NAME_LEN)
            cur = cur and cur:match("^[^%z]*")
            -- v1.31: another regen module (Mod Studio's fl26regen, if its names are switched back on)
            -- may have renamed him already; a new regen is still ours when the id and age fit
            -- only in the season the line was made, so an older line never takes over a later regen
            if (cur == e.old or (e.kind == "n" and cur ~= e.new and y - e.season - ((mo < 7) and 1 or 0) == 0))
                and u32(a + 0x30) == e.id then
                local since = y - e.season - ((mo < 7) and 1 or 0)
                local head = rd(a, 0x1D)
                local age = head and head:byte(0x1D) % 64 or 99
                if since >= 0 and (e.kind ~= "r" or since == 0) and age <= math.max(19, (e.kind == "n" and e.age or 0) + 1) + since then
                    -- name and shirt names (a restored player keeps his own); saves do not keep names,
                    -- so these are written again after every load
                    if e.new ~= e.old then
                        X.put(a + 0x38, X.pad(e.new))
                        if #e.shirt > 0 then X.put(a + 0x75, X.pad(e.shirt)) X.put(a + 0xB2, X.pad(e.shirt)) end
                    end
                    -- the rest only the first time: saves keep abilities, age, body, nationality, value and
                    -- salary (checked 13 Nov), and the regen grows from there. Already done = his height
                    -- and weight are the ones in the list.
                    -- height, weight and nationality all as listed (one or two game regens a season match
                    -- the list's height and weight by chance)
                    local done = e.kind == "n" and e.h and head:byte(1) == e.h and head:byte(2) == e.w
                        and (not (CFG.nationality and e.nat and e.nat > 0) or (rd(a + 0x144, 1) or ''):byte() == e.nat)
                    -- one-off upgrade (see upgrade_keys): still the value written then = not upgraded yet
                    if done and X.upgrade and e.value and e.pot and e.ovr and u32(a + 0x174) == e.value then
                        local nv = X.value(e.ovr, math.max(e.pot, e.ovr + 5))
                        if nv ~= e.value then
                            X.put(a + 0x174, memory.pack("u32", nv))
                            local sal = u32(a + 0x15C)
                            if sal and sal > 0 then X.put(a + 0x15C, memory.pack("u32", math.min(sal * CFG.salary_factor, CFG.salary_max))) end
                            nup = nup + 1
                        end
                    end
                    if not done then
                        local nh = head
                        if (CFG.ratings or e.kind == "r") and e.ab then nh = X.pack(head, e.ab) end
                        if CFG.body and e.h and e.w and e.h >= 150 and e.h <= 210 and e.w >= 45 and e.w <= 110 then
                            nh = string.char(e.h, e.w) .. nh:sub(3)
                        end
                        if nh ~= head:sub(1, 0x1C) then X.put(a, nh:sub(1, 0x1C)) end
                        -- age: 15-17 for a new regen, his own back for a restored player (bits 0-5 of +0x1C)
                        local age_now = age
                        if e.age and e.age >= 15 and e.age <= 45 and (e.kind == "r" or CFG.ratings) then
                            local b1c = head:byte(0x1D)
                            age_now = e.age + math.max(since, 0)
                            X.put(a + 0x1C, string.char(b1c - b1c % 64 + age_now))
                        end
                        if e.kind == "n" and CFG.nationality and e.nat and e.nat > 0 and e.nat < 256 then X.put(a + 0x144, string.char(e.nat)) end
                        -- playing style and COM styles (lists from v1.18 on)
                        if e.kind == "n" and CFG.styles and e.ps and e.com and e.ps < 32 and e.com < 128 then
                            local cur = rd(a + 0x1D, 8)
                            if cur then
                                local nb = X.styles_bytes(cur, e.ps, e.com)
                                if nb ~= cur then X.put(a + 0x1D, nb) end
                            end
                        end
                        -- skills: the old player's replaced by the regen's 0-2 (lists from v1.14 on)
                        if e.kind == "n" and CFG.skills and e.skills then
                            local cur = rd(a + 0x24, 6)
                            if cur then
                                local list = {}
                                for k in e.skills:gmatch("%d+") do list[#list + 1] = tonumber(k) end
                                local nb = X.skills_bytes(cur, list)
                                if nb ~= cur then X.put(a + 0x24, nb) end
                            end
                        end
                        -- market value with the "valued at" marker (age, overall), so the screen shows it as written
                        if (CFG.ratings or e.kind == "r") and e.value and e.value > 0 and e.ovr then
                            -- a pre-v1.10 list holds old-style values: use the new one for new regens there
                            local v = e.value
                            if X.upgrade and e.kind == "n" and e.pot then v = X.value(e.ovr, math.max(e.pot, e.ovr + 5)) end
                            X.put(a + 0x174, memory.pack("u32", v))
                            X.put(a + 0x178, string.char(age_now % 64, e.ovr % 128))
                        end
                        -- salary: the game's times salary_factor, capped
                        if e.kind == "n" then
                            local sal = u32(a + 0x15C)
                            if sal and sal > 0 then X.put(a + 0x15C, memory.pack("u32", math.min(sal * CFG.salary_factor, CFG.salary_max))) end
                        end
                    end
                    if e.kind == "r" then nr = nr + 1 else n = n + 1 end
                end
            end
        end
    end
    if n + nr > 0 then journal("regens: names: %d regens renamed, %d early retirements restored in career %s", n, nr, tostring(club)) end
    if nup > 0 then journal("regens: %d regens of career %s given the new values and salaries", nup, tostring(club)) end
end

-- Contracts: some regens come out at a club with the free-agent contract status (record +0x13C
-- bits 0-1 = 2; every contracted player has 0), so the game shows "-" for their salary. Checked
-- 13 Nov: setting the bits to 0 brings the salary back. Such a player gets status 0 and, if he has
-- no end date (+0x138 = FF FF), a contract to 31 August, 2 to 5 seasons ahead. The human club is
-- left alone (its contracts also live in separate objects the game manages).
function X.fix_contracts(cx, human, y, mo, raw, np)
    local season = (mo >= 7) and y or (y - 1)
    local n = 0
    for i = 0, np - 1 do
        local o = i * S
        local club = u32s(raw, o + 0x12C)
        local st = u8(raw, o + 0x13C)
        if club ~= 0xFFFFFFFF and club ~= human and st % 4 == 2 and u8(raw, o + 0x1C) % 64 <= 21 then
            local a = cx + o
            ffi.copy(ffi.cast("uint8_t *", a + 0x13C), string.char(st - 2), 1)
            if u16s(raw, o + 0x138) == 0xFFFF then
                local ey = season + 2 + floor(rng(u32s(raw, o + 0x30), season, 11).unit() * 4)
                ffi.copy(ffi.cast("uint8_t *", a + 0x138), memory.pack("u16", ey) .. string.char(8, 31), 4)
            end
            n = n + 1
        end
    end
    if n > 0 then journal("regens: contracts: %d players at clubs given a contract", n) end
end

-- Per save: two saves of the same club get their own regen files. Each club keeps a list of its
-- save keys (modules\fl27_regens_keys_<club>.txt). A loaded save is matched to the key whose
-- regens it actually has: at least 80% of that key's new regens are younger here than in the
-- 30 June 2027 reference (in a save where they never retired they are older). No match: a new key
-- is made when that save's first report runs. Ages, later generations and the module's own
-- writes do not change the match.
function X.ref_ages()
    if X.REF_AGE ~= nil then return X.REF_AGE end
    X.REF_AGE = false
    local ref = X.read_reference()
    if ref then
        local t = {}
        for i = 0, ref.np - 1 do t[i] = u8(ref.tab, i * S + 0x1C) % 64 end
        X.REF_AGE = { np = ref.np, age = t }
    end
    return X.REF_AGE
end
function X.keys_file(hid) return string.format("%smodules\\fl27_regens_keys_%d.txt", sider_dir, hid) end
function X.club_keys(hid)
    local t = {}
    local f = io.open(X.keys_file(hid), "r")
    if f then for l in f:lines() do local k = l:match("^([%w_]+)") if k then t[#t + 1] = k end end f:close() end
    return t
end
X.KEY_IDS = {}
function X.key_ids(key)
    if X.KEY_IDS[key] then return X.KEY_IDS[key] end
    local ids = {}
    local f = io.open(X.names_file(key), "r")
    if f then
        for l in f:lines() do
            local id, kind = l:match("^(%d+)|%d+|[^|]*|[^|]*|[^|]*|%d*|%d*|%d*|(%a)")
            if id and kind == "n" then ids[#ids + 1] = tonumber(id) end
        end
        f:close()
    end
    X.KEY_IDS[key] = ids
    return ids
end
function X.save_key(hid, raw, np)
    if not CFG.per_save then return tostring(hid) end
    local ref = X.ref_ages()
    if not ref or ref.np ~= np then return tostring(hid) end
    local slot = {}
    for i = 0, np - 1 do slot[u32s(raw, i * S + 0x30)] = i end
    local best, best_r = nil, 0
    for _, k in ipairs(X.club_keys(hid)) do
        local ids, hit, tot = X.key_ids(k), 0, 0
        for _, id in ipairs(ids) do
            local i = slot[id]
            if i then
                tot = tot + 1
                if u8(raw, i * S + 0x1C) % 64 < ref.age[i] then hit = hit + 1 end
            end
        end
        if tot > 0 and hit / tot > best_r then best, best_r = k, hit / tot end
    end
    if best and best_r >= 0.8 then return best end
    return nil
end
function X.new_key(hid)
    local keys = X.club_keys(hid)
    return string.format("%d_s%d", hid, #keys + 1)
end
function X.add_key(hid, k)
    local f = io.open(X.keys_file(hid), "a")
    if f then f:write(k, "\n") f:close() end
end

-- v1.21 winter: the game's January regens (1-3 Jan). From the December copy; a save without one this
-- winter (v1.20 and older, or December not seen) uses the June copy of the same season once it is
-- February, leaving out the season's July regens. Then, once, a catch-up from the database-start ages
-- (modules\\fl27_regens_dbages.txt) for regens missed in earlier windows; they keep their present age.
function X.season_ids(key, season, any)
    local ids = {}
    local f = io.open(X.names_file(key), "r")
    if f then
        for l in f:lines() do
            local id, se = l:match("^(%d+)|(%d+)|")
            if id and (any or tonumber(se) == season) then ids[tonumber(id)] = true end
        end
        f:close()
    end
    return ids
end
function X.winter(cx, y, mo, d, hid, today)
    local season = y - 1
    if season < CFG.first_season - 1 then return false end
    local key = string.format("%dw_%s", season, X.cur_key)
    if X.wdone ~= key then
        local f = io.open(string.format("%smodules\\fl27_regens_report_%dw_%s.txt", sider_dir, season, X.cur_key), "r")
        if f then f:close() X.wdone = key end
    end
    if X.wdone ~= key then
        if X.wtried == key .. "@" .. today then return false end
        X.wtried = key .. "@" .. today
        local snap, how = read_snapshot(SNAP_DEC), "December copy"
        if not (snap and snap.year == season and snap.month == 12 and floor(snap.human / 16384) == hid) then
            snap, how = read_snapshot(SNAP), "June copy"
            if not (snap and snap.year == season and snap.month == 6 and floor(snap.human / 16384) == hid) then
                journal("regens: no December or June copy of career %s for the winter of %d-%d, skipped", X.cur_key, season, season + 1)
                X.wdone = key
                return false
            end
            if mo < 2 then return false end   -- the June copy only once January's regens are surely there
        end
        journal("regens: winter %d-%d report for career %s from the %s", season, season + 1, X.cur_key, how)
        if run_report(cx, season, snap, { tag = "w", skip = X.season_ids(X.cur_key, season), month = 1, final = mo >= 2,
                what = "winter report" }) then X.wdone = key end
        X.KEY_IDS[X.cur_key] = nil
        return true
    end
    if mo < 2 then return false end
    return X.catchup(cx, season)
end
-- catch-up of regens missed before v1.21, once per season: from February to June after the winter
-- report, and from July to December after the season's July report (v1.22)
function X.catchup(cx, season)
    local ckey = string.format("%dc_%s", season, X.cur_key)
    if X.cdone == ckey then return false end
    X.cdone = ckey
    local f = io.open(string.format("%smodules\\fl27_regens_report_%dc_%s.txt", sider_dir, season, X.cur_key), "r")
    if f then f:close() return false end
    local df = io.open(sider_dir .. CFG.dbages, "r")
    if not df then return false end
    local dbage = {}
    for l in df:lines() do local id, a = l:match("^(%d+)|(%d+)") if id then dbage[tonumber(id)] = tonumber(a) end end
    df:close()
    local live, np = read_players(cx)
    if not live then return false end
    local skip = X.season_ids(X.cur_key, nil, true)
    local parts, last, seen, n = {}, 0, {}, 0
    for i = 0, np - 1 do
        local o = i * S
        local id = u32s(live, o + 0x30)
        if id ~= 0 and not seen[id] then
            seen[id] = true
            local da = dbage[id]
            local b1c = u8(live, o + 0x1C)
            if da and da <= 63 and not skip[id] and b1c % 64 < da then
                parts[#parts + 1] = live:sub(last + 1, o + 0x1C)
                parts[#parts + 1] = string.char(b1c - b1c % 64 + da)
                last = o + 0x1D
                n = n + 1
            end
        end
    end
    if n == 0 then journal("regens: catch-up: no missed regens in career %s", X.cur_key) return false end
    parts[#parts + 1] = live:sub(last + 1)
    local snap = { year = season, month = 6, day = 30, np = np, human = u32(cx + OFF_HUMAN) or 0, tab = table.concat(parts) }
    journal("regens: catch-up: %d regens from earlier windows in career %s (younger now than at the database start)", n, X.cur_key)
    run_report(cx, season, snap, { tag = "c", skip = skip, month = 6, final = true, keep_age = true, what = "catch-up" })
    X.KEY_IDS[X.cur_key] = nil
    return true
end

function m.display_frame(ctx)
    frames = frames + 1
    if frames % 120 ~= 0 then return end
    if frames == 1200 then journal("regens: display frames running (v1.26 check)") end
    local cx, y, mo, d = find_context()
    if not cx then return end
    X.commands(cx)
    local human = u32(cx + OFF_HUMAN)
    local hid = human and floor(human / 16384)
    local real_club = hid and hid > 0 and hid < 262143
    -- names: every 10 s, so a save loaded again (same date) gets them back
    if real_club and X.cur_key and X.key_hid == hid and CFG.names and frames % 600 == 0 then X.apply_names(cx, X.cur_key, y, mo) end
    local today = y * 10000 + mo * 100 + d
    if today == last_day and cx == X.day_cx and X.key_hid == hid and frames % 1800 ~= 0 then return end
    last_day, X.day_cx = today, cx
    if mo == 6 then write_snapshot(cx, y, mo, d) end
    if mo == 12 and CFG.winter then write_snapshot(cx, y, mo, d, SNAP_DEC) end
    if not real_club then return end
    local raw, np = read_players(cx)
    if not raw then return end
    -- v1.25: a new world has no database ages yet; any day before the first 1 January of a career
    -- still shows them, so the first such day writes the file (the catch-up needs it)
    if y == CFG.first_season - 1 and mo >= 7 and not X.dbages_checked then
        X.dbages_checked = true
        local f = io.open(sider_dir .. CFG.dbages, "r")
        if f then f:close() else
            local out, n = {}, 0
            for i = 0, np - 1 do
                local id = u32s(raw, i * S + 0x30)
                if id ~= 0 then n = n + 1 out[n] = id .. "|" .. (u8(raw, i * S + 0x1C) % 64) end
            end
            f = io.open(sider_dir .. CFG.dbages, "w")
            if f then f:write(table.concat(out, "\n"), "\n") f:close() end
            journal("regens: database ages written for this world (%d players, %04d-%02d-%02d) to %s", n, y, mo, d, CFG.dbages)
        end
    end
    -- this save's key (club, plus which players retired here); none yet before its first report
    X.cur_key, X.key_hid = X.save_key(hid, raw, np), hid
    if CFG.contracts then X.fix_contracts(cx, human, y, mo, raw, np) end
    -- the career last played: its regen faces are applied at the next launch
    if X.cur_key and X.cur_key ~= last_career then
        last_career = X.cur_key
        local cf = io.open(sider_dir .. "modules\\fl27_regens_career.txt", "w")
        if cf then cf:write(X.cur_key, "\n") cf:close() end
        journal("regens: career %s in play", X.cur_key)
    end
    -- v1.21: January to June, the winter report (and the catch-up) first
    if CFG.winter and X.cur_key and mo <= 6 and X.winter(cx, y, mo, d, hid, today) then return end
    -- the season's report: from the June copy of this career, or (a save already past 1 July
    -- without it) from the reference copy
    local season = (mo >= 7) and y or (y - 1)
    if season < CFG.first_season then return end
    local key = X.cur_key and string.format("%d_%s", season, X.cur_key)
    if key and key == done_key then
        if CFG.winter and mo >= 7 then X.catchup(cx, season) end
        return
    end
    local f = key and io.open(string.format("%smodules\\fl27_regens_report_%s.txt", sider_dir, key), "r")
    if f then f:close() done_key = key return end
    local snap = read_snapshot()
    if not (mo == 7 and snap and snap.year == y and snap.month == 6 and floor(snap.human / 16384) == hid) then
        snap = X.read_reference()
        if not snap then return end
        if snap.year > season then done_key = key return end
        snap.human = human
        journal("regens: no June copy of career %s for %d, checking against the reference", tostring(X.cur_key), season)
    end
    -- a save seen for the first time gets its key now
    local fresh = not X.cur_key
    if fresh then
        X.cur_key = X.new_key(hid)
        key = string.format("%d_%s", season, X.cur_key)
    end
    if X.tried == key .. "@" .. today then if fresh then X.cur_key = nil end return end
    X.tried = key .. "@" .. today
    if run_report(cx, season, snap) then
        done_key = key
        if fresh then
            X.add_key(hid, X.cur_key)
            local cf = io.open(sider_dir .. "modules\\fl27_regens_career.txt", "w")
            if cf then cf:write(X.cur_key, "\n") cf:close() end
            last_career = X.cur_key
            journal("regens: new save of club %d: key %s", hid, X.cur_key)
        end
    elseif fresh then
        X.cur_key = nil
    end
    X.KEY_IDS[X.cur_key] = nil
end

-- ---------------------------------------------------------------------------------------------
-- regen faces through the appearance file
--
-- The game reads PlayerAppearance.bin (60-byte records sorted by player id; WESYS header + zlib) at
-- launch and builds the generated faces from it; changing the table in memory afterwards does
-- nothing (tests 2026-11-12). So at launch this module reads the appearance file the game would use
-- (the FL27_Database livecpk copy, which carries the PRDX kit styles), gives the chosen players a
-- donor's face bytes (keeping their own kit-style bytes 11-14), writes the result under its own name
-- in the same folder, and answers the game's request for PlayerAppearance.bin with that copy. The
-- original file is never touched. Sider's Lua has no zlib: a small inflate is below, and the copy
-- is written with uncompressed (stored) deflate blocks, which zlib allows.

local bit_band, bit_bor, bit_lshift, bit_rshift = bit.band, bit.bor, bit.lshift, bit.rshift

-- inflate a zlib stream (RFC 1950/1951) from s at 1-based position pos into a buffer of out_len bytes
local function inflate(s, pos, out_len)
    local out = ffi.new("uint8_t[?]", out_len)
    local op = 0
    local p = pos + 2                       -- skip the 2-byte zlib header
    local buf, cnt = 0, 0
    local function need(n)
        while cnt < n do
            local c = s:byte(p) or error("inflate: input ended early")
            p = p + 1
            buf = buf + c * 2 ^ cnt
            cnt = cnt + 8
        end
    end
    local function bits(n)
        need(n)
        local v = buf % 2 ^ n
        buf = (buf - v) / 2 ^ n
        cnt = cnt - n
        return v
    end
    -- canonical Huffman table: counts per length and symbols in code order (as in zlib's puff.c)
    local function build(lengths, n)
        local count, offs, symbol = {}, {}, {}
        for l = 0, 15 do count[l] = 0 end
        for i = 0, n - 1 do count[lengths[i]] = count[lengths[i]] + 1 end
        offs[1] = 0
        for l = 1, 14 do offs[l + 1] = offs[l] + count[l] end
        for i = 0, n - 1 do
            local l = lengths[i]
            if l ~= 0 then symbol[offs[l]] = i offs[l] = offs[l] + 1 end
        end
        return { count = count, symbol = symbol }
    end
    local function decode(h)
        local code, first, index = 0, 0, 0
        for l = 1, 15 do
            code = code + bits(1)
            local c = h.count[l]
            if code - c < first then return h.symbol[index + code - first] end
            index = index + c
            first = (first + c) * 2
            code = code * 2
        end
        error("inflate: bad code")
    end
    local LBASE = { [0] = 3, 4, 5, 6, 7, 8, 9, 10, 11, 13, 15, 17, 19, 23, 27, 31, 35, 43, 51, 59, 67, 83, 99, 115, 131, 163, 195, 227, 258 }
    local LEXT = { [0] = 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2, 2, 3, 3, 3, 3, 4, 4, 4, 4, 5, 5, 5, 5, 0 }
    local DBASE = { [0] = 1, 2, 3, 4, 5, 7, 9, 13, 17, 25, 33, 49, 65, 97, 129, 193, 257, 385, 513, 769, 1025, 1537, 2049, 3073,
                    4097, 6145, 8193, 12289, 16385, 24577 }
    local DEXT = { [0] = 0, 0, 0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6, 7, 7, 8, 8, 9, 9, 10, 10, 11, 11, 12, 12, 13, 13 }
    local function codes(lit, dist)
        while true do
            local sym = decode(lit)
            if sym < 256 then
                out[op] = sym op = op + 1
            elseif sym == 256 then
                return
            else
                sym = sym - 257
                local len = LBASE[sym] + bits(LEXT[sym])
                local ds = decode(dist)
                local d = DBASE[ds] + bits(DEXT[ds])
                for _ = 1, len do out[op] = out[op - d] op = op + 1 end
            end
        end
    end
    local fixed_lit, fixed_dist
    local ORDER = { 16, 17, 18, 0, 8, 7, 9, 6, 10, 5, 11, 4, 12, 3, 13, 2, 14, 1, 15 }
    repeat
        local last = bits(1)
        local typ = bits(2)
        if typ == 0 then
            buf, cnt = 0, 0                 -- stored block: byte aligned
            local len = s:byte(p) + s:byte(p + 1) * 256
            p = p + 4
            for i = 0, len - 1 do out[op + i] = s:byte(p + i) end
            op = op + len p = p + len
        elseif typ == 1 then
            if not fixed_lit then
                local l = {}
                for i = 0, 143 do l[i] = 8 end for i = 144, 255 do l[i] = 9 end
                for i = 256, 279 do l[i] = 7 end for i = 280, 287 do l[i] = 8 end
                fixed_lit = build(l, 288)
                local d = {} for i = 0, 29 do d[i] = 5 end
                fixed_dist = build(d, 30)
            end
            codes(fixed_lit, fixed_dist)
        elseif typ == 2 then
            local nlen, ndist, ncode = bits(5) + 257, bits(5) + 1, bits(4) + 4
            local l = {}
            for i = 0, 18 do l[i] = 0 end
            for i = 1, ncode do l[ORDER[i]] = bits(3) end
            local lencode = build(l, 19)
            local lens, i = {}, 0
            while i < nlen + ndist do
                local sym = decode(lencode)
                if sym < 16 then lens[i] = sym i = i + 1
                else
                    local rep, val = 0, 0
                    if sym == 16 then val = lens[i - 1] rep = 3 + bits(2)
                    elseif sym == 17 then rep = 3 + bits(3)
                    else rep = 11 + bits(7) end
                    for _ = 1, rep do lens[i] = val i = i + 1 end
                end
            end
            local ll, dl = {}, {}
            for k = 0, nlen - 1 do ll[k] = lens[k] end
            for k = 0, ndist - 1 do dl[k] = lens[nlen + k] end
            codes(build(ll, nlen), build(dl, ndist))
        else
            error("inflate: bad block type")
        end
    until last == 1
    if op ~= out_len then error(string.format("inflate: %d bytes, expected %d", op, out_len)) end
    return out
end

-- WESYS file -> raw table (ffi buffer, length)
local function wesys_unpack(s)
    if #s < 16 or s:sub(4, 8) ~= "WESYS" then return nil, "not a WESYS file" end
    local n = u32s(s, 12)
    return inflate(s, 17, n), n
end

-- raw table -> WESYS file with stored deflate blocks
local function wesys_pack(buf, n)
    local parts = {}
    local a, b = 1, 0
    for i = 0, n - 1 do a = (a + buf[i]) % 65521 b = (b + a) % 65521 end
    parts[1] = "\120\1"                                   -- zlib header 0x78 0x01
    local off = 0
    repeat
        local len = math.min(65535, n - off)
        local last = (off + len >= n) and 1 or 0
        parts[#parts + 1] = string.char(last, len % 256, floor(len / 256), (65535 - len) % 256, floor((65535 - len) / 256))
        parts[#parts + 1] = ffi.string(buf + off, len)
        off = off + len
    until off >= n
    parts[#parts + 1] = string.char(floor(b / 256), b % 256, floor(a / 256), a % 256)
    local z = table.concat(parts)
    return "\255\16\129WESYS" .. le(#z, 4) .. le(n, 4) .. z
end

local APP_DIR = "livecpk\\FL27_Database\\common\\character0\\model\\character\\appearance\\"
local APP_NAME, APP_OURS = "PlayerAppearance.bin", "PlayerAppearance_fl27regens.bin"
local SEASON_OF = {}          -- career regen id -> season (year) the regen arrived
local FACE_SWAP = {}          -- player id -> donor id (ini face_test, later the career's regens)
local OVERRIDE = {}           -- player id -> list of {byte, value, mask}, applied after the donor copy
local COPYFROM = {}           -- player id -> list of {source id, byte list}, applied after the donor copy
local app_served = false

-- index of a player id in the sorted table, or nil
local function app_index(buf, n, id)
    local lo, hi = 0, floor(n / 60) - 1
    while lo <= hi do
        local mid = floor((lo + hi) / 2)
        local o = mid * 60
        local v = buf[o] + buf[o + 1] * 256 + buf[o + 2] * 65536 + buf[o + 3] * 16777216
        if v == id then return mid elseif v < id then lo = mid + 1 else hi = mid - 1 end
    end
    return nil
end

-- build our copy of the appearance file; returns true when there is something to serve
local function build_appearance()
    local swaps = 0
    for _ in pairs(FACE_SWAP) do swaps = swaps + 1 end
    if swaps == 0 and not next_id_of(OVERRIDE) and not next_id_of(COPYFROM) then return false end
    local f = io.open(sider_dir .. APP_DIR .. APP_NAME, "rb")
    if not f then journal("regens: faces: no %s%s, faces left alone", APP_DIR, APP_NAME) return false end
    local s = f:read("*a") f:close()
    local t0 = os.clock()
    local buf, n = wesys_unpack(s)
    if not buf then journal("regens: faces: %s", tostring(n)) return false end
    local done = 0
    for id, donor in pairs(FACE_SWAP) do
        local i, j = app_index(buf, n, id), app_index(buf, n, donor)
        if i and j then
            local kit = { buf[i * 60 + 11], buf[i * 60 + 12], buf[i * 60 + 13], buf[i * 60 + 14] }
            ffi.copy(buf + i * 60 + 4, buf + j * 60 + 4, 56)
            for k = 1, 4 do buf[i * 60 + 10 + k] = kit[k] end
            done = done + 1
        elseif not (i and PACK[donor]) then
            journal("regens: faces: player %d or donor %d not in the appearance file", id, donor)
        end
    end
    -- accessories for regens with a new face: sleeves, wrist tape, inners, sock length, undershorts,
    -- shirt untucked, grip socks and gloves copied together from one real player picked at random,
    -- so they come in the same mix as the database (map from the edit-mode chat, 15 Nov). Other
    -- bits of bytes 11-14 (PRDX kit-style sync) are kept.
    local acc = 0
    if CFG.accessories and n > 0 then
        local MASK = { [11] = 0xC0, [12] = 0xC0, [13] = 0xFF, [14] = 0x01 }
        for id in pairs(FACE_SWAP) do
            local i = SEASON_OF[id] and app_index(buf, n, id)
            if i then
                local r = rng(id, SEASON_OF[id], 23)
                r.unit()
                local j
                for _ = 1, 10 do
                    local k = floor(r.unit() * floor(n / 60))
                    local kid = tonumber(buf[k * 60]) + tonumber(buf[k * 60 + 1]) * 256 + tonumber(buf[k * 60 + 2]) * 65536 + tonumber(buf[k * 60 + 3]) * 16777216
                    if not FACE_SWAP[kid] then j = k break end
                end
                if j then
                    for b, m in pairs(MASK) do
                        local o = i * 60 + b
                        buf[o] = bit.bor(bit.band(buf[o], bit.bnot(m)), bit.band(buf[j * 60 + b], m))
                    end
                    acc = acc + 1
                end
            end
        end
        journal("regens: faces: accessories (sleeves, socks, tape, gloves) set for %d regens", acc)
    end
    local edits = acc
    for id, list in pairs(COPYFROM) do
        local i = app_index(buf, n, id)
        for _, c in ipairs(list) do
            local j = app_index(buf, n, c[1])
            if i and j then
                for _, b in ipairs(c[2]) do buf[i * 60 + b] = buf[j * 60 + b] edits = edits + 1 end
            end
        end
    end
    for id, list in pairs(OVERRIDE) do
        local i = app_index(buf, n, id)
        if i then
            for _, e in ipairs(list) do
                local o = i * 60 + e[1]
                buf[o] = bit.bor(bit.band(buf[o], bit.bnot(e[3])), bit.band(e[2], e[3]))
                edits = edits + 1
            end
        else
            journal("regens: faces: override for player %d, not in the appearance file", id)
        end
    end
    if edits > 0 then journal("regens: faces: %d appearance byte edits", edits) end
    done = done + edits
    local out = wesys_pack(buf, n)
    f = io.open(sider_dir .. APP_DIR .. APP_OURS, "wb")
    if not f then journal("regens: faces: cannot write %s", APP_OURS) return false end
    f:write(out) f:close()
    journal("regens: faces: %d of %d face swaps written to %s (%d records, %.2f s)", done, swaps, APP_OURS, floor(n / 60), os.clock() - t0)
    return done > 0
end

-- face files are looked up by player id: Asset\model\character\face\real\<id>\... and
-- common\render\symbol\player\<id>.dds. Sending a hidden player's requests to names that do not
-- exist makes the game draw his face from his appearance data and show the default portrait.
local SEP = string.char(92)
local FACE = "face" .. SEP .. "real" .. SEP .. "(%d+)" .. SEP
local PORTRAIT = "symbol" .. SEP .. "player" .. SEP .. "(%d+)%.dds$"
local hidden_log = 0
local APP_REQ = "appearance" .. SEP .. "playerappearance%.bin$"

-- Faces are loaded for the career recorded at launch, but another save can be loaded without a
-- restart, and in that save the player may never have retired (Tsimikas, 13 Nov). A career regen's
-- face is only swapped while the loaded save has him at regen age: 16-18 in July of his season,
-- one more year per season since. Ages are read once per loaded save and ML day.
local live_cx, live_day, live_year, live_month, live_age = nil, nil, nil, nil, {}
local function regen_here(id)
    local season = SEASON_OF[id]
    if not season then return true end   -- capture and test modes: not career regens
    local cx, y, mo, d = find_context()
    if not cx then return false end
    local day = y * 10000 + mo * 100 + d
    if cx ~= live_cx or day ~= live_day then
        local raw, np = read_players(cx)
        if not raw then return false end
        live_age = {}
        for i = 0, np - 1 do
            local o = i * S
            live_age[u32s(raw, o + 0x30)] = u8(raw, o + 0x1C) % 64
        end
        live_cx, live_day, live_year, live_month = cx, day, y, mo
    end
    local age = live_age[id]
    if not age then return false end
    local since = live_year - season - ((live_month < 7) and 1 or 0)
    if since < 0 then return false end
    return age <= 22 + since       -- regens can arrive aged up to 21 (youth-gap fill, v1.18)
end
function m.rewrite(ctx, filename)
    if app_served and filename:lower():find(APP_REQ) then
        journal("regens: faces: %s served from %s", filename, APP_OURS)
        return (filename:gsub("[Pp]layer[Aa]ppearance%.bin$", APP_OURS))
    end
    local id = filename:match(FACE)
    local face = id ~= nil
    if not id then id = filename:match(PORTRAIT) end
    if not id or not HIDE[tonumber(id)] or not regen_here(tonumber(id)) then return nil end
    if hidden_log < 20 then hidden_log = hidden_log + 1 journal("regens: face test, hid %s", filename) end
    local donor = DONOR_OF[tonumber(id)]
    -- pack faces are served under the player's own name (make_key / get_filepath below): a renamed
    -- request made the game stall about 5 s per face, serving the content under the same name does not
    if face and donor and (PACK[donor] or FA[donor]) then return nil end
    if not face and donor and FA_PORTRAIT[donor] then return nil end
    if face then return (filename:gsub(FACE, "face" .. SEP .. "real" .. SEP .. "fl27regen_none" .. SEP, 1)) end
    if donor and PORTRAIT_OK[donor] then
        return (filename:gsub(PORTRAIT, "symbol" .. SEP .. "player" .. SEP .. "fl27regen" .. SEP .. donor .. ".dds", 1))
    end
    return (filename:gsub(PORTRAIT, "symbol" .. SEP .. "player" .. SEP .. "fl27regen_none.dds", 1))
end

-- pack face content for a hidden player whose donor is a pack face
local PACK_DIR = "livecpk\\FL27_Database\\Asset\\model\\character\\face\\real\\"
local served_log = 0
function m.make_key(ctx, filename)
    local id, rest = filename:match(FACE .. "(.+)$")
    -- only the face model files; the pack's textures are named by the pack id and load as they are
    if not id then
        -- a free agent face brings his own portrait
        local pid = filename:match(PORTRAIT)
        local donor = pid and DONOR_OF[tonumber(pid)]
        if donor and FA_PORTRAIT[donor] and HIDE[tonumber(pid)] and regen_here(tonumber(pid)) then return string.format("fl27fa%d:portrait.dds", donor) end
        return nil
    end
    if not rest:lower():find("^#win\\face%.fpkd?$") then return nil end
    local donor = DONOR_OF[tonumber(id)]
    if not (donor and HIDE[tonumber(id)] and regen_here(tonumber(id))) then return nil end
    if PACK[donor] then return string.format("fl27pk%d:%s", donor, rest) end
    if FA[donor] then return string.format("fl27fa%d:%s", donor, rest) end
    return nil
end
function m.get_filepath(ctx, filename, key)
    local fa, file = (key or ""):match("^fl27fa(%d+):(.+)$")
    if fa then return sider_dir .. "content\\fl27regens_fa\\" .. fa .. SEP .. file end
    local donor, rest = (key or ""):match("^fl27pk(%d+):(.+)$")
    if not donor then return nil end
    if served_log < 10 then served_log = served_log + 1 journal("regens: pack face %s served from %s", filename, donor) end
    return sider_dir .. PACK_DIR .. donor .. SEP .. rest
end

-- v1.32: in-memory interface for the Manager Overlay (ctx.fl27.regens), read only.
-- status(): the latest season with regens for the loaded career, from its names list and report
-- files, cached until the next report. potential(id): a regen's potential, or nil.
local API = { version = "1.32" }
function API.status()
    local key = X.cur_key
    if not key then return nil end
    if X.api_report and X.api_report.key == key then return X.api_report.r end
    if X.names_club ~= key then X.load_names(key) end
    local season
    for _, e in ipairs(X.names) do if e.kind == "n" and (not season or e.season > season) then season = e.season end end
    local r
    if season then
        r = { season = season, count = 0, gems = 0 }
        for _, tg in ipairs({ "", "w", "c" }) do
            local f = io.open(string.format("%smodules\\fl27_regens_report_%d%s_%s.txt", sider_dir, season, tg, key), "r")
            if f then
                for l in f:lines() do
                    local t = {}
                    for x in (l .. "|"):gmatch("([^|]*)|") do t[#t + 1] = x end
                    if t[1] == "new" then
                        r.count = r.count + 1
                        if t[14] == "gem" then r.gems = r.gems + 1 end
                    end
                end
                f:close()
            end
        end
    end
    X.api_report = { key = key, r = r }
    return r
end
function API.potential(id)
    local key = X.cur_key
    if not key or not id then return nil end
    if X.names_club ~= key then X.load_names(key) end
    local best
    for _, e in ipairs(X.names) do
        if e.id == id and e.kind == "n" and (not best or e.season >= best.season) then best = e end
    end
    return best and best.pot or nil
end

function m.init(ctx)
    sider_dir = ctx.sider_dir
    read_settings()
    if not CFG.enabled then journal("regens: disabled in the ini") return end
    base = num(memory.get_process_info().base)
    ctx.register("display_frame", m.display_frame)
    ctx.fl27 = ctx.fl27 or {}
    ctx.fl27.regens = API
    for id, donor in pairs(FACE_TEST) do FACE_SWAP[id] = donor end
    load_library()
    load_fa()
    if CFG.map_batch > 0 then
        -- mapping test: each line cid|donor|byte|value|mask (donor 0 = keep his own face; byte -1 = none)
        local f = io.open(string.format("%smodules\\fl27_regens_map_%d.txt", sider_dir, CFG.map_batch), "r")
        local n = 0
        if f then
            for line in f:lines() do
                local cid, donor, byte, value, mask = line:match("^(%d+)|(%d+)|(%-?%d+)|(%d+)|(%d+)")
                if cid then
                    cid, donor, byte = tonumber(cid), tonumber(donor), tonumber(byte)
                    if donor > 0 then FACE_SWAP[cid], HIDE[cid], DONOR_OF[cid] = donor, true, donor end
                    if byte >= 0 then
                        OVERRIDE[cid] = OVERRIDE[cid] or {}
                        table.insert(OVERRIDE[cid], { byte, tonumber(value), tonumber(mask) })
                    end
                    n = n + 1
                end
            end
            f:close()
        end
        journal("regens: map batch %d: %d lines", CFG.map_batch, n)
    elseif CFG.capture_batch > 0 then
        -- portrait capture: library faces batch n (40 each) on the capture squad, their own faces hidden
        local canvas = {}
        local f = io.open(sider_dir .. "modules\\fl27_regens_capture.txt", "r")
        if f then for line in f:lines() do local a = line:match("^(%d+)") if a then canvas[#canvas + 1] = tonumber(a) end end f:close() end
        local out = io.open(string.format("%smodules\\fl27_regens_capture_%d.txt", sider_dir, CFG.capture_batch), "w")
        local n = 0
        for k, cid in ipairs(canvas) do
            local donor = LIB_ALL[(CFG.capture_batch - 1) * #canvas + k]
            if donor then
                FACE_SWAP[cid], HIDE[cid], DONOR_OF[cid] = donor, true, donor
                if PACK_SKIN[donor] then OVERRIDE[cid] = { { 37, PACK_SKIN[donor], 7 } } end
                n = n + 1
                if out then out:write(cid, "|", donor, "\n") end
            end
        end
        if out then out:close() end
        journal("regens: capture batch %d: %d library faces on the capture squad", CFG.capture_batch, n)
    elseif CFG.faces then
        local f = io.open(sider_dir .. "modules\\fl27_regens_career.txt", "r")
        local key = f and (f:read("*l") or ""):match("^([%w_]+)") or nil
        if f then f:close() end
        if key then
            local n = 0
            for id, e in pairs(read_career_faces(key)) do
                local donor = e.donor
                FACE_SWAP[id], HIDE[id], DONOR_OF[id] = donor, true, donor
                SEASON_OF[id] = e.season
                if PACK[donor] and PACK_SKIN[donor] then OVERRIDE[id] = { { 37, PACK_SKIN[donor], 7 } } end
                local cl = {}
                if e.hair and e.hair > 0 then cl[#cl + 1] = { e.hair, HAIR_BYTES } end
                -- regens are 16-18: no facial hair (bytes from a clean-shaven face), pack faces keep their own
                if not PACK[donor] and not FA[donor] then cl[#cl + 1] = { (e.beard and e.beard > 0) and e.beard or CLEAN_FACE, BEARD_BYTES } end
                if #cl > 0 then COPYFROM[id] = cl end
                local p = io.open(string.format("%slivecpk\\FL27_Database\\common\\render\\symbol\\player\\fl27regen\\%d.dds", sider_dir, donor), "rb")
                if p then p:close() PORTRAIT_OK[donor] = true end
                n = n + 1
            end
            journal("regens: faces: %d regen faces of career %s applied at this launch", n, key)
        else
            journal("regens: faces: no career recorded yet (fl27_regens_career.txt), no regen faces this launch")
        end
    end
    app_served = build_appearance()
    if next_id_of(HIDE) or app_served then
        ctx.register("livecpk_rewrite", m.rewrite)
        ctx.register("livecpk_make_key", m.make_key)
        ctx.register("livecpk_get_filepath", m.get_filepath)
        if next_id_of(HIDE) then journal("regens: face test on for the players in hide_faces") end
    end
    journal("regens: v1.32 ready (faces at launch; names, ratings, contracts written into the loaded career)")
end

return m

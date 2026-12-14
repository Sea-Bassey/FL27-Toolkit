--[[
fl27_budget.lua  (v6.2)

A board that pays for results: every 1 July your club gets a grant on top of what is left in the
budget, sized like a CPU club's summer budget of your size, and scaled by how the season went
against expectations. A very bad season costs money instead. Version 1 changes nothing in the
game: it writes what it would grant and why. Version 2 (write = yes in the ini) also adds the
grant to the transfer budget and the salary top-up to the salary budget, once per season, and has
a test command file (modules\fl27_budget_cmd.txt).

  * expectation: when a season is first seen (July to May), your league's clubs are ranked by
    best-11 average; your rank is the expected finish (modules\fl27_budget_expect_<club>_<year>.txt)
  * May and June, every day: your league position, the budgets and the league id are recorded
    (modules\fl27_budget_season.txt)
  * first day of July seen after that: the grant is worked out and written to
    modules\fl27_budget_report_<year>_<club>.txt and modules\fl27_budget.log

Rules (fl27_budget.ini):
  base = middle of your tier's summer budget x league factor. Tier: the tier the transfer module
         gives the 5 clubs (any league) with the squads most like yours (fl27_ai_tiers_<club>.txt),
         else strength bands.
  places = (expected - actual) x 20 / league size
  neutral zone (v5): within 2 places of expected counts as exactly as expected (multiplier 1), and
  the places below are counted beyond it
  above expectations: 1 + 0.5 x (places / 10)^2, at most 1.5 (v3: was 0.75 and 1.75)
  below: 1 - 0.2 per place down to 0 at 5 places, then -0.15 per further place, at least -0.75
  title +0.05, promotion +0.1 (cap 1.5); relegated: at most -0.5; changed club (sacked): nothing
  board mood: grants x 0.80-1.05, cuts x 0.95-1.20
  generosity (overlay): the whole grant x 0.75 / 1.0 / 1.25
  war chest (v5, by tier: the smaller the club, the more it may save): the grant is full while the
  transfer budget left is below start x base and shrinks to 10% at end x base: elite 1.0-2.0,
  major 1.0-2.5, minor 1.5-3.5, lower 2.0-5.0, small 3.0-8.0 (v3-v4: 1.0-2.0 for all)
  promotion bonus: one base of the new league
  base grants (v4, 17 Nov "real life after club expenses"): about a real club's yearly NET
  transfer spend, since money from sales is added by the game: elite 95, major 48, minor 26,
  lower 10, small 2.5 (x league factor; Premier League 1.15: 109 / 55 / 30 / 11.5 / 2.9).
  Real five-year net spends (Transfermarkt): biggest spenders about GBP 90-135M a year, big clubs
  35-70M, mid-table 20-45M, lower Premier League 0-20M.
  inflation (v5.1, 17 Nov): base grants x (1 + inflation)^(July year - inflation_base_year),
  3% a season from 2027 by default (the transfer chat is asked to do the same for CPU money and values)
  randomness (v4): each season a board budget swing x0.85-1.15, and an event: 5% new investment
  x1.25 (v5: was 8%), 8% belt-tightening x0.70 (grants only), on top of mood
  wage allocation (v5, 17 Nov): wage_alloc (overlay 0-50%) of a positive July grant goes to
  the salary budget, the rest to the transfer budget. A change applies from the next July. A cut
  (negative grant) only ever comes off the transfer budget, so the module never lowers the salary
  budget (v3-v4 moved it by salary_share x base x (multiplier - 1), which drifted down over years)
  a cut never takes a budget below zero
  wage room (v6, 17 Nov after the Benfica season 2026-27): the game itself raises the wage
  ceiling (+0x16ECC08) with all the income its Budget Settings send to the Salary Budget (gate
  receipts, merchandise, prizes, objectives: +31.5M in Benfica's first season), so the ceiling only
  ever grew. On the first day seen in January and in July the module now caps it: target = the club's
  wage bill when the module first saw it (fl27_budget_wages_<club>.txt) x (this season's base grant /
  the base grant then, so a club that grows into a bigger tier may pay more) x (1 + wage_room, 10%).
  A ceiling above the target is cut to the target, never below the squad's current salaries; a ceiling
  below it is left alone. With the game's Budget Settings sending income to the Salary Budget, the
  July grant (transfers) and the game's income (wages, capped here) never overlap. wage_alloc (still
  read from the ini, default now 0) is no longer on the overlay page.
  v6.1 (20 Nov, after Benfica's target doubled on 1 Jan 2028 when its squad moved from the
  major to the elite tier): the target's base (wage bill x base grant ratio) is worked out in July
  only and moves at most wage_step (15%) a season from the last one; January uses the stored base.
  Sider overlay page: write on or off, generosity, wage room above the wage bill (off, 5-25%), last
  verdict (saved to the ini)

Writes (v2, write = yes): the human club's transfer budget u32 at context+0x16ECBF4 and salary
budget u32 at context+0x16ECC08 (units of 100 EUR), with ffi.copy, never memory.write. No hooks.

Test commands (one per line in modules\fl27_budget_cmd.txt, read every 2 s, file emptied after):
  show                    log both budgets
  add|transfer|<M>        add <M> million (may be negative) to the transfer budget
  add|salary|<M>          the same for the salary budget
  wages                   (v5.2) log both salary fields, and every player of your club with his salary
                          (+0x15C) and the squad total, to check units against the game's screens
Budget watch (v5.2): every new day on which the transfer budget or either salary field differs from
the last day seen, one line in fl27_budget.log with the old and new values (read only). It shows
when the game itself tops up at the new season, and what signings, renewals and sales take or return.
v5.3: the watch also follows your squad's salary total (the game's Salary Budget on screen = wage
ceiling +0x16ECC08 minus that total), writes a baseline line at the first day of every session, and
marks the module's own July write so every later watch line is the game's (or the player's) doing.
--]]

local m = {}
if not memory then return m end

local floor = math.floor
local S = 0x17C
local RVA_MANAGER_GLOBAL, OFF_MANAGER_CONTEXT = 0x3705E10, 0x48
local OFF_DATE, OFF_HUMAN = 0x1642A24, 0x1642A2C
local OFF_CONTRACT_CLUB   -- v6.11: the manager contract's club (caps layout only)
local OFF_HUMAN_ALT       -- v6.13: three backup club fields (caps layout only)
local OFF_PLAYER_COUNT, OFF_TEAM_COUNT, OFF_TEAMS = 0xD0BCE8, 0xD0BCEC, 0xADF4BC
local OFF_TRANSFER, OFF_SALARY_RAW, OFF_SALARY_SHOWN = 0x16ECBF4, 0x16ECC08, 0x16ECC10
local TEAM_STRIDE = 0x690
local NO_CLUB = 0xFFFFFFFF
local sider_ctx   -- v6.12: Sider's ctx, to reach ctx.fl27.transfers

local CFG = {
    enabled = true,
    write = false,          -- v2: write the grant into the game (else report only)
    -- middle of the transfer module's summer budget per tier (millions)
    tier_elite = 95, tier_major = 48, tier_minor = 26, tier_lower = 10, tier_small = 2.5,
    swing_low = 0.85, swing_high = 1.15, investment_chance = 0.05, investment = 1.25,
    austerity_chance = 0.08, austerity = 0.70,
    -- strength bands when no tier file exists (best-11 average)
    band_elite = 82, band_major = 78, band_minor = 74, band_lower = 70,
    league_default = 0.6,
    -- v6.14 (1 Dec): as expected pays half a base; the full base is for a league title;
    -- above expected up to 0.85 at 8 places; below: 0.40 at 3, 0.30 at 4, 0.10 at 6, nothing from 7,
    -- money taken back only from 10 places below; trophy bonuses from Technical Area's honours
    -- v6.15 (1 Dec): neutral 1 place; the pay at each number of places above / below comes
    -- from the PAY_ABOVE / PAY_BELOW points (halfway between the requested values and v6.14's), straight
    -- lines between them, never below -cut_max
    neutral = 1, expected_pay = 0.535, cap = 1.5, cut_max = 0.625,
    -- a league title pays money of its own: the league's elite base grant x title_low for a title the
    -- board expected, rising to x 1.00 for a title won from title_full_places or more below expected
    title_low = 0.69, title_full_places = 8,
    bonus_cl = 0.275, bonus_el = 0.125, bonus_ecl = 0.0625, bonus_cup = 0.0625,
    promotion_bonus = 0.1, relegation_cut = 0.5,
    mood_low = 0.80, mood_high = 1.05,
    chest_floor = 0.10,
    chest_elite_start = 1.0, chest_elite_end = 2.0, chest_major_start = 1.0, chest_major_end = 2.5,
    chest_minor_start = 1.5, chest_minor_end = 3.5, chest_lower_start = 2.0, chest_lower_end = 5.0,
    chest_small_start = 3.0, chest_small_end = 8.0,
    generosity = 1.0,
    promotion_grant = 1.0,
    wage_alloc = 0, wage_room = 0.10, wage_cap = true, wage_step = 0.15,
    inflation = 0.03, inflation_base_year = 2027,
}
-- v6.15: pay points, places (20-club scale) -> multiplier; the ini can set pay_above_<n> / pay_below_<n>
local PAY_ABOVE = { [2] = 0.56, [3] = 0.609, [6] = 0.752, [8] = 0.85 }
local PAY_BELOW = { [3] = 0.45, [4] = 0.35, [5] = 0.235, [6] = 0.125, [7] = 0.07, [9] = 0.025, [10] = -0.135, [12] = -0.36, [15] = -0.575 }
local LEAGUE = { [17] = 1.15, [79] = 0.75, [19] = 1.0, [80] = 0.6, [50] = 0.8, [18] = 0.8, [82] = 0.6, [20] = 0.8, [81] = 0.6 }
local SECOND = { [79] = true, [80] = true, [81] = true, [82] = true }

local sider_dir
local function journal(fmt, ...)
    local s = string.format(fmt, ...)
    log(s)
    local f = io.open(sider_dir .. "modules\\fl27_budget.log", "a")
    if f then f:write(os.date("%Y-%m-%d %H:%M:%S "), s, "\n") f:close() end
end

-- "key = value"; league_<id> = factor; second_divisions = 79, 80, 81, 82
local function read_settings()
    local f = io.open(sider_dir .. "modules\\fl27_budget.ini", "r")
    if not f then journal("budget: no fl27_budget.ini, using the defaults") return end
    for line in f:lines() do
        local k, v = line:match("^%s*([%w_]+)%s*=%s*([^;]-)%s*$")
        if k then
            local lid = k:match("^league_(%d+)$")
            if lid then
                LEAGUE[tonumber(lid)] = tonumber(v) or LEAGUE[tonumber(lid)]
            elseif k:match("^pay_above_%d+$") then
                PAY_ABOVE[tonumber(k:match("%d+$"))] = tonumber(v)
            elseif k:match("^pay_below_%d+$") then
                PAY_BELOW[tonumber(k:match("%d+$"))] = tonumber(v)
            elseif k == "second_divisions" then
                SECOND = {}
                for n in v:gmatch("%d+") do SECOND[tonumber(n)] = true end
            elseif CFG[k] ~= nil then
                if type(CFG[k]) == "boolean" then
                    v = v:lower()
                    CFG[k] = (v == "yes" or v == "on" or v == "true" or v == "1")
                else
                    local n = tonumber(v)
                    if n then CFG[k] = n else journal("budget: ini %s: not a number (%s), default kept", k, v) end
                end
            end
        end
    end
    f:close()
end

-- ---------------------------------------------------------------------------------------------
-- record helpers and the PES 2021 overall (same as fl27_ai_transfers.lua)

local function u8(s, o) return s:byte(o + 1) end
local function u16s(s, o) local a, b = s:byte(o + 1, o + 2) return a + b * 256 end
local function u32s(s, o) local a, b, c, d = s:byte(o + 1, o + 4) return a + b * 256 + c * 65536 + d * 16777216 end
local function bits(s, off, start, width)
    local size = floor((start + width + 7) / 8)
    local v = 0
    for i = size - 1, 0, -1 do v = v * 256 + s:byte(off + i + 1) end
    return floor(v / 2 ^ start) % 2 ^ width
end

local ABIL = {
    { 0x03, 0 }, { 0x06, 5 }, { 0x05, 6 }, { 0x08, 0 }, { 0x09, 6 }, { 0x0A, 5 }, { 0x08, 7 },
    { 0x0C, 0 }, { 0x0E, 5 }, { 0x10, 0 }, { 0x14, 7 }, { 0x18, 7 }, { 0x18, 0 }, { 0x19, 6 },
    { 0x15, 6 }, { 0x16, 5 }, { 0x1A, 5 }, { 0x04, 0 }, { 0x0C, 7 }, { 0x0D, 6 },
    { 0x04, 7 }, { 0x10, 7 }, { 0x11, 6 }, { 0x12, 5 }, { 0x14, 0 },
}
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
    if pi == 1 then return math.max(40, base) end
    local tot = 0
    for k = 1, 20 do tot = tot + ab[k] end
    local avg = floor((floor((tot + gka + gkr) * 100 / 22) + 50) / 100)
    return math.max(40, floor((base * 60 + curve(avg) * 40 + 50) / 100))
end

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
-- the one write: a u32 at a budget address, with ffi.copy (memory.write leaves pages executable)
local function put_u32(addr, v)
    v = math.max(0, math.min(4294967295, floor(v + 0.5)))
    if not rd(addr, 4) then return false end
    local s = memory.pack("u32", v)
    ffi.copy(ffi.cast("void *", addr), s, 4)
    return true
end
local function add_million(addr, m)
    local cur = u32(addr)
    if not cur then return nil end
    local new = math.max(0, cur + m * 10000)
    if not put_u32(addr, new) then return nil end
    return cur / 10000, u32(addr) / 10000
end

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
        OFF_TRANSFER, OFF_SALARY_RAW, OFF_SALARY_SHOWN = 0x41B9374, 0x41B9388, 0x41B9390
        -- v6.11, found live 24 Nov: {0, start date, end date, club ident, ...} of the manager's contract;
        -- held Liverpool 0x19C018, then Aston Villa 0x1AC00D after loading the Villa save in the same
        -- session, while +0x49145F4 read 0xFFFFFFFF
        OFF_CONTRACT_CLUB = 0x428216C
        -- v6.13: the transfer module's backups (findings, 29 Nov dumps hull0/hull1): after a dismissal and
        -- a new job the contract record kept the old club while these three held the new one
        OFF_HUMAN_ALT = { 0x4265230, 0x4254254, 0x4914634 }
        name = "Mod Studio caps (GigaPack world)"
    elseif sane(0xD0BCE8, 0xD0BCEC, 0x1642A24) then
        OFF_PLAYER_COUNT, OFF_TEAM_COUNT, OFF_TEAMS = 0xD0BCE8, 0xD0BCEC, 0xADF4BC
        OFF_DATE, OFF_HUMAN = 0x1642A24, 0x1642A2C
        OFF_TRANSFER, OFF_SALARY_RAW, OFF_SALARY_SHOWN = 0x16ECBF4, 0x16ECC08, 0x16ECC10
        OFF_CONTRACT_CLUB, OFF_HUMAN_ALT = nil, nil
        name = "stock FL27"
    elseif sane(0x3B2087C, 0x3B20880, 0x1642A24) then
        OFF_PLAYER_COUNT, OFF_TEAM_COUNT, OFF_TEAMS = 0x3B2087C, 0x3B20880, 0x1877070
        OFF_DATE, OFF_HUMAN = 0x1642A24, 0x1642A2C
        OFF_TRANSFER, OFF_SALARY_RAW, OFF_SALARY_SHOWN = 0x16ECBF4, 0x16ECC08, 0x16ECC10
        OFF_CONTRACT_CLUB, OFF_HUMAN_ALT = nil, nil
        name = "older Mod Studio"
    else
        return false
    end
    if layout_seen ~= name then layout_seen = name journal("%s layout: %s, %d players, %d clubs", "budget:", name, u32(cx + OFF_PLAYER_COUNT), u32(cx + OFF_TEAM_COUNT)) end
    return true
end

local function find_context()
    local mgr = u64(base + RVA_MANAGER_GLOBAL)
    if not mgr or mgr < 0x10000 then return nil end
    local cx = u64(mgr + OFF_MANAGER_CONTEXT)
    if not cx or cx < 0x10000 then return nil end
    if not detect_layout(cx) then return nil end
    local d = rd(cx + OFF_DATE, 4)
    if not d then return nil end
    local y = memory.unpack("u16", d:sub(1, 2))
    return cx, y, d:byte(3), d:byte(4)
end

-- v6.9: the human club field (+OFF_HUMAN) is valid only for a moment after a load, then reads unset
-- (0 or 0xFFFFFFFF) until a game day passes. The last valid club is kept with its context and game
-- date and used while the field reads unset on that same date.
local held
local function club_now(cx, y, mo, d)
    local h = u32(cx + OFF_HUMAN)
    if not h or h == NO_CLUB or h == 0 then
        -- a club ident is accepted only if the team table has a row with that ident
        local tc = u32(cx + OFF_TEAM_COUNT)
        local function row_ok(v) return v and v ~= NO_CLUB and v >= 16384 and tc and v % 16384 < tc and u32(cx + OFF_TEAMS + (v % 16384) * TEAM_STRIDE) == v end
        h = nil
        -- v6.13: two of the three backup fields agreeing come first (same rule as the transfer module)
        local seen = {}
        for _, off in ipairs(OFF_HUMAN_ALT or {}) do
            local v = u32(cx + off)
            if row_ok(v) then
                seen[v] = (seen[v] or 0) + 1
                if seen[v] >= 2 then h = v break end
            end
        end
        -- v6.11: then the manager contract's club (it keeps the old club after a job change)
        if not h and OFF_CONTRACT_CLUB then
            local v = u32(cx + OFF_CONTRACT_CLUB)
            if row_ok(v) then h = v end
        end
    end
    if h and h ~= NO_CLUB and h ~= 0 then
        held = { cx = cx, human = h, date = y * 10000 + mo * 100 + d }
        return h
    end
    if held and held.cx == cx and held.date == y * 10000 + mo * 100 + d then return held.human end
    return nil
end
-- the club for code that runs right after club_now in the same frame
local function held_club(cx)
    if held and held.cx == cx then return held.human end
    return u32(cx + OFF_HUMAN)
end

local function read_teams(cx)
    local tc = u32(cx + OFF_TEAM_COUNT)
    local raw = tc and rd(cx + OFF_TEAMS, tc * TEAM_STRIDE)
    if not raw then return nil end
    local teams = {}
    for i = 0, tc - 1 do
        local o = i * TEAM_STRIDE
        local b = o + 0x2EC
        teams[u32s(raw, o)] = {
            ident = u32s(raw, o), id = floor(u32s(raw, o) / 16384),
            name = raw:sub(o + 5, o + 50):match("^[^%z]*"),
            league = u16s(raw, b), pts = u8(raw, b + 2), played = u8(raw, b + 3),
            gf = u16s(raw, b + 8), ga = u16s(raw, b + 12),
        }
    end
    return teams
end

-- best-11 average per club identity
local function club_xi(cx)
    local np = u32(cx + OFF_PLAYER_COUNT)
    if not np then return nil end
    local by = {}
    local off = 0
    while off < np do
        local n = math.min(2048, np - off)
        local chunk = rd(cx + off * S, n * S)
        if not chunk then return nil end
        for i = 0, n - 1 do
            local r = chunk:sub(i * S + 1, (i + 1) * S)
            local club = u32s(r, 0x12C)
            if club ~= NO_CLUB and u32s(r, 0x30) ~= 0 then
                local o = overall_of(r)
                if o then
                    local t = by[club]
                    if not t then t = {} by[club] = t end
                    t[#t + 1] = o
                end
            end
        end
        off = off + n
    end
    local xi = {}
    for club, t in pairs(by) do
        table.sort(t, function(a, b) return a > b end)
        local k, s = math.min(11, #t), 0
        for j = 1, k do s = s + t[j] end
        xi[club] = k > 0 and s / k or 0
    end
    return xi
end

-- clubs of one league sorted by points, goal difference, goals for
local function table_of(teams, lid)
    local rows = {}
    for _, t in pairs(teams) do if t.league == lid then rows[#rows + 1] = t end end
    table.sort(rows, function(a, b)
        if a.pts ~= b.pts then return a.pts > b.pts end
        local da, db = a.gf - a.ga, b.gf - b.ga
        if da ~= db then return da > db end
        if a.gf ~= b.gf then return a.gf > b.gf end
        return a.ident < b.ident
    end)
    return rows
end

-- ---------------------------------------------------------------------------------------------
-- small files

local function path(name) return sider_dir .. "modules\\" .. name end
local function read_kv(name)
    local f = io.open(path(name), "r")
    if not f then return nil end
    local t = {}
    for line in f:lines() do
        local k, v = line:match("^([%w_]+)=(.*)$")
        if k then t[k] = tonumber(v) or v end
    end
    f:close()
    return t
end
local function write_kv(name, t, order)
    -- written in place: Sider's Lua has no os.remove / os.rename
    local f = io.open(path(name), "w")
    if not f then return end
    for _, k in ipairs(order) do f:write(k, "=", tostring(t[k]), "\n") end
    f:close()
end

-- expected finish: rank of your best-11 average among your league's clubs
local function expectation(cx, teams, human)
    local me = teams[human]
    if not me or me.league == 0xFFFF then return nil end
    local xi = club_xi(cx)
    if not xi then return nil end
    local mine = xi[human] or 0
    local rank, n = 1, 0
    for ident, t in pairs(teams) do
        if t.league == me.league then
            n = n + 1
            if ident ~= human and (xi[ident] or 0) > mine then rank = rank + 1 end
        end
    end
    return rank, n, mine, xi
end

-- base grant: the tier the transfer module gives the 5 clubs (any league) with the squads most like
-- yours, else strength bands; x the league factor of your league. (Within one league the top club
-- has no equal: PSG's closest Ligue 1 squads are all a tier below it.)
local TIER_ORDER = { "elite", "major", "minor", "lower", "small" }
local function base_grant(cx, teams, human, lid, xi)
    xi = xi or club_xi(cx) or {}
    local mine = xi[human] or 60
    local tiers = {}
    local f = io.open(path(string.format("fl27_ai_tiers_%d.txt", floor(human / 16384))), "r")
    if f then
        for line in f:lines() do
            local id, tier = line:match("^(%d+)|(%a+)|")
            if id then tiers[tonumber(id)] = tier end
        end
        f:close()
    end
    local near = {}
    for ident, t in pairs(teams) do
        local tr = tiers[t.id]
        if ident ~= human and tr and CFG["tier_" .. tr] then
            near[#near + 1] = { d = math.abs((xi[ident] or 0) - mine), mid = CFG["tier_" .. tr], tier = tr }
        end
    end
    table.sort(near, function(a, b) return a.d < b.d end)
    local mid, how
    if #near >= 5 then
        local v = { near[1].mid, near[2].mid, near[3].mid, near[4].mid, near[5].mid }
        table.sort(v)
        mid = v[3]
        for _, tr in ipairs(TIER_ORDER) do if CFG["tier_" .. tr] == mid then how = tr .. " (like the 5 most similar squads)" end end
    else
        local tr = mine >= CFG.band_elite and "elite" or mine >= CFG.band_major and "major" or mine >= CFG.band_minor and "minor"
                   or mine >= CFG.band_lower and "lower" or "small"
        mid, how = CFG["tier_" .. tr], tr .. " (strength band)"
    end
    local lf = LEAGUE[lid] or CFG.league_default
    return mid * lf * CFG.generosity, how .. (CFG.generosity ~= 1 and string.format(" x generosity %.2f", CFG.generosity) or ""), lf
end

-- ---------------------------------------------------------------------------------------------
-- the season verdict

local function rng(seed)
    local st = seed % 2147483646 + 1
    return function() st = (st * 16807) % 2147483647 return st / 2147483647 end
end

-- v6.15: places on a 20-club scale; within the neutral zone the expected pay, then straight lines
-- through the PAY_ABOVE / PAY_BELOW points (from (neutral, expected_pay)); past the last point the
-- top value stays above, and below the last slope goes on down to -cut_max. A league title is paid
-- separately (title_money); trophy bonuses (honours) are added to the multiplier
local function curve_points(tab)
    local pts = { { CFG.neutral, CFG.expected_pay } }
    local ks = {}
    for k, v in pairs(tab) do if v and k > CFG.neutral then ks[#ks + 1] = k end end
    table.sort(ks)
    for _, k in ipairs(ks) do pts[#pts + 1] = { k, tab[k] } end
    return pts
end
local function along(pts, w, extend)
    if w <= pts[1][1] then return pts[1][2] end
    for k = 1, #pts - 1 do
        local a, b = pts[k], pts[k + 1]
        if w <= b[1] then return a[2] + (b[2] - a[2]) * (w - a[1]) / (b[1] - a[1]) end
    end
    local n = #pts
    if extend and n >= 2 then
        local a, b = pts[n - 1], pts[n]
        return b[2] + (b[2] - a[2]) / (b[1] - a[1]) * (w - b[1])
    end
    return pts[n][2]
end
local function multiplier(exp_pos, pos, n, champion, promoted, relegated, bonus)
    local places = (exp_pos - pos) * 20 / n
    local mult
    if math.abs(places) <= CFG.neutral then mult = CFG.expected_pay
    elseif places > 0 then mult = along(curve_points(PAY_ABOVE), places, false)
    else mult = math.max(-CFG.cut_max, along(curve_points(PAY_BELOW), -places, true)) end
    mult = mult + (bonus or 0)
    if promoted then mult = mult + CFG.promotion_bonus end
    if relegated then mult = math.min(mult, -CFG.relegation_cut) end
    return math.min(mult, CFG.cap), places
end
-- v6.15: a title's own money: the league's elite base grant x a share that grows with the surprise
local function title_share(places)
    local x = math.min(1, math.max(0, places) / math.max(0.01, CFG.title_full_places))
    return CFG.title_low + (1 - CFG.title_low) * x
end

-- v6.14: trophies of the season that started in July of `season`, from Technical Area if it offers
-- them: honours(season) -> { champions_league, europa_league, conference_league (true/false),
-- cup (number of domestic cups) }. Without it there are no trophy bonuses.
local function honours_bonus(season)
    local ta = sider_ctx and ((sider_ctx.fl27 and sider_ctx.fl27.ta) or sider_ctx.technical_area)
    local h = ta and ta.honours and ta.honours(season)
    if type(h) ~= "table" then return 0, nil end
    local b, names = 0, {}
    if h.champions_league then b = b + CFG.bonus_cl names[#names + 1] = "Champions League" end
    if h.europa_league then b = b + CFG.bonus_el names[#names + 1] = "Europa League" end
    if h.conference_league then b = b + CFG.bonus_ecl names[#names + 1] = "Conference League" end
    local cups = tonumber(h.cup) or (h.cup and 1) or 0
    if cups > 0 then b = b + CFG.bonus_cup * cups names[#names + 1] = cups .. " domestic cup" .. (cups > 1 and "s" or "") end
    return b, (#names > 0) and table.concat(names, ", ") or nil
end

local function verdict(cx, y, rec, teams)
    local human = held_club(cx)
    local out = {}
    local function say(fmt, ...) out[#out + 1] = string.format(fmt, ...) end
    say("season %d-%d, club %s (id %d)", y - 1, y, rec.name, floor(rec.human / 16384))
    if human ~= rec.human then
        say("you no longer manage %s (sacked or moved): no grant", rec.name)
        return out, 0, 0
    end
    local now = teams[human]
    local promoted = SECOND[rec.league] and now and not SECOND[now.league] and now.league ~= 0xFFFF
    local relegated = not SECOND[rec.league] and now and SECOND[now.league]
    local exp_pos = rec.expected or rec.expected_late
    say("league %d: finished %d of %d (%d pts, played %d); expected %d%s", rec.league, rec.pos, rec.n, rec.pts, rec.played,
        exp_pos, rec.expected and "" or " (worked out in June: no start-of-season record)")
    local hb, hnames = honours_bonus(y - 1)
    if hnames then say("trophies: %s (+%.2f)", hnames, hb) end
    local mult, places = multiplier(exp_pos, rec.pos, rec.n, rec.pos == 1, promoted, relegated, hb)
    say("places vs expected (20-club scale): %+.1f%s%s%s -> multiplier %.2f", places, rec.pos == 1 and ", champions" or "",
        promoted and ", promoted" or "", relegated and ", relegated" or "", mult)
    local lid_now = now and now.league or rec.league
    local bg, how, lf = base_grant(cx, teams, human, rec.league, nil)
    local infl = (1 + CFG.inflation) ^ math.max(0, y - CFG.inflation_base_year)
    bg = bg * infl
    say("base grant %.1fM: tier %s x league factor %.2f x inflation %.3f", bg, how, lf, infl)
    local r = rng(floor(rec.human / 16384) * 7919 + y * 104729)
    local mood = CFG.mood_low + r() * (CFG.mood_high - CFG.mood_low)
    -- v4 randomness: a yearly swing in what the owners can put in, and now and then an event
    local swing = CFG.swing_low + r() * (CFG.swing_high - CFG.swing_low)
    local ev, evname = r(), nil
    if ev < CFG.investment_chance then evname = "new investment from the owners" swing = swing * CFG.investment
    elseif ev < CFG.investment_chance + CFG.austerity_chance then evname = "belt-tightening at the club" swing = swing * CFG.austerity end
    say("owners' money this year x%.2f%s", swing, evname and (" (" .. evname .. ")") or "")
    local budget = (u32(cx + OFF_TRANSFER) or 0) / 10000
    if rec.budget_june and tonumber(rec.budget_june) then
        local d = budget - tonumber(rec.budget_june)
        say("the game itself changed the transfer budget by %+.2fM since %s (should be about 0: no double counting)", d, rec.budget_date or "June")
    end
    local grant
    -- v6.15: a league title pays the league's elite base x title_share, in full (no mood, owners or war
    -- chest), plus the trophy bonuses and anything else in the multiplier as a normal grant
    local title_money = 0
    if rec.pos == 1 then
        local top = CFG.tier_elite * lf * CFG.generosity * infl
        title_money = top * title_share(places)
        say("league title: %.1fM in full (elite base of this league %.1fM x %.2f: the less expected, the more)", title_money, top, title_share(places))
        mult = mult - CFG.expected_pay - ((places > CFG.neutral) and (along(curve_points(PAY_ABOVE), places, false) - CFG.expected_pay) or 0)
        mult = math.max(0, mult)
    end
    if mult >= 0 then
        local chest = 1
        local tier = how:match("^(%a+)") or "major"
        local lo, hi = (CFG["chest_" .. tier .. "_start"] or 1) * bg, (CFG["chest_" .. tier .. "_end"] or 2) * bg
        if budget > lo then chest = 1 - (1 - CFG.chest_floor) * math.min(1, (budget - lo) / (hi - lo)) end
        grant = bg * mult * mood * chest * swing + title_money
        say("board mood x%.2f; budget now %.1fM, war chest factor %.2f (full below %.0fM, 10%% from %.0fM)", mood, budget, chest, lo, hi)
    else
        local cmood = 2 - mood
        grant = math.max(-budget, bg * mult * cmood)
        say("board mood x%.2f on the cut; budget now %.1fM (a cut never goes below zero)", cmood, budget)
    end
    if promoted then
        local nb = (bg / lf) * (LEAGUE[lid_now] or CFG.league_default)
        local pg = nb * CFG.promotion_grant * mood
        say("promotion bonus %.1fM (one base grant of the new league)", pg)
        grant = grant + pg
    end
    -- wage allocation: a share of a positive grant goes to the salary budget; a cut never touches it
    local salary = grant > 0 and grant * CFG.wage_alloc or 0
    grant = grant - salary
    say("TRANSFER BUDGET %+.1fM -> %.1fM; SALARY BUDGET %+.1fM (wage allocation %.0f%% of the grant)", grant,
        math.max(0, budget + grant), salary, CFG.wage_alloc * 100)
    return out, grant, salary
end

-- ---------------------------------------------------------------------------------------------

local SEASON = "fl27_budget_season.txt"
local frames, last_day = 0, nil
local hunting = true   -- v6.9: no valid club seen for today yet: look every frame
local last_np          -- v6.10: player count at the previous 120-frame tick

-- ---------------------------------------------------------------------------------------------
-- Sider overlay page: the three settings that matter, changed with PageUp/PageDown (pick) and
-- Home/End (change), saved straight to fl27_budget.ini

local function set_ini(key, value)
    local f = io.open(path("fl27_budget.ini"), "r")
    if not f then return end
    local text = f:read("*a")
    f:close()
    local nl = text:find("\r\n") and "\r\n" or "\n"
    local out, done = {}, false
    for line in (text:gsub("\r\n", "\n") .. (text:sub(-1) == "\n" and "" or "\n")):gmatch("([^\n]*)\n") do
        if not done and line:match("^%s*" .. key .. "%s*=") then
            out[#out + 1] = key .. " = " .. value
            done = true
        else
            out[#out + 1] = line
        end
    end
    if not done then out[#out + 1] = key .. " = " .. value end
    f = io.open(path("fl27_budget.ini"), "w")
    if f then f:write(table.concat(out, nl), nl) f:close() end
end

local GEN = { { 0.75, "Strict" }, { 1.0, "Normal" }, { 1.25, "Generous" } }
local SAL = { -1, 0.05, 0.10, 0.15, 0.20, 0.25 }   -- -1 = off
local sel = 1
local info = { verdict = nil, expect = nil }

local function index_of(list, v, f)
    for i, x in ipairs(list) do if math.abs((f and f(x) or x) - v) < 1e-6 then return i end end
    return 1
end

function m.key_down(ctx, vkey)
    if vkey == 0x21 then sel = (sel + 1) % 3 + 1 return end          -- PageUp: previous item
    if vkey == 0x22 then sel = sel % 3 + 1 return end                -- PageDown: next item
    if vkey ~= 0x24 and vkey ~= 0x23 then return end                 -- Home / End
    local step = (vkey == 0x23) and 1 or -1
    if sel == 1 then
        CFG.write = not CFG.write
        set_ini("write", CFG.write and "yes" or "no")
    elseif sel == 2 then
        local i = index_of(GEN, CFG.generosity, function(x) return x[1] end)
        i = math.max(1, math.min(#GEN, i + step))
        CFG.generosity = GEN[i][1]
        set_ini("generosity", string.format("%.2f", CFG.generosity))
    else
        local i = index_of(SAL, CFG.wage_cap and CFG.wage_room or -1)
        i = math.max(1, math.min(#SAL, i + step))
        CFG.wage_cap = SAL[i] >= 0
        if CFG.wage_cap then CFG.wage_room = SAL[i] end
        set_ini("wage_cap", CFG.wage_cap and "yes" or "no")
        set_ini("wage_room", string.format("%.2f", CFG.wage_room))
    end
    journal("budget: overlay set write=%s generosity=%.2f wage_cap=%s wage_room=%.2f", tostring(CFG.write), CFG.generosity, tostring(CFG.wage_cap), CFG.wage_room)
end

function m.overlay_on(ctx)
    local g = GEN[index_of(GEN, CFG.generosity, function(x) return x[1] end)]
    local items = {
        string.format("Write the July grant into the game: %s", CFG.write and "ON" or "OFF (report only)"),
        string.format("Board generosity: %s (x%.2f)", g[2], g[1]),
        CFG.wage_cap and string.format("Wage room above your wage bill (checked 1 Jan and 1 Jul): %d%%", floor(CFG.wage_room * 100 + 0.5))
            or "Wage room above your wage bill: OFF (the game's income raises it freely)",
    }
    local out = { "FL27 board budget   PageUp/PageDown: pick   Home/End: change" }
    for i, t in ipairs(items) do out[#out + 1] = (i == sel and "> " or "   ") .. t end
    if info.expect then out[#out + 1] = info.expect end
    if info.verdict then out[#out + 1] = info.verdict end
    return table.concat(out, "\n")
end

-- test commands (modules\fl27_budget_cmd.txt)
-- every player of the human club with his salary (+0x15C), read only
local function log_wages(cx, human)
    local np = u32(cx + OFF_PLAYER_COUNT)
    if not np or not human then journal("budget: wages: no players or no club") return end
    local rows, total = {}, 0
    local off = 0
    while off < np do
        local n = math.min(2048, np - off)
        local chunk = rd(cx + off * S, n * S)
        if not chunk then journal("budget: wages: player table not readable") return end
        for i = 0, n - 1 do
            local r = chunk:sub(i * S + 1, (i + 1) * S)
            if u32s(r, 0x12C) == human and u32s(r, 0x30) ~= 0 then
                local sal = u32s(r, 0x15C)
                total = total + sal
                rows[#rows + 1] = { id = u32s(r, 0x30), name = r:sub(0x39, 0x39 + 60):match("^[^%z]*"), sal = sal }
            end
        end
        off = off + n
    end
    table.sort(rows, function(a, b) return a.sal > b.sal end)
    journal("budget: wages: transfer %.2fM, salary +0x16ECC08 %.2fM, +0x16ECC10 %.2fM (raw %d / %d)",
        (u32(cx + OFF_TRANSFER) or 0) / 10000, (u32(cx + OFF_SALARY_RAW) or 0) / 10000, (u32(cx + OFF_SALARY_SHOWN) or 0) / 10000,
        u32(cx + OFF_SALARY_RAW) or -1, u32(cx + OFF_SALARY_SHOWN) or -1)
    for _, p in ipairs(rows) do journal("budget: wages:   %-28s id %-7d salary raw %-9d = %.3fM if 100 EUR units", p.name, p.id, p.sal, p.sal / 10000) end
    journal("budget: wages: %d players, total raw %d = %.2fM if 100 EUR units", #rows, total, total / 10000)
end

-- the human club's salary total (+0x15C, annual, 100 EUR) and player count, read only
local function squad_wages(cx, human)
    local np = u32(cx + OFF_PLAYER_COUNT)
    if not np or not human then return nil end
    local total, count, off = 0, 0, 0
    while off < np do
        local n = math.min(2048, np - off)
        local chunk = rd(cx + off * S, n * S)
        if not chunk then return nil end
        for i = 0, n - 1 do
            local o = i * S
            if u32s(chunk, o + 0x12C) == human and u32s(chunk, o + 0x30) ~= 0 then
                total = total + u32s(chunk, o + 0x15C)
                count = count + 1
            end
        end
        off = off + n
    end
    return total, count
end

-- daily budget watch: a line whenever the transfer budget, the wage ceiling, the other salary field
-- or the squad's salary total differs from the last day seen (read only)
local watch, watch_cx = nil, nil
local function budget_now(cx)
    local human = held_club(cx)
    local w, c = squad_wages(cx, human)
    local now = { u32(cx + OFF_TRANSFER), u32(cx + OFF_SALARY_RAW), u32(cx + OFF_SALARY_SHOWN), w, c, human }
    if not now[1] or not now[2] or not now[3] or not now[4] then return nil end
    if now[3] >= 2147483648 then now[3] = now[3] - 4294967296 end   -- signed (it goes below 0)
    return now
end
local function fmt_budget(b)
    return string.format("transfer %.2fM, wage ceiling %.2fM, squad salaries %.2fM (%d players), salary budget on screen %.2fM (weekly %.0f EUR), other field %.2fM",
        b[1] / 10000, b[2] / 10000, b[4] / 10000, b[5], (b[2] - b[4]) / 10000, (b[2] - b[4]) * 100 / 52, b[3] / 10000)
end
local function watch_budgets(cx, y, mo, d)
    local now = budget_now(cx)
    if not now then return end
    -- v6.7: right after a load the human club reads 0xFFFFFFFF until the first ML day; wait for it
    if not now[6] or now[6] == NO_CLUB then return end
    if not watch or cx ~= watch_cx or now[6] ~= watch[6] then
        journal("budget: watch %04d-%02d-%02d session baseline (club %d): %s", y, mo, d, floor((now[6] or 0) / 16384), fmt_budget(now))
    elseif watch[1] ~= now[1] or watch[2] ~= now[2] or watch[3] ~= now[3] or watch[4] ~= now[4] then
        journal("budget: watch %04d-%02d-%02d: transfer %+.2fM, wage ceiling %+.2fM, squad salaries %+.2fM (%+d players), other field %+.2fM -> %s",
            y, mo, d, (now[1] - watch[1]) / 10000, (now[2] - watch[2]) / 10000, (now[4] - watch[4]) / 10000, now[5] - watch[5],
            (now[3] - watch[3]) / 10000, fmt_budget(now))
    end
    watch, watch_cx = now, cx
end

-- wage ceiling cap (v6): once in January and once in July, the ceiling is cut back to the club's
-- wage bill when first seen x (base grant now / base grant then) x (1 + wage_room)
local function cap_wages(cx, y, mo, d, teams, human)
    local hid = floor(human / 16384)
    local fname = string.format("fl27_budget_wages_%d.txt", hid)
    local rec = read_kv(fname) or {}
    local period = string.format("%04d-%02d", y, mo)
    if rec.last == period then return end
    local me = teams[human]
    if not me or me.league == 0xFFFF then return end
    local w = squad_wages(cx, human)
    local ceiling = u32(cx + OFF_SALARY_RAW)
    if not w or not ceiling then return end
    local bg, how = base_grant(cx, teams, human, me.league, nil)
    bg = bg / CFG.generosity
    if not rec.ref or not rec.ref_bg then
        rec.ref, rec.ref_bg, rec.since = w, bg, period
        journal("budget: wages: %s's wage bill %.2fM recorded as the reference (base grant %.1fM, %s)", me.name, w / 10000, bg, how)
    end
    -- v6.1: the base moves only in July, and at most wage_step a season
    local raw = rec.ref * (bg / rec.ref_bg)
    -- first time (or a v6 file without a base): start from the wage bill when first seen
    local base = rec.base or ((rec.since == period) and raw or rec.ref)
    -- July, or a v6 file without a base (its July 2028 cap ran before v6.1): one step toward raw
    if (mo == 7 or not rec.base) and rec.since ~= period then
        base = math.max(base * (1 - CFG.wage_step), math.min(base * (1 + CFG.wage_step), raw))
    end
    if base ~= rec.base then
        journal("budget: wages %04d-%02d-%02d: wage base %.2fM (wage bill reference %.2fM x base grant %.1fM/%.1fM = %.2fM, %s%s)",
            y, mo, d, base / 10000, rec.ref / 10000, bg, rec.ref_bg, raw / 10000, how,
            rec.base and string.format(", at most %.0f%% from last season's %.2fM", CFG.wage_step * 100, rec.base / 10000) or "")
    end
    rec.base = floor(base + 0.5)
    local target = floor(rec.base * (1 + CFG.wage_room) + 0.5)
    -- v6.12: the transfer module (v84) takes our share of loaned-out players' salaries off the
    -- ceiling until they return; keep that charge (100 EUR a year, 0 without loans or module)
    local tr = sider_ctx and sider_ctx.fl27 and sider_ctx.fl27.transfers
    local charge = tr and tr.loan_wage_charge and tonumber(tr.loan_wage_charge()) or 0
    if charge > 0 then
        journal("budget: wages %04d-%02d-%02d: loans out: %.2fM of our share charged by the transfer module, kept off the target", y, mo, d, charge / 10000)
        target = math.max(target - charge, 0)
    end
    -- v6.16 (transfer module v107): wages still owed to released players until their old contracts
    -- end, EUR a year (the transfer module no longer re-applies them at the season start)
    local rc = tr and tr.release_charges and tr.release_charges()
    local rel = rc and tonumber(rc.total_per_year) or 0
    if rel > 0 then
        rel = floor(rel / 100 + 0.5)
        journal("budget: wages %04d-%02d-%02d: released players: %.2fM a year still owed, kept off the target", y, mo, d, rel / 10000)
        target = math.max(target - rel, 0)
    end
    local new = math.max(target, w)
    if ceiling > new then
        if put_u32(cx + OFF_SALARY_RAW, new) then
            journal("budget: wages %04d-%02d-%02d: wage ceiling %.2fM -> %.2fM (target %.2fM = wage base %.2fM x %.2f; squad salaries %.2fM; salary budget on screen %.2fM, weekly %.0f EUR)",
                y, mo, d, ceiling / 10000, new / 10000, target / 10000, rec.base / 10000, 1 + CFG.wage_room, w / 10000,
                (new - w) / 10000, (new - w) * 100 / 52)
            local b = budget_now(cx)
            if b then watch, watch_cx = b, cx end
        end
    else
        journal("budget: wages %04d-%02d-%02d: wage ceiling %.2fM is within the target %.2fM, left alone (squad salaries %.2fM)",
            y, mo, d, ceiling / 10000, target / 10000, w / 10000)
    end
    rec.last = period
    write_kv(fname, rec, { "ref", "ref_bg", "base", "since", "last" })
end

local function commands(cx)
    local f = io.open(path("fl27_budget_cmd.txt"), "r")
    if not f then return end
    local text = f:read("*a")
    f:close()
    if not text or not text:find("%S") then return end
    f = io.open(path("fl27_budget_cmd.txt"), "w")
    if f then f:close() end
    for line in text:gmatch("[^\r\n]+") do
        local cmd = line:match("^%s*(.-)%s*$")
        if cmd == "wages" then
            log_wages(cx, held_club(cx))
        elseif cmd == "show" then
            journal("budget: transfer %.2fM, salary %.2fM (shown field +0x16ECC10 %.2fM)", (u32(cx + OFF_TRANSFER) or 0) / 10000,
                (u32(cx + OFF_SALARY_RAW) or 0) / 10000, (u32(cx + OFF_SALARY_SHOWN) or 0) / 10000)
        else
            local which, amt = cmd:match("^add|(%a+)|([%-%d%.]+)$")
            amt = tonumber(amt or "")
            local addr = which == "transfer" and cx + OFF_TRANSFER or which == "salary" and cx + OFF_SALARY_RAW or nil
            if addr and amt then
                local a, b = add_million(addr, amt)
                if a then journal("budget: test %s budget %.2fM -> %.2fM", which, a, b) else journal("budget: test %s: not readable", which) end
            elseif cmd ~= "" then
                journal("budget: unknown command %q (show, wages, add|transfer|<M>, add|salary|<M>)", cmd)
            end
        end
    end
end

function m.display_frame(ctx)
    frames = frames + 1
    local tick = frames % 120 == 0
    if not tick and not hunting then return end
    local cx, y, mo, d = find_context()
    if not cx then return end
    if tick then commands(cx) end
    local today = y * 10000 + mo * 100 + d
    -- v6.8/v6.9: the day counts only once the club is known; until then look every frame, as the
    -- field is valid only for a moment after a load (see club_now)
    local human = club_now(cx, y, mo, d)
    if not human then hunting = true return end
    hunting = false
    -- v6.10: during a load the club is readable before the save's player table is in place (24 Nov:
    -- 47,939 database players, then 47,432 a second later); the day's work waits for two ticks with
    -- the same player count
    if not tick then return end
    local np = u32(cx + OFF_PLAYER_COUNT)
    if np ~= last_np then last_np = np return end
    -- v6.13: after a job change the same day counts again for the new club
    if today == last_day and (not watch or watch[6] == human) then return end
    last_day = today
    watch_budgets(cx, y, mo, d)
    local hid = floor(human / 16384)
    local teams = read_teams(cx)
    if not teams then return end
    local start = (mo >= 7) and y or (y - 1)
    local exn = read_kv(string.format("fl27_budget_expect_%d_%d.txt", hid, start))
    if exn and exn.expected then
        info.expect = string.format("This season: %s expected to finish %s of %s", teams[human] and teams[human].name or "your club", exn.expected, exn.n)
    end
    local rf = io.open(path(string.format("fl27_budget_report_%d_%d.txt", start, hid)), "r")
    if rf then
        local last
        for l in rf:lines() do if l:find("^TRANSFER BUDGET") then last = l end end
        rf:close()
        if last then info.verdict = string.format("Board verdict %d: %s", start, last:match("^(.-);%s*SALARY") and last:gsub(" %(wage room.-%)", "") or last) end
    end

    -- the season's expectation, once, when the season is first seen before June
    local ename = string.format("fl27_budget_expect_%d_%d.txt", hid, start)
    if mo ~= 6 and not read_kv(ename) then
        local rank, n, mine = expectation(cx, teams, human)
        if rank then
            write_kv(ename, { expected = rank, n = n, xi = string.format("%.1f", mine), date = string.format("%04d-%02d-%02d", y, mo, d) },
                     { "expected", "n", "xi", "date" })
            journal("budget: %d-%d expectation for %s: %d of %d (best-11 average %.1f)", start, start + 1, teams[human].name, rank, n, mine)
        end
    end

    -- May and June: the latest table position
    if mo == 5 or mo == 6 then
        local me = teams[human]
        if me and me.league ~= 0xFFFF then
            local rows = table_of(teams, me.league)
            local pos = 0
            for i, t in ipairs(rows) do if t.ident == human then pos = i end end
            local ex = read_kv(ename)
            local rec = { year = y, month = mo, human = human, name = me.name, league = me.league, n = #rows, pos = pos,
                          pts = me.pts, played = me.played, expected = ex and ex.expected or "",
                          budget_june = string.format("%.2f", (u32(cx + OFF_TRANSFER) or 0) / 10000),
                          budget_date = string.format("%04d-%02d-%02d", y, mo, d) }
            if not (ex and ex.expected) and mo == 6 then
                local rank = expectation(cx, teams, human)
                rec.expected_late = rank
            end
            write_kv(SEASON, rec, { "year", "month", "human", "name", "league", "n", "pos", "pts", "played", "expected", "expected_late",
                                    "budget_june", "budget_date" })
        end
    end

    -- January and July: cap the wage ceiling (v6)
    if (mo == 1 or mo == 7) and CFG.write and CFG.wage_cap then cap_wages(cx, y, mo, d, teams, human) end

    -- July: the verdict on the season that just ended
    if mo == 7 then
        local rec = read_kv(SEASON)
        if rec and rec.year == y and rec.month == 6 then
            local rname = string.format("fl27_budget_report_%d_%d.txt", y, floor(rec.human / 16384))
            local f = io.open(path(rname), "r")
            if f then f:close() return end
            if rec.expected == "" then rec.expected = nil end
            if not rec.expected and not rec.expected_late then journal("budget: no expectation for %d, skipped", y) return end
            local lines, grant, salary = verdict(cx, y, rec, teams)
            if CFG.write and human == rec.human then
                local a1, b1 = add_million(cx + OFF_TRANSFER, grant)
                local a2, b2 = 0, 0
                if salary ~= 0 then a2, b2 = add_million(cx + OFF_SALARY_RAW, salary) end
                -- the watch baseline moves past our own write, so later watch lines are the game's
                local b = budget_now(cx)
                if b then watch, watch_cx = b, cx journal("budget: watch %04d-%02d-%02d module wrote its July grant: %s", y, mo, d, fmt_budget(b)) end
                if a1 then
                    lines[#lines + 1] = string.format("WRITTEN: transfer budget %.1fM -> %.1fM%s", a1, b1,
                        salary ~= 0 and a2 and string.format(", salary budget %.1fM -> %.1fM", a2, b2) or "")
                else
                    lines[#lines + 1] = "NOT WRITTEN: the budget could not be read"
                end
            end
            f = io.open(path(rname), "w")
            if f then
                f:write(CFG.write and "# fl27_budget v6.2 report (the grant below was added to your budgets)\n"
                        or "# fl27_budget v6.2 report, write = no (nothing was changed in the game)\n")
                for _, l in ipairs(lines) do f:write(l, "\n") end
                f:close()
            end
            for _, l in ipairs(lines) do journal("budget: %s", l) end
        end
    end
end

-- v6.7: in-memory interface for the Manager Overlay (ctx.fl27.budget), no behaviour change.
-- status() reads only; set() uses the same settings and writes as the overlay keys and the
-- command file.
local API = { version = "6.16" }
function API.status()
    local cx, y, mo, d = find_context()
    local human = cx and club_now(cx, y, mo, d)
    local found = human and true or false
    local now = (found and watch and watch_cx == cx and watch[6] == human) and watch or nil
    -- figures come from the daily watch (no player scan per frame); nil until the first ML day
    local g = GEN[index_of(GEN, CFG.generosity, function(x) return x[1] end)]
    return {
        career_found = found,
        club = found and floor(human / 16384) or nil,
        transfer_budget = now and now[1] / 10000 or nil,          -- M EUR
        wage_ceiling = now and now[2] / 10000 or nil,             -- M EUR a year
        squad_salaries = now and now[4] / 10000 or nil,           -- M EUR a year
        salary_budget_weekly = now and (now[2] - now[4]) * 100 / 52 or nil,   -- EUR, as on screen
        expectation = info.expect,
        last_verdict = info.verdict,
        generosity = CFG.generosity, generosity_name = g and g[2],
        wage_room = CFG.wage_cap and CFG.wage_room or false,      -- false = off
        grant = CFG.write,
    }
end
-- v6.14: the rules as numbers, for Technical Area's letters and money map
function API.rules()
    local leagues = {}
    for k, v in pairs(LEAGUE) do leagues[k] = v end
    local second = {}
    for k in pairs(SECOND) do second[#second + 1] = k end
    table.sort(second)
    local chest = {}
    for _, t in ipairs(TIER_ORDER) do chest[t] = { start = CFG["chest_" .. t .. "_start"], ["end"] = CFG["chest_" .. t .. "_end"] } end
    return {
        version = API.version,
        base_grant = { elite = CFG.tier_elite, major = CFG.tier_major, minor = CFG.tier_minor, lower = CFG.tier_lower, small = CFG.tier_small },
        base_grant_note = "M EUR a season, x league factor x generosity; tier from the 5 most similar squads, else strength bands",
        strength_bands = { elite = CFG.band_elite, major = CFG.band_major, minor = CFG.band_minor, lower = CFG.band_lower },
        league_factor = leagues, league_factor_default = CFG.league_default, second_divisions = second,
        places_note = "(expected - finish) x 20 / league size",
        neutral = CFG.neutral, expected_pay = CFG.expected_pay,
        above = curve_points(PAY_ABOVE), below = curve_points(PAY_BELOW), cut_max = CFG.cut_max,
        curve_note = "lists of {places, multiplier}, straight lines between; above the last point stays; below the last slope continues to -cut_max",
        title = { low = CFG.title_low, full_places = CFG.title_full_places,
                  note = "league title: the league's elite base x (low rising to 1.00 at full_places above expected), paid in full; bonuses on top" },
        bonus = { champions_league = CFG.bonus_cl, europa_league = CFG.bonus_el, conference_league = CFG.bonus_ecl, cup = CFG.bonus_cup },
        promotion_bonus = CFG.promotion_bonus, promotion_grant = CFG.promotion_grant, relegation_cut = CFG.relegation_cut, cap = CFG.cap,
        mood = { low = CFG.mood_low, high = CFG.mood_high, note = "grants x mood; cuts x (2 - mood)" },
        owners = { low = CFG.swing_low, high = CFG.swing_high, investment_chance = CFG.investment_chance, investment = CFG.investment,
                   austerity_chance = CFG.austerity_chance, austerity = CFG.austerity },
        war_chest = chest, war_chest_floor = CFG.chest_floor,
        war_chest_note = "grant full while the transfer budget is below start x base, falling to floor at end x base",
        generosity = CFG.generosity, inflation = CFG.inflation,
        wage = { cap = CFG.wage_cap, room = CFG.wage_room, step = CFG.wage_step, alloc = CFG.wage_alloc,
                 note = "1 Jan and 1 Jul: ceiling capped at wage base x (1 + room) minus the transfer module's loan charge, never below squad salaries; base moves at most step a season, in July" },
        grant_note = "1 July: base x multiplier x mood x owners x war chest, added to the transfer budget; a cut never takes it below 0",
    }
end

function API.set(key, value)
    if key == "generosity" then
        local v = tonumber(value)
        local i = v and index_of(GEN, v, function(x) return x[1] end)
        if not (i and GEN[i][1] == v) then return false, "generosity must be 0.75, 1.0 or 1.25" end
        CFG.generosity = v
        set_ini("generosity", string.format("%.2f", v))
    elseif key == "wage_room" then
        if value == false or value == "off" or value == -1 then
            CFG.wage_cap = false
        else
            local v = tonumber(value)
            local ok = false
            for _, x in ipairs(SAL) do if v and x >= 0 and math.abs(x - v) < 1e-6 then ok = true end end
            if not ok then return false, "wage_room must be off, 0.05, 0.10, 0.15, 0.20 or 0.25" end
            CFG.wage_cap, CFG.wage_room = true, v
        end
        set_ini("wage_cap", CFG.wage_cap and "yes" or "no")
        set_ini("wage_room", string.format("%.2f", CFG.wage_room))
    elseif key == "grant" then
        if type(value) ~= "boolean" then return false, "grant must be true or false" end
        CFG.write = value
        set_ini("write", value and "yes" or "no")
    elseif key == "add_transfer" or key == "add_salary" then
        local amt = tonumber(value)
        if not amt then return false, "amount must be a number (M EUR)" end
        local cx, y, mo, d = find_context()
        if not cx then return false, "no career loaded" end
        local human = club_now(cx, y, mo, d)
        if not human then return false, "your club is not known yet (advance one ML day)" end
        local a, b = add_million(cx + (key == "add_transfer" and OFF_TRANSFER or OFF_SALARY_RAW), amt)
        if not a then return false, "budget field not readable" end
        journal("budget: manager overlay %s %+.2fM: %.2fM -> %.2fM", key, amt, a, b)
        return true
    else
        return false, "unknown key " .. tostring(key)
    end
    journal("budget: manager overlay set %s: write=%s generosity=%.2f wage_cap=%s wage_room=%.2f", key, tostring(CFG.write), CFG.generosity, tostring(CFG.wage_cap), CFG.wage_room)
    return true
end

function m.init(ctx)
    sider_dir = ctx.sider_dir
    read_settings()
    if not CFG.enabled then journal("budget: disabled in the ini") return end
    base = num(memory.get_process_info().base)
    ctx.register("display_frame", m.display_frame)
    ctx.register("key_down", m.key_down)
    ctx.register("overlay_on", m.overlay_on)
    ctx.fl27 = ctx.fl27 or {}
    ctx.fl27.budget = API
    sider_ctx = ctx
    journal("budget: v6.16 ready (%s)", CFG.write and "grants are written into the game each July" or "write = no: report only")
end

return m

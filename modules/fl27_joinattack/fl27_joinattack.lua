-- fl27_joinattack.lua
-- Master League: keeps every CPU club's "Players to Join Attack" (corners) pointing at its three
-- best aerial players as squads change. The EDIT file sets them once when a career starts; this
-- module re-picks them on career load and whenever the in-game date changes.
--
-- What it reads (offsets from fl27_ai_transfers.lua and the tactics chat, 2026-11-13):
--   ML context = [[exe + 0x3705E10] + 0x48]
--   players: context + i * 0x17C; id u32 at +0x30, registered position +0x07 bits 4-7,
--            heading 7 bits at +0x0C bit 0, jump at +0x19 bit 6, physical contact at +0x15 bit 6
--   teams:   context + OFF_TEAMS + k * 0x690; identity u32 at +0 (team id << 14 | k), name at +4,
--            squad list at +0x14C: 40 x (player index or key u32, player id u32), empty = id 0.
--            A player's place in that list is his squad index.
--   tactics: one 600-byte record per team (NOT 1200: found 2026-11-17, every club's edit-file
--            tactics sit at k * 600 in the save), straight after the 1600-team table (+60 bytes), same
--            order as the teams and the same layout as an EDIT tactics block: kick-off roles of
--            the eleven slots at +4, lineup at +484, takers at +524 (left / right corner = 4th /
--            5th), join attack at +530 (three squad indices, 255 = none).
-- It only ever writes those three bytes, and only when write = 1 in fl27_joinattack.ini.

local m = {}
if not memory or not ffi then return m end

local floor = math.floor
local RVA_MANAGER_GLOBAL, OFF_MANAGER_CONTEXT = 0x3705E10, 0x48
local OFF_DATE, OFF_HUMAN = 0x1642A24, 0x1642A2C
local PLAYER_STRIDE, TEAM_STRIDE, TEAM_CAP = 0x17C, 0x690, 1600
local OFF_SQUAD, TAC_GAP, TAC_STRIDE = 0x14C, 60, 600
local T_ROLES, T_LINEUP, T_TAKERS, T_JOIN = 4, 484, 524, 530
local POS = { "GK", "CB", "LB", "RB", "DMF", "CMF", "LMF", "RMF", "AMF", "LWF", "RWF", "SS", "CF" }

ffi.cdef[[
int IsBadReadPtr(const void *p, size_t n);
]]

local base, sider_dir = nil, nil
local CFG = { enabled = 1, write = 0, log_changes = 15, verbose = 0 }
local last_key = nil
local frames = 0

local function num(p) return tonumber(memory.unpack("u64", memory.pack("u64", p))) end
local function rd(addr, n)
    if addr < 0x10000 or ffi.C.IsBadReadPtr(ffi.cast("void *", addr), n) ~= 0 then return nil end
    return memory.read(addr, n)
end
local function u64(a) local s = rd(a, 8) return s and tonumber(memory.unpack("u64", s)) end
local function u32(a) local s = rd(a, 4) return s and memory.unpack("u32", s) end
local function s32(s, off)   -- u32 at a 0-based offset of a string
    local a, b, c, d = s:byte(off + 1, off + 4)
    return a + b * 256 + c * 65536 + d * 16777216
end
local function bits7(s, off, start)
    local v = s:byte(off + 1) + (s:byte(off + 2) or 0) * 256
    return floor(v / 2 ^ start) % 128
end
-- plain copy: Sider's memory.write changes page protection, which the game's heap does not survive
local function poke(addr, bytes) ffi.copy(ffi.cast("uint8_t *", addr), bytes, #bytes) end

local function journal(fmt, ...)
    local s = string.format(fmt, ...)
    log("joinattack: " .. s)
    local f = io.open(sider_dir .. "modules\\fl27_joinattack.log", "a")
    if f then f:write(os.date("%Y-%m-%d %H:%M:%S "), s, "\n") f:close() end
end

local function read_settings()
    local f = io.open(sider_dir .. "modules\\fl27_joinattack.ini", "r")
    if not f then return end
    for line in f:lines() do
        local k, v = line:match("^%s*([%w_]+)%s*=%s*(%d+)")
        if k and CFG[k] ~= nil then CFG[k] = tonumber(v) end
    end
    f:close()
end

local function find_context()
    local mgr = u64(base + RVA_MANAGER_GLOBAL)
    if not mgr or mgr < 0x10000 then return nil end
    local cx = u64(mgr + OFF_MANAGER_CONTEXT)
    if not cx or cx < 0x10000 then return nil end
    local d = rd(cx + OFF_DATE, 4)
    if not d then return nil end
    local y = memory.unpack("u16", d:sub(1, 2))
    if y < 2020 or y > 2070 then return nil end
    return cx, y, d:byte(3), d:byte(4)
end

-- the Carabao Cup bundle moves the team table and the counts
local function layout(cx)
    local function sane(pc, tc)
        local p, t = u32(cx + pc), u32(cx + tc)
        if p and t and p > 1000 and p < 70000 and t > 100 and t < TEAM_CAP then return p, t end
    end
    local p, t = sane(0xD0BCE8, 0xD0BCEC)
    if p then return p, t, 0xADF4BC, "stock" end
    p, t = sane(0x3B2087C, 0x3B20880)
    if p then return p, t, 0x1877070, "carabao" end
end

local function run(cx, y, mo, d)
    local t0 = os.clock()
    read_settings()
    local pc, tc, off_teams, lname = layout(cx)
    if not pc then journal("no known table layout, nothing done") return end
    local tac0 = cx + off_teams + TEAM_CAP * TEAM_STRIDE + TAC_GAP

    -- player id -> table index
    local byid, CH = {}, 512
    for i0 = 0, pc - 1, CH do
        local cnt = math.min(CH, pc - i0)
        local s = rd(cx + i0 * PLAYER_STRIDE, cnt * PLAYER_STRIDE)
        if not s then journal("player table not readable at %d, nothing done", i0) return end
        for j = 0, cnt - 1 do byid[s32(s, j * PLAYER_STRIDE + 0x30)] = i0 + j end
    end

    local human = u32(cx + OFF_HUMAN) or 0
    local human_team = floor(human / 16384)
    local plans, teams_ok, keeper_ok, skipped, stale_n = {}, 0, 0, 0, 0
    local clubs = {}   -- every decoded club, for the verbose report

    for k = 0, tc - 1 do
        local tr = rd(cx + off_teams + k * TEAM_STRIDE, OFF_SQUAD + 320)
        local tac = rd(tac0 + k * TAC_STRIDE, 540)
        if tr and tac then
            local ident = s32(tr, 0)
            -- squad list
            local squad, n, good = {}, 0, true
            for j = 0, 39 do
                local a, b = s32(tr, OFF_SQUAD + 8 * j), s32(tr, OFF_SQUAD + 8 * j + 4)
                if b == 0 then break end
                local idx = byid[b]
                if not idx then good = false break end
                n = n + 1
                squad[n] = idx
            end
            -- the record must look like a tactics block: keeper first, known roles
            if good and n >= 11 and tac:byte(T_ROLES + 1) == 0 then
                for s = 1, 10 do if tac:byte(T_ROLES + 1 + s) > 12 then good = false end end
            else
                good = false
            end
            if good then
                teams_ok = teams_ok + 1
                local taker = {}
                taker[tac:byte(T_TAKERS + 4)] = true
                taker[tac:byte(T_TAKERS + 5)] = true
                local cand, others, inxi = {}, {}, {}
                local function rate(si)   -- si = 0-based squad index
                    local r = rd(cx + squad[si + 1] * PLAYER_STRIDE, 0x1C)
                    if not r then return nil end
                    local pos = floor(r:byte(0x07 + 1) / 16)
                    return 0.45 * bits7(r, 0x0C, 0) + 0.35 * bits7(r, 0x19, 6) + 0.20 * bits7(r, 0x15, 6), pos
                end
                -- a lineup is stale when it points past the squad, repeats a player or has no keeper in goal
                -- (squad lists close up when players leave, the saved lineup does not follow)
                local stale = false
                for s = 0, 10 do
                    local si = tac:byte(T_LINEUP + 1 + s)
                    if si >= n or inxi[si] then stale = true break end
                    inxi[si] = true
                end
                local _, pos0 = rate(tac:byte(T_LINEUP + 1) < n and tac:byte(T_LINEUP + 1) or 0)
                if pos0 == 0 then keeper_ok = keeper_ok + 1 else stale = true end
                if stale then
                    -- pick from the whole squad: registered centre-backs first, never a goalkeeper
                    stale_n = stale_n + 1
                    for si = 0, n - 1 do
                        local sc, pos = rate(si)
                        if sc and pos ~= 0 then
                            if pos == 1 then cand[#cand + 1] = { si, sc } else others[#others + 1] = { si, sc } end
                        end
                    end
                else
                    for s = 1, 10 do
                        local si, role = tac:byte(T_LINEUP + 1 + s), tac:byte(T_ROLES + 1 + s)
                        local sc, pos = rate(si)
                        if sc and pos ~= 0 and not taker[si] then
                            -- CB, LB, RB, DMF, CMF: the players who would otherwise stay back
                            if role >= 1 and role <= 5 then cand[#cand + 1] = { si, sc }
                            else others[#others + 1] = { si, sc } end
                        end
                    end
                end
                local function best(a, b) return a[2] > b[2] end
                table.sort(cand, best)
                table.sort(others, best)
                for i = 1, #others do cand[#cand + 1] = others[i] end
                local old = tac:sub(T_JOIN + 1, T_JOIN + 3)
                local club = { name = tr:sub(5, 5 + 45):match("^[^%z]*"), squad = squad, now = old, stale = stale,
                               human = floor(ident / 16384) == human_team }
                clubs[#clubs + 1] = club
                if #cand >= 3 and not club.human then
                    local new = string.char(cand[1][1], cand[2][1], cand[3][1])
                    if new ~= old then
                        plans[#plans + 1] = { k = k, old = old, new = new, squad = squad, n = n, name = club.name }
                        club.now, club.changed = new, true
                    end
                end
            else
                skipped = skipped + 1
            end
        end
    end

    -- do nothing unless the tables clearly are what we think they are
    -- With the right layout nearly every club has a valid lineup with a keeper in goal (729 of 731 in
    -- every save checked). The wrong 1200-byte stride used until 2026-11-17 reached 83 to 92 percent, so
    -- demand 97 and stop below it.
    if teams_ok < tc * 0.97 or teams_ok - stale_n < teams_ok * 0.97 then
        journal("%04d-%02d-%02d layout %s: tables do not check out (%d of %d clubs decode, %d with a valid lineup), nothing written",
            y, mo, d, lname, teams_ok, tc, teams_ok - stale_n)
        return
    end

    local function pname(squad, si)
        if si == 255 or not squad[si + 1] then return si == 255 and "none" or ("#" .. si) end
        local r = rd(cx + squad[si + 1] * PLAYER_STRIDE + 0x38, 46)
        return r and r:match("^[^%z]*") or "?"
    end
    local written = 0
    for i = 1, #plans do
        local p = plans[i]
        if CFG.write == 1 then
            poke(tac0 + p.k * TAC_STRIDE + T_JOIN, p.new)
            written = written + 1
        end
        if i <= CFG.log_changes then
            journal("  %s: %s, %s, %s  ->  %s, %s, %s", p.name,
                pname(p.squad, p.old:byte(1)), pname(p.squad, p.old:byte(2)), pname(p.squad, p.old:byte(3)),
                pname(p.squad, p.new:byte(1)), pname(p.squad, p.new:byte(2)), pname(p.squad, p.new:byte(3)))
        end
    end
    if CFG.verbose == 1 then
        -- test aid: who is set to come up at corners for every club right now (file is rewritten on each run)
        local f = io.open(sider_dir .. "modules\\fl27_joinattack_clubs.txt", "w")
        for i = 1, #clubs do
            local c = clubs[i]
            local line = string.format("%s: %s, %s, %s%s%s%s", c.name,
                pname(c.squad, c.now:byte(1)), pname(c.squad, c.now:byte(2)), pname(c.squad, c.now:byte(3)),
                c.human and "   [your club, never touched]" or "",
                c.changed and (CFG.write == 1 and "   [changed this run]" or "   [would change, dry run]") or "",
                (c.stale and not c.human) and "   [stored lineup out of date, picked from squad]" or "")
            if f then
                if i == 1 then f:write(string.format("In-game date %04d-%02d-%02d, written %s\n", y, mo, d, os.date("%Y-%m-%d %H:%M:%S"))) end
                f:write(line, "\n")
            end
            if c.human then journal("  your club -> %s", line) end
        end
        if f then f:close() end
    end
    journal("%04d-%02d-%02d layout %s: %d clubs checked (%d skipped, %d with a stale lineup), %d need new players, %d written%s, took %d ms",
        y, mo, d, lname, teams_ok, skipped, stale_n, #plans, written, CFG.write == 1 and "" or " (dry run: write = 0)",
        floor((os.clock() - t0) * 1000))
end

function m.display_frame(ctx)
    frames = frames + 1
    if frames % 120 ~= 0 or CFG.enabled ~= 1 then return end
    local cx, y, mo, d = find_context()
    if not cx then last_key = nil return end
    local key = string.format("%d-%d-%d-%d", cx, y, mo, d)
    if key == last_key then return end
    last_key = key
    run(cx, y, mo, d)
end

function m.init(ctx)
    sider_dir = ctx.sider_dir
    base = num(memory.get_process_info().base)
    read_settings()
    if CFG.enabled ~= 1 then log("joinattack: disabled in the ini") return end
    ctx.register("display_frame", m.display_frame)
    log(string.format("joinattack: ready (write = %d)", CFG.write))
end

return m

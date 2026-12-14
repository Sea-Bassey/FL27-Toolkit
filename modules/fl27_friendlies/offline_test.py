# Offline test: runs fl27_friendlies.lua in LuaJIT (lupa) against an ML dump (and a tour table block dump) in memory.
# usage: python offline_test.py <module.lua> <ML dump> <block dump or -> <command> [<command> ...]
# commands: allstar|<comp>|0 (stub best_players, ignores position) | tours | auto | joindry|<comp>|<team id> | join|<comp>|<team id> | table|<comp>|<team id>|<user ident>
import sys, lupa.luajit21 as lj
mod, dump, blk, cmds = sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4:]
L = lj.LuaRuntime(unpack_returned_tuples=True)
L.execute(r'''
ffi = require("ffi")
log = function(s) print(s) end
memory = { get_process_info = function() return { base = 0 } end,
           pack = function() return "" end, unpack = function() return 0 end }
''')
L.globals().MOD_SRC = open(mod, encoding='utf-8').read()
L.globals().DUMP = dump
L.globals().BLKDUMP = blk
L.execute(r'''
local function load(path)
    local f = io.open(path, "rb"); local data = f:read("*a"); f:close()
    local buf = ffi.new("uint8_t[?]", #data); ffi.copy(buf, data, #data)
    return buf
end
BUF = load(DUMP); CX = tonumber(ffi.cast("uintptr_t", BUF))
BLK = 0
if BLKDUMP ~= "-" then BLKBUF = load(BLKDUMP); BLK = tonumber(ffi.cast("uintptr_t", BLKBUF)) end
M = assert(loadstring(MOD_SRC, "fl27_friendlies"))()
local tmp = os.getenv("TEMP") .. "\\"
CTX = { sider_dir = tmp, register = function() end }
M.init(CTX)
function U32(s, o) local a, b, c, d = s:byte(o + 1, o + 4) return a + b * 256 + c * 65536 + d * 16777216 end
-- stub of transfers v102 best_players: any club player, first call of the day "building"
READY = false
CTX.fl27.transfers = {
    best_players_ready = function() return READY end,
    best_players = function(pos, n, rule, exclude)
        if not READY then return nil, "building" end
        local t, out = M.X.teams(CX), {}
        local ids = {}
        for ident in pairs(t.at) do ids[#ids + 1] = ident end
        table.sort(ids)
        for _, ident in ipairs(ids) do
            local club = math.floor(ident / 16384)
            if club ~= exclude and club ~= 5129 and club < 1000 then
                local o = t.at[ident]
                for j = 0, 39 do
                    local a = U32(t.raw, o + 0x14C + j * 8)
                    if a == 0xFFFF or #out >= n then break end
                    out[#out + 1] = { player_id = U32(t.raw, o + 0x14C + j * 8 + 4), name = "p", club_id = club, club = M.X.name(t, ident), position = pos }
                end
            end
            if #out >= n then break end
        end
        return out
    end,
}
''')
for c in cmds:
    print('>>>', c)
    L.globals().CMD = c
    L.execute(r'''
local verb, comp, id, user = CMD:match("^(%a+)|(%d+)|(%d+)|?(%d*)$")
comp, id = tonumber(comp), tonumber(id)
if verb == "allstar" then
    local o, why = M.X.allstar_invite(CX, "tour")
    print("invite 1:", o, why)
    READY = true
    o, why = M.X.allstar_invite(CX, "tour")
    print("invite 2:", o and #o.players, why)
    if o then
        local t = M.X.teams(CX)
        local ws = M.X.ws_ident(t)
        local tw, why2 = M.X.allstar_plan(CX, t, ws, o.template, o.players)
        print("plan:", tw and #tw, why2)
        print("World Selection written, read back:", M.X.write_all(tw))
        local t2 = M.X.teams(CX)
        local wo = t2.at[ws]
        for j = 0, 2 do print("  squad row", j, U32(t2.raw, wo + 0x14C + j * 8), U32(t2.raw, wo + 0x14C + j * 8 + 4)) end
        print("  row 22", U32(t2.raw, wo + 0x14C + 22 * 8))
        M.X.as_save(o)
        local a = M.X.as_load()
        print("saved and loaded:", #a.players, "players, template", a.template)
        print("join:", M.X.allstar_join(CX, BLK, comp, a))
        M.X.tours(CX)
    end
elseif CMD == "tours" then M.X.tours(CX) elseif CMD == "auto" then M.X.auto(CX, BLK)
elseif verb == "table" then
    local members, old = {}, nil
    for _, r in ipairs(M.X.tour_records(CX)[comp]) do
        members[r.home], members[r.away] = true, true
        if math.floor(r.home / 16384) == id then old = r.home end
        if math.floor(r.away / 16384) == id then old = r.away end
    end
    local w, why = M.X.table_plan(BLK, comp, old, tonumber(user), members)
    if not w then print("refused: " .. why) else
        for _, e in ipairs(w) do print(string.format("  %s -> %08X", e.what, tonumber(user))) end
    end
else M.X.join(CX, BLK, comp, id, verb == "join") end
''')

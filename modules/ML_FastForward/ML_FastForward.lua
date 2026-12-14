-- ML_FastForward.lua v1.4 - Master League fast forward to a date, for SP Football Life 2026 (sider 7)
--
-- How it works: Football Life advances the Master League calendar with its own day loop
-- (FUN_141307150). After every day it asks one small function (FUN_141306b50) "stop here?".
-- This module answers that one question while it is armed, so the GAME itself runs the days
-- (all matches of other clubs, transfers, news ...) - nothing is calculated or written by hand.
-- Found and documented by Crow aka KonEllin (dynamicrealism.net, DR UCL League Phase "H17");
-- this is a small standalone version of that fast forward, so it works without the rest of DR UCL.
--
--   Mode A (default)  skips the news / event stops. The loop still stops for YOUR matches,
--                     so you use "Skip Match" (or play) and the next "To Next Match" goes
--                     straight to the next match day.
--   Mode B            skips every stop until the target date, your own matches included.
--                     Experimental: save a copy of your Master League first.
--
-- Two brakes stop it no matter what: the target date and a day budget.
-- Before changing a single byte the module checks the exact game code; if it is different
-- (another game version, or another mod already changed it) it does nothing.
--
-- Keys (only while this module's page is shown in the sider overlay):
--   [ / ]      target -1 / +1 day          - / =      target -1 / +1 week
--   PgDn/PgUp  target -1 / +1 month        T          target = today
--   Enter      START (arm)                 Backspace  cancel
--   A / B      mode A / mode B             M          switch mode
--   (Home, End and Delete work too, if your keyboard has them)
-- Then in the game: Forward Time > To Next Match (or Proceed) as usual.
--
-- v1.5 (15.11.2026): The Gaffer can arm it too ("Sim to date" on the Calendar page). The app writes
-- content\ml-immersion\bridge\ff-cmd.txt (id, target, mode or cancel); this module reads it about once a
-- second, arms or cancels exactly as the keys do, and writes ff-status.txt back. Nothing else changes.
--
-- v1.6 (19.11.2026): "To match" without touching the game. The app can ask the module to LEARN two short
-- key sequences while you press them yourself on the keyboard (F9 = done):
--   go    - from the ML screen to Forward Time > To Next Match
--   match - from the match-day screen to the kit selection
-- With auto=1 the module arms, presses the "go" keys itself and, when the target date is reached,
-- the "match" keys. Keys are sent only while the game window is in front, from inside the game
-- (so it also works when the game runs as administrator). Saved in bridge\ff-keys-go.txt / ff-keys-match.txt.

local m = { version = "2.1" }
local TAG = "[ML_FastForward]"

----------------------------------------------------------------------------
-- Game code (FL_2026.exe, image base from the edit-data singleton)
----------------------------------------------------------------------------
local SINGLETON_PATTERN = "\x48\x8b\x05\xa9\xf3\x24\x02\xc3"   -- FUN_1414b6a60: mov rax,[rip+..]; ret
local RVA_SINGLETON = 0x14B6A60
local RVA_PREDICATE = 0x1306B50                                  -- day loop: "stop after this day?"
local PREDICATE_PATTERN =
    "\x48\x83\xec\x28" ..               -- sub  rsp,28h
    "\x48\x8b\x41\x18" ..               -- mov  rax,[rcx+18h]
    "\x48\x85\xc0" ..                   -- test rax,rax
    "\x74\x10" ..                       -- jz   +10h  (no event wants the player)
    "\x80\xb8\x91\x00\x00\x00\x00"      -- cmp  byte [rax+91h],0
local STOLEN = #PREDICATE_PATTERN       -- 20 bytes: the 14-byte jump + 6 nops
local RESUME_OFF, NO_EVENT_OFF = 0x14, 0x1D

-- Where the Master League date sits in the edit data. The fl26 modpack moves it, so the
-- offset is read from the game code itself (same sites as DR KitMixer), with both known
-- layouts as fallback: fl26caps 0x19115EC, stock 0x1642A24.
local DATE_SITES = { 0x140ed4e21, 0x140fd79f4, 0x14126961d, 0x14126978a,
                     0x1412aab1b, 0x1412b31c0, 0x1412e2d8c, 0x14135070f }
local DATE_LAYOUTS = { 0x19115EC, 0x1642A24 }
local CODE_IMAGE = 0x140000000          -- image base the site list above was written for

-- the hook (assembled from tools/build_hook.py, tested in an x86-64 emulator)
-- 2.1: same hook + event probe on every armed check, the target day included (hook21.asm; tested natively: off/A/B, target, budget, ring)
local HOOK_HEX = table.concat({
    "000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000",
    "00000000000000004d4c463200000000833dd5ffffff000f844e010000f0ff05dcffffff5152415041514883ec28488b",
    "059bffffffffd04883c4284885c00f84c3000000488b40484885c00f84b60000008b0d91ffffff85c90f84a80000008b",
    "0408890590ffffff488b542418488b52184885d2745e80ba91000000007455448b1586ffffff4183e21f456bd2304c8d",
    "1d230100004d01da418902440fb69a9100000045895a04498952084c8b1a4d895a104c8b5a084d895a184c8b5a104d89",
    "5a204c8b9a880000004d895a28f0ff0538ffffff8b051effffff448b050fffffff4585c07421e8a00000004189c14489",
    "c0e8950000004139c17218c705f7feffff01000000eb29c705ebfeffff03000000eb1d8b05dbfeffff83e8018905d2fe",
    "ffff85c07f20c705ccfeffff02000000c705b2feffff00000000415941585a59b801000000c3f0ff05b7feffff415941",
    "585a59833d92feffff02740c4883ec2831c0ff2578feffff31c0c34883ec28488b41184885c0740d80b89100000000ff",
    "2553feffffff2555feffff4189c20fb7c069c0102700004589d341c1eb10450fb6db456bdb644401d84589d341c1eb18",
    "4401d8c390909090",
})
local HOOK_SIZE = 0x1E8          -- code + header; the event ring follows
local EVBUF, EVN_MAX, EV_REC = 0x1E8, 32, 48
local HOOK_ALLOC = EVBUF + EVN_MAX * EV_REC

-- data fields at the start of the hook (see tools/build_hook.py)
local F = { singleton = 0x00, resume = 0x08, no_event = 0x10, date_off = 0x18, mode = 0x1C,
            target = 0x20, budget = 0x24, last = 0x28, stop = 0x2C, cnt = 0x30, cont = 0x34,
            magic = 0x38, evn = 0x3C }
local ENTRY = 0x40
local MAGIC = "MLF2"
local MAGIC_OLD = "MLFF"     -- 2.0 hook (no event probe), taken over after a Sider reload
local PROBE = false

local MODE_OFF, MODE_A, MODE_B = 0, 1, 2
local MAX_DAYS = 800                    -- a bit more than two seasons

----------------------------------------------------------------------------
-- State
----------------------------------------------------------------------------
local cave, singleton, date_candidates = nil, nil, nil
local installed_text = "starting"
local target = nil                      -- {year, month, day}
local mode_choice = MODE_A
local message = ""
local visible = false

----------------------------------------------------------------------------
-- Helpers (sider's Lua has no pcall: every read is checked instead)
----------------------------------------------------------------------------
local function say(fmt, ...) log(TAG .. " " .. string.format(fmt, ...)) end

-- addresses come back from sider as cdata; turn them into plain numbers (exact below 2^53)
local function num(x)
    if x == nil or type(x) == "number" then return x end
    local h = tostring(x):match("0x(%x+)")
    if not h then return tonumber(x) end
    local v = 0
    for i = 1, #h do v = v * 16 + tonumber(h:sub(i, i), 16) end
    return v
end

local function hexbytes(h) return (h:gsub("..", function(x) return string.char(tonumber(x, 16)) end)) end
-- v1.3 (13.11.2026): before every read, ask Windows whether that memory is readable at all.
-- Without this, opening this page before a Master League was loaded (or with another save format)
-- read an address that does not exist and the game crashed.
-- v1.4 (14.11.2026): Sider's Lua has no global pcall/require, so v1.3 did not load at all ("attempt to call global
-- 'pcall'"). Same shim as GafferLive/PlayerDump: pcall from xpcall, ffi is the global 'ffi' (luajit.ext.enabled = 1),
-- VirtualQuery through ffi.C (kernel32 is always loaded), no ffi.load.
local pcall = pcall
if not pcall then
    if xpcall then
        pcall = function(f, ...)
            local a = { ... }
            return xpcall(function() return f((unpack or table.unpack)(a)) end, function(e) return e end)
        end
    else
        pcall = function(f, ...) return true, f(...) end
    end
end
local ffi = ffi
if ffi == nil and type(require) == "function" then
    local okr, r = pcall(require, "ffi")
    if okr then ffi = r end
end
local VQ = nil
if type(ffi) == "table" or type(ffi) == "userdata" then
    pcall(ffi.cdef, [[
        typedef struct { void* BaseAddress; void* AllocationBase; uint32_t AllocationProtect; uint16_t PartitionId;
                         size_t RegionSize; uint32_t State; uint32_t Protect; uint32_t Type; } MLFF_MBI;
        size_t MLFF_VirtualQuery(const void* lpAddress, MLFF_MBI* lpBuffer, size_t dwLength) __asm__("VirtualQuery");
    ]])
    local okf = pcall(function() return ffi.C.MLFF_VirtualQuery end)
    if okf then VQ = true end
end
local READ_OK = { [0x02] = true, [0x04] = true, [0x08] = true, [0x20] = true, [0x40] = true, [0x80] = true }
local function readable(a, n)
    if type(a) ~= "number" or a < 0x10000 or a > 0x7FFFFFFFFFFF then return false end
    if not VQ then return true end                     -- cannot check: behave as before
    local ok, res = pcall(function()
        local mbi = ffi.new("MLFF_MBI")
        local p, last = a, a + n - 1
        while p <= last do
            if ffi.C.MLFF_VirtualQuery(ffi.cast("const void*", p), mbi, ffi.sizeof(mbi)) == 0 then return false end
            if mbi.State ~= 0x1000 then return false end                       -- MEM_COMMIT
            local pr = mbi.Protect
            if bit.band(pr, 0x100) ~= 0 or not READ_OK[bit.band(pr, 0xFF)] then return false end
            local base = tonumber(ffi.cast("uintptr_t", mbi.BaseAddress))
            local nextp = base + tonumber(mbi.RegionSize)
            if nextp <= p then return false end
            p = nextp
        end
        return true
    end)
    if not ok then VQ = nil return true end   -- the check itself failed (e.g. another module declared VirtualQuery differently): old behaviour
    return res == true
end
local function rd(a, n) if not readable(a, n) then return nil end local r = memory.read(a, n) if r and #r == n then return r end end
local function u32(a) local r = rd(a, 4) if r then return memory.unpack("u32", r) end end
local function i32(a) local r = rd(a, 4) if r then return memory.unpack("i32", r) end end
local function u64(a) local r = rd(a, 8) if r then return num(memory.unpack("u64", r)) end end
local function w32(a, v) memory.write(a, memory.pack("u32", v)) end

local function field(name) return cave and u32(cave + F[name]) end

local function hx(v)
    v = tonumber(v) or 0
    if v >= 4294967296 then
        return "0x" .. bit.tohex(math.floor(v / 4294967296), 8) .. bit.tohex(v % 4294967296, 8)
    end
    return "0x" .. bit.tohex(v, 8)
end

----------------------------------------------------------------------------
-- Dates
----------------------------------------------------------------------------
local function unpack_date(p)
    if not p then return nil end
    local d = { year = bit.band(p, 0xFFFF), month = bit.band(bit.rshift(p, 16), 0xFF), day = bit.rshift(p, 24) }
    if d.year < 2000 or d.year > 2200 or d.month < 1 or d.month > 12 or d.day < 1 or d.day > 31 then return nil end
    return d
end

local function pack_date(d) return bit.bor(d.year, bit.lshift(d.month, 16), bit.lshift(d.day, 24)) end

local function date_text(d)
    if not d then return "--.--.----" end
    return string.format("%02d.%02d.%04d", d.day, d.month, d.year)
end

local function days_between(a, b)
    if not a or not b then return nil end
    local ta = os.time{ year = a.year, month = a.month, day = a.day, hour = 12 }
    local tb = os.time{ year = b.year, month = b.month, day = b.day, hour = 12 }
    return math.floor((tb - ta) / 86400 + 0.5)
end

local function edit_base()
    if not singleton then return nil end
    local disp = i32(singleton + 3)
    if not disp then return nil end
    local owner = u64(singleton + 7 + disp)
    if not owner or owner == 0 then return nil end
    local edit = u64(owner + 0x48)
    if not edit or edit == 0 then return nil end
    return edit
end

-- the date offsets to try: the one the game code uses first, then the known layouts
local function find_date_candidates(image)
    local list, seen, count, best, bestn = {}, {}, {}, nil, 0
    for _, site in ipairs(DATE_SITES) do
        local v = u32(site - CODE_IMAGE + image)
        if v and v >= 0x1000 and v < 0x40000000 then
            count[v] = (count[v] or 0) + 1
            if count[v] > bestn then best, bestn = v, count[v] end
        end
    end
    if best and bestn >= 2 then list[#list + 1] = best seen[best] = true end
    for _, v in ipairs(DATE_LAYOUTS) do
        if not seen[v] then list[#list + 1] = v seen[v] = true end
    end
    return list
end

-- current Master League date and the offset it was read from (nil outside a Master League)
local function current_date()
    local edit = edit_base()
    if not edit or not date_candidates then return nil end
    for _, off in ipairs(date_candidates) do
        local d = unpack_date(u32(edit + off))
        if d then return d, off end
    end
    return nil
end

local function shift_target(days, months)
    local base = target or current_date()
    if not base then message = "no Master League loaded" return end
    local t = os.date("*t", os.time{ year = base.year, month = base.month + (months or 0),
                                     day = base.day + (days or 0), hour = 12 })
    target = { year = t.year, month = t.month, day = t.day }
    message = ""
end

----------------------------------------------------------------------------
-- Install the hook (once, at game start)
----------------------------------------------------------------------------
local function install()
    if not (memory and memory.search_process and memory.allocate_codecave and memory.read
            and memory.write and memory.pack and memory.unpack) then
        return "sider memory functions missing"
    end
    singleton = num(memory.search_process(SINGLETON_PATTERN))
    if not singleton then return "not the supported FL_2026.exe (edit-data code not found)" end
    local image = singleton - RVA_SINGLETON
    date_candidates = find_date_candidates(image)
    local pred = image + RVA_PREDICATE
    local cur = rd(pred, STOLEN)
    if not cur then return "day-loop code not readable" end

    if cur ~= PREDICATE_PATTERN then
        -- already ours (sider reloaded the Lua modules)? then take the existing hook over
        if cur:sub(1, 6) == "\xff\x25\x00\x00\x00\x00" then
            local entry = num(memory.unpack("u64", cur:sub(7, 14)))
            local c = entry and (entry - ENTRY)
            local mg = c and rd(c + F.magic, 4)
            if mg == MAGIC or mg == MAGIC_OLD then
                cave = c
                PROBE = (mg == MAGIC)
                say("hook already installed at %s - taken over after a reload", hx(cave))
                return nil
            end
        end
        return "day-loop code is different (another game version, or another mod changed it) - nothing changed"
    end

    local blob = hexbytes(HOOK_HEX)
    if #blob ~= HOOK_SIZE then return "hook data damaged" end
    local c = num(memory.allocate_codecave(HOOK_ALLOC + 16))
    if not c then return "sider could not reserve memory" end
    memory.write(c, blob)
    memory.write(c + EVBUF, string.rep("\0", EVN_MAX * EV_REC))
    memory.write(c + F.singleton, memory.pack("u64", singleton))
    memory.write(c + F.resume, memory.pack("u64", pred + RESUME_OFF))
    memory.write(c + F.no_event, memory.pack("u64", pred + NO_EVENT_OFF))
    if rd(c + F.magic, 4) ~= MAGIC or u64(c + F.resume) ~= pred + RESUME_OFF then
        return "hook check failed - nothing changed"
    end
    cave = c
    PROBE = true
    local jump = "\xff\x25\x00\x00\x00\x00" .. memory.pack("u64", c + ENTRY) .. string.rep("\x90", STOLEN - 14)
    memory.write(pred, jump)
    if rd(pred, STOLEN) ~= jump then
        memory.write(pred, PREDICATE_PATTERN)
        cave = nil
        return "could not patch the day loop - original code put back"
    end
    say("installed: day-loop check at %s -> hook %s", hx(pred), hx(c + ENTRY))
    return nil
end

----------------------------------------------------------------------------
-- Arm / cancel
----------------------------------------------------------------------------
local function arm()
    if not cave then message = "not available: " .. installed_text return end
    local now, off = current_date()
    if not now then message = "no Master League loaded (load your save first)" return end
    if not target then message = "set a target date first" return end
    local days = days_between(now, target)
    if not days or days <= 0 then message = "the target must be after today" return end
    if days > MAX_DAYS then message = string.format("too far: max %d days at once", MAX_DAYS) return end
    w32(cave + F.mode, MODE_OFF)                      -- off while the settings change
    w32(cave + F.date_off, off)
    w32(cave + F.target, pack_date(target))
    -- brake: the check can run twice per day; 1.9c: + 40 because on transfer deadline day the game asks every HOUR
    -- (test 19.11.: 21 checks on 31.08. alone used up the old budget and the sim stopped in the middle of deadline day)
    w32(cave + F.budget, days * 2 + 40)
    w32(cave + F.stop, 0)
    w32(cave + F.cnt, 0)
    w32(cave + F.cont, 0)
    w32(cave + F.mode, mode_choice)                   -- armed last
    message = string.format("ARMED (%d days) - now Forward Time > To Next Match", days)
    say("armed: %s -> %s, %d days, mode %s, date offset %s", date_text(now), date_text(target), days,
        mode_choice == MODE_B and "B" or "A", hx(off))
end

local function cancel()
    if cave and field("mode") ~= MODE_OFF then
        w32(cave + F.mode, MODE_OFF)
        message = "cancelled"
        say("cancelled by the user")
    end
end

----------------------------------------------------------------------------
-- Sider events
----------------------------------------------------------------------------
local KEYS = {
    [0xDB] = function() shift_target(-1, 0) end,      -- [
    [0xDD] = function() shift_target(1, 0) end,       -- ]
    [0xBD] = function() shift_target(-7, 0) end,      -- -
    [0xBB] = function() shift_target(7, 0) end,       -- =
    [0x22] = function() shift_target(0, -1) end,      -- Page Down
    [0x21] = function() shift_target(0, 1) end,       -- Page Up
    [0x54] = function() target = current_date() message = "" end,   -- T
    [0x24] = function() target = current_date() message = "" end,   -- Home
    [0x0D] = arm,                                      -- Enter
    [0x23] = arm,                                      -- End
    [0x08] = cancel,                                   -- Backspace
    [0x2E] = cancel,                                   -- Delete
    [0x4D] = function() mode_choice = (mode_choice == MODE_A) and MODE_B or MODE_A end,  -- M
    [0x41] = function() mode_choice = MODE_A end,      -- A
    [0x42] = function() mode_choice = MODE_B end,      -- B
}
-- Sider can report one press two or three times. Moving the date may repeat (holding a key
-- scrolls), but these keys act once per press: again only after the key was released.
local ONCE = { [0x0D] = true, [0x23] = true, [0x08] = true, [0x2E] = true, [0x4D] = true,
               [0x41] = true, [0x42] = true, [0x54] = true, [0x24] = true }
local held = {}

function m.key_down(ctx, vkey)
    if not visible then return end
    local action = KEYS[vkey]
    if not action then return end
    if ONCE[vkey] then
        local now = os.clock()
        if held[vkey] and now - held[vkey] < 1.5 then return end   -- same press reported again
        held[vkey] = now
    end
    local before = mode_choice
    action()
    if mode_choice ~= before then say("mode %s chosen", mode_choice == MODE_B and "B" or "A") end
end

function m.key_up(ctx, vkey) held[vkey] = nil end

function m.show(ctx) visible = true end
function m.hide(ctx) visible = false end

local STOP_TEXT = { [1] = "target date reached", [2] = "day budget used up - start again",
                    [3] = "stopped: the game date could not be read" }

function m.overlay_on(ctx)
    local now = current_date()
    local mode = field("mode") or MODE_OFF
    local stop = field("stop") or 0
    local state
    if mode == MODE_OFF and message:sub(1, 5) == "ARMED" then message = "" end
    if not cave then
        state = "NOT AVAILABLE - " .. installed_text
    elseif mode ~= MODE_OFF then
        state = string.format("ARMED / RUNNING  (%d days run so far)", field("cont") or 0)
    elseif STOP_TEXT[stop] then
        state = "done - " .. STOP_TEXT[stop]
    else
        state = "ready"
    end
    local days = days_between(now, target)
    return string.format(
        "ML Fast Forward v%s\n" ..
        "Status:  %s%s\n" ..
        "Today:   %s        Target: %s%s\n" ..
        "Mode:    %s\n" ..
        "Hook:    called %d times by the game, %d days let through\n" ..
        "[ ] day   - = week   PgDn/PgUp month   T today   ENTER = START   Backspace cancel   A / B mode\n" ..
        "After START: Forward Time > To Next Match.",
        m.version, state, (message ~= "" and ("  |  " .. message) or ""),
        date_text(now), date_text(target), days and string.format("  (%+d days)", days) or "",
        mode_choice == MODE_A and "A - skip news/events, stop at my matches (safe)"
                               or "B - skip EVERYTHING incl. my matches (experimental, save a copy first)",
        field("cnt") or 0, field("cont") or 0)
end

----------------------------------------------------------------------------
-- v1.6: learn / replay key sequences, from inside the game
-- v1.6a: the game ignores keyboard input sent by programs, so replay goes through the CONTROLLER:
-- XInputGetState (xinput1_3, what the game reads the pad with) is redirected to a tiny function that
-- calls the real one (xinput1_4) and adds the buttons the module wants pressed. Keyboard keys learned
-- are turned into the same controller buttons (Enter = A, Esc = B, arrows = D-pad). Works without a pad too.
----------------------------------------------------------------------------
local BRIDGE = nil
local KEYS_OK = false
local SEQ = { go = nil, match = nil }
local LEARN = { seq = nil }
local AUTO = { phase = nil }
local XI = { cave = nil, real = nil, text = "not installed", padidx = 0 }
if type(ffi) == "table" or type(ffi) == "userdata" then
    pcall(ffi.cdef, [[
        typedef struct { uint32_t type; uint32_t pad0; uint16_t wVk; uint16_t wScan; uint32_t dwFlags;
                         uint32_t time; uint32_t pad1; uint64_t extra; uint64_t pad2; } MLFF_INPUT;
        typedef struct { uint32_t pkt; uint16_t buttons; uint8_t lt; uint8_t rt; int16_t lx; int16_t ly; int16_t rx; int16_t ry; } MLFF_XSTATE;
        typedef uint32_t (__stdcall *MLFF_XGET)(uint32_t idx, MLFF_XSTATE* st);
        short    MLFF_GetAsyncKeyState(int vKey) __asm__("GetAsyncKeyState");
        uint32_t MLFF_SendInput(uint32_t n, MLFF_INPUT* in, int size) __asm__("SendInput");
        uint32_t MLFF_MapVirtualKeyA(uint32_t code, uint32_t maptype) __asm__("MapVirtualKeyA");
        void*    MLFF_GetForegroundWindow(void) __asm__("GetForegroundWindow");
        uint32_t MLFF_GetWindowThreadProcessId(void* h, uint32_t* pid) __asm__("GetWindowThreadProcessId");
        uint32_t MLFF_GetCurrentProcessId(void) __asm__("GetCurrentProcessId");
        uint64_t MLFF_GetTickCount64(void) __asm__("GetTickCount64");
        void*    MLFF_GetModuleHandleA(const char* name) __asm__("GetModuleHandleA");
        void*    MLFF_LoadLibraryA(const char* name) __asm__("LoadLibraryA");
        void*    MLFF_GetProcAddress(void* h, const char* name) __asm__("GetProcAddress");
    ]])
    KEYS_OK = pcall(function()
        return ffi.C.MLFF_GetAsyncKeyState, ffi.C.MLFF_SendInput, ffi.C.MLFF_MapVirtualKeyA,
               ffi.C.MLFF_GetForegroundWindow, ffi.C.MLFF_GetWindowThreadProcessId,
               ffi.C.MLFF_GetCurrentProcessId, ffi.C.MLFF_GetTickCount64,
               ffi.C.MLFF_GetModuleHandleA, ffi.C.MLFF_LoadLibraryA, ffi.C.MLFF_GetProcAddress
    end) and true or false
end
local function ms() if KEYS_OK then return tonumber(ffi.C.MLFF_GetTickCount64()) end return 0 end
local function game_in_front()
    if not KEYS_OK then return false end
    local h = ffi.C.MLFF_GetForegroundWindow()
    if h == nil then return false end
    local pid = ffi.new("uint32_t[1]")
    ffi.C.MLFF_GetWindowThreadProcessId(h, pid)
    return pid[0] == ffi.C.MLFF_GetCurrentProcessId()
end

-- the controller hook (assembled with nasm from xinput_hook2.asm, tested natively: pad / no pad / virtual pad / caps)
-- v1.6b: with no controller connected the game stops reading the pad, so while the module presses buttons it
-- also reports a connected pad ("virtual pad", GetState + GetCapabilities). With a real pad nothing changes.
local XI_HEX = "0000000000000000000000000000000000000000000000004d4c583200000000000000000000000000000000000000000000" ..
               "000000000000000000000000000053564883ec284889d389cef0ff05c2ffffffff15a8ffffff3b35aeffffff75358b0da2ff" ..
               "ffff85c0741b8b15acffffff09ca742131c048c7030000000048c743080000000085c9740c66094b048b0d7dffffff010b48" ..
               "83c4285e5bc39090909053564883ec284c89c389cef0ff0576ffffffff1568ffffff85c074363b354affffff752e833d51ff" ..
               "ffff00742531c048c7030000000048c7430800000000c7431000000000c60301c643010166c74304fff34883c4285e5bc3"
local XI_F = { real = 0x00, inject = 0x08, padidx = 0x0C, seq = 0x10, calls = 0x14, magic = 0x18, virt = 0x1C,
               realcaps = 0x20, ccalls = 0x28 }
local XI_ENTRY, XI_CAPS = 0x40, 0xA0
local XI_MAGIC = "MLX2"
local function addr(p) return p ~= nil and num(tonumber(ffi.cast("uintptr_t", p))) or nil end
local function xi_install()
    if not KEYS_OK then XI.text = "no ffi" return end
    local h13 = ffi.C.MLFF_GetModuleHandleA("xinput1_3.dll")
    if h13 == nil then XI.text = "the game has no xinput1_3 loaded" return end
    local f13 = addr(ffi.C.MLFF_GetProcAddress(h13, "XInputGetState"))
    local h14 = ffi.C.MLFF_LoadLibraryA("xinput1_4.dll")
    if h14 == nil then h14 = ffi.C.MLFF_LoadLibraryA("xinput9_1_0.dll") end
    local p14 = (h14 ~= nil) and ffi.C.MLFF_GetProcAddress(h14, "XInputGetState") or nil
    local f14 = addr(p14)
    if not f13 or not f14 then XI.text = "XInputGetState not found" return end
    local c13 = addr(ffi.C.MLFF_GetProcAddress(h13, "XInputGetCapabilities"))
    local c14 = addr(ffi.C.MLFF_GetProcAddress(h14, "XInputGetCapabilities"))
    XI.real = ffi.cast("MLFF_XGET", p14)
    local cur = rd(f13, 14)
    if not cur then XI.text = "xinput code not readable" return end
    if cur:sub(1, 6) == "\xff\x25\x00\x00\x00\x00" then
        local e = num(memory.unpack("u64", cur:sub(7, 14)))
        local c = e and (e - XI_ENTRY)
        if c and rd(c + XI_F.magic, 4) == XI_MAGIC then
            XI.cave = c
            XI.text = "ok"
            say("controller hook already installed at %s - taken over", hx(c))
            return
        end
        if not (c and rd(c + XI_F.magic, 4) == "MLXI") then
            XI.text = "XInputGetState is already changed by another mod - controller keys off"
            return
        end
        -- an older hook of this module (1.6a): replaced below
    end
    local blob = hexbytes(XI_HEX)
    local c = num(memory.allocate_codecave(#blob + 16))
    if not c then XI.text = "sider could not reserve memory" return end
    memory.write(c, blob)
    memory.write(c + XI_F.real, memory.pack("u64", f14))
    if c14 then memory.write(c + XI_F.realcaps, memory.pack("u64", c14)) end
    if rd(c + XI_F.magic, 4) ~= XI_MAGIC or u64(c + XI_F.real) ~= f14 then XI.text = "hook check failed" return end
    local jump = "\xff\x25\x00\x00\x00\x00" .. memory.pack("u64", c + XI_ENTRY)
    memory.write(f13, jump)
    if rd(f13, 14) ~= jump then memory.write(f13, cur) XI.text = "could not patch XInputGetState" return end
    XI.cave = c
    XI.text = "ok"
    say("controller hook: XInputGetState %s -> %s (real pad read from xinput1_4 %s)", hx(f13), hx(c + XI_ENTRY), hx(f14))
    -- capabilities: only needed for the virtual pad; if it cannot be changed the real pad still works
    if c13 and c14 then
        local cc = rd(c13, 14)
        local cj = "\xff\x25\x00\x00\x00\x00" .. memory.pack("u64", c + XI_CAPS)
        if cc and (cc:sub(1, 6) ~= "\xff\x25\x00\x00\x00\x00") then
            memory.write(c13, cj)
            if rd(c13, 14) ~= cj then memory.write(c13, cc) say("controller hook: capabilities not changed")
            else say("controller hook: XInputGetCapabilities %s -> %s", hx(c13), hx(c + XI_CAPS)) end
        end
    end
end
local function xi_virt(on)
    if XI.cave then w32(XI.cave + XI_F.virt, on and 1 or 0) end
end
local function xi_set(mask)
    if not XI.cave then return false end
    w32(XI.cave + XI_F.padidx, XI.padidx or 0)
    w32(XI.cave + XI_F.inject, mask)
    w32(XI.cave + XI_F.seq, ((u32(XI.cave + XI_F.seq) or 0) + 1) % 0x10000000)
    return true
end
local xs = nil
local function pad_buttons(i)
    if not XI.real then return nil end
    xs = xs or ffi.new("MLFF_XSTATE[1]")
    if XI.real(i, xs) ~= 0 then return nil end
    return xs[0].buttons
end

-- keyboard keys that can be learned, and the controller button each one becomes
local VK_PAD = { [0x0D] = 0x1000, [0x20] = 0x1000, [0x1B] = 0x2000, [0x08] = 0x2000,
                 [0x26] = 0x0001, [0x28] = 0x0002, [0x25] = 0x0004, [0x27] = 0x0008,
                 [0x56] = 0x0010 }   -- V = Start (FL keyboard layout)
local PAD_BITS = { 0x0001, 0x0002, 0x0004, 0x0008, 0x0010, 0x0020, 0x0100, 0x0200, 0x1000, 0x2000, 0x4000, 0x8000 }
local LEARN_VK = { 0x08, 0x09, 0x0D, 0x1B, 0x20, 0x21, 0x22, 0x23, 0x24, 0x25, 0x26, 0x27, 0x28, 0x2D, 0x2E }
for v = 0x30, 0x39 do LEARN_VK[#LEARN_VK + 1] = v end
for v = 0x41, 0x5A do LEARN_VK[#LEARN_VK + 1] = v end
local VK_DONE = 0x78                     -- F9
local EXTENDED = { [0x21] = true, [0x22] = true, [0x23] = true, [0x24] = true, [0x25] = true, [0x26] = true,
                   [0x27] = true, [0x28] = true, [0x2D] = true, [0x2E] = true }
local MAX_KEYS = 40
local LEARN_QUIET = 8000                 -- learning ends by itself 8 s after the last key

local function keys_file(seq) return BRIDGE and (BRIDGE .. "ff-keys-" .. seq .. ".txt") or nil end
-- lines: "P <pad mask> <pause ms>" (controller) or "<vk> <pause ms>" (keyboard, 1.6)
local function load_seq(seq)
    local p = keys_file(seq)
    local fh = p and io.open(p, "rb")
    if not fh then SEQ[seq] = nil return end
    local list = {}
    for line in fh:lines() do
        local pm, pg = line:match("^%s*P%s+(%d+)%s+(%d+)")
        local vk, gap = line:match("^%s*(%d+)%s+(%d+)")
        local idx = line:match("^%s*I%s+(%d)")
        if idx then XI.padidx = tonumber(idx) end
        if pm and #list < MAX_KEYS then list[#list + 1] = { pad = tonumber(pm), gap = tonumber(pg) }
        elseif vk and #list < MAX_KEYS then
            vk = tonumber(vk)
            list[#list + 1] = { vk = vk, pad = VK_PAD[vk], gap = tonumber(gap) }
        end
    end
    fh:close()
    SEQ[seq] = (#list > 0) and list or nil
end
local function save_seq(seq, list, padidx)
    local p = keys_file(seq)
    local fh = p and io.open(p, "wb")
    if not fh then return false end
    fh:write("# ML_FastForward " .. m.version .. " - " .. seq .. " keys. P <controller buttons> <pause ms>, or <keyboard key> <pause ms>\n")
    if padidx then fh:write(string.format("I %d\n", padidx)) end
    for _, k in ipairs(list) do
        if k.pad and not k.vk then fh:write(string.format("P %d %d\n", k.pad, k.gap))
        else fh:write(string.format("%d %d\n", k.vk, k.gap)) end
    end
    fh:close()
    return true
end

-- learning: keyboard and controller, every frame while the game window is in front
local learn_prev, learn_pad, learn_list, learn_last, learn_until, learn_idx = {}, {}, {}, 0, 0, nil
local function learn_start(seq)
    if not KEYS_OK then message = "keys are not available in this sider (no ffi)" return end
    LEARN.seq = seq
    learn_prev, learn_pad, learn_list, learn_last, learn_until, learn_idx = {}, {}, {}, 0, ms() + 120000, nil
    for _, v in ipairs(LEARN_VK) do learn_prev[v] = true end      -- ignore keys already held
    learn_prev[VK_DONE] = true
    for i = 0, 3 do learn_pad[i] = 0xFFFF end
    message = "LEARNING '" .. seq .. "': go to the game and press the buttons (controller or keyboard), then F9 or wait 8 s"
    say("learn %s: started", seq)
end
local function learn_finish(cancelled)
    local seq = LEARN.seq
    LEARN.seq = nil
    if cancelled or #learn_list == 0 then
        message = "learning '" .. tostring(seq) .. "' cancelled (no keys)"
        say("learn %s: cancelled", tostring(seq))
        return
    end
    if learn_idx then XI.padidx = learn_idx end
    if save_seq(seq, learn_list, learn_idx or XI.padidx) then
        SEQ[seq] = learn_list
        message = string.format("learned '%s': %d keys", seq, #learn_list)
        say("learn %s: %d keys saved", seq, #learn_list)
    else
        message = "could not save the keys"
    end
end
local function learn_add(k, now)
    if #learn_list >= MAX_KEYS then return end
    k.gap = (learn_last > 0) and (now - learn_last) or 600
    learn_list[#learn_list + 1] = k
    learn_last = now
end
local function learn_tick()
    if not LEARN.seq then return end
    local now = ms()
    if now > learn_until or (learn_last > 0 and now - learn_last > LEARN_QUIET) then learn_finish(#learn_list == 0) return end
    local front = game_in_front()
    local done = front and bit.band(ffi.C.MLFF_GetAsyncKeyState(VK_DONE), 0x8000) ~= 0
    if done and not learn_prev[VK_DONE] then learn_finish(false) return end
    learn_prev[VK_DONE] = done
    for _, v in ipairs(LEARN_VK) do
        local d = front and bit.band(ffi.C.MLFF_GetAsyncKeyState(v), 0x8000) ~= 0
        if d and not learn_prev[v] then learn_add({ vk = v, pad = VK_PAD[v] }, now) end
        learn_prev[v] = d or not front
    end
    for i = 0, 3 do
        local b = pad_buttons(i) or 0
        if not front then b = 0xFFFF end
        local rise = bit.band(b, bit.bnot(learn_pad[i]))
        local mask = 0
        for _, bitv in ipairs(PAD_BITS) do if bit.band(rise, bitv) ~= 0 then mask = bit.bor(mask, bitv) end end
        if mask ~= 0 then learn_add({ pad = mask }, now) learn_idx = learn_idx or i end
        learn_pad[i] = b
    end
end

-- replay: one button at a time, held 120 ms; the pause before it is the learned one (0.4 - 2 s)
local PLAY = { list = nil, i = 0, at = 0, down = false, seq = nil, wait_front = 0 }
local function send_key(vk, up)
    local inp = ffi.new("MLFF_INPUT[1]")
    inp[0].type = 1
    inp[0].wVk = vk
    inp[0].wScan = ffi.C.MLFF_MapVirtualKeyA(vk, 0)
    local fl = 0x0008
    if EXTENDED[vk] then fl = bit.bor(fl, 0x0001) end
    if up then fl = bit.bor(fl, 0x0002) end
    inp[0].dwFlags = fl
    return ffi.C.MLFF_SendInput(1, inp, ffi.sizeof("MLFF_INPUT"))
end
local function press(k, up)
    if k.pad and XI.cave then xi_set(up and 0 or k.pad) return end
    if k.vk then send_key(k.vk, up) end                  -- no controller hook: keyboard (may be ignored)
end
local function play_start(seq, delay)
    if KEYS_OK and BRIDGE then load_seq(seq) end      -- 1.6c: a key file changed by hand / the app counts without a restart
    if not KEYS_OK or not SEQ[seq] then return false end
    PLAY.list, PLAY.i, PLAY.down, PLAY.seq = SEQ[seq], 0, false, seq
    PLAY.at = ms() + (delay or 800)
    PLAY.virt = false
    if XI.cave and not pad_buttons(XI.padidx or 0) then
        -- no controller connected: report one first and give the game 2 s to notice it
        xi_virt(true)
        PLAY.virt = true
        PLAY.at = math.max(PLAY.at, ms() + 2000)
    end
    PLAY.wait_front = ms() + 15000
    say("keys %s: %d keys queued (%s)", seq, #PLAY.list, XI.cave and ("controller, pad " .. (XI.padidx or 0)) or "keyboard")
    return true
end
local function play_tick()
    if PLAY.unvirt and ms() > PLAY.unvirt then PLAY.unvirt = nil xi_virt(false) end
    if not PLAY.list then return end
    local now = ms()
    if now < PLAY.at then return end
    if not XI.cave and not game_in_front() then       -- the controller works in the background, the keyboard does not
        if now > PLAY.wait_front then
            say("keys %s: stopped - the game window was not in front", PLAY.seq)
            message = "auto keys stopped: the game window was not in front"
            PLAY.list = nil
            AUTO.phase = nil
        end
        return
    end
    if PLAY.down then
        press(PLAY.list[PLAY.i], true)
        PLAY.down = false
        if PLAY.i >= #PLAY.list then
            say("keys %s: done%s (game read the pad %d times)", PLAY.seq, PLAY.virt and ", virtual pad" or "",
                XI.cave and (u32(XI.cave + XI_F.calls) or 0) or 0)
            PLAY.list = nil
            if PLAY.virt then PLAY.unvirt = ms() + 1500 end
            return
        end
        local g = PLAY.list[PLAY.i + 1].gap or 600
        if g < 400 then g = 400 elseif g > 2000 then g = 2000 end
        PLAY.at = now + g
        return
    end
    PLAY.i = PLAY.i + 1
    press(PLAY.list[PLAY.i], false)
    PLAY.down = true
    PLAY.at = now + 120
end

----------------------------------------------------------------------------
-- v1.8: read the game's menu (which screen is open and where the cursor is) and drive it to the target.
-- Screen and cursor chain from PeZedd's Gaffer-Overlay (memtool.py, FL27, 14.11.2026), read only:
--   active screen = [[exe+0x36F9C10]+0xC8], class by its vtable;
--   cursor        = [[[screen+0x88]+0x98]+0x190]+0x94, only if that object is a NodeCursor.
-- ML hub bar: 0 Forward Time, 1 Team Management, 2 My Team Info, 3 Manager's Office, 4 Database, 5 System (wraps).
-- Forward Time submenu: cursor 0 = Next. Match day screen (MatchMenu): cursor 0 = go to the match.
----------------------------------------------------------------------------
local MENU_WM, MENU_ACT = 0x36F9C10, 0xC8
local MENU_VT = { [0x1426AE818] = "hub", [0x14272F2F8] = "sub", [0x14266B9F0] = "match",
                  [0x142948538] = "save", [0x1426A1120] = "mail",
                  [0x142686690] = "results", [0x1427258D0] = "results", [0x142684408] = "results",
                  [0x14266DDD8] = "top", [0x1426B5230] = "report", [0x1427BA6E0] = "msg", [0x1427BD238] = "ask" }
local VT_CURSOR = 0x1427C1AC0
local MENU_IMG = nil
local function menu_state()
    if not KEYS_OK then return nil end
    if not MENU_IMG then MENU_IMG = addr(ffi.C.MLFF_GetModuleHandleA(nil)) end
    if not MENU_IMG then return nil end
    local rel = MENU_IMG - CODE_IMAGE
    local wm = u64(MENU_IMG + MENU_WM)
    local act = (wm and wm ~= 0) and u64(wm + MENU_ACT) or nil
    if not act or act == 0 then return nil end
    local vt = u64(act)
    local cls = vt and MENU_VT[vt - rel] or "other"
    local x = u64(act + 0x88)
    local win = (x and x ~= 0) and u64(x + 0x98) or nil
    local nc = (win and win ~= 0) and u64(win + 0x190) or nil
    local cur = nil
    if nc and nc ~= 0 and u64(nc) == VT_CURSOR + rel then cur = u32(nc + 0x94) end
    return cls, cur
end

-- one controller button, held 120 ms (state driven, see smart_tick)
local SM = { phase = nil }
local RT_TICK = nil                     -- 1.9: set below (route after a sim to date)
local AUTO_MOVED = false
local PAD_A, PAD_B, PAD_UP, PAD_RIGHT, PAD_LEFT = 0x1000, 0x2000, 0x0001, 0x0008, 0x0004
local PAD_DOWN = 0x0002
local DEADLINES = {}                    -- 1.9c: transfer deadline days from the app (yyyymmdd -> true)
local RT = { steps = nil }
local rt_start                          -- 2.0: defined with the route below (used by the sim-match phase too)
local function hub_move(cur, want)
    local right, left = (want - cur) % 6, (cur - want) % 6
    return left < right and PAD_LEFT or PAD_RIGHT
end
local function smart_start(phase, delay, timeout)
    if not XI.cave then return false end
    local cls = menu_state()
    if phase == "go" and cls ~= "hub" and cls ~= "sub" then return false end
    SM.result = ""
    SM.phase, SM.at, SM.until_t, SM.down, SM.tries, SM.last = phase, ms() + (delay or 600), ms() + (timeout or 20000), nil, 0, nil
    SM.virt, SM.opened, SM.settle, SM.hub_a, SM.sub_a = false, false, nil, 0, 0
    if not pad_buttons(XI.padidx or 0) then xi_virt(true) SM.virt = true SM.at = math.max(SM.at, ms() + 2000) end
    say("menu %s: start on %s", phase, tostring(cls))
    return true
end
local function smart_end(why, code)
    say("menu %s: %s", tostring(SM.phase), why)
    SM.result = code or "end"
    if SM.down then xi_set(0) end
    if SM.virt then PLAY.unvirt = ms() + 1500 end
    SM.phase = nil
end
local function smart_press(btn, what)
    xi_set(btn)
    SM.down = ms() + 120
    SM.last = what
end
local function smart_tick()
    if not SM.phase then return end
    local now = ms()
    if SM.down then
        if now >= SM.down then xi_set(0) SM.down = nil SM.at = now + 450 end
        return
    end
    if now < SM.at then return end
    if now > SM.until_t then
        -- 2.0c (Sardinelli 19.11.: "gave up (time)" without a clue why): say if a real controller answered and where the menu was
        local c_, u_ = menu_state()
        smart_end(string.format("gave up (time) | controller %s | screen %s, cursor %s | last press %s",
            (XI.real and pad_buttons(XI.padidx or 0)) and "on" or "NOT FOUND", tostring(c_), tostring(u_), tostring(SM.last)), "timeout")
        return
    end
    local cls, cur = menu_state()
    if (SM.phase == "go" or SM.phase == "go_wait") and cls == "match" then
        -- 1.9a (test 19.11.): today is YOUR match day and it is not played yet -> the game opens the match screen.
        -- Stop here and disarm, so nothing can run past the match.
        cancel()
        AUTO.phase = nil
        smart_end("today is your match day - match screen open, disarmed", "ready")
        return
    end
    if (SM.phase == "go" or SM.phase == "go_wait" or SM.phase == "match") and cls == "ask" then
        -- 1.9d (test 19.11.): the game asks a Yes/No question (e.g. "the transfer period will come to an end, proceed?").
        -- That is the manager's decision: never answer it, hand over to the user.
        smart_end("the game asks a question - left to you", "ask")
        if AUTO.phase == "running" then AUTO.phase = nil end
        return
    end
    if SM.phase == "go" then
        if field("cont") and field("cont") > 0 then smart_end("days are running") return end
        if cls == "hub" and cur then
            if cur == 0 then smart_press(PAD_A, "open Forward Time") SM.opened = true
            else
                local right, left = (6 - cur) % 6, cur
                smart_press(left < right and PAD_LEFT or PAD_RIGHT, "to Forward Time from " .. cur)
            end
        elseif cls == "sub" and not SM.opened then
            smart_press(PAD_B, "close a submenu we did not open")   -- could be another tab's submenu
        elseif cls == "sub" and cur then
            -- 1.9c: on transfer deadline day the menu is "Skip one hour" (0), "Next" (1)
            local nd = current_date()
            local want = (nd and DEADLINES[nd.year * 10000 + nd.month * 100 + nd.day]) and 1 or 0
            if cur == want then
                smart_press(PAD_A, want == 1 and "Next (deadline day)" or "Next")
                SM.phase = "go_wait"
                SM.until_t = now + 8000
            else smart_press(cur > want and PAD_UP or PAD_DOWN, "submenu to " .. want .. " from " .. cur) end
        else
            SM.at = now + 300                         -- screen changing: look again shortly
        end
    elseif SM.phase == "go_wait" then
        if field("cont") and field("cont") > 0 then smart_end("days are running") return end
        if field("mode") == MODE_OFF then smart_end("stopped (target reached or cancelled)") return end
        SM.at = now + 300
    elseif SM.phase == "match" then
        -- the user may have to answer a press conference first: wait for the match-day screen
        -- 1.8c (test 19.11.): with the target brake the game stops on match day in the ML hub, not on the
        -- match-day screen. Same way as by hand: Forward Time (A), in its menu entry 0 (A) -> match-day screen.
        if cls == "hub" and cur and (SM.hub_a or 0) < 2 then
            if cur == 0 then
                if SM.settle and now >= SM.settle then
                    smart_press(PAD_A, "Forward Time on match day")
                    SM.hub_a, SM.settle = (SM.hub_a or 0) + 1, nil
                elseif not SM.settle then SM.settle = now + 1200 SM.at = now + 300 end
            else
                local right, left = (6 - cur) % 6, cur
                smart_press(left < right and PAD_LEFT or PAD_RIGHT, "to Forward Time from " .. cur)
            end
        elseif cls == "sub" and cur and (SM.hub_a or 0) > 0 and (SM.sub_a or 0) < 2 then
            if cur == 0 then
                smart_press(PAD_A, "match-day entry 0")
                SM.sub_a = (SM.sub_a or 0) + 1
            else smart_press(PAD_UP, "submenu up from " .. cur) end
        elseif cls == "match" then
            -- 1.8e (test 19.11.): MatchMenu IS the pre-match screen (Kits / Stadium / Kick Off ...; cursor 4 there).
            -- Never press A here (that would be Kick Off): we are done.
            smart_end("at the pre-match screen (match:" .. tostring(cur) .. ")", "ready")
            return
        else
            SM.settle = nil
            SM.at = now + 400
        end
    elseif SM.phase == "simm" then
        -- 2.0: simulate your match. Match day: hub 0 Forward Time -> submenu (4 entries) -> 3 = skip / sim match.
        -- Same path as PeZedd's overlay (dienst.py _zeit_wahl: n == 4, idx 3; the game SOMETIMES asks to confirm).
        if cls == "ask" then smart_end("the game asks a question - left to you", "ask") return end
        if cls == "match" then smart_end("the match screen is open (not simulated)", "ready") return end
        if cls == "hub" and cur then
            if cur == 0 then smart_press(PAD_A, "Forward Time (match day)") SM.opened, SM.lastcur = true, nil
            else smart_press(hub_move(cur, 0), "to Forward Time from " .. cur) end
        elseif cls == "sub" and not SM.opened then smart_press(PAD_B, "close a submenu we did not open")
        elseif cls == "sub" and cur then
            if cur == 3 then
                smart_press(PAD_A, "skip / simulate the match")
                SM.phase, SM.asked, SM.until_t, SM.settle, SM.dismiss = "simm_wait", false, now + 180000, nil, 0
            elseif SM.lastcur and cur <= SM.lastcur then
                smart_press(PAD_B, "back") smart_end("this Forward Time menu has no 'skip match' entry (not a match day?)", "nosim")
            else SM.lastcur = cur smart_press(PAD_DOWN, "submenu down from " .. cur) end
        else SM.at = now + 300 end
    elseif SM.phase == "simm_wait" then
        if cls == "ask" and not SM.asked then
            -- this question comes right after OUR "skip match" (the user asked for it): confirm with Yes
            if cur ~= 1 then smart_press(PAD_RIGHT, "Yes") else smart_press(PAD_A, "confirm: simulate") SM.asked = true end
            return
        end
        if cls == "ask" then smart_end("another question in the game - left to you", "ask") return end
        if cls == "report" or cls == "msg" or cls == "results" then
            if SM.settle and now >= SM.settle then
                if SM.dismiss >= 15 then smart_end("too many result screens - left to you", "simmed_user") return end
                smart_press(PAD_A, "close " .. cls) SM.dismiss, SM.settle = SM.dismiss + 1, nil
            elseif not SM.settle then SM.settle = now + 1500 SM.at = now + 300 end
            return
        end
        if cls == "hub" and cur then
            if SM.settle and now >= SM.settle then
                say("menu simm_wait: back in the hub after the match")
                if AUTO.save and rt_start(true, false) then RT.final = "simmed" return end
                smart_end("match simulated", "simmed")
                return
            end
            if not SM.settle then SM.settle = now + 2000 end
            SM.at = now + 300
            return
        end
        if cls == "match" then smart_end("the match screen is open (not simulated)", "ready") return end
        SM.settle = nil
        SM.at = now + 400
    elseif SM.phase == "route" then
        RT_TICK(now, cls, cur)
    elseif SM.phase == "match_wait" then
        if cls ~= "match" then smart_end("at the pre-match screen (" .. tostring(cls) .. ")", "ready") return end
        SM.at = now + 300
    end
end

-- v1.9: after a "sim to date" (not a match): save into the loaded slot, then open the messages.
-- Same menu path as PeZedd's overlay (ablauf.py speichern / postfach_oeffnen, FL27):
--   hub 5 System -> sub 0 Save -> slot list (cursor must be 0 = the loaded slot) -> overwrite? Yes (1) -> back in hub
--   hub 3 Manager's Office -> sub 0 Messages -> ModeMailBox
rt_start = function(save, mail)
    local st = { "arrive" }
    if save then for _, x in ipairs({ "s_open", "s_sub", "s_slot", "s_ask", "s_wait" }) do st[#st + 1] = x end end
    if mail then for _, x in ipairs({ "m_open", "m_sub", "m_wait" }) do st[#st + 1] = x end end
    RT.steps, RT.i, RT.dismiss, RT.saved, RT.final = st, 1, 0, false, nil
    if not smart_start("route", 1500, 15000) then RT.steps = nil return false end
    return true
end
local function rt_next(now, timeout)
    RT.i = RT.i + 1
    SM.until_t = now + (timeout or 15000)
    SM.opened, SM.settle = false, nil
    if not RT.steps[RT.i] then smart_end(RT.saved and "saved" or "arrived", RT.final or (RT.saved and "mail" or "arrived")) end
end
local function rt_tick(now, cls, cur)
    local step = RT.steps and RT.steps[RT.i]
    if not step then smart_end("route done", "arrived") return end
    if step == "arrive" then
        if cls == "match" then smart_end("stopped on a match day", "match") return end
        if cls == "ask" then smart_end("the game asks a question - left to you", "ask") return end
        if (cls == "report" or cls == "msg") and RT.dismiss < 8 then
            if SM.settle and now >= SM.settle then smart_press(PAD_A, "dismiss " .. cls) RT.dismiss, SM.settle = RT.dismiss + 1, nil
            elseif not SM.settle then SM.settle = now + 1500 SM.at = now + 300 end
            return
        end
        if cls == "hub" and cur then
            if SM.settle and now >= SM.settle then rt_next(now) return end
            if not SM.settle then SM.settle = now + 1200 end
        else SM.settle = nil end
        SM.at = now + 300
        return
    end
    local want = (step == "s_open") and 5 or (step == "m_open") and 3 or nil
    if want then
        if cls == "hub" and cur then
            if cur == want then smart_press(PAD_A, "open tab " .. want) SM.opened = true rt_next(now)
            else smart_press(hub_move(cur, want), "to tab " .. want .. " from " .. cur) end
        elseif cls == "sub" then smart_press(PAD_B, "close a submenu")
        else SM.at = now + 300 end
        return
    end
    if step == "s_sub" or step == "m_sub" then
        if cls == "sub" and cur then
            if cur == 0 then smart_press(PAD_A, step == "s_sub" and "Save" or "Messages") rt_next(now, step == "s_sub" and 15000 or 15000)
            else smart_press(PAD_UP, "submenu up from " .. cur) end
        else SM.at = now + 300 end
        return
    end
    if step == "s_slot" then
        if cls == "save" and cur ~= nil then
            if cur ~= 0 then smart_end("slot list is not on the loaded slot - NOT saved (left open for you)", "nosave") return end
            if SM.settle and now >= SM.settle then smart_press(PAD_A, "loaded slot") rt_next(now)
            elseif not SM.settle then SM.settle = now + 800 SM.at = now + 200 end
        else SM.at = now + 300 end
        return
    end
    if step == "s_ask" then
        if cls == "ask" and cur ~= nil then
            if cur ~= 1 then smart_press(PAD_RIGHT, "Yes")
            else smart_press(PAD_A, "overwrite: Yes") rt_next(now, 60000) end
        elseif cls == "hub" then RT.saved = true rt_next(now)        -- no question (should not happen): already back
        else SM.at = now + 300 end
        return
    end
    if step == "s_wait" then
        if cls == "hub" and cur then
            if SM.settle and now >= SM.settle then RT.saved = true say("menu route: saved") rt_next(now) return end
            if not SM.settle then SM.settle = now + 1500 end
        else SM.settle = nil end
        SM.at = now + 300
        return
    end
    if step == "m_wait" then
        if cls == "mail" then rt_next(now) return end
        SM.at = now + 300
        return
    end
end

RT_TICK = rt_tick
-- auto: arm -> "go" keys -> (game runs the days) -> target reached -> "match" keys
local auto_seen_run = false
local function auto_tick()
    if not AUTO.phase or PLAY.list or (SM.phase and AUTO.phase ~= "match") then return end
    local mode, stop = field("mode") or MODE_OFF, field("stop") or 0
    if AUTO.phase == "running" then
        if mode ~= MODE_OFF then auto_seen_run = true return end
        if stop == 1 then
            SM.settle = nil
            if AUTO.kind == "date" then
                if rt_start(AUTO.save, AUTO.mail) then AUTO.phase = "match" else AUTO.phase = nil end
            elseif AUTO.kind == "sim" then
                if smart_start("simm", 1500, 30000) then AUTO.phase = "match" else AUTO.phase = nil end
            elseif smart_start("match", 1500, 180000) then      -- v1.8: waits up to 3 min (press conference by hand)
                AUTO.phase = "match"
            elseif SEQ.match then
                AUTO.phase = "match"
                play_start("match", 3500)            -- let the match-day screen settle first
            else
                AUTO.phase = nil
            end
        else
            SM.result = (stop == 2) and "budget" or "stopped"   -- 1.9c: tell the app why (deadline-day hours, cancel)
            AUTO.phase = nil                         -- cancelled / other brake: nothing more
        end
    elseif AUTO.phase == "match" then
        if not SM.phase then AUTO.phase = nil end
    end
end

----------------------------------------------------------------------------
-- v1.5: commands from The Gaffer (file bridge)
----------------------------------------------------------------------------
local last_cmd_id = nil
local function bridge_path(f) return BRIDGE and (BRIDGE .. f) or nil end
local function read_file(p)
    local fh = p and io.open(p, "rb")
    if not fh then return nil end
    local t = fh:read("*a")
    fh:close()
    return t
end
local last_status = nil
local function write_status()
    local p = bridge_path("ff-status.txt")
    if not p then return end
    local now = current_date()
    local mode, stop = field("mode") or MODE_OFF, field("stop") or 0
    local state
    if not cave then state = "unavailable"
    elseif mode ~= MODE_OFF then state = "armed"
    elseif STOP_TEXT[stop] then state = "done"
    else state = "ready" end
    -- 1.5b: the file is written only when something changed (before: every second, which could make the game stutter)
    local body = string.format("version=%s\nid=%s\nstate=%s\ninstalled=%s\nmessage=%s\ntoday=%s\ntarget=%s\nmode=%s\ndays_run=%d\nstop=%s\n" ..
        "keys_go=%d\nkeys_match=%d\nlearn=%s\nauto=%s\nkeys_ok=%s\npad=%s\nmenu=%s\nsmart=%s\nresult=%s\n",
        m.version, tostring(last_cmd_id or ""), state, installed_text, (message:gsub("\n", " ")),
        now and string.format("%04d-%02d-%02d", now.year, now.month, now.day) or "",
        target and string.format("%04d-%02d-%02d", target.year, target.month, target.day) or "",
        mode_choice == MODE_B and "B" or "A", field("cont") or 0, STOP_TEXT[stop] or "",
        #(SEQ.go or {}), #(SEQ.match or {}), LEARN.seq or "", AUTO.phase or "", KEYS_OK and "1" or "0", XI.text, (function()
            -- 1.8c: the menu is read ONLY while the module drives it (never during loading screens otherwise)
            if not (SM.phase or AUTO.phase) then return "" end
            local c, k = menu_state() return c and (c .. (k and (":" .. k) or "")) or "" end)(), SM.phase or "", SM.result or "")
    if body == last_status then return end
    last_status = body
    local fh = io.open(p, "wb")   -- 1.5a: sider's Lua has no os.remove / os.rename: write the file directly
    if not fh then return end
    fh:write(body .. string.format("time=%d\n", (os.time and os.time() or 0)))
    fh:close()
end
local function check_cmd()
    local t = read_file(bridge_path("ff-cmd.txt"))
    if not t then return end
    local id = t:match("id=(%S+)")
    if not id or id == last_cmd_id then return end
    last_cmd_id = id
    if t:match("action=cancel") then
        if SM.phase then smart_end("cancelled") end
        PLAY.list = nil
        xi_virt(false)
        AUTO.phase = nil
        if LEARN.seq then learn_finish(true) end
        cancel()
        say("app: cancel")
        return
    end
    local lseq = t:match("action=learn%s+seq=(%a+)") or (t:match("action=learn") and t:match("seq=(%a+)"))
    if lseq then
        if lseq == "go" or lseq == "match" then learn_start(lseq) end
        return
    end
    local y, mo, d = t:match("target=(%d+)%-(%d+)%-(%d+)")
    if not y then message = "app sent no target date" return end
    target = { year = tonumber(y), month = tonumber(mo), day = tonumber(d) }
    local md = t:match("mode=(%u)")
    mode_choice = (md == "B") and MODE_B or MODE_A
    -- 1.8a: never run past one of YOUR matches. The app sends all your match dates; the first one after the
    -- game's own date is the stop, even if the app's idea of "next match" is out of date.
    AUTO_MOVED = false
    DEADLINES = {}
    for yy, mm, dd in (t:match("deadlines=([%d%-,]+)") or ""):gmatch("(%d+)%-(%d+)%-(%d+)") do
        DEADLINES[tonumber(yy) * 10000 + tonumber(mm) * 100 + tonumber(dd)] = true
    end
    local ml = t:match("matches=([%d%-,]+)")
    local now_d = current_date()
    if ml and now_d then
        local nowk = now_d.year * 10000 + now_d.month * 100 + now_d.day
        local tk = target.year * 10000 + target.month * 100 + target.day
        for yy, mm, dd in ml:gmatch("(%d+)%-(%d+)%-(%d+)") do
            local k = tonumber(yy) * 10000 + tonumber(mm) * 100 + tonumber(dd)
            -- 2.0a: "sim match" on a match day = today's match (not the next one)
            if k == nowk and t:match("kind=sim") then
                say("today %s is a match day: simulating today's match", date_text(now_d))
                target = { year = now_d.year, month = now_d.month, day = now_d.day }
                break
            end
            if k > nowk then
                if k <= tk then AUTO_MOVED = true end   -- the stop is one of your matches
                if k < tk then
                    say("app target %s is after your match on %s.%s.%s - stopping there", date_text(target), dd, mm, yy)
                    target = { year = tonumber(yy), month = tonumber(mm), day = tonumber(dd) }
                end
                break
            end
        end
    end
    local auto = t:match("auto=1") ~= nil
    local kd = t:match("kind=(%a+)")
    AUTO.kind = (kd == "date" and not AUTO_MOVED) and "date" or (kd == "sim") and "sim" or "match"
    AUTO.save, AUTO.mail = t:match("save=1") ~= nil, t:match("mail=1") ~= nil
    say("app: start to %s, mode %s%s", date_text(target), md or "A", auto and ", auto keys" or "")
    -- 1.9b (test 19.11.): after a match the game itself moves the calendar on (29.08. match -> 31.08.), so a
    -- decision date can already be behind us. Nothing to run: only save + open the messages, so the app sees it.
    if auto and AUTO.kind == "date" and now_d and (days_between(now_d, target) or 1) <= 0 then
        if SM.phase then smart_end("restarted") end
        if cave and field("mode") ~= MODE_OFF then cancel() end
        if rt_start(AUTO.save, AUTO.mail) then
            AUTO.phase = "match"
            message = "date already passed - saving and opening the messages"
            say("target %s is not after today (%s): only save + messages", date_text(target), date_text(now_d))
        else
            message = "date already passed - save in the game so the app sees it"
        end
        return
    end
    -- 1.8d: already on match day -> no days to run, only open the match screen
    if auto and now_d and days_between(now_d, target) == 0 and AUTO.kind == "sim" then
        if SM.phase then smart_end("restarted") end
        if smart_start("simm", 300, 30000) then
            AUTO.phase = "match"
            message = "match day - simulating the match for you"
        else
            message = "match day - simulate it yourself (menu not readable)"
        end
        return
    end
    if auto and now_d and days_between(now_d, target) == 0 and AUTO.kind == "match" then
        if SM.phase then smart_end("restarted") end
        if smart_start("match", 300, 180000) then
            AUTO.phase = "match"
            message = "match day - going to the match for you"
            say("already on match day: only the match screen")
        else
            message = "match day - open the match yourself (menu not readable)"
        end
        return
    end
    arm()
    if auto and field("mode") ~= MODE_OFF and message:sub(1, 5) == "ARMED" then
        if smart_start("go", 900, 20000) then            -- v1.8: reads the menu, finds Forward Time by itself
            AUTO.phase = "running"
            message = message:gsub(" %- now Forward Time.*$", "") .. " - going to Forward Time for you"
        elseif play_start("go", 900) then
            AUTO.phase = "running"
            message = message:gsub(" %- now Forward Time.*$", "") .. " - pressing the keys for you"
        end
    end
end

-- 2.1 (#4 "the game itself says it is match day"): while days run in mode B the hook writes down every event that would
-- have stopped the day (the game's own test: [ctx+18h] and byte [event+91h]). Logged here with the event's class (vtable as
-- an offset in the exe), so one run over a match day shows which kind of event is YOUR match.
local ev_seen = nil
local function probe_tick()
    if not PROBE then return end
    local n = field("evn")
    if not n then return end
    if ev_seen == nil or n < ev_seen then ev_seen = n return end
    if n == ev_seen then return end
    local image = singleton and (singleton - RVA_SINGLETON) or 0
    local from = math.max(ev_seen, n - EVN_MAX)
    for i = from, n - 1 do
        local r = cave + EVBUF + (i % EVN_MAX) * EV_REC
        local vt = u64(r + 16) or 0
        local function rel(v) v = v or 0 if v > image and v < image + 0x8000000 then return "exe+" .. hx(v - image) end return hx(v) end
        say("event %d on %s: flag %d, class %s | +8 %s | +10 %s | +88 %s", i + 1, date_text(unpack_date(u32(r))),
            u32(r + 4) or -1, rel(vt), rel(u64(r + 24)), rel(u64(r + 32)), hx(u64(r + 40) or 0))
    end
    ev_seen = n
end

-- Write what the hook does into sider.log, so a run can be checked afterwards.
local seen = {}
local frames = 0
function m.display_frame(ctx)
    frames = frames + 1
    if KEYS_OK then
        learn_tick()
        play_tick()
        smart_tick()
        if frames % 15 == 0 then auto_tick() end
    end
    if frames % 120 == 0 and BRIDGE then   -- 1.5b: every ~2 s (was every second)
        check_cmd()
        write_status()
    end
    if frames % 30 ~= 0 or not cave then return end
    probe_tick()
    local mode, stop, cnt, cont = field("mode"), field("stop"), field("cnt"), field("cont")
    if mode == seen.mode and stop == seen.stop and cnt == seen.cnt and cont == seen.cont then return end
    local d = unpack_date(field("last"))
    say("hook: %s | checks %d, days let through %d | game date at last check %s%s",
        mode == MODE_B and "armed B" or (mode == MODE_A and "armed A" or "off"), cnt or 0, cont or 0,
        date_text(d), STOP_TEXT[stop] and (" | " .. STOP_TEXT[stop]) or "")
    seen.mode, seen.stop, seen.cnt, seen.cont = mode, stop, cnt, cont
end

function m.init(ctx)
    if ctx.sider_dir then BRIDGE = ctx.sider_dir .. "content\\ml-immersion\\bridge\\" end
    if BRIDGE then load_seq("go") load_seq("match") end
    if KEYS_OK then xi_install() end
    say("keys: %s, controller hook: %s, go %d, match %d", KEYS_OK and "available" or "NOT available", XI.text,
        #(SEQ.go or {}), #(SEQ.match or {}))
    local err = install()
    if err then
        installed_text = err
        say("not active: %s", err)
    else
        installed_text = "ok"
    end
    ctx.register("overlay_on", m.overlay_on)
    ctx.register("key_down", m.key_down)
    ctx.register("key_up", m.key_up)
    ctx.register("display_frame", m.display_frame)
    ctx.register("show", m.show)
    ctx.register("hide", m.hide)
end

return m

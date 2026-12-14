-- BootRotation.lua v2.0: players change boot colourway each Master League transfer window.
-- Every player keeps his real brand and boot line in all variants; only the colourway differs.
-- While a Master League is loaded the module reads its date. When the date moves into a new
-- season (1 July = summer window; the 1 January winter window changes nothing) it steps to the next
-- BootsList variant (about 20% of players get a different colourway of their own line) and remembers that in boot-rotation\window.txt. The new boots show from
-- the next time the game is started. With no Master League loaded nothing changes.
-- Variants live in livecpk\FL27_Boots\boot-rotation\BootsList_01.bin, _02.bin ...
local m = { version = "2.0" }
local ffi = ffi   -- Sider exposes ffi as a global; require() does not exist here
ffi.cdef("int IsBadReadPtr(const void *p, size_t n);")   -- Sider has no pcall

-- same addresses the CPU transfer module uses for the Master League context and its date
local RVA_MANAGER_GLOBAL, OFF_MANAGER_CONTEXT, OFF_DATE = 0x3705E10, 0x48, 0x1642A24
local CHECK_EVERY = 30      -- seconds between date checks

local dir, variant, count, window_key, base
local last_check = 0

local function read_text(path)
    local f = io.open(path, "r")
    if not f then return nil end
    local s = f:read("*l")
    f:close()
    return s
end

local function write_text(path, s)
    local f = io.open(path, "w")
    if not f then return false end
    f:write(s)
    f:close()
    return true
end

local function count_variants()
    local n = 0
    while true do
        local f = io.open(string.format("%sBootsList_%02d.bin", dir, n + 1), "rb")
        if not f then return n end
        f:close()
        n = n + 1
    end
end

local function rd(addr, n)
    if not addr or addr < 0x10000 or ffi.C.IsBadReadPtr(ffi.cast("void *", addr), n) ~= 0 then return nil end
    return memory.read(addr, n)
end

local function u64(addr)
    local s = rd(addr, 8)
    return s and tonumber(memory.unpack("u64", s))
end

-- year and month of the loaded Master League, or nil
local function ml_date()
    local mgr = u64(base + RVA_MANAGER_GLOBAL)
    local cx = mgr and u64(mgr + OFF_MANAGER_CONTEXT)
    local d = cx and rd(cx + OFF_DATE, 4)
    if not d then return nil end
    local y, mo = memory.unpack("u16", d:sub(1, 2)), d:byte(3)
    if y < 2020 or y > 2070 or mo < 1 or mo > 12 then return nil end
    return y, mo
end

local function check_window()
    local y, mo = ml_date()
    if not y then return end
    local key = string.format("%d-%s", y, mo >= 7 and "summer" or "winter")
    if key == window_key then return end
    -- one step per season: only the summer window (1 July) rotates, and each step changes about 20% of players
    if window_key and key:find("summer") then      -- a real new season, not the first time a date is seen
        variant = variant % count + 1
        log(string.format("Master League is now in %s: boots change to variant %02d on the next game start", key, variant))
    end
    window_key = key
    write_text(dir .. "window.txt", string.format("%s|%d", key, variant))
end

local function make_key(ctx, filename)
    local now = os.time()
    if base and now - last_check >= CHECK_EVERY then
        last_check = now
        check_window()
    end
    if filename:lower():find("boots\\bootslist%.bin$") then
        return string.format("bootrotation_%02d", m.serving)
    end
end

local function get_filepath(ctx, filename, key)
    if key and key:find("^bootrotation_") then
        return string.format("%sBootsList_%s.bin", dir, key:sub(-2))
    end
end

function m.init(ctx)
    dir = ctx.sider_dir .. "livecpk\\FL27_Boots\\boot-rotation\\"
    count = count_variants()
    if count == 0 then
        log("no BootsList variants found in " .. dir)
        return
    end
    local saved = read_text(dir .. "window.txt") or ""
    local key, v = saved:match("^([^|]*)|(%d+)")
    variant = tonumber(v) or 1
    if variant < 1 or variant > count then variant = 1 end
    window_key = (key and key ~= "") and key or nil
    m.serving = variant         -- the variant this game session shows; fixed until the next start
    if memory and memory.get_process_info then
        base = tonumber(memory.unpack("u64", memory.pack("u64", memory.get_process_info().base)))
    end
    log(string.format("using BootsList_%02d of %d (window %s)%s", variant, count, window_key or "not seen yet",
        base and "" or "; memory library missing, rotation off"))
    ctx.register("livecpk_make_key", make_key)
    ctx.register("livecpk_get_filepath", get_filepath)
end

return m

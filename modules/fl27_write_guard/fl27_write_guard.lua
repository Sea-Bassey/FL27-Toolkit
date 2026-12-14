-- fl27_write_guard.lua
--
-- Sider's memory.write switches every page it touches to PAGE_EXECUTE_READWRITE and
-- leaves it that way. On the game's heap that leaves one block with pages of two
-- different protections, and the game's allocator cannot release such a block: it
-- frees it, then writes into the freed memory and crashes at FL_2027.exe+0x3FE2CD.
--
-- This swaps in a memory.write that does the same thing, but puts plain read-write
-- pages back to read-write once the bytes are in. Code pages and code caves keep
-- the old behaviour. Load it before every other module in sider.ini.
-- Sider's sandbox has no require: ffi is a global (luajit.ext.enabled = 1).

local C = ffi.C

ffi.cdef[[
int FL27WG_VirtualProtect(void *p, size_t n, uint32_t prot, uint32_t *old) __asm__("VirtualProtect");
uint32_t FL27WG_GetLastError(void) __asm__("GetLastError");
]]

local PAGE_SIZE = 0x1000
local PAGE_READWRITE = 0x04
local PAGE_EXECUTE_READWRITE = 0x40

local m = { version = "1.1" }

local function guarded_write(addr, s)
    local p = ffi.cast('char*', addr)
    local len = #s
    local old = ffi.new('uint32_t[1]')

    -- unlock page by page first, like the original, so a failure writes nothing
    local restore = {}
    local done = 0
    while done < len do
        local here = p + done
        local in_page = PAGE_SIZE - tonumber(ffi.cast('uint64_t', here) % PAGE_SIZE)
        local sz = math.min(in_page, len - done)
        if C.FL27WG_VirtualProtect(here, sz, PAGE_EXECUTE_READWRITE, old) == 0 then
            return error(string.format('VirtualProtect failed for %s - %s memory range (error code: %s)',
                memory.hex(here), memory.hex(here + sz - 1), memory.hex(C.FL27WG_GetLastError())))
        end
        if old[0] == PAGE_READWRITE then
            restore[#restore + 1] = { here, sz }
        end
        done = done + sz
    end

    ffi.copy(p, s, len)

    for _, r in ipairs(restore) do
        C.FL27WG_VirtualProtect(r[1], r[2], PAGE_READWRITE, old)
    end
end

memory.write = guarded_write

function m.init(ctx)
    if memory.write ~= guarded_write then
        error("fl27_write_guard: memory.write was replaced by another module")
    end
    log("fl27_write_guard " .. m.version .. ": memory.write now restores read-write pages")
end

return m

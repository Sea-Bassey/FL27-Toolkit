# fl27_write_guard

- Version: 1.1 (installed 16 Nov 2026)
- File and MD5: `fl27_write_guard.lua`  A1FCC57960DAC8ADC663A0408E98D56B
- Install: `SiderAddons\modules`, and `lua.module = "fl27_write_guard.lua"` as the first module in sider.ini.

Sider 7.3.3's `memory.write` sets every page it writes to PAGE_EXECUTE_READWRITE and never puts the old protection back. On the game's heap that leaves blocks with mixed page protections, which the game's allocator cannot release: it crashes at `FL_2027.exe+0x3FE2CD`. This module swaps in a `memory.write` that does the same write but sets plain read-write pages back to read-write afterwards; code pages and code caves keep the old behaviour. It must load before every module that writes memory. Needs `luajit.ext.enabled = 1` (it uses the global `ffi`; Sider's sandbox has no `require`). Written in the FL 20XX project's heap-crash chat (fix notes: `fl27-heap-crash-fix-2026-11-13`). The same notes recommend `jit.enabled = 0` in sider.ini against a separate LuaJIT 2.1.0-beta3 code-generation crash.

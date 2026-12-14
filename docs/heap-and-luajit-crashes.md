# Heap crash (+0x3FE2CD) and LuaJIT crash

From the heap-crash work, 13 to 16 Nov 2026. These are the reasons for `fl27_write_guard.lua` and for `jit.enabled = 0` in sider.ini.

## 1. Heap crash at FL_2027.exe+0x3FE2CD
### Evidence
- Windows Application log, event 1000: 22 crashes at `FL_2027.exe+0x3FE2CD` (0xc0000005) in five days, plus a few inside sider.dll and msvcrt.dll.
- Proven from Sider 7.3.3's `sider.dll` (the Lua memory library is embedded as text): `memory.write` loops over the bytes in 16-byte steps calling `VirtualProtect(p, 16, PAGE_EXECUTE_READWRITE, oldprot)`, then `ffi.copy`, and never restores `oldprot`. Every Lua write to game heap data leaves an executable page inside a read-write block. The game's allocator (dlmalloc) then fails to release such a block and writes into freed memory.
- No module caches `memory.write` in a local, so replacing the field on the shared `memory` table reaches all of them.
- Code caves are allocated executable (0x40) and are not affected.

### Fix
- `fl27_write_guard.lua` replaces `memory.write` with the same function, except that pages that were `PAGE_READWRITE` before the write are set back to read-write after it. Other pages keep the old behaviour. It must be the first module in sider.ini.
- v1.0 never ran: Sider's sandbox has no `require` (nor `pcall`). v1.1 uses the global `ffi`. Tested offline (LuaJIT 2.1, mocked VirtualProtect): bytes written across a page boundary, read-write page restored to 0x04, execute page left at 0x40.
- Better still in new code: write data with `ffi.copy` and use `memory.write` for code only.

## 2. LuaJIT crash (faulting module "unknown")
### Evidence
- Event 1000: faulting module `unknown`, read of address 0xFFFFFFFFA8574D98. RIP in LuaJIT machine code (Sider's LuaJIT is 2.1.0-beta3, GC64 build). Disassembly at the fault:
  ```
  mov dword [rdx+4], 0xfffd8001    ; store string TValue
  mov dword [rdx],   0xa8574d90
  test byte [rdx-8], 4             ; upvalue black?
  test byte [0xffffffffa8574d98], 3   <- fault: the string's mark byte, address cut to 32 bits
  ```
  This is `asm_obar` (write barrier for storing a constant string into an upvalue) using `emit_rma`, whose last fallback in beta3 encodes the address as a sign-extended 32-bit absolute. Any GC object more than 2 GB from LuaJIT's dispatch table hits it. Large Lua tables (a full copy of the player table) make that more likely.
- Upstream fix: LuaJIT commit 7e662e4 "x64/LJ_GC64: Fix emit_rma()". Not in Sider 7.3.3.

### Fix
- `jit.enabled = 0` in sider.ini (read by sider.dll): LuaJIT interprets every module and never emits machine code, so the faulty code generator never runs. No module changes.
- Cost: long Lua loops run slower; C-level work (ffi.copy, string.find, ReadProcessMemory) is unaffected.

# Sider and Master League knowledge base

From the CPU transfer AI work (to 13 Nov 2026, with later notes). Facts are marked **[seen]**, **[tested]** or **[inferred]**.

## Sider Lua sandbox: what you can and cannot do
- Missing: `pcall`, `select`, `require`, `setmetatable`, `next`, `print`, `loadstring`, `os.rename`, `os.remove`, and **coroutines**. A job written as a coroutine never runs; long work blocks the game until it finishes. **[seen]**
- Present: `ffi` (global, with `luajit.ext.enabled = 1`), `bit`, `io`, `os.date`, `memory` (read, write, pack, unpack). `unpack` may be absent; build strings with `table.concat`.
- A Lua file may hold at most 200 top-level locals. Put new functions in one table (`X.name = function`). **[seen]**
- A local used above its definition is a nil global at run time; offline syntax checks miss it. Scan the LuaJIT bytecode for global reads (GGET/GSET) before installing.
- `tonumber(s, 16)` stops at 32 bits. Parse long hex by hand. **[seen]**
- ffi declarations are shared between all modules. Declare Windows calls under private names: `int MYMOD_VirtualProtect(...) __asm__("VirtualProtect");`. A clash with another module's declaration gives "cannot convert" errors. **[seen]**
- Modules load only at game launch. Ini files can be re-read at run time if the module supports it.
- No way to rename or delete files: "set aside" means copy to a new name and empty the original.

## Techniques
**Command file.** The module polls `modules\<name>_cmd.txt` about once a second, runs the line, empties the file and writes the answer to its log. A script outside the game can drive a running game this way: write the command, wait for a new log line, read it.

**Dump and diff.** Dump the Master League block (about 60 MB) to a file before and after an action in the game; the changed bytes are the action. Names are plain text, so `find('Player Name') - 0x38` is the player record.

**Value search in live memory.** Search for a 4-byte value, or two values a fixed distance apart (far fewer false hits). Triples of hits close together in low memory are the search's own pattern inside Lua strings. A search for a pointer finds nothing in the exe's own data: image memory is skipped.

**Change one number, look at the screen.** Set one value, reopen the screen, compare. Always restore the value afterwards.

**Two copies, two values.** When a value exists in two places, write a different number to each and see which one the screen shows and which one survives save and load.

**Safe reads.** Do not read arbitrary memory with `IsBadReadPtr` + `memory.read`: the game can free the block in between and the fault kills the game (seen once, inside sider.dll, right after a load). Use `ReadProcessMemory(GetCurrentProcess(), ...)` through ffi into a reusable buffer; it returns failure instead of faulting. Walk regions with `VirtualQuery`; take committed, read-write, non-image regions.

**Safe writes.** Write data with `ffi.copy`; keep `memory.write` for code only (see `heap-and-luajit-crashes.md`).

**The game runs elevated.** `OpenProcess` from a normal process fails with access denied, so external memory tools do not work without admin.

**Offline tests.** Load the Lua module in Python with a mock `memory`/`ffi` built from a real dump, to test planning, ini parsing and career handling without the game. Anything that touches live heap memory cannot be tested this way.

## Master League memory map (stock FL27; for the GigaPack world see `gigapack-memory-offsets.md`)
ML context = `[[exe base + 0x3705E10] + 0x48]`. Offsets below are from that context. **[tested]**

**Players**: stride 0x17C.
| Offset | Field |
|---|---|
| +0x03..+0x1B | 25 abilities, 7 bits each |
| +0x07 bits 4-7 | position |
| +0x1C bits 0-5 | age |
| +0x22 | weak foot bits |
| +0x2C | key u64: low 16 bits slot, high 32 bits player id |
| +0x30 | player id |
| +0x38 | name |
| +0x12C | club field (club id x 16384 + extra bits); 0xFFFFFFFF = free agent |
| +0x138 | contract end date (u16 year, u8 month, u8 day) |
| +0x13C bits 0-3 | contract status; 4 = the game turns the player into a regen at the rollover |
| +0x147 | flags; bit 6 = at a club |
| +0x14C | previous club |
| +0x15C | salary, annual, units of 100 EUR |
| +0x164 | club again |
| +0x168 | contract start date |
| +0x174 | market value, units of 100 EUR |
| +0x178 / +0x179 | age / overall when the value was set |

- The value shown on screen = stored value x a factor from (current overall, current age) against the marker at +0x178/+0x179. Write the marker with every value write. **[tested]**
- Playing style = +0x1D bits 3-7; COM styles = 7 bits from bit 284; skills = 41 bits from bit 291.

**Teams**: stride 0x690; u32 ident at +0 = (team id << 14) | slot index, name at +4.

**Match records**: 596 bytes = 52 header (competition u16 at +20, date +24, home/away identity +36/+40) + two 272-byte team blocks of 17 entries x 16 bytes (key u64, goals u8, assists u8, u16, u32 with rating x10 in bits 7-13). Simulated matches store 11 starters. Cleared at season rollover for European leagues. **[seen]**

## Outside the ML block (heap objects; address changes every session)
- **Own-club contract**: 24 bytes {+0 id, +4 player id, +8 end date, +12 salary, +16 release fee /100 EUR (0 = none), +20 0}. The Release Fee screen reads it and an edit survives save and load. CPU players have none. **[tested]**
- **Deal record** (one per bid or per talks): {+0 selling club field, +4 slot, +8 player id, +0x0C fee /100 EUR, +0x10 fee again, +0x14 `ff ff 00 00`, 24 zero bytes}, a 0x40 chunk. It stays after talks fail. **[seen]**
- No stable pointers to these were found. Find them by content, checked against the player table.

## Game behaviour
- Ratings: the game only changes them by age (20 and under about +0.8 Dec to Jun and +1.3 at rollover; 32 and over about -1). The manager's own club gets no rollover step. **[seen]**
- On 1 July the game's rollover runs after a module's first tick of that day. Do season work the day after. **[seen]**
- Every player is one year older on 1 January.
- About 1,100 to 1,300 retired players come back each July as 16-year-olds with the same id, name, club and position, about 6.5 points lower; players released on 1 January come back from about 3 January. Anything keyed by player id must treat a drop in age as a new player. **[seen]**
- Release clauses: a CPU player's clause is computed when viewed, as a multiple of the value on screen; the multiple differs by player. An own-club clause is a contract value. **[tested / seen]**
- A CPU bid's fee is stored, not derived from value. **[tested]**
- Real starts (one season, 585 clubs, cups included): a club's best-rated player starts a median 67% of its games, the 11th 45%, the 18th 32%, the 25th 17%.

## Traps that cost time
- A module keyed only by club id shares its files between two careers at the same club. Key by career and check the date going backwards.
- Testing new code before the game was restarted: modules exist only after a launch.
- A value search that matched by coincidence (a fee equal to the market value). Use a stricter signature before concluding.
- Predicting before measuring. Several predictions were wrong; the tests were right.
- Windows line endings in files written in game break naive parsers offline.
- Research dumps pile up (60 MB each).

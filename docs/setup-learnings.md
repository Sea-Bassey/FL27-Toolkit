# Setup learnings (Admin, November 2026)

From three weeks of installing, layering and debugging a FL27 setup with about 120 Sider modules, the GigaPack world and our own modules.

## sider.ini
- The first `cpk.root` listed wins when two roots serve the same file. Our database layer sits directly above the Mod Studio world for that reason; hand-picked faces sit above face packs, which sit above older minifaces.
- Keep the file CRLF and UTF-8 without BOM. Put comments on their own line (`; ...`) or as a prefix that disables a line (`;[reason, date] lua.module = ...`). Trailing comments on active lines were not trusted.
- `lua.module` order matters in three ways we hit:
  1. A module that needs a library must come after it. `slide-turf.lua` listed above `lib\nesalib.lua` failed at init with "nesalib not found" **[seen]**.
  2. A module that hooks the frame can starve the ones after it. MatchFocus 2.1.11 stopped `display_frame` for every module loaded after it **[tested]**.
  3. `fl27_write_guard.lua` has to be first so every later `memory.write` goes through it.
- FL Mod Studio rewrites its own block of sider.ini on every Build and restores its modules (for example `fl26regen.lua`). Any edit to its files has to be redone after a Build.

## Finding the cause of a crash or a dead game
- Windows Application log (event 1000) names the faulting module and offset. That told apart a Sider crash (`sider.dll`), a Mod Studio module crash on exit (`fl26match.dll` +0x4c0d, harmless) and a game heap crash (`FL_2027.exe+0x3FE2CD`).
- `sider.log` shows which modules started, which refused (`PROBLEM: ... "init" function returned an error`), and which files were served last before a freeze. A freeze right after a cutscene file pointed at the pack that served it.
- Change one thing per test and keep a backup of each step. One evening's "no input after installing a batch" looked like the new mods; turning modules off one by one showed it was a different module updated in the same minute. A log line that seemed to blame one module (a second swap chain next to another module's log line) was disproved by the next session's log.
- A module that grabs a Direct3D swap chain should take the game's own (the one whose window is the game window), not the most recent one logged.

## The 27.1.2 update
- Compared with 27.1.1: same PE timestamp and entry point, same 19 sections at the same addresses, one new section `.smk` at the end, so SizeOfImage grew from 0x1B9A6000 to 0x1BBA6000. Seven small code patches (jumps into `.smk`) and 28 small table edits in `.rdata` **[seen]**.
- Modules that only check SizeOfImage refused to start although every address they use was unchanged. Accepting the new size was enough for two of them **[tested]**. A module that hooks one of the seven patched spots cannot be fixed that way.
- The update's new database (608 new players, squad moves, rating changes) sits in `download\data_s26272.cpk`, below any livecpk root that serves the same files. It does not reach the game through our override layer until it is merged. Rebuilding the Mod Studio world does not pick it up either: Mod Studio builds from its own stored tables **[tested]**. `tools/db12` extracts it (WESYS blobs inside the cpk) and merges it.

## Database layer on top of a Mod Studio world
- `Player.bin` records are 312 bytes, `PlayerAssignment.bin` 16 bytes `<IIIHBB` (entry, player, team, u16 = (shirt - 1) | order << 10). Boot and glove lists are 8-byte (player id, item id), WESYS-zlib.
- **Squad order decides who starts**: when Edit data is created, the first 11 of a squad fill the formation's slots. Restored squads in an older order put a keeper at centre-back **[seen]**. `order_fix` puts the world's order first.
- For the 745 base clubs the Edit file then keeps its own line-ups and tactics, and those win over the database **[tested by the tactics work]**. A "Create Edit Data" wipes them.
- Merge rules that kept things sane: never put a player in two club squads, keep squads between 18 and 40, unique shirt numbers per club, apply an update's change only where our own data still matched the old version.

## PRDX (Body Style Evolved)
- `content\prdx\config.txt`: lines `playerid=Add-on,Add-on`, CRLF, UTF-8 without BOM, read at game start.
- An add-on only shows if the player's kit-style bits use that model part (for example the sock length) **[seen]**.
- Grip socks are meant to be worn with a sock add-on, and medium or long grips clip through short socks (PRDX's own add-on descriptions). Giving every grip-sock player a sock add-on of his own sock length removes the clipping.

## Minifaces for a Mod Studio world
- The GigaPack minifaces pack needs its players moved from `newfaces` to `newfaces3d` in `modules\fl26world.txt`. A Build rewrites that file, so the step has to be rerun (`tools/minifaces`).

## Stadium and scoreboard add-ons
- Stadium-server add-ons live in `content\stadiums\<stadium>\AddOn\<addon>\<stadium slot>\<Season_Time>\<Weather>\...` and are listed in `addon_config.ini`. Packs made for another stadium set use that set's slot numbers: lighting and effect files (`bg\stNNN\...`) only fit a stadium with the same slot. The generic colour grading and pitch textures can be moved to another slot.
- The scoreboard server serves any `common\menu` file for the competition its scoreboard is mapped to. A font shipped as a global `cpk.root` replaces every font in the game; inside the scoreboard folder it only applies to that competition.

## Menus
- Menu art `.bin` files are afp apk texture bundles (TXP2 table, Okumura LZSS). Layout `.bin` files are tied to the game build: a menu pack's layouts built for another build garbled the FL27 menus **[seen]**. Navigation is in script flow JSONs under `common\script\flow\` (events with a `to` target).

## Sider memory writes
- Sider 7.3.3's `memory.write` leaves written pages executable. Write data with `ffi.copy` and keep `memory.write` for code, or load `fl27_write_guard` first (see `heap-and-luajit-crashes.md`).

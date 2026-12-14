# Install guide (from a clean FL27)

Close the game before every step. Back up `SiderAddons\sider.ini` and your save folder first.

## 1. Game and Sider
1. Install SP Football Life 2027 and update it to **27.1.2**. Start it once.
2. Sider ships with FL27 (`SiderAddons`). We tested on 7.3.3. In `sider.ini` make sure these are set:
   ```
   lua.enabled = 1
   livecpk.enabled = 1
   luajit.ext.enabled = 1
   match-stats.enabled = 1
   jit.enabled = 0
   ```
   `jit.enabled = 0` avoids a LuaJIT 2.1.0-beta3 crash we hit with large Lua tables (see `modules/fl27_write_guard/VERSION.md`).

## 2. Third-party content (not in this repository; get it from its authors)
- **FL Mod Studio** (Matozanato) and the **GigaPack 1.0** world: build the world in Mod Studio (we trimmed it to 54 leagues). Most of our modules are mapped for its memory layout.
- Optional, as in the original setup: PRDX (Body Style Evolved), Sider Mod Menu 1.2 (TwanVRI; Technical Area needs it), face packs, kit packs, scoreboard server packs, Turf Evolution, RealAddedTime, ExPlayerBoo, KickoffToss, Custom Celebrations. None of our modules need them.

## 3. Our database layer (optional but used by the original setup)
`tools/database-layer` rebuilds the original setup's ratings, rosters, free-agent placement, market values, skill cards and boots on top of your Mod Studio world, and merges the 27.1.2 database changes (`db12`). It reads your own game files.
1. Edit the folder paths at the top of each script (`S`, `L`, `LC`, `W`, `OUT`, `B`).
2. Put `tools/common` where the scripts' `sys.path.insert` lines point.
3. Run `Test only (installs nothing).bat` first. It builds and compares and installs nothing.
4. Run `Reapply after Build.bat`. It backs up first and installs into `livecpk\FL27_GigaPack_Overrides`, `FL27_Database` and `FL27_Boots`. Run it again after every Mod Studio Build.
5. After every Mod Studio Build also: run `tools/minifaces/minifaces_newfaces3d.py` if you use the GigaPack minifaces pack, and re-apply the `fl26regen.lua` edit from step 5.

## 4. Our modules
Copy each `modules/<name>/` folder's files (not the VERSION file) into `SiderAddons\modules`.

## 5. sider.ini lines, in this order
`cpk.root` lines (first listed wins):
```
cpk.root = ".\livecpk\FL27_GigaPack_Overrides"   ; above the world
cpk.root = ".\livecpk\_FL26Megapack"             ; Mod Studio world
cpk.root = ".\livecpk\FL27_Database"
cpk.root = ".\livecpk\FL27_Boots"
```
`lua.module` lines, relative order:
```
lua.module = "fl27_write_guard.lua"      ; first module of all
lua.module = "modmenu.lua"               ; Sider Mod Menu, if used (before technical_area.lua)
lua.module = "BootRotation.lua"
lua.module = "fl27_ai_transfers.lua"
lua.module = "fl27_regens.lua"
lua.module = "fl27_budget.lua"           ; after fl27_ai_transfers (reads its tiers file)
lua.module = "fl27_joinattack.lua"
lua.module = "technical_area.lua"        ; other repository; needs transfers v76+
```
- MatchFocus (third-party) must be off or loaded after `fl27_regens` and `fl27_budget`: version 2.1.11 stops other modules' frame events.
- If Mod Studio's `fl26regen.lua` is installed: set `local FLAGS = 0` and insert `do return nil end` before `hidden = hidden + 1` in `m.rewrite`, or both regen systems rename regens. Mod Studio restores that file on every Build.

## 6. Tactics (optional)
`tactics/` builds and installs club tactics into your Edit file and an override `Tactics.bin` / `TacticsFormation.bin`. Needs Python 3 with numpy, your Edit file and its key (not shipped), `tools/common` and `tools/database-layer/fa1.py`. Edit the paths at the top of `build_batch1.py` and `verify_batch1.py`, then run `Install tactics.bat` with the game closed. The installer stops if the verifier fails. Note: a "Create Edit Data" in the game wipes these tactics.

## 7. Start a new Master League
Database and roster changes reach new careers only.

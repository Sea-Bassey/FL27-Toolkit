# FL27-Toolkit

Our own Sider modules and build tools for **SP Football Life 2027** (PES 2021 engine), as used in one long-running Master League setup. It is meant to let someone else rebuild that setup on their own copy of the game.

Technical Area, the in-game manager app, lives in its own repository: [Sea-Bassey/Technical-Area-FL27](https://github.com/Sea-Bassey/Technical-Area-FL27).

## What is in here
| Folder | What | Version |
|---|---|---|
| `modules/fl27_ai_transfers` | CPU transfer AI for Master League (a port of LM AI Director 1.3.0): CPU clubs buy, sell, loan, release and sign free agents through the game's own transfer code; release clauses; season-end rating and value changes; a read and write interface (`ctx.fl27.transfers`) for other modules | v123 |
| `modules/fl27_friendlies` | Puts your club into one of the game's own Master League summer pre-season tours; All-Star match against a World Selection side after a trophy | 0.5.4 |
| `modules/fl27_regens` | Master League regens get a new identity: name from a nationality name bank, potential, abilities, style, skills, contract | 1.32 |
| `modules/ML_FastForward` | Master League fast forward to a date (the game runs its own days); Technical Area's Continue and sim-to-date use it | 1.9 |
| `modules/fl27_ml_home` | ML home screen arranged around Technical Area (a Technical Area menu item), with its flow and layout files | 0.6.0 |
| `modules/fl27_budget` | Board budgets for the human club: yearly grant against a pre-season expectation, wage ceiling cap | 6.16 |
| `modules/fl27_joinattack` | Re-picks CPU clubs' three corner attackers when squads change | release 17 Nov 2026 |
| `modules/fl27_write_guard` | Fixes the heap crash at `FL_2027.exe+0x3FE2CD` caused by Sider's `memory.write` | 1.1 |
| `modules/BootRotation` | Boot colourways change each Master League season | 2.0 |
| `tactics` | Builder for research-based 2026/27 tactics (448 clubs, 24 leagues), verifier, installer, Lua decoder of the in-memory tactics record | release 25 Nov 2026 |
| `tools/database-layer` | Rebuilds our database layer (ratings, rosters, free agents, values, skill cards, boots) on top of a Mod Studio world, plus the 27.1.2 database merge (`db12`) | |
| `tools/common` | Shared Python libraries: save crypter, `Player.bin` reader, Edit-file player and tactics layouts | |
| `docs` | What we learned on the way: Sider sandbox limits, Master League memory map, GigaPack offsets, the hidden potential table, the heap and LuaJIT crashes, how the modules share a career, setup notes. Start at `docs/README.md` | |
| `pages` | Interactive HTML pages: tactics board, board budget model, player value calculator. See `pages/README.md` | |
| `tools/db12`, `tools/prdx`, `tools/minifaces`, `tools/music` | One-off helpers (27.1.2 database extraction and compare, PRDX add-on assignment, GigaPack minifaces step, FC26 soundtrack to mp3) | |

Each module folder has a `VERSION` file with the version, MD5 and what it does and needs. `MANIFEST.md` lists the MD5 of every file.

## What is NOT in here
No game files or anything extracted from them (database files, appearance, boot lists, saves), no Edit-file key, no third-party mods or packs (GigaPack, FL Mod Studio, PRDX, faces, kits, scoreboards, menus, gameplay packs, sounds). `INSTALL.md` says where to get them. The tools build our data from **your own** game files.

## Requirements
- SP Football Life 2027, game version **27.1.2** (`FL_2027.exe`, file version 27.0.0.0).
- Sider: tested on **7.3.3**. The transfer module v76 has also started on 7.4.1. Needs `lua.enabled = 1`, `luajit.ext.enabled = 1`, `jit.enabled = 0` (LuaJIT 2.1.0-beta3 miscompiles hot counting loops, which gives wrong numbers, not only crashes), and for the transfer module's match guard `match-stats.enabled = 1`.
- The Mod Studio GigaPack world for the memory layout most modules are mapped for (stock and Carabao layouts are also recognised by the transfer, regen and budget modules).
- Python 3 with numpy for the tools and the tactics builder.

## Versions Technical Area expects
- `fl27_ai_transfers` **v76 or later** (reads status, club_summary, league_table, leaders, squad, club, fixtures, competitions, player, tactics, find_players, find_clubs; writes set_tactics, set_form, set_unavailable).
- `fl27_budget` **6.11** (optional; status with expectation, budgets, wage ceiling).
- `fl27_regens` **1.32** (optional; status, potential).
- `fl27_friendlies` **0.5.4** (optional; tour join switch, last_join for the invitation letter, All-Star offer, accept and decline).

## Known limits
- `fl27_joinattack` only knows the stock and Carabao memory layouts (1,600-team table). On the GigaPack world (8,000-team table) it does nothing. A port is possible but not done.
- The tools and the tactics builder have the original author's folders hard-coded at the top of each script. Edit those lines before running them. (A shared config file is planned.)
- Everything was built and tested on one PC. Back up your saves and `SiderAddons` before installing anything.

## Licence
MIT for our own code (`LICENSE`). Code ported from other projects keeps its licence; see `CREDITS.md`.

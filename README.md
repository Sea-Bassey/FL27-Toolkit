# FL27-Toolkit

The Sider runtime modules for **SP Football Life 2027** (PES 2021 engine) that power [Technical Area](https://github.com/Sea-Bassey/Technical-Area-FL27), the in-game Master League manager app. They are shipped as compiled **LuaJIT bytecode**; the source is not published.

Technical Area bundles these modules in its own download, so most people never need this repository directly. It is here as the canonical home of the modules, their settings and their versions.

## Modules
| Module | What | Version |
|---|---|---|
| `fl27_ai_transfers` | CPU transfer AI for Master League (a port of LM AI Director 1.3.0): CPU clubs buy, sell, loan, release and sign free agents through the game's own transfer code; release clauses; season-end rating and value changes; a read/write interface (`ctx.fl27.transfers`) for other modules | v141 |
| `fl27_regens` | Master League regens get a new identity: name, potential, abilities, style, skills, contract | 1.43 |
| `fl27_budget` | Board budgets for the human club: yearly grant against a pre-season expectation, wage-ceiling cap | 6.20 |
| `fl27_friendlies` | Puts your club into the game's summer pre-season tours; All-Star match against a World Selection after a trophy | 0.5.4 |
| `fl27_ml_home` | ML home screen arranged around Technical Area, with its flow and layout files | 0.6.3 |
| `ML_FastForward` | Master League fast-forward to a date (the game runs its own days); Technical Area's Continue and sim-to-date use it | 2.9 |
| `fl27_write_guard` | Fixes the heap crash caused by Sider's `memory.write` | 1.1 |
| `fl27_game` | Tells the other modules which game is running and where its career data is; the transfers, regens and budget modules need it | 1.0 |
| `fl27_joinattack` | Re-picks CPU clubs' corner attackers when squads change | release 17 Nov 2026 |
| `BootRotation` | Boot colourways change each Master League season | 2.1 |

Each module folder has a `VERSION` file (version, MD5, what it does and needs). `MANIFEST.md` lists the MD5 of every file.

## Requirements
- SP Football Life 2027, game version **27.1.2**, started through Sider (tested on **7.3.3**).
- In `sider.ini`: `lua.enabled = 1`, `luajit.ext.enabled = 1`, `jit.enabled = 0` (LuaJIT 2.1.0-beta3 miscompiles hot counting loops), `livecpk.enabled = 1`. The transfer module's match guard also needs `match-stats.enabled = 1`.
- The transfer, regen and budget modules know the standard game, the Carabao layout and the GigaPack. `fl27_friendlies` needs the GigaPack.

## Install
See `INSTALL.md`. The easiest route is the Technical Area download, which installs these modules for you.

## Licence
PolyForm Noncommercial 1.0.0 for our own code (`LICENSE`): free to use and share, not for commercial use. Code ported from other projects keeps its own licence; see `CREDITS.md`.

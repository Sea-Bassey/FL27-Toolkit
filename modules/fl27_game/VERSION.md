# fl27_game

- Version: 1.0 (25 Dec 2026)
- File and MD5: `fl27_game.lua`  9F3E3002E99E28F6C408A3E60AAFD468
- Install: `SiderAddons\modules`, and `lua.module = "fl27_game.lua"` in sider.ini after `fl27_write_guard.lua` and before `fl27_ai_transfers.lua`, `fl27_regens.lua` and `fl27_budget.lua`. Those three stay off without it.

Tells the other modules which game is running (SP Football Life 2027, SP Football Life 2026 or PES 2021) and where its Master League data is: the one table of career addresses, for the standard game, the Carabao Cup bundle and the GigaPack world. It only reads. When the game's code is not the one our modules know, `ctx.fl27.game.writes` is false: careers are shown and nothing is changed.


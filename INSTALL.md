# Installing the modules

The simplest way to get these modules is the **Technical Area** download, which bundles and installs them for you: https://github.com/Sea-Bassey/Technical-Area-FL27

To install a module by hand:

1. Close the game.
2. Copy the module's files (the `.lua` and any `.ini`) from its folder in `modules/` into `SiderAddons\modules`.
3. Add its line to `SiderAddons\sider.ini`, in this load order:
   `fl27_write_guard.lua`, `fl27_game.lua`, `fl27_ai_transfers.lua`, `fl27_budget.lua`, `technical_area.lua`, `fl27_ml_home.lua`, `ML_FastForward.lua`.
4. Make sure `sider.ini` has `lua.enabled = 1`, `luajit.ext.enabled = 1`, `jit.enabled = 0`, `livecpk.enabled = 1` (and `match-stats.enabled = 1` for the transfer module's match guard).
5. Start the game through Sider.

The modules are shipped as compiled LuaJIT bytecode and load in Sider's own LuaJIT. Keep `jit.enabled = 0`.

Each module's `VERSION` file lists what that module does, what it needs and the MD5 of its files. Back up your saves and `SiderAddons` before installing anything.

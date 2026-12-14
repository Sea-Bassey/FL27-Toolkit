# BootRotation

- Version: 2.0 (installed 11 Nov 2026)
- File and MD5: `BootRotation.lua`  66F2E38B (full hash in MANIFEST.md)
- Install: `SiderAddons\modules`, `lua.module = "BootRotation.lua"` in sider.ini.

Players change boot colourway each Master League season. While a Master League is loaded the module reads its date; when it moves into a new season (1 July) it steps to the next boots-list variant (`livecpk\FL27_Boots\boot-rotation\BootsList_NN.bin`) and remembers it in `boot-rotation\window.txt`. About 20% of players get another colourway of their own boot line; brand and line never change. The new boots show from the next game start. The variants are built from the user's own boot lists by `tools/database-layer` (they are game data, not shipped). Needs Sider 7 with `luajit.ext.enabled = 1`.

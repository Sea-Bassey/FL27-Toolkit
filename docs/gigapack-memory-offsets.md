# Memory offsets in the GigaPack world (FL Mod Studio caps)

From the regens work, 20 to 24 Nov 2026.

FL Mod Studio's `fl26caps.lua` (loaded with any Mod Studio world, here GigaPack 1.0) enlarges the Master League block and moves every table in it. A module that reads the block at stock offsets reads garbage in this world: on the first GigaPack career launch the regen and budget modules found no career at all.

fl26caps prints every patch as `old -> new` in `SiderAddons\sider.log` (caps set `...teams8000.coaches10000.regulations2000.m131000.f30000`, block size 0x1877068 -> 0xb877f68). The block is still `cx = [[base+0x3705E10]+0x48]`. These numbers hold for this caps set only: check sider.log after any Mod Studio update.

| Field | Stock FL27 | GigaPack world (caps) |
|---|---|---|
| Player records (stride 0x17C) | cx + 0 | cx + 0 (capacity 30,001 -> 180,017) |
| Player count (u32) | 0xD0BCE8 | 0xB6C3CCC |
| Team count (u32) | 0xD0BCEC | 0xB6C3CD0 |
| Team records (stride 0x690) | 0xADF4BC | 0x4942170 |
| Date (u16 year, u8 month, u8 day) | 0x1642A24 | 0x49145EC |
| Human club | 0x1642A2C | 0x49145F4 |
| Transfer budget | 0x16ECBF4 | 0x41B9374 |
| Wage ceiling | 0x16ECC08 | 0x41B9388 |
| Other salary field | 0x16ECC10 | 0x41B9390 |
| Hidden potential side table | 0x1676324 | 0x4142AA4 (capacity still 25,001) |
| Calendar base | 0x16038A8 | 0x43437F0 |
| Coaches | 0xC4CA0C | 0x5613570 |
| Fixtures | 0xD65F64 | 0xA7E2750 |

Rule of thumb from the patch list: the "lower tail" (old 0x16705A8 and up) moved by +0x2ACC780; "past the calendar" (0x1642A1C...) to 0x49145E4...; the counts block (0xD0BCE8...) by +0xA9B7FE4. Anything not listed: grep sider.log for `fl26caps: [` and the old offset.

## Detecting the layout
Detect by player and team counts AND a sane date at each candidate offset; try caps first and log which layout was found.

## The human club field
- It holds the team ident ((team id << 14) | slot). Right after a save is loaded it often reads 0xFFFFFFFF (or 0), valid only for a moment, until a game day passes. Treat unset as "not yet".
- It can be readable before the save's player table is in place: wait until the player count is the same at two ticks a couple of seconds apart before reading players.
- After loading a second career in the same session the field was sometimes never caught. A fallback that worked: the manager contract record at cx + 0x428216C (`{0, start date, end date, club ident, 4, ...}`), accepted only if the team row (ident % 16384) holds that ident.
- The same ident also appears in calendar entries next to the field (0x4914634, 0x4914694...): do not use those.

## Consequences
- The side table still has room for only 25,001 players, so most players in a large world have no own potential entry.
- The player table is about 51 MB for 135,000 players: reading it whole each game day costs time and memory.
- `fl27_joinattack` still only knows the stock and Carabao tables, so it does nothing in this world.

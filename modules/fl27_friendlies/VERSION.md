# fl27_friendlies

- Version: 0.5.4 (installed 4 Dec 2026)
- File and MD5: `fl27_friendlies.lua`  E3B39D35F01778A1D090FA659638FA3F
- Install: `SiderAddons\modules`, and a `lua.module = "fl27_friendlies.lua"` line in sider.ini after `fl27_ai_transfers.lua`.

Puts the human club into one of the game's own Master League pre-season tours. Each season the game draws two summer tour groups (competitions 105 and 107, four clubs each, matches on 2, 5 and 8 August, shown as "Pre-season friendly Cup" in the Schedule). Once a game day, while a summer group's matches are all still to come and the user is in no tour, the module swaps the user's club in for a random club of a group whose dates do not clash with a user match. It rewrites the club in the competition records, the calendar and the three tour table lists the Standings screen reads. The winter tour (106) is left alone.

All-Star match: after a trophy, Technical Area can invite a World Selection side (team id 5129, filled with the best players per position by overall or match rating) into the next summer's tour. It needs `fl27_ai_transfers` v102 or later for `best_players`; with an older transfer module the invite reports that and nothing else changes.

All-Star crest: `allstar\common\render\symbol\flag\e_005129_f*.png` (128, 256 and 512 px) is the laurel "WORLD XI" crest chosen for World Selection (14 Dec 2026). Copy the `common` folder into a livecpk folder listed above `Logos_FL27` in sider.ini (for example `Emblem Updates FL27`). The game reads team 5129's emblem as `e_005129_f`, not `emb_5129` in `emblemLc` (that folder holds competition logos). Checked in FL27 on 21 Dec 2026: the Schedule and the match screen show it.

Interface `ctx.fl27.friendlies`: `version`, `enabled()`, `set_enabled(on)`, `last_join()` (day, comp, comp_name, opponents, text of the invitation in the player's language), `allstar_enabled()`, `allstar_set_enabled(on)`, `allstar_set_rule("overall" | "match_rating")`, `allstar_invite(when)`, `allstar_offer()`, `allstar_accept()`, `allstar_decline()`, `allstar_scheduled()`.

Research commands, one per line in `modules\fl27_friendlies_cmd.txt` (answers in `modules\fl27_friendlies.log`): `tours`, `joindry|<comp>|<team id>`, `join|<comp>|<team id>`, `allstar`, `allstaroffer`.

Needs FL27 27.1.2, Sider 7.3.3 with `luajit.ext.enabled = 1`, and the GigaPack (Mod Studio caps) layout; the stock layout is not mapped.

Status: the automatic summer join passed in game from 0.4 on. The All-Star invite passed offline only. Open: one tour match opened with blank teams after skipping days through Technical Area; the game's own menu path is still to be checked.


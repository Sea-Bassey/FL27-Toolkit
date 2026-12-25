# ML_FastForward

- Version: 2.9 (25 Dec 2026: closes the Forward Time menu after No; 2.8: No to the game's question ends the run; 2.7: a start waits for the home screen; 2.6: goes on when the game stops before the target; 2.5: stops on the chosen date also when it has no match or big event; 2.4: 2.1 as copied from the test PC 11 Dec 2026, plus the stop at kick-off and the old command left alone, both 23 Dec 2026, and confirm held back while days run, 24 Dec 2026)
- What: Master League fast forward to a date; the game runs its own days. Technical Area's Continue and sim-to-date write its bridge files (content\ml-immersion\bridge).
- Credit: the day-loop hook was found and documented by Crow aka KonEllin (dynamicrealism.net, DR UCL League Phase "H17"); this is a small standalone version of it.
- Install: SiderAddons\modules\ML_FastForward.lua, and lua.module = "ML_FastForward.lua" in sider.ini.
- Make the folder `SiderAddons\content\ml-immersion\bridge` if it is not there. Without it, orders from Technical Area never arrive.

# Changelog

## 2026-12-25: ML_FastForward 2.9
- **After No the game stands in its Forward Time menu**, not at the home screen, so 2.8 waited there. The menu is closed after three seconds and the run ends, and its reason is written together with its end: Technical Area showed no note. Seen in the game on 2.8 (Yes went on as it should).

## 2026-12-25: ML_FastForward 2.8
- **No to a question the game asks during a run ends the run.** It stayed armed, also through a save loaded after it. Three seconds back at the home screen without a new day end it now; after Yes the run goes on as before. Seen in the game on 2.7.

## 2026-12-25: fl27_ai_transfers v141
- **The nation of a player whose country has an id over 255** (Serbia, Montenegro, Kosovo, Taiwan) was read one byte short: Djordje Petrovic stood as "FK Partizan" with a wrong flag. The GigaPack marks that club like a national team, so a name that is a country's now goes first. The rule of a challenge by nation reads the same. Seen in the game on v140.

## 2026-12-25: ML_FastForward 2.7
- **An order from Technical Area is no longer lost when the game's menu cannot be read at that moment.** Seen on the first Continue of a new career: the run was armed, nothing was pressed, and Technical Area then opened the empty match menu. The start waits for the home screen now.

## 2026-12-25: ML_FastForward 2.6
- **A run that the game ends early goes on.** Aimed at 22 August, a standard game was back at its menu on the 21st with the run still armed, and nothing pressed on. After three seconds at the menu without a new day, Forward Time is pressed again. If the same day does not pass after three goes, the run ends and says so.py`), not yet in the game.

## 2026-12-25: fl27_ai_transfers v140
- **Results, scorers and form** could stay empty after a save was loaded. The list of the season's matches is made once a week, and when it was made while the game was still reading the save it was empty or short, and kept. The module now sees that more matches are there and makes it again. Seen in the game on 0.99.203.

## 2026-12-25: fl27_ai_transfers v139
- **Market values of players rated 76 to 85** were up to 0.4% too high in a standard game: one number of the game's sum was misread (1,849,488 for 1,850,000). Biancone showed 18.00M where the game shows 17.948M. The other ten players v138 called one rating point apart are right in the game: the list they were compared with had other ratings.

## 2026-12-25: fl27_ai_transfers v138
- **Market values in a standard game** are the game's own. Its database has none, and the game works each one out: from the rating and the age, then position, fame, the club's rank, standing and form. The module does the same sum now, in place of a curve fitted to 76 values. Compared with those 76 on a real career: 65 within 1%, ten more are one rating point apart, and one has a stored value, which is used as it is. The curve was a quarter or more off for 12 of them.
- `fl27_game.lua` knows where the ranks of the clubs are.

## 2026-12-25: fl27_ai_transfers v137
- **Formations of other clubs** carry the name the game's Game Plan shows. It goes by positions alone, in four lines: defenders; DMF and CMF; LMF, RMF and AMF; wingers and strikers. v136 went by depth and gave another name for 686 of 1,566 clubs (Everton 4-1-2-3, 4-3-3 in the game). The rule fits all 15 ready-made formations in the game's own list.

## 2026-12-25: fl27_ai_transfers v136
- **Formations of other clubs** are named from where the men stand, by the same rule as Technical Area's own pages. A 4-4-2 read 4-2-2-2. Checked against two line-ups read in the game.

## 2026-12-25: ML_FastForward 2.5
- **Continue to a date stops on that date**, also when it has no match or big event. The day loop stopped there, but three later steps of the game asked again how important the day is and ran on to the day before the next match. They now hear that the day matters, once the loop has stopped on the chosen date. Match days and normal play get the game's own answer. If the game's code differs at one of the places, nothing there is changed.
## 2026-12-25: fl27_budget 6.20
- **The budgets after loading a save again.** With the same day loaded a second time in one session the module kept the figures of the first load and answered without them until the next day. Technical Area waits for them.

## 2026-12-25: fl27_ai_transfers v135
- **National teams in a standard game** are found: that game sets the top bit of the byte that tells them from clubs. Call-ups are known there now, and national teams with a league number no longer count as clubs of a league.
- **Log**: an identical trial signing is written once a session. It was a line every minute.

## 2026-12-25: fl27_ai_transfers v134
- **Release clauses at CPU clubs in a standard game.** The rule starts from a player's value, the standard database has none, and so nearly everyone was told he has no clause. The value is worked out now, once a session. Careers already running get their clauses too.

## 2026-12-25: fl27_ai_transfers v133, fl27_budget 6.19
- **Player values in a standard game** follow the ones the game shows (they came out at about half). Fitted to 76 values read in the game.
- **Country names** come from the list by id where the career holds no national teams. Without its league's country, Technical Area reckoned a club's income far too low.
- **The board's target** is known on the first day of a career.
- The `peek`, `ptr`, `set` and `find` commands read their addresses again.

## 2026-12-25: fl27_ai_transfers v132
- A standard game's database has no market values: the game works them out for its own screens, and ours said 0. The module now works out its own from rating, age, position and league (close to the game's, not the same). Fees and wages of other clubs' moves use it too. Nothing is written over the game's own values at the season's end.
- Competition names: some leagues read "????" in a standard game.

## 2026-12-25: fl27_game 1.0, fl27_ai_transfers v131, fl27_budget 6.18, fl27_regens 1.43, BootRotation 2.1
- New module `fl27_game.lua`: which game is running and where its career data is, in one place. The transfers, budget and regens modules read the career through it and need it above them in sider.ini.
- Standard game (no GigaPack): squad, league tables, leaders, results, fixtures, competitions, Game Plan, job offers and season-end ratings, which only worked in the GigaPack world.
- `BootRotation` takes the date from `fl27_game.lua`. It read the standard game's place only, so in the GigaPack world the boots never changed.
- `fl27_ai_transfers.ini` ships with `research commands = no` again.
- SP Football Life 2026 and PES 2021 are recognised but untested. Where the game's code is not the one we know, careers are shown and nothing in the game is changed.

## 2026-12-24: fl27_budget 6.17
- `status()` gives the new transfer budget and wage ceiling at once after `set("add_transfer")` or `set("add_salary")`. They showed only from the next day, so after a change of club Technical Area had the old club's money for a day. What is written to the game is unchanged.

## 2026-12-24: ML_FastForward 2.4
- While the days of a mode B run pass, the game does not see A or Start on the controller. Its own boxes still come up behind the still picture, and a stray A accepted a manager job at another club. Both buttons come back when the run is over and they have been let go, or when no day has passed for 10 seconds. The keyboard is not held back. The controller hook was tested in an emulator against the old one.

## 2026-12-23: ML_FastForward 2.3
- A command file left by an earlier session no longer starts a run when the game starts; only commands written after that count.

## 2026-12-23: ML_FastForward 2.2
- A run in mode B ends at the kick-off of a match played by hand. In a test the hook was still armed after such a match; the days ran on while the game was still writing the match into the career, and the game closed.

## 2026-12-21: Ratings Lab
- Ratings Lab, a web app that reshapes how overall ratings are spread in your own `Player.bin`, is out in its own repository, `Sea-Bassey/ratings-lab`, and runs at https://sea-bassey.github.io/ratings-lab/. It uses the overall formula from `fl27_ai_transfers`.

## 2026-12-21: ML Home 0.6.2
- New layout `hub`: the game's own home page in the shape of Technical Area's Matchday hub, with the fixtures strip on top, the journal and news under it, and the table and followers on the right. Nothing is hidden. Choose it with `layout=hub` in `content\fl27-ml-home\settings.txt`.

## 2026-12-21: All-Star crest
- The World Selection crest as the game reads it (`e_005129_f*.png`), in `modules/fl27_friendlies/allstar`; it replaces the game's round "ALL STAR" badge in the Schedule and the match screen.

## 2026-12-21: ML Home 0.6.1
- Opens Technical Area on its home page (the Matchday hub) instead of the Office.
- `auto_open after` also opens Technical Area once when a career has just loaded. Needs Technical Area 0.99.79.

## 2026-12-23: fl27_regens 1.42
- Academy levels: 93 clubs known for their youth work get better regens than their first team's strength alone gives, in three levels. For each level: rating +0.5, potential +1 (not for gems), chance of a gem x1.15. The lists and the figures are in `fl27_regens.ini`, are our own estimates, and work by the names the game shows; the log says which were not found. Counts for your own club too, on top of Technical Area's academy settings.

## 2026-12-23: fl27_ai_transfers v130
- `block_signings`: the rule is also asked about a loan with an option to buy (`how` = "option"), and such a loan is refused when it is concluded with the option ticked, with a message of its own.
- A player you have on loan is no longer taken for one of yours, so using his option to buy is held to the rule; one of yours out on loan still is.
- The log also says when the rule is lifted.

## 2026-12-23: fl27_ai_transfers v129
- `block_signings(key, forbids)`: the game's own transfer screens refuse the signings a rule forbids, with the rule's reason in the game's own message box. It hooks the one check the game makes before talks begin and before a signing is concluded (0xEE5C6C), and only ever turns a yes into a no; renewals, releases and sales are never touched. For the catch of a challenge in Technical Area 0.99.129. Tried in the game on a copied save.

## 2026-12-23: fl27_ai_transfers v128
- `recall_loan(player_id)`: your player out on loan comes home now instead of on 1 July, by the same return as every loan (salary and wage ceiling put back). For Technical Area 0.99.125.

## 2026-12-22: fl27_ai_transfers v127 and fl27_regens 1.41, from the tested game
Both modules had moved on in the game without reaching this repository. These are the files as tested, with v125.1's national-team fix kept.
- `fl27_ai_transfers` v126: `best_players` takes the rule `last_season` (last season's club-match ratings from the season capture file). v127: that file is found for a career that changed clubs.
- `fl27_regens` 1.33 to 1.41: the human club read from the manager's contract and three backup fields after a load or a job change; Technical Area's academy share, youth facilities level and under-21 pull raise our own regens; the day's work runs once a game day and again after a load.

## 2026-12-21: fl27_ai_transfers v125.1
- Countries are no longer blank in a summer with qualifiers. National teams then carry the qualifiers' competition id where a club has its league, so they were taken for clubs: `leagues()`, `club()` and `find_clubs()` gave no country. A national team is now known by its confederation alone.

## 2026-12-20: manifest check
- `MANIFEST.md` regenerated: it now lists ML_FastForward and ML Home and the current transfers, budget, regens and tool files.
- `fl27_budget` and `fl27_regens` VERSION files now give the MD5s of the files shipped (regens changed only in comments, in the public clean-up).

## 2026-12-07: fl27_friendlies 0.5.4
- New module `fl27_friendlies`: joins your club to one of the game's summer pre-season tours (competitions 105 and 107) each season, with an interface for Technical Area (`ctx.fl27.friendlies`).
- All-Star match: a World Selection side of the best players per position can be invited into next summer's tour after a trophy (needs `fl27_ai_transfers` v102 or later).
- README: the transfer module row now says v98, and the requirements add `jit.enabled = 0`.

## 2026-11-30: fl27_ai_transfers v98
- v98 fixes v97, which did not load (`season_review` was defined before the interface table existed).
- Moves into and out of your club for Technical Area: free-agent signings, purchases, sales, loans both ways, contracts and shirt numbers.
- Job changes after a long skip, a manager club switch (`set_manager_club`), national team call-ups in `squad()` and `player()`.
- Training: `training_step`, `add_position`, and a season-end rule for your club that uses Technical Area's training (better training speeds growth and slows decline; no individual work costs growth and, since v97, adds decline).
- Match fitness: `set_fitness`, plus `fitness` and `form` on squad rows.
- `season_review()`: each of your players' July rating change split into its parts (age, playing time, form, luck, training, ceiling, cap).
- `player(id)` adds team role, personality sliders and impact.

## 2026-11-26: first upload
- `fl27_ai_transfers` v76 (25 Nov 2026). Public default `research commands = no`.
- `fl27_regens` 1.32 (23 Nov 2026).
- `fl27_budget` 6.11 (24 Nov 2026).
- `fl27_joinattack` release of 17 Nov 2026 (stock and Carabao layouts only).
- `fl27_write_guard` 1.1 (16 Nov 2026).
- `BootRotation` 2.0 (11 Nov 2026).
- Tactics builder release of 25 Nov 2026 (attacking-area zone fix).
- Database-layer tools as used on 24 Nov 2026 (with the 27.1.2 merge step `db12`).
- `docs/`: learnings (Sider and Master League knowledge base, GigaPack memory offsets, hidden potential table, heap and LuaJIT crashes, module interfaces, setup learnings).
- `pages/`: tactics board, board budget model, player values calculator.
- Helpers: 27.1.2 database extraction and compare, PRDX random add-ons and grip-sock socks, GigaPack minifaces step, FC26 soundtrack converter.

Earlier history is in each module's own change notes inside its source.

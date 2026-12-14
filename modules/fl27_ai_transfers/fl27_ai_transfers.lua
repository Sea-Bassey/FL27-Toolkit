-- fl27_ai_transfers.lua
-- CPU clubs sign players during the transfer windows. Port of the LM AI Director 1.3.0
-- planner (engine.py + market.py) with the FL27 changes agreed for this setup:
--   * tiers: 15 elite, 40 major, 45 minor, 100 lower (top 200, the lower tier includes every
--     English second-tier club); everyone else only sells
--   * elite/major clubs keep their own top 5 (minor: top 3) and any under-24 rated 84+, apart from
--     at most one big-money move per window (coin flip), and only to an elite club as big as the seller
--   * major clubs also buy 24-30 year olds at their own level, not only prospects
--   * players must want the move: talents (23 or under, 78+ or high potential) rarely step down to a
--     smaller club unless they are fringe there, and lean towards bigger clubs; prime players step
--     down mostly when fringe; 31+ more freely. One willingness roll per player per window.
--   * each career gets its own random seed, and each club's signings per window are drawn from a
--     range, so two careers do not get the same market
-- When an ML date falls inside a window and there is no plan yet, it builds one from the live
-- ML and saves it next to this file. Then it runs up to 2 moves per ML day through the game's
-- own release (0xF142B0) and finalize (0xF13E90) calls. Your club is never touched. Loading an
-- older save simply re-applies the moves that save is missing (each move is checked live first).
-- Club money is tracked per career in a ledger across windows (40% of unspent money carries over,
-- strict FFP on net spend over the last 4 windows, wealth grows or shrinks each summer with trading
-- profit and, once mapped, league results). Fees are not paid in the game itself yet and players
-- keep their contracts.
-- Every setting below has a default here and can be changed in modules\fl27_ai_transfers.ini (see
-- that file; missing lines keep the defaults).
-- Commands go in modules\fl27_ai_cmd.txt: status, pause, resume, replan, plan (write it, don't run),
-- reload (re-read the ini), dump|<tag> (read-only memory copy for research).
-- Sider's sandbox has no pcall/select/require/setmetatable.

local m = {}
-- later additions live in this table (a Lua file may hold 200 top-level locals at most)
local X = {}

local CFG = {
    enabled = true,
    -- clubs never involved as buyer or seller (team ids), on top of your own club
    excluded_clubs = {},
    -- careers this mod runs in, by the club you manage (team ids or names); empty = every career
    careers = {},
    -- research commands (set, poke, peek, find, find2, ptr, rate, heal): for development only
    research = false,
    -- a player you are negotiating for is left alone by this mod for a random 1..talks_hold_max days
    -- from the day it first sees your talks; after that a CPU club may take him. 0 = no hold (the
    -- default): finding your talks means reading all of the game's memory, a pause of a few seconds
    -- on every day with moves
    talks_hold_max = 0,
    -- where in the game's memory the deal records are looked for. They have been seen from 0x848EA0
    -- up to 0x1308767F0, so the whole range is read
    deals_from = 0x10000, deals_to = 0x7FFFFFFF0000,
    elite = {
              109, 108, 127, 173, 103, 101, 114, 119, 100, 102, 172, 120, 121, 327, 126 },
    major = {
              128, 179, 106, 107, 125, 234, 5010, 191, 192, 193, 116, 118, 117, 113, 112, 181, 265,
              267, 258, 196, 122, 130, 197, 131, 226, 105, 377, 177, 124, 194, 110, 213, 231, 132,
              269, 382, 389, 4071, 4180, 4219 },
    minor = {
              104, 178, 186, 208, 273, 396, 1248, 133, 137, 138, 182, 218, 227, 263, 333, 386,
              1919, 1945, 4183, 136, 139, 185, 190, 195, 198, 217, 225, 259, 270, 274, 323, 362,
              370, 378, 436, 1212, 1249, 1250, 1254, 1255, 1264, 1489, 1778, 2577, 4124 },
    lower = {
              1327, 1909, 207, 176, 387, 398, 399, 201, 4194, 1589, 205, 383, 6069, 388, 1760,
              4192, 4365, 203, 379, 202, 5624, 4126, 4140, 4211, 111, 123, 129, 135, 184, 238, 242,
              264, 320, 1232, 1238, 1245, 1246, 1247, 1252, 1349, 1350, 1974, 1995, 2187, 2453,
              2459, 4137, 4145, 4155, 4163, 4213, 4229, 4914, 5738, 5741, 134, 174, 216, 240, 247,
              250, 261, 336, 357, 361, 366, 414, 1195, 1207, 1218, 1223, 1237, 1242, 1260, 1329,
              1753, 1782, 1931, 1937, 1948, 1950, 2069, 2193, 2536, 4148, 4151, 4154, 4160, 4220,
              4234, 4237, 5189, 5736, 5737, 5739, 5962, 146, 180, 221, 245 },
    leagues = {
        [109] = "ESP1", [108] = "ESP1", [127] = "GER1", [173] = "ENG1", [103] = "ENG1", [101] = "ENG1",
        [114] = "FRA1", [119] = "ITA1", [100] = "ENG1", [102] = "ENG1", [172] = "ESP1", [120] = "ITA1",
        [121] = "ITA1", [327] = "ITA1", [126] = "GER1", [128] = "GER1", [179] = "ENG1", [106] = "ENG1",
        [107] = "ENG1", [125] = "ITA1", [234] = "ITA1", [5010] = "GER1", [191] = "POR1", [192] = "POR1",
        [193] = "POR1", [116] = "NED1", [118] = "NED1", [117] = "NED1", [113] = "FRA1", [112] = "FRA1",
        [181] = "FRA1", [265] = "ESP1", [267] = "ESP1", [258] = "ESP1", [196] = "ESP1", [122] = "ITA1",
        [130] = "TUR1", [197] = "TUR1", [131] = "SCO1", [226] = "GER1", [105] = "ENG1", [377] = "ENG1",
        [177] = "ENG1", [124] = "ITA1", [194] = "ESP1", [110] = "ESP1", [213] = "FRA1", [231] = "GER1",
        [132] = "SCO1", [269] = "BEL1",
        [382] = "ENG1", [389] = "ENG1", [4071] = "ENG1", [4180] = "ENG1", [4219] = "ITA1",
        [104] = "ENG1", [178] = "ENG1", [208] = "ENG1", [396] = "ENG1", [378] = "ENG1", [386] = "ENG2",
        [4183] = "ENG2", [186] = "ITA1", [333] = "ITA1", [1919] = "ITA1", [190] = "ITA1", [323] = "ITA1",
        [263] = "ESP1", [195] = "ESP1", [259] = "ESP1", [362] = "ESP1", [370] = "ESP1", [227] = "GER1",
        [185] = "GER1", [225] = "GER1", [436] = "GER1", [4124] = "GER1", [182] = "FRA1", [218] = "FRA1",
        [217] = "FRA1", [273] = "TUR1", [1945] = "TUR1", [133] = "GRE1", [198] = "GRE1", [270] = "GRE1",
        [1212] = "GRE1", [1248] = "BRA1", [137] = "BRA1", [136] = "BRA1", [274] = "BRA1", [1249] = "BRA1",
        [1250] = "BRA1", [1254] = "BRA1", [1255] = "BRA1", [138] = "ARG1", [139] = "ARG1", [1264] = "MEX1",
        [1778] = "MEX1", [1489] = "KSA1", [2577] = "KSA1",
        [1327] = "ENG2", [1909] = "ENG2", [207] = "ENG2", [176] = "ENG2", [387] = "ENG2", [398] = "ENG2", [399] = "ENG2", [201] = "ENG2", [4194] = "ENG2", [1589] = "ENG2", [205] = "ENG2", [383] = "ENG2", [6069] = "ENG2", [388] = "ENG2", [1760] = "ENG2", [4192] = "ENG2", [4365] = "ENG2", [203] = "ENG2", [379] = "ENG2", [202] = "ENG2", [5624] = "ENG2",
        [4126] = "GER1", [4140] = "GER1", [4137] = "GER1", [4211] = "FRA1", [4213] = "FRA1", [216] = "FRA1",
        [414] = "FRA1", [123] = "ITA1", [320] = "ITA1", [336] = "ITA1", [2187] = "ESP1", [4145] = "ESP1",
        [261] = "ESP1", [361] = "ESP1", [366] = "ESP1",
    },
    -- transfer windows: start month, start day, end month, end day
    window_dates = { winter = { 1, 1, 1, 31 }, summer = { 7, 1, 8, 31 } },
    rows_per_day = 2,          -- at least this many per ML day; more if the window is short
    shortlist_size = 200,
    -- how each tier looks to the rest of the market
    tier_prestige = { elite = 95, major = 86, minor = 78, lower = 72, small = 68 },
    tier_budget = { elite = 250.0, major = 140.0, minor = 70.0, lower = 20.0, small = 8.0 },
    -- each club's spending money for a window is drawn at random in its tier's range (millions)
    window_budget = { summer = { elite = { 60, 240 }, major = { 40, 140 }, minor = { 15, 70 }, lower = { 5, 30 }, small = { 1, 8 } },
                      winter = { elite = { 10, 80 }, major = { 5, 50 }, minor = { 0, 25 }, lower = { 0, 10 }, small = { 0, 3 } } },
    -- league money on top of that: the Premier League spends far more than anyone (2025: ~138M
    -- per club against ~28-56M in Spain, Germany, Italy)
    budget_league = { ENG1 = 1.25, ENG2 = 0.75, ESP1 = 1.0, GER1 = 0.8, ITA1 = 0.8, FRA1 = 0.8, default = 0.6 },
    -- all money is in millions of euros, the ML's own currency
    -- fees: rating curve (80 -> ~35M, 85 -> ~80M, 90 -> ~160M), then position, age, key-player and
    -- buyer-league factors, then a per-player spread (see fee_spread)
    fee_base80 = 35.0, fee_k = 0.166,
    fee_pos = { CF = 0.95, SS = 0.885, AMF = 0.885, LWF = 0.885, RWF = 0.885, CMF = 0.80, LMF = 0.80,
                RMF = 0.80, DMF = 0.70, CB = 0.70, LB = 0.60, RB = 0.60, GK = 0.50 },
    fee_key_player = 1.15, fee_english_buyer = 1.2,
    -- the top of the market: a fee that works out above fee_normal_max stands only fee_over_chance
    -- of the time (otherwise it is brought back to just under fee_normal_max), so a 200M+ deal can
    -- happen but rarely. Record deals (a player rated record_min_ovr+ and record_max_age or younger)
    -- cost record_premium more and always stand. fee_max is only a safety ceiling.
    record_min_ovr = 90, record_max_age = 27, record_premium = 1.1, fee_max = 300.0, fee_normal_max = 190.0,
    fee_over_chance = 0.1,
    -- fee_basis: "value" = start from the player's market value in the ML (position and reputation
    -- are already priced in; position factors are not applied again), "formula" = the rating curve
    -- with position and age factors above (for databases without proper values)
    fee_basis = "value", fee_value_multiplier = 1.0,
    -- after a move for more than the player's value, his value becomes this share of the fee (0 = off)
    value_after_fee = 0.9,
    -- dynamic market values (the value the Master League shows, player record +0x174). Values fixed
    -- in the database never move in the ML, so once a season (revalue_date, before the summer plan)
    -- each value moves revalue_pull of the way (on a log scale) to his target value below, within
    -- the per-season ratio limits; young players never go under their floor. Players whose value
    -- the game changes by itself are left to the game. revalue: auto (that per-player check), all
    -- (always write), off.
    revalue = "auto", revalue_min_ratio = 0.6, revalue_max_ratio = 2.0,
    revalue_date = { 7, 1 },  -- month, day: once a season, before the summer plan
    revalue_pull = 0.5,       -- each season a value moves this share of the way to its target
    value_min = 0.025, value_max = 400.0,
    -- v46 market values (2026-11-15). Target value = his rating x age cell of value_table
    -- (EUR millions, read between cells on a log scale), x position, x (1 + league), x a fixed
    -- personal factor, x the premium he started the career with; young players are priced at a
    -- rating that counts part of the gap to their potential; above value_soft_from values grow
    -- more slowly; players 24 and under never go under value_floor.
    -- rows: ratings 70-72, 73-74, 75-76, 77-78, 79-80, 81-82, 83-84, 85-86; columns: ages 16-19,
    -- 20-21, 22-24, 25-27, 28-30, 31-33, 34+ (real 2026 values of the database's players, medians)
    value_table = {
        r70 = { 3.1, 2.4, 1.9, 1.3, 1, 0.8, 0.3 },
        r73 = { 12.5, 8, 4.5, 3, 2.3, 1.2, 0.6 },
        r75 = { 20, 12, 10, 6, 4, 2.5, 1.5 },
        r77 = { 30, 28, 20, 15, 9, 4, 2 },
        r79 = { 30, 46, 30, 25, 18, 8, 5 },
        r81 = { 60, 57.5, 40, 35, 25, 15, 7 },
        r83 = { 65, 70, 75, 55, 40, 20, 10 },
        r85 = { 80, 100, 120, 110, 70, 40, 20 },
    },
    value_table_ratings = { 71, 73.5, 75.5, 77.5, 79.5, 81.5, 83.5, 85.5 },
    value_table_ages = { 17.5, 20.5, 23, 26, 29, 32, 35.5 },
    value_above_table = 1.12, value_below_table = 0.75,   -- per rating point beyond the table
    value_position = { GK = 0.55, CB = 0.7, LB = 0.725, RB = 0.725, DMF = 0.9, CMF = 1.0, LMF = 0.85, RMF = 0.85,
                       AMF = 0.95, LWF = 1.05, RWF = 1.05, SS = 0.85, CF = 1.1 },
    -- league nudge as a share (0.25 = 25% above leagues not listed)
    value_league = { ENG1 = 0.25, ESP1 = 0.13, ITA1 = 0.21, GER1 = 0.23, FRA1 = 0.20, POR1 = 0.25, NED1 = 0.16, BEL1 = 0.25,
                     TUR1 = 0.22, GRE1 = 0.20, SCO1 = 0.17, BRA1 = 0.15, ARG1 = 0.06, MEX1 = 0.16, KSA1 = 0.16, ENG2 = 0.10, free = -0.1 },
    value_potential_weight = { 0.4, 0.3, 0.17 },
    -- potentials set by hand: player id -> potential (used instead of the estimate; a regen who
    -- later takes over the same id uses his own)
    potential_override = {},
    -- CPU players' release clauses (see the advanced ini): set once per contract, as a multiple of
    -- the value at signing: league x age x star x a personal factor, kept between min and max
    clause = { enabled = true, min = 0.4, max = 2.25, star_value = 80, star = 1.15, spread = 0.2, young_portugal = 1.35 },
    clause_league = { ESP = 1.8, POR = 1.5, FRA = 1.25, NED = 1.25, BEL = 1.25, ENG = 1.1, ITA = 1.1, GER = 1.0, default = 1.15 },
    -- share of contracts with no clause at all
    clause_none = { ESP = 0, ENG = 0.9, GER = 0.7, ITA = 0.4, POR = 0.1, default = 0.7 },
    -- age at signing: 21 or under, 22-25, 26-28, 29-30, 31 or over
    clause_age = { 1.2, 1.1, 1.0, 0.85, 0.7 },
    -- test log: once per ML day, modules\fl27_ai_test_<your club id>.log lists what changed in the
    -- player table since the day before (ratings, values, clubs, names, ages), split into this
    -- module's own changes and everyone else's (the game and other modules), with examples, plus
    -- every change to the players in test_watch (player ids). Costs a short pause once a day.
    test_log = false, test_watch = {},   -- ages 18 and under, 19-20, 21-22
    value_soft_from = 140, value_soft_power = 0.8,
    value_personal = { 0.85, 1.1 }, value_star_max = 1.5,
    -- floors for players 24 and under: ages 19 and under, 20-21, 22-24
    -- the floor is soft: each season a player's floor is x 1 to 1 + value_floor_spread, or, with
    -- value_floor_low_chance, x 1 - value_floor_low_max to 1 (so up to 10% under it)
    value_floor_spread = 0.10, value_floor_low_chance = 0.05, value_floor_low_max = 0.10,
    value_floor = { r70 = { 2, 1.5, 1 }, r73 = { 8, 6, 3.5 }, r75 = { 18, 12, 8 }, r76 = { 25, 12, 8 }, r77 = { 30, 22, 15 },
                    r79 = { 40, 35, 22 }, r81 = { 55, 50, 30 }, r83 = { 70, 65, 50 }, r85 = { 90, 80, 70 } },
    -- fee spread (2026-11-10): clubs usually pay a little over value. One smooth skewed
    -- curve (two-piece normal): peak at +peak, sd below / above; 10% of fees end under -1.5%, 50%
    -- between -1.5% and +5.6%, 40% above +5.6%, thinning out towards +20%; clamped to [lo, hi]
    fee_spread = { peak = 0.015, sd_below = 0.031, sd_above = 0.0724, lo = -0.15, hi = 0.25 },
    -- a club that sells gets this share of the fee added to its window budget, and may sign a
    -- replacement (up to this many extra signings) if it has the need
    sale_share = 0.40, replacement_slots = 2,
    -- ledger between windows (00:48): 40% of unspent money carries over; strict FFP: if net
    -- spend over the last 4 windows passes 1.5x what the club can sustain, the next allocation loses
    -- the full excess; each summer wealth (0.6-1.6) moves with the last season's trading profit and
    -- league results (league part waits for the league tables to be mapped)
    carry_share = 0.40, ffp_windows = 4,
    -- ffp_mode: strict (over 1.5x loses the full excess), moderate (over 2x loses half), off, or
    -- custom (uses ffp_limit and ffp_cut_share as set)
    ffp_mode = "strict", ffp_limit = 1.5, ffp_cut_share = 1.0,
    -- window budgets are the average of this many random draws, so the middle of the range is the
    -- likeliest and the ends get rarer the higher this is (1 = flat)
    budget_shape = 3,
    wealth_min = 0.6, wealth_max = 1.6, wealth_trade_step = 0.05, wealth_league_step = 0.08,
    -- a player this module moved within this many days is left alone, bar a small chance per window
    recent_move_days = 330, recent_move_chance = 0.03,  -- (old history lines without a window)
    -- a player this mod moved: chance he can move again 1, 2, 3, 4 windows later; after that, normal
    recent_chances = { 0.02, 0.10, 0.40, 0.40 },
    -- rivals: the mod makes a move between these clubs only this often (names or ids, "A vs B")
    rival_chance = 0.025,
    rivals = {
        "Real Madrid CF vs FC Barcelona",
        "Real Madrid CF vs Atlético Madrid",
        "FC Barcelona vs RCD Espanyol",
        "Liverpool FC vs Manchester United",
        "Liverpool FC vs Everton FC",
        "Manchester United vs Manchester City",
        "Arsenal FC vs Tottenham Hotspur",
        "Newcastle United vs Sunderland AFC",
        "Aston Villa FC vs Birmingham City",
        "Celtic FC vs Rangers FC",
        "Inter Milan vs AC Milan",
        "Juventus FC vs Inter Milan",
        "Juventus FC vs Torino FC",
        "AS Roma vs SS Lazio",
        "SL Benfica vs Sporting CP",
        "SL Benfica vs FC Porto",
        "Galatasaray SK vs Fenerbahçe SK",
        "Fenerbahçe SK vs Beşiktaş JK",
        "Galatasaray SK vs Beşiktaş JK",
        "CA Boca Juniors vs CA River Plate",
        "Ajax Amsterdam vs Feyenoord Rotterdam",
        "Paris Saint-Germain vs Olympique Marseille",
        "Borussia Dortmund vs FC Schalke 04",
        "CR Flamengo vs Fluminense FC",
        "SE Palmeiras vs SC Corinthians",
        "Sevilla FC vs Real Betis",
        "Athletic Bilbao vs Real Sociedad",
        "Olympiakos Piraeus vs Panathinaikos FC",
        "Al Hilal SFC vs Al Nassr FC" },
    -- a player clearly too good for his club (this age or younger, rated min_ovr+, and gap+ above
    -- his club's best-11 average) moves up to a bigger club with this chance per window
    -- content_share of players are settled where they are for the whole career and never move this
    -- way (some good players stay at a smaller club for years)
    outgrown = { max_age = 27, min_ovr = 80, gap = 5, chance = 0.3, content_share = 0.4 },
    -- a starter at his club gets this score penalty for a move where he would not start
    bench_penalty = 8,
    -- free agents: clubs below fill_to players sign unattached players (sell-only clubs too), at most
    -- per_window each; clubs with little money lean towards free agents in their normal signings
    free_agents = { enabled = true, max_age = 33, fill_to = 23, per_window = { summer = 3, winter = 2 },
                    low_budget = 20, weight = 6 },
    -- summer clean-out: a club with more than `above` players releases up to per_club players aged
    -- min_age+ rated gap+ below its best-11 average
    releases = { enabled = true, above = 30, gap = 12, min_age = 24, per_club = 2 },
    -- season loans: a big club's fringe prospect (max_age or younger) goes to a smaller club where
    -- he would play (rated at least the club's best-11 average - play_gap), back next summer
    loans = { enabled = true, max_age = 22, chance = { summer = 0.25, winter = 0.10 }, out_per_club = 2,
              in_per_club = 2, play_gap = 3,
              -- length in windows: a summer loan of 1 comes back in winter, 2 = a season, 4 = two seasons;
              -- a winter loan of 1 = the rest of the season, 3 = eighteen months. Shares per length.
              length = { summer = { { 1, 0.25 }, { 2, 0.65 }, { 4, 0.10 } },
                         winter = { { 1, 0.85 }, { 3, 0.15 } } },
              same_league = 5,      -- weight bonus for a loan inside the same league
              other_continent = 10  -- weight penalty for a loan to another continent (rare, not never)
            },
    -- 5th tier: small buyers. Listed in the ini, or (list empty) the small_count strongest clubs not
    -- in any other tier, picked by squad strength
    small = {}, small_count = 100,
    -- clubs move between tiers each summer: a club ranked inside the tier above (or below) by squad
    -- strength and wealth for tier_streak summers in a row moves one tier; off = fixed tiers
    tier_moves = true, tier_streak = 3, tier_margin = 3,
    -- the game's own transfer AI: stop its moves that involve this mod's clubs (the five tiers), so
    -- the rules here are the only ones for them; free agent signings, small clubs and your own
    -- deals go through as usual
    block_game = true,
    -- the game's own offers for your players (v115): stopped while a career runs, so the only offers
    -- are the ones another module makes (Technical Area)
    block_offers = true,
    -- worlds with more teams than this get no CPU transfer plan (the game's own transfers run);
    -- ratings, values and clauses still run. v60's planner: about 28 s offline (interpreted) for
    -- 5,225 teams and 134,484 players, 11 s for the 731-team stock world
    plan_max_teams = 6000,
    nation_weight = 3,         -- extra score for a player from the buying club's own country
    -- wages: a moved player's yearly salary becomes the larger of his old salary x wage_raise and the
    -- salary model for his value, 10^(const + slope x log10(value in millions)) million a year
    -- (fitted on the FL27 salaries), x the buying tier's factor
    wages = true, wage_raise = 1.1, wage_model = { const = -0.5556, slope = 0.657 },
    wage_tier = { elite = 1.3, major = 1.15, minor = 1.0, lower = 0.9, small = 0.8, standard = 0.8 },
    -- season-end ratings (built, not yet switched on: needs live checks of what the game does itself)
    ratings = {
        enabled = false,
        -- v46 growth (2026-11-15). Each player has a personal peak age, decline age and
        -- speed, and a ceiling (his potential plus a personal spread), fixed for the career. Before
        -- his peak he closes part of the gap to his ceiling each season, faster the fewer years are
        -- left; between peak and decline he closes plateau of it; from his decline age he loses
        -- decline[years into the decline] (late after that), regulars x decline_regular, x his speed.
        peak_min = 24, peak_max = 28, peak_by_position = true,
        close_by_peak = 0.89,
        ceiling_sd = 2,
        potential_fix_young = 0, potential_fix_old = -0.5, potential_fix_regen = -0.5,
        -- players elite_max_age or younger with potential elite_potential+ close the gap this much faster
        elite_boost = 0.3, elite_max_age = 21, elite_potential = 82,
        -- prodigies: prodigy_max_age or younger with potential prodigy_potential+ grow prodigy_boost
        -- faster again, and as regulars can gain up to prodigy_max_up in a season
        prodigy_boost = 0.5, prodigy_max_age = 19, prodigy_potential = 88, prodigy_max_up = 7,
        -- the higher the potential, the further his ceiling is likely to fall short of it:
        -- ceiling_top_shift points per point of potential above ceiling_top_from
        ceiling_top_shift = 0.3, ceiling_top_from = 80,
        plateau = 0.2,
        decline_age = 28, decline_sd = 1.5, decline_speed_sd = 0.35,
        decline = { -0.25, -0.55, -0.8, -1.1, -1.45, -1.85 },
        late = -2.25,
        -- share of his club's games: regular from 60%, rotation from 25%; growth is multiplied by these
        regular = 0.45, rotation = 0.2, play = { regular = 1.0, rotation = 0.75, fringe = 0.55, idle = 0.25 },
        -- under 10% of games at idle_max_age or younger: growth x play.idle, minus idle_drop
        idle = 0.08, idle_max_age = 23, idle_drop = 0.1,
        decline_regular = 0.8,     -- regulars decline a little slower
        -- form: his average match rating against what players of his rating and kind of position
        -- average, x form_scale (at most 1 either way), x form_max points
        form_scale = 2.0, form_min_games = 10, form_max = 0.7,
        noise = 0.65, max_up = 5, max_down = 3,
        -- your club's players at the season end, with Technical Area's training (v95)
        your_club = true,
        -- potential, fixed when a player is first seen: his rating + room for his age + a personal
        -- amount in potential_spread. Set so that ten simulated seasons keep the number of 80+ players
        -- about level (the game brings each retiree back at 16, about 6.5 points lower).
        -- A player who is already highly rated has less of it left: above potential_high_from the
        -- room shrinks by potential_high_slope per point, never under potential_high_min of it.
        potential_room = { { 17, 7.5 }, { 18, 6.5 }, { 20, 5.5 }, { 22, 4 }, { 24, 2.5 }, { 99, 1.5 } },
        potential_spread = { -3, 3 },
        potential_high_from = 76, potential_high_slope = 0.1, potential_high_min = 0.2,
        -- the rare talent: on top of that, a young player can have extra points of potential. Each
        -- further point is less likely than the one before: the chance of every next point is the
        -- number for his age (up to 19: 0.5, so +1 one time in 2, +2 one in 4, +5 one in 32), at
        -- most potential_tail_max points. Not shrunk for highly rated players, so an 18-year-old
        -- already rated 87 can still turn out a 93, rarely.
        potential_tail = { { 19, 0.5 }, { 21, 0.4 }, { 23, 0.3 } }, potential_tail_max = 8,
        -- chance per season that a player has a bad year (any player, regulars included) and
        -- loses slump_points instead of growing
        slump_chance = 0.06, slump_points = { 1, 2 },
    },
    fringe_weight = 3,         -- extra score for a smaller club buying a bigger club's fringe player
    -- shortlists consider players up to this multiple of the starting budget, since sales can raise it
    shortlist_budget_reach = 1.5,
    -- the most a club may sign in a window is drawn between these; nothing is forced, a club only
    -- signs where it has a real need or the player clearly beats its current starters
    need_threshold = 0.25,
    upgrade_margin = 2,
    off_need_chance = 0.08,    -- now and then a club signs one player outside its needs anyway
    depth_target = 23,         -- below this many players a club signs for depth, need or not
    max_squad = 40,            -- the game's own squad limit (team add refuses past 40)
    -- how many players a club may sign in a window: average, spread (standard deviation), most.
    -- Drawn per club per window, so now and then a club goes on a spree.
    signings = { summer = { elite = { 2.0, 1.0, 6 }, major = { 1.5, 1.0, 6 }, minor = { 1.0, 1.3, 6 }, lower = { 0.8, 1.2, 5 }, small = { 0.7, 1.0, 4 } },
                 winter = { elite = { 0.8, 0.8, 3 }, major = { 0.5, 0.7, 3 }, minor = { 0.4, 0.7, 3 }, lower = { 0.3, 0.6, 2 }, small = { 0.2, 0.5, 2 } } },
    -- a club that draws this many signings is rebuilding: it also signs for positions that are only
    -- a small need (need_threshold halved) and may sign two players per position group
    spree_at = 4,
    global_max = { summer = 260, winter = 90 },
    -- mid-season clubs hold on to their first team: in winter sellers keep their best 11 and let
    -- at most one player go
    winter_keep_top = 11, winter_max_departures = 1,
    max_per_group = 1,
    max_departures = { elite = 2, major = 2, minor = 2, lower = 2, small = 2, standard = 2 },
    min_remaining_squad = 21,
    min_remaining_group = { GK = 1, CB = 2, FB = 2, MID = 3, WIDE = 2, ATT = 2 },
    elite_max_prospects = 2,
    age_16_19_min = 76, age_20_23_min = 80, age_25_plus_min = 85, elite_main_min = 85,
    targets = { GK = 2, CB = 4, FB = 4, MID = 5, WIDE = 4, ATT = 3 },
    starters = { GK = 1, CB = 2, FB = 2, MID = 3, WIDE = 2, ATT = 1 },
    w = { need = 20, quality = 15, potential = 10, affordability = 10, prestige = 10, age = 5,
          market_fit = 5, profile_fit = 20, randomness = 12 },
    gates = { max_age = 34, max_budget_ratio = 1.05, max_wage_ratio = 1.15, star_ovr = 86,
              star_min_prestige = 72, max_quality_drop = 10, seller_prestige_gap = 22,
              protected_importance = 0.72 },
    age_ranges = { elite = { 21, 29 }, contender = { 20, 28 }, developer = { 17, 24 },
                   midtable = { 20, 29 }, survival = { 22, 31 } },
    protect_top_n = { elite = 5, major = 5, minor = 3, lower = 3, small = 3 }, protect_young_under = 24, protect_young_min_ovr = 84,
    marquee_per_window = 1, marquee_chance = 0.5,
    pick_from_top = 4,
    -- player willingness to join a smaller club (chance per window), by profile and status at his club
    talent = { max_age = 23, min_ovr = 78, min_potential = 82 },
    step_down = { talent = { fringe = 0.25, regular = 0.05 }, prime = { fringe = 0.55, regular = 0.12 },
                  veteran = { fringe = 0.80, regular = 0.45 } },
    fringe_rank = 16,          -- outside his club's top 16 by rating, or behind its starters in his position
    ambition_weight = 8,       -- extra score for a talent moving to a bigger club   -- each signing is a random pick among the club's next 4 eligible targets
}

-- ---------------------------------------------------------------------------------------------
-- settings file. Format: [section] then key = value. A section name is a path into CFG
-- ([window_budget.summer] then elite = 60, 240), [general] is the top level. Values: numbers,
-- true/false, words, or comma lists. Lines starting with ; or # are comments.

local LIST_KEYS = { elite = true, major = true, minor = true, lower = true, small = true, excluded_clubs = true, careers = true, test_watch = true }

local function trim(v) return (v:gsub("^%s+", ""):gsub("%s+$", "")) end

local function parse_value(v)
    v = trim(v)
    if v == "true" then return true elseif v == "false" then return false end
    if v:find(",", 1, true) then
        local t = {}
        for part in v:gmatch("[^,]+") do
            local p = trim(part)
            if p ~= "" then t[#t + 1] = tonumber(p) or p end
        end
        return t
    end
    return tonumber(v) or v
end

local function set_path(path, value)
    local parts = {}
    for p in path:gmatch("[^%.]+") do parts[#parts + 1] = tonumber(p) or p end
    local node = CFG
    for i = 1, #parts - 1 do
        if type(node[parts[i]]) ~= "table" then node[parts[i]] = {} end
        node = node[parts[i]]
    end
    node[parts[#parts]] = value
end

-- fills in derived settings; run after defaults and again after the ini is read
local function apply_settings()
    for k in pairs(LIST_KEYS) do
        if type(CFG[k]) ~= "table" then CFG[k] = CFG[k] and { CFG[k] } or {} end
    end
    CFG.excluded = {}
    for _, id in ipairs(CFG.excluded_clubs) do CFG.excluded[id] = true end
    -- loan lengths from the ini come as a flat list "windows, share, windows, share"
    for _, w in ipairs({ "summer", "winter" }) do
        local t = CFG.loans.length[w]
        if type(t) == "table" and type(t[1]) == "number" then
            local pairs_ = {}
            for k = 1, #t - 1, 2 do pairs_[#pairs_ + 1] = { t[k], t[k + 1] } end
            CFG.loans.length[w] = pairs_
        end
    end
    -- the ratings lists come from the ini as flat lists "age, value, age, value"
    for _, k in ipairs({ "potential_room", "potential_tail" }) do
        local t = CFG.ratings[k]
        if type(t) == "table" and type(t[1]) == "number" then
            local pairs_ = {}
            for i = 1, #t - 1, 2 do pairs_[#pairs_ + 1] = { t[i], t[i + 1] } end
            CFG.ratings[k] = pairs_
        end
    end
    local mode = CFG.ffp_mode
    if mode == "strict" then CFG.ffp_limit, CFG.ffp_cut_share = 1.5, 1.0
    elseif mode == "moderate" then CFG.ffp_limit, CFG.ffp_cut_share = 2.0, 0.5
    elseif mode == "off" then CFG.ffp_cut_share = 0 end
end

-- ---- the simple ini (fl27_ai_transfers.ini): plain keys, yes/no, 40%, 60-240, 1 Jul - 31 Aug ----
local MONTHS = { jan = 1, feb = 2, mar = 3, apr = 4, may = 5, jun = 6, jul = 7, aug = 8, sep = 9, oct = 10, nov = 11, dec = 12 }
local function v_bool(v) v = v:lower() return v == "yes" or v == "on" or v == "true" or v == "1" end
local function v_num(v)
    local n, pct = v:match("^%s*([%-%d%.]+)%s*(%%?)%s*$")
    n = tonumber(n)
    if not n then return nil, "not a number" end
    return pct == "%" and n / 100 or n
end
local function v_range(v)
    local a, b = v:match("^%s*([%d%.]+)%s*%-%s*([%d%.]+)%s*$")
    if not a then return nil, "expected min-max, e.g. 60-240" end
    return { tonumber(a), tonumber(b) }
end
local function v_list(v)
    local t = {}
    for part in v:gmatch("[^,]+") do
        local p = trim(part)
        if p ~= "" then t[#t + 1] = tonumber(p) or p end
    end
    return t
end
local function v_dates(v)
    local d1, m1, d2, m2 = v:match("^%s*(%d+)%s+(%a+)%s*%-%s*(%d+)%s+(%a+)%s*$")
    m1, m2 = m1 and MONTHS[m1:sub(1, 3):lower()], m2 and MONTHS[m2:sub(1, 3):lower()]
    if not (m1 and m2) then return nil, "expected e.g. 1 Jul - 31 Aug" end
    return { m1, tonumber(d1), m2, tonumber(d2) }
end
local function v_signings(v)
    local t = v_list(v)
    if #t ~= 3 or type(t[1]) ~= "number" or type(t[2]) ~= "number" or type(t[3]) ~= "number" then
        return nil, "expected three numbers: average, spread, most"
    end
    return t
end
local function v_word(v) return v:lower() end

-- section|key -> CFG path and parser. Sections whose keys are free (tiers, leagues) use "*".
local SIMPLE = {
    ["general|enabled"] = { "enabled", v_bool },
    ["general|clubs to leave alone"] = { "excluded_clubs", v_list },
    ["general|run only in careers with these clubs"] = { "careers", v_list },
    ["general|research commands"] = { "research", v_bool },
    ["general|cpu release clauses"] = { "clause.enabled", v_bool },
    ["general|days your talks hold a player"] = { "talks_hold_max", v_num },
    ["general|summer window"] = { "window_dates.summer", v_dates },
    ["general|winter window"] = { "window_dates.winter", v_dates },
    ["general|moves per day"] = { "rows_per_day", v_num },
    ["general|stop the game's transfers for these clubs"] = { "block_game", v_bool },
    ["general|stop the game's offers for your players"] = { "block_offers", v_bool },
    ["general|most moves in summer"] = { "global_max.summer", v_num },
    ["general|most moves in winter"] = { "global_max.winter", v_num },
    ["clubs|elite"] = { "elite", v_list }, ["clubs|major"] = { "major", v_list },
    ["clubs|minor"] = { "minor", v_list }, ["clubs|lower"] = { "lower", v_list },
    ["clubs|small"] = { "small", v_list }, ["clubs|small tier size"] = { "small_count", v_num },
    ["clubs|clubs move between tiers"] = { "tier_moves", v_bool },
    ["money|ffp"] = { "ffp_mode", v_word },
    ["money|unspent budget carried over"] = { "carry_share", v_num },
    ["money|sale fee added to seller budget"] = { "sale_share", v_num },
    ["money|budgets lean to the middle"] = { "budget_shape", v_num },
    ["fees|fees from"] = { "fee_basis", v_word },
    ["fees|fee level"] = { "fee_value_multiplier", v_num },
    ["fees|english clubs pay extra"] = { "fee_english_buyer", v_num, plus_one = true },
    ["fees|key players cost extra"] = { "fee_key_player", v_num, plus_one = true },
    ["player ratings|change ratings at season end"] = { "ratings.enabled", v_bool },
    ["player ratings|include my club"] = { "ratings.your_club", v_bool },
    ["player ratings|most a player can gain"] = { "ratings.max_up", v_num },
    ["player ratings|most a player can lose"] = { "ratings.max_down", v_num },
    ["player ratings|chance of a bad season"] = { "ratings.slump_chance", v_num },
    ["player values|update values"] = { "revalue", v_word },
    ["player values|update on"] = { "revalue_date", function(v)
        local d, mo = v:match("^%s*(%d+)%s+(%a+)%s*$")
        mo = mo and MONTHS[mo:sub(1, 3):lower()]
        if not mo then return nil, "expected a day and month, e.g. 1 Jul" end
        return { mo, tonumber(d) }
    end },
    ["player values|lowest per season"] = { "revalue_min_ratio", v_num },
    ["player values|highest per season"] = { "revalue_max_ratio", v_num },
    ["player values|value after a transfer"] = { "value_after_fee", v_num },
    ["signings|chance of a signing outside needs"] = { "off_need_chance", v_num },
    ["signings|sign for depth below"] = { "depth_target", v_num },
    ["signings|spree from"] = { "spree_at", v_num },
    ["signings|moved players move again"] = { "recent_chances", function(v)
        local t = {}
        for part in v:gmatch("[^,]+") do
            local n = v_num(part)
            if not n then return nil, "expected four percentages, e.g. 2%, 10%, 40%, 40%" end
            t[#t + 1] = n
        end
        if #t == 0 then return nil, "expected four percentages, e.g. 2%, 10%, 40%, 40%" end
        return t
    end },
    ["signings|outgrown players move up"] = { "outgrown.chance", v_num },
    ["rivals|move between rivals"] = { "rival_chance", v_num },
    ["wages|new salary on a move"] = { "wages", v_bool },
    ["wages|raise on a move"] = { "wage_raise", v_num, plus_one = true },
    ["signings|own-country preference"] = { "nation_weight", v_num },
    ["free agents and loans|free agents"] = { "free_agents.enabled", v_bool },
    ["free agents and loans|clubs sign free agents below"] = { "free_agents.fill_to", v_num },
    ["free agents and loans|free agents per club per window"] = { "free_agents.per_window.summer", v_num },
    ["free agents and loans|low budget"] = { "free_agents.low_budget", v_num },
    ["free agents and loans|loans"] = { "loans.enabled", v_bool },
    ["free agents and loans|summer loan chance"] = { "loans.chance.summer", v_num },
    ["free agents and loans|winter loan chance"] = { "loans.chance.winter", v_num },
    ["free agents and loans|loans out per club"] = { "loans.out_per_club", v_num },
    ["free agents and loans|loan players up to age"] = { "loans.max_age", v_num },
    ["free agents and loans|releases"] = { "releases.enabled", v_bool },
    ["free agents and loans|release when squad above"] = { "releases.above", v_num },
    ["rivals|pairs"] = { "rivals", function(v)
        local t = {}
        for part in v:gmatch("[^,]+") do
            if trim(part) ~= "" then
                if not trim(part):lower():find(" vs ", 1, true) then return nil, "each pair needs vs: " .. trim(part) end
                t[#t + 1] = trim(part)
            end
        end
        return t
    end },
    ["key players|elite clubs keep their best"] = { "protect_top_n.elite", v_num },
    ["key players|major clubs keep their best"] = { "protect_top_n.major", v_num },
    ["key players|minor clubs keep their best"] = { "protect_top_n.minor", v_num },
    ["key players|lower clubs keep their best"] = { "protect_top_n.lower", v_num },
    ["key players|small clubs keep their best"] = { "protect_top_n.small", v_num },
    ["key players|young players protected under age"] = { "protect_young_under", v_num },
    ["key players|young players protected from rating"] = { "protect_young_min_ovr", v_num },
    ["key players|big-money moves per window"] = { "marquee_per_window", v_num },
    ["key players|big-money move chance"] = { "marquee_chance", v_num },
    ["summer budgets|*"] = { "window_budget.summer", v_range },
    ["winter budgets|*"] = { "window_budget.winter", v_range },
    ["summer signings|*"] = { "signings.summer", v_signings },
    ["winter signings|*"] = { "signings.winter", v_signings },
    ["league budgets|*"] = { "budget_league", v_num, upper = true },
}

local function norm(x) return trim(x):lower():gsub("%s+", " ") end

-- ---- checks on what the ini files set (a value that fails is reported and the default stays) ----
local LIMITS = {
    ["plan_max_teams"] = { 100, 20000 },
    ["clause.min"] = { 0, 10 }, ["clause.max"] = { 0, 10 }, ["clause.star"] = { 0.1, 5 }, ["clause.star_value"] = { 0, 1000 },
    ["clause.spread"] = { 0, 0.5 }, ["clause.young_portugal"] = { 0.1, 5 },
    rows_per_day = { 1, 50 }, ["global_max.summer"] = { 0, 2000 }, ["global_max.winter"] = { 0, 2000 },
    carry_share = { 0, 1 }, sale_share = { 0, 1 }, budget_shape = { 1, 10 }, off_need_chance = { 0, 1 },
    depth_target = { 11, 40 }, spree_at = { 1, 15 }, rival_chance = { 0, 1 }, ["outgrown.chance"] = { 0, 1 },
    ["outgrown.content_share"] = { 0, 1 }, marquee_per_window = { 0, 10 }, marquee_chance = { 0, 1 },
    protect_young_under = { 16, 40 }, protect_young_min_ovr = { 40, 99 }, nation_weight = { 0, 5 },
    fee_value_multiplier = { 0.1, 5 }, fee_english_buyer = { 1, 3 }, fee_key_player = { 1, 3 },
    revalue_min_ratio = { 0.1, 1 }, revalue_max_ratio = { 1, 10 }, value_soft_from = { 1, 1000 }, value_soft_power = { 0.1, 1 },
    value_star_max = { 1, 5 }, value_floor_spread = { 0, 1 }, value_floor_low_chance = { 0, 1 }, value_floor_low_max = { 0, 0.5 }, value_above_table = { 1, 2 }, value_below_table = { 0.1, 1 },
    ["ratings.peak_min"] = { 18, 32 }, ["ratings.peak_max"] = { 18, 34 }, ["ratings.close_by_peak"] = { 0.1, 0.999 },
    ["ratings.ceiling_sd"] = { 0, 6 }, ["ratings.plateau"] = { 0, 1 }, ["ratings.decline_age"] = { 24, 36 },
    ["ratings.decline_sd"] = { 0, 5 }, ["ratings.elite_boost"] = { 0, 2 }, ["ratings.prodigy_boost"] = { 0, 3 }, ["ratings.prodigy_max_up"] = { 1, 10 }, ["ratings.ceiling_top_shift"] = { 0, 1 }, ["ratings.potential_fix_regen"] = { -5, 5 }, ["ratings.decline_speed_sd"] = { 0, 1 },
    value_after_fee = { 0, 1 }, talks_hold_max = { 0, 60 },
    revalue_pull = { 0, 1 }, wage_raise = { 1, 3 }, small_count = { 0, 400 },
    ["free_agents.fill_to"] = { 11, 40 }, ["free_agents.per_window.summer"] = { 0, 10 },
    ["free_agents.per_window.winter"] = { 0, 10 }, ["free_agents.low_budget"] = { 0, 500 },
    ["loans.chance.summer"] = { 0, 1 }, ["loans.chance.winter"] = { 0, 1 }, ["loans.out_per_club"] = { 0, 10 },
    ["loans.in_per_club"] = { 0, 10 }, ["loans.max_age"] = { 16, 40 }, ["releases.above"] = { 20, 40 },
    max_squad = { 23, 40 }, min_remaining_squad = { 11, 30 }, tier_streak = { 1, 10 }, fee_max = { 1, 1000 },
    ["ratings.max_up"] = { 0, 15 }, ["ratings.max_down"] = { 0, 15 }, ["ratings.noise"] = { 0, 3 },
    ["ratings.form_scale"] = { 0, 10 }, ["ratings.form_max"] = { 0, 5 }, ["ratings.slump_chance"] = { 0, 1 },
    ["ratings.potential_tail_max"] = { 0, 20 },
    record_premium = { 1, 2 }, fee_over_chance = { 0, 1 }, fee_normal_max = { 1, 1000 }, value_max = { 1, 1000 }, ffp_limit = { 0.1, 10 }, ffp_cut_share = { 0, 1 },
}
local PREFIX_LIMITS = { { "clause_league.", 0.1, 5 }, { "clause_none.", 0, 1 }, { "clause_age.", 0.1, 5 }, { "protect_top_n.", 0, 15 }, { "budget_league.", 0, 10 }, { "wage_tier.", 0.1, 5 },
                        { "tier_prestige.", 1, 99 }, { "potential_override.", 40, 99 }, { "max_departures.", 0, 15 } }
local CHOICES = { ffp_mode = { "strict", "moderate", "off", "custom" }, fee_basis = { "value", "formula" },
                  revalue = { "auto", "all", "off" } }
-- tables whose keys are free (club ids, league codes, positions)
local FREE_TABLES = { "leagues.", "clause_league.", "clause_none.", "value_league.", "value_position.", "budget_league.", "fee_pos.", "tier_override.", "potential_override." }

local function get_path(path)
    local t = CFG
    for part in path:gmatch("[^%.]+") do
        if type(t) ~= "table" then return nil end
        local k = tonumber(part) or part
        t = t[k]
    end
    return t
end

local function starts(sv, prefix) return sv:sub(1, #prefix) == prefix end

-- nil when the value may be set, else the reason it may not
local function check_value(path, val, simple)
    local cur = get_path(path)
    local free = false
    for _, pre in ipairs(FREE_TABLES) do if starts(path, pre) then free = true end end
    if cur == nil and not free and not simple then return "unknown setting" end
    if cur ~= nil and type(cur) ~= type(val) and not (type(cur) == "table" and #cur == 0)
            and not (type(cur) == "table" and LIST_KEYS[path] and type(val) ~= "table") then
        return "expected a " .. (type(cur) == "table" and "list" or type(cur))
    end
    if CHOICES[path] then
        for _, c in ipairs(CHOICES[path]) do if val == c then return nil end end
        return "must be one of: " .. table.concat(CHOICES[path], ", ")
    end
    if type(val) == "number" then
        if val ~= val then return "not a number" end
        local lim = LIMITS[path]
        if not lim then
            for _, pl in ipairs(PREFIX_LIMITS) do if starts(path, pl[1]) then lim = { pl[2], pl[3] } end end
        end
        if lim and (val < lim[1] or val > lim[2]) then return string.format("must be between %s and %s", lim[1], lim[2]) end
    elseif type(val) == "table" then
        if starts(path, "window_budget.") then
            if #val ~= 2 or type(val[1]) ~= "number" or type(val[2]) ~= "number" or val[1] < 0 or val[1] > val[2] or val[2] > 5000 then
                return "expected lowest-highest in millions, e.g. 60-240"
            end
        elseif starts(path, "signings.") then
            if #val ~= 3 or val[1] < 0 or val[1] > 10 or val[2] < 0 or val[2] > 5 or val[3] < 0 or val[3] > 15 then
                return "expected average (0-10), spread (0-5), most (0-15)"
            end
        elseif path == "recent_chances" then
            for _, x in ipairs(val) do if type(x) ~= "number" or x < 0 or x > 1 then return "each chance must be 0% to 100%" end end
        elseif starts(path, "window_dates.") then
            if #val ~= 4 or val[1] < 1 or val[1] > 12 or val[3] < 1 or val[3] > 12 or val[2] < 1 or val[2] > 31 or val[4] < 1 or val[4] > 31 then
                return "expected e.g. 1 Jul - 31 Aug"
            end
        end
    end
    return nil
end

-- returns the number of settings read, or nil if there is no file. Reads both styles: plain keys
-- listed in SIMPLE, and dotted CFG paths (the advanced ini). A line without "=" that follows a
-- setting continues it (long club lists can wrap).
local function load_settings(path)
    local f = io.open(path, "r")
    if not f then return nil end
    local section, n, errors = "", 0, {}
    local pkey, pval = nil, nil
    local function flush()
        if pkey and trim(pval) ~= "" then
            local sec, key = norm(section), norm(pkey)
            local rule, target = SIMPLE[sec .. "|" .. key], nil
            if rule then
                target = rule[1]
            else
                rule = SIMPLE[sec .. "|*"]
                if rule then
                    local sub = key
                    if rule.upper then sub = (key == "other leagues") and "default" or key:upper() end
                    target = rule[1] .. "." .. sub
                end
            end
            if rule then
                local val, why = rule[2](trim(pval))
                if val == nil then
                    errors[#errors + 1] = "[" .. section .. "] " .. pkey .. ": " .. why
                else
                    if rule.plus_one then val = 1 + val end
                    local bad = check_value(target, val, true)
                    if bad then
                        errors[#errors + 1] = "[" .. section .. "] " .. pkey .. ": " .. bad
                    else
                        set_path(target, val)
                        n = n + 1
                    end
                end
            elseif pkey:match("^[%w_%.]+$") then
                local base = (sec == "general") and "" or trim(section)
                local path, val = base ~= "" and (base .. "." .. pkey) or pkey, parse_value(pval)
                local bad = check_value(path, val, false)
                if bad then
                    errors[#errors + 1] = "[" .. section .. "] " .. pkey .. ": " .. bad
                else
                    set_path(path, val)
                    n = n + 1
                end
            else
                errors[#errors + 1] = "[" .. section .. "] " .. pkey .. ": unknown setting"
            end
        end
        pkey, pval = nil, nil
    end
    for line in f:lines() do
        line = line:gsub("%s*[;#].*$", "")
        local sec = line:match("^%s*%[(.-)%]%s*$")
        if sec then
            flush()
            section = trim(sec)
        else
            local k, v = line:match("^%s*([^=]-)%s*=%s*(.-)%s*$")
            if k and k ~= "" then
                flush()
                pkey, pval = k, v
            elseif pkey and trim(line) ~= "" then
                pval = pval .. "," .. line
            end
        end
    end
    flush()
    f:close()
    apply_settings()
    return n, errors
end

apply_settings()

-- ffi and bit exist only with luajit.ext.enabled = 1 in sider.ini (Sider 7 guide); m.init stops without them
local band, bxor, lshift, rshift, tobit = bit and bit.band, bit and bit.bxor, bit and bit.lshift, bit and bit.rshift, bit and bit.tobit
local floor = math.floor

-- ---------------------------------------------------------------------------------------------
-- small helpers (kept identical to the Python reference in plan.py / fastrng.py)

local function clamp(v, lo, hi) lo = lo or 0.0 hi = hi or 1.0 if v < lo then return lo elseif v > hi then return hi end return v end

-- Python's round(x) for .5 goes to the even neighbour
local function pyround(x)
    local f = floor(x)
    local d = x - f
    if d > 0.5 then return f + 1 elseif d < 0.5 then return f end
    return (f % 2 == 0) and f or f + 1
end
local function round2(x) return tonumber(string.format("%.2f", x)) end
local function round4(x) return tonumber(string.format("%.4f", x)) end

local function u8(s, o) return s:byte(o + 1) end
local function u16s(s, o) local a, b = s:byte(o + 1, o + 2) return a + b * 256 end
local function u32s(s, o) local a, b, c, d = s:byte(o + 1, o + 4) return a + b * 256 + c * 65536 + d * 16777216 end
local function bits(s, off, start, width)
    local size = floor((start + width + 7) / 8)
    local v = 0
    for i = size - 1, 0, -1 do v = v * 256 + s:byte(off + i + 1) end
    return floor(v / 2 ^ start) % 2 ^ width
end

local function uns(x) return x % 4294967296 end
local function window_seed(key)
    local h = 5381
    for i = 1, #key do h = (h * 33 + key:byte(i)) % 4294967296 end
    return h
end
-- exact 32-bit multiply (doubles keep 53 bits, so split one side into 16-bit halves)
local function mul32(a, b)
    a, b = uns(a), uns(b)
    local lo = (a % 65536) * b
    local hi = (floor(a / 65536) * b) % 65536
    return tobit((lo + hi * 65536) % 4294967296)
end
-- MurmurHash3 finaliser: a non-linear 32-bit mixer (xorshift alone is linear and left nearby
-- inputs correlated)
local function fmix(h)
    h = bxor(h, rshift(h, 16)) h = mul32(h, 0x85EBCA6B)
    h = bxor(h, rshift(h, 13)) h = mul32(h, 0xC2B2AE35)
    return bxor(h, rshift(h, 16))
end
-- a value in [0, 1) from (seed, a, b), the same every time for the same inputs
local function unit(seed, a, b)
    local h = fmix(bxor(tobit(seed), tobit(0x9E3779B9)))
    h = fmix(bxor(h, tobit(a)))
    h = fmix(bxor(h, tobit(b)))
    return uns(h) / 4294967296.0
end

-- days since 1970-01-01, for counting ML days inside a window
local function day_number(y, mo, d)
    if mo <= 2 then y = y - 1 end
    local era = floor(y / 400)
    local yoe = y - era * 400
    local mp = (mo + 9) % 12
    local doy = floor((153 * mp + 2) / 5) + d - 1
    local doe = yoe * 365 + floor(yoe / 4) - floor(yoe / 100) + doy
    return era * 146097 + doe - 719468
end

-- ---------------------------------------------------------------------------------------------
-- player decoding and PES 2021 overall (src/lm_ai/player_ovr.py and player_profile.py)

local POS = { "GK", "CB", "LB", "RB", "DMF", "CMF", "LMF", "RMF", "AMF", "LWF", "RWF", "SS", "CF" }
local GROUP = { GK = "GK", CB = "CB", LB = "FB", RB = "FB", DMF = "MID", CMF = "MID", AMF = "MID",
                LMF = "WIDE", RMF = "WIDE", LWF = "WIDE", RWF = "WIDE", SS = "ATT", CF = "ATT" }
local ABIL = {
    { "attacking_awareness", 0x03, 0 }, { "ball_control", 0x06, 5 }, { "dribbling", 0x05, 6 },
    { "tight_possession", 0x08, 0 }, { "low_pass", 0x09, 6 }, { "lofted_pass", 0x0A, 5 },
    { "finishing", 0x08, 7 }, { "heading", 0x0C, 0 }, { "place_kicking", 0x0E, 5 }, { "curl", 0x10, 0 },
    { "speed", 0x14, 7 }, { "acceleration", 0x18, 7 }, { "kicking_power", 0x18, 0 }, { "jump", 0x19, 6 },
    { "physical_contact", 0x15, 6 }, { "balance", 0x16, 5 }, { "stamina", 0x1A, 5 },
    { "defensive_awareness", 0x04, 0 }, { "ball_winning", 0x0C, 7 }, { "aggression", 0x0D, 6 },
    { "gk_awareness", 0x04, 7 }, { "catching", 0x10, 7 }, { "clearing", 0x11, 6 }, { "reflexes", 0x12, 5 },
    { "gk_reach", 0x14, 0 },
}
-- weights per position, columns in POS order; first 20 abilities only
local OVR_W = {
    { 0, 0, 6, 6, 7, 5, 7, 7, 14, 17, 17, 15, 31 }, { 0, 0, 9, 9, 18, 23, 15, 15, 23, 19, 19, 19, 23 },
    { 0, 0, 9, 9, 10, 16, 17, 17, 17, 15, 15, 13, 9 }, { 0, 0, 5, 5, 5, 8, 8, 8, 7, 7, 7, 6, 5 },
    { 0, 0, 0, 0, 18, 23, 7, 7, 21, 5, 5, 9, 0 }, { 0, 0, 14, 14, 19, 21, 12, 12, 14, 9, 9, 9, 0 },
    { 0, 0, 0, 0, 0, 0, 0, 0, 17, 11, 11, 14, 36 }, { 0, 22, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 3 },
    { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 }, { 0, 0, 0, 0, 12, 0, 4, 4, 0, 0, 0, 0, 0 },
    { 0, 10, 16, 16, 3, 4, 24, 24, 5, 15, 15, 9, 5 }, { 0, 0, 14, 14, 3, 6, 21, 21, 7, 15, 15, 21, 5 },
    { 0, 0, 0, 0, 0, 0, 0, 0, 0, 5, 5, 6, 3 }, { 11, 19, 11, 11, 5, 0, 0, 0, 0, 0, 0, 0, 3 },
    { 11, 19, 8, 8, 9, 3, 0, 0, 2, 2, 2, 2, 8 }, { 0, 0, 4, 4, 4, 2, 0, 0, 3, 4, 4, 5, 2 },
    { 0, 9, 14, 14, 14, 17, 13, 13, 3, 6, 6, 4, 0 }, { 0, 25, 14, 14, 7, 3, 0, 0, 0, 0, 0, 0, 0 },
    { 0, 17, 8, 8, 3, 0, 0, 0, 0, 0, 0, 0, 0 }, { 0, 8, 5, 5, 1, 0, 0, 0, 0, 0, 0, 0, 0 },
}
local OVR_BONUS = { 8, 8, 9, 9, 9, 8, 8, 8, 8, 10, 10, 9, 8 }
local OVR_WF = { 0, 23, 56, 56, 23, 23, 56, 56, 37, 47, 47, 37, 38 }

local function curve(a)
    if a <= 61 then return a - 9 end
    local adj = { [62] = -6, [63] = -4, [64] = -2, [65] = 0, [66] = 1, [67] = 3, [68] = 5, [69] = 6, [70] = 7, [71] = 8 }
    if adj[a] then return a + adj[a] end
    if a <= 73 then return a + 10 elseif a <= 75 then return a + 12 elseif a <= 77 then return a + 13 end
    return a + 14
end

-- ab is an array in ABIL order; pi is 1-based index into POS
local function overall(ab, pi, wf)
    local s = 0
    for k = 1, 20 do s = s + (ab[k] - 25) * OVR_W[k][pi] end
    local gka = floor((ab[21] + ab[25]) / 2)
    local gkr = floor((ab[22] + ab[23] + ab[24]) / 3)
    if pi == 1 then s = s + (gka - 25) * 50 + (gkr - 25) * 48 end
    s = s + (wf - 1) * OVR_WF[pi]
    local base = floor((s + 50) / 100) + OVR_BONUS[pi]
    if pi == 1 then return math.max(40, base) end
    local tot = 0
    for k = 1, 20 do tot = tot + ab[k] end
    local avg = floor((floor((tot + gka + gkr) * 100 / 22) + 50) / 100)
    return math.max(40, floor((base * 60 + curve(avg) * 40 + 50) / 100))
end

-- Abilities for a new overall: the abilities that count for his position move one point at a time,
-- heaviest first, until the overall formula gives the target. Returns the new list and the overall
-- reached (the target, unless every ability that counts is already at 40 or 99).
local function retarget(ab, pi, wf, target)
    local out = {}
    for k = 1, 25 do out[k] = ab[k] end
    local keys = {}
    for k = 1, 20 do if OVR_W[k][pi] > 0 then keys[#keys + 1] = k end end
    table.sort(keys, function(a, b) if OVR_W[a][pi] ~= OVR_W[b][pi] then return OVR_W[a][pi] > OVR_W[b][pi] end return a < b end)
    if pi == 1 then keys = { 21, 24, 22, 25, 23, 14, 15 } end
    -- the abilities that do not count for the position still move the average: they give the fine
    -- steps when a point on a heavy ability would go one too far
    local fine, heavy = {}, {}
    for _, k in ipairs(keys) do heavy[k] = true end
    for k = 1, 20 do if not heavy[k] then fine[#fine + 1] = k end end
    local cur = overall(out, pi, wf)
    local forced = 0
    for _ = 1, 300 do
        if cur == target then break end
        local dir = (target > cur) and 1 or -1
        local moved = false
        for _, list in ipairs({ keys, fine }) do
            for _, k in ipairs(list) do
                local v = out[k] + dir
                if v >= 40 and v <= 99 then
                    out[k] = v
                    local now = overall(out, pi, wf)
                    if (now - target) * dir > 0 then
                        out[k] = v - dir      -- one point too far: leave this ability, try the next
                    else
                        cur, moved = now, true
                        if cur == target then break end
                    end
                end
            end
            if moved or cur == target then break end
        end
        if not moved and cur ~= target then
            -- every single point jumps past the target (the average crosses a step of the curve):
            -- trade points instead, one up on an ability that counts and one down on one that does
            -- not (or the reverse), so the average stays and only the weighted part moves
            forced = forced + 1
            if forced > 14 or #fine == 0 then break end
            local done = false
            -- a different pair each time, so no single ability takes all the trades
            for step = 0, #keys - 1 do
                local k = keys[(forced + step) % #keys + 1]
                for jj = 0, #fine - 1 do
                    local j = fine[(forced + jj) % #fine + 1]
                    local vk, vj = out[k] + dir, out[j] - dir
                    if not done and vk >= 40 and vk <= 99 and vj >= 40 and vj <= 99 then
                        out[k], out[j] = vk, vj
                        local now = overall(out, pi, wf)
                        if (now - target) * dir > 0 then
                            out[k], out[j] = vk - dir, vj + dir
                        else
                            cur, done = now, true
                        end
                    end
                end
                if done then break end
            end
            if not done then break end
        end
    end
    return out, cur
end

function X.gauss2(u1, u2) return math.sqrt(-2 * math.log(math.max(u1, 1e-9))) * math.cos(2 * math.pi * u2) end

-- a player's career, fixed for the career from the career salt and his id: peak age, decline age,
-- decline speed and ceiling (potential + fix + a personal spread, lowered for high potentials)
local function career_curve(salt, pid, pos, pot, fix, exact)
    local R = CFG.ratings
    local DECLINE_SHIFT = { GK = 2, CB = 1 }
    local bypos = R.peak_by_position
    -- peak age: any whole age from peak_min to peak_max, equally likely (goalkeepers 2 later)
    local pk = R.peak_min + floor(unit(salt, pid, 21) * (R.peak_max - R.peak_min + 1)) + (bypos and pos == "GK" and 2 or 0)
    local dk = clamp(floor(R.decline_age + (bypos and DECLINE_SHIFT[pos] or 0)
        + R.decline_sd * X.gauss2(unit(salt, pid, 23), unit(salt, pid, 24)) + 0.5), 26, 35)
    local speed = math.exp(R.decline_speed_sd * X.gauss2(unit(salt, pid, 25), unit(salt, pid, 26)))
    local sp = R.ceiling_sd * X.gauss2(unit(salt, pid, 27), unit(salt, pid, 28))
    -- (a potential set by hand is his expected peak: no high-potential shift)
    local ceil = pot + (fix or 0) + sp - (exact and 0 or R.ceiling_top_shift * math.max(0, pot - R.ceiling_top_from))
    return { pk = pk, dk = dk, speed = speed, ceil = ceil }
end

-- Season-end rating change for one player (not yet applied in the game).
--   age, ovr = at the last season change; pot = his potential; share = games he started / games
--   his club played (nil = unknown, treated as a squad player); form = points from form (nil = none);
--   cv = career_curve; u1..u4 = random numbers in [0, 1)
-- Before his peak age he closes part of the gap to his ceiling (more the fewer years are left),
-- between peak and decline age a little more of it, from the decline age he loses points.
-- tr (your club's players only, v95, TA's training ground; claude/fl27-growth-and-training-analysis.md):
-- { q = training quality 0..1, steps = steps this season, paid = overall already paid by
-- training_step }. b = this rule's own change before rounding and caps.
-- v97: also returns the change split into parts (they add up to it): age (curve and potential),
-- playing_time, form, luck (noise and the random rounding), training, ceiling, cap, paid_floor;
-- a bad season replaces the rule (then the whole change is in parts.slump)
local function rating_delta(age, ovr, pot, share, form, cv, u1, u2, u3, u4, tr)
    local R = CFG.ratings
    -- a bad season can hit anyone, regulars included: no growth, and 1 or 2 points lost
    if u3 and u3 < R.slump_chance then
        local lo, hi = R.slump_points[1], R.slump_points[2]
        local n = -clamp(lo + floor(u3 / R.slump_chance * (hi - lo + 1)), lo, hi)
        return n, { slump = n }
    end
    local parts = { age = 0, playing_time = 0, form = 0, luck = 0, training = 0, ceiling = 0, cap = 0, paid_floor = 0 }
    local s = share or 0.4
    local idle = s < R.idle and age <= R.idle_max_age
    local pf = idle and R.play.idle or ((s >= R.regular) and R.play.regular or ((s >= R.rotation) and R.play.rotation or R.play.fringe))
    local gap = math.max(0, cv.ceil - ovr)
    local d
    if age < cv.pk then
        local g = gap * (1 - (1 - R.close_by_peak) ^ (1 / (cv.pk - age)))
        if age <= R.elite_max_age and pot >= R.elite_potential then g = g * (1 + R.elite_boost) end
        if age <= R.prodigy_max_age and pot >= R.prodigy_potential then g = g * (1 + R.prodigy_boost) end
        d = g * pf
        if idle then d = d - R.idle_drop end
        parts.age = g
    elseif age < cv.dk then
        d = gap * R.plateau * pf
        parts.age = gap * R.plateau
    else
        parts.age = (R.decline[age - cv.dk + 1] or R.late) * cv.speed
        d = parts.age * (s >= R.regular and R.decline_regular or 1)
    end
    parts.playing_time = d - parts.age
    if form then d = d + form parts.form = form end
    -- luck (normal), then round at random between the two neighbours
    local luck = R.noise * X.gauss2(u1, u2)
    d = d + luck
    local before_tr = d
    local young = tr and age <= 23
    local q85 = young and tr.q >= 0.85
    if tr then
        local steps, q = tr.steps, tr.q
        if d >= 0 then
            d = d * (0.85 + 0.30 * q) - 1.0 * math.max(0, 1 - steps / 3)
        else
            -- v97 (via Technical Area): no individual work hurts veterans too, 60% of the growth term
            d = d * (1.10 - 0.30 * q) + math.min(0.3, steps * 0.15) - 0.6 * math.max(0, 1 - steps / 2)
        end
        if age < cv.pk then
            -- steps stand in for matches: at least 0.3 a step, up to 60% of a regular starter's gain
            local reg = gap * (1 - (1 - R.close_by_peak) ^ (1 / (cv.pk - age))) * R.play.regular
            d = math.max(d, math.min(steps * 0.3, 0.6 * reg))
        end
    end
    parts.training = d - before_tr
    local n = floor(d + u4)
    parts.luck = luck + (n - d)
    -- the ceiling holds: he can end at most a point above it (two for a young player trained at q 0.85+)
    local lim = floor(math.max(cv.ceil, ovr)) + 1 + (q85 and 1 or 0)
    if n > 0 and ovr + n > lim then local m = math.max(0, lim - ovr) parts.ceiling = m - n n = m end
    -- prodigies (young regulars with a very high potential) can jump further in one season
    local up = (age <= R.prodigy_max_age and pot >= R.prodigy_potential and s >= R.regular) and R.prodigy_max_up or R.max_up
    -- the best training lifts the cap: +0.5 at q 0.70, +1 at q 0.85 (23 and under)
    if young then up = up + (tr.q >= 0.85 and 1 or (tr.q >= 0.70 and 0.5 or 0)) end
    local m = clamp(n, -R.max_down, floor(up + (u4 or 0)))
    parts.cap, n = m - n, m
    -- a step already paid during the season is not taken back from a player before his peak
    if tr and age < cv.pk and tr.paid and n < tr.paid then parts.paid_floor = tr.paid - n n = tr.paid end
    return n, parts
end

local function est_value(o, a)
    local base = math.max(0.5, ((o - 58) ^ 2) / 8.0)
    local f
    if a <= 21 then f = 1.35 elseif a <= 25 then f = 1.15 elseif a <= 29 then f = 1.0
    elseif a <= 32 then f = 0.72 else f = math.max(0.18, 0.65 - (a - 32) * 0.08) end
    return round2(base * f)
end
local function est_potential(o, a)
    local b
    if a <= 18 then b = 10 elseif a <= 20 then b = 7 elseif a <= 22 then b = 5 elseif a <= 24 then b = 3 else b = 1 end
    return math.min(99, o + b)
end


-- ---------------------------------------------------------------------------------------------
-- season-end ratings: playing time and form from the game's own match records

-- The ML keeps one record per played match: 52-byte header (competition at +20, date at +24, the
-- two team identities at +36 and +40), then two team blocks of 272 bytes (17 entries of 16 bytes;
-- simulated matches fill the 11 starters). Entry: u64 player key (slot, id), u8 goals, u8 assists,
-- u16, u32 with the match rating x10 in bits 7-13.
-- raw = the memory holding the records; id_of_slot[slot] = player id; is_club[identity] = true for
-- club teams (national teams are left out). Returns starts and rating sums per player id, rated
-- games per player, and games per club identity.
-- a player's potential for the ratings step; u = his personal draw in [0, 1)
function X.rating_potential(ovr, age, u, u_tail)
    local R = CFG.ratings
    local room = 0
    for _, e in ipairs(R.potential_room) do if age <= e[1] then room = e[2] break end end
    local lo, hi = R.potential_spread[1], R.potential_spread[2]
    local x = room + lo + u * (hi - lo)
    if x > 0 then x = x * clamp(1 - (ovr - R.potential_high_from) * R.potential_high_slope, R.potential_high_min, 1) end
    local extra = 0
    if u_tail then
        for _, e in ipairs(R.potential_tail) do
            if age <= e[1] then
                if e[2] > 0 and e[2] < 1 then
                    extra = math.min(R.potential_tail_max, floor(math.log(math.max(u_tail, 1e-12)) / math.log(e[2])))
                end
                break
            end
        end
    end
    return clamp(floor(ovr + x + 0.5) + extra, ovr, 99)
end

-- v99: real-life rating scale (a league's best about 7.3 to 7.5 over a season, an average
-- regular 6.6 to 6.8). Save 8, 2026/27 to 24 Apr (findings 78): simulated ratings, any club, mean
-- 5.75 and SD 0.27 over season averages (single matches capped at 6.5); matches the user played
-- (subs stored, 49 ratings) mean 6.4, SD 0.95. Linear rescale to centre 6.7: simulated SD 0.40,
-- played SD 0.65 (provisional until about 10 played matches).
X.REAL = { centre = 6.7, sim = { 5.75, 0.27, 0.40 }, played = { 6.4, 0.95, 0.65 } }
function X.real_rating(x, played)
    x = tonumber(x)
    if not x then return nil end
    local p = played and X.REAL.played or X.REAL.sim
    return floor((X.REAL.centre + (x - p[1]) / p[2] * p[3]) * 100 + 0.5) / 100
end
-- a played match rating (x10) on the simulated scale, for the season-end form term
function X.sim_equiv10(r)
    local a, b = X.REAL.played, X.REAL.sim
    return floor((b[1] + (r / 10 - a[1]) / a[2] * b[2]) * 10 + 0.5)
end
-- a match the user played himself: substitutes are stored (simulated matches keep 11 a side)
function X.user_played(s, q)
    for side = 0, 1 do
        local b = q + 52 + side * 272
        for i = 11, 16 do
            local slot, pid = u32s(s, b + i * 16), u32s(s, b + i * 16 + 4)
            if pid ~= 0 and slot < 400000 then return true end
        end
    end
    return false
end

function X.collect_stats(raw, id_of_slot, is_club, yield)
    local starts, rsum, rated, games = {}, {}, {}, {}
    local byte = string.byte
    local q, last, found = 0, #raw - 596, 0
    while q <= last do
        local step = 4
        local yh = byte(raw, q + 26)
        if yh == 7 or yh == 8 then
            local mo, d = byte(raw, q + 27), byte(raw, q + 28)
            if mo >= 1 and mo <= 12 and d >= 1 and d <= 31 then
                local hit = false
                local pl = X.user_played(raw, q)
                for side = 0, 1 do
                    local b = q + 52 + side * 272
                    local valid, pids = 0, {}
                    for i = 0, 10 do
                        local lo, hi = u32s(raw, b + i * 16), u32s(raw, b + i * 16 + 4)
                        if hi ~= 0 and id_of_slot[lo] == hi then
                            valid = valid + 1
                            pids[#pids + 1] = { hi, floor(u32s(raw, b + i * 16 + 12) / 128) % 128 }
                        end
                    end
                    if valid >= 8 then
                        hit = true
                        local ident = u32s(raw, q + 36 + side * 4)
                        if is_club[ident] then
                            games[ident] = (games[ident] or 0) + 1
                            for _, e in ipairs(pids) do
                                local pid, r = e[1], e[2]
                                starts[pid] = (starts[pid] or 0) + 1
                                if r >= 30 and r <= 100 then
                                    -- v99: played matches use a wider scale; form compares on the simulated one
                                    if pl then r = X.sim_equiv10(r) end
                                    rsum[pid] = (rsum[pid] or 0) + r
                                    rated[pid] = (rated[pid] or 0) + 1
                                end
                            end
                        end
                    end
                end
                if hit then step = 596 found = found + 1 end
            end
        end
        -- after the first record the rest of the array is read a record at a time (empty slots too)
        if found > 0 then step = 596 end
        q = q + step
        if yield and q % 400000 < step then yield() end
    end
    return { starts = starts, rsum = rsum, rated = rated, games = games, matches = found }
end

-- the first 0x1C bytes of a player record with the 25 abilities replaced
function X.pack_abilities(head, ab)
    local t = { head:byte(1, 0x1C) }
    for k = 1, 25 do
        local off, start = ABIL[k][2], ABIL[k][3]
        local v = t[off + 1] + (t[off + 2] or 0) * 256
        v = v - band(v, lshift(0x7F, start)) + lshift(ab[k], start)
        t[off + 1] = v % 256
        if t[off + 2] then t[off + 2] = floor(v / 256) % 256 end
    end
    local out = {}
    for k = 1, #t do out[k] = string.char(t[k]) end
    return table.concat(out)
end

function X.read_abilities(r)
    local ab = {}
    for k = 1, 25 do
        local v = bits(r, ABIL[k][2], ABIL[k][3], 7)
        if v < 40 or v > 99 then return nil end
        ab[k] = v
    end
    return ab
end

X.RATE_GROUP = { GK = "GK", CB = "DEF", LB = "DEF", RB = "DEF", DMF = "MID", CMF = "MID", AMF = "MID",
                     LMF = "MID", RMF = "MID", LWF = "ATT", RWF = "ATT", SS = "ATT", CF = "ATT" }

-- The season's rating changes. The game moves ratings by age alone during the season and again at
-- the season change; this sets the net change instead: each player goes to his rating at the last
-- season change plus what his age, playing time and form earned (rating_delta).
--   player_rec(i) = record i, np records; base[pid] = last season change { ovr, age, pot };
--   stats from X.collect_stats (nil = no playing data, every player counts as a squad player);
--   human = identity of your club (left alone). Returns the list of changes
--   { slot, pid, head (new first 0x1C bytes), from (rating now), to }, and counts.
function X.rate_players(player_rec, np, base, stats, human, seed, salt, yield, vseason)
    local R = CFG.ratings
    local info = {}
    -- form: a player's average match rating against the average of players of his kind of position
    -- rated within 3 points of him (wider when fewer than 15 such players have enough rated games).
    -- A straight line over-predicted for the best players (their match ratings flatten at the top).
    local fit = {}
    for i = 0, np - 1 do
        local r = player_rec(i)
        local pid = u32s(r, 0x30)
        if pid ~= 0 and X.slot_ok(u16s(r, 0x2C), i) and base[pid] then
            local pi = bits(r, 0x07, 4, 4) + 1
            if pi <= 13 then
                info[#info + 1] = { i, pid, pi }
                local n = stats and stats.rated[pid]
                if n and n >= R.form_min_games then
                    local g = X.RATE_GROUP[POS[pi]]
                    local f = fit[g] or { n = {}, sum = {} }
                    local o = base[pid].ovr
                    f.n[o], f.sum[o] = (f.n[o] or 0) + 1, (f.sum[o] or 0) + stats.rsum[pid] / n / 10
                    fit[g] = f
                end
            end
        end
        if yield and i % 4000 == 0 then yield() end
    end
    local function expected(f, o)
        for _, w in ipairs({ 3, 4, 5, 6, 8, 10, 15 }) do
            local n, sum = 0, 0
            for k = o - w, o + w do n, sum = n + (f.n[k] or 0), sum + (f.sum[k] or 0) end
            if n >= 15 then return sum / n end
        end
    end
    -- clubs with no recorded games (no league in Master League): playing time from squad rank
    local rank = {}
    if stats then
        local nogame = {}
        for _, e in ipairs(info) do
            local c = u32s(player_rec(e[1]), 0x12C)
            if c ~= 0xFFFFFFFF and c ~= human and not (stats.games[c] and stats.games[c] > 0) then
                nogame[c] = nogame[c] or {}
                table.insert(nogame[c], { pid = e[2], ovr = base[e[2]].ovr })
            end
        end
        for _, list in pairs(nogame) do
            table.sort(list, function(a, b) if a.ovr ~= b.ovr then return a.ovr > b.ovr end return a.pid < b.pid end)
            for k, x in ipairs(list) do rank[x.pid] = k end
        end
    end
    -- regens keep the potential the regen module gave them
    local regen = X.regen_potentials()
    local changes, rows, count = {}, {}, { up = 0, down = 0, same = 0, reborn = 0, skipped = 0 }
    for k, e in ipairs(info) do
        local i, pid, pi = e[1], e[2], e[3]
        local r = player_rec(i)
        local b = base[pid]
        local age = bits(r, 0x1C, 0, 6)
        local club = u32s(r, 0x12C)
        local ab = X.read_abilities(r)
        if age < b.age then
            -- the game brought a retired player back as a youngster under the same id: a new player
            base[pid] = nil
            count.reborn = count.reborn + 1
        elseif (club == human and not (R.your_club and X.train_in)) or not ab then
            count.skipped = count.skipped + 1
        else
            local wf = bits(r, 0x22, 4, 2) + 1
            local now = overall(ab, pi, wf)
            local rg = regen[pid]
            -- (only if his age fits: the file is the last played save's)
            if rg and b.src ~= 1 and (not vseason or math.abs(b.age - (rg.age + vseason - rg.season)) <= 1) then
                b.pot, b.src = math.max(rg.pot, b.ovr), 1
            elseif CFG.potential_override[pid] and not (rg and b.src == 1) then
                b.pot, b.src = CFG.potential_override[pid], 2
            elseif not b.pot or b.pot == 0 then
                b.pot = X.rating_potential(b.ovr, b.age, unit(salt, pid, 3), unit(salt, pid, 4))
            end
            local share, form = nil, nil
            if club == 0xFFFFFFFF then
                share = 0
            elseif stats then
                local g = stats.games[club]
                if g and g > 0 then share = clamp((stats.starts[pid] or 0) / g, 0, 1)
                elseif rank[pid] then
                    local rk = rank[pid]
                    share = clamp((rk <= 11 and 0.7 or (rk <= 18 and 0.35 or 0.1)) + (unit(seed, pid, 6) - 0.5) * 0.2, 0, 1)
                end
                local n = stats.rated[pid]
                local f = fit[X.RATE_GROUP[POS[pi]]]
                local e = n and n >= R.form_min_games and f and expected(f, b.ovr)
                if e then form = clamp((stats.rsum[pid] / n / 10 - e) * R.form_scale, -1, 1) * R.form_max end
            end
            local fix = (b.src == 2) and 0 or (b.src == 1) and R.potential_fix_regen or ((b.aref or b.age) <= 23 and R.potential_fix_young or R.potential_fix_old)
            local cv = career_curve(salt, pid, POS[pi], b.pot, fix, b.src == 2)
            local tr
            if club == human then
                local ti = X.train_in[pid] or {}
                local steps = ti.steps or 0
                local q = 0.45 * math.min(1, steps / 5) + 0.30 * clamp(((ti.sharp or 35) - 35) / 40, 0, 1)
                    + 0.25 * clamp(1 - ((ti.tired or 35) - 35) / 40, 0, 1) - math.min(0.3, (ti.lost or 0) / 120)
                tr = { q = clamp(q, 0, 1), steps = steps, paid = (X.train_paid and X.train_paid[pid]) or 0 }
            end
            local d, parts = rating_delta(b.age, b.ovr, b.pot, share, form, cv, unit(seed, pid, 1), unit(seed, pid, 2),
                unit(seed, pid, 5), unit(seed, pid, 7), tr)
            local target = clamp(b.ovr + d, 40, 99)
            if target ~= now then
                local nab, reached = retarget(ab, pi, wf, target)
                if reached ~= now then
                    changes[#changes + 1] = { slot = i, pid = pid, head = X.pack_abilities(r, nab), from = now, to = reached,
                                              base = b.ovr, age = age, share = share }
                end
                target = reached
            end
            rows[pid] = { before = b.ovr, after = target, age = b.age, pot = b.pot, src = b.src or 0, share = share,
                          form = form, ceil = cv.ceil, pk = cv.pk, dk = cv.dk, capped = (d == R.max_up or d == -R.max_down),
                          q = tr and tr.q, steps = tr and tr.steps, mine = club == human or nil, parts = club == human and parts or nil }
            if target > b.ovr then count.up = count.up + 1 elseif target < b.ovr then count.down = count.down + 1
            else count.same = count.same + 1 end
        end
        if yield and k % 1500 == 0 then yield() end
    end
    return changes, count, rows
end

-- ---------------------------------------------------------------------------------------------
-- world snapshot: team table string (nt * 0x690) and a function giving player record i (0x17C)

local TEAM_STRIDE, PLAYER_STRIDE = 0x690, 0x17C

-- the game's league ids (team record +0x2EC), as the ML itself has the clubs after promotions
-- a player record's own index (u16 at +0x2C) equals its slot; from slot 65,535 on (worlds of more
-- than 65,535 players, e.g. GigaPack before its trim) the game stores 65,535 for every record
function X.slot_ok(idx, i) return idx == i or (i >= 0xFFFF and idx == 0xFFFF) end

local GAME_LEAGUE = { [17] = "ENG1", [18] = "ITA1", [19] = "ESP1", [20] = "FRA1", [21] = "NED1", [22] = "POR1",
    [50] = "GER1", [79] = "ENG2", [80] = "ESP2", [81] = "FRA2", [82] = "ITA2", [115] = "BEL1", [116] = "RUS1",
    [117] = "GRE1", [118] = "TUR1", [133] = "SCO1", [141] = "DEN1" }

-- a club's league when the ini does not say: its country's top division (FL27 country ids)
local COUNTRY_LEAGUE = { [204] = "ENG1", [236] = "ESP1", [210] = "GER1", [215] = "ITA1", [208] = "FRA1",
    [228] = "POR1", [224] = "NED1", [197] = "BEL1", [232] = "SCO1", [190] = "TUR1", [211] = "GRE1",
    [146] = "BRA1", [144] = "ARG1", [124] = "MEX1", [31] = "KSA1" }

-- continent from the FL27 country id (Asia 1-41, Africa 44-98, North/Central America 110-140,
-- South America 144-153, Oceania 162-166, Europe 189-245; Serbia 47, Uzbekistan 240 by hand)
local function region_of(country)
    if country == 47 then return "eu" end
    if country == 240 then return "as" end
    if country >= 189 then return "eu" end
    if country >= 162 then return "oc" end
    if country >= 144 then return "sa" end
    if country >= 110 then return "na" end
    if country >= 44 then return "af" end
    if country >= 1 then return "as" end
    return nil
end

-- list entries are team ids or team names (as the game shows them, any case)
local function listed(list, team_id, lname)
    -- v116: a name several clubs share counts only for the club that owns it (CFG.name_owner)
    local owner = CFG.name_owner and CFG.name_owner[lname]
    for _, v in ipairs(list) do
        if v == team_id or (type(v) == "string" and v:lower() == lname and (not owner or owner == team_id)) then return true end
    end
    return false
end

local function tier_of(team_id, name)
    if CFG.tier_override and CFG.tier_override[team_id] then return CFG.tier_override[team_id] end
    local lname = (name or ""):lower()
    for _, t in ipairs({ "elite", "major", "minor", "lower", "small" }) do
        if listed(CFG[t], team_id, lname) then return t end
    end
    return "standard"
end

local assemble_world
local function build_world(team_raw, nt, player_rec, np, yield)
    local team_by_ident, team_name, team_country, team_stats = {}, {}, {}, {}
    for i = 0, nt - 1 do
        local ident = u32s(team_raw, i * TEAM_STRIDE)
        if band(ident, 0x3FFF) == i and ident >= 16384 then
            local tid = floor(ident / 16384)
            team_by_ident[ident] = tid
            local nm = team_raw:sub(i * TEAM_STRIDE + 5, i * TEAM_STRIDE + 68)
            team_name[tid] = nm:match("^[^%z]*")
            -- the club's country (FL27 team record +0x418: 204 England, 236 Spain, 146 Brazil...)
            team_country[tid] = team_raw:byte(i * TEAM_STRIDE + 0x418 + 1)
            -- league standings (team record +0x2EC): u16 league id (0xFFFF = not in a played league),
            -- u8 points, played, won, drawn, lost, then u32 goals for and u32 goals against at +0x2F4
            local b = i * TEAM_STRIDE + 0x2EC
            local lid = team_raw:byte(b + 1) + team_raw:byte(b + 2) * 256
            team_stats[tid] = { lid = lid, pts = team_raw:byte(b + 3), played = team_raw:byte(b + 4),
                                won = team_raw:byte(b + 5), drawn = team_raw:byte(b + 6), lost = team_raw:byte(b + 7),
                                gf = team_raw:byte(b + 9) + team_raw:byte(b + 10) * 256,
                                ga = team_raw:byte(b + 13) + team_raw:byte(b + 14) * 256 }
        end
    end
    -- first pass: ids, to leave out the ids the database lists twice
    local seen, dup, recs = {}, {}, {}
    for i = 0, np - 1 do
        local r = player_rec(i)
        local pid = u32s(r, 0x30)
        if pid ~= 0 and X.slot_ok(u16s(r, 0x2C), i) then
            if seen[pid] then dup[pid] = true else seen[pid] = true end
            recs[#recs + 1] = { i, pid }
        end
        if yield and i % 4000 == 0 then yield() end
    end
    local players, rosters, order = {}, {}, {}
    for _, e in ipairs(recs) do
        local i, pid = e[1], e[2]
        if not dup[pid] then
            local r = player_rec(i)
            local age = bits(r, 0x1C, 0, 6)
            local pi = bits(r, 0x07, 4, 4) + 1
            local ok = age >= 15 and age <= 50 and pi <= 13
            local ab = {}
            if ok then
                for k = 1, 25 do
                    local a = ABIL[k]
                    local v = bits(r, a[2], a[3], 7)
                    if v < 40 or v > 99 then ok = false break end
                    ab[k] = v
                end
            end
            if ok then
                local wf = bits(r, 0x22, 4, 2) + 1
                local o = overall(ab, pi, wf)
                local club = team_by_ident[u32s(r, 0x12C)]
                local p = {
                    id = pid, slot = i, name = r:sub(0x39, 0x39 + 45):match("^[^%z]*"), club = club,
                    pos = POS[pi], group = GROUP[POS[pi]], age = age, ovr = o,
                    pot = est_potential(o, age), value = est_value(o, age),
                    wage = math.max(1.0, u32s(r, 0x15C) / 1000.0), years = 2.0,
                    -- nationality (country id, same scale as the clubs' countries) and yearly salary
                    -- in units of 100 euros
                    nat = r:byte(0x144 + 1), salary = u32s(r, 0x15C),
                    -- market value in the ML is stored in units of 100 euros; keep it in millions
                    mv = u32s(r, 0x174) / 10000.0, tid = club,
                    imp = math.max(0.1, math.min(1.0, (o - 60) / 30.0)),
                }
                players[#players + 1] = p
            end
        end
        if yield and #players % 4000 == 0 then yield() end
    end
    return assemble_world(players, team_name, team_country, team_stats)
end

-- clubs, squads and standings from a player list (also used by the offline multi-season test)
function assemble_world(players, team_name, team_country, team_stats)
    team_country = team_country or {}
    team_stats = team_stats or {}
    local rosters = {}
    for _, p in ipairs(players) do
        if p.club then
            rosters[p.club] = rosters[p.club] or {}
            local ro = rosters[p.club]
            ro[#ro + 1] = p
        end
    end
    -- v116: a name in the ini that several clubs share (Liverpool FC in England and in Uruguay) belongs
    -- to the strongest of them (best eleven); the others are not listed by it, and lose a tier saved
    -- for them through that name in an earlier summer
    CFG.name_owner = {}
    do
        local named = {}
        for _, t in ipairs({ "elite", "major", "minor", "lower", "small" }) do
            for _, v in ipairs(CFG[t]) do if type(v) == "string" then named[v:lower()] = named[v:lower()] or t end end
        end
        for _, v in ipairs(CFG.excluded_clubs) do if type(v) == "string" then named[v:lower()] = named[v:lower()] or "" end end
        local holders = {}
        for tid, nm in pairs(team_name) do
            local ln = nm:lower()
            if named[ln] then
                local ovrs = {}
                for k, p in ipairs(rosters[tid] or {}) do ovrs[k] = p.ovr end
                table.sort(ovrs, function(a, b) return a > b end)
                local sum = 0
                for k = 1, math.min(11, #ovrs) do sum = sum + ovrs[k] end
                holders[ln] = holders[ln] or {}
                local h = holders[ln]
                h[#h + 1] = { tid = tid, xi = #ovrs > 0 and sum / math.min(11, #ovrs) or 0 }
            end
        end
        for ln, h in pairs(holders) do
            if #h > 1 then
                table.sort(h, function(a, b) if a.xi ~= b.xi then return a.xi > b.xi end return a.tid < b.tid end)
                CFG.name_owner[ln] = h[1].tid
                for k = 2, #h do
                    local tid = h[k].tid
                    local had = CFG.tier_override and CFG.tier_override[tid]
                    if had then
                        CFG.tier_override[tid] = nil
                        log(string.format("ai_transfers: %s (%d): its saved %s tier came from a name it shares with club %d, dropped",
                            team_name[tid], tid, had, h[1].tid))
                    end
                end
                log(string.format("ai_transfers: \"%s\" is the name of %d clubs; the ini means club %d (the strongest)", team_name[h[1].tid], #h, h[1].tid))
            end
        end
    end
    -- 5th tier picked by strength when the ini lists none: the small_count strongest clubs that are
    -- in no other tier (dynamic tier moves, once made, take over through tier_override)
    local auto_small = {}
    if #CFG.small == 0 and CFG.small_count > 0 then
        local cand = {}
        for tid, sq in pairs(rosters) do
            if tier_of(tid, team_name[tid]) == "standard" and not CFG.excluded[tid] and #sq >= 11 then
                local ovrs = {}
                for k, p in ipairs(sq) do ovrs[k] = p.ovr end
                table.sort(ovrs, function(a, b) return a > b end)
                local sum = 0
                for k = 1, math.min(11, #ovrs) do sum = sum + ovrs[k] end
                cand[#cand + 1] = { tid = tid, xi = sum / math.min(11, #ovrs) }
            end
        end
        table.sort(cand, function(a, b) if a.xi ~= b.xi then return a.xi > b.xi end return a.tid < b.tid end)
        for k = 1, math.min(CFG.small_count, #cand) do auto_small[cand[k].tid] = true end
    end
    local clubs, club_list = {}, {}
    for tid, sq in pairs(rosters) do
        local ovrs = {}
        for k, p in ipairs(sq) do ovrs[k] = p.ovr end
        table.sort(ovrs, function(a, b) return a > b end)
        local n, sum = math.min(18, #ovrs), 0
        for k = 1, n do sum = sum + ovrs[k] end
        local strength = n > 0 and pyround(sum / n) or 60
        local xsum = 0
        for k = 1, math.min(11, #ovrs) do xsum = xsum + ovrs[k] end
        local xi = #ovrs > 0 and xsum / math.min(11, #ovrs) or 60
        local tr = tier_of(tid, team_name[tid])
        if tr == "standard" and auto_small[tid] and not (CFG.tier_override and CFG.tier_override[tid]) then tr = "small" end
        if listed(CFG.excluded_clubs, tid, (team_name[tid] or ""):lower()) then CFG.excluded[tid] = true end
        local prestige, budget, arch
        if tr == "elite" then prestige, budget, arch = CFG.tier_prestige.elite, CFG.tier_budget.elite, "elite"
        elseif tr == "major" then prestige, budget, arch = CFG.tier_prestige.major, CFG.tier_budget.major, "contender"
        else
            if tr == "minor" or tr == "lower" or tr == "small" then
                prestige, budget = CFG.tier_prestige[tr], CFG.tier_budget[tr]
            else
                prestige = math.max(35, math.min(70, strength))
                budget = math.max(8.0, (strength - 58) * 4.0)
            end
            local agesum = 0
            for _, p in ipairs(sq) do agesum = agesum + p.age end
            arch = (agesum / #sq < 24.5) and "developer" or "midtable"
        end
        local maxw = 0
        for _, p in ipairs(sq) do if p.wage > maxw then maxw = p.wage end end
        local country = team_country[tid] or 0
        local ts = team_stats[tid]
        -- league: the game's own league id first, then the ini, then the country's top division
        local c = { id = tid, name = team_name[tid] or ("Team " .. tid), country = country, table = ts,
                    league = (ts and GAME_LEAGUE[ts.lid]) or CFG.leagues[tid] or COUNTRY_LEAGUE[country] or ("C" .. country),
                    prestige = prestige, strength = strength, xi = xi, budget = budget,
                    wage_ceiling = round2(math.max(40.0, maxw * 1.25)), arch = arch, tier = tr, squad = sq }
        clubs[tid] = c
        club_list[#club_list + 1] = c
        -- standing inside the club: overall rank and rank within his position group
        local byr = {}
        for k, p in ipairs(sq) do byr[k] = p end
        table.sort(byr, function(a, b) if a.ovr ~= b.ovr then return a.ovr > b.ovr end return a.id < b.id end)
        local gcount = {}
        for k, p in ipairs(byr) do
            p.rank = k
            gcount[p.group] = (gcount[p.group] or 0) + 1
            p.grank = gcount[p.group]
        end
    end
    -- club names in the settings: report any the game does not know (ids are not checked)
    local by_name = {}
    for tid, nm in pairs(team_name) do by_name[nm:lower()] = tid end
    for ln, tid in pairs(CFG.name_owner or {}) do by_name[ln] = tid end
    local function warn_unknown(list, what)
        for _, v in ipairs(list) do
            if type(v) == "string" and not by_name[v:lower()] then
                log(string.format("ai_transfers: %s: no club called \"%s\" in this database, ignored", what, v))
            end
        end
    end
    for _, t in ipairs({ "elite", "major", "minor", "lower", "small" }) do warn_unknown(CFG[t], t) end
    warn_unknown(CFG.excluded_clubs, "clubs to leave alone")
    -- rival pairs, "A vs B" with names or ids
    local rival = {}
    local function club_id(x)
        x = trim(x)
        return tonumber(x) or by_name[x:lower()]
    end
    for _, pair in ipairs(CFG.rivals) do
        local a, b = tostring(pair):match("^(.-)%s+[vV][sS]%s+(.-)$")
        local ia, ib = a and club_id(a), b and club_id(b)
        if ia and ib then
            rival[ia .. "|" .. ib], rival[ib .. "|" .. ia] = true, true
        else
            log(string.format("ai_transfers: rivals: could not match \"%s\", ignored", tostring(pair)))
        end
    end
    local by_id = {}
    for _, p in ipairs(players) do by_id[p.id] = p end
    return { players = players, clubs = clubs, club_list = club_list, rival = rival, by_id = by_id, team_name = team_name,
             team_country = team_country }
end

-- active loans (from the loans file) and which players are out on loan right now
local function attach_loans(world, loans)
    world.loans, world.on_loan = loans or {}, {}
    for _, ln in ipairs(world.loans) do
        local p = world.by_id[ln.pid]
        if p and p.club == ln.club then world.on_loan[p.id] = true end
    end
end

-- ---------------------------------------------------------------------------------------------
-- engine.py

-- needs per position group, plus the average rating of the current starters in each group
local function needs_of(club)
    local grouped = {}
    for g in pairs(CFG.targets) do grouped[g] = {} end
    for _, p in ipairs(club.squad) do local t = grouped[p.group] t[#t + 1] = p.ovr end
    local needs, starter_avg = {}, {}
    for g, target in pairs(CFG.targets) do
        local list = grouped[g]
        table.sort(list, function(a, b) return a > b end)
        local depth = clamp((target - #list) / math.max(target, 1))
        local sc = math.min(CFG.starters[g] or 1, #list)
        local quality
        if sc == 0 then quality = 1.0 else
            local s = 0
            for k = 1, sc do s = s + list[k] end
            quality = clamp((math.max(60.0, club.strength - 2.0) - s / sc) / 10.0)
            starter_avg[g] = s / sc
        end
        needs[g] = round4(clamp(math.max(0.03, 0.68 * depth + 0.32 * quality)))
    end
    return needs, starter_avg
end

local function fee_age(a)
    if a <= 21 then return 1.3 elseif a <= 24 then return 1.2 elseif a <= 28 then return 1.0
    elseif a == 29 then return 0.85 elseif a == 30 then return 0.7 elseif a == 31 then return 0.55
    elseif a == 32 then return 0.45 elseif a == 33 then return 0.35 end
    return 0.25
end

-- asking price of a player this window; the spread is fixed per player per window, the English
-- premium depends on the buyer
local function estimate_fee(p, buyer, seed)
    if not p.club then return 0.0 end
    local eng = buyer and buyer.league == "ENG1"
    local c = p.fee_cache
    if c and c.seed == seed then
        local v = c[eng and 1 or 2]
        if v then return v end
    else
        c = { seed = seed }
        p.fee_cache = c
    end
    local v = X.estimate_fee_raw(p, eng, seed)
    c[eng and 1 or 2] = v
    return v
end

function X.estimate_fee_raw(p, eng, seed)
    local f
    if CFG.fee_basis == "value" and (p.mv or 0) > 0 then
        f = p.mv * CFG.fee_value_multiplier
    else
        local base = CFG.fee_base80 * math.exp(CFG.fee_k * (p.ovr - 80))
        f = base * (CFG.fee_pos[p.pos] or 0.8) * fee_age(p.age)
    end
    if (p.rank or 99) <= 5 then f = f * CFG.fee_key_player end
    if eng then f = f * CFG.fee_english_buyer end
    -- the spread is fixed per player per window: which side of the peak, then how far
    local sp = CFG.fee_spread
    local z = math.abs(math.sqrt(-2 * math.log(math.max(unit(seed, 0x4645, p.id), 1e-9)))
        * math.cos(2 * math.pi * unit(seed, 0x4646, p.id)))
    local below = unit(seed, 0x4647, p.id) < sp.sd_below / (sp.sd_below + sp.sd_above)
    local pct = below and (sp.peak - sp.sd_below * z) or (sp.peak + sp.sd_above * z)
    pct = clamp(pct, sp.lo, sp.hi)
    local record = p.ovr >= CFG.record_min_ovr and p.age <= CFG.record_max_age
    if record then f = f * CFG.record_premium end
    local fee = f * (1 + pct)
    -- above the normal top of the market: stands now and then, otherwise lands just under it
    if fee > CFG.fee_normal_max and not record and unit(seed, 0x4648, p.id) >= CFG.fee_over_chance then
        fee = CFG.fee_normal_max * (0.93 + 0.07 * unit(seed, 0x4649, p.id))
    end
    return round2(clamp(fee, 0.5, CFG.fee_max))
end

local function priority_threshold(p)
    if p.age <= 19 then return CFG.age_16_19_min end
    if p.age <= 23 then return CFG.age_20_23_min end
    if p.age == 24 then return (CFG.age_20_23_min + CFG.age_25_plus_min) / 2.0 end
    return CFG.age_25_plus_min
end

local function profile_fit(buyer, p)
    local target
    if buyer.tier == "standard" or buyer.tier == "minor" or buyer.tier == "lower" or buyer.tier == "small" then
        target = math.max(60.0, buyer.strength - (p.age <= 21 and 3.0 or 1.0))
    elseif buyer.tier == "major" and p.age >= 24 and p.age <= 30 then
        -- FL27: majors also look at prime players at their own level
        target = buyer.strength + 1
    else
        target = priority_threshold(p)
        if buyer.tier == "elite" and p.age >= 24 then target = math.max(target, CFG.elite_main_min) end
    end
    local delta = p.ovr - target
    if delta >= 0 then return clamp(0.72 + delta * 0.055) end
    return clamp(0.72 + delta * 0.09)
end

local function age_fit(buyer, p)
    local r = CFG.age_ranges[buyer.arch] or { 20, 29 }
    if p.age >= r[1] and p.age <= r[2] then return 1.0 end
    return clamp(1.0 - math.min(math.abs(p.age - r[1]), math.abs(p.age - r[2])) / 10.0)
end

local function is_talent(p)
    local t = CFG.talent
    return p.age <= t.max_age and (p.ovr >= t.min_ovr or p.pot >= t.min_potential)
end

-- would he start at this club? fewer better players in his position group than it has starters
local function would_start(club, p)
    local better = 0
    for _, q in ipairs(club.squad) do
        if q.group == p.group and q.id ~= p.id and q.ovr > p.ovr then better = better + 1 end
    end
    return better < (CFG.starters[p.group] or 1)
end

-- outside his club's top fringe_rank, or behind its starters (+1) in his position group
local function is_fringe(p)
    return (p.rank or 99) > CFG.fringe_rank or (p.grank or 99) > (CFG.starters[p.group] or 1) + 1
end

-- would this player agree to join a smaller club this window? one roll per player per window
local function willing_to_step_down(seed, seller, buyer, p)
    local gap = seller.prestige - buyer.prestige
    if gap <= 0 then return true end
    local fringe = is_fringe(p)
    local kind = is_talent(p) and "talent" or (p.age >= 31 and "veteran" or "prime")
    local chance = CFG.step_down[kind][fringe and "fringe" or "regular"]
    if gap > 20 then chance = chance * 0.35 elseif gap > 10 then chance = chance * 0.6 end
    return unit(seed, 0x5749, p.id) < chance
end

local function rejected(world, buyer, p, fee, seed)
    local g = CFG.gates
    if p.club == buyer.id then return true end
    if p.age > g.max_age then return true end
    if fee > (buyer.reach_budget or buyer.budget) * g.max_budget_ratio then return true end
    if p.wage > buyer.wage_ceiling * g.max_wage_ratio then return true end
    if p.ovr >= g.star_ovr and buyer.prestige < g.star_min_prestige then
        if not (p.club == nil and p.age >= 31 and buyer.prestige >= g.star_min_prestige - 12) then return true end
    end
    local floor_q = buyer.strength - g.max_quality_drop
    local prospect = p.age <= 21 and p.pot >= buyer.strength + 4
    local developer = buyer.arch == "developer" and p.age <= 23 and p.pot >= buyer.strength
    if p.ovr < floor_q and not prospect and not developer then return true end
    local seller = p.club and world.clubs[p.club]
    if seller and not willing_to_step_down(seed, seller, buyer, p) then return true end
    if seller then
        if seller.prestige - buyer.prestige >= g.seller_prestige_gap and p.imp >= g.protected_importance
            and p.years > 1.0 and p.age <= 30 then return true end
    end
    return false
end

-- the n best entries of a list (unsorted), for an order `better` that never ties
function X.best_n(list, n, better)
    local h = {}
    local function down(i)
        local size = #h
        while true do
            local l, r, w = 2 * i, 2 * i + 1, i
            if l <= size and better(h[w], h[l]) then w = l end
            if r <= size and better(h[w], h[r]) then w = r end
            if w == i then return end
            h[i], h[w] = h[w], h[i]
            i = w
        end
    end
    for _, e in ipairs(list) do
        if #h < n then
            h[#h + 1] = e
            local i = #h
            while i > 1 do
                local p = math.floor(i / 2)
                if better(h[p], h[i]) then h[p], h[i] = h[i], h[p] i = p else break end
            end
        elseif better(e, h[1]) then
            h[1] = e
            down(1)
        end
    end
    return h
end

local function shortlist(world, buyer, seed, limit, yield)
    local needs, starter_avg = needs_of(buyer)
    local W = CFG.w
    local desired = buyer.strength + ((buyer.arch == "elite" or buyer.arch == "contender") and 2 or 0)
    local out = {}
    -- free agents only for clubs short of money, and only a few of them, so they never crowd the list
    local fa_ok = CFG.free_agents.enabled and buyer.budget < CFG.free_agents.low_budget
    local fa_n = 0
    local G = CFG.gates
    local floor_q = buyer.strength - G.max_quality_drop
    for idx, p in ipairs(world.players) do
        -- cheap gates first (each is also in rejected()): most of a big world fails one of them
        local cheap = p.club == buyer.id or p.age > G.max_age or p.wage > buyer.wage_ceiling * G.max_wage_ratio
            or (p.ovr < floor_q and not (p.age <= 21 and p.pot >= buyer.strength + 4)
                and not (buyer.arch == "developer" and p.age <= 23 and p.pot >= buyer.strength))
        local fee = cheap and 0 or estimate_fee(p, buyer, seed)
        local skip = cheap
        if not p.club then
            skip = not fa_ok or p.age > CFG.free_agents.max_age or fa_n >= 10
        end
        if not skip and not rejected(world, buyer, p, fee, seed) then
            if not p.club then fa_n = fa_n + 1 end
            local need = needs[p.group] or 0.03
            local quality = clamp(1.0 - math.abs(p.ovr - desired) / 16.0)
            local pot = clamp(math.max(0, p.pot - p.ovr) / 12.0 + (p.age <= 21 and 0.25 or 0.0))
            if buyer.arch == "developer" then pot = clamp(pot * 1.25) end
            local afford = fee <= 0.0 and 1.0 or clamp(1.0 - fee / math.max(buyer.budget, 1.0))
            local req = math.max(35.0, math.min(96.0, 35.0 + (p.ovr - 70.0) * 3.0))
            local prest = clamp(buyer.prestige / math.max(req, 1.0))
            local mfit = 0.55
            if p.club == nil then mfit = mfit + 0.20
            elseif world.clubs[p.club] and world.clubs[p.club].league == buyer.league then mfit = mfit + 0.15 end
            if p.years <= 1.0 then mfit = mfit + 0.15 end
            mfit = clamp(mfit)
            local score = W.need * need + W.quality * quality + W.potential * pot + W.affordability * afford
                + W.prestige * prest + W.age * age_fit(buyer, p) + W.market_fit * mfit
                + W.profile_fit * profile_fit(buyer, p) + W.randomness * unit(seed, buyer.id, p.id)
            -- talents are drawn to bigger clubs
            local from = p.club and world.clubs[p.club]
            if from and is_talent(p) and buyer.prestige > from.prestige then
                score = score + CFG.ambition_weight * clamp((buyer.prestige - from.prestige) / 20.0)
            end
            -- a club short of money looks at free agents first
            if not p.club and CFG.free_agents.enabled and buyer.budget < CFG.free_agents.low_budget then
                score = score + CFG.free_agents.weight * (1 - buyer.budget / CFG.free_agents.low_budget)
            end
            -- clubs lean towards players from their own country
            if p.nat and p.nat > 0 and p.nat == buyer.country then score = score + CFG.nation_weight end
            -- a starter wants to keep playing: a move to the bench counts against it
            if from and (p.grank or 99) <= (CFG.starters[p.group] or 1) and not would_start(buyer, p) then
                score = score - CFG.bench_penalty
            end
            -- a bigger club's fringe player is available and wants games: smaller clubs look there
            if from and from.prestige > buyer.prestige and is_fringe(p) then
                score = score + CFG.fringe_weight
            end
            out[#out + 1] = { p = p, score = score, need = need, idx = idx, fee = fee,
                              upgrade = p.ovr - (starter_avg[p.group] or 0) }
        end
        if yield and idx % 3000 == 0 then yield() end
    end
    local function better(a, b)
        if a.score ~= b.score then return a.score > b.score end
        if a.need ~= b.need then return a.need > b.need end
        return a.idx < b.idx
    end
    -- only the best `limit` are kept: a heap of them (worst on top), then one sort of those
    if #out > limit * 2 then out = X.best_n(out, limit, better) end
    table.sort(out, better)
    for k = #out, limit + 1, -1 do out[k] = nil end
    if buyer.tier == "elite" then
        -- elite: 85+ first, then young players above their age bar, then the rest
        for k, e in ipairs(out) do
            local p = e.p
            if p.ovr >= CFG.elite_main_min then e.bucket = 0
            elseif p.age <= 23 and p.ovr >= priority_threshold(p) then e.bucket = 1
            else e.bucket = 2 end
            e.pos = k
        end
        table.sort(out, function(a, b)
            if a.bucket ~= b.bucket then return a.bucket < b.bucket end
            if a.score ~= b.score then return a.score > b.score end
            return a.pos < b.pos
        end)
    end
    return out
end


-- League results for wealth: within each league, where the club finished against where its squad
-- says it should (rank by best-11 average): +1 = a full table above expectation, -1 below.
local function league_terms(world, tbl)
    local leagues = {}
    for _, c in ipairs(world.club_list) do
        local t = tbl[c.id]
        if t and t.lid ~= 65535 and t.played > 0 then
            leagues[t.lid] = leagues[t.lid] or {}
            local L = leagues[t.lid]
            L[#L + 1] = { c = c, t = t }
        end
    end
    local out = {}
    for _, L in pairs(leagues) do
        local n = #L
        if n >= 4 then
            table.sort(L, function(a, b)
                if a.t.pts ~= b.t.pts then return a.t.pts > b.t.pts end
                local ga, gb = a.t.gf - a.t.ga, b.t.gf - b.t.ga
                if ga ~= gb then return ga > gb end
                if a.t.gf ~= b.t.gf then return a.t.gf > b.t.gf end
                return a.c.id < b.c.id
            end)
            for k, e in ipairs(L) do e.rank = k end
            table.sort(L, function(a, b) if a.c.xi ~= b.c.xi then return a.c.xi > b.c.xi end return a.c.id < b.c.id end)
            for k, e in ipairs(L) do
                -- against expectation, plus a bonus for the title or a top-fifth finish and a
                -- penalty for the bottom three (a favourite that wins still gains)
                local term = (k - e.rank) / (n - 1)
                if e.rank == 1 then term = term + 0.5
                elseif e.rank <= math.ceil(n * 0.2) then term = term + 0.25
                elseif e.rank > n - 3 then term = term - 0.25 end
                out[e.c.id] = clamp(term, -1, 1)
            end
        end
    end
    return out
end

-- windows in order: winter-2027 comes right after summer-2026
local function window_index(key)
    local wn, y = tostring(key):match("^(%a+)%-(%d+)$")
    if not wn then return nil end
    return 2 * tonumber(y) - (wn == "winter" and 1 or 0)
end

-- the window n windows after key (summer-2026 + 1 = winter-2027, + 2 = summer-2027)
local function window_after(key, n)
    local i = window_index(key)
    if not i then return nil end
    i = i + n
    if i % 2 == 0 then return "summer-" .. floor(i / 2) end
    return "winter-" .. floor((i + 1) / 2)
end

-- after the market: season loans, the summer clean-out, then free agents to fill thin squads
local function fill_and_loan(world, human_id, wname, seed, rows, add_row, can_release, cooled_down, used, remaining, arrived)
    local function open_club(c) return c and c.id ~= human_id and not CFG.excluded[c.id] end
    local function size(c) return remaining[c.id] + (arrived[c.id] or 0) end
    -- loans
    local L = CFG.loans
    if L.enabled then
        local out_n, in_n, cands = {}, {}, {}
        for _, p in ipairs(world.players) do
            local c = p.club and world.clubs[p.club]
            if open_club(c) and c.tier ~= "standard" and not used[p.id] and p.age <= L.max_age and is_fringe(p)
                and p.pot >= c.strength - 2 and not (world.on_loan and world.on_loan[p.id])
                and unit(seed, 0x4C4F, p.id) < L.chance[wname] then
                cands[#cands + 1] = p
            end
        end
        table.sort(cands, function(a, b) if a.pot ~= b.pot then return a.pot > b.pot end return a.id < b.id end)
        for _, p in ipairs(cands) do
            local from = world.clubs[p.club]
            if (out_n[from.id] or 0) < L.out_per_club and cooled_down(p) and can_release(p) then
                local best, bw = nil, -1
                for _, c in ipairs(world.club_list) do
                    if open_club(c) and c.prestige < from.prestige and (in_n[c.id] or 0) < L.in_per_club
                        and p.ovr >= c.xi - L.play_gap and size(c) < CFG.max_squad
                        and not (world.rival[c.id .. "|" .. from.id]) then
                        -- the biggest club where he would still play, with a little luck; same league
                        -- helps, another continent mostly rules it out
                        local w = c.prestige + 4 * unit(seed, c.id, p.id)
                        if c.league == from.league then w = w + L.same_league end
                        local r1, r2 = region_of(c.country or 0), region_of(from.country or 0)
                        if r1 and r2 and r1 ~= r2 then w = w - L.other_continent end
                        if w > bw then best, bw = c, w end
                    end
                end
                if best then
                    -- how long: a length drawn per player, back after that many windows
                    local roll, len, acc = unit(seed, 0x4C45, p.id), nil, 0
                    for _, opt in ipairs(L.length[wname]) do
                        acc = acc + opt[2]
                        if not len and roll < acc then len = opt[1] end
                    end
                    add_row("loan", p, best, from, 0).back = window_after(world.window_key, len or 2)
                    out_n[from.id] = (out_n[from.id] or 0) + 1
                    in_n[best.id] = (in_n[best.id] or 0) + 1
                end
            end
        end
    end
    -- releases (summer). v118 (8 Dec): they run first in the window and the released players
    -- join this window's free-agent pool (another club can sign them before the deadline)
    local R = CFG.releases
    local released = {}
    if R.enabled and wname == "summer" then
        for _, c in ipairs(world.club_list) do
            if open_club(c) and size(c) > R.above then
                local cand = {}
                for _, p in ipairs(c.squad) do
                    if not used[p.id] and p.age >= R.min_age and p.ovr <= c.xi - R.gap
                        and not (world.on_loan and world.on_loan[p.id]) then cand[#cand + 1] = p end
                end
                table.sort(cand, function(a, b) if a.ovr ~= b.ovr then return a.ovr < b.ovr end return a.id < b.id end)
                local n = 0
                for _, p in ipairs(cand) do
                    if n >= R.per_club or size(c) <= R.above or not can_release(p) then break end
                    add_row("release", p, nil, c, 0)
                    released[p.id] = c.id
                    n = n + 1
                end
            end
        end
    end
    -- free agents for thin squads, every club with room (sell-only clubs included)
    local F = CFG.free_agents
    if F.enabled then
        local pool = {}
        for _, p in ipairs(world.players) do
            if ((not p.club and not used[p.id]) or released[p.id]) and p.age <= F.max_age then
                pool[p.group] = pool[p.group] or {}
                local g = pool[p.group]
                g[#g + 1] = p
            end
        end
        for _, g in pairs(pool) do table.sort(g, function(a, b) if a.ovr ~= b.ovr then return a.ovr > b.ovr end return a.id < b.id end) end
        local clubs = {}
        for _, c in ipairs(world.club_list) do if open_club(c) then clubs[#clubs + 1] = c end end
        table.sort(clubs, function(a, b) if a.prestige ~= b.prestige then return a.prestige > b.prestige end return a.id < b.id end)
        for _, c in ipairs(clubs) do
            local n, have = 0, {}
            for _, p in ipairs(c.squad) do have[p.group] = (have[p.group] or 0) + 1 end
            while size(c) < F.fill_to and n < F.per_window[wname] do
                -- the position group furthest below its target, then the best free agent who fits
                -- the club's level (not more than 2 above its best-11 average)
                local gbest, gap = nil, -99
                for gname, t in pairs(CFG.targets) do
                    local d = t - (have[gname] or 0)
                    if d > gap or (d == gap and gname < gbest) then gbest, gap = gname, d end
                end
                local pick
                local g = pool[gbest] or {}
                local fits = {}
                for _, p in ipairs(g) do
                    if (released[p.id] and released[p.id] ~= c.id or not used[p.id]) and p.ovr <= c.xi + 2 then
                        fits[#fits + 1] = p
                        if #fits >= 3 then break end
                    end
                end
                if #fits > 0 then pick = fits[1 + floor(unit(seed, 0x4641 + n, c.id) * #fits)] end
                if not pick then break end
                released[pick.id] = nil
                add_row("free", pick, c, nil, 0)
                have[gbest] = (have[gbest] or 0) + 1
                n = n + 1
            end
        end
    end
    -- v118: releases first (stable), so a released player is free before anyone signs him
    local rel, rest = {}, {}
    for _, r in ipairs(rows) do if r.kind == "release" then rel[#rel + 1] = r else rest[#rest + 1] = r end end
    for i = 1, #rel do rows[i] = rel[i] end
    for i = 1, #rest do rows[#rel + i] = rest[i] end
end

-- ---------------------------------------------------------------------------------------------
-- market.py resolve(), with the FL27 key-player protection

-- ---------------------------------------------------------------------------------------------
-- tier moves: each summer every club is ranked by best-11 average plus wealth; the tiers keep their
-- sizes, so a club ranked inside the tier above (by tier_margin places) for tier_streak summers in a
-- row moves up one tier, and one ranked below its tier moves down. tstate[club] = { tier, cand, streak }.
local TIER_ORDER = { "elite", "major", "minor", "lower", "small", "standard" }

local function tier_review(world, human_id, tstate, wealth_of)
    local list = {}
    for _, c in ipairs(world.club_list) do
        if c.id ~= human_id and not CFG.excluded[c.id] and #c.squad >= 11 then
            local w = wealth_of(c) or 1
            list[#list + 1] = { c = c, score = c.xi + 6 * math.log(math.max(w, 0.1)) }
        end
    end
    table.sort(list, function(a, b) if a.score ~= b.score then return a.score > b.score end return a.c.id < b.c.id end)
    -- tier sizes as they stand now; ranks 1..size1 belong to the top tier, and so on
    local size, ends, acc = {}, {}, 0
    for _, e in ipairs(list) do size[e.c.tier] = (size[e.c.tier] or 0) + 1 end
    for k, t in ipairs(TIER_ORDER) do acc = acc + (size[t] or 0) ends[k] = acc end
    local idx = {}
    for k, t in ipairs(TIER_ORDER) do idx[t] = k end
    local moved, out = {}, {}
    local margin = CFG.tier_margin or 2
    for rank, e in ipairs(list) do
        local c, k = e.c, idx[e.c.tier]
        local want = k
        if k > 1 and rank <= ends[k - 1] - margin then want = k - 1
        elseif k < #TIER_ORDER and rank > ends[k] + margin then want = k + 1 end
        local st = tstate[c.id] or {}
        local cand, streak = st.cand, st.streak or 0
        local tier = c.tier
        if want ~= k then
            local wt = TIER_ORDER[want]
            if cand == wt then streak = streak + 1 else cand, streak = wt, 1 end
            if streak >= CFG.tier_streak then
                moved[#moved + 1] = { c = c, from = tier, to = wt }
                tier, cand, streak = wt, nil, 0
            end
        else
            cand, streak = nil, 0
        end
        out[c.id] = { tier = tier, cand = cand, streak = streak }
    end
    return out, moved
end

local function plan_window(world, human_id, wname, seed, yield)
    local protected = {}
    for _, c in ipairs(world.club_list) do
        if c.tier ~= "standard" then
            local sq = {}
            for k, p in ipairs(c.squad) do sq[k] = p end
            table.sort(sq, function(a, b) if a.ovr ~= b.ovr then return a.ovr > b.ovr end return a.idx_hint < b.idx_hint end)
            for k = 1, math.min(CFG.protect_top_n[c.tier], #sq) do protected[sq[k].id] = true end
            for _, p in ipairs(sq) do
                if p.age < CFG.protect_young_under and p.ovr >= CFG.protect_young_min_ovr then protected[p.id] = true end
            end
        end
    end
    local marquee_used = 0

    local used, departures, remaining, remaining_g, group_arr = {}, {}, {}, {}, {}
    for _, c in ipairs(world.club_list) do
        remaining[c.id] = #c.squad
        local g = {}
        for _, p in ipairs(c.squad) do g[p.group] = (g[p.group] or 0) + 1 end
        remaining_g[c.id] = g
    end
    local order = { elite = 0, major = 1, minor = 2, lower = 3, small = 4, standard = 5 }
    local clubs = {}
    for k, c in ipairs(world.club_list) do clubs[k] = c end
    table.sort(clubs, function(a, b)
        if order[a.tier] ~= order[b.tier] then return order[a.tier] < order[b.tier] end
        if a.prestige ~= b.prestige then return a.prestige > b.prestige end
        return a.id < b.id
    end)
    local global = CFG.global_max[wname]
    local states, state_of = {}, {}
    -- last season's trading per club, scaled to its sustainable spend (-1 .. 1), and each tier's average
    local function trade_score(c, fin)
        local lm = CFG.budget_league[c.league] or CFG.budget_league.default
        local sr, wr = CFG.window_budget.summer[c.tier], CFG.window_budget.winter[c.tier]
        local sustainable = ((sr[1] + sr[2]) / 2 + (wr[1] + wr[2]) / 2) / 2 * lm
        local profit = -((fin.nets[1] or 0) + (fin.nets[2] or 0))
        return clamp(profit / (2 * sustainable * (fin.wealth or 1)), -1, 1)
    end
    local trade_norm, tn = {}, {}
    for _, c in ipairs(clubs) do
        local fin = world.finance and world.finance[c.id]
        if fin and fin.season_end and c.tier ~= "standard" then
            trade_norm[c.tier] = (trade_norm[c.tier] or 0) + trade_score(c, fin)
            tn[c.tier] = (tn[c.tier] or 0) + 1
        end
    end
    for t, v in pairs(trade_norm) do trade_norm[t] = v / tn[t] end
    for _, buyer in ipairs(clubs) do
        if buyer.id ~= human_id and buyer.tier ~= "standard" and not CFG.excluded[buyer.id] then
            -- this window's appetite: a normal draw around the tier's average, rounded and capped
            local sg = CFG.signings[wname][buyer.tier]
            local u1 = math.max(unit(seed, 0x4C49, buyer.id), 1e-9)
            local z = math.sqrt(-2 * math.log(u1)) * math.cos(2 * math.pi * unit(seed, 0x4C4A, buyer.id))
            local mx = math.max(0, math.min(sg[3], floor(sg[1] + sg[2] * z + 0.5)))
            local range = CFG.window_budget[wname][buyer.tier]
            local lm = CFG.budget_league[buyer.league] or CFG.budget_league.default
            -- money: the board's allocation scaled by league and wealth, less any FFP excess, plus
            -- the carried share of last window's unspent money
            local fin = world.finance and world.finance[buyer.id]
            local wealth = fin and fin.wealth or 1.0
            local sr, wr = CFG.window_budget.summer[buyer.tier], CFG.window_budget.winter[buyer.tier]
            local sustainable = ((sr[1] + sr[2]) / 2 + (wr[1] + wr[2]) / 2) / 2 * lm
            if fin and fin.season_end then
                -- trading against the tier's norm: an elite club spending like elite clubs do is
                -- not getting poorer, one that sells more than its peers is getting richer
                local term = (trade_score(buyer, fin) - (trade_norm[buyer.tier] or 0)) * CFG.wealth_trade_step
                if world.league_term then term = term + (world.league_term[buyer.id] or 0) * CFG.wealth_league_step end
                wealth = clamp(wealth * (1 + term), CFG.wealth_min, CFG.wealth_max)
            end
            -- bell-shaped draw: the average of a few uniform draws
            local u, n = 0, math.max(1, floor(CFG.budget_shape))
            for k = 1, n do u = u + unit(seed, 0x4255 + k - 1, buyer.id) end
            local alloc = (range[1] + (u / n) * (range[2] - range[1])) * lm * wealth
            local penalty = 0
            if fin then
                local net = 0
                for _, v in ipairs(fin.nets) do net = net + v end
                penalty = CFG.ffp_cut_share * math.max(0, net - CFG.ffp_limit * CFG.ffp_windows * sustainable * wealth)
                alloc = math.max(0, alloc - penalty)
            end
            buyer.budget = floor((alloc + (fin and fin.carry or 0)) * 10 + 0.5) / 10
            -- a thin squad signs for depth even if it had planned to sit the window out
            if #buyer.squad < CFG.depth_target and mx == 0 then mx = 1 end
            if #buyer.squad >= CFG.max_squad then mx = 0 end
            -- every priority club gets a state so it can still reinvest sale money; clubs that drew
            -- no appetite only build a shortlist if a sale opens a replacement slot
            buyer.reach_budget = buyer.budget * CFG.shortlist_budget_reach
            local st = {
                buyer = buyer, tier = buyer.tier, minimum = 0, limit = mx, start_budget = buyer.budget,
                wealth = wealth, penalty = penalty, carry = fin and fin.carry or 0, nets = fin and fin.nets or {},
                budget = buyer.budget, off_need = unit(seed, 0x4F4E, buyer.id) < CFG.off_need_chance,
                spree = mx >= CFG.spree_at,
                prospects = 0, arrivals = 0, nxt = 1, sales = 0, income = 0, list = nil,
            }
            states[#states + 1] = st
            state_of[buyer.id] = st
        end
    end

    local rows = {}
    -- moved by this mod recently: a smaller chance each window, growing with the windows since
    local now_idx = world.window_key and window_index(world.window_key)
    local function cooled_down(p)
        local r = world.recent and world.recent[p.id]
        if not r then return true end
        -- a retired player the game brought back as a youngster under the same id is a new player
        if r.age and p.age < r.age then return true end
        local chance
        local k = r.key and now_idx and window_index(r.key)
        if k then
            local gap = now_idx - k
            if gap <= 0 then return false end
            chance = CFG.recent_chances[gap]
            if not chance then return true end
        else
            if r.days > CFG.recent_move_days then return true end
            chance = CFG.recent_move_chance
        end
        return unit(seed, 0x5245, p.id) < chance
    end
    local function can_release(p, outgrown)
        local seller = p.club and world.clubs[p.club]
        if not seller then return true end
        local max_out = CFG.max_departures[seller.tier]
        if wname == "winter" then
            max_out = math.min(max_out, CFG.winter_max_departures)
            if (p.rank or 99) <= CFG.winter_keep_top and not outgrown then return false end
        end
        if (departures[seller.id] or 0) >= max_out then return false end
        if remaining[seller.id] - 1 < CFG.min_remaining_squad then return false end
        return (remaining_g[seller.id][p.group] or 0) - 1 >= CFG.min_remaining_group[p.group]
    end
    local function eligible(st, e)
        local buyer, p = st.buyer, e.p
        if e.taken or used[p.id] then return false end
        if not cooled_down(p) then return false end
        if p.club and world.rival and world.rival[buyer.id .. "|" .. p.club]
            and unit(seed, 0x5256, p.id) >= CFG.rival_chance then return false end
        -- squad room: the game will not take a 41st player (planned departures are not counted,
        -- they may happen later than the arrivals)
        if #buyer.squad + st.arrivals >= CFG.max_squad then return false end
        -- only sign where it helps: a thin or weak position, a clear upgrade on the starters, a squad
        -- short of bodies, or the club's one off-need signing this window (if it rolled one)
        local need_bar = st.spree and CFG.need_threshold / 2 or CFG.need_threshold
        if e.need < need_bar and e.upgrade < CFG.upgrade_margin then
            local size = #buyer.squad - (departures[buyer.id] or 0) + st.arrivals
            if size >= CFG.depth_target and not (st.off_need and not st.off_used) then return false end
        end
        if p.club == human_id or CFG.excluded[p.club] then return false end
        -- free agents in the normal signings only for clubs short of money (the fill pass is separate)
        if p.club == nil and (not CFG.free_agents.enabled or p.age > CFG.free_agents.max_age
            or buyer.budget >= CFG.free_agents.low_budget or (st.free or 0) >= 1) then return false end
        if p.club and world.on_loan and world.on_loan[p.id] then return false end
        if e.fee > st.budget then return false end
        if (group_arr[buyer.id .. p.group] or 0) >= CFG.max_per_group + (st.spree and 1 or 0) then return false end
        if not can_release(p) then return false end
        if st.tier == "elite" and p.age <= 23 and st.prospects >= CFG.elite_max_prospects then return false end
        if protected[p.id] then
            local seller = world.clubs[p.club]
            if marquee_used >= CFG.marquee_per_window or st.tier ~= "elite" then return false end
            if seller and buyer.prestige < seller.prestige then return false end
            if unit(seed, 0x4D41, marquee_used) >= CFG.marquee_chance then return false end
        end
        return true
    end
    local arrived = {}     -- arrivals per club, all kinds (for squad room)
    local function add_row(kind, p, buyer, seller, fee)
        rows[#rows + 1] = { kind = kind, pid = p.id, buyer = buyer and buyer.id or 0, seller = seller and seller.id or 0,
                            name = p.name, age = p.age, ovr = p.ovr, pos = p.pos, fee = fee,
                            buyer_name = buyer and buyer.name or "Free agent",
                            seller_name = seller and seller.name or "Free agent" }
        -- his new salary at the buying club (permanent moves only)
        if CFG.wages and buyer and (kind == "transfer" or kind == "free") and p.salary then
            local m = 10 ^ (CFG.wage_model.const + CFG.wage_model.slope * math.log10(math.max(p.mv or 0, 0.05)))
            m = m * (CFG.wage_tier[buyer.tier] or 1)
            rows[#rows].salary = floor(math.max(p.salary * CFG.wage_raise, m * 10000) + 0.5)
        end
        used[p.id] = true
        if buyer then arrived[buyer.id] = (arrived[buyer.id] or 0) + 1 end
        if seller then
            departures[seller.id] = (departures[seller.id] or 0) + 1
            remaining[seller.id] = remaining[seller.id] - 1
            remaining_g[seller.id][p.group] = remaining_g[seller.id][p.group] - 1
        end
        return rows[#rows]
    end
    local function commit(st, p, fee)
        local seller = p.club and world.clubs[p.club]
        add_row(seller and "transfer" or "free", p, st.buyer, seller, fee).budget = st.start_budget
        if not seller then st.free = (st.free or 0) + 1 end
        group_arr[st.buyer.id .. p.group] = (group_arr[st.buyer.id .. p.group] or 0) + 1
        st.budget = st.budget - fee
        st.arrivals = st.arrivals + 1
        -- the selling club banks its share and may replace the player
        local sst = p.club and state_of[p.club]
        if sst then
            sst.budget = sst.budget + CFG.sale_share * fee
            sst.income = sst.income + CFG.sale_share * fee
            sst.sales = sst.sales + 1
            sst.exhausted = false
            if sst.sales <= CFG.replacement_slots and #world.clubs[p.club].squad < CFG.max_squad then
                sst.limit = sst.limit + 1
            end
        end
        if st.tier == "elite" and p.age <= 23 then st.prospects = st.prospects + 1 end
    end
    local picks = 0
    local function approve_next(st)
        if not st.list then
            st.list = shortlist(world, st.buyer, seed, CFG.shortlist_size, yield)
            if yield then yield() end
        end
        -- gather the next few eligible targets and pick one of them at random
        local cand, k = {}, st.nxt
        while k <= #st.list and #cand < CFG.pick_from_top do
            local e = st.list[k]
            if eligible(st, e) then cand[#cand + 1] = e
            elseif k == st.nxt and (e.taken or used[e.p.id]) then st.nxt = k + 1 end
            k = k + 1
        end
        -- nothing affordable or useful now; a later sale may change that
        if #cand == 0 then return false end
        picks = picks + 1
        local e = cand[1 + floor(unit(seed, st.buyer.id, 0x5000 + picks) * #cand)]
        e.taken = true
        local p = e.p
        if e.need < (st.spree and CFG.need_threshold / 2 or CFG.need_threshold) and e.upgrade < CFG.upgrade_margin
            and #st.buyer.squad - (departures[st.buyer.id] or 0) + st.arrivals >= CFG.depth_target then
            st.off_used = true
        end
        if protected[p.id] then marquee_used = marquee_used + 1 end
        commit(st, p, e.fee)
        return true
    end
    -- loan returns: every active loan comes back at the start of the summer window
    if world.loans then
        local now = window_index(world.window_key)
        for _, ln in ipairs(world.loans) do
            local p = world.by_id and world.by_id[ln.pid]
            local parent, at = world.clubs[ln.parent], world.clubs[ln.club]
            -- due: its own return window, or (old lines without one) the next summer
            local due = ln.back and window_index(ln.back) or (wname == "summer" and now and now > (window_index(ln.key) or now) and now)
            if p and parent and at and p.club == ln.club and due and now and now >= due and not used[p.id] then
                add_row("return", p, parent, at, 0)
            end
        end
    end
    -- players who have outgrown their club: a coin flip each window decides whether a bigger club
    -- comes in for them (protection does not hold them back, the cooldown and rivalries still do)
    local og = CFG.outgrown
    local outgrown = {}
    for _, p in ipairs(world.players) do
        local c = p.club and world.clubs[p.club]
        if c and c.id ~= human_id and not CFG.excluded[c.id] and p.age <= og.max_age and p.ovr >= og.min_ovr
            and p.ovr >= c.xi + og.gap and unit(seed, 0x4F47, p.id) < og.chance
            and unit(world.career_salt or 0, 0x434F, p.id) >= og.content_share then
            outgrown[#outgrown + 1] = p
        end
    end
    table.sort(outgrown, function(a, b) if a.ovr ~= b.ovr then return a.ovr > b.ovr end return a.id < b.id end)
    local n_outgrown = 0
    for _, p in ipairs(outgrown) do
        local seller = world.clubs[p.club]
        if #rows < global and not used[p.id] and cooled_down(p) and can_release(p, true) then
            local cands = {}
            for _, st in ipairs(states) do
                local b = st.buyer
                if order[b.tier] < order[seller.tier] and b.prestige > seller.prestige and b.xi >= p.ovr - 4
                    and would_start(b, p)
                    and #b.squad + st.arrivals < CFG.max_squad
                    and (group_arr[b.id .. p.group] or 0) < CFG.max_per_group + 1
                    and not (world.rival[b.id .. "|" .. seller.id] and unit(seed, 0x5256, p.id) >= CFG.rival_chance) then
                    local fee = estimate_fee(p, b, seed)
                    if fee <= st.budget then
                        local needs = needs_of(b)
                        cands[#cands + 1] = { st = st, fee = fee, w = (needs[p.group] or 0) + unit(seed, b.id, p.id) }
                    end
                end
            end
            if #cands > 0 then
                table.sort(cands, function(a, b) if a.w ~= b.w then return a.w > b.w end return a.st.buyer.id < b.st.buyer.id end)
                local c = cands[1 + floor(unit(seed, 0x4F48, p.id) * math.min(3, #cands))]
                commit(c.st, p, c.fee)
                rows[#rows].outgrown = true
                n_outgrown = n_outgrown + 1
            end
        end
    end
    if n_outgrown > 0 then log(string.format("ai_transfers: %d players moved up after outgrowing their club", n_outgrown)) end

    local max_min = 0
    for _, st in ipairs(states) do if st.minimum > max_min then max_min = st.minimum end end
    for round = 0, max_min - 1 do
        for _, st in ipairs(states) do
            if #rows >= global then break end
            if st.minimum > round then approve_next(st) end
        end
    end
    for _, st in ipairs(states) do
        if st.arrivals < st.minimum then log(string.format("ai_transfers: quota short for %s (%d/%d)", st.buyer.name, st.arrivals, st.minimum)) end
    end
    -- round robin, one signing per club per pass, so money from sales can be spent by the seller
    local progress = true
    while progress and #rows < global do
        progress = false
        for _, st in ipairs(states) do
            if #rows >= global then break end
            if st.arrivals < st.limit and not st.exhausted then
                if approve_next(st) then progress = true else st.exhausted = true end
            end
        end
    end
    fill_and_loan(world, human_id, wname, seed, rows, add_row, can_release, cooled_down, used, remaining, arrived)
    return rows, marquee_used, states
end

local function player_league(world, p)
    if not p.club then return "free" end
    return CFG.leagues[p.club] or "other"
end

-- value in millions read off value_table at a rating and age (log scale between cells, and
-- value_above_table / value_below_table per point beyond its first and last row)
local function table_value(r, a)
    local TABLE_ROWS = { "r70", "r73", "r75", "r77", "r79", "r81", "r83", "r85" }
    local RR, AA, T = CFG.value_table_ratings, CFG.value_table_ages, CFG.value_table
    local ex = 0
    if r > RR[#RR] then ex = (r - RR[#RR]) * math.log10(CFG.value_above_table) r = RR[#RR]
    elseif r < RR[1] then ex = (RR[1] - r) * math.log10(CFG.value_below_table) r = RR[1] end
    a = clamp(a, AA[1], AA[#AA])
    local i, j = 1, 1
    while i < #RR - 1 and r > RR[i + 1] do i = i + 1 end
    while j < #AA - 1 and a > AA[j + 1] do j = j + 1 end
    local fr, fa = (r - RR[i]) / (RR[i + 1] - RR[i]), (a - AA[j]) / (AA[j + 1] - AA[j])
    local function g(x, y) return math.log10(T[TABLE_ROWS[x]][y]) end
    local v = (1 - fr) * (1 - fa) * g(i, j) + fr * (1 - fa) * g(i + 1, j) + (1 - fr) * fa * g(i, j + 1) + fr * fa * g(i + 1, j + 1)
    return 10 ^ (v + ex)
end

-- the least a player 24 or under is worth, in millions (0 = no floor)
local function value_floor(ovr, age)
    if age > 24 then return 0 end
    local best, row = -1, nil
    for k, v in pairs(CFG.value_floor) do
        local r = tonumber(k:match("^r(%d+)$"))
        if r and r <= ovr and r > best then best, row = r, v end
    end
    if not row then return 0 end
    return row[age <= 19 and 1 or (age <= 21 and 2 or 3)] or 0
end

-- this season's factor on a player's floor (soft floor): u = his draw for the season in [0, 1)
local function floor_factor(u)
    local lc = CFG.value_floor_low_chance
    if u < lc then return 1 - CFG.value_floor_low_max * (1 - u / lc) end
    return 1 + CFG.value_floor_spread * (u - lc) / math.max(1e-9, 1 - lc)
end

-- his value from rating, age, position and league alone (in millions)
local function plain_value(ovr, age, pos, lg)
    return table_value(ovr, age + 0.5) * (CFG.value_position[pos] or 1) * (1 + (CFG.value_league[lg] or 0))
end

-- the value a player is moving towards, in millions: young players are priced at a rating that
-- counts part of the gap to their potential; x a fixed personal factor, x the premium he started
-- the career with; above value_soft_from it grows more slowly; never under his floor
local function value_target(pid, ovr, age, pos, lg, pot, prem, ff)
    local w = CFG.value_potential_weight
    local k = age <= 18 and w[1] or (age <= 20 and w[2] or (age <= 22 and w[3] or 0))
    local eff = ovr + k * math.max(0, (pot or ovr) - ovr)
    local lo, hi = CFG.value_personal[1], CFG.value_personal[2]
    local v = table_value(eff, age + 0.5) * (CFG.value_position[pos] or 1) * (1 + (CFG.value_league[lg] or 0))
        * math.exp(math.log(lo) + unit(0x56414C, pid, 1) * (math.log(hi) - math.log(lo))) * (prem or 1)
    local sf = CFG.value_soft_from
    if v > sf then v = sf * (v / sf) ^ CFG.value_soft_power end
    return math.max(v, value_floor(ovr, age) * (ff or 1))
end

-- Season-end revaluation. base[pid] = { ovr, age, lg, units, game, pot, src, prem } from last
-- season (units = the value we last wrote or saw; game = 1 when the game prices the player itself;
-- src = 1 when his potential is the regen module's; prem = his starting premium). With no base,
-- only records one. pot_of(p, e) = his potential and src; fee_units[pid] = values this module set
-- after fees. Returns changes { p, units }, the new base, how many players the game prices, and
-- a report row per player.
local function revalue_world(world, base, pot_of, fee_units, season)
    local changes, nb, managed, rows = {}, {}, 0, {}
    local function by_fee(pid, units)
        for _, u in ipairs(fee_units and fee_units[pid] or {}) do if math.abs(u - units) <= 1 then return true end end
        return false
    end
    for _, p in ipairs(world.players) do
        local units = floor(p.mv * 10000 + 0.5)
        local lg = player_league(world, p)
        local e = base and base[p.id]
        local fresh = false
        -- a retired player the game brought back as a youngster under the same id is a new player
        if e and p.age < e.age then e, fresh = nil, true end
        local pot, src = pot_of(p, e)
        local ne = { ovr = p.ovr, age = p.age, lg = lg, units = units, game = e and e.game or 0,
                     aref = e and e.aref or p.age, pot = pot, src = src, prem = e and e.prem or 1 }
        -- a regen recorded before the regen module named him: his value was the module's to set
        local new_regen = e and src == 1 and (e.src or 0) ~= 1
        if not e then
            -- first record: the premium of his value over the plain model, kept for the career
            -- (not for youngsters who replaced a retired player under the same id)
            local pv = plain_value(p.ovr, p.age, p.pos, lg)
            ne.prem = (fresh or src == 1 or units <= 0) and 1 or clamp(units / 10000.0 / pv, 1, CFG.value_star_max)
        elseif new_regen then
            ne.prem, ne.game = 1, 0
        end
        local row = { before = units, after = units, lg = lg }
        if e then
            local ours = by_fee(p.id, units)
            if CFG.revalue == "auto" and not new_regen then
                if ne.game == 0 and math.abs(units - e.units) > math.max(1, e.units * 0.01) and not ours then
                    ne.game = 1      -- changed without us: the game prices this player
                elseif ne.game == 1 and ours then
                    ne.game, row.unfrozen = 0, true   -- the change was our value after a fee
                end
            end
            if ne.game == 1 and CFG.revalue == "auto" then
                managed = managed + 1
                row.frozen = true
            else
                local ff = floor_factor(unit(0x464C5200 + (season or 0), p.id, 2))
                local tgt = value_target(p.id, p.ovr, p.age, p.pos, lg, pot, ne.prem, ff)
                local cur = math.max(units / 10000.0, CFG.value_min)
                local ratio = clamp(10 ^ (CFG.revalue_pull * (math.log10(tgt) - math.log10(cur))),
                    CFG.revalue_min_ratio, CFG.revalue_max_ratio)
                local v = cur * ratio
                local fl = value_floor(p.ovr, p.age) * ff
                if v < fl then v, row.floored = fl, true end
                local new_units = floor(clamp(v, CFG.value_min, CFG.value_max) * 10000 + 0.5)
                if new_units ~= units then changes[#changes + 1] = { p = p, units = new_units } end
                ne.units, row.after, row.target = new_units, new_units, tgt
            end
        end
        nb[p.id] = ne
        rows[p.id] = row
    end
    return changes, nb, managed, rows
end

-- Turns the saved ledger and the moves actually made into this window's money per club.
-- ledger[club] = { wealth, start, key, carry, nets = { newest first } }; moves = { buyer, seller, fee, key }
local function prepare_finance(ledger, moves, wname, key)
    local spend, sales = {}, {}
    for _, mv in ipairs(moves) do
        spend[mv.key] = spend[mv.key] or {}
        sales[mv.key] = sales[mv.key] or {}
        spend[mv.key][mv.buyer] = (spend[mv.key][mv.buyer] or 0) + mv.fee
        sales[mv.key][mv.seller] = (sales[mv.key][mv.seller] or 0) + mv.fee
    end
    local fin = {}
    for club, e in pairs(ledger) do
        local f = { wealth = e.wealth, carry = e.carry or 0, nets = {} }
        for i, v in ipairs(e.nets) do f.nets[i] = v end
        if e.key ~= key then
            -- close last window: what was left, and its net spend
            local sp = spend[e.key] and spend[e.key][club] or 0
            local sl = sales[e.key] and sales[e.key][club] or 0
            f.carry = CFG.carry_share * math.max(0, e.start + CFG.sale_share * sl - sp)
            table.insert(f.nets, 1, sp - sl)
            while #f.nets > CFG.ffp_windows do table.remove(f.nets) end
            f.season_end = (wname == "summer")
        end
        fin[club] = f
    end
    return fin
end

local function resolve_window(y, mo, d)
    for _, wn in ipairs({ "winter", "summer" }) do
        local wd = CFG.window_dates[wn]
        local w = { name = wn, start = { wd[1], wd[2] }, finish = { wd[3], wd[4] } }
        local after = mo > w.start[1] or (mo == w.start[1] and d >= w.start[2])
        local before = mo < w.finish[1] or (mo == w.finish[1] and d <= w.finish[2])
        if after and before then return w.name, w.name .. "-" .. y, day_number(y, w.finish[1], w.finish[2]) end
    end
end

-- exposed for the offline check against the Python planner
m._test = { build_world = build_world, plan_window = plan_window, window_seed = window_seed,
            resolve_window = resolve_window, overall = overall, unit = unit, prepare_finance = prepare_finance,
            load_settings = load_settings, cfg = CFG, revalue_world = revalue_world, window_index = window_index,
            attach_loans = attach_loans, league_terms = league_terms, retarget = retarget, rating_delta = rating_delta,
            career_curve = career_curve, table_value = table_value, floor_factor = floor_factor, value_target = value_target, value_floor = value_floor,
            overall_of = overall, tier_review = tier_review, window_after = window_after, assemble_world = function(...) return assemble_world(...) end,
            est_potential = function(...) return est_potential(...) end,
            rating_potential = X.rating_potential, collect_stats = X.collect_stats, rate_players = X.rate_players, pack_abilities = X.pack_abilities,
            read_abilities = X.read_abilities }

-- ---------------------------------------------------------------------------------------------
-- live game side

if not memory then return m end

local RVA_MANAGER_GLOBAL, OFF_MANAGER_CONTEXT = 0x3705E10, 0x48
local RVA_HOOK, RVA_RELEASE, RVA_FINALIZE = 0xE93CA0, 0xF142B0, 0xF13E90
local OFF_DATE, OFF_HUMAN = 0x1642A24, 0x1642A2C
local PLAYER_CLUB = 0x12C
local OFF_PLAYER_COUNT, OFF_TEAM_COUNT, OFF_TEAMS = 0xD0BCE8, 0xD0BCEC, 0xADF4BC

local STOLEN = "\x40\x53\x56\x48\x83\xEC\x38\x48\x8B\x01\x48\x8B\xF1\x0F\x29\x74\x24\x20"
-- stub: claim state 1 -> 2, call release(0, record), call finalize(0, record), state 3, then the
-- original 18 bytes and a jump back. Built and disassembled offline (capstone).
local CAVE_HEX = "5048b80000000000000000803801740658e9c2000000515241504151415241539c4881ec88000000f30f7f442420f30f7f4c2430f30f7f542440f30f7f5c2450f30f7f642460f30f7f6c247048b90000000000000000b001b202f00fb0110f853d00000031c948ba000000000000000048b80000000000000000ffd031c948ba000000000000000048b80000000000000000ffd048b80000000000000000c60003f30f6f442420f30f6f4c2430f30f6f542440f30f6f5c2450f30f6f642460f30f6f6c24704881c4880000009d415b415a415941585a59584053564883ec38488b01488bf10f29742420ff25000000000000000000000000"
local SLOT_STATE1, SLOT_STATE2, SLOT_RECORD1, SLOT_RELEASE, SLOT_RECORD2, SLOT_FINAL, SLOT_STATE3, SLOT_RET = 3, 78, 104, 114, 128, 138, 150, 240
local CAVE_SIZE, OFF_STATE, OFF_FAKE_REF, OFF_RECORD = 512, 0x100, 0x110, 0x140
-- a lone "ret" in the cave: pointing a call slot at it skips that step (free agent: no release;
-- release: no finalize)
local OFF_RET = 0x1F8
local NO_CLUB = 0xFFFFFFFF

if ffi then ffi.cdef[[
int IsBadReadPtr(const void *p, size_t n);
typedef struct { void *BaseAddress; void *AllocationBase; uint32_t AllocationProtect; uint16_t PartitionId;
                 size_t RegionSize; uint32_t State; uint32_t Protect; uint32_t Type; } FL27AI_MBI;
size_t FL27AI_VirtualQuery(const void *p, FL27AI_MBI *info, size_t n) __asm__("VirtualQuery");
int FL27AI_VirtualProtect(void *p, size_t n, uint32_t prot, uint32_t *old) __asm__("VirtualProtect");
void *FL27AI_VirtualAlloc(void *p, size_t n, uint32_t type, uint32_t prot) __asm__("VirtualAlloc");
void *FL27AI_GetCurrentProcess(void) __asm__("GetCurrentProcess");
int FL27AI_ReadProcessMemory(void *h, const void *p, void *buf, size_t n, size_t *got) __asm__("ReadProcessMemory");
]] end
-- (own names for the two Windows calls: other Sider modules declare them too, with other types,
-- and the declarations are shared between modules)

-- Writing game data. Sider's memory.write marks the pages it writes as executable and leaves them
-- that way. Inside the game's heap that splits a memory block into parts with different
-- protection, and the game's allocator crashes when it later frees such a block (FL_2027.exe
-- +0x3FE2CD). Data is therefore written with a plain copy; memory.write stays for code only.
function X.poke(addr, bytes)
    ffi.copy(ffi.cast("uint8_t *", addr), bytes, #bytes)
end

-- A player's market value (record +0x174, units of 100 EUR) with the game's "valued at" marker:
-- +0x178 his age and +0x179 his overall when the value was set. The game shows the value times a
-- bonus for what he gained since the marker, so a value written without it shows as another figure.
-- players this module changed today (the test log tells its own changes from others')
function X.touch(pid, what)
    if not CFG.test_log or not pid then return end
    X.touched = X.touched or {}
    X.touched[pid] = (X.touched[pid] and X.touched[pid] .. "," or "") .. what
end

function X.set_value(a, units, age, ovr)
    if CFG.test_log then X.touch(tonumber(ffi.cast("uint32_t *", a + 0x30)[0]), "value") end
    X.poke(a + 0x174, memory.pack("u32", units))
    if age and ovr and age > 0 and age < 64 and ovr > 0 and ovr < 128 then
        X.poke(a + 0x178, string.char(age, ovr))
    end
end

-- research aid: looks for a 4-byte number in all writable memory of the game; returns up to 40
-- addresses. Runs in pieces (yield) because the game holds several GB.
-- a hex number of any size (tonumber(s, 16) stops at 32 bits in Sider's Lua on Windows)
function X.hex(s)
    if not s or s == "" or s:find("%X") then return nil end
    local v = 0
    for i = 1, #s do v = v * 16 + tonumber(s:sub(i, i), 16) end
    return v
end

-- reads memory through Windows instead of touching it directly: memory that the game frees or
-- protects in the middle of a read then gives "nothing" instead of crashing the game (a search
-- right after loading a save did crash it, inside Sider's memory.read)
function X.read_safe(addr, n)
    if not X.rbuf or X.rbuf_n < n then X.rbuf, X.rbuf_n, X.rgot = ffi.new("uint8_t[?]", n), n, ffi.new("size_t[1]") end
    if ffi.C.FL27AI_ReadProcessMemory(ffi.C.FL27AI_GetCurrentProcess(), ffi.cast("const void *", addr), X.rbuf, n, X.rgot) == 0 then return nil end
    return ffi.string(X.rbuf, tonumber(X.rgot[0]))
end

-- looks for a byte pattern in all writable memory of the game; keep(address) can refuse a hit
function X.find_pat(pat, yield, start, keep, stop)
    local info = ffi.new("FL27AI_MBI")
    local addr, hits, scanned, steps = start or 0x10000, {}, 0, 0
    while addr < (stop or 0x7FFFFFFF0000) and steps < 400000 and #hits < 40 do
        steps = steps + 1
        if ffi.C.FL27AI_VirtualQuery(ffi.cast("const void *", addr), info, ffi.sizeof(info)) == 0 then break end
        local size = tonumber(info.RegionSize)
        if size <= 0 then break end
        if info.State == 0x1000 and (info.Protect == 4 or info.Protect == 0x40) and info.Type ~= 0x1000000 then
            local off = 0
            while off < size and #hits < 40 do
                local n = math.min(0x400000, size - off)
                local chunk = X.read_safe(addr + off, n)
                if chunk then
                    local from = 1
                    while true do
                        local i = chunk:find(pat, from, true)
                        if not i then break end
                        local h = addr + off + i - 1
                        if not keep or keep(h) then hits[#hits + 1] = h end
                        if #hits >= 40 then break end
                        from = i + 1
                    end
                    scanned = scanned + n
                end
                if n < 0x400000 then break end
                off = off + n - (#pat - 1)
                if yield and scanned % 0x4000000 < 0x400000 then yield() end
            end
        end
        addr = addr + size
    end
    return hits, scanned
end

function X.find_u32(value, yield, start)
    return X.find_pat(memory.pack("u32", value), yield, start)
end

-- walks the process memory for read-write blocks that hold executable pages (the mark left by
-- memory.write on data). fix = true puts those pages back to read-write.
-- Areas within 2 GB of the game's code are left alone when fixing: that is where hooks keep their
-- own code, and taking the executable mark off such an area would crash the game when it runs.
function X.heap_marks(fix, cx)
    local exe = tonumber(ffi.cast("uintptr_t", memory.get_process_info().base)) or 0x140000000
    local near_lo, near_hi = exe - 0x80000000, exe + 0x100000000
    local skipped = 0
    local info = ffi.new("FL27AI_MBI")
    local old = ffi.new("uint32_t[1]")
    local addr, found, bytes, fixed, examples, in_ml = 0x10000, 0, 0, 0, {}, 0
    local steps = 0
    while addr < 0x7FFFFFFF0000 and steps < 400000 do
        steps = steps + 1
        if ffi.C.FL27AI_VirtualQuery(ffi.cast("const void *", addr), info, ffi.sizeof(info)) == 0 then break end
        local size = tonumber(info.RegionSize)
        if size <= 0 then break end
        -- committed (0x1000), private (0x20000), block made read-write (4), these pages executable read-write (0x40)
        if info.State == 0x1000 and info.Type == 0x20000 and info.AllocationProtect == 4 and info.Protect == 0x40 then
            found = found + 1
            bytes = bytes + size
            if cx and addr >= cx and addr < cx + 0x3C00000 then in_ml = in_ml + 1 end
            if #examples < 10 then
                examples[#examples + 1] = string.format("%X+%X (block %X)", addr, size,
                    tonumber(ffi.cast("uintptr_t", info.AllocationBase)))
            end
            if fix then
                if addr >= near_lo and addr < near_hi then skipped = skipped + 1
                elseif ffi.C.FL27AI_VirtualProtect(ffi.cast("void *", addr), size, 4, old) ~= 0 then fixed = fixed + 1 end
            end
        end
        addr = addr + size
    end
    return found, bytes, fixed, examples, in_ml, skipped
end

local base, cave, sider_dir = nil, nil, nil
local paused = false

local function num(p) return tonumber(memory.unpack("u64", memory.pack("u64", p))) end
local function rd(addr, n)
    if addr < 0x10000 or ffi.C.IsBadReadPtr(ffi.cast("void *", addr), n) ~= 0 then return nil end
    return memory.read(addr, n)
end
local function u64(a) local s = rd(a, 8) return s and tonumber(memory.unpack("u64", s)) end
local function u32(a) local s = rd(a, 4) return s and memory.unpack("u32", s) end
local function fromhex(h) return (h:gsub("%x%x", function(c) return string.char(tonumber(c, 16)) end)) end

local function journal(fmt, ...)
    local s = string.format(fmt, ...)
    log(s)
    local f = io.open(sider_dir .. "modules\\fl27_ai_transfers.log", "a")
    if f then f:write(os.date("%Y-%m-%d %H:%M:%S "), s, "\n") f:close() end
end

-- the Carabao Cup bundle moves the team table and the counts; pick the layout with sane counts
-- Layouts of the Master League data this module knows. Mod Studio worlds (GigaPack) load
-- fl26caps, which enlarges the block and moves every table in it; its offsets are logged in
-- sider.log as "fl26caps: [..] old -> new" (set teams8000.coaches10000.regulations2000.m131000,
-- block 0x1877068 -> 0xB877F68). Another Mod Studio version or caps set can move them again.
--   pc/tc: player and team counts, teams: team records, date/human: calendar date and your club,
--   rec_from/rec_to: the 596-byte match records (nil = not known), size: block size for dumps,
--   rec_base: record 0 of the match records, cstats: your club's season stats table, comps: the
--   competition table (all three for ctx.fl27.transfers)
X.LAYOUTS = {
    { name = "Mod Studio caps (GigaPack world)", pc = 0xB6C3CCC, tc = 0xB6C3CD0, teams = 0x4942170,
      date = 0x49145EC, human = 0x49145F4, rec_from = 0x5D4CF30, rec_to = 0x5D4CF30 + 131000 * 596, size = 0xB878000,
      rec_base = 0x5D4CF20, cstats = 0x41418D8, comps = 0x5BCBFDC, ckey = 0x426253A,
      human_mgr = 0x428216C, human_alt = { 0x4265230, 0x4254254, 0x4914634 },
      coaches = 0x5613570, human_name = 0x4281C68, tactics = 0x56135AC, budget = 0x41B9374 },
    { name = "Carabao Cup", pc = 0x3B2087C, tc = 0x3B20880, teams = 0x1877070,
      date = 0x1642A24, human = 0x1642A2C, rec_from = 0x1C00000, rec_to = 0x2400000, size = 0x3C00000,
      tactics = 0x1B074AC, budget = 0x16ECBF4 },
    { name = "stock FL27", pc = 0xD0BCE8, tc = 0xD0BCEC, teams = 0xADF4BC,
      date = 0x1642A24, human = 0x1642A2C, size = 0x1878000, budget = 0x16ECBF4 },
}

-- a layout counts only if its date is a real date, its counts are plausible (up to 400,000 players
-- and 20,000 teams), the player table fits in front of the team table and its last record carries
-- its own index: a count read from the wrong place must never make this module write into other data
local function detect_layout(cx)
    if X.layout and X.layout_cx == cx then
        local L = X.layout
        if u32(cx + L.pc) == X.layout_np then return true end
    end
    for _, L in ipairs(X.LAYOUTS) do
        local d = rd(cx + L.date, 4)
        local y = d and memory.unpack("u16", d:sub(1, 2))
        local p, t = u32(cx + L.pc), u32(cx + L.tc)
        if y and y >= 2020 and y <= 2070 and d:byte(3) >= 1 and d:byte(3) <= 12 and d:byte(4) >= 1 and d:byte(4) <= 31
            and p and t and p > 1000 and p < 400000 and t > 100 and t < 20000 and p * PLAYER_STRIDE <= L.teams then
            local last = rd(cx + (p - 1) * PLAYER_STRIDE + 0x2C, 2)
            if last and X.slot_ok(memory.unpack("u16", last), p - 1) then
                OFF_PLAYER_COUNT, OFF_TEAM_COUNT, OFF_TEAMS, OFF_DATE, OFF_HUMAN = L.pc, L.tc, L.teams, L.date, L.human
                if X.layout ~= L then log(string.format("ai_transfers: layout: %s, %d players, %d teams", L.name, p, t)) end
                X.layout, X.layout_cx, X.layout_np = L, cx, p
                return true
            end
        end
    end
    return false
end

local function find_context()
    local mgr = u64(base + RVA_MANAGER_GLOBAL)
    if not mgr or mgr < 0x10000 then return nil end
    local cx = u64(mgr + OFF_MANAGER_CONTEXT)
    if not cx or cx < 0x10000 then return nil end
    if not detect_layout(cx) then return nil end
    local d = rd(cx + OFF_DATE, 4)
    if not d then return nil end
    return cx, memory.unpack("u16", d:sub(1, 2)), d:byte(3), d:byte(4)
end

-- v122: job offer runner, chained after the transfer cave on the same game-thread hook (0xE93CA0).
-- v123: rebuilt with an address table (no code patching) and a second job. When the control byte is
-- 1 it saves the volatile registers and runs job (byte 2): 0 = the game's "make job offers for you"
-- entry 0xFD2780(0, flag) (it takes the user's coach agent itself, locks it, runs 0xFA1AF0, the CPU
-- manager carousel); 1 = ONE offer: the same agent lock as 0xFD2780, then 0xF9FF60(agent, &offering
-- club ident, &your club ident, &your coach key (team record +0x28C, 8 bytes), date), the call the
-- game's season-end offers to you make (0xFA2D40, date = the global at 0x37F47F8). Then the state
-- byte is 3 and it goes on. Built offline with keystone, checked with capstone (/tmp/v123/ocave2.py).
-- v125: jobs 2 and 3 answer an offer the way the offer screen does (ModeOfferAccept 0xB96010): the
-- object from 0xEE7160 (mode object +0xB0, locked like the agent), then 2 = accept 0xF3F260(obj,
-- kind, &club ident) (finds that club's offer and stores its key as the accepted one), 3 = take the
-- acceptance back 0xF3F430(obj, kind) (FFFF). kind = byte 1 (0 clubs, 1 national teams).
-- Control at ocave + 0x238: byte 0 state (0 idle, 1 asked, 2 running, 3 done), 1 flag / kind, 2 job,
-- 3 progress of jobs 1-3 (1 inside the game call, 2 returned), +8 club ident, +12 your club ident,
-- +16 coach key (8), +24 date. Notes: fl27-job-offers-re.md.
X.RVA_MAKE_OFFERS, X.OCAVE_TBL, X.OCAVE_CTRL, X.OCAVE_SIZE = 0xFD2780, 0x1D0, 0x238, 0x258
X.OCAVE_HEX = "50488d05300200008038010f8599000000c60002515241504151415241539c4881ec80000000f30f7f442420f30f7f4c2430f30f7f542440f30f7f5c2450f30f7f642460f30f7f6c2470488d0de701000080790200750e0fb6510131c9ff156d010000eb05e847000000488d05c7010000c60003f30f6f442420f30f6f4c2430f30f6f542440f30f6f5c2450f30f6f642460f30f6f6c24704881c4800000009d415b415a415941585a5958ff257f0100005753564883ec504889cf0fb6770283fe030f870001000048c74424300000000048c744243800000000488d4c243083fe017508ff15ee000000eb06ff1526010000488d4c2430ff15e300000084c00f84b8000000488d542430488d4c2440ff15d30000004889c34889c2488d4c2438ff15c2000000488d4c2438ff15bf0000004885c074094889c1ff15b90000004889d9ff15b8000000488d4c2430ff159d0000004889c1c647030183fe01751b488d57084c8d470c4c8d4f108b471889442420ff1598000000eb1b0fb6570183fe02750c4c8d4708ff1593000000eb06ff1593000000c6470302488d4c2438ff154c0000004885c074094889c1ff1556000000488d4c2438ff1543000000488d4c2430ff15380000004883c4505e5b5fc3"
-- table order = the cave's call slots; each entry checked against the first 12 bytes of the stock exe
X.OCAVE_FUNCS = {
    { 0xFD2780, "40574883ec4048c7442428fe" }, { 0xEE1D70, "48894c240853574883ec4848" },
    { 0xEDF7C0, "488b0180781000750a488378" }, { 0xEDF3C0, "4c8b02b8010000004c8901f0" },
    { 0xEDF9C0, "488b014885c07405488b4008" }, { 0xEDF970, "48895c2408574883ec20488b" },
    { 0xEDF4E0, "40574883ec3048c7442420fe" }, { 0xEDF760, "40574883ec20488b4178488b" },
    { 0xF9FF60, "48894c240855565741544155" }, { 0xEE7160, "48894c240853574883ec4848" },
    { 0xF3F260, "488bc441564883ec6048c740" }, { 0xF3F430, "83fa027d14488b81e8000000" },
}
X.RVA_OFFER_DATE = 0x37F47F8
function X.hex(s) return (s:gsub(".", function(ch) return string.format("%02X", ch:byte()) end)) end
function X.ocave_build(back)
    local tbl = ""
    for _, f in ipairs(X.OCAVE_FUNCS) do
        if rd(base + f[1], 12) ~= fromhex(f[2]) then
            log(string.format("ai_transfers: job offer code at %X not as expected, no job offer runner", f[1]))
            return back
        end
        tbl = tbl .. memory.pack("u64", base + f[1])
    end
    local oc = num(memory.allocate_codecave(0x280))
    if not oc then log("ai_transfers: no code cave for the job offer runner") return back end
    memory.write(oc + X.OCAVE_CTRL, string.rep("\0", X.OCAVE_SIZE - X.OCAVE_CTRL))
    memory.write(oc + X.OCAVE_TBL, tbl .. memory.pack("u64", back))
    memory.write(oc, fromhex(X.OCAVE_HEX))
    X.ocave = oc
    return oc
end

local function install()
    base = num(memory.get_process_info().base)
    local hook = base + RVA_HOOK
    if rd(hook, 18) ~= STOLEN then
        log("ai_transfers: hook bytes not as expected (another mod hooked 0xE93CA0?), staying off")
        return false
    end
    cave = num(memory.allocate_codecave(CAVE_SIZE))
    if not cave then log("ai_transfers: no code cave") return false end
    memory.write(cave + OFF_STATE, string.rep("\0", 0x80))
    -- fake contract reference: big count, no weak count, flag set, so the contract part is skipped
    memory.write(cave + OFF_FAKE_REF, memory.pack("u64", 0x100000) .. string.rep("\0", 8) .. "\1")
    local code = fromhex(CAVE_HEX)
    local function patch(slot, value) code = code:sub(1, slot) .. memory.pack("u64", value) .. code:sub(slot + 9) end
    patch(SLOT_STATE1, cave + OFF_STATE) patch(SLOT_STATE2, cave + OFF_STATE)
    patch(SLOT_RECORD1, cave + OFF_RECORD) patch(SLOT_RELEASE, base + RVA_RELEASE)
    patch(SLOT_RECORD2, cave + OFF_RECORD) patch(SLOT_FINAL, base + RVA_FINALIZE)
    patch(SLOT_STATE3, cave + OFF_STATE) patch(SLOT_RET, X.ocave_build(hook + 18))
    memory.write(cave, code)
    memory.write(cave + OFF_RET, "\xC3")
    memory.write(hook, "\xFF\x25\x00\x00\x00\x00" .. memory.pack("u64", cave) .. "\x90\x90\x90\x90")
    return true
end

-- ---------------------------------------------------------------------------------------------
-- Filter on the game's own transfers. The game's daily batch calls Release and Finalize per record;
-- both entries jump to a stub that returns at once for a blocked record: one whose selling or buying
-- club is in the block bitmap (the clubs this mod runs). Never blocked: this mod's own record, free
-- agent signings (source 0xFFFFFFFF), anything involving the human club, clubs not in the bitmap.
-- Built and disassembled offline (keystone/capstone). Layout of the filter cave:
--   +0x000 code (check, release entry at +0x73, finalize entry at +0xA1, third step entry at +0xCE)
--   +0x100 control: u32 enabled, u32 human identity, u32 blocked counter, (pad), u64 bitmap address
--   +0x200 bitmap, one bit per team id (0x4000 bytes = 131072 ids)
local FILTER_HEX = "48b811111111111111114839c2745748b8222222222222222283380074488b4a1083f9ff7440448b40044439c17437448b4a0c4539c1742e4c8b4010c1e90e81f9000002007306410fa308721c4183f9ff741341c1e90e4181f9000002007306450fa308720331c0c3f0ff4008b801000000c3e888ffffff85c0751a574883ec3048b833333333333333338b084889d7ff250300000031c0c34444444444444444e85affffff85c0751955565741564157488d6c24c94881ecb0000000ff250300000031c0c35555555555555555e82dffffff85c0751e574883ec20488b42044889d748ba66666666666666668b12ff250300000031c0c37777777777777777"
local F_OUR, F_CTRL, F_GLOB, F_RELBACK, F_FINBACK, F_REL_ENTRY, F_FIN_ENTRY = 2, 17, 131, 153, 198, 0x73, 0xA1
-- third step of the game's batch (0xF17A60: player status flags after a transfer), entry at +0xCE
local RVA_STEP3, F_GLOB3, F_BACK3, F_STEP3_ENTRY = 0xF17A60, 229, 248, 0xCE
local F_CTRL_OFF, F_BITMAP_OFF, F_BITMAP_BYTES = 0x100, 0x200, 0x4000
local FIN_ENTRY_BYTES = "\x40\x55\x56\x57\x41\x56\x41\x57\x48\x8D\x6C\x24\xC9\x48\x81\xEC\xB0\x00\x00\x00"
local fcave = nil

local function install_filter()
    local rel, fin = base + RVA_RELEASE, base + RVA_FINALIZE
    local rb, fb = rd(rel, 15), rd(fin, 20)
    -- release starts: push rdi; sub rsp,0x30; mov ecx,[rip+disp]; mov rdi,rdx (the disp is read live)
    if not rb or rb:sub(1, 8) ~= "\x40\x57\x48\x83\xEC\x30\x8B\x0D" or rb:sub(13, 15) ~= "\x48\x8B\xFA" or fb ~= FIN_ENTRY_BYTES then
        log("ai_transfers: transfer functions do not start as expected, the game's own transfers are not filtered")
        return false
    end
    local disp = memory.unpack("u32", rb:sub(9, 12))
    if disp >= 0x80000000 then disp = disp - 0x100000000 end
    local glob = rel + 12 + disp
    fcave = num(memory.allocate_codecave(F_BITMAP_OFF + F_BITMAP_BYTES))
    if not fcave then log("ai_transfers: no memory for the transfer filter") return false end
    local code = fromhex(FILTER_HEX)
    local function patch(slot, value) code = code:sub(1, slot) .. memory.pack("u64", value) .. code:sub(slot + 9) end
    patch(F_OUR, cave + OFF_RECORD) patch(F_CTRL, fcave + F_CTRL_OFF) patch(F_GLOB, glob)
    patch(F_RELBACK, rel + 15) patch(F_FINBACK, fin + 20)
    -- third step: push rdi; sub rsp,0x20; mov rax,[rdx+4]; mov rdi,rdx; mov edx,[rip+disp]
    local st3 = base + RVA_STEP3
    local sb = rd(st3, 19)
    local step3 = sb and sb:sub(1, 15) == "\x40\x57\x48\x83\xEC\x20\x48\x8B\x42\x04\x48\x8B\xFA\x8B\x15"
    if step3 then
        local d3 = memory.unpack("u32", sb:sub(16, 19))
        if d3 >= 0x80000000 then d3 = d3 - 0x100000000 end
        patch(F_GLOB3, st3 + 19 + d3) patch(F_BACK3, st3 + 19)
    else
        log("ai_transfers: third transfer step not as expected, left unfiltered")
    end
    memory.write(fcave + F_CTRL_OFF, string.rep("\0", 16) .. memory.pack("u64", fcave + F_BITMAP_OFF))
    memory.write(fcave + F_BITMAP_OFF, string.rep("\0", F_BITMAP_BYTES))
    memory.write(fcave, code)
    memory.write(rel, "\xFF\x25\x00\x00\x00\x00" .. memory.pack("u64", fcave + F_REL_ENTRY) .. "\x90")
    memory.write(fin, "\xFF\x25\x00\x00\x00\x00" .. memory.pack("u64", fcave + F_FIN_ENTRY) .. string.rep("\x90", 6))
    if step3 then
        memory.write(st3, "\xFF\x25\x00\x00\x00\x00" .. memory.pack("u64", fcave + F_STEP3_ENTRY) .. string.rep("\x90", 5))
    end
    return true
end

-- switch the filter off, or on for a career with the list of blocked team ids
local filter_on = false
local function filter_off()
    if fcave and filter_on then memory.write(fcave + F_CTRL_OFF, memory.pack("u32", 0)) filter_on = false end
end
local function filter_set(human_ident, ids)
    if not fcave then return end
    local bits = {}
    for _, id in ipairs(ids) do
        if id >= 0 and id < F_BITMAP_BYTES * 8 then
            local byte = floor(id / 8)
            bits[byte] = bit.bor(bits[byte] or 0, lshift(1, id % 8))
        end
    end
    local parts = {}
    for b = 0, F_BITMAP_BYTES - 1 do parts[#parts + 1] = string.char(bits[b] or 0) end
    memory.write(fcave + F_CTRL_OFF, memory.pack("u32", 0))
    memory.write(fcave + F_BITMAP_OFF, table.concat(parts))
    memory.write(fcave + F_CTRL_OFF + 4, memory.pack("u32", human_ident))
    memory.write(fcave + F_CTRL_OFF, memory.pack("u32", 1))
    filter_on = true
end
local function filter_count()
    return fcave and u32(fcave + F_CTRL_OFF + 8) or 0
end

-- The game's own offers for your players (v115). Every CPU offer for one of your players is made by
-- one of two game functions (0xF2A2B0 transfer offers, 0xF2A020 the other kind); both can return
-- nothing and every caller then makes no offer. While a career runs each starts with
-- "xor eax,eax; ret"; switched off, the original first three bytes go back.
X.OFFER_MAKERS = { 0xF2A2B0, 0xF2A020 }
X.OFFER_ENTRY = "\x44\x89\x4C\x24\x20\x44\x89\x44\x24\x18\x48\x89\x54\x24\x10"
X.offers_blocked = false
function X.offers_block(on)
    if X.offers_ok == nil then
        X.offers_ok = true
        for _, r in ipairs(X.OFFER_MAKERS) do
            if rd(base + r, #X.OFFER_ENTRY) ~= X.OFFER_ENTRY then X.offers_ok = false end
        end
        if not X.offers_ok then log("ai_transfers: offer functions do not start as expected, the game's offers for your players stay on") end
    end
    if not X.offers_ok or on == X.offers_blocked then return end
    for _, r in ipairs(X.OFFER_MAKERS) do memory.write(base + r, on and "\x31\xC0\xC3" or X.OFFER_ENTRY:sub(1, 3)) end
    X.offers_blocked = on
    journal("ai_transfers: the game's own offers for your players are %s", on and "stopped" or "back on")
end

-- live tables: team id -> identity, player id -> slot (ids listed twice are left out)
local function live_index(cx)
    local nt, np = u32(cx + OFF_TEAM_COUNT), u32(cx + OFF_PLAYER_COUNT)
    local ident_of = {}
    for i = 0, nt - 1 do
        local ident = u32(cx + OFF_TEAMS + i * TEAM_STRIDE)
        if ident and band(ident, 0x3FFF) == i and ident >= 16384 then ident_of[floor(ident / 16384)] = ident end
    end
    local slot_of, dup = {}, {}
    local step = 2000
    for i0 = 0, np - 1, step do
        local n = math.min(step, np - i0)
        local s = rd(cx + i0 * PLAYER_STRIDE, n * PLAYER_STRIDE)
        if s then
            for k = 0, n - 1 do
                local i = i0 + k
                local pid = u32s(s, k * PLAYER_STRIDE + 0x30)
                if pid ~= 0 and X.slot_ok(u16s(s, k * PLAYER_STRIDE + 0x2C), i) then
                    if slot_of[pid] then dup[pid] = true else slot_of[pid] = i end
                end
            end
        end
    end
    for pid in pairs(dup) do slot_of[pid] = nil end
    return { ident_of = ident_of, slot_of = slot_of }
end

-- ---------------------------------------------------------------------------------------------
-- files: every rewrite goes to <file>.tmp first and the previous copy is kept as <file>.bak, so a
-- crash mid-write or a deleted file never loses the state (reads fall back to the .bak)

-- the file, or its .bak copy; an empty file counts as missing (Sider's Lua cannot delete or rename
-- files, so a file that is set aside is copied and then emptied)
local function open_read(path)
    for _, p in ipairs({ path, path .. ".bak" }) do
        local f = io.open(p, "r")
        if f then
            if f:read(1) then f:seek("set", 0) return f end
            f:close()
        end
    end
    return nil
end

-- write a whole file through fn(f); true when it landed
local function rewrite(path, fn)
    local tmp = path .. ".tmp"
    local f = io.open(tmp, "w")
    if not f then return false end
    fn(f)
    f:close()
    if os and os.rename then
        os.remove(path .. ".bak")
        os.rename(path, path .. ".bak")
        if os.rename(tmp, path) then return true end
    end
    -- no rename: write in place
    f = io.open(path, "w")
    if not f then return false end
    fn(f)
    f:close()
    return true
end

-- a copy of an append-only log (history, loans), refreshed once per plan
local function backup_log(path)
    local f = io.open(path, "r")
    if not f then return end
    local text = f:read("*a")
    f:close()
    rewrite(path .. ".bak", function(g) g:write(text) end)
end

-- ---------------------------------------------------------------------------------------------
-- loans: modules\fl27_ai_loans_<your club id>.txt, events "loan|player|parent|club|window" and
-- "back|player|window"; a loan is active until its "back" line

local function loans_path(human_id) return string.format("%smodules\\fl27_ai_loans_%s.txt", sider_dir, X.ftag(human_id)) end

local function load_loans(human_id)
    local active, order = {}, {}
    local f = open_read(loans_path(human_id))
    if not f then return {} end
    for line in f:lines() do
        local pid, parent, club, rest = line:match("^loan|(%d+)|(%d+)|(%d+)|(.+)$")
        if pid then
            pid = tonumber(pid)
            local key, back = rest:match("^([^|]+)|?(.*)$")
            if not active[pid] then order[#order + 1] = pid end
            active[pid] = { pid = pid, parent = tonumber(parent), club = tonumber(club), key = key,
                            back = (back ~= "" and back) or nil }
        else
            local bp = line:match("^back|(%d+)|")
            if bp then active[tonumber(bp)] = nil end
        end
    end
    f:close()
    local list = {}
    for _, pid in ipairs(order) do if active[pid] then list[#list + 1] = active[pid] end end
    return list
end

local function log_loan(human_id, line)
    local f = io.open(loans_path(human_id), "a")
    if f then f:write(line, "\n") f:close() end
end

-- ---------------------------------------------------------------------------------------------
-- plan files: modules\fl27_ai_plan_<your club id>_<window>.txt

local function plan_path(human_id, key) return string.format("%smodules\\fl27_ai_plan_%s_%s.txt", sider_dir, X.ftag(human_id), key) end

local function save_plan(path, start_day, end_day, seed, rows, marquee)
    return rewrite(path, function(f)
        f:write(string.format("start|%d|end|%d|seed|%d|rows|%d|marquee|%d\n", start_day, end_day, seed, #rows, marquee))
        for i, r in ipairs(rows) do
            f:write(string.format("%d|%d|%d|%d|%s|%d|%d|%s|%.2f|%s|%s|%s|%s|%s\n", i, r.pid, r.buyer, r.seller,
                (r.name:gsub("|", "/")), r.age, r.ovr, r.pos, r.fee, (r.buyer_name:gsub("|", "/")),
                (r.seller_name:gsub("|", "/")), r.kind or "transfer", r.back or "", r.salary and tostring(r.salary) or ""))
        end
    end)
end

local function load_plan(path)
    local f = open_read(path)
    if not f then return nil end
    local head = f:read("*l")
    local start, finish = nil, nil
    if head then start, finish = head:match("^start|(%-?%d+)|end|(%-?%d+)") end
    start, finish = tonumber(start), tonumber(finish)
    if not start or not finish then f:close() return nil end
    local rows = {}
    for line in f:lines() do
        local t = {}
        for part in (line .. "|"):gmatch("([^|]*)|") do t[#t + 1] = part end
        if #t >= 11 and tonumber(t[1]) and tonumber(t[2]) then
            rows[#rows + 1] = { pid = tonumber(t[2]), buyer = tonumber(t[3]), seller = tonumber(t[4]), name = t[5],
                                age = tonumber(t[6]), ovr = tonumber(t[7]), pos = t[8], fee = tonumber(t[9]),
                                buyer_name = t[10], seller_name = t[11], kind = t[12] or "transfer",
                                back = (t[13] and t[13] ~= "") and t[13] or nil, salary = tonumber(t[14] or "") }
        end
    end
    f:close()
    return { start = start, finish = finish, rows = rows }
end

-- ---------------------------------------------------------------------------------------------
-- runtime: planning (spread over frames when coroutines exist), pacing, execution

local state = {
    key = nil, human = nil, plan = nil, index = nil, last_day = nil,
    queue = {}, busy = nil, planner = nil, plan_only = false, tried = {}, more = false,
}

-- one random number per career (per club you manage), so different careers get different markets
local function career_salt(human_id)
    local path = string.format("%smodules\\fl27_ai_salt_%s.txt", sider_dir, X.ftag(human_id))
    local f = io.open(path, "r") or io.open(path .. ".bak", "r")
    if f then
        local v = tonumber(f:read("*l") or "")
        f:close()
        if v then return v end
    end
    math.randomseed(os.time() + floor(os.clock() * 1000))
    local v = math.random(1, 2147483646)
    for _, pth in ipairs({ path, path .. ".bak" }) do
        f = io.open(pth, "w")
        if f then f:write(tostring(v), "\n") f:close() end
    end
    return v
end

-- moves this module made in this career: modules\fl27_ai_moved_<your club id>.txt, "player|day"
local function history_path(human_id) return string.format("%smodules\\fl27_ai_moved_%s.txt", sider_dir, X.ftag(human_id)) end

-- history lines: "player|day|buyer|seller|fee|window" (older lines have only player|day)
-- One move = player|buyer|seller|window. A save reloaded before it was saved makes the module redo
-- its moves (the game no longer has them); before v87 that also appended the line again, so files
-- can hold the same move two or three times. Readers count it once, writers skip a move already
-- there, and X.hist_dedupe rewrites a file once per session without the repeats.
function X.move_key(line)
    local pid, b, sl, k = line:match("^(%d+)|%-?%d+|(%d+)|(%d+)|[%d%.]+|([^|]+)")
    return pid and (pid .. "|" .. b .. "|" .. sl .. "|" .. k) or nil
end

X.hseen = {}
function X.hist_append(human_id, line)
    local seen = X.hseen[human_id]
    if not seen then
        seen = {}
        local f = open_read(history_path(human_id))
        if f then
            for l in f:lines() do local k = X.move_key(l) if k then seen[k] = true end end
            f:close()
        end
        X.hseen[human_id] = seen
    end
    local k = X.move_key(line)
    if k and seen[k] then return false end
    local f = io.open(history_path(human_id), "a")
    if not f then return false end
    f:write(line, "\n")
    f:close()
    if k then seen[k] = true end
    return true
end

X.deduped = {}
function X.hist_dedupe(human_id)
    if X.deduped[human_id] then return end
    X.deduped[human_id] = true
    local f = open_read(history_path(human_id))
    if not f then return end
    local keep, seen, n = {}, {}, 0
    for l in f:lines() do
        local k = X.move_key(l)
        if k and seen[k] then n = n + 1 else keep[#keep + 1] = l if k then seen[k] = true end end
    end
    f:close()
    if n == 0 then return end
    rewrite(history_path(human_id), function(g) for _, l in ipairs(keep) do g:write(l, "\n") end end)
    X.hseen[human_id] = nil
    journal("ai_transfers: moves history: %d repeated lines removed (%d moves kept; the old file is the .bak)", n, #keep)
end

local function read_history(human_id, today)
    local recent, moves = {}, {}
    local f = open_read(history_path(human_id))
    if not f then return recent, moves end
    local seen = {}
    for line in f:lines() do
        local mk = X.move_key(line)
        if mk and seen[mk] then line = "" elseif mk then seen[mk] = true end
        local pid, day, rest = line:match("^(%d+)|(%-?%d+)(.*)$")
        pid, day = tonumber(pid), tonumber(day)
        local b, sl, fee, k = (rest or ""):match("^|(%d+)|(%d+)|([%d%.]+)|(.+)$")
        -- newer lines end in "|a<age>": his age when he moved
        local k2, ag = (k or ""):match("^(.-)|a(%d+)$")
        if k2 then k = k2 end
        -- the latest move of each player counts for the cooldown
        if pid and day and (not recent[pid] or today - day < recent[pid].days) then
            recent[pid] = { days = today - day, key = k, age = tonumber(ag) }
        end
        if b then moves[#moves + 1] = { buyer = tonumber(b), seller = tonumber(sl), fee = tonumber(fee), key = k } end
    end
    f:close()
    return recent, moves
end

-- ledger: modules\fl27_ai_ledger_<your club id>.txt, "club|wealth|start|window|carry|net1,net2,..."
local function ledger_path(human_id) return string.format("%smodules\\fl27_ai_ledger_%s.txt", sider_dir, X.ftag(human_id)) end

local function load_ledger(human_id)
    local ledger = {}
    local f = open_read(ledger_path(human_id))
    if not f then return ledger end
    for line in f:lines() do
        local club, w, st, k, c, nets = line:match("^(%d+)|([%d%.]+)|([%d%.]+)|([^|]+)|([%d%.]+)|(.*)$")
        if club then
            local list = {}
            for v in nets:gmatch("[^,]+") do list[#list + 1] = tonumber(v) end
            ledger[tonumber(club)] = { wealth = tonumber(w), start = tonumber(st), key = k, carry = tonumber(c), nets = list }
        end
    end
    f:close()
    return ledger
end

-- tiers after moves: modules\fl27_ai_tiers_<your club id>.txt, "club|tier|candidate|streak"
-- (delete it to go back to the ini lists)
local function tiers_path(human_id) return string.format("%smodules\\fl27_ai_tiers_%s.txt", sider_dir, X.ftag(human_id)) end

local function load_tiers(human_id)
    local t = {}
    local f = open_read(tiers_path(human_id))
    if not f then return t end
    for line in f:lines() do
        local id, tier, cand, streak = line:match("^(%d+)|(%a+)|(%a*)|(%d+)$")
        if id then t[tonumber(id)] = { tier = tier, cand = (cand ~= "" and cand) or nil, streak = tonumber(streak) } end
    end
    f:close()
    return t
end

local function save_tiers(human_id, t)
    local function body(f)
        for id, e in pairs(t) do f:write(string.format("%d|%s|%s|%d\n", id, e.tier, e.cand or "", e.streak or 0)) end
    end
    rewrite(tiers_path(human_id), body)
    -- the budget module reads the tiers under the plain club id (fl27_ai_tiers_<club id>.txt)
    if X.ftag(human_id) ~= tostring(human_id) then
        rewrite(string.format("%smodules\\fl27_ai_tiers_%d.txt", sider_dir, human_id), body)
    end
end

-- league tables as last seen in a season: modules\fl27_ai_table_<your club id>_<season>.txt,
-- "team|league id|points|played|won|drawn|lost|goals for|goals against" (season = the year it started)
local function table_path(human_id, season) return string.format("%smodules\\fl27_ai_table_%s_%d.txt", sider_dir, X.ftag(human_id), season) end

local function load_table(human_id, season)
    local f = open_read(table_path(human_id, season))
    if not f then return nil end
    local t = {}
    for line in f:lines() do
        local id, lid, pts, pl, w, dr, l, gf, ga = line:match("^(%d+)|(%d+)|(%d+)|(%d+)|(%d+)|(%d+)|(%d+)|(%d+)|(%d+)$")
        if id then
            t[tonumber(id)] = { lid = tonumber(lid), pts = tonumber(pts), played = tonumber(pl), won = tonumber(w),
                                drawn = tonumber(dr), lost = tonumber(l), gf = tonumber(gf), ga = tonumber(ga) }
        end
    end
    f:close()
    return t
end

-- read the standings straight from the team table and keep the fullest picture of the season
local function snapshot_table(cx, human_id, season)
    local nt = u32(cx + OFF_TEAM_COUNT)
    if not nt then return end
    local rows, total = {}, 0
    for i = 0, nt - 1 do
        local a = cx + OFF_TEAMS + i * TEAM_STRIDE
        local ident, s = u32(a), rd(a + 0x2EC, 16)
        if ident and s and band(ident, 0x3FFF) == i then
            local lid = s:byte(1) + s:byte(2) * 256
            if lid ~= 65535 and s:byte(4) > 0 then
                total = total + s:byte(4)
                rows[#rows + 1] = string.format("%d|%d|%d|%d|%d|%d|%d|%d|%d", floor(ident / 16384), lid, s:byte(3), s:byte(4),
                    s:byte(5), s:byte(6), s:byte(7), s:byte(9) + s:byte(10) * 256, s:byte(13) + s:byte(14) * 256)
            end
        end
    end
    if total > (state.table_total or 0) or season ~= state.table_season then
        if total > 0 then
            rewrite(table_path(human_id, season), function(f) f:write(table.concat(rows, "\n"), "\n") end)
        end
        state.table_total, state.table_season = total, season
    end
end

-- clubs whose game-made transfers are stopped: modules\fl27_ai_block_<your club id>.txt, one id a line
local function block_path(human_id) return string.format("%smodules\\fl27_ai_block_%s.txt", sider_dir, X.ftag(human_id)) end

local function load_block(human_id)
    local f = open_read(block_path(human_id))
    if not f then return nil end
    local ids = {}
    for line in f:lines() do
        local id = tonumber(line)
        if id then ids[#ids + 1] = id end
    end
    f:close()
    return ids
end

local function save_block(human_id, ids)
    rewrite(block_path(human_id), function(f)
        for _, id in ipairs(ids) do f:write(id, "\n") end
    end)
end

local function save_ledger(human_id, ledger)
    rewrite(ledger_path(human_id), function(f)
        for club, e in pairs(ledger) do
            local nets = {}
            for i, v in ipairs(e.nets) do nets[i] = string.format("%.2f", v) end
            f:write(string.format("%d|%.4f|%.2f|%s|%.2f|%s\n", club, e.wealth, e.start, e.key, e.carry, table.concat(nets, ",")))
        end
    end)
end

-- potentials the regen module gave its new players: player id -> { pot, season, age }, from
-- modules\fl27_regens_regennames_<key>.txt (key in fl27_regens_career.txt); empty if none
function X.regen_potentials()
    local out = {}
    local f = open_read(sider_dir .. "modules\\fl27_regens_career.txt")
    if not f then return out end
    local key = (f:read("*l") or ""):match("^%s*(.-)%s*$")
    f:close()
    if not key or key == "" then return out end
    f = open_read(string.format("%smodules\\fl27_regens_regennames_%s.txt", sider_dir, key))
    if not f then return out end
    for line in f:lines() do
        local t = {}
        for v in (line .. "|"):gmatch("([^|]*)|") do t[#t + 1] = v end
        local pid, season, age, pot = tonumber(t[1]), tonumber(t[2]), tonumber(t[13]), tonumber(t[14])
        if pid and t[9] == "n" and season and age and pot and pot >= 40 and pot <= 99
            and (not out[pid] or out[pid].season <= season) then
            out[pid] = { pot = pot, season = season, age = age }
        end
    end
    f:close()
    return out
end

-- market values state: modules\\fl27_ai_values_<your club id>.txt
-- first line "season|<year>", then "player|ovr|age|league|units|game|off|age ref|potential|src|premium"
-- as of that season's update (off is no longer used; src 1 = potential from the regen module)
local function values_path(human_id) return string.format("%smodules\\fl27_ai_values_%s.txt", sider_dir, X.ftag(human_id)) end

local function load_values(human_id)
    local f = open_read(values_path(human_id))
    if not f then return nil, nil end
    local season = tonumber((f:read("*l") or ""):match("^season|(%d+)"))
    local v = {}
    for line in f:lines() do
        local pid, o, a, lg, u, g, off, aref, pot, src, prem =
            line:match("^(%d+)|(%d+)|(%d+)|([^|]+)|(%d+)|(%d)|?([%-%d%.]*)|?(%d*)|?(%d*)|?(%d*)|?([%d%.]*)$")
        if pid then
            v[tonumber(pid)] = { ovr = tonumber(o), age = tonumber(a), lg = lg, units = tonumber(u), game = tonumber(g),
                                 off = tonumber(off), aref = tonumber(aref), pot = tonumber(pot), src = tonumber(src),
                                 prem = tonumber(prem) }
        end
    end
    f:close()
    if not season then return nil, nil end
    -- v110: boosts given this values season (boost_player) raise his July base, so they are kept
    local bf = open_read(string.format("%smodules\\fl27_ai_boosts_%s.txt", sider_dir, X.ftag(human_id)))
    if bf then
        for line in bf:lines() do
            local pid, sn, dlt = line:match("^(%d+)|(%d+)|(%-?%d+)")
            local e = pid and v[tonumber(pid)]
            if e and tonumber(sn) == season then e.ovr = clamp(e.ovr + tonumber(dlt), 40, 99) end
        end
        bf:close()
    end
    return v, season
end

local function save_values(human_id, season, v)
    rewrite(values_path(human_id), function(f)
        f:write(string.format("season|%d\n", season))
        for pid, e in pairs(v) do
            f:write(string.format("%d|%d|%d|%s|%d|%d|%.4f|%d|%d|%d|%.3f\n", pid, e.ovr, e.age, e.lg, e.units, e.game, e.off or 0,
                e.aref or e.age, e.pot or 0, e.src or 0, e.prem or 1))
        end
    end)
end

-- the value season a date belongs to: it starts on revalue_date
local function value_season(y, mo, d)
    local rm, rd_ = CFG.revalue_date[1], CFG.revalue_date[2]
    return (mo > rm or (mo == rm and d >= rd_)) and y or (y - 1)
end

-- the season the values file was last updated for (first line only)
function X.values_season_of(human_id)
    local f = open_read(values_path(human_id))
    if not f then return nil end
    local season = tonumber((f:read("*l") or ""):match("^season|(%d+)"))
    f:close()
    return season
end

-- ---------------------------------------------------------------------------------------------
-- which careers this mod runs in

-- name of the club you manage, from the team table
function X.human_club_name(cx, human)
    local nt = u32(cx + OFF_TEAM_COUNT) or 0
    for i = 0, nt - 1 do
        local a = cx + OFF_TEAMS + i * TEAM_STRIDE
        if u32(a) == human then
            local raw = rd(a + 4, 64)
            return raw and (raw:match("^[^%z]*")) or ""
        end
    end
    return ""
end

-- This career's files are keyed by your club. If an older save of the career is loaded, the files
-- are ahead of the save (plans, budgets, loans and values from dates the save has not reached).
-- Returns what is ahead, or nil.
function X.state_ahead(human_id, y, mo, d)
    local today = day_number(y, mo, d)
    for yy = y, y + 40 do
        for _, wn in ipairs({ "winter", "summer" }) do
            local wd = CFG.window_dates[wn]
            if day_number(yy, wd[1], wd[2]) > today then
                local f = open_read(plan_path(human_id, wn .. "-" .. yy))
                if f then f:close() return string.format("a transfer plan for %s %d", wn, yy) end
            end
        end
    end
    local done = X.values_season_of(human_id)
    if done and done > value_season(y, mo, d) then return string.format("market values for season %d", done) end
    return nil
end

-- Files are kept per career: fl27_ai_<kind>_<club id>-<career number in hex>[...].txt, e.g.
-- fl27_ai_values_103-E10C.txt (career number: X.career_number). Two careers with the same club no
-- longer share files. X.ck_of[club id] = the career number of the career loaded with that club;
-- X.tag_force makes ftag return the old name (club id only) while old files are looked at.
X.ck_of = {}
function X.ftag(human_id)
    if X.tag_force then return X.tag_force end
    local ck = X.ck_of[human_id]
    return ck and string.format("%d-%04X", human_id, ck) or tostring(human_id)
end

-- A career seen for the first time takes over the files from before v69 (kept under the club id
-- only) if they are not ahead of its save and no other career took them over already
-- (modules\fl27_ai_claimed_<club id>.txt holds the career number that did). Else it starts fresh.
-- The old files stay as they are.
function X.adopt_old_files(hid, ck, y, mo, d)
    local function exists(path)
        local f = io.open(path, "r") or io.open(path .. ".bak", "r")
        if f then f:close() return true end
        return false
    end
    local new = X.career_files(hid)
    for _, path in ipairs(new) do if exists(path) then return end end
    local claim = string.format("%smodules\\fl27_ai_claimed_%d.txt", sider_dir, hid)
    local f = io.open(claim, "r")
    local owner = f and tonumber((f:read("*l") or ""), 16)
    if f then f:close() end
    X.tag_force = tostring(hid)
    local old = X.career_files(hid)
    local any = false
    for _, path in ipairs(old) do if exists(path) then any = true break end end
    local ahead = any and X.state_ahead(hid, y, mo, d)
    X.tag_force = nil
    if not any then return end
    if owner and owner ~= ck then
        journal("ai_transfers: this is a new career for club %d (%s): it starts with its own files; the older files belong to career %04X", hid, X.ftag(hid), owner)
        return
    end
    if ahead then
        journal("ai_transfers: this is a new career for club %d (%s): it starts with its own files; the older files hold %s, ahead of this save", hid, X.ftag(hid), ahead)
        return
    end
    local n = 0
    for i, path in ipairs(old) do
        for _, ext in ipairs({ "", ".bak" }) do
            local g = io.open(path .. ext, "rb")
            if g then
                local text = g:read("*a")
                g:close()
                if text and #text > 0 then
                    local h = io.open(new[i] .. ext, "wb")
                    if h then h:write(text) h:close() n = n + 1 end
                end
            end
        end
    end
    local c = io.open(claim, "w")
    if c then c:write(string.format("%04X\n", ck)) c:close() end
    journal("ai_transfers: career %s took over %d files kept for club %d before v69", X.ftag(hid), n, hid)
end

-- command "restart": set this career's files aside (copied to <name>.old-<time> and emptied) so the mod starts
-- fresh from the loaded save. Loans made before are forgotten: those players stay where they are.
-- every file this mod keeps for the career of one club id
function X.career_files(human_id)
    local names = {}
    for _, k in ipairs({ "moved", "ledger", "loans", "values", "salt", "tiers", "block", "talks", "clauses", "lastratings" }) do
        names[#names + 1] = string.format("%smodules\\fl27_ai_%s_%s.txt", sider_dir, k, X.ftag(human_id))
    end
    for yy = 2020, 2071 do
        names[#names + 1] = plan_path(human_id, "winter-" .. yy)
        names[#names + 1] = plan_path(human_id, "summer-" .. yy)
        names[#names + 1] = table_path(human_id, yy)
        names[#names + 1] = X.stats_path(human_id, yy)
    end
    return names
end

function X.set_aside(human_id)
    local stamp, n = os.date("%Y%m%d-%H%M%S"), 0
    local names = X.career_files(human_id)
    -- no rename or delete in Sider's Lua: copy each file to <name>.old-<time>, then empty it
    for _, path in ipairs(names) do
        for _, ext in ipairs({ "", ".bak", ".tmp" }) do
            local f = io.open(path .. ext, "rb")
            if f then
                local text = f:read("*a")
                f:close()
                if text and #text > 0 then
                    if ext ~= ".tmp" then
                        local g = io.open(path .. ext .. ".old-" .. stamp, "wb")
                        if g then g:write(text) g:close() n = n + 1 end
                    end
                    local h = io.open(path .. ext, "w")
                    if h then h:close() end
                end
            end
        end
    end
    return n, stamp
end

-- ---------------------------------------------------------------------------------------------
-- following the manager: when you change clubs inside a career, the career's files (kept under
-- the club you manage) are carried over to the new club and the mod keeps running there

-- clubs reached by a job change from a career the mod was running in: modules\fl27_ai_follow.txt,
-- "new club id|old club id|date"
function X.follow_path() return sider_dir .. "modules\\fl27_ai_follow.txt" end

function X.followed(human_id)
    local f = open_read(X.follow_path())
    if not f then return false end
    local hit = false
    for line in f:lines() do
        if tonumber(line:match("^(%d+)|")) == human_id then hit = true end
    end
    f:close()
    return hit
end

-- copies the career files of old_id to new_id; files new_id already had are set aside first
function X.carry(old_id, new_id)
    X.set_aside(new_id)
    local from, to, n = X.career_files(old_id), X.career_files(new_id), 0
    for i, path in ipairs(from) do
        for _, ext in ipairs({ "", ".bak" }) do
            local f = io.open(path .. ext, "rb")
            if f then
                local text = f:read("*a")
                f:close()
                if text and #text > 0 then
                    local g = io.open(to[i] .. ext, "wb")
                    if g then g:write(text) g:close() n = n + 1 end
                end
            end
        end
    end
    return n
end

-- A sample of where players are (every 61st player, plus up to 200 players this mod has moved),
-- taken once a day. A change of the club you manage that leaves this sample in place is a job
-- change inside the same career; a different career does not match, because the players this
-- mod moved are somewhere else there.
function X.fingerprint(cx, human_id, today)
    local list, hist = {}, 0
    local slot_of = live_index(cx).slot_of
    local recent = read_history(human_id, today)
    for pid in pairs(recent) do
        local slot = slot_of[pid]
        if slot and hist < 200 then
            hist = hist + 1
            list[#list + 1] = { slot, pid, u32(cx + slot * PLAYER_STRIDE + 0x12C) }
        end
    end
    local np = u32(cx + OFF_PLAYER_COUNT) or 0
    for slot = 0, np - 1, 61 do
        local a = cx + slot * PLAYER_STRIDE
        local pid = u32(a + 0x30)
        if pid and pid ~= 0 then list[#list + 1] = { slot, pid, u32(a + 0x12C) } end
    end
    return { list = list, hist = hist }
end

function X.same_world(cx, fp)
    if not fp or fp.hist < 10 or #fp.list < 50 then return false end
    -- the first fp.hist entries are players this mod moved, the rest the plain sample
    local same_hist, same_rest = 0, 0
    for i, e in ipairs(fp.list) do
        local a = cx + e[1] * PLAYER_STRIDE
        if u32(a + 0x30) == e[2] and u32(a + 0x12C) == e[3] then
            if i <= fp.hist then same_hist = same_hist + 1 else same_rest = same_rest + 1 end
        end
    end
    return same_hist >= 0.8 * fp.hist and same_rest >= 0.9 * (#fp.list - fp.hist)
end

-- decides whether the mod runs in the loaded career; returns nil (run) or the reason it stays idle
function X.career_check(cx, human, y, mo, d)
    local human_id = floor(human / 16384)
    local name = X.human_club_name(cx, human)
    if #CFG.careers > 0 and not listed(CFG.careers, human_id, name:lower()) and not X.followed(human_id) then
        return string.format("%s (team id %d) is not in \"run only in careers with these clubs\"", name, human_id)
    end
    local ahead = X.state_ahead(human_id, y, mo, d)
    if ahead then
        return string.format("this save (%d/%d/%d) is older than this mod's files for %s, which already hold %s. "
            .. "Load the newer save, or write \"restart\" into fl27_ai_cmd.txt to start fresh from this save",
            d, mo, y, name, ahead)
    end
    return nil
end

-- for the offline check
m._live = { X = X, set_dir = function(dir) sider_dir = dir end, detect_layout = detect_layout, state = state,
            state_ahead = X.state_ahead, set_aside = X.set_aside, values_season_of = X.values_season_of }

local function copy_tables(cx)
    local nt, np = u32(cx + OFF_TEAM_COUNT), u32(cx + OFF_PLAYER_COUNT)
    local team_raw = rd(cx + OFF_TEAMS, nt * TEAM_STRIDE)
    local parts, step = {}, 2000
    for i0 = 0, np - 1, step do
        local n = math.min(step, np - i0)
        parts[#parts + 1] = rd(cx + i0 * PLAYER_STRIDE, n * PLAYER_STRIDE)
    end
    local player_raw = table.concat(parts)
    return team_raw, nt, function(i) return player_raw:sub(i * PLAYER_STRIDE + 1, (i + 1) * PLAYER_STRIDE) end, np
end

-- values this module set after fees (value_after_fee), per player, from the moves history
function X.fee_value_units(human_id)
    local out = {}
    local f = open_read(history_path(human_id))
    if not f then return out end
    local seen = {}
    for line in f:lines() do
        local mk = X.move_key(line)
        if mk and seen[mk] then line = "" elseif mk then seen[mk] = true end
        local pid, fee = line:match("^(%d+)|%-?%d+|%d+|%d+|([%d%.]+)|")
        pid, fee = tonumber(pid), tonumber(fee)
        if pid and fee then
            out[pid] = out[pid] or {}
            table.insert(out[pid], floor(fee * 10000 * CFG.value_after_fee + 0.5))
        end
    end
    f:close()
    return out
end

-- once a season (on revalue_date, before the summer plan): update market values
local function season_revaluation(cx, human_id, season, yield)
    local base = load_values(human_id)
    local team_raw, nt, rec, np = copy_tables(cx)
    local world = build_world(team_raw, nt, rec, np, yield)
    local salt = career_salt(human_id)
    local regen = X.regen_potentials()
    local function pot_of(p, e)
        local rg = regen[p.id]
        if rg and math.abs(p.age - (rg.age + season - rg.season)) <= 1 then return math.max(rg.pot, p.ovr), 1 end
        if CFG.potential_override[p.id] and not (e and e.src == 1) then return CFG.potential_override[p.id], 2 end
        if e and e.pot and e.pot > 0 then return e.pot, e.src or 0 end
        return X.rating_potential(p.ovr, p.age, unit(salt, p.id, 3), unit(salt, p.id, 4)), 0
    end
    local changes, nb, managed, vrows = revalue_world(world, base, pot_of, X.fee_value_units(human_id), season)
    local written, up, down = 0, 0, 0
    for _, c in ipairs(changes) do
        local a = cx + c.p.slot * PLAYER_STRIDE
        if u32(a + 0x30) == c.p.id then
            if c.units > floor(c.p.mv * 10000 + 0.5) then up = up + 1 else down = down + 1 end
            X.set_value(a, c.units, c.p.age, c.p.ovr)
            written = written + 1
        end
    end
    save_values(human_id, season, nb)
    if not base then
        journal("ai_transfers: market values recorded as the %d starting point (first update next season)", season)
    else
        journal("ai_transfers: season %d market values: %d changed (%d up, %d down), %d priced by the game itself",
            season, written, up, down, managed)
        local sr = state.season_rows
        X.season_report(human_id, season, world, nb, vrows, sr and sr.season == season - 1 and sr.rows or {})
    end
    state.season_rows = nil
end

-- the season report: modules\fl27_ai_season_report_<your club id>_<season>.txt
function X.season_report(human_id, season, world, nb, vrows, rrows)
    local out = {}
    local function w(fmt, ...) out[#out + 1] = string.format(fmt, ...) end
    local function median(t)
        if #t == 0 then return 0 end
        table.sort(t)
        return #t % 2 == 1 and t[(#t + 1) / 2] or (t[#t / 2] + t[#t / 2 + 1]) / 2
    end
    local function m(u) return (u or 0) / 10000.0 end
    local players = {}
    for _, p in ipairs(world.players) do players[#players + 1] = p end
    w("FL27 AI transfers: season report, July %d (ratings for season %d-%d, values from July %d)", season, season - 1, season, season)
    w("")
    -- ratings
    local nr = 0
    for _ in pairs(rrows) do nr = nr + 1 end
    w("== RATINGS (%d players rated; your club, club-less ids and unreadable records left out) ==", nr)
    if nr > 0 then
        local th = { 75, 80, 85, 88, 90 }
        local cb, ca = {}, {}
        for _, t in ipairs(th) do cb[t], ca[t] = 0, 0 end
        local up, down, same, capu, capd, overp, regens = 0, 0, 0, 0, 0, 0, 0
        local bands = {}
        local function addband(key, d)
            local b = bands[key] or { n = 0, sum = 0, up = 0, down = 0 }
            b.n, b.sum = b.n + 1, b.sum + d
            if d > 0 then b.up = b.up + 1 elseif d < 0 then b.down = b.down + 1 end
            bands[key] = b
        end
        local list = {}
        for pid, r in pairs(rrows) do
            local d = r.after - r.before
            for _, t in ipairs(th) do
                if r.before >= t then cb[t] = cb[t] + 1 end
                if r.after >= t then ca[t] = ca[t] + 1 end
            end
            if d > 0 then up = up + 1 elseif d < 0 then down = down + 1 else same = same + 1 end
            if r.capped and d > 0 then capu = capu + 1 elseif r.capped and d < 0 then capd = capd + 1 end
            if r.after > r.pot then overp = overp + 1 end
            if r.src == 1 then regens = regens + 1 end
            local a = r.age
            addband("age " .. (a <= 18 and "15-18" or a <= 21 and "19-21" or a <= 24 and "22-24" or a <= 27 and "25-27"
                or a <= 30 and "28-30" or a <= 33 and "31-33" or "34+"), d)
            local o = r.before
            addband("rating " .. (o < 60 and "under 60" or o < 70 and "60-69" or o < 75 and "70-74" or o < 80 and "75-79"
                or o < 85 and "80-84" or "85+"), d)
            local s = r.share
            addband("play " .. (s == nil and "unknown" or s >= CFG.ratings.regular and "regular" or s >= CFG.ratings.rotation
                and "rotation" or s >= CFG.ratings.idle and "fringe" or "idle"), d)
            list[#list + 1] = { pid = pid, d = d, r = r }
        end
        w("Up %d, down %d, unchanged %d. At the season max: %d up, %d down. Above potential: %d. Regens with the regen module's potential: %d.",
            up, down, same, capu, capd, overp, regens)
        local line = "Rated            "
        for _, t in ipairs(th) do line = line .. string.format("%6s", t .. "+") end
        w("%s", line)
        local l2
        line, l2 = "  before         ", "  after          "
        for _, t in ipairs(th) do line = line .. string.format("%6d", cb[t]) l2 = l2 .. string.format("%6d", ca[t]) end
        w("%s", line) w("%s", l2)
        w("")
        w("Average change by group (players, average, share up, share down):")
        local keys = {}
        for k in pairs(bands) do keys[#keys + 1] = k end
        table.sort(keys)
        for _, k in ipairs(keys) do
            local b = bands[k]
            w("  %-20s %6d  %+5.2f  %3d%% up  %3d%% down", k, b.n, b.sum / b.n, floor(b.up / b.n * 100 + 0.5), floor(b.down / b.n * 100 + 0.5))
        end
        local byid = {}
        for _, p in ipairs(players) do byid[p.id] = p end
        local function who(pid) local p = byid[pid] return p and p.name or ("#" .. pid), p and p.pos or "?" end
        table.sort(list, function(x, y) if x.d ~= y.d then return x.d > y.d end return x.pid < y.pid end)
        w("")
        w("Top 30 risers (name, position, age, before -> after, potential, share of games, form points):")
        for k = 1, math.min(30, #list) do
            local x = list[k]
            local nm, ps = who(x.pid)
            w("  %-28s %-4s %2d  %2d -> %2d  pot %2d  play %s  form %s", nm, ps, x.r.age, x.r.before, x.r.after, x.r.pot,
                x.r.share and string.format("%3d%%", floor(x.r.share * 100 + 0.5)) or "  ?", x.r.form and string.format("%+.2f", x.r.form) or "-")
        end
        w("")
        w("Top 30 fallers:")
        for k = #list, math.max(1, #list - 29), -1 do
            local x = list[k]
            local nm, ps = who(x.pid)
            w("  %-28s %-4s %2d  %2d -> %2d  pot %2d  play %s  form %s", nm, ps, x.r.age, x.r.before, x.r.after, x.r.pot,
                x.r.share and string.format("%3d%%", floor(x.r.share * 100 + 0.5)) or "  ?", x.r.form and string.format("%+.2f", x.r.form) or "-")
        end
        w("")
        w("Best 21 and under now:")
        local young = {}
        for _, x in ipairs(list) do if x.r.age <= 20 then young[#young + 1] = x end end
        table.sort(young, function(x, y) if x.r.after ~= y.r.after then return x.r.after > y.r.after end return x.pid < y.pid end)
        for k = 1, math.min(25, #young) do
            local x = young[k]
            local nm, ps = who(x.pid)
            w("  %-28s %-4s %2d  %2d -> %2d  pot %2d", nm, ps, x.r.age + 1, x.r.before, x.r.after, x.r.pot)
        end
    end
    -- values
    w("")
    w("== MARKET VALUES ==")
    local tb, ta, n100, n50, n20, b100, b50, b20, fl, fr, unf, moved = 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
    local bypos, bylg, vl = {}, {}, {}
    for _, p in ipairs(players) do
        local r = vrows[p.id]
        if r then
            local b, a = m(r.before), m(r.after)
            tb, ta = tb + b, ta + a
            if a >= 100 then n100 = n100 + 1 end if a >= 50 then n50 = n50 + 1 end if a >= 20 then n20 = n20 + 1 end
            if b >= 100 then b100 = b100 + 1 end if b >= 50 then b50 = b50 + 1 end if b >= 20 then b20 = b20 + 1 end
            if r.floored then fl = fl + 1 end
            if r.frozen then fr = fr + 1 end
            if r.unfrozen then unf = unf + 1 end
            if r.after ~= r.before then moved = moved + 1 end
            if p.ovr >= 75 then
                bypos[p.pos] = bypos[p.pos] or {} table.insert(bypos[p.pos], a)
                bylg[r.lg] = bylg[r.lg] or {} table.insert(bylg[r.lg], a)
            end
            vl[#vl + 1] = { p = p, r = r, a = a, b = b }
        end
    end
    w("Total %.0fM -> %.0fM. Values changed: %d. Players priced by the game (left alone): %d; given back to this module: %d. Raised to a young floor: %d.",
        tb, ta, moved, fr, unf, fl)
    w("Worth 100M+: %d -> %d. 50M+: %d -> %d. 20M+: %d -> %d.", b100, n100, b50, n50, b20, n20)
    w("")
    w("Median value of players rated 75+, by position:")
    for _, k in ipairs(POS) do if bypos[k] then w("  %-4s %5d players  %6.1fM", k, #bypos[k], median(bypos[k])) end end
    w("Median value of players rated 75+, by league:")
    local lk = {}
    for k in pairs(bylg) do lk[#lk + 1] = k end
    table.sort(lk)
    for _, k in ipairs(lk) do w("  %-6s %5d players  %6.1fM", k, #bylg[k], median(bylg[k])) end
    table.sort(vl, function(x, y) if x.a ~= y.a then return x.a > y.a end return x.p.id < y.p.id end)
    w("")
    w("Top 30 values (name, position, age, rating, league, before -> after):")
    for k = 1, math.min(30, #vl) do
        local x = vl[k]
        w("  %-28s %-4s %2d  %2d  %-5s %7.1fM -> %7.1fM%s", x.p.name or "?", x.p.pos, x.p.age, x.p.ovr, x.r.lg, x.b, x.a, x.r.frozen and "  (game)" or "")
    end
    table.sort(vl, function(x, y)
        local dx, dy = math.abs(x.a - x.b), math.abs(y.a - y.b)
        if dx ~= dy then return dx > dy end return x.p.id < y.p.id end)
    w("")
    w("Biggest 30 value moves:")
    for k = 1, math.min(30, #vl) do
        local x = vl[k]
        w("  %-28s %-4s %2d  %2d  %-5s %7.1fM -> %7.1fM", x.p.name or "?", x.p.pos, x.p.age, x.p.ovr, x.r.lg, x.b, x.a)
    end
    -- every player
    w("")
    w("== EVERY PLAYER ==")
    w("id|name|club|pos|age|rating before|rating after|potential|potential from regens|share of games|form points|peak age|decline age|value before|value after|priced by game|floor")
    table.sort(players, function(x, y) return x.id < y.id end)
    for _, p in ipairs(players) do
        local r, v = rrows[p.id], vrows[p.id]
        local e = nb[p.id]
        w("%d|%s|%s|%s|%d|%s|%d|%d|%d|%s|%s|%s|%s|%.2f|%.2f|%d|%d", p.id, p.name or "", p.club and (world.team_name[p.club] or tostring(p.club)) or "free",
            p.pos, p.age, r and tostring(r.before) or "", p.ovr, e and e.pot or 0, e and e.src or 0,
            r and r.share and string.format("%.2f", r.share) or "", r and r.form and string.format("%.2f", r.form) or "",
            r and tostring(r.pk) or "", r and tostring(r.dk) or "", m(v and v.before), m(v and v.after),
            v and v.frozen and 1 or 0, v and v.floored and 1 or 0)
    end
    rewrite(string.format("%smodules\\fl27_ai_season_report_%s_%d.txt", sider_dir, X.ftag(human_id), season), function(f)
        f:write(table.concat(out, "\n"), "\n")
    end)
    journal("ai_transfers: season report written: fl27_ai_season_report_%s_%d.txt", X.ftag(human_id), season)
end

-- ---------------------------------------------------------------------------------------------
-- season-end ratings, live side

-- playing records of a season: modules\fl27_ai_stats_<your club id>_<season>.txt
--   "matches|n", then "g|club identity|games" and "p|player id|starts|rated games|rating sum x10"
function X.stats_path(human_id, season) return string.format("%smodules\\fl27_ai_stats_%s_%d.txt", sider_dir, X.ftag(human_id), season) end

function X.load_stats(human_id, season)
    local f = open_read(X.stats_path(human_id, season))
    if not f then return nil end
    local st = { starts = {}, rsum = {}, rated = {}, games = {}, matches = tonumber((f:read("*l") or ""):match("^matches|(%d+)")) or 0 }
    for line in f:lines() do
        local kind, a, b, c, d = line:match("^(%a)|(%d+)|(%d+)|?(%d*)|?(%d*)$")
        if kind == "g" then st.games[tonumber(a)] = tonumber(b)
        elseif kind == "p" then
            a = tonumber(a)
            st.starts[a], st.rated[a], st.rsum[a] = tonumber(b), tonumber(c) or 0, tonumber(d) or 0
        end
    end
    f:close()
    return st
end

-- the match records' place comes with the layout (X.LAYOUTS: rec_from, rec_to)

-- reads every match record of the running season and saves the totals. Runs daily in the last
-- weeks of a season: the game clears most records at the season change.
function X.capture_stats(cx, human_id, season, yield)
    local team_raw, nt, rec, np = copy_tables(cx)
    local id_of_slot, is_club = {}, {}
    for i = 0, np - 1 do
        local r = rec(i)
        local pid = u32s(r, 0x30)
        if pid ~= 0 and X.slot_ok(u16s(r, 0x2C), i) then
            id_of_slot[i] = pid
            -- v110: match entries carry the player key (record +0x2C dword), not always the slot
            local key = u32s(r, 0x2C)
            if key ~= i and key >= np then id_of_slot[key] = pid end
            local club = u32s(r, 0x12C)
            if club ~= 0xFFFFFFFF then is_club[club] = true end
        end
        if yield and i % 4000 == 0 then yield() end
    end
    local parts, CH = {}, 0x100000
    local L = X.layout
    for off = L.rec_from, L.rec_to - 1, CH do
        local chunk = rd(cx + off, math.min(CH, L.rec_to - off))
        if not chunk then return end
        parts[#parts + 1] = chunk
    end
    local st = X.collect_stats(table.concat(parts), id_of_slot, is_club, yield)
    -- never replace a fuller capture of the same season (the records thin out at the season change)
    local old = X.load_stats(human_id, season)
    if st.matches < 200 or (old and old.matches > st.matches) then return end
    rewrite(X.stats_path(human_id, season), function(f)
        f:write(string.format("matches|%d\n", st.matches))
        for ident, g in pairs(st.games) do f:write(string.format("g|%d|%d\n", ident, g)) end
        for pid, n in pairs(st.starts) do
            f:write(string.format("p|%d|%d|%d|%d\n", pid, n, st.rated[pid] or 0, st.rsum[pid] or 0))
        end
    end)
    state.stats_matches = st.matches
end

-- once a season, the day after the season change and before the value update: set each player's
-- rating to last season's rating plus what he earned. Your own club is left alone.
function X.season_ratings(cx, human_id, season, yield)
    local base, done = load_values(human_id)
    if not base then return end
    local stats = X.load_stats(human_id, season - 1)
    if not stats then
        journal("ai_transfers: ratings: no playing records were saved for season %d, ratings are left to the game this time", season - 1)
        return
    end
    local _, _, rec, np = copy_tables(cx)
    local salt = career_salt(human_id)
    local seed = uns(bxor(tobit(window_seed("ratings-" .. season)), tobit(salt)))
    X.train_in, X.train_paid = nil, nil
    if CFG.ratings.your_club then X.train_in, X.train_paid = X.load_training(human_id, season - 1) end
    local changes, count, rows = X.rate_players(rec, np, base, stats, state.human, seed, salt, yield, done)
    state.season_rows = { season = season - 1, rows = rows }
    X.save_changes(human_id, season - 1, rows)
    X.save_review(human_id, season - 1, rows)
    local written = 0
    for _, c in ipairs(changes) do
        local a = cx + c.slot * PLAYER_STRIDE
        if u32(a + 0x30) == c.pid then
            X.touch(c.pid, "rating")
            X.poke(a, c.head)
            written = written + 1
        end
    end
    -- keeps each player's potential, and drops the players the game brought back as youngsters
    if count.up + count.down + count.same + count.skipped + count.reborn > 0 then save_values(human_id, done, base) end
    journal("ai_transfers: season %d ratings from %d matches: %d players up, %d down, %d unchanged on last season "
        .. "(%d records written, %d returning youngsters left to the game)",
        season - 1, stats.matches, count.up, count.down, count.same, written, count.reborn)
end

-- command "rate|<player id>|<rating>": set one player's overall now (a test of the ability write)
function X.rate_one(pid, target)
    local cx = find_context()
    if not cx then journal("ai_transfers: rate, no ML loaded") return end
    local slot = live_index(cx).slot_of[pid]
    if not slot then journal("ai_transfers: rate, no player with id %d", pid) return end
    local a = cx + slot * PLAYER_STRIDE
    local r = rd(a, PLAYER_STRIDE)
    local ab = r and X.read_abilities(r)
    local pi = r and bits(r, 0x07, 4, 4) + 1
    if not ab or pi > 13 then journal("ai_transfers: rate, player %d cannot be read", pid) return end
    local wf = bits(r, 0x22, 4, 2) + 1
    local now = overall(ab, pi, wf)
    local nab, reached = retarget(ab, pi, wf, clamp(target, 40, 99))
    X.poke(a, X.pack_abilities(r, nab))
    local moved = {}
    for k = 1, 25 do if nab[k] ~= ab[k] then moved[#moved + 1] = string.format("%s %d>%d", ABIL[k][1], ab[k], nab[k]) end end
    journal("ai_transfers: rate %s (%s): %d -> %d. %s", r:sub(0x39, 0x39 + 45):match("^[^%z]*"), POS[pi], now, reached,
        table.concat(moved, ", "))
end

-- test log (test_log = yes): a daily diff of the player table, see CFG.test_log
function X.test_day(cx, human_id, y, mo, d)
    local team_raw, nt, rec, np = copy_tables(cx)
    local tname = {}
    for i = 0, (nt or 0) - 1 do
        local ident = u32s(team_raw, i * TEAM_STRIDE)
        if ident >= 16384 then tname[floor(ident / 16384)] = team_raw:sub(i * TEAM_STRIDE + 5, i * TEAM_STRIDE + 68):match("^[^%z]*") end
    end
    local function club(c) local t = floor(c / 16384) return c == 0xFFFFFFFF and "free" or (tname[t] or tostring(t)) end
    local now, seen = {}, {}
    for i = 0, np - 1 do
        local r = rec(i)
        local pid = u32s(r, 0x30)
        if pid ~= 0 and X.slot_ok(u16s(r, 0x2C), i) and not seen[pid] then
            seen[pid] = true
            local pi = bits(r, 0x07, 4, 4) + 1
            local ab = pi <= 13 and X.read_abilities(r)
            now[pid] = { ovr = ab and overall(ab, pi, bits(r, 0x22, 4, 2) + 1) or 0, age = bits(r, 0x1C, 0, 6),
                         club = u32s(r, 0x12C), units = u32s(r, 0x174), name = r:sub(0x39, 0x39 + 45):match("^[^%z]*") or "",
                         pos = POS[pi] or "?" }
        end
    end
    local path = string.format("%smodules\\fl27_ai_test_%s.log", sider_dir, X.ftag(human_id))
    local f = io.open(path, "a")
    if not f then return end
    local function w(fmt, ...) f:write(os.date("%Y-%m-%d %H:%M:%S "), string.format("%04d-%02d-%02d ", y, mo, d), string.format(fmt, ...), "\n") end
    local prev, mine = X.test_snap, X.touched or {}
    local watch = {}
    for _, id in ipairs(CFG.test_watch) do watch[tonumber(id) or -1] = true end
    local function desc(p) return string.format("%s (%s, %d, %d, %.2fM, %s)", p.name, p.pos, p.age, p.ovr, p.units / 10000, club(p.club)) end
    if not prev then
        local n, b = 0, { 0, 0, 0, 0 }
        for _, p in pairs(now) do
            n = n + 1
            if p.ovr >= 75 then b[1] = b[1] + 1 end
            if p.ovr >= 80 then b[2] = b[2] + 1 end
            if p.ovr >= 85 then b[3] = b[3] + 1 end
            if p.ovr >= 80 and p.age <= 21 then b[4] = b[4] + 1 end
        end
        w("TEST LOG START: transfer module %s, your club %d, %d players; rated 75+ %d, 80+ %d, 85+ %d; 21 and under rated 80+ %d",
            X.VERSION, human_id, n, b[1], b[2], b[3], b[4])
        local R = CFG.ratings
        w("settings: ratings %s (peak %d-%d, close %.2f, elite %.2f, prodigy %.2f/%d, ceiling shift %.2f from %d, regen fix %.1f, max %d/%d prodigy %d), values %s (pull %.2f, %.2f-%.2fx, floor spread %.2f, low chance %.2f), potential overrides %d",
            tostring(R.enabled), R.peak_min, R.peak_max, R.close_by_peak, R.elite_boost, R.prodigy_boost, R.prodigy_potential,
            R.ceiling_top_shift, R.ceiling_top_from, R.potential_fix_regen, R.max_up, R.max_down, R.prodigy_max_up,
            CFG.revalue, CFG.revalue_pull, CFG.revalue_min_ratio, CFG.revalue_max_ratio, CFG.value_floor_spread,
            CFG.value_floor_low_chance, (function() local k = 0 for _ in pairs(CFG.potential_override) do k = k + 1 end return k end)())
    else
        local c = { up = { 0, 0 }, down = { 0, 0 }, value = { 0, 0 }, club = { 0, 0 }, name = 0, age = 0, new = 0, gone = 0 }
        local ex = { rating = {}, value = {}, club = {}, name = {}, age = {} }
        local function add(kind, s) if #ex[kind] < 12 then ex[kind][#ex[kind] + 1] = s end end
        for pid, p in pairs(now) do
            local q = prev[pid]
            if not q then c.new = c.new + 1
            else
                local by = mine[pid] and 1 or 2
                if p.ovr > q.ovr then c.up[by] = c.up[by] + 1 elseif p.ovr < q.ovr then c.down[by] = c.down[by] + 1 end
                if p.ovr ~= q.ovr and by == 2 then add("rating", string.format("%s %d->%d", desc(p), q.ovr, p.ovr)) end
                if p.units ~= q.units then
                    c.value[by] = c.value[by] + 1
                    if by == 2 then add("value", string.format("%s %.2fM->%.2fM", desc(p), q.units / 10000, p.units / 10000)) end
                end
                if p.club ~= q.club then
                    c.club[by] = c.club[by] + 1
                    if by == 2 then add("club", string.format("%s: %s -> %s", desc(p), club(q.club), club(p.club))) end
                end
                if p.name ~= q.name then c.name = c.name + 1 add("name", string.format("%d: %s -> %s", pid, q.name, p.name)) end
                if p.age ~= q.age then c.age = c.age + 1 if p.age < q.age then add("age", string.format("%s age %d->%d", desc(p), q.age, p.age)) end end
                if watch[pid] and (p.ovr ~= q.ovr or p.units ~= q.units or p.club ~= q.club or p.name ~= q.name or p.age ~= q.age) then
                    w("WATCH %d %s (was %s, %d, %.2fM, %s)%s", pid, desc(p), q.name, q.ovr, q.units / 10000, club(q.club),
                        mine[pid] and (" by this module: " .. mine[pid]) or "")
                end
            end
        end
        for pid in pairs(prev) do if not now[pid] then c.gone = c.gone + 1 end end
        w("day: ratings up %d / down %d by this module, up %d / down %d by others; values %d by this module, %d by others; clubs %d by this module, %d by others; names changed %d; ages changed %d; ids new %d, gone %d",
            c.up[1], c.down[1], c.up[2], c.down[2], c.value[1], c.value[2], c.club[1], c.club[2], c.name, c.age, c.new, c.gone)
        for _, kind in ipairs({ "rating", "value", "club", "name", "age" }) do
            for _, s in ipairs(ex[kind]) do w("  other %s: %s", kind, s) end
        end
    end
    for pid in pairs(watch) do
        if now[pid] and not prev then w("WATCH %d %s", pid, desc(now[pid])) end
    end
    -- the regen module's files for the save last played
    local kf = open_read(sider_dir .. "modules\\fl27_regens_career.txt")
    local key = kf and (kf:read("*l") or ""):match("^%s*(.-)%s*$")
    if kf then kf:close() end
    local lines = 0
    local nf = key and key ~= "" and open_read(string.format("%smodules\\fl27_regens_regennames_%s.txt", sider_dir, key))
    if nf then for _ in nf:lines() do lines = lines + 1 end nf:close() end
    if key ~= X.test_regen_key or lines ~= X.test_regen_lines then
        w("regen module: career key %s, %d regens in its names file", tostring(key), lines)
        X.test_regen_key, X.test_regen_lines = key, lines
    end
    f:close()
    X.test_snap, X.touched = now, {}
end

local function begin_planning(cx, y, mo, d, human_id, wname, key, end_day)
    local nt, np = u32(cx + OFF_TEAM_COUNT), u32(cx + OFF_PLAYER_COUNT)
    local team_raw = rd(cx + OFF_TEAMS, nt * TEAM_STRIDE)
    -- copy the player table once so the plan sees one consistent moment
    local parts, step = {}, 2000
    for i0 = 0, np - 1, step do
        local n = math.min(step, np - i0)
        parts[#parts + 1] = rd(cx + i0 * PLAYER_STRIDE, n * PLAYER_STRIDE)
    end
    local player_raw = table.concat(parts)
    local function rec(i) return player_raw:sub(i * PLAYER_STRIDE + 1, (i + 1) * PLAYER_STRIDE) end
    local seed = uns(bxor(tobit(window_seed(key)), tobit(career_salt(human_id))))
    local path = plan_path(human_id, key)
    local t0 = os.clock()
    local function work(yield)
        -- tiers as moved in earlier summers (the ini lists until the first move)
        local tstate = CFG.tier_moves and load_tiers(human_id) or {}
        CFG.tier_override = {}
        for id, e in pairs(tstate) do CFG.tier_override[id] = e.tier end
        backup_log(history_path(human_id))
        backup_log(loans_path(human_id))
        local world = build_world(team_raw, nt, rec, np, yield)
        local moves
        world.recent, moves = read_history(human_id, day_number(y, mo, d))
        world.window_key = key
        world.career_salt = career_salt(human_id)
        -- last season's final tables feed club wealth (summer only; none in a career's first summer)
        if wname == "summer" then
            local last = load_table(human_id, y - 1)
            if last then world.league_term = league_terms(world, last) end
        end
        attach_loans(world, load_loans(human_id))
        local ledger = load_ledger(human_id)
        world.finance = prepare_finance(ledger, moves, wname, key)
        for k, p in ipairs(world.players) do p.idx_hint = k end
        local rows, marquee, states = plan_window(world, human_id, wname, seed, yield)
        for _, st in ipairs(states) do
            ledger[st.buyer.id] = { wealth = st.wealth, start = st.start_budget, key = key, carry = st.carry, nets = st.nets }
        end
        save_ledger(human_id, ledger)
        -- each summer: tier review (moves apply from the next window)
        if CFG.tier_moves and wname == "summer" then
            local nt2, moved = tier_review(world, human_id, tstate, function(c) return ledger[c.id] and ledger[c.id].wealth end)
            save_tiers(human_id, nt2)
            for _, m in ipairs(moved) do journal("ai_transfers: %s moves from %s to %s tier", m.c.name, m.from, m.to) end
        end
        -- the clubs this mod runs: the game's own transfers for them are stopped from now on
        if CFG.block_game then
            local ids = {}
            for _, c in ipairs(world.club_list) do
                if c.tier ~= "standard" and c.id ~= human_id and not CFG.excluded[c.id] then ids[#ids + 1] = c.id end
            end
            save_block(human_id, ids)
            filter_set(state.human, ids)
            journal("ai_transfers: the game's own transfers are stopped for %d clubs", #ids)
        end
        save_plan(path, day_number(y, mo, d), end_day, seed, rows, marquee)
        journal("ai_transfers: plan for %s ready, %d moves (big-money moves %d), %.1fs", key, #rows, marquee, os.clock() - t0)
        state.plan = load_plan(path)
    end
    if coroutine and coroutine.create then
        state.planner = coroutine.create(function() work(coroutine.yield) end)
        journal("ai_transfers: planning %s in the background", key)
    else
        work(nil)
    end
end

local function queue_due_moves(cx, y, mo, d)
    local plan = state.plan
    if not plan or paused or state.plan_only then return end
    local today = day_number(y, mo, d)
    -- spread the plan over the window (2 a day at least), leaving the last two days spare
    local elapsed = today - plan.start + 1
    local span = math.max(1, plan.finish - plan.start - 1)
    local due = math.min(#plan.rows, math.max(CFG.rows_per_day * elapsed, math.ceil(#plan.rows * elapsed / span)))
    if due <= 0 then return end
    if not state.index then state.index = live_index(cx) end
    local ix = state.index
    local human_id = floor(state.human / 16384)
    local queued = 0
    state.more = false
    -- catch up on skipped days, 10 at a time; the rest are picked up as soon as these are done
    for i = 1, due do
        if queued >= 10 then state.more = true break end
        local r = plan.rows[i]
        local slot = ix.slot_of[r.pid]
        -- club 0 = no club (free agent): the game stores 0xFFFFFFFF
        local src = r.seller == 0 and NO_CLUB or ix.ident_of[r.seller]
        local dst = r.buyer == 0 and NO_CLUB or ix.ident_of[r.buyer]
        if not state.tried[i] and not (state.held and state.held[i] == today) and slot and src and dst
                and r.buyer ~= human_id and r.seller ~= human_id and not X.uloan_of(human_id, r.pid) then
            local club = u32(cx + slot * PLAYER_STRIDE + PLAYER_CLUB)
            -- still at the seller: due. At the buyer: done (maybe by an earlier session). Elsewhere: skip.
            if club == src then
                state.queue[#state.queue + 1] = { row = i, r = r, slot = slot, src = src, dst = dst, day = today }
                state.tried[i] = true
                queued = queued + 1
            end
        end
    end
end

-- live squad sizes of two clubs, read from the player table
local function live_sizes(cx, a, b)
    local np = u32(cx + OFF_PLAYER_COUNT) or 0
    local na, nb, step = 0, 0, 2000
    for i0 = 0, np - 1, step do
        local n = math.min(step, np - i0)
        local s = rd(cx + i0 * PLAYER_STRIDE, n * PLAYER_STRIDE)
        if s then
            for k = 0, n - 1 do
                local c = u32s(s, k * PLAYER_STRIDE + PLAYER_CLUB)
                if c == a then na = na + 1 elseif c == b then nb = nb + 1 end
            end
        end
    end
    return na, nb
end

-- Deals in progress. For every open (or recent) negotiation and every bid the game keeps a small
-- record somewhere in its memory: selling club, player slot, player id, the fee twice, FFFF0000 and
-- 24 empty bytes. The address changes every session, so the records are found by their shape and
-- checked against the player table (that slot holds that player, at that club).
function X.scan_deals(cx, yield)
    local deals, seen = {}, {}
    if not ffi.C.FL27AI_VirtualQuery then return deals, 0 end
    local np = u32(cx + OFF_PLAYER_COUNT) or 0
    local function keep(h)
        local s = X.read_safe(h - 0x14, 0x14)
        if not s or #s < 0x14 then return false end
        local seller, slot, pid, fee = u32s(s, 0), u32s(s, 4), u32s(s, 8), u32s(s, 12)
        if fee ~= u32s(s, 16) or slot >= np or pid == 0 or seen[pid] then return false end
        local a = cx + slot * PLAYER_STRIDE
        if u32(a + 0x30) ~= pid or u32(a + PLAYER_CLUB) ~= seller then return false end
        seen[pid] = true
        deals[#deals + 1] = { seller = seller, slot = slot, pid = pid, fee = fee }
        return false
    end
    local _, scanned = X.find_pat("\255\255\0\0" .. string.rep("\0", 24), yield, CFG.deals_from, keep, CFG.deals_to)
    return deals, scanned
end

-- The game's mail list (v115): 128 entries of 0x50 bytes. +0 mail kind (0xFF = empty), +8 u32 type,
-- +0x18 a club field, +0x24 player slot, +0x28 player id. A transfer offer mail (kind 27, type 3) holds
-- the buying club there (findings 21). Stock and Carabao Cup worlds at +0x181ED6C (seen in a dump);
-- the GigaPack world at +0x42EB4EC (the same shift as the budget field, not yet seen in a dump).
X.MAIL_LIST = { ["Mod Studio caps (GigaPack world)"] = 0x42EB4EC, ["Carabao Cup"] = 0x181ED6C, ["stock FL27"] = 0x181ED6C }
function X.offer_buyers(cx)
    local at = X.layout and X.MAIL_LIST[X.layout.name]
    local s = at and X.read_safe(cx + at, 128 * 0x50)
    local buyers = {}
    if not s or #s < 128 * 0x50 then return buyers end
    local np = u32(cx + OFF_PLAYER_COUNT) or 0
    for i = 0, 127 do
        local o = i * 0x50
        if s:byte(o + 1) ~= 0xFF and u32s(s, o + 8) == 3 then
            local club, slot, pid = u32s(s, o + 0x18), u32s(s, o + 0x24), u32s(s, o + 0x28)
            if slot < np and pid ~= 0 and u32(cx + slot * PLAYER_STRIDE + 0x30) == pid and club ~= 0xFFFFFFFF then
                buyers[pid] = club
            end
        end
    end
    return buyers
end

-- incoming_offers() (v115, for TA): the game's offers for your players that it still holds:
-- { { player_id, name, fee (EUR), club_id, club } }, club nil when its mail is not found. One search of
-- the game's memory (3 to 4 s): call it once a day at most. A deal record stays after the offer is
-- answered, so an offer you already turned down can still be listed.
function X.incoming_offers()
    local cx = find_context()
    if not cx or not state.human then return nil, "no Master League loaded" end
    local deals = X.scan_deals(cx, nil)
    local buyers = X.offer_buyers(cx)
    local out = {}
    for _, dl in ipairs(deals) do
        if dl.seller == state.human then
            local club = buyers[dl.pid]
            local r = X.read_safe(cx + dl.slot * PLAYER_STRIDE + 0x38, 46)
            out[#out + 1] = { player_id = dl.pid, name = r and r:match("^[^%z]*") or "?", fee = dl.fee * 100,
                club_id = club and floor(club / 16384) or nil, club = club and X.team_name(cx, club) or nil }
        end
    end
    return out
end

-- how many more days your talks hold this player: modules\fl27_ai_talks_<your club id>.txt,
-- "player|first day seen|days held". Talks first seen more than 30 days ago count as new talks.
function X.talks_wait(human_id, pid, today)
    local path = string.format("%smodules\\fl27_ai_talks_%s.txt", sider_dir, X.ftag(human_id))
    local first, hold
    local f = open_read(path)
    if f then
        for line in f:lines() do
            local p, d, h = line:match("^(%d+)|(%-?%d+)|(%d+)$")
            if tonumber(p) == pid then first, hold = tonumber(d), tonumber(h) end
        end
        f:close()
    end
    if not first or today - first > 30 then
        first, hold = today, 1 + floor(unit(today, 0x54414C4B, pid) * CFG.talks_hold_max)
        f = io.open(path, "a")
        if f then f:write(string.format("%d|%d|%d\n", pid, first, hold)) f:close() end
    end
    return first + hold - today
end

local function run_queue(cx)
    -- once a day, before the first move: look for your negotiations
    if CFG.talks_hold_max > 0 and not state.busy and state.queue[1]
            and (not state.deals or state.deals.day ~= state.queue[1].day) then
        local t0 = os.clock and os.clock() or 0
        local deals, scanned = X.scan_deals(cx, nil)
        state.deals = { day = state.queue[1].day, list = deals }
        if #deals > 0 then
            journal("ai_transfers: %d deals in progress found (%d MB read, %.1f s)", #deals, floor(scanned / 1048576),
                (os.clock and os.clock() or 0) - t0)
        end
    end
    if state.busy then
        local st = rd(cave + OFF_STATE, 1)
        if st ~= "\3" then return end
        local b = state.busy
        local club = u32(cx + b.slot * PLAYER_STRIDE + PLAYER_CLUB)
        memory.write(cave + OFF_STATE, "\0")
        state.busy = nil
        if club == b.dst then
            local human_id = floor(state.human / 16384)
            -- his salary at the new club (the player id is rechecked before writing)
            if b.r.salary and b.r.salary > 0 and b.r.salary < 400000000 then
                local pa = cx + b.slot * PLAYER_STRIDE
                if u32(pa + 0x30) == b.r.pid then X.poke(pa + 0x15C, memory.pack("u32", b.r.salary)) end
            end
            local kind = b.r.kind or "transfer"
            if kind == "loan" then
                log_loan(human_id, string.format("loan|%d|%d|%d|%s|%s", b.r.pid, b.r.seller, b.r.buyer, state.key or "?", b.r.back or ""))
            elseif kind == "return" then
                log_loan(human_id, string.format("back|%d|%s", b.r.pid, state.key or "?"))
            else
                X.hist_append(human_id, string.format("%d|%d|%d|%d|%.2f|%s|a%d", b.r.pid, b.day or 0, b.r.buyer, b.r.seller, b.r.fee, state.key or "?", b.r.age or 0))
                -- a fee above his value lifts his value towards the fee
                local pa = cx + b.slot * PLAYER_STRIDE
                local now, want = u32(pa + 0x174), floor((b.r.fee or 0) * 10000 * CFG.value_after_fee + 0.5)
                if CFG.value_after_fee > 0 and now and want > now and want < 4000000000 and u32(pa + 0x30) == b.r.pid then
                    X.set_value(pa, want, b.r.age, b.r.ovr)
                    journal("ai_transfers: %s value %.1fM -> %.1fM after a %.1fM fee", b.r.name, now / 10000, want / 10000, b.r.fee)
                end
            end
            X.touch(b.r.pid, "club")
            X.session_moves = (X.session_moves or 0) + 1
            X.last_move = string.format("%s: %s -> %s", b.r.name, b.r.seller_name, b.r.buyer_name)
            journal("ai_transfers: #%d %s %s (%s, %d, %d) %s -> %s", b.row, kind, b.r.name, b.r.pos, b.r.age, b.r.ovr, b.r.seller_name, b.r.buyer_name)
        else
            journal("ai_transfers: #%d %s did not land at %s (club now 0x%08X)", b.row, b.r.name, b.r.buyer_name, club or 0)
        end
        return
    end
    local job = table.remove(state.queue, 1)
    if not job then return end
    if rd(cave + OFF_STATE, 1) ~= "\0" then return end
    local key = rd(cx + job.slot * PLAYER_STRIDE + 0x2C, 8)
    if not key or memory.unpack("u32", key:sub(5, 8)) ~= job.r.pid then return end
    if u32(cx + job.slot * PLAYER_STRIDE + PLAYER_CLUB) ~= job.src then return end
    -- the game refuses a 41st player, and sellers keep their minimum (no squad on the free side;
    -- loan returns may take a seller under its minimum, the player was never really theirs)
    local kind = job.r.kind or "transfer"
    -- your talks for this player hold him for a while; after that the move goes ahead
    if state.deals and job.src ~= NO_CLUB and kind ~= "return" then
        for _, dl in ipairs(state.deals.list) do
            if dl.pid == job.r.pid and dl.seller == job.src and dl.seller ~= state.human then
                local wait = X.talks_wait(floor(state.human / 16384), job.r.pid, job.day)
                if wait > 0 then
                    state.held = state.held or {}
                    state.held[job.row], state.tried[job.row] = job.day, nil
                    journal("ai_transfers: #%d %s held, you are in talks for him (%d more days)", job.row, job.r.name, wait)
                    return
                end
                journal("ai_transfers: #%d %s: %s move in over your talks", job.row, job.r.name, job.r.buyer_name)
                break
            end
        end
    end
    local buyer_n, seller_n = live_sizes(cx, job.dst, job.src)
    local full = job.dst ~= NO_CLUB and buyer_n >= CFG.max_squad
    local thin = job.src ~= NO_CLUB and kind ~= "return" and seller_n - 1 < CFG.min_remaining_squad
    if full or thin then
        journal("ai_transfers: #%d %s skipped, squad sizes %s %d / %s %d", job.row, job.r.name,
            job.r.buyer_name, buyer_n, job.r.seller_name, seller_n)
        return
    end
    local rec = memory.pack("u32", 0) .. key .. memory.pack("u32", job.dst) .. memory.pack("u32", job.src)
        .. string.rep("\0", 12) .. memory.pack("u64", cave + OFF_FAKE_REF) .. string.rep("\0", 8)
    memory.write(cave + OFF_RECORD, rec)
    -- which steps run: a free agent has no club to leave, a released player no club to join
    local rel = (job.src == NO_CLUB) and (cave + OFF_RET) or (base + RVA_RELEASE)
    local fin = (job.dst == NO_CLUB) and (cave + OFF_RET) or (base + RVA_FINALIZE)
    memory.write(cave + SLOT_RELEASE, memory.pack("u64", rel))
    memory.write(cave + SLOT_FINAL, memory.pack("u64", fin))
    memory.write(cave + OFF_STATE, "\1")
    state.busy = job
end

local function status()
    local p = state.plan
    journal("ai_transfers: status ML data at %X", find_context() or 0)
    journal("ai_transfers: status key=%s plan=%s queued=%d paused=%s plan_only=%s%s",
        tostring(state.key), p and (#p.rows .. " moves") or "none", #state.queue, tostring(paused), tostring(state.plan_only),
        state.idle and (" idle: " .. state.idle) or "")
end

-- read-only: copy the ML context (first 60 MB) to modules\fl27_dump_<tag>.bin for offline searching
local function dump_context(tag)
    local cx = find_context()
    if not cx then journal("ai_transfers: dump, no ML loaded") return end
    local f = io.open(string.format("%smodules\\fl27_dump_%s.bin", sider_dir, tag), "wb")
    if not f then return end
    local CH, bad = 0x100000, 0
    for off = 0, (X.layout and X.layout.size or 0x3C00000) - CH, CH do
        local s = rd(cx + off, CH)
        if not s then s = string.rep("\0", CH) bad = bad + 1 end
        f:write(s)
    end
    f:close()
    journal("ai_transfers: dump %s written (%d unreadable MB)", tag, bad)
end

-- main ini, then the optional advanced ini (which wins where both set something). Both files are
-- optional; problems are reported, the rest still applies.
local function read_settings(report)
    for _, name in ipairs({ "fl27_ai_transfers.ini", "fl27_ai_transfers_advanced.ini" }) do
        local n, errors = load_settings(sider_dir .. "modules\\" .. name)
        if n then
            report("ai_transfers: %d settings read from %s", n, name)
            for _, e in ipairs(errors) do report("ai_transfers: %s ignored, %s", name, e) end
        end
    end
end

local function poll_cmd()
    local path = sider_dir .. "modules\\fl27_ai_cmd.txt"
    local f = io.open(path, "r")
    if not f then return end
    local cmd = f:read("*l")
    f:close()
    if not cmd or cmd == "" then return end
    io.open(path, "w"):close()
    local word = cmd:match("^(%a+%d?)|")
    if not CFG.research and (word == "set" or word == "poke" or word == "peek" or word == "find" or word == "find2"
            or word == "ptr" or word == "rate" or word == "setclub" or cmd == "heal") then
        journal("ai_transfers: %s is a research command; switch on \"research commands\" under [General] in the ini to use it", word or cmd)
        return
    end
    if cmd == "deals" then
        -- lists the negotiations and bids found in the game's memory
        local cx = find_context()
        if not cx then journal("ai_transfers: deals, no ML loaded") return end
        local t0 = os.clock and os.clock() or 0
        local deals, scanned = X.scan_deals(cx, nil)
        local out = {}
        for _, dl in ipairs(deals) do
            out[#out + 1] = string.format("player %d seller %08X fee %d%s", dl.pid, dl.seller, dl.fee * 100,
                dl.seller == state.human and " (bid for your player)" or "")
        end
        journal("ai_transfers: deals: %d found, %d MB read, %.1f s: %s", #deals, floor(scanned / 1048576),
            (os.clock and os.clock() or 0) - t0, table.concat(out, "; "))
        return
    end
    if cmd == "pause" then paused = true elseif cmd == "resume" then paused = false; state.plan_only = false
    elseif cmd == "plan" then state.plan_only = true
    elseif cmd:match("^dump|") then dump_context(cmd:sub(6)) return
    -- v121: job offer tests without TA (offeradd|team id, offerlist)
    elseif cmd:match("^offeradd|") then
        local ok, why = X.api.add_manager_offer(tonumber(cmd:match("^offeradd|(%d+)")))
        journal("ai_transfers: offeradd: %s %s", tostring(ok), tostring(why or ""))
        return
    elseif cmd:match("^offeraccept|") or cmd == "offercancel" then
        local ok, why = X.api.answer_manager_offer(tonumber(cmd:match("^offeraccept|(%d+)")), cmd == "offercancel" and "cancel" or "accept")
        journal("ai_transfers: %s: %s %s (state %s)", cmd, tostring(ok), tostring(why or ""), tostring(X.api.make_manager_offers_state()))
        return
    elseif cmd:match("^offerone|") then
        local ok, why = X.api.make_manager_offer(tonumber(cmd:match("^offerone|(%d+)")))
        journal("ai_transfers: offerone: %s %s (state %s)", tostring(ok), tostring(why or ""), tostring(X.api.make_manager_offers_state()))
        return
    elseif cmd:match("^offermake") then
        local ok, why = X.api.make_manager_offers(tonumber(cmd:match("^offermake|(%d)")) or 0)
        journal("ai_transfers: offermake: %s %s (state %s)", tostring(ok), tostring(why or ""), tostring(X.api.make_manager_offers_state()))
        return
    elseif cmd == "offerlist" then
        local r, why = X.api.manager_offers()
        local t = {}
        for _, o in ipairs(r and r.offers or {}) do t[#t + 1] = string.format("%s (%d)", o.name, o.team_id) end
        journal("ai_transfers: offerlist: %s", r and string.format("accepted %s, date %s: %s", tostring(r.accepted), tostring(r.list_date), table.concat(t, ", ")) or tostring(why))
        return
    elseif cmd == "recscan" then X.recscan() return
    elseif cmd == "statfind" then X.statfind() return
    elseif cmd:match("^setclub|") then
        X.setclub(cmd:match("^setclub|(%w+)"))
        return
    elseif cmd:match("^procfind|") then
        local v, lab = cmd:match("^procfind|(%x+)|?([%w_]*)")
        if v then X.procfind(tonumber(v, 16), lab ~= "" and lab or v) end
        return
    elseif cmd == "freeagents" then X.free_agents_log() return
    elseif cmd:match("^selltest|") or cmd:match("^selldry|") then
        -- selltest|<player id>|<club id>|<fee euros>
        local p, c, fe = cmd:match("^%a+|(%d+)|(%d+)|(%d+)")
        local ok, why = X.api.sell_from_user(tonumber(p), tonumber(c), tonumber(fe), cmd:match("^selldry") ~= nil)
        journal("ai_transfers: %s: %s %s", cmd, tostring(ok), type(why) == "table" and why.summary or tostring(why))
        return
    elseif cmd:match("^loanouttest|") or cmd:match("^loanoutdry|") then
        -- loanouttest|<player id>|<club id>|<their wage share %>|<fee euros>
        local p, c, sh, fe = cmd:match("^%a+|(%d+)|(%d+)|(%d+)|(%d+)")
        local ok, why = X.api.loan_from_user(tonumber(p), tonumber(c), tonumber(sh), tonumber(fe), cmd:match("^loanoutdry") ~= nil)
        journal("ai_transfers: %s: %s %s", cmd, tostring(ok), type(why) == "table" and why.summary or tostring(why))
        return
    elseif cmd:match("^loanintest|") or cmd:match("^loanindry|") then
        -- loanintest|<player id>|<fee euros>|<our wage share %>
        local p, fe, sh = cmd:match("^%a+|(%d+)|(%d+)|(%d+)")
        local ok, why = X.api.loan_to_user(tonumber(p), tonumber(fe), tonumber(sh), cmd:match("^loanindry") ~= nil)
        journal("ai_transfers: %s: %s %s", cmd, tostring(ok), type(why) == "table" and why.summary or tostring(why))
        return
    elseif cmd == "loans" then
        for _, l in ipairs(X.api.loans() or {}) do
            journal("ai_transfers: loans: %s %s (%d), club %d, share %d%%, returns %s, our wages %d a year", l.direction, l.name, l.player_id,
                l.club_id, l.wage_share_pct, l.returns, l.our_wage_cost_year)
        end
        journal("ai_transfers: loans: wage charge %d (x100 EUR a year)", X.api.loan_wage_charge())
        return
    elseif cmd == "fixturestest" then
        local fx = X.api.fixtures(3)
        for _, r in ipairs(fx and fx.last or {}) do
            local sc = {}
            for _, g in ipairs(r.scorers or {}) do sc[#sc + 1] = string.format("%s %s x%d", g.side, tostring(g.name), g.goals) end
            journal("ai_transfers: fixturestest: %s %s %s %s: %s", r.date, r.home, tostring(r.score), r.away, table.concat(sc, ", "))
        end
        return
    elseif cmd:match("^buytest|") or cmd:match("^buydry|") then
        -- buytest|<player id>|<fee euros>|<wage a week>|<years>
        local p, fe, w, yr = cmd:match("^%a+|(%d+)|(%d+)|(%d+)|(%d+)")
        local ok, why = X.api.buy_to_user(tonumber(p), tonumber(fe), tonumber(w), tonumber(yr), cmd:match("^buydry") ~= nil)
        journal("ai_transfers: %s: %s %s", cmd, tostring(ok), type(why) == "table" and string.format("%s from %s, fee %d, to %s, budget after %d",
            why.name, why.seller, why.fee, why.contract_end, why.budget_after) or tostring(why))
        return
    elseif cmd:match("^contracttest|") or cmd:match("^contractdry|") then
        local p, w, yr = cmd:match("^%a+|(%d+)|(%d+)|(%d+)")
        local ok, why = X.api.set_contract(tonumber(p), tonumber(w), tonumber(yr), cmd:match("^contractdry") ~= nil)
        journal("ai_transfers: %s: %s %s", cmd, tostring(ok), type(why) == "table" and string.format("%s to %s, %d a year (was %d)",
            why.name, why.contract_end, why.salary_year, why.salary_year_before) or tostring(why))
        return
    elseif cmd:match("^numbertest|") then
        local p, nn = cmd:match("^%a+|(%d+)|(%d+)")
        local ok, why = X.api.set_squad_number(tonumber(p), tonumber(nn))
        journal("ai_transfers: %s: %s %s", cmd, tostring(ok), tostring(why))
        return
    elseif cmd:match("^bptest") then
        -- bptest|<position 0-12>|<overall or match_rating>: logs the best five (run twice: the first builds)
        local pos, rule = cmd:match("^bptest|(%d+)|?([%a_]*)")
        local rows, why = X.api.best_players(tonumber(pos) or 12, 5, rule ~= "" and rule or "overall")
        if not rows then journal("ai_transfers: bptest: %s", tostring(why)) return end
        for k, q in ipairs(rows) do
            journal("ai_transfers: bptest: %d. %s (%s, %s) ovr %d, %d games, real %s", k, q.name, q.club, q.position, q.overall, q.games_rated, tostring(q.real_rating))
        end
        return
    elseif cmd:match("^ratingtest") then
        -- ratingtest|<player id>: every match of his club this season with his entry (v112 diagnostic)
        local cx, human = X.api_human()
        local pid = tonumber(cmd:match("|(%d+)"))
        local slot = cx and pid and X.pid_slot(cx, pid)
        if not slot then journal("ai_transfers: ratingtest: unknown player") return end
        local club = u32(cx + slot * PLAYER_STRIDE + PLAYER_CLUB)
        local m = X.blocks(cx)
        if not m then journal("ai_transfers: ratingtest: match records not mapped yet") return end
        local n, rated, real = 0, 0, 0
        X.each_record(cx, m, function(run) return run.clubs[club] end, function(s, q, run)
            local home, away = u32s(s, q + 36), u32s(s, q + 40)
            if (home == club or away == club) and X.played(s, q) then
                local b = q + 52 + (home == club and 0 or 1) * 272
                local pl = X.user_played(s, q)
                for i = 0, 16 do
                    local e = b + i * 16
                    if u32s(s, e + 4) == pid then
                        local a = u32s(s, e + 12)
                        local r = floor(a / 128) % 128
                        n = n + 1
                        local rr = (r >= 30 and r <= 100) and X.real_rating(r / 10, pl) or nil
                        if rr then rated, real = rated + 1, real + rr end
                        journal("ai_transfers: ratingtest %d: %04d-%02d-%02d comp %d rec %d %s idx %d key %08X raw %08X mins %d rating %d played_by_you %s real %s",
                            pid, u16s(s, q + 24), s:byte(q + 27), s:byte(q + 28), run.comp, run.from + q / X.REC_SIZE,
                            home == club and "home" or "away", i, u32s(s, e), a, a % 128, r, tostring(pl), tostring(rr))
                    end
                end
            end
        end)
        journal("ai_transfers: ratingtest %d: %d entries, %d rated, real average %s", pid, n, rated, rated > 0 and string.format("%.2f", real / rated) or "-")
        -- v114: the cached club_matches entry itself, then a fresh rebuild of it
        local function dump(tag)
            local cm = X.club_matches(cx, club)
            local e = cm and cm.t[pid]
            local l, ls = cm and cm.rl[pid] or {}, 0
            for _, x in ipairs(l) do ls = ls + x[2] end
            journal("ai_transfers: ratingtest %d: %s cache day %s today %s | apps %s rated %s rsum %s real %s rsim %s | rl %d entries sum %d",
                pid, tag, tostring(cm and cm.day), tostring(X.api_day(cx)), tostring(e and e.apps), tostring(e and e.rated),
                tostring(e and e.rsum), tostring(e and e.real), tostring(e and e.rsim), #l, ls)
        end
        dump("cached")
        X.club_cache[club] = nil
        dump("rebuilt")
        -- v113: what club() / player() hand out for him
        local c = X.api.club(floor(club / 16384))
        for _, row in ipairs((c and c.squad) or {}) do
            if row.player_id == pid then
                local t, l, mf = row.total or {}, row.league or {}, row.matches or {}
                journal("ai_transfers: ratingtest %d: club() total apps %s avg %s real %s | league apps %s avg %s real %s | matches apps %s rated avg %s real %s",
                    pid, tostring(t.apps), tostring(t.avg_rating), tostring(t.real_rating), tostring(l.apps), tostring(l.avg_rating),
                    tostring(l.real_rating), tostring(mf.apps), tostring(mf.avg_rating), tostring(mf.real_rating))
            end
        end
        local pp = X.api.player(pid)
        local pm = pp and pp.matches or {}
        journal("ai_transfers: ratingtest %d: player() matches apps %s avg %s real %s", pid, tostring(pm.apps), tostring(pm.avg_rating), tostring(pm.real_rating))
        return
    elseif cmd:match("^releasedry") or cmd:match("^releasetest") then
        -- releasedry|<shirt number or player id>: chosen club and cost, nothing moves; releasetest|...: does it
        local cx, human = X.api_human()
        if not human then journal("ai_transfers: release: no career loaded") return end
        local who = tonumber(cmd:match("|(%d+)"))
        for _, p in ipairs(X.squad_rows(cx, human)) do
            local num = X.squad_number(cx, human, p.pid)
            if who and (who == p.pid or who == num) then
                local res, why = X.api.release_player(p.pid, cmd:match("^releasedry") ~= nil)
                if not res then journal("ai_transfers: %s: %s: %s", cmd, p.name, tostring(why))
                else journal("ai_transfers: %s: %s -> %s, %.2fM a year off the wage ceiling until %s (%.2fM in all), ceiling after %.2fM", cmd, p.name,
                    res.club or "free agents", res.wage_charge_per_year / 1000000, res.charge_until, res.fee_paid / 1000000, res.wage_ceiling_after / 1000000) end
                return
            end
        end
        journal("ai_transfers: %s: no such player in your squad", cmd)
        return
    elseif cmd:match("^tactest") then
        -- tactest|read [preset]: your Game Plan preset in screen terms; tactest|dry|<preset>|<instruction 1-4>|<id>
        -- and tactest|write|...: set one advanced instruction through set_tactics (v105)
        local cx, human = X.api_human()
        if not human then journal("ai_transfers: tactest: no career loaded") return end
        local tid = floor(human / 16384)
        local mode, a1, a2, a3 = cmd:match("^tactest|(%a+)|?(%d*)|?(%d*)|?(%d*)")
        if mode == "read" or not mode then
            local t, err = X.api.tactics(tid)
            if not t then journal("ai_transfers: tactest: %s", tostring(err)) return end
            local pr = t.presets[tonumber(a1) or 1]
            local st, sl, ins = {}, {}, {}
            for _, d in ipairs(X.TAC_STYLE) do local v = pr.styles[d[1]] st[#st + 1] = d[1] .. "=" .. (v and v.name or "?") end
            for _, nm in ipairs(X.TAC_SLIDER) do sl[#sl + 1] = nm .. "=" .. tostring(pr.sliders[nm]) end
            for k = 1, 4 do local e = pr.instructions[k] ins[#ins + 1] = string.format("%d:id %s (+5 %s)", k, e and e.id or "?", e and e.bytes and e.bytes[6] or "?") end
            journal("ai_transfers: tactest: slot %s, main human field %08X, preset %d: %s | %s | %s", tostring(t.slot),
                u32(cx + OFF_HUMAN) or 0, tonumber(a1) or 1, table.concat(st, ", "), table.concat(sl, ", "), table.concat(ins, ", "))
        elseif mode == "dry" or mode == "write" then
            local pre, q, id = tonumber(a1), tonumber(a2), tonumber(a3)
            if not (pre and q and id) then journal("ai_transfers: tactest: use tactest|%s|<preset>|<instruction 1-4>|<id>", mode) return end
            local ok, res = X.api.set_tactics(tid, { presets = { [pre] = { instructions = { [q] = id } } } }, mode == "dry")
            local t = {}
            if ok and type(res) == "table" then for _, w in ipairs(res) do t[#t + 1] = string.format("%s %d->%d", w.field, w.old, w.new) end end
            journal("ai_transfers: tactest %s: %s %s", mode, tostring(ok), ok and table.concat(t, ", ") or tostring(res))
        end
        return
    elseif cmd:match("^v101test") then
        -- v101 test: outlook of your under-21s, league_players of your league, loans, youth record, signings
        local cx, human = X.api_human()
        if not human then journal("ai_transfers: v101test: no career loaded") return end
        for _, p in ipairs(X.squad_rows(cx, human)) do
            if p.age <= 20 then
                local o = X.api.rating_outlook(p.pid)
                if o then
                    local pt = {}
                    for k, v in pairs(o.parts) do pt[#pt + 1] = k .. " " .. v end
                    journal("ai_transfers: v101test: outlook %s (%d), base %d now %s -> %d (%+d), share %s, rated %d, q %s: %s", p.name, p.pid,
                        o.base, tostring(o.current), o.projected_rating, o.projected_change, tostring(o.playing_share), o.games_rated,
                        tostring(o.training_q), table.concat(pt, ", "))
                end
            end
        end
        local lid = memory.unpack("u16", rd(cx + OFF_TEAMS + (human % 16384) * TEAM_STRIDE + 0x2EC, 2))
        local lp = X.api.league_players(lid, 10)
        if lp then
            table.sort(lp.players, function(a, b) return (a.real_rating or 0) > (b.real_rating or 0) end)
            local top = {}
            for k = 1, math.min(3, #lp.players) do local q = lp.players[k] top[k] = string.format("%s %s %.2f", q.name or q.player_id, q.position or "?", q.real_rating or 0) end
            journal("ai_transfers: v101test: league %d: %d players with 10+ apps, %d games; best %s", lid, #lp.players, lp.games or 0, table.concat(top, "; "))
        end
        for _, l in ipairs(X.api.loans() or {}) do
            if l.direction == "out" then
                local ls = X.api.loan_stats(l.player_id)
                if ls then journal("ai_transfers: v101test: loan %s at %s: %d months, %d apps, %d goals, real %s", l.name, ls.club, #ls.months,
                    ls.total.apps, ls.total.goals, tostring(ls.total.real_rating)) end
            end
        end
        local y = X.load_youth(floor(human / 16384))
        local n = 0
        for _ in pairs(y.rows) do n = n + 1 end
        local sg = 0
        for _ in pairs(X.load_signings(floor(human / 16384)).rows) do sg = sg + 1 end
        journal("ai_transfers: v101test: youth record from season %s, %d players; %d signings on record", tostring(y.first), n, sg)
        return
    elseif cmd:match("^fittest") then
        -- fittest: list your squad (number, name, fitness, form); fittest|<shirt number or player id>|<0-100>
        local cx, human = X.api_human()
        if not human then journal("ai_transfers: fittest: no career loaded") return end
        local who, v = cmd:match("^fittest|(%d+)|(%d+)")
        for _, p in ipairs(X.squad_rows(cx, human)) do
            local n = X.squad_number(cx, human, p.pid)
            if not who then
                journal("ai_transfers: fittest: #%s %s (%d), fitness %d, form %d", tostring(n), p.name, p.pid, p.fitness, p.form)
            elseif tonumber(who) == p.pid or tonumber(who) == n then
                local ok, why = X.api.set_fitness(p.pid, tonumber(v))
                journal("ai_transfers: %s: #%s %s %s %s", cmd, tostring(n), p.name, tostring(ok), tostring(why))
                return
            end
        end
        if who then journal("ai_transfers: %s: no such player in your squad", cmd) end
        return
    elseif cmd:match("^fatest") then
        -- fatest|<position>|<max age> (both optional)
        local pos, ma = cmd:match("^fatest|?(%u*)|?(%d*)")
        local rows = X.api.free_agents({ position = pos ~= "" and pos or nil, max_age = tonumber(ma), limit = 10 }) or {}
        for _, r in ipairs(rows) do
            journal("ai_transfers: fatest: %d %s, %s, %s, age %d, value %d, wage %d", r.player_id, r.name, r.position, tostring(r.overall),
                r.age, r.market_value, r.weekly_wage)
        end
        journal("ai_transfers: fatest: %d rows", #rows)
        return
    elseif cmd:match("^signtest|") or cmd:match("^signdry|") then
        -- signtest|<player id>|<wage a week>|<years> (wage and years optional: 10000, 1)
        local p, w, yr = cmd:match("^%a+|(%d+)|?(%d*)|?(%d*)")
        local ok, why = X.api.sign_to_user(tonumber(p), tonumber(w) or 10000, tonumber(yr) or 1, cmd:match("^signdry") ~= nil)
        journal("ai_transfers: %s: %s %s", cmd, tostring(ok), type(why) == "table" and string.format("%s, to %s, %d EUR a year, squad -> %d",
            why.name, why.contract_end, why.salary_year, why.squad_after) or tostring(why))
        return
    elseif cmd == "statread" then
        if X.stat_base then X.sb_report(X.stat_base, "statread") else journal("ai_transfers: statread: run statfind first") end
        return
    elseif cmd:match("^clause|") then
        local cx, pid = find_context(), tonumber(cmd:match("^clause|(%d+)$") or "")
        if cx and pid then X.clause_report(cx, pid) else journal("ai_transfers: clause needs clause|<player id> in a loaded Master League") end
        return
    elseif cmd:match("^set|") then
        -- research aid: set|<player id>|value|<units of 100 EUR> or set|<player id>|salary|<units>
        -- also set|<player id>|b<hex offset>|<byte> for one byte of his record
        local pid, field, v = cmd:match("^set|(%d+)|(%w+)|(%d+)$")
        local off = (field == "value" and 0x174) or (field == "salary" and 0x15C)
        local boff = field and tonumber(field:match("^b(%x+)$") or "", 16)
        local cx = find_context()
        local slot = cx and pid and live_index(cx).slot_of[tonumber(pid)]
        if not ((off or (boff and boff < PLAYER_STRIDE)) and slot) then
            journal("ai_transfers: set needs set|<player id>|value, salary or b<hex offset>|<number>") return
        end
        local a = cx + slot * PLAYER_STRIDE
        if boff then
            local before = rd(a + boff, 1):byte()
            X.poke(a + boff, string.char(tonumber(v) % 256))
            journal("ai_transfers: set player %s byte +0x%X: %d -> %d", pid, boff, before, rd(a + boff, 1):byte())
        else
            local before = u32(a + off)
            X.poke(a + off, memory.pack("u32", tonumber(v)))
            journal("ai_transfers: set player %s %s: %d -> %d", pid, field, before, u32(a + off))
        end
        return
    elseif cmd:match("^poke|") then
        -- research aid: poke|<hex address>|<number> writes a 4-byte number anywhere
        local a, v = cmd:match("^poke|(%x+)|(%d+)$")
        a, v = X.hex(a), tonumber(v)
        local before = a and u32(a)
        if not (before and v) then journal("ai_transfers: poke needs poke|<hex address>|<number>, readable memory") return end
        X.poke(a, memory.pack("u32", v))
        journal("ai_transfers: poke %X: %d -> %d", a, before, u32(a))
        return
    elseif cmd:match("^peek|") then
        -- research aid: peek|<hex address>|<hex length> writes that memory to modules\fl27_peek_<address>.bin
        local a, n = cmd:match("^peek|(%x+)|(%x+)$")
        a, n = X.hex(a), X.hex(n)
        if not (a and n and n <= 0x4000000) then journal("ai_transfers: peek needs peek|<hex address>|<hex length>") return end
        local f = io.open(string.format("%smodules\\fl27_peek_%X.bin", sider_dir, a), "wb")
        local done = 0
        if f then
            while done < n do
                local k = math.min(0x10000, n - done)
                local chunk = X.read_safe(a + done, k)
                if chunk and #chunk < k then chunk = chunk .. string.rep("\0", k - #chunk) end
                f:write(chunk or string.rep("\0", k))
                done = done + k
            end
            f:close()
        end
        journal("ai_transfers: peek %X: %d bytes written", a, done)
        return
    elseif cmd:match("^find2|") or cmd:match("^ptr|") then
        -- research aids. find2|<number>|<offset>|<number 2>: places holding the first number that
        -- also hold the second one <offset> bytes further on. ptr|<hex address>: places that point
        -- to that address.
        local v, off, v2 = cmd:match("^find2|(%d+)|(%d+)|(%d+)$")
        local target = X.hex(cmd:match("^ptr|(%x+)$"))
        v, off, v2 = tonumber(v), tonumber(v2 and off), tonumber(v2)
        if not (v2 or target) then journal("ai_transfers: needs find2|<number>|<offset>|<number 2> or ptr|<hex address>") return end
        local pat, keep
        if target then
            pat = memory.pack("u32", target % 0x100000000) .. memory.pack("u32", floor(target / 0x100000000))
            keep = function(h) return h % 8 == 0 end
        else
            pat = memory.pack("u32", v)
            keep = function(h) local s = X.read_safe(h + off, 4) return s and #s == 4 and memory.unpack("u32", s) == v2 end
        end
        local function job(yield)
            local cx = find_context()
            local hits, scanned = X.find_pat(pat, yield, nil, keep)
            local out = {}
            for _, h in ipairs(hits) do
                out[#out + 1] = (cx and h >= cx and h < cx + 0x20000000) and string.format("ML+%X", h - cx)
                    or (base and h >= base and h < base + 0x10000000) and string.format("exe+%X", h - base) or string.format("%X", h)
            end
            journal("ai_transfers: %s: %d places in %d MB: %s", cmd, #hits, floor(scanned / 1048576), table.concat(out, ", "))
        end
        if coroutine and coroutine.create then
            state.planner = coroutine.create(function() job(coroutine.yield) end)
        else
            job(nil)
        end
        return
    elseif cmd:match("^find|") then
        -- find|<number> or find|<number>|<hex address to start from>
        local v, from = cmd:match("^find|(%d+)|?(%x*)$")
        v = tonumber(v)
        if not v then journal("ai_transfers: find needs find|<number>") return end
        local function job(yield)
            local cx = find_context()
            local hits, scanned = X.find_u32(v, yield, X.hex(from))
            local out = {}
            for _, h in ipairs(hits) do
                out[#out + 1] = (cx and h >= cx and h < cx + 0x20000000) and string.format("ML+%X", h - cx) or string.format("%X", h)
            end
            journal("ai_transfers: find %d: %d places in %d MB: %s", v, #hits, floor(scanned / 1048576), table.concat(out, ", "))
        end
        if coroutine and coroutine.create then
            state.planner = coroutine.create(function() job(coroutine.yield) end)
        else
            job(nil)
        end
        return
    elseif cmd == "probe" or cmd == "heal" then
        local cx = find_context()
        local found, bytes, fixed, ex, in_ml, skipped = X.heap_marks(cmd == "heal", cx)
        journal("ai_transfers: %s: %d data areas marked executable (%d KB, %d inside the ML data)%s%s", cmd, found,
            floor(bytes / 1024), in_ml,
            cmd == "heal" and string.format(", %d put back, %d near the game's code left alone", fixed, skipped) or "",
            #ex > 0 and (": " .. table.concat(ex, ", ")) or "")
        return
    elseif cmd:match("^rate|") then
        local pid, target = cmd:match("^rate|(%d+)|(%d+)$")
        if pid then X.rate_one(tonumber(pid), tonumber(target)) else journal("ai_transfers: rate needs rate|<player id>|<rating>") end
        return
    elseif cmd == "reload" then
        read_settings(journal)
        state.human = nil   -- look at the career again with the new settings
    elseif cmd == "restart" then
        if state.human then
            local n, stamp = X.set_aside(floor(state.human / 16384))
            journal("ai_transfers: restart: %d files of this career set aside as .old-%s", n, stamp)
            state.human = nil
        end
    elseif cmd == "replan" then
        -- Sider's Lua has no os.remove: an empty plan file reads as "no plan" and is planned again
        if state.key and state.human then
            local f = io.open(plan_path(floor(state.human / 16384), state.key), "w")
            if f then f:close() end
        end
        state.plan, state.key = nil, nil
    end
    status()
end

local frames = 0
function m.display_frame(ctx)
    frames = frames + 1
    if frames % 15 == 0 then X.track_match() end
    if state.planner then
        local ok, err = coroutine.resume(state.planner)
        if not ok then journal("ai_transfers: background job failed: %s", tostring(err)) state.planner = nil
        elseif coroutine.status(state.planner) == "dead" then state.planner = nil end
        return
    end
    if X.bscan then X.bscan_step() end
    if X.bp_job then X.bp_step() end
    if frames % 15 ~= 0 then return end
    if frames % 60 == 0 then poll_cmd() end
    local cx, y, mo, d = find_context()
    if not cx then filter_off() X.offers_block(false) return end
    if X.sign_step(cx) then return end
    if frames % 60 == 0 and X.uloan_due(cx) then return end
    if state.busy or #state.queue > 0 then run_queue(cx) return end
    if frames % 60 ~= 0 then return end

    if X.pending_club then X.apply_club(cx) end
    local human = X.human_live(cx) or 0
    local wname, key, end_day = resolve_window(y, mo, d)
    local day0 = day_number(y, mo, d)
    local ckey = X.career_number(cx)
    -- a career was loaded: another club, the same club at an earlier date (an older save), or
    -- another career (its career number differs, even with the same club and a later date)
    if human == 0 or human == 0xFFFFFFFF then return end   -- no club at the moment (between jobs)
    if X.club_exp then return end   -- setclub experiment: the daily work waits for the rest of the session
    if human ~= state.human or (state.seen_day and day0 < state.seen_day) or (ckey and state.ckey and ckey ~= state.ckey) then
        local hid0 = floor(human / 16384)
        X.ck_of[hid0] = ckey
        if ckey then X.adopt_old_files(hid0, ckey, y, mo, d) end
        -- a job change inside the running career: same world, date moved on by days at most
        local moved_from
        if state.human and human ~= state.human and not state.idle and state.seen_day and not (ckey and state.ckey and ckey ~= state.ckey)
            and day0 >= state.seen_day and X.same_world(cx, state.fp)
            and (day0 - state.seen_day <= 14 or (ckey and state.ckey and ckey == state.ckey and day0 - state.seen_day <= 400)) then
            moved_from = state.human
        end
        if moved_from and X.club_exp then
            journal("ai_transfers: club field now %s (setclub experiment): no files carried", X.human_club_name(cx, human))
            moved_from = nil
        end
        if moved_from then
            local old_id, new_id = floor(moved_from / 16384), floor(human / 16384)
            local n = X.carry(old_id, new_id)
            local f = io.open(X.follow_path(), "a")
            if f then f:write(string.format("%d|%d|%d-%d-%d\n", new_id, old_id, y, mo, d)) f:close() end
            journal("ai_transfers: you now manage %s (before: %s, %d days since the last day seen). This career's %d files were carried over and the mod keeps running",
                X.human_club_name(cx, human), X.human_club_name(cx, moved_from), day0 - state.seen_day, n)
            X.old_hids_for = nil
        end
        state.fp = nil
        state.human, state.key, state.plan, state.index, state.last_day = human, nil, nil, nil, nil
        state.value_season = nil
        X.test_snap, X.touched, state.test_day = nil, {}, nil
        X.ul = nil
        state.queue, state.tried, state.more, state.held = {}, {}, false, {}
        filter_off()
        X.offers_block(false)
        state.table_total, state.table_season, state.table_day = nil, nil, nil
        X.clause_reset()
        state.clause_day, X.cl_logged = nil, nil
        state.idle = X.career_check(cx, human, y, mo, d)
        if state.idle then
            journal("ai_transfers: not running in this career: %s", state.idle)
        else
            X.hist_dedupe(floor(human / 16384))
            -- restore its filter list (a new career gets one with its first plan)
            local ids = CFG.block_game and load_block(floor(human / 16384))
            if ids then filter_set(human, ids) end
            X.offers_block(CFG.block_offers)
        end
        state.blocked = filter_count()
    end
    state.seen_day, state.seen_cx, state.seen_np, state.ckey = day0, cx, X.layout_np, ckey
    if state.idle then return end
    if CFG.test_log and day0 ~= state.test_day then
        state.test_day = day0
        X.test_day(cx, floor(human / 16384), y, mo, d)
    end
    -- CPU release clauses: looked at once a day inside a transfer window, and once when a career is
    -- loaded (the table lives in memory only; outside a window that is all)
    if X.cl_tab and day0 ~= state.clause_day and (wname or not X.cl_filled) then
        state.clause_day = day0
        X.clauses_day(cx, human, y, mo, d)
        X.cl_filled = true
    end
    -- league tables: looked at once a day, all year (the final table of a season feeds club wealth)
    if day0 ~= state.table_day then
        state.table_day = day0
        state.fp = X.fingerprint(cx, floor(human / 16384), day0)
        snapshot_table(cx, floor(human / 16384), (mo >= 7) and y or (y - 1))
    end
    local rm, rdd = CFG.revalue_date[1], CFG.revalue_date[2]
    -- playing records: totalled daily over the last 30 days of a season (ratings step only)
    if CFG.ratings.enabled and CFG.revalue ~= "off" and day0 ~= state.stats_day then
        state.stats_day = day0
        local left = day_number((mo > rm or (mo == rm and d >= rdd)) and y + 1 or y, rm, rdd) - day0
        if left >= 1 and left <= 30 then
            if not (X.layout and X.layout.rec_from) then
                if not state.stats_warned then
                    state.stats_warned = true
                    journal("ai_transfers: ratings: match records are not known for the %s layout, ratings are left to the game", X.layout and X.layout.name or "?")
                end
            else
                local human_id, sk = floor(human / 16384), value_season(y, mo, d)
                if coroutine and coroutine.create then
                    state.planner = coroutine.create(function() X.capture_stats(cx, human_id, sk, coroutine.yield) end)
                else
                    X.capture_stats(cx, human_id, sk, nil)
                end
                return
            end
        end
    end
    -- the day of the season change belongs to the game: it ages, retires and develops players
    -- after this module first sees the date. The season's work starts the next day.
    if mo == rm and d == rdd then return end
    -- ratings, then market values: once a season, before any planning (values are also recorded
    -- once when a career is first seen)
    -- v101: youth clubs (home-trained), once a season and once when a career is first seen
    X.youth_snapshot(cx, human, value_season(y, mo, d))
    -- v107: released players' wages, once a season (off since v108); v109: give back on the end date
    X.release_season(cx, human)
    X.release_giveback(cx, human)
    if CFG.revalue ~= "off" then
        local sk = value_season(y, mo, d)
        if state.value_season ~= sk then
            state.value_season = sk
            local human_id = floor(human / 16384)
            local done = X.values_season_of(human_id)
            if not done or done < sk then
                local function job(yield)
                    if CFG.ratings.enabled and done then X.season_ratings(cx, human_id, sk, yield) end
                    season_revaluation(cx, human_id, sk, yield)
                end
                if coroutine and coroutine.create then
                    state.planner = coroutine.create(function() job(coroutine.yield) end)
                else
                    job(nil)
                end
                return
            end
        end
    end
    if not wname then state.key, state.plan = nil, nil return end
    local nt = u32(cx + OFF_TEAM_COUNT) or 0
    if nt > CFG.plan_max_teams then
        if state.plan_off ~= key then
            state.plan_off = key
            journal("ai_transfers: %s: no CPU transfer plan in a world of %d teams (plan_max_teams %d); the game's own transfers run",
                key, nt, CFG.plan_max_teams)
        end
        return
    end
    if key ~= state.key then
        state.key, state.plan, state.last_day, state.tried = key, nil, nil, {}
        local human_id = floor(human / 16384)
        local path = plan_path(human_id, key)
        state.plan = load_plan(path)
        if state.plan then
            journal("ai_transfers: using saved plan for %s (%d moves)", key, #state.plan.rows)
        else
            begin_planning(cx, y, mo, d, human_id, wname, key, end_day)
            return
        end
    end
    local today = day_number(y, mo, d)
    if today ~= state.last_day then
        local n = filter_count()
        if n ~= (state.blocked or 0) then
            journal("ai_transfers: stopped %d transfer steps by the game for this mod's clubs", n - (state.blocked or 0))
            state.blocked = n
        end
        state.last_day = today
        state.index = nil
        state.tried = {}
        queue_due_moves(cx, y, mo, d)
    elseif state.more then
        -- still catching up after a jump of several days
        queue_due_moves(cx, y, mo, d)
    end
end

-- ---------------------------------------------------------------------------------------------
-- CPU release clauses. The game has no stored clause for a CPU club's player: it works one out
-- each time it is asked (FL_2027.exe 0xEEBDC0), from the shown value, whenever the player's flag
-- (bit 6 of record byte +0x147) is on, he is 24 or younger, or his club plays in Spain (league ids
-- 19 and 80); otherwise he has none. The amount comes from 0x1566BB0. This module hooks that
-- function: a table indexed by player id gives the clause (units of 100 EUR), 0xFFFFFFFF for none,
-- 0 to let the game decide. Each CPU player's clause is set once by the rule below and kept until
-- he signs for another club or his contract end date changes (a renewal). The flag is switched on
-- for players given a clause, so the game asks for it. Your own club's players keep the clauses
-- stored in their contracts.
-- The same function also gives the clause written into a new contract (signing, renewal: its
-- callers store the answer at contract +0x10). Those calls get a second table: the clause the
-- rule gives for a contract at your club, drawn afresh, so a player without a clause at his CPU
-- club can still get one when he signs for you.
-- Cave (built and disassembled offline with keystone/capstone):
--   r10 = data; data+0 calls, +4 answered, +8 last player key, +0x10 table size, +0x14 contract
--   calls, +0x18/+0x20/+0x28 return addresses of the "what is his clause now" callers, +0x30 that
--   table, +0x38 the new contract table. pid = [rcx+4]; pid < size and the table's entry ~= 0 ->
--   return it (0xFFFFFFFF -> 0); else run the original first 17 bytes and jump back.
X.CL_RVA = 0x1566BB0
X.CL_STOLEN = "\x48\x89\x5C\x24\x08\x55\x56\x57\x48\x83\xEC\x50\x0F\x29\x74\x24\x40"
X.CL_HEX = "49ba11111111111111114c8b194d895a0841ff028b4104413b4210733e4c8b1c244d3b5a1874164d3b5a2074104d3b5a28740a41ff42144d8b5a38eb044d8b5a30458b1c834585db741141ff42044183fbff74044489d8c331c0c348895c24085556574883ec500f29742440ff25000000003333333333333333"
X.CL_SLOT_DATA, X.CL_SLOT_BACK, X.CL_DATA_OFF = 2, 114, 0xC0
-- return addresses of the callers that ask for the current clause: 0xEEBDC0 (what the screens and
-- bids read) and 0xF7BE70 (fee against clause)
X.CL_QUERY = { 0xEEC031, 0xF7BF08, 0xF7BF8A }
X.CL_SIZE = 524288   -- player ids below this are covered (2 MB per table)

function X.install_clause()
    if not CFG.clause.enabled then return false end
    local fn = base + X.CL_RVA
    if rd(fn, 17) ~= X.CL_STOLEN then
        log("ai_transfers: release clause function not as expected (another mod hooked it?), CPU clauses left to the game")
        return false
    end
    local t = ffi.C.FL27AI_VirtualAlloc(nil, X.CL_SIZE * 8, 0x3000, 4)
    local cc = num(memory.allocate_codecave(0x100))
    if t == nil or not cc then log("ai_transfers: no memory for the release clause table") return false end
    X.cl_tab = ffi.cast("uint32_t *", t)
    X.cl_new = X.cl_tab + X.CL_SIZE
    X.cl_data = cc + X.CL_DATA_OFF
    X.cl_d = ffi.cast("uint32_t *", X.cl_data)
    local code = fromhex(X.CL_HEX)
    local function patch(slot, value) code = code:sub(1, slot) .. memory.pack("u64", value) .. code:sub(slot + 9) end
    patch(X.CL_SLOT_DATA, X.cl_data) patch(X.CL_SLOT_BACK, fn + 17)
    local tn = tonumber(ffi.cast("uintptr_t", t))
    memory.write(cc + X.CL_DATA_OFF, string.rep("\0", 0x18) .. memory.pack("u64", base + X.CL_QUERY[1])
        .. memory.pack("u64", base + X.CL_QUERY[2]) .. memory.pack("u64", base + X.CL_QUERY[3])
        .. memory.pack("u64", tn) .. memory.pack("u64", tn + X.CL_SIZE * 4))
    memory.write(cc, code)
    memory.write(fn, "\xFF\x25\x00\x00\x00\x00" .. memory.pack("u64", cc) .. "\x90\x90\x90")
    return true
end

-- off and empty: the game decides every clause (career change, careers the mod does not run in)
function X.clause_reset()
    if not X.cl_tab then return end
    X.cl_d[4] = 0
    ffi.fill(X.cl_tab, X.CL_SIZE * 8, 0)
    X.cl_saved, X.cl_human, X.cl_filled = nil, nil, nil
end

function X.clause_path(human_id) return string.format("%smodules\\fl27_ai_clauses_%s.txt", sider_dir, X.ftag(human_id)) end

-- the country part of a league code ("ENG1" -> "ENG"); clubs outside the known leagues -> "default"
function X.clause_key(tbl, lg)
    local c = lg and lg:match("^(%a%a%a)%d") 
    return (c and tbl[c] ~= nil) and c or "default"
end

-- the clause for a new contract (units of 100 EUR, 0 = none): value x league x age x star x a
-- personal factor, kept between clause.min and clause.max times the value. Whether he has one at
-- all is drawn once per contract from the league's no-clause share.
function X.clause_for(salt, pid, cend, units, age, lg)
    local C = CFG.clause
    if units <= 0 then return 0 end
    local ck = X.clause_key(CFG.clause_none, lg)
    if unit(salt, pid, bxor(tobit(cend), 0x434C)) < CFG.clause_none[ck] then return 0 end
    local m = CFG.clause_league[X.clause_key(CFG.clause_league, lg)]
    local A = CFG.clause_age
    local a = (age <= 21 and (lg and lg:sub(1, 3) == "POR" and C.young_portugal or A[1])) or (age <= 25 and A[2])
        or (age <= 28 and A[3]) or (age <= 30 and A[4]) or A[5]
    m = m * a
    if units >= C.star_value * 10000 then m = m * C.star end
    m = m * (1 + C.spread * (2 * unit(salt, pid, bxor(tobit(cend), 0x4350)) - 1))
    m = clamp(m, C.min, C.max)
    local v = units * m
    -- to the nearest 10,000 EUR below for real fees, to the euro hundred for tiny ones
    return math.max(1, v >= 100000 and floor(v / 100) * 100 or floor(v))
end

function X.clause_load(human_id)
    local out = {}
    local f = open_read(X.clause_path(human_id))
    if f then
        for line in f:lines() do
            local pid, club, cend, cl = line:match("^(%d+)|(%d+)|(%d+)|(%d+)")
            if pid then out[tonumber(pid)] = { club = tonumber(club), cend = tonumber(cend), cl = tonumber(cl) } end
        end
        f:close()
    end
    return out
end

-- once a day in a transfer window (and once when a career is loaded): give clauses to CPU players
-- seen for the first time or on a new contract, keep the flag on for those with one, fill the table. Your club's players and free agents are left to the game.
function X.clauses_day(cx, human, y, mo, d)
    if not X.cl_tab then return end
    local human_id = floor(human / 16384)
    if X.cl_human ~= human then
        X.clause_reset()
        X.cl_saved, X.cl_human = X.clause_load(human_id), human
    end
    local saved = X.cl_saved
    local team_raw, nt, rec, np = copy_tables(cx)
    local lg_of = {}
    for i = 0, (nt or 0) - 1 do
        local ident = u32s(team_raw, i * TEAM_STRIDE)
        if band(ident, 0x3FFF) == i and ident >= 16384 then
            local tid = floor(ident / 16384)
            local b = i * TEAM_STRIDE + 0x2EC
            local lid = team_raw:byte(b + 1) + team_raw:byte(b + 2) * 256
            local country = team_raw:byte(i * TEAM_STRIDE + 0x418 + 1)
            lg_of[ident] = GAME_LEAGUE[lid] or CFG.leagues[tid] or COUNTRY_LEAGUE[country] or ("C" .. country)
        end
    end
    local salt = career_salt(human_id)
    local salt_new = bxor(tobit(salt), 0x4E4557)
    local lg_human = lg_of[human]
    local seen, changed = {}, false
    local n = { new = 0, first = 0, with = 0, without = 0, flag = 0 }
    local ex = {}
    for i = 0, np - 1 do
        local r = rec(i)
        local pid = u32s(r, 0x30)
        if pid ~= 0 and pid < X.CL_SIZE and X.slot_ok(u16s(r, 0x2C), i) and not seen[pid] then
            seen[pid] = true
            local club = u32s(r, 0x12C)
            -- a new contract with your club (signing or renewal): the rule with your club's league
            local nc = X.clause_for(salt_new, pid, u32s(r, 0x138), u32s(r, 0x174), bits(r, 0x1C, 0, 6), lg_human)
            X.cl_new[pid] = nc > 0 and nc or 0xFFFFFFFF
            if club == human or club == 0xFFFFFFFF or not lg_of[club] then
                X.cl_tab[pid] = 0
            else
                local cend = u32s(r, 0x138)
                local e = saved[pid]
                if not e or e.club ~= club or e.cend ~= cend then
                    local units, age = u32s(r, 0x174), bits(r, 0x1C, 0, 6)
                    local cl = X.clause_for(salt, pid, cend, units, age, lg_of[club])
                    if e then n.new = n.new + 1 else n.first = n.first + 1 end
                    if e and #ex < 8 then
                        ex[#ex + 1] = string.format("%s %s %.2fM (%.2fx)", r:sub(0x39, 0x39 + 45):match("^[^%z]*") or pid,
                            lg_of[club], cl / 10000, units > 0 and cl / units or 0)
                    end
                    e = { club = club, cend = cend, cl = cl }
                    saved[pid] = e
                    changed = true
                end
                if e.cl > 0 then
                    n.with = n.with + 1
                    X.cl_tab[pid] = e.cl
                    local fb = r:byte(0x147 + 1)
                    if band(fb, 0x40) == 0 then
                        X.poke(cx + i * PLAYER_STRIDE + 0x147, string.char(bit.bor(fb, 0x40)))
                        n.flag = n.flag + 1
                    end
                else
                    n.without = n.without + 1
                    X.cl_tab[pid] = 0xFFFFFFFF
                end
            end
        end
    end
    X.cl_d[4] = X.CL_SIZE
    if changed then
        rewrite(X.clause_path(human_id), function(f)
            for pid, e in pairs(saved) do f:write(string.format("%d|%d|%d|%d\n", pid, e.club, e.cend, e.cl)) end
        end)
    end
    if changed or not X.cl_logged then
        X.cl_logged = true
        journal("ai_transfers: release clauses %04d-%02d-%02d: %d CPU players with a clause, %d without; %d set for the first time, %d new contracts, %d flags switched on; game asked %d times (%d for a new contract), %d answered by this mod%s",
            y, mo, d, n.with, n.without, n.first, n.new, n.flag, X.cl_d[0], X.cl_d[5], X.cl_d[1],
            #ex > 0 and (" (e.g. " .. table.concat(ex, "; ") .. ")") or "")
    end
end

-- research aid: clause|<player id> logs what this mod and the game have for him
function X.clause_report(cx, pid)
    local e = X.cl_saved and X.cl_saved[pid]
    local slot = live_index(cx).slot_of[pid]
    local fb = slot and rd(cx + slot * PLAYER_STRIDE + 0x147, 1)
    journal("ai_transfers: clause %d: saved %s, table %s, new contract %s, flag %s, units %s; last key asked %08X%08X",
        pid, e and string.format("club %d end %08X clause %d", e.club, e.cend, e.cl) or "none",
        X.cl_tab and tostring(X.cl_tab[pid]) or "off", X.cl_new and tostring(X.cl_new[pid]) or "off", fb and tostring(band(fb:byte(), 0x40) ~= 0) or "?",
        slot and tostring(u32(cx + slot * PLAYER_STRIDE + 0x174)) or "?",
        X.cl_d and X.cl_d[3] or 0, X.cl_d and X.cl_d[2] or 0)
end

-- research: how many match records the layout's record area holds now (nothing written)
function X.recscan()
    local cx = find_context()
    if not cx or not (X.layout and X.layout.rec_from) then journal("ai_transfers: recscan, no ML or no record area in this layout") return end
    local t0 = os.clock()
    local _, _, rec, np = copy_tables(cx)
    local id_of_slot, is_club = {}, {}
    for i = 0, np - 1 do
        local r = rec(i)
        local pid = u32s(r, 0x30)
        if pid ~= 0 and X.slot_ok(u16s(r, 0x2C), i) then
            id_of_slot[i] = pid
            -- v110: match entries carry the player key (record +0x2C dword), not always the slot
            local key = u32s(r, 0x2C)
            if key ~= i and key >= np then id_of_slot[key] = pid end
            local club = u32s(r, 0x12C)
            if club ~= 0xFFFFFFFF then is_club[club] = true end
        end
    end
    local L, parts = X.layout, {}
    for off = L.rec_from, L.rec_to - 1, 0x100000 do
        parts[#parts + 1] = rd(cx + off, math.min(0x100000, L.rec_to - off)) or string.rep("\0", math.min(0x100000, L.rec_to - off))
    end
    local t1 = os.clock()
    local st = X.collect_stats(table.concat(parts), id_of_slot, is_club, nil)
    local np2, ng = 0, 0
    for _ in pairs(st.starts) do np2 = np2 + 1 end
    for _ in pairs(st.games) do ng = ng + 1 end
    journal("ai_transfers: recscan %s: %d match records, %d clubs, %d players with starts; read %.1fs, scan %.1fs",
        L.name, st.matches, ng, np2, t1 - t0, os.clock() - t1)
end


-- ---------------------------------------------------------------------------------------------
-- In-memory interface for other modules (Manager Overlay), ctx.fl27.transfers. No behaviour of
-- its own: it reads the module's state and flips the same switches as the overlay keys.
function X.changes_path(human_id) return string.format("%smodules\\fl27_ai_lastratings_%s.txt", sider_dir, X.ftag(human_id)) end

-- each rated player's rating before and after the last season update ("season|N", then pid|before|after)
function X.save_changes(human_id, season, rows)
    rewrite(X.changes_path(human_id), function(f)
        f:write(string.format("season|%d\n", season))
        for pid, r in pairs(rows) do
            if r.before and r.after then f:write(string.format("%d|%d|%d\n", pid, r.before, r.after)) end
        end
    end)
    X.changes_cache, X.api_pot = nil, nil
end

-- v97: your club's season review, the July change of each of your players split into its parts
X.REVIEW_PARTS = { "age", "playing_time", "form", "luck", "training", "ceiling", "cap", "paid_floor", "slump" }
function X.review_path(human_id) return string.format("%smodules\\fl27_ai_review_%s.txt", sider_dir, X.ftag(human_id)) end

function X.save_review(human_id, season, rows)
    rewrite(X.review_path(human_id), function(f)
        f:write(string.format("season|%d\n# pid|before|after|age|potential|share|q|steps|%s\n", season, table.concat(X.REVIEW_PARTS, "|")))
        for pid, r in pairs(rows) do
            if r.mine and r.parts then
                local t = { pid, r.before, r.after, r.age, r.pot or 0, string.format("%.2f", r.share or -1),
                            string.format("%.2f", r.q or -1), r.steps or 0 }
                for _, k in ipairs(X.REVIEW_PARTS) do t[#t + 1] = string.format("%.2f", r.parts[k] or 0) end
                f:write(table.concat(t, "|"), "\n")
            end
        end
    end)
end

-- season_review(): nil before the first July update with your club included, else
-- { season = July year - 1, players = { { player_id, name, position, age, before, after, change,
--   playing_share (0-1, nil if unknown), training_q, training_steps, slump, parts = { age,
--   playing_time, form, luck, training, ceiling, cap, paid_floor } (one decimal), other } } }.
-- The parts add up to the change; other is what the ability rewrite could not reach (or the 40/99 limit).
function X.season_review()
    local cx, human = X.api_human()
    if not human then return nil end
    local f = open_read(X.review_path(floor(human / 16384)))
    if not f then return nil end
    local out = { players = {} }
    for line in f:lines() do
        local sn = line:match("^season|(%d+)")
        if sn then out.season = tonumber(sn)
        elseif not line:match("^#") then
            local c = {}
            for v in (line .. "|"):gmatch("([^|]*)|") do c[#c + 1] = tonumber(v) end
            if #c >= 8 + #X.REVIEW_PARTS then
                local p = { player_id = c[1], before = c[2], after = c[3], change = c[3] - c[2], age = c[4],
                            playing_share = c[6] >= 0 and c[6] or nil, training_q = c[7] >= 0 and c[7] or nil,
                            training_steps = c[8], parts = {} }
                local sum = 0
                for k, name in ipairs(X.REVIEW_PARTS) do
                    local v = c[8 + k]
                    if name == "slump" then p.slump = v ~= 0 end
                    p.parts[name] = floor(v * 10 + 0.5) / 10
                    sum = sum + v
                end
                p.other = p.change - floor(sum + 0.5)
                local det = X.api_player_detail(cx, p.player_id)
                if det then p.name, p.position = det.name, det.position end
                out.players[#out.players + 1] = p
            end
        end
    end
    f:close()
    table.sort(out.players, function(a, b) return a.change > b.change end)
    return out
end

-- the ceiling the growth model uses for a player (the rating he grows towards), worked out exactly
-- as in X.rate_players from last July's record: regen potential (age must fit), else a potential set
-- by hand, else the stored or estimated potential; then the fix, the personal spread and the
-- high-potential shift of career_curve. Cached per career until the next July update.
function X.api_potential(hid, pid)
    local c = X.api_pot
    if not (c and c.hid == hid) then
        local vals, season = load_values(hid)
        c = { hid = hid, vals = vals or {}, season = season, regen = X.regen_potentials(), salt = career_salt(hid) }
        X.api_pot = c
    end
    local b = c.vals[pid]
    if not b then return nil end
    local R = CFG.ratings
    local pot, src = b.pot, b.src or 0
    local rg = c.regen[pid]
    if rg and src ~= 1 and (not c.season or math.abs(b.age - (rg.age + c.season - rg.season)) <= 1) then
        pot, src = math.max(rg.pot, b.ovr), 1
    elseif CFG.potential_override[pid] and not (rg and src == 1) then
        pot, src = CFG.potential_override[pid], 2
    elseif not pot or pot == 0 then
        pot = X.rating_potential(b.ovr, b.age, unit(c.salt, pid, 3), unit(c.salt, pid, 4))
    end
    local fix = (src == 2) and 0 or (src == 1) and R.potential_fix_regen or ((b.aref or b.age) <= 23 and R.potential_fix_young or R.potential_fix_old)
    local cv = career_curve(c.salt, pid, nil, pot, fix, src == 2)
    -- above his ceiling the model only holds him (no gap to close), so his rating is the target
    return floor(math.max(cv.ceil, b.ovr) * 10 + 0.5) / 10, (src == 1 and "regen") or (src == 2 and "set by hand") or "estimate", pot
end

function X.load_changes(human_id)
    local c = X.changes_cache
    if c and c.hid == human_id then return c end
    c = { hid = human_id, rows = {} }
    local f = open_read(X.changes_path(human_id))
    if f then
        for line in f:lines() do
            local a, b, d = line:match("^(%d+)|(%d+)|(%d+)")
            if a then c.rows[tonumber(a)] = { tonumber(b), tonumber(d) }
            else c.season = tonumber(line:match("^season|(%d+)")) or c.season end
        end
        f:close()
    end
    X.changes_cache = c
    return c
end

-- the game's per-career number (context + layout.ckey): set when a career is created, kept through
-- save, reload and season changes; nil in layouts without it
function X.career_number(cx)
    local k = X.layout and X.layout.ckey and rd(cx + X.layout.ckey, 2)
    return k and memory.unpack("u16", k) or nil
end

-- your club. The game's club field (context + 0x49145F4) reads unset (0 or 0xFFFFFFFF) for a while
-- after a load, until a Master League day passes; other fields hold the club then (layout.human_alt,
-- found in six dumps of four careers, including one with the main field unset). A backup value counts
-- when two of them agree and it is a real club record. nil = no club.
function X.human_live(cx)
    local h = u32(cx + OFF_HUMAN)
    if h and h ~= 0 and h ~= 0xFFFFFFFF then return h end
    -- the backup fields (two of three must agree, and the team row must carry that identity).
    -- They come before the manager contract record: after a dismissal and a new job the contract
    -- record kept the old club (dumps hull0/hull1, 29 Nov: contract Aston Villa, all three backups
    -- and the game Hull City); in every other dump all of them agree.
    local alt = X.layout and X.layout.human_alt
    local seen = {}
    for _, off in ipairs(alt or {}) do
        local v = u32(cx + off)
        if v and v ~= 0 and v ~= 0xFFFFFFFF then
            seen[v] = (seen[v] or 0) + 1
            if seen[v] >= 2 and v >= 16384 and u32(cx + OFF_TEAMS + (v % 16384) * TEAM_STRIDE) == v then return v end
        end
    end
    -- the manager contract record: same rule as the budget module, its team row must carry that identity
    local mgr = X.layout and X.layout.human_mgr
    local v = mgr and u32(cx + mgr)
    if v and v ~= 0 and v ~= 0xFFFFFFFF and v >= 16384 and u32(cx + OFF_TEAMS + (v % 16384) * TEAM_STRIDE) == v then return v end
    return nil
end

-- your club for the interface: live (main field or backups), else the last club the frame code saw
-- in this context, if the career number is still the same (a different career loaded in the same
-- session sits on the same context)
function X.api_human()
    local cx = find_context()
    if not cx then return nil, nil end
    local human = X.human_live(cx)
    if human then
        local hid = floor(human / 16384)
        if X.ck_of[hid] == nil then X.ck_of[hid] = X.career_number(cx) end
        return cx, human
    end
    local ck = X.career_number(cx)
    if state.human and state.seen_cx == cx and state.seen_np == X.layout_np and ck and ck == state.ckey then
        return cx, state.human
    end
    return cx, nil
end

X.api = {}
X.api.incoming_offers = X.incoming_offers
-- v98: defined above, before this table existed (the v97 load error)
X.api.season_review = X.season_review
-- v99: real_rating(x, played): a game match rating (0-10) on the real-life scale
X.api.real_rating = X.real_rating

function X.api.status()
    local cx, human = X.api_human()
    local p = state.plan
    local done = 0
    if p and cx and state.key then
        -- a planned move is done when the player is at the buying club; counted at most once a game day
        local d = rd(cx + OFF_DATE, 4)
        local day = d and day_number(memory.unpack("u16", d:sub(1, 2)), d:byte(3), d:byte(4)) or 0
        if X.api_done and X.api_done.key == state.key and X.api_done.day == day and X.api_done.n == #p.rows then
            done = X.api_done.v
        else
            -- uses the index the queue already built; none yet (no move queued this session) = unknown
            local ix = state.index
            if not ix then done = nil end
            for _, r in ipairs(ix and p.rows or {}) do
                local slot = ix.slot_of[r.pid]
                local dst = r.buyer == 0 and NO_CLUB or ix.ident_of[r.buyer]
                if slot and dst and u32(cx + slot * PLAYER_STRIDE + PLAYER_CLUB) == dst then done = (done or 0) + 1 end
            end
            if done then X.api_done = { key = state.key, day = day, n = #p.rows, v = done } end
        end
    end
    local date, ckey
    local dd = cx and rd(cx + OFF_DATE, 4)
    if dd then date = string.format("%04d-%02d-%02d", memory.unpack("u16", dd:sub(1, 2)), dd:byte(3), dd:byte(4)) end
    -- career key: club id + the game's per-career number (kept through saves and season changes)
    local kk = human and X.layout and X.layout.ckey and rd(cx + X.layout.ckey, 2)
    if kk then ckey = string.format("%d-%04X", floor(human / 16384), memory.unpack("u16", kk)) end
    return {
        career_found = (human ~= nil) and not state.idle,
        date = date,
        career_key = ckey,
        manager_club_pending = X.pending_club and floor(X.pending_club.ident / 16384) or nil,
        calendar_stale = human and X.calendar_stale(cx, human) or nil,
        human_team_id = human and floor(human / 16384) or nil,
        between_jobs = X.between_jobs(cx),
        job_changed = human and X.job_change_of(floor(human / 16384)) or nil,
        paused = paused and true or false,
        ratings_on = CFG.ratings.enabled and CFG.revalue ~= "off",
        values_on = CFG.revalue ~= "off",
        test_log_on = CFG.test_log and true or false,
        window = state.key,
        moves_planned = p and #p.rows or 0,
        moves_done = done,
    }
end

-- true while the game holds no club for you (after a dismissal, before you accept an offer): no
-- club in the main field, the manager contract record or the backup fields (X.human_live). The main
-- field alone also reads 0xFFFFFFFF after a save is loaded until an ML day passes (TA, 29 Nov).
function X.between_jobs(cx)
    if not cx or not state.human or state.seen_cx ~= cx then return false end
    return X.human_live(cx) == nil
end

-- the latest job change that brought you to this club in this career: { from_team_id, date } or nil
function X.job_change_of(hid)
    local f = open_read(X.follow_path())
    if not f then return nil end
    local out
    for line in f:lines() do
        local new, old, date = line:match("^(%d+)|(%d+)|(%S+)")
        if tonumber(new) == hid then
            local y, mo, d = date:match("^(%d+)-(%d+)-(%d+)$")
            out = { from_team_id = tonumber(old), date = y and string.format("%04d-%02d-%02d", tonumber(y), tonumber(mo), tonumber(d)) or date }
        end
    end
    f:close()
    return out
end

-- the same switches as the overlay keys 2-5; they last until the game is closed
function X.api.set(key, value)
    if type(value) ~= "boolean" then return false, "value must be true or false" end
    if key == "paused" then
        paused = value
        journal("ai_transfers: CPU transfers %s from the manager overlay", paused and "paused" or "resumed")
    elseif key == "ratings" then
        CFG.ratings.enabled = value
        journal("ai_transfers: season-end ratings switched %s from the manager overlay", value and "on" or "off")
    elseif key == "values" then
        CFG.revalue = value and (X.revalue_default or "auto") or "off"
        journal("ai_transfers: season-end values switched %s from the manager overlay", value and "on" or "off")
    elseif key == "test_log" then
        CFG.test_log = value
        X.test_snap, state.test_day = nil, nil
        journal("ai_transfers: test log switched %s from the manager overlay", value and "on" or "off")
    else
        return false, "unknown key (paused, ratings, values, test_log)"
    end
    return true
end

-- what this module knows about one player: nil if nothing
--   release_clause: euros; 0 = no clause; nil = not set by this module (your players, free agents)
--   rating_change: { season = July year of the update - 1, before = n, after = n }
--   planned_move: { kind, from, to, fee (millions), done } in the current window's plan
--   potential: the ceiling his growth heads for (one decimal; a rating can end at most at its floor + 1;
--   never below his rating at the last season change, as the model then only holds him),
--   potential_source: "regen", "set by hand" or "estimate"; potential_base: the potential before the
--   module's fix, personal spread and high-potential shift
-- v70, for any player in the career (findings 51): name, age, overall, position, positions (A/B/C
-- per position), height, weight, stronger_foot, weak_foot_usage, weak_foot_accuracy, conditioning,
-- injury_resistance, playing_style, abilities (by name), skills, com_styles, form (0 down .. 4 up)
-- and form_name, injured, injured_days, nationality and nationality_id, contract_end, weekly_wage,
-- market_value (euros, as the game shows it), team_id, team_name, squad_number
function X.api.player(id)
    id = tonumber(id)
    if not id then return nil end
    local cx, human = X.api_human()
    if not human then return nil end
    local hid = floor(human / 16384)
    local out, any = {}, false
    local e = X.cl_saved and X.cl_human == human and X.cl_saved[id]
    if e then out.release_clause, any = e.cl * 100, true end
    local c = X.load_changes(hid)
    local rc = c.rows[id]
    if rc then out.rating_change, any = { season = c.season, before = rc[1], after = rc[2] }, true end
    local pc, psrc, pbase = X.api_potential(hid, id)
    if pc then out.potential, out.potential_source, out.potential_base, any = pc, psrc, pbase, true end
    local det = X.api_player_detail(cx, id)
    if det then
        for k, v in pairs(det) do out[k] = v end
        any = true
        local cu = X.callups(cx)[id]
        out.called_up, out.national_team_id, out.national_team = cu ~= nil, cu and cu.team_id or nil, cu and cu.name or nil
        -- v100: his club's match records this season (cached per club and day)
        local slot = X.pid_slot(cx, id)
        local club = slot and u32(cx + slot * PLAYER_STRIDE + 0x12C)
        local cm = club and club ~= NO_CLUB and X.club_matches(cx, club)
        if cm then
            out.matches = X.match_facts(cm.t[id])
            out.last5_matches = X.last5_list(cm.rl[id])
        end
    end
    local p = state.plan
    if p then
        for _, r in ipairs(p.rows) do
            if r.pid == id then
                local ix = state.index
                local slot, dst = ix and ix.slot_of[id], ix and (r.buyer == 0 and NO_CLUB or ix.ident_of[r.buyer])
                out.planned_move = { kind = r.kind or "transfer", from = r.seller_name, to = r.buyer_name, fee = r.fee,
                    done = (slot and dst and u32(cx + slot * PLAYER_STRIDE + PLAYER_CLUB) == dst) and true or false }
                any = true
                break
            end
        end
    end
    return any and out or nil
end

-- ---------------------------------------------------------------------------------------------
-- Player and club details for Technical Area (v70, findings 51). Read only, any player in the
-- career. Player record bits (bit b = byte b / 8): stronger foot bit 31 (1 = left), conditioning
-- 3 bits at 188, weak foot accuracy 276, injury resistance 278, weak foot usage 280 (2 bits each,
-- all stored as value - 1), position grades 2 bits each (2 = A, 1 = B, 0 = C), skills 284..331
-- plus COM styles at 223 (Trickster) and 255 (Mazing Run); +0x1D bits 3-7 playing style, +0x144
-- nationality, +0x147 bits 0-2 form (4 up .. 0 down), +0x148 days out injured. Team record +0x50
-- stadium, +0x29A squad numbers (u16 per squad slot). Coach table (layout.coaches): 0x258 a
-- record, one per team slot, +0 team slot, +8 manager name, +0x40 the formation (11 role codes,
-- POS order from 0). Your own manager's name: layout.human_name.
X.STYLES = { [0] = "None", "Goal Poacher", "Dummy Runner", "Fox in the Box", "Prolific Winger", "Classic No. 10",
    "Hole Player", "Box to Box", "Anchor Man", "The Destroyer", "Extra Frontman", "Offensive Full-back",
    "Defensive Full-back", "Target Man", "Creative Playmaker", "Build Up", "Offensive Goalkeeper",
    "Defensive Goalkeeper", "Roaming Flank", "Cross Specialist", "Orchestrator", "Full-back Finisher" }
-- skill bit index (bit 284 + i) -> name; indexes 0 and 1 are never shown by the game
X.SKILLS = { [7] = "Scissors Feint", [8] = "Flip Flap", [9] = "Marseille Turn", [10] = "Sombrero",
    [11] = "Cut Behind & Turn", [12] = "Scotch Move", [13] = "Heading", [14] = "Long Range Curler",
    [15] = "Knuckle Shot", [16] = "Acrobatic Finishing", [17] = "Heel Trick", [18] = "First-time Shot",
    [19] = "One-touch Pass", [20] = "Weighted Pass", [21] = "Pinpoint Crossing", [22] = "Outside Curler",
    [23] = "Rabona", [24] = "Low Lofted Pass", [25] = "GK Low Punt", [26] = "Long Throw", [27] = "GK Long Throw",
    [28] = "Gamesmanship", [29] = "Man Marking", [30] = "Track Back", [31] = "Acrobatic Clear", [32] = "Captaincy",
    [33] = "Super-sub", [34] = "Fighting Spirit", [35] = "No Look Pass", [36] = "Penalty Specialist",
    [37] = "GK Penalty Saver", [38] = "Chip Shot Control", [39] = "Sole Control", [40] = "Dipping Shot",
    [41] = "Rising Shot", [42] = "GK High Punt", [43] = "Interception", [44] = "Double Touch",
    [45] = "Cross Over Turn", [46] = "Long Range Shooting", [47] = "Through Passing" }
-- COM styles in the order the game lists them: { record bit, name }
X.COM_STYLES = { { 223, "Trickster" }, { 255, "Mazing Run" }, { 286, "Speeding Bullet" }, { 287, "Incisive Run" },
    { 288, "Long Ball Expert" }, { 289, "Early Cross" }, { 290, "Long Ranger" } }
X.GRADE_BIT = { GK = 274, CB = 268, LB = 270, RB = 272, DMF = 260, CMF = 262, LMF = 264, RMF = 266, AMF = 258,
    LWF = 253, RWF = 256, SS = 251, CF = 249 }
X.FORM = { [0] = "down", "slightly down", "steady", "slightly up", "up" }
-- v97: team role (+0x150 bits 0-4) and its level (+0x143 bits 6-7), personality sliders +0x151..+0x154
-- (signed), impact +0x155; names from the FL25/FL26 Cheat Engine tables
X.ROLES = { [0] = "None", "Youth Prospect", "Protege", "Team Player", "Playmaker", "Star Player", "Leader", "General",
    "Creator", "Maestro", "Workhorse", "Smart Player", "Fighter", "Key Player", "Superstar", "Hero", "Virtuoso",
    "Conductor", "Bandiera", "Legend", "Rising Star", "Bad Boy", "Risk-Taker" }
function X.s8(r, off) local v = r:byte(off + 1) return v >= 128 and v - 256 or v end

function X.rbit(r, b, width) return bits(r, floor(b / 8), b % 8, width or 1) end

-- player id -> record slot, rebuilt once a game day (or when the player count changes)
function X.pid_slot(cx, pid)
    local day, np = X.api_day(cx), u32(cx + OFF_PLAYER_COUNT)
    local c = X.pidx
    if not c or c.cx ~= cx or c.day ~= day or c.np ~= np then
        c = { cx = cx, day = day, np = np, slot_of = live_index(cx).slot_of }
        X.pidx = c
    end
    return c.slot_of[pid]
end

-- a player's number at his club (nil if not in the squad list)
function X.squad_number(cx, ident, pid)
    if ident == NO_CLUB or ident % 16384 >= (u32(cx + OFF_TEAM_COUNT) or 0) then return nil end
    local a = cx + OFF_TEAMS + (ident % 16384) * TEAM_STRIDE
    local list, nums = rd(a + 0x14C, 64 * 8), rd(a + 0x29A, 64 * 2)
    if not list or not nums then return nil end
    for k = 0, 63 do
        local p = u32s(list, k * 8 + 4)
        if p == 0 then return nil end
        if p == pid then return u16s(nums, k * 2) end
    end
    return nil
end

function X.player_detail(cx, r)
    local pid, pi = u32s(r, 0x30), bits(r, 0x07, 4, 4) + 1
    local ab, wfa = X.read_abilities(r), X.rbit(r, 276, 2) + 1
    local ovr = (ab and POS[pi]) and overall(ab, pi, wfa) or nil
    local d = { name = r:sub(0x39, 0x39 + 45):match("^[^%z]*"), age = bits(r, 0x1C, 0, 6), overall = ovr,
        height = r:byte(1), weight = r:byte(2), position = POS[pi],
        stronger_foot = X.rbit(r, 31) == 1 and "left" or "right",
        weak_foot_usage = X.rbit(r, 280, 2) + 1, weak_foot_accuracy = wfa,
        conditioning = X.rbit(r, 188, 3) + 1, injury_resistance = X.rbit(r, 278, 2) + 1,
        playing_style = X.STYLES[bits(r, 0x1D, 3, 5)], form = r:byte(0x147 + 1) % 8,
        fitness = r:byte(0x146 + 1) % 128,
        nationality_id = u16s(r, 0x144), nationality = X.NATIONS and X.NATIONS[u16s(r, 0x144)],
        team_role = X.ROLES[r:byte(0x150 + 1) % 32], role_level = floor(r:byte(0x143 + 1) / 64),
        personality = { team_player_lone_wolf = X.s8(r, 0x151), passion_composure = X.s8(r, 0x152),
                        technique_strength = X.s8(r, 0x153), insight_instinct = X.s8(r, 0x154) },
        impact = r:byte(0x155 + 1),
        injured_days = r:byte(0x148 + 1) }
    d.form_name = X.FORM[d.form]
    d.injured = d.injured_days > 0
    local nat = r:byte(0x144 + 1)
    d.nationality_id, d.nationality = nat, X.world(cx).nation[nat]
    d.positions = {}
    for _, p in ipairs(POS) do d.positions[p] = ({ [0] = "C", "B", "A", "A" })[X.rbit(r, X.GRADE_BIT[p], 2)] end
    if ab then
        d.abilities = {}
        for k = 1, 25 do d.abilities[ABIL[k][1]] = ab[k] end
    end
    d.skills, d.com_styles = {}, {}
    for i = 2, 47 do if X.SKILLS[i] and X.rbit(r, 284 + i) == 1 then d.skills[#d.skills + 1] = X.SKILLS[i] end end
    for _, c in ipairs(X.COM_STYLES) do if X.rbit(r, c[1]) == 1 then d.com_styles[#d.com_styles + 1] = c[2] end end
    local cy = u16s(r, 0x138)
    d.contract_end = (cy >= 2000 and cy <= 2100) and string.format("%04d-%02d-%02d", cy, r:byte(0x13B), r:byte(0x13C)) or nil
    d.weekly_wage = floor(u32s(r, 0x15C) * 100 / 52 / 100) * 100
    -- the value as the game shows it: stored value x overall now / overall at the valuation (findings 18)
    local units, mk = u32s(r, 0x174), r:byte(0x179 + 1)
    d.market_value = (ovr and mk > 0) and floor(units * ovr / mk) * 100 or units * 100
    local ident = u32s(r, 0x12C)
    if ident ~= NO_CLUB and ident >= 16384 then
        d.team_id, d.team_name = floor(ident / 16384), X.team_name(cx, ident)
        d.squad_number = X.squad_number(cx, ident, pid)
    end
    return d
end

-- the details of any player in the career; nil if the id is not found
function X.api_player_detail(cx, id)
    local slot = X.pid_slot(cx, id)
    local r = slot and rd(cx + slot * PLAYER_STRIDE, PLAYER_STRIDE)
    if not r or u32s(r, 0x30) ~= id then return nil end
    return X.player_detail(cx, r)
end

-- formation name from the role codes: defenders - DMF/CMF - LMF/RMF/AMF - forwards (empty lines dropped)
function X.formation_name(roles)
    local line = { 0, 1, 1, 1, 2, 2, 3, 3, 3, 4, 4, 4, 4 }
    local n = { 0, 0, 0, 0 }
    for k = 2, 11 do local l = line[roles[k] + 1] if l and l > 0 then n[l] = n[l] + 1 end end
    local t = {}
    for k = 1, 4 do if n[k] > 0 then t[#t + 1] = n[k] end end
    return table.concat(t, "-")
end

-- stadium, country, manager and formation of a club (layouts with a coach table only for the last two)
function X.club_detail(cx, ident, human)
    local slot = ident % 16384
    local a = cx + OFF_TEAMS + slot * TEAM_STRIDE
    local out = {}
    local st = rd(a + 0x50, 64)
    st = st and st:match("^[^%z]*")
    if st and st ~= "" then out.stadium = st end
    local c = rd(a + 0x418, 1)
    if c then out.country_id = c:byte(1) out.country = X.world(cx).nation[out.country_id] end
    local L = X.layout
    if L and L.coaches then
        local cr = rd(cx + L.coaches + slot * 0x258, 0x4B)
        if cr and u32s(cr, 0) == slot then
            local nm = cr:sub(9, 56):match("^[^%z]*")
            if nm ~= "" then out.manager = nm end
            -- +4: the coach's own id (sequential across the table, e.g. PEC Zwolle 101327), the number in
            -- common\render\symbol\coach\coach_<id>.png. Not for your club: its record keeps the coach
            -- your manager replaced.
            if ident ~= human then out.coach_id = u32s(cr, 4) end
            local roles, ok = {}, cr:byte(0x40 + 1) == 0
            for k = 1, 11 do
                roles[k] = cr:byte(0x40 + k)
                if roles[k] > 12 then ok = false end
            end
            -- your club: the formation of the live Game Plan (tactics log 23), when the layout has it
            local nt = u32(cx + OFF_TEAM_COUNT) or 0
            -- v104: your club's Game Plan is its own slot (tactics log 27)
            local lv = ident == human and L.tactics and rd(cx + L.tactics + (human % 16384) * 600 + 4, 11)
            if lv then
                ok = true
                for k = 1, 11 do
                    roles[k] = lv:byte(k)
                    if roles[k] > 12 then ok = false end
                end
                ok = ok and roles[1] == 0
            end
            if ok then
                out.formation = X.formation_name(roles)
                out.formation_roles = {}
                for k = 1, 11 do out.formation_roles[k] = POS[roles[k] + 1] end
            end
        end
    end
    if L and L.human_name and ident == human then
        local nm = rd(cx + L.human_name, 48)
        nm = nm and nm:match("^[^%z]*")
        if nm and nm ~= "" then out.manager = nm end
    end
    return out
end

-- ---------------------------------------------------------------------------------------------
-- tactics(team_id) for Technical Area (v72). Decoder written and tested by the Tactics chat
-- (FL27_staging\tactics_20261123\decoder\fl27_tactics_decode.lua, claude/fl27-tactics-log-20.md),
-- pasted here with its tables moved into X. Read only.
-- The record: layout.tactics + team slot * 600 (caps world 0x56135AC = team table + 8000 * 0x690 + 60,
-- the coach table + 0x3C; Carabao layout 0x1B074AC; stock layout not verified, so no tactics there).
-- Bytes 0..539 are the club's tactics; 540..599 belong to the next slot's manager block.
-- Your club (v104, tactics log 27, Hull career, byte for byte against the Game Plan screen): the
-- screen reads and writes the club's OWN slot. Slot index = team count (used from v73 to v103) holds
-- Aston Villa's plan (a copy of slot 13); the 25 Nov proof in the Villa career was misread.
-- Bytes 0-3 of a slot are not zero in own slots (an unknown value); byte 4 is the keeper's code 0.
X.TAC_POS = { [0]="GK","CB","LB","RB","DMF","CMF","LMF","RMF","AMF","LWF","RWF","SS","CF" }
X.TAC_STYLE = {
  { "attacking_style",  "counter_attack", "possession" },
  { "build_up",         "long_pass",      "short_pass" },
  { "attacking_area",   "wide",           "centre" },   -- 0 = wide, 1 = centre (Tactics chat, log 23)
  { "positioning",      "maintain",       "flexible" },
  { "defensive_style",  "frontline_pressure", "all_out_defence" },
  { "containment_area", "centre",         "wide" },
  { "pressuring",       "aggressive",     "conservative" },
}
X.TAC_SLIDER = { "support_range", "attack_numbers", "defensive_line", "compactness", "defence_numbers" }
X.TAC_PHASE = { "kick_off", "in_possession", "out_of_possession" }

-- raw: string of at least 540 bytes (the slot as read from memory). Returns a table, or nil + reason.
function X.tactics_decode(raw)
  local POS, STYLE, SLIDER, PHASE = X.TAC_POS, X.TAC_STYLE, X.TAC_SLIDER, X.TAC_PHASE
  if type(raw) ~= "string" or #raw < 540 then return nil, "record too short" end
  local function b(off) return string.byte(raw, off + 1) end   -- string.byte is 1-based
  local t = { presets = {}, raw_hex = nil }
  for p = 0, 2 do
    local o = 4 + 160 * p
    local pr = { formations = {}, styles = {}, instructions = {}, sliders = {} }
    for f = 0, 2 do
      local fo = o + 33 * f
      local slots = {}
      for s = 0, 10 do
        local code = b(fo + s)
        slots[s + 1] = { code = code, position = POS[code] or "?", y = b(fo + 11 + 2 * s), x = b(fo + 12 + 2 * s) }
      end
      pr.formations[PHASE[f + 1]] = slots
    end
    for i, d in ipairs(STYLE) do
      local v = b(o + 99 + i - 1)
      pr.styles[d[1]] = { value = v, name = d[v + 2] or "?" }
    end
    for k = 0, 3 do
      local io = o + 108 + 8 * k
      local bytes8 = {}
      for j = 0, 7 do bytes8[j + 1] = b(io + j) end
      pr.instructions[k + 1] = { id = bytes8[1], kind = (k < 2) and "attacking" or "defensive", bytes = bytes8 }
    end
    for i, nm in ipairs(SLIDER) do pr.sliders[nm] = b(o + 140 + i - 1) end
    pr.fluid_formation = b(o + 156)
    t.presets[p + 1] = pr
  end
  t.lineup = {}
  for i = 0, 39 do t.lineup[i + 1] = b(484 + i) end      -- squad indices, XI first; 255 = empty
  t.takers = {}
  for i = 0, 5 do t.takers[i + 1] = b(524 + i) end
  t.join_attack = { b(530), b(531), b(532) }              -- squad indices, 255 = none
  t.captain = b(533)
  t.switch_preset_tactics = b(537)
  local hx = {}
  for i = 1, 600 do hx[i] = string.format("%02x", string.byte(raw, i) or 0) end
  t.raw_hex = table.concat(hx)
  return t
end

-- the Tactics chat's make_tactics wrapper, on this module's helpers: the team slot comes from the
-- world cache (team id -> slot, checked against the team count), the context is looked up per call
-- (a new career moves it). Returns the decoded record, or nil + reason.
function X.api.tactics(team_id)
    local cx, human = X.api_human()
    if not human then return nil, "no career loaded" end
    local off = X.layout and X.layout.tactics
    if not off then return nil, "tactics offset not verified for this layout" end
    local slot = X.world(cx).slot_of[tonumber(team_id) or -1]
    local nt = u32(cx + OFF_TEAM_COUNT) or 0
    if not slot or slot >= nt then return nil, "team not in this career" end
    local live = slot == human % 16384
    local t, err = X.tactics_decode(rd(cx + off + slot * 600, 600))
    if t then t.team_id, t.slot, t.game_plan = tonumber(team_id), slot, live end
    if t and live then X.tac_names(cx, human, t) end
    return t, err
end

-- v110: a squad-list entry is (player key, player id); the key is the dword at record +0x2C, which
-- is the record's slot for most players but not for some (save 8: 655 of 45,370 entries, e.g.
-- 0xDE7CAB42 for slot 43842). Resolve the slot by the key when it checks out, else by the id.
function X.list_slot(cx, key, pid, np)
    if key < np then
        local p = u32(cx + key * PLAYER_STRIDE + 0x30)
        if p == pid then return key end
    end
    return X.pid_slot(cx, pid)
end

-- v111: a slot from a stats table or a match entry, checked; else found by id (nil if unknown)
function X.slot_of(cx, slot, pid)
    if slot then
        local np = u32(cx + OFF_PLAYER_COUNT) or 0
        if slot < np and u32(cx + slot * PLAYER_STRIDE + 0x30) == pid then return slot end
    end
    return X.pid_slot(cx, pid)
end

-- your club's squad list: squad index (0-based) -> { player_id, record address }
function X.squad_index(cx, ident)
    local list = rd(cx + OFF_TEAMS + (ident % 16384) * TEAM_STRIDE + 0x14C, 64 * 8)
    local np, out = u32(cx + OFF_PLAYER_COUNT) or 0, {}
    for k = 0, list and 63 or -1 do
        local slot, pid = u32s(list, k * 8), u32s(list, k * 8 + 4)
        if pid == 0 then break end
        out[k] = { player_id = pid, slot = X.list_slot(cx, slot, pid, np) }
    end
    return out
end

-- v77: names for your club's line-up and join attack (squad indices point into the squad list
-- at team + 0x14C; in the live Game Plan the game re-maps them when the squad changes, seen in the
-- PSG career: findings 58)
function X.tac_names(cx, human, t)
    local sq = X.squad_index(cx, human)
    local function one(idx, k)
        if idx == 255 then return nil end
        local e = sq[idx]
        local row = { squad_index = idx }
        if k then row.slot = k end
        if e then
            row.player_id = e.player_id
            local r = e.slot and rd(cx + e.slot * PLAYER_STRIDE, 0x70)
            if r and u32s(r, 0x30) == e.player_id then
                row.name = r:sub(0x39, 0x39 + 45):match("^[^%z]*")
                row.position = POS[bits(r, 0x07, 4, 4) + 1]
            end
        end
        return row
    end
    t.lineup_players, t.join_attack_players = {}, {}
    for k = 1, 40 do
        local row = one(t.lineup[k], k)
        if row then
            if k <= 11 then row.role = t.presets[1].formations.kick_off[k].position end
            t.lineup_players[#t.lineup_players + 1] = row
        end
    end
    for k = 1, 3 do t.join_attack_players[k] = one(t.join_attack[k]) or false end
    t.captain_player = one(t.captain) or false
end

-- ---------------------------------------------------------------------------------------------
-- Search by name for Technical Area (v74): find_players(text, limit), find_clubs(text, limit).
-- Case and accents are ignored ("odegaard" finds Ødegaard); every word of the text must appear in
-- the name. Exact name first, then whole-word matches, then names starting with the text, then the
-- rest; players by market value within each group, clubs with a league first, then by name.
X.FOLD = { ["à"]="a",["á"]="a",["â"]="a",["ã"]="a",["ä"]="a",["å"]="a",["ą"]="a",["ă"]="a",["æ"]="ae",
    ["À"]="a",["Á"]="a",["Â"]="a",["Ã"]="a",["Ä"]="a",["Å"]="a",["Æ"]="ae",
    ["ç"]="c",["ć"]="c",["č"]="c",["Ç"]="c",["Ć"]="c",["Č"]="c",["ď"]="d",["đ"]="d",["Đ"]="d",["ð"]="d",
    ["è"]="e",["é"]="e",["ê"]="e",["ë"]="e",["ę"]="e",["ě"]="e",["È"]="e",["É"]="e",["Ê"]="e",["Ë"]="e",
    ["ğ"]="g",["Ğ"]="g",["ì"]="i",["í"]="i",["î"]="i",["ï"]="i",["ı"]="i",["Ì"]="i",["Í"]="i",["Î"]="i",["Ï"]="i",["İ"]="i",
    ["ł"]="l",["Ł"]="l",["ñ"]="n",["ń"]="n",["ň"]="n",["Ñ"]="n",["Ń"]="n",
    ["ò"]="o",["ó"]="o",["ô"]="o",["õ"]="o",["ö"]="o",["ø"]="o",["ő"]="o",["Ò"]="o",["Ó"]="o",["Ô"]="o",["Õ"]="o",["Ö"]="o",["Ø"]="o",
    ["ř"]="r",["Ř"]="r",["ś"]="s",["š"]="s",["ş"]="s",["ș"]="s",["ß"]="ss",["Ś"]="s",["Š"]="s",["Ş"]="s",["Ș"]="s",
    ["ţ"]="t",["ț"]="t",["ť"]="t",["Ţ"]="t",["Ț"]="t",["ù"]="u",["ú"]="u",["û"]="u",["ü"]="u",["ů"]="u",["ű"]="u",
    ["Ù"]="u",["Ú"]="u",["Û"]="u",["Ü"]="u",["ý"]="y",["ÿ"]="y",["Ý"]="y",["ź"]="z",["ż"]="z",["ž"]="z",["Ź"]="z",["Ż"]="z",["Ž"]="z" }

function X.fold(text)
    return (tostring(text):gsub("[\192-\223][\128-\191]", X.FOLD):lower():gsub("[%-%.']", " "))
end

function X.match_words(key, words)
    for _, w in ipairs(words) do if not key:find(w, 1, true) then return false end end
    return true
end

-- 0 exact name, 1 every word a whole word of the name, 2 name starts with the text, 3 anywhere
function X.name_rank(key, q, words)
    if key == q then return 0 end
    local pad, whole = " " .. key .. " ", true
    for _, w in ipairs(words) do if not pad:find(" " .. w .. " ", 1, true) then whole = false break end end
    if whole then return 1 end
    return key:sub(1, #q) == q and 2 or 3
end

function X.words(text)
    local w = {}
    for x in X.fold(text):gmatch("%S+") do w[#w + 1] = x end
    return w
end

-- every player's name, folded, rebuilt once a game day (or when the player count changes)
function X.name_index(cx)
    local day, np = X.api_day(cx), u32(cx + OFF_PLAYER_COUNT) or 0
    local c = X.names
    if c and c.cx == cx and c.day == day and c.np == np then return c end
    local slot_of = live_index(cx).slot_of
    c = { cx = cx, day = day, np = np, rows = {} }
    for i0 = 0, np - 1, 2000 do
        local n = math.min(2000, np - i0)
        local blk = rd(cx + i0 * PLAYER_STRIDE, n * PLAYER_STRIDE)
        if blk then
            for k = 0, n - 1 do
                local o = k * PLAYER_STRIDE
                local pid = u32s(blk, o + 0x30)
                if pid ~= 0 and slot_of[pid] == i0 + k then
                    local nm = blk:sub(o + 0x39, o + 0x39 + 45):match("^[^%z]*")
                    if nm ~= "" then c.rows[#c.rows + 1] = { pid = pid, slot = i0 + k, name = nm, key = X.fold(nm) } end
                end
            end
        end
    end
    X.names = c
    return c
end

function X.api.find_players(text, limit)
    local cx, human = X.api_human()
    if not human then return nil, "no career loaded" end
    local words = X.words(text or "")
    if #words == 0 then return nil, "empty search" end
    limit = math.max(1, math.min(tonumber(limit) or 20, 100))
    local q = table.concat(words, " ")
    local hits = {}
    for _, r in ipairs(X.name_index(cx).rows) do
        if X.match_words(r.key, words) then
            local rank = X.name_rank(r.key, q, words)
            hits[#hits + 1] = { r = r, rank = rank, value = u32(cx + r.slot * PLAYER_STRIDE + 0x174) or 0 }
        end
    end
    table.sort(hits, function(a, b)
        if a.rank ~= b.rank then return a.rank < b.rank end
        if a.value ~= b.value then return a.value > b.value end
        return a.r.pid < b.r.pid
    end)
    local out = {}
    for k = 1, math.min(limit, #hits) do
        local r = hits[k].r
        local rec = rd(cx + r.slot * PLAYER_STRIDE, PLAYER_STRIDE)
        if rec then
            local pi = bits(rec, 0x07, 4, 4) + 1
            local ab = X.read_abilities(rec)
            local ident = u32s(rec, 0x12C)
            out[#out + 1] = { player_id = r.pid, name = r.name, age = bits(rec, 0x1C, 0, 6), position = POS[pi],
                overall = (ab and POS[pi]) and overall(ab, pi, X.rbit(rec, 276, 2) + 1) or nil,
                team_id = (ident ~= NO_CLUB and ident >= 16384) and floor(ident / 16384) or nil,
                team_name = (ident ~= NO_CLUB and ident >= 16384) and X.team_name(cx, ident) or nil }
        end
    end
    out.total = #hits
    return out
end

function X.api.find_clubs(text, limit)
    local cx, human = X.api_human()
    if not human then return nil, "no career loaded" end
    local words = X.words(text or "")
    if #words == 0 then return nil, "empty search" end
    limit = math.max(1, math.min(tonumber(limit) or 20, 100))
    local q = table.concat(words, " ")
    local w = X.world(cx)
    local hits = {}
    for tid, ident in pairs(w.ident_of) do
        local nm = X.team_name(cx, ident)
        local key = nm and X.fold(nm)
        if key and X.match_words(key, words) then
            local lid = w.lid_of[ident % 16384]
            hits[#hits + 1] = { team_id = tid, name = nm, league_id = lid,
                rank = X.name_rank(key, q, words) }
        end
    end
    table.sort(hits, function(a, b)
        if a.rank ~= b.rank then return a.rank < b.rank end
        if (a.league_id ~= nil) ~= (b.league_id ~= nil) then return a.league_id ~= nil end
        return a.name < b.name
    end)
    local out = {}
    for k = 1, math.min(limit, #hits) do
        local h = hits[k]
        local c = rd(cx + OFF_TEAMS + (w.ident_of[h.team_id] % 16384) * TEAM_STRIDE + 0x418, 1)
        out[k] = { team_id = h.team_id, name = h.name, league_id = h.league_id,
            league_name = h.league_id and w.leagues[h.league_id] and w.leagues[h.league_id].name or nil,
            country = c and w.nation[c:byte(1)] or nil }
    end
    out.total = #hits
    return out
end

-- ---------------------------------------------------------------------------------------------
-- Research (v74): the game's per-player match statistics block, as documented by PES M (Fabian
-- Zettl, MIT; pesm-coaching-zone src/stats.rs). Not in the career block: somewhere in the heap.
-- Layout: two sides 0x59650 apart, 40 records of 0x2134 bytes each; a record is u32 head (low 16
-- bits 65533 home / 65534 away), u32 player id, then for every kind k nine u32 at +8 + k * 36
-- (six 15-minute sections, stoppage, extra time 1 and 2). Slots 0..10 are the starting eleven.
-- statfind: finds the block by one of your starting players (from your live Game Plan line-up),
-- logs what it reads and saves the block to modules\fl27_statblock_<time>.bin. statread: reads
-- the last place found again, without a search. Both are on demand only (a search can take a few
-- seconds).
X.SB = { rec = 0x2134, side = 0x59650, slots = 40 }
X.SB_KINDS = { goals = 0, own_goals = 1, assists = 4, shots = 6, shots_on_target = 17, penalties = 21,
    passes = 22, passes_completed = 23, crosses = 30, tackles_won = 50, fouls = 55, offsides = 56,
    yellow = 57, red = 58, free_kicks = 61, corners = 63, touches = 67, interceptions = 78, saves = 133 }

function X.sb_head(s, o, side)
    local h = u32s(s, o)
    return h % 65536 == 65533 + side and floor(h / 65536) ~= 0xFFFF
end

-- the block at base: { [0] = home rows, [1] = away rows }, or nil when it is not a block
function X.sb_read(base)
    local R, out = X.SB, { [0] = {}, [1] = {} }
    for side = 0, 1 do
        local s = X.read_safe(base + side * R.side, R.slots * R.rec)
        if not s or #s < R.slots * R.rec then return nil end
        for i = 0, R.slots - 1 do
            local o = i * R.rec
            local pid = u32s(s, o + 4)
            if X.sb_head(s, o, side) and pid >= 1 and pid < 1000000 then
                local t = { slot = i, player_id = pid }
                for nm, k in pairs(X.SB_KINDS) do
                    local v = 0
                    for sec = 0, 7 do v = v + u32s(s, o + 8 + k * 36 + sec * 4) end
                    t[nm] = v
                end
                out[side][#out[side] + 1] = t
            end
        end
        if #out[side] == 0 or out[side][1].slot ~= 0 then return nil end
    end
    return out
end

function X.sb_report(base, tag)
    local b = X.sb_read(base)
    if not b then journal("ai_transfers: %s: no statistics block at %X", tag, base) return end
    local function side_line(rows)
        local g, og, passes, shots = 0, 0, 0, 0
        local ids = {}
        for _, t in ipairs(rows) do
            g, og, passes, shots = g + t.goals, og + t.own_goals, passes + t.passes, shots + t.shots
            if t.slot < 11 then ids[#ids + 1] = t.player_id end
        end
        return g, og, passes, shots, table.concat(ids, " ")
    end
    local hg, hog, hp, hs, hx = side_line(b[0])
    local ag, aog, ap, as, ax = side_line(b[1])
    journal("ai_transfers: %s: block at %X, score %d-%d, passes %d-%d, shots %d-%d, %d and %d players; home XI %s; away XI %s",
        tag, base, hg + aog, ag + hog, hp, ap, hs, as, #b[0], #b[1], hx, ax)
    for side = 0, 1 do
        for _, t in ipairs(b[side]) do
            if t.touches > 0 or t.passes > 0 then
                journal("ai_transfers:   %s slot %d id %d: goals %d assists %d shots %d/%d passes %d/%d crosses %d tackles %d interceptions %d fouls %d cards %d/%d saves %d touches %d",
                    side == 0 and "home" or "away", t.slot, t.player_id, t.goals, t.assists, t.shots_on_target, t.shots,
                    t.passes_completed, t.passes, t.crosses, t.tackles_won, t.interceptions, t.fouls, t.yellow, t.red, t.saves, t.touches)
            end
        end
    end
    -- the whole block, for checking offline
    local f = io.open(string.format("%smodules\\fl27_statblock_%s.bin", sider_dir, os.date("%H%M%S")), "wb")
    if f then
        local n = X.SB.side + X.SB.slots * X.SB.rec
        for o = 0, n - 1, 0x10000 do
            local k = math.min(0x10000, n - o)
            local chunk = X.read_safe(base + o, k)
            if chunk and #chunk < k then chunk = chunk .. string.rep("\0", k - #chunk) end
            f:write(chunk or string.rep("\0", k))
        end
        f:close()
    end
end

-- set_manager_club(team_id) (v93, for TA: an offer the user accepted). Queued now, carried out at
-- the next ML day change: the club's identity goes into the main club field and the three backups,
-- and the managed-club flag (team record +0x41D: 00 for your club, FF for all others) moves to it,
-- as the game did on the real move to Hull (findings 70/71). The manager contract record is left
-- as the game leaves it. This module then sees an ordinary job change: career files carried,
-- fl27_ai_follow.txt line, loans of the old club keep running. Left as the game had it: the
-- calendar list of cup matches and events (+0x42EDCEC), so the old club's cup matches stay listed
-- (the game passes those dates) and the new club's cup matches are not added; the shared transfer
-- budget and wage ceiling fields. Returns true, info or false, reason.
function X.api.set_manager_club(team_id)
    local cx, human = X.api_human()
    if not cx then return false, "no career loaded" end
    if not human or human == NO_CLUB or human == 0 then return false, "your club is not known" end
    if not X.layout or not X.layout.human_alt then return false, "the club fields are not known in this layout" end
    if X.match_busy(cx) then return false, "a match is being set up or played" end
    local id = tonumber(team_id)
    local ident = id and X.world(cx).ident_of[id]
    if not ident then return false, "unknown team id" end
    if ident == human then return false, "you already manage that club" end
    if u16s(rd(cx + OFF_TEAMS + (ident % 16384) * TEAM_STRIDE + 0x2EC, 2), 0) == 65535 then return false, "not a league club" end
    X.pending_club = { ident = ident, day = X.api_day(cx), from = human }
    journal("ai_transfers: set_manager_club: %s -> %s, carried out at the next day change", X.team_name(cx, human), X.team_name(cx, ident))
    return true, { from = X.team_name(cx, human), to = X.team_name(cx, ident), applies = "next day change" }
end

function X.api.cancel_manager_club()
    if not X.pending_club then return false, "nothing pending" end
    X.pending_club = nil
    journal("ai_transfers: set_manager_club cancelled")
    return true
end

function X.apply_club(cx)
    local p = X.pending_club
    local day = X.api_day(cx)
    if not day or day <= p.day or X.match_busy(cx) then return end
    local human = X.human_live(cx)
    if human ~= p.from then
        X.pending_club = nil
        journal("ai_transfers: set_manager_club dropped: your club changed before the day change (now %s)", human and X.team_name(cx, human) or "none")
        return
    end
    local L = X.layout
    for _, o in ipairs({ OFF_HUMAN, L.human_alt[1], L.human_alt[2], L.human_alt[3] }) do X.poke(cx + o, memory.pack("u32", p.ident)) end
    local nt = u32(cx + OFF_TEAM_COUNT) or 0
    local raw = rd(cx + OFF_TEAMS, nt * TEAM_STRIDE)
    for i = 0, (raw and nt or 0) - 1 do
        if raw:byte(i * TEAM_STRIDE + 0x41D + 1) ~= 0xFF then X.poke(cx + OFF_TEAMS + i * TEAM_STRIDE + 0x41D, "\255") end
    end
    X.poke(cx + OFF_TEAMS + (p.ident % 16384) * TEAM_STRIDE + 0x41D, "\0")
    X.pending_club = nil
    journal("ai_transfers: set_manager_club carried out: you now manage %s (club fields and managed-club flag written)", X.team_name(cx, p.ident))
end

-- Technical Area's training ground (v95; design: claude/fl27-growth-and-training-analysis.md)
X.TRAIN_GROUPS = {
    finishing = { "finishing", "attacking_awareness", "kicking_power" },
    passing = { "low_pass", "lofted_pass", "curl" },
    dribbling = { "dribbling", "ball_control", "tight_possession" },
    defending = { "defensive_awareness", "ball_winning", "aggression" },
    aerial = { "heading", "jump" },
    speed = { "speed", "acceleration" },
    strength = { "physical_contact", "balance", "stamina" },
    setpieces = { "place_kicking", "curl", "kicking_power" },
    goalkeeping = { "gk_awareness", "catching", "clearing", "reflexes", "gk_reach" },
}

function X.trainpaid_path(hid) return string.format("%smodules\\fl27_ai_trainpaid_%s.txt", sider_dir, X.ftag(hid)) end

-- what training_step paid: rows[season][pid] = { steps, overall points }
function X.load_paid(hid)
    if X.tp and X.tp.hid == hid then return X.tp.rows end
    local rows = {}
    local f = open_read(X.trainpaid_path(hid))
    if f then
        for line in f:lines() do
            local pid, s, n, o = line:match("^(%d+)|(%d+)|(%d+)|(%-?%d+)")
            if pid then
                s = tonumber(s)
                rows[s] = rows[s] or {}
                rows[s][tonumber(pid)] = { tonumber(n), tonumber(o) }
            end
        end
        f:close()
    end
    X.tp = { hid = hid, rows = rows }
    return rows
end

function X.save_paid(hid)
    local rows = X.load_paid(hid)
    rewrite(X.trainpaid_path(hid), function(f)
        f:write("# player id|season (July year it began)|steps paid|overall points paid\n")
        for s, t in pairs(rows) do
            for pid, v in pairs(t) do f:write(string.format("%d|%d|%d|%d\n", pid, s, v[1], v[2])) end
        end
    end)
end

-- TA's season export: modules\technical_area\train_out_<career key>_<season>.txt (kept on 1 July),
-- else the live train_out_<career key>.txt. Returns in[pid] = { steps, sharp, tired, lost } (nil
-- when no file: then your club gets the plain rule) and paid[pid] = overall points paid that season.
function X.load_training(hid, season)
    local tag = X.ftag(hid)
    local f
    for _, nm in ipairs({ tag .. "_" .. season, tag .. "_" .. (season + 1), tag }) do
        f = open_read(string.format("%smodules\\technical_area\\train_out_%s.txt", sider_dir, nm))
        if f then journal("ai_transfers: ratings: training from train_out_%s.txt", nm) break end
    end
    local tin
    if f then
        tin = {}
        for line in f:lines() do
            local c = {}
            for v in (line .. "|"):gmatch("([^|]*)|") do c[#c + 1] = v end
            local pid = tonumber(c[1])
            if pid and #c >= 9 then
                tin[pid] = { steps = tonumber(c[6]) or 0, sharp = tonumber(c[7]), tired = tonumber(c[8]), lost = tonumber(c[9]) or 0 }
            end
        end
        f:close()
    else
        journal("ai_transfers: ratings: no Technical Area training file for season %d, your club gets the plain rule", season)
        tin = {}
    end
    local paid = {}
    for pid, v in pairs(X.load_paid(hid)[season] or {}) do paid[pid] = v[2] end
    return tin, paid
end

-- training_step(player_id, group, q): +1 on the two or three lowest abilities of the group (not
-- above 99), refused when his overall would pass the ceiling: his potential, or potential + 1 when
-- q >= 0.85 and he is 23 or under. Your players only, not during a match. Returns true,
-- { overall_before, overall_after, abilities = { name = new value } } or false, reason.
function X.api.training_step(player_id, group, q)
    local names = X.TRAIN_GROUPS[tostring(group or ""):lower()]
    if not names then return false, "unknown group" end
    q = tonumber(q) or 0
    local pa, r = X.own_record(player_id)
    if not pa then return false, r end
    local cx, human = X.api_human()
    local id = tonumber(player_id)
    local ab = X.read_abilities(r)
    if not ab then return false, "abilities could not be read" end
    local pi = bits(r, 0x07, 4, 4) + 1
    local wf = bits(r, 0x22, 4, 2) + 1
    local age = bits(r, 0x1C, 0, 6)
    local before = overall(ab, pi, wf)
    local idx = {}
    for k = 1, 25 do
        for _, n in ipairs(names) do if ABIL[k][1] == n and ab[k] < 99 then idx[#idx + 1] = k end end
    end
    if #idx == 0 then return false, "every ability of that group is at 99" end
    table.sort(idx, function(a, b) if ab[a] ~= ab[b] then return ab[a] < ab[b] end return a < b end)
    local nab, up = {}, {}
    for k = 1, 25 do nab[k] = ab[k] end
    for j = 1, math.min(#names >= 3 and 3 or 2, #idx) do nab[idx[j]] = nab[idx[j]] + 1 end
    local after = overall(nab, pi, wf)
    local hid = floor(human / 16384)
    local _, _, p3 = X.api_potential(hid, id)
    local pot = p3 or X.rating_potential(before, age, 0.5, 0.5)
    local ceil = floor(pot) + ((q >= 0.85 and age <= 23) and 1 or 0)
    if after > ceil then return false, string.format("at his ceiling (%d)", ceil) end
    X.poke(pa, X.pack_abilities(r, nab))
    for k = 1, 25 do if nab[k] ~= ab[k] then up[ABIL[k][1]] = nab[k] end end
    local d = rd(cx + OFF_DATE, 4)
    local y, mo = memory.unpack("u16", d:sub(1, 2)), d:byte(3)
    local season = (mo >= 7) and y or y - 1
    local rows = X.load_paid(hid)
    rows[season] = rows[season] or {}
    local v = rows[season][id] or { 0, 0 }
    rows[season][id] = { v[1] + 1, v[2] + (after - before) }
    X.save_paid(hid)
    X.touch(id, "rating")
    journal("ai_transfers: training_step: %s (%d) %s, overall %d -> %d (step %d this season)", r:sub(0x39, 0x39 + 45):match("^[^%z]*"),
        id, tostring(group), before, after, v[1] + 1)
    return true, { overall_before = before, overall_after = after, abilities = up }
end

-- training steps paid this season: { steps, overall } for one player
function X.api.training_paid(player_id)
    local cx, human = X.api_human()
    if not human then return nil end
    local d = rd(cx + OFF_DATE, 4)
    local y, mo = memory.unpack("u16", d:sub(1, 2)), d:byte(3)
    local v = (X.load_paid(floor(human / 16384))[(mo >= 7) and y or y - 1] or {})[tonumber(player_id)]
    return { steps = v and v[1] or 0, overall = v and v[2] or 0 }
end

-- add_position(player_id, POS): a learned position at grade B (30 Nov); refused when he
-- already has it at B or A. Grades: 2 bits per position (2 = A, 1 = B, 0 = C).
function X.api.add_position(player_id, pos)
    pos = tostring(pos or ""):upper()
    local b = X.GRADE_BIT[pos]
    if not b then return false, "unknown position" end
    local pa, r = X.own_record(player_id)
    if not pa then return false, r end
    local g = X.rbit(r, b, 2)
    if g >= 1 then return false, string.format("he already plays %s (grade %s)", pos, g == 2 and "A" or "B") end
    local byte = floor(b / 8)
    local v = r:byte(byte + 1) + (r:byte(byte + 2) or 0) * 256
    local sh = b % 8
    v = v - band(v, lshift(3, sh)) + lshift(1, sh)
    X.poke(pa + byte, string.char(v % 256, floor(v / 256) % 256))
    local r2 = rd(pa, PLAYER_STRIDE)
    if X.rbit(r2, b, 2) ~= 1 then return false, "write not confirmed" end
    journal("ai_transfers: add_position: %s (%d) can now play %s (grade B)", r:sub(0x39, 0x39 + 45):match("^[^%z]*"), tonumber(player_id), pos)
    return true
end

-- set_playing_style(player_id, name) (v116): TA's playing-style training ends here. The style is
-- 5 bits at +0x1D bits 3-7 (X.STYLES index); only a player of your club, never "None".
function X.api.set_playing_style(player_id, name)
    local si
    for k = 1, #X.STYLES do if X.STYLES[k] == name then si = k end end
    if not si then return false, "unknown playing style" end
    local pa, r = X.own_record(player_id)
    if not pa then return false, r end
    local old = X.STYLES[bits(r, 0x1D, 3, 5)] or "?"
    if old == name then return false, "he already has that style" end
    X.poke(pa + 0x1D, string.char(r:byte(0x1D + 1) % 8 + si * 8))
    if bits(rd(pa, PLAYER_STRIDE), 0x1D, 3, 5) ~= si then return false, "write not confirmed" end
    journal("ai_transfers: set_playing_style: %s (%d) %s -> %s", r:sub(0x39, 0x39 + 45):match("^[^%z]*"), tonumber(player_id), old, name)
    return true
end

-- manager_offers() (v119, TA thread 13 Dec): the game's job offers to you, read only. Offsets per
-- layout (only the GigaPack world is known, from the TA thread's dumps offer0/offer1 and off1-off4):
-- list = 30 u32 team idents ((team id << 14) | slot), FFFFFFFF = end; accepted = byte, 1 after an
-- offer is accepted (written when the offers screen is left); date = u16 year, month, day after the
-- list (2027-01-01 in the Roma dumps, FFFF when there were never offers). The Roma dumps list four
-- clubs while the game's screen showed one: what tells them apart is not known yet.
X.MGR_OFFERS = { ["Mod Studio caps (GigaPack world)"] = { list = 0x4303FA0, n = 30, accepted = 0x4262574, date = 0x4304018 } }
function X.api.manager_offers()
    local cx, human = X.api_human()
    if not human then return nil, "no career loaded" end
    local L = X.layout and X.MGR_OFFERS[X.layout.name]
    if not L then return nil, "job offers not known for this layout" end
    local raw, acc, d = rd(cx + L.list, L.n * 4), rd(cx + L.accepted, 1), rd(cx + L.date, 4)
    if not (raw and acc and d) then return nil, "unreadable" end
    local nt = u32(cx + OFF_TEAM_COUNT) or 0
    local out = { accepted = acc:byte(1) == 1, offers = {} }
    local y = memory.unpack("u16", d:sub(1, 2))
    if y ~= 0xFFFF then out.list_date = string.format("%04d-%02d-%02d", y, d:byte(3), d:byte(4)) end
    for k = 0, L.n - 1 do
        local ident = u32s(raw, k * 4)
        if ident == 0xFFFFFFFF then break end
        local slot = ident % 16384
        -- a valid entry names a team whose record carries the same ident
        if slot < nt and u32(cx + OFF_TEAMS + slot * TEAM_STRIDE) == ident then
            out.offers[#out.offers + 1] = { team_id = floor(ident / 16384), name = X.team_name(cx, ident) }
        end
    end
    return out
end

-- add_manager_offer(team_id) (v119, 13 Dec "can we also create offers?"): puts the club in
-- the game's job offer list at the first free entry. Only the list is written (the date beside it
-- is left alone: the Hull offer was listed with FFFF there). Unproven in game: test on a copy save.
function X.api.add_manager_offer(team_id)
    local cx, human = X.api_human()
    if not human then return false, "no career loaded" end
    local L = X.layout and X.MGR_OFFERS[X.layout.name]
    if not L then return false, "job offers not known for this layout" end
    if X.match_busy(cx) then return false, "a match is being set up or played" end
    local tid = tonumber(team_id)
    local slot = tid and X.world(cx).slot_of[tid]
    if not slot then return false, "unknown club" end
    local ident = tid * 16384 + slot
    if u32(cx + OFF_TEAMS + slot * TEAM_STRIDE) ~= ident then return false, "club record does not match" end
    if ident == human then return false, "that is your own club" end
    local raw = rd(cx + L.list, L.n * 4)
    if not raw then return false, "unreadable" end
    local free
    for k = 0, L.n - 1 do
        local v = u32s(raw, k * 4)
        if v == ident then return false, "that club has already made you an offer" end
        if v == 0xFFFFFFFF then free = k break end
    end
    if not free then return false, "the offer list is full" end
    X.poke(cx + L.list + free * 4, memory.pack("u32", ident))
    if u32(cx + L.list + free * 4) ~= ident then return false, "write not confirmed" end
    journal("ai_transfers: add_manager_offer: %s (%d) added to your job offers (entry %d)", X.team_name(cx, ident), tid, free)
    return true
end

-- make_manager_offers(flag) (v122): asks the game to run its own job offer round for you now
-- (0xFD2780 through the runner above; the game picks the clubs, up to 3). It runs at the next pass
-- of the game thread through the transfer hook. Returns true when asked, false + reason; call again
-- to see "running"/"done". UNPROVEN in game: test on a copy save.
function X.api.make_manager_offers(flag)
    if not X.ocave then return false, "the job offer runner is not installed" end
    local cx, human = X.api_human()
    if not human then return false, "no career loaded" end
    if X.match_busy(cx) then return false, "a match is being set up or played" end
    local st = rd(X.ocave + X.OCAVE_CTRL, 1):byte(1)
    if st == 1 or st == 2 then return false, "running" end
    if st == 3 then journal("ai_transfers: make_manager_offers: the game's job offer round ran") end
    memory.write(X.ocave + X.OCAVE_CTRL + 1, string.char(flag == 1 and 1 or 0, 0, 0))
    memory.write(X.ocave + X.OCAVE_CTRL, "\1")
    journal("ai_transfers: make_manager_offers: asked the game for a job offer round (flag %d)", flag == 1 and 1 or 0)
    return true
end
function X.api.make_manager_offers_state()
    if not X.ocave then return nil end
    return ({ [0] = "idle", "asked", "running", "done" })[rd(X.ocave + X.OCAVE_CTRL, 1):byte(1)]
end

-- answer_manager_offer(team_id, answer) (v125): answer = "accept" (that club's offer becomes the one
-- you accepted, as the offer screen's Accept does) or "cancel" (take back an acceptance; team_id is
-- not needed). Runs at the next pass of the game thread; make_manager_offers_state() says when.
-- The game still holds the move until the season ends. UNPROVEN in game: test on a copy save.
function X.api.answer_manager_offer(team_id, answer)
    if not X.ocave then return false, "the job offer runner is not installed" end
    if answer ~= "accept" and answer ~= "cancel" then return false, "answer must be accept or cancel" end
    local cx, human = X.api_human()
    if not human then return false, "no career loaded" end
    if X.match_busy(cx) then return false, "a match is being set up or played" end
    local st = rd(X.ocave + X.OCAVE_CTRL, 1):byte(1)
    if st == 1 or st == 2 then return false, "running" end
    local c = X.ocave + X.OCAVE_CTRL
    if answer == "accept" then
        local tid = tonumber(team_id)
        local slot = tid and X.world(cx).slot_of[tid]
        if not slot then return false, "unknown club" end
        local ident = tid * 16384 + slot
        if u32(cx + OFF_TEAMS + slot * TEAM_STRIDE) ~= ident then return false, "club record does not match" end
        if ident == human then return false, "that is your own club" end
        memory.write(c + 8, memory.pack("u32", ident))
        memory.write(c + 1, "\0\2\0")
        journal("ai_transfers: answer_manager_offer: asked the game to accept the offer from %s (%d)", X.team_name(cx, ident), tid)
    else
        memory.write(c + 1, "\0\3\0")
        journal("ai_transfers: answer_manager_offer: asked the game to take back your acceptance")
    end
    memory.write(c, "\1")
    return true
end

-- make_manager_offer(team_id) (v123): asks the game to make you ONE job offer from that club, with
-- the call its own season-end offers use (job 1 of the runner above). Runs at the next pass of the
-- game thread. Returns true when asked, false + reason; make_manager_offers_state() says when it ran.
-- UNPROVEN in game: test on a copy save.
function X.api.make_manager_offer(team_id)
    if not X.ocave then return false, "the job offer runner is not installed" end
    local cx, human = X.api_human()
    if not human then return false, "no career loaded" end
    if X.match_busy(cx) then return false, "a match is being set up or played" end
    local st = rd(X.ocave + X.OCAVE_CTRL, 1):byte(1)
    if st == 1 or st == 2 then return false, "running" end
    local tid = tonumber(team_id)
    local slot = tid and X.world(cx).slot_of[tid]
    if not slot then return false, "unknown club" end
    local ident = tid * 16384 + slot
    if u32(cx + OFF_TEAMS + slot * TEAM_STRIDE) ~= ident then return false, "club record does not match" end
    if ident == human then return false, "that is your own club" end
    local key = rd(cx + OFF_TEAMS + (human % 16384) * TEAM_STRIDE + 0x28C, 8)
    local date = rd(base + X.RVA_OFFER_DATE, 4)
    if not key or not date then return false, "unreadable" end
    local c = X.ocave + X.OCAVE_CTRL
    memory.write(c + 8, memory.pack("u32", ident) .. memory.pack("u32", human) .. key .. date)
    memory.write(c + 1, "\0\1\0")
    memory.write(c, "\1")
    journal("ai_transfers: make_manager_offer: asked the game for an offer from %s (%d), ident %08X, yours %08X, key %s, date %s",
        X.team_name(cx, ident), tid, ident, human, X.hex(key), X.hex(date))
    return true
end

-- remove_manager_offer(team_id) (v120): TA's "turn down": the club leaves the list (later entries
-- move up, FFFFFFFF at the end). Refused while an offer is accepted. FL_2027.exe (stock offsets,
-- the GigaPack ones are +0x2ACC780): the accepted byte (0x1795DF4) is a plain flag, set to 1 at
-- 0xFA6C46 when the offer screen's contract object reaches state 2 and the club's coach type is 0,
-- cleared at 0xB936B4; it does not say which club. The planned contract itself lives in that heap
-- object, not in the list, so TA cannot accept an offer by writing memory: that stays on the game's
-- screen. (Type 1 sets another flag, 0x1795E28, not mapped.)
function X.api.remove_manager_offer(team_id)
    local cx, human = X.api_human()
    if not human then return false, "no career loaded" end
    local L = X.layout and X.MGR_OFFERS[X.layout.name]
    if not L then return false, "job offers not known for this layout" end
    if X.match_busy(cx) then return false, "a match is being set up or played" end
    local acc = rd(cx + L.accepted, 1)
    local raw = rd(cx + L.list, L.n * 4)
    if not (acc and raw) then return false, "unreadable" end
    if acc:byte(1) ~= 0 then return false, "you have accepted an offer: change it on the game's offers screen" end
    local tid = tonumber(team_id)
    local list, at = {}, nil
    for k = 0, L.n - 1 do
        local v = u32s(raw, k * 4)
        if v == 0xFFFFFFFF then break end
        if tid and floor(v / 16384) == tid then at = k else list[#list + 1] = v end
    end
    if not at then return false, "that club has not made you an offer" end
    local parts = {}
    for k = 1, L.n do parts[k] = memory.pack("u32", list[k] or 0xFFFFFFFF) end
    local new = table.concat(parts)
    X.poke(cx + L.list, new)
    if rd(cx + L.list, L.n * 4) ~= new then return false, "write not confirmed" end
    journal("ai_transfers: remove_manager_offer: team %d taken out of your job offers (entry %d)", tid, at)
    return true
end

-- calendar_stale (v94): after a job change this season (fl27_ai_follow.txt), the old club's cup and
-- other non-league matches from today on, which the game's calendar may still list for you (seen
-- after set_manager_club / setclub; the game passes those dates, the old club plays them). Rows:
-- { date, competition, home, away }. nil when there was no job change this season. Once per day.
function X.calendar_stale(cx, human)
    local day = X.api_day(cx)
    if X.cal_c and X.cal_c.cx == cx and X.cal_c.day == day and X.cal_c.human == human then return X.cal_c.rows end
    local rows
    local jc = X.job_change_of(floor(human / 16384))
    local d = rd(cx + OFF_DATE, 4)
    local y, mo = memory.unpack("u16", d:sub(1, 2)), d:byte(3)
    local sy = (mo >= 7) and y or y - 1
    local cy, cm, cd
    if jc then cy, cm, cd = jc.date:match("^(%d+)-(%d+)-(%d+)$") end
    if cy and day and day_number(tonumber(cy), tonumber(cm), tonumber(cd)) >= day_number(sy, 7, 1) then
        local w = X.world(cx)
        local old = w.ident_of[jc.from_team_id]
        local lid = old and w.lid_of[old % 16384]
        local m = X.blocks(cx)
        local cm2 = old and m and X.club_matches(cx, old)
        if cm2 then
            local par = X.classify(cx, m).parent
            rows = {}
            for _, f in ipairs(cm2.fx) do
                if f.dn >= day and f.hg == nil and f.comp ~= lid and par[f.run] ~= lid then
                    rows[#rows + 1] = { date = f.date, competition = X.comp_name(cx, f.comp), home = X.team_name(cx, f.home), away = X.team_name(cx, f.away) }
                end
            end
        end
    end
    X.cal_c = { cx = cx, day = day, human = human, rows = rows }
    return rows
end

-- national team call-ups (v93): each national team's current squad is its team record +0x14C list
-- (findings 63: refreshed on each "National Team Squad Announcement" day); there is no flag in the
-- player record. callup_of[pid] = { team_id, name }, built once per game day.
function X.callups(cx)
    local day = X.api_day(cx)
    if X.cu and X.cu.cx == cx and X.cu.day == day then return X.cu.map end
    local map = {}
    local nt = u32(cx + OFF_TEAM_COUNT) or 0
    local raw = rd(cx + OFF_TEAMS, nt * TEAM_STRIDE)
    for i = 0, (raw and nt or 0) - 1 do
        local o = i * TEAM_STRIDE
        if u16s(raw, o + 0x2EC) == 65535 and raw:byte(o + 0x41C + 1) <= 5 then
            local ident = u32s(raw, o)
            local nm = raw:sub(o + 5, o + 5 + 70):match("^[^%z]*")
            for k = 0, 63 do
                local pid = u32s(raw, o + 0x14C + k * 8 + 4)
                if pid == 0 then break end
                if not map[pid] then map[pid] = { team_id = floor(ident / 16384), name = nm } end
            end
        end
    end
    X.cu = { cx = cx, day = day, map = map }
    return map
end

-- research (v91, TA experiment, run on a copy save only): setclub|<team id> writes that club's
-- identity to the main club field and the three backup fields, as the game itself did on 1 January
-- after the Hull job; the manager contract record is left as it is. v91 in game (save 11): crest,
-- kit and Game Plan became Hull's, squad and schedule stayed Villa's. v92: team record byte +0x41D
-- is 0x00 for the club you manage and 0xFF for every other club in all dumps (villa1, mar27, intl1,
-- giga1, offer1/2, hull0), and it moved from Villa to Hull on 1 Jan: setclub also moves it. setclub|back puts back the values
-- from before the first setclub of this session. While the experiment runs this module pauses its
-- CPU transfers and does not carry career files or write fl27_ai_follow.txt for the change.
function X.setclub(arg)
    local cx = find_context()
    if not cx or not X.layout or not X.layout.human_alt then journal("ai_transfers: setclub: no ML loaded") return end
    if X.match_busy(cx) then journal("ai_transfers: setclub: refused, a match is being set up or played") return end
    local offs = { OFF_HUMAN, X.layout.human_alt[1], X.layout.human_alt[2], X.layout.human_alt[3] }
    local function flag_of(ident) return cx + OFF_TEAMS + (ident % 16384) * TEAM_STRIDE + 0x41D end
    local function flagged()
        local nt, out = u32(cx + OFF_TEAM_COUNT) or 0, {}
        local raw = rd(cx + OFF_TEAMS, nt * TEAM_STRIDE)
        for i = 0, (raw and nt or 0) - 1 do
            if raw:byte(i * TEAM_STRIDE + 0x41D + 1) ~= 0xFF then out[#out + 1] = u32s(raw, i * TEAM_STRIDE) end
        end
        return out
    end
    local function show()
        local out = {}
        for _, o in ipairs(offs) do
            local v = u32(cx + o) or 0
            out[#out + 1] = string.format("+0x%X %08X %s", o, v, (v ~= 0 and v ~= 0xFFFFFFFF) and X.team_name(cx, v) or "-")
        end
        local m = X.layout.human_mgr and u32(cx + X.layout.human_mgr)
        out[#out + 1] = string.format("contract record %08X %s", m or 0, (m and m ~= 0 and m ~= 0xFFFFFFFF) and X.team_name(cx, m) or "-")
        local fl = {}
        for _, ident in ipairs(flagged()) do fl[#fl + 1] = X.team_name(cx, ident) end
        out[#out + 1] = "+0x41D flag 00 at: " .. (#fl > 0 and table.concat(fl, ", ") or "none")
        return table.concat(out, "; ")
    end
    if arg == "back" then
        if not X.club_prev then journal("ai_transfers: setclub back: nothing to put back") return end
        for i, o in ipairs(offs) do X.poke(cx + o, memory.pack("u32", X.club_prev[i])) end
        for _, ident in ipairs(flagged()) do X.poke(flag_of(ident), "\255") end
        for _, ident in ipairs(X.club_prev_flag) do X.poke(flag_of(ident), "\0") end
        journal("ai_transfers: setclub back: %s", show())
        return
    end
    local id = tonumber(arg)
    local ident = id and X.world(cx).ident_of[id]
    if not ident then journal("ai_transfers: setclub: unknown team id %s", tostring(arg)) return end
    if u16s(rd(cx + OFF_TEAMS + (ident % 16384) * TEAM_STRIDE + 0x2EC, 2), 0) == 65535 then
        journal("ai_transfers: setclub: %s is not a league club", X.team_name(cx, ident)) return
    end
    journal("ai_transfers: setclub %d: before: %s", id, show())
    if not X.club_prev then
        X.club_prev = {}
        for i, o in ipairs(offs) do X.club_prev[i] = u32(cx + o) or 0xFFFFFFFF end
        X.club_prev_flag = flagged()
    end
    X.club_exp, paused = true, true
    for _, o in ipairs(offs) do X.poke(cx + o, memory.pack("u32", ident)) end
    for _, f in ipairs(flagged()) do X.poke(flag_of(f), "\255") end
    X.poke(flag_of(ident), "\0")
    journal("ai_transfers: setclub %d: after: %s (this module's daily work stops for the rest of the session: no transfers, no files)", id, show())
end

-- research (v90, TA's manager offer question): every 4-aligned place in the game's writable memory
-- outside the career block that holds a 4-byte value, with 64 bytes around it, written to
-- modules\fl27_ai_procfind_<label>.txt (at most 2000 places). procfind|<hex value>|<label>
function X.procfind(value, label)
    local cx = find_context()
    local lo = cx or 0
    local hi = cx and (cx + (X.layout and X.layout.size or 0)) or 0
    local pat = memory.pack("u32", value)
    local info = ffi.new("FL27AI_MBI")
    local addr, hits, steps, regions, bytes = 0x10000, {}, 0, 0, 0
    local t0 = os.clock()
    while addr < 0x7FFFFFFF0000 and steps < 400000 and #hits < 2000 do
        steps = steps + 1
        if ffi.C.FL27AI_VirtualQuery(ffi.cast("const void *", addr), info, ffi.sizeof(info)) == 0 then break end
        local size = tonumber(info.RegionSize)
        if size <= 0 then break end
        if info.State == 0x1000 and (info.Protect == 4 or info.Protect == 0x40) and info.Type ~= 0x1000000 then
            regions = regions + 1
            local off = 0
            while off < size and #hits < 2000 do
                local n = math.min(0x400000, size - off)
                local base0 = addr + off
                local chunk = (base0 + n <= lo or base0 >= hi) and X.read_safe(base0, n) or nil
                if chunk then
                    bytes = bytes + n
                    local from = 1
                    while true do
                        local i = chunk:find(pat, from, true)
                        if not i then break end
                        if (i - 1) % 4 == 0 then
                            local a = base0 + i - 1
                            local ctx = chunk:sub(math.max(1, i - 32), i + 35)
                            hits[#hits + 1] = { a = a, rb = tonumber(ffi.cast("uintptr_t", info.AllocationBase)), ctx = ctx, pre = math.min(32, i - 1) }
                            if #hits >= 2000 then break end
                        end
                        from = i + 1
                    end
                end
                off = off + n
            end
        end
        addr = addr + size
    end
    local path = string.format("%smodules\\fl27_ai_procfind_%s.txt", sider_dir, label)
    local f = io.open(path, "w")
    if f then
        f:write(string.format("value %08X, career block %X-%X left out, %d regions, %.0f MB read, %.1fs\n", value, lo, hi, regions, bytes / 1048576, os.clock() - t0))
        for _, h in ipairs(hits) do
            local words = {}
            for k = 1, #h.ctx - 3, 4 do words[#words + 1] = string.format("%08X", memory.unpack("u32", h.ctx:sub(k, k + 3))) end
            f:write(string.format("%X alloc %X +%X | %d | %s\n", h.a, h.rb, h.a - h.rb, h.pre / 4, table.concat(words, " ")))
        end
        f:close()
    end
    journal("ai_transfers: procfind %08X (%s): %d places outside the career block (%d regions, %.0f MB, %.1fs), written to fl27_ai_procfind_%s.txt",
        value, label, #hits, regions, bytes / 1048576, os.clock() - t0, label)
end

-- v81: every even address holding FD FF with FD FF again one and two records further (checked in
-- the chunk itself, so the search stays fast) and FE FF one side further; at most 20
function X.find_hdr(hdr)
    local R = X.SB
    local info = ffi.new("FL27AI_MBI")
    local addr, hits, steps = 0x10000, {}, 0
    while addr < 0x7FFFFFFF0000 and steps < 400000 and #hits < 20 do
        steps = steps + 1
        if ffi.C.FL27AI_VirtualQuery(ffi.cast("const void *", addr), info, ffi.sizeof(info)) == 0 then break end
        local size = tonumber(info.RegionSize)
        if size <= 0 then break end
        if info.State == 0x1000 and (info.Protect == 4 or info.Protect == 0x40) and info.Type ~= 0x1000000 then
            local off = 0
            while off < size and #hits < 20 do
                local n = math.min(0x400000, size - off)
                local chunk = X.read_safe(addr + off, n)
                if chunk then
                    local from, len = 1, #chunk
                    while true do
                        local i = chunk:find("\253\255", from, true)
                        if not i or i + 2 * R.rec + 1 > len then break end
                        if i % 2 == 1 and chunk:byte(i + R.rec) == 253 and chunk:byte(i + R.rec + 1) == 255
                            and chunk:byte(i + 2 * R.rec) == 253 and chunk:byte(i + 2 * R.rec + 1) == 255 then
                            local h = addr + off + i - 1
                            if hdr(h + R.side, 254) then hits[#hits + 1] = h end
                            if #hits >= 20 then break end
                        end
                        from = i + 1
                    end
                end
                if n < 0x400000 then break end
                off = off + n - 2 * R.rec - 2
            end
        end
        addr = addr + size
    end
    return hits
end

function X.statfind()
    local cx, human = find_context(), nil
    if cx then human = X.human_live(cx) end
    local t = human and X.api.tactics(floor(human / 16384))
    if not t then journal("ai_transfers: statfind needs a loaded career with a readable Game Plan") return end
    local list = rd(cx + OFF_TEAMS + (human % 16384) * TEAM_STRIDE + 0x14C, 64 * 8)
    local t0 = os.clock()
    for k = 1, 3 do
        local idx = t.lineup[k]
        local pid = list and idx and idx < 64 and u32s(list, idx * 8 + 4)
        if pid and pid > 0 then
            local keep = function(h)
                if h % 4 ~= 0 then return false end
                local hd = X.read_safe(h - 4, 4)
                if not hd or #hd < 4 then return false end
                local v = memory.unpack("u32", hd) % 65536
                return v == 65533 or v == 65534
            end
            local hits = X.find_pat(memory.pack("u32", pid), nil, nil, keep)
            for _, h in ipairs(hits) do
                local r = h - 4
                local side = (memory.unpack("u32", X.read_safe(r, 4)) % 65536) - 65533
                for i = 0, X.SB.slots - 1 do
                    local base = r - i * X.SB.rec - side * X.SB.side
                    if X.sb_read(base) then
                        X.stat_base = base
                        journal("ai_transfers: statfind: player %d found in slot %d of the %s side, %.1f s", pid, i,
                            side == 0 and "home" or "away", os.clock() - t0)
                        X.sb_report(base, "statfind")
                        return
                    end
                end
            end
        end
    end
    journal("ai_transfers: statfind: no statistics block found for your starting players (%.1f s)", os.clock() - t0)
    -- v81 diagnosis: PES M's header without the player id: FD FF (65533) repeated at the record
    -- stride three times, and FE FF (65534) one side further. Logs each place found with the
    -- 16 bytes around it, and reads the block there if it fits.
    local R = X.SB
    local function hdr(a, v) local x = X.read_safe(a, 2) return x and #x == 2 and x:byte(1) == v and x:byte(2) == 255 end
    local t1 = os.clock()
    local found = X.find_hdr(hdr)
    journal("ai_transfers: statfind: %d places with the header pattern (%.1f s)", #found, os.clock() - t1)
    for k = 1, math.min(10, #found) do
        local h = found[k]
        local a = X.read_safe(h - 4, 20)
        local u = {}
        for i = 0, 4 do u[#u + 1] = a and #a >= i * 4 + 4 and string.format("%08X", memory.unpack("u32", a:sub(i * 4 + 1, i * 4 + 4))) or "?" end
        journal("ai_transfers:   header at %X: u32 from -4: %s", h, table.concat(u, " "))
        for _, base in ipairs({ h, h - 2 }) do
            if base % 4 == 0 and X.sb_read(base) then
                X.stat_base = base
                X.sb_report(base, "statfind (header search)")
                return
            end
        end
    end
    -- v80 diagnosis: where the keeper's id appears at all, with the 4 bytes before and after it
    local idx = t.lineup[1]
    local pid = list and idx and idx < 64 and u32s(list, idx * 8 + 4)
    if not pid or pid == 0 then return end
    local hits = X.find_pat(memory.pack("u32", pid), nil, nil, function(h) return h % 4 == 0 end)
    journal("ai_transfers: statfind: your keeper's id %d is at %d aligned places (first 40 shown)", pid, #hits)
    for _, h in ipairs(hits) do
        local a, b = X.read_safe(h - 4, 4), X.read_safe(h + 4, 8)
        local before = a and #a == 4 and memory.unpack("u32", a) or -1
        local after1 = b and #b == 8 and memory.unpack("u32", b:sub(1, 4)) or -1
        local after2 = b and #b == 8 and memory.unpack("u32", b:sub(5, 8)) or -1
        journal("ai_transfers:   %X: before %08X (low %d), after %08X %08X", h, before % 0x100000000, before % 65536,
            after1 % 0x100000000, after2 % 0x100000000)
    end
end

-- ---------------------------------------------------------------------------------------------
-- set_tactics(team_id, changes, dry_run) for Technical Area (v75). The user lifted "never write the
-- human club" for this editor (25 Nov): your club only, its Game Plan = its own tactics slot (v104;
-- tactics log 27). changes has the shape tactics() returns, any part of it:
--   { presets = { [p] = { formations = { kick_off|in_possession|out_of_possession = { [slot] = { code|position, y, x } } },
--                         styles = { <name> = 0|1|value name }, instructions = { [1..4] = id },
--                         sliders = { <name> = n }, fluid_formation = 0|1 } },
--     switch_preset_tactics = 0|1 }
-- Checked on the result, not only the changed parts: keeper slot 1 at code 0, y 3, x 52; other
-- slots code 1..12, y 7..47, x 0..104, no two on one spot; style flags, fluid and switch 0 or 1;
-- support range, defensive line, compactness 1..10, numbers in attack and defence 1..3;
-- instructions: attacking slots 1-2 ids 0-7, defensive slots 3-4 ids 0 and 11-13 (ids that need a
-- player, and unknown ones, are refused; one the game put there and not changed is kept), no id
-- twice in a preset. Only these bytes can be
-- written: formations, styles, instruction ids, sliders, fluid (bytes 4..483 of the slot), the
-- Switch Preset Tactics byte 537, (v77) join attack 530-532 and (v78) captain 533
-- (changes.captain = squad index, one of the starting eleven); never the line-up or takers. changes.join_attack = { i1, i2, i3 } (squad indices, nil or 255 = nobody; all three
-- places are written). Refused
-- while a match is being set up or played. dry_run writes nothing. Returns true and the list of
-- { offset, old, new, field } (offset inside the slot), or false and a reason.
X.TAC_LEVEL = { support_range = { 1, 10 }, attack_numbers = { 1, 3 }, defensive_line = { 1, 10 },
    compactness = { 1, 10 }, defence_numbers = { 1, 3 } }
X.TAC_INSTR_OK = { [1] = { [0] = true, true, true, true, true, true, true, true },
    [3] = { [0] = true, [11] = true, [12] = true, [13] = true } }
X.TAC_INSTR_OK[2], X.TAC_INSTR_OK[4] = X.TAC_INSTR_OK[1], X.TAC_INSTR_OK[3]

-- applies changes to the byte table b (offsets 0..539); returns { [offset] = field name } and the
-- first problem found (Sider has no pcall: no error() here, a problem is returned)
function X.tac_plan(b, changes)
    local field, err = {}, nil
    local function fail(m) err = err or m end
    local function set(off, v, what)
        if type(v) ~= "number" or v ~= floor(v) or v < 0 or v > 255 then return fail(what .. ": not a whole number 0-255") end
        b[off], field[off] = v, what
    end
    local code_of = {}
    for c = 0, 12 do code_of[X.TAC_POS[c]] = c end
    for k in pairs(changes) do
        if k ~= "presets" and k ~= "switch_preset_tactics" and k ~= "join_attack" and k ~= "captain" then fail("unknown change: " .. tostring(k)) end
    end
    local presets = changes.presets
    if presets ~= nil and type(presets) ~= "table" then return field, "presets must be a table" end
    for p, pc in pairs(presets or {}) do
        if type(p) ~= "number" or p < 1 or p > 3 or p ~= floor(p) or type(pc) ~= "table" then return field, "presets: 1 to 3 only" end
        local o = 4 + 160 * (p - 1)
        local tag = "preset " .. p .. " "
        for k in pairs(pc) do
            if k ~= "formations" and k ~= "styles" and k ~= "instructions" and k ~= "sliders" and k ~= "fluid_formation" then
                fail(tag .. "unknown change: " .. tostring(k))
            end
        end
        for ph, slots in pairs(type(pc.formations) == "table" and pc.formations or {}) do
            local f
            for i, nm in ipairs(X.TAC_PHASE) do if nm == ph then f = i - 1 end end
            if not f or type(slots) ~= "table" then return field, tag .. "unknown formation: " .. tostring(ph) end
            local fo = o + 33 * f
            for sl, v in pairs(slots) do
                if type(sl) ~= "number" or sl < 1 or sl > 11 or sl ~= floor(sl) or type(v) ~= "table" then
                    return field, tag .. ph .. ": slots 1 to 11, each a table"
                end
                local w = tag .. ph .. " slot " .. sl
                local code = v.code
                if v.position ~= nil then code = code_of[v.position] if code == nil then return field, w .. ": unknown position" end end
                if code ~= nil then set(fo + sl - 1, code, w .. " position") end
                if v.y ~= nil then set(fo + 11 + 2 * (sl - 1), v.y, w .. " y") end
                if v.x ~= nil then set(fo + 12 + 2 * (sl - 1), v.x, w .. " x") end
            end
        end
        for nm, v in pairs(type(pc.styles) == "table" and pc.styles or {}) do
            local i
            for k, d in ipairs(X.TAC_STYLE) do if d[1] == nm then i = k end end
            if not i then return field, tag .. "unknown style: " .. tostring(nm) end
            if type(v) == "table" then v = v.value end
            if type(v) == "string" then v = (v == X.TAC_STYLE[i][2] and 0) or (v == X.TAC_STYLE[i][3] and 1) or nil end
            if v ~= 0 and v ~= 1 then return field, tag .. nm .. ": 0 or 1 (or " .. X.TAC_STYLE[i][2] .. " / " .. X.TAC_STYLE[i][3] .. ")" end
            set(o + 99 + i - 1, v, tag .. nm)
        end
        for q, v in pairs(type(pc.instructions) == "table" and pc.instructions or {}) do
            local allowed = type(q) == "number" and X.TAC_INSTR_OK[q]
            if not allowed then return field, tag .. "instructions: 1 to 4" end
            if type(v) == "table" then v = v.id end
            if v == nil or not allowed[v] then return field, tag .. "instruction " .. q .. ": id " .. tostring(v) .. " not allowed" end
            -- v104: a newly set instruction gets byte +5 = 0, as the game wrote for Tiki-Taka (tactics log 27;
            -- empty records hold 0x7F there). Clearing to 0 leaves +5 as it is.
            if v ~= 0 and b[o + 108 + 8 * (q - 1)] ~= v then set(o + 113 + 8 * (q - 1), 0, tag .. "instruction " .. q .. " +5") end
            set(o + 108 + 8 * (q - 1), v, tag .. "instruction " .. q)
        end
        for nm, v in pairs(type(pc.sliders) == "table" and pc.sliders or {}) do
            local r = X.TAC_LEVEL[nm]
            local i
            for k, n in ipairs(X.TAC_SLIDER) do if n == nm then i = k end end
            if not (i and r) then return field, tag .. "unknown level: " .. tostring(nm) end
            if type(v) ~= "number" or v ~= floor(v) or v < r[1] or v > r[2] then return field, tag .. nm .. ": " .. r[1] .. " to " .. r[2] end
            set(o + 140 + i - 1, v, tag .. nm)
        end
        if pc.fluid_formation ~= nil then
            if pc.fluid_formation ~= 0 and pc.fluid_formation ~= 1 then return field, tag .. "fluid_formation: 0 or 1" end
            set(o + 156, pc.fluid_formation, tag .. "fluid_formation")
        end
    end
    if changes.join_attack ~= nil then
        local ja = changes.join_attack
        if type(ja) ~= "table" then return field, "join_attack: a list of up to 3 squad indices (255 or nil = nobody)" end
        for k in pairs(ja) do
            if type(k) ~= "number" or k < 1 or k > 3 or k ~= floor(k) then return field, "join_attack: places 1 to 3" end
        end
        for k = 1, 3 do
            local v = ja[k]
            if v == nil then v = 255 end
            set(530 + k - 1, v, "join_attack " .. k)
        end
    end
    if changes.captain ~= nil then set(533, changes.captain, "captain") end
    if changes.switch_preset_tactics ~= nil then
        local v = changes.switch_preset_tactics
        if v ~= 0 and v ~= 1 then return field, "switch_preset_tactics: 0 or 1" end
        set(537, v, "switch_preset_tactics")
    end
    return field, err
end

-- the whole result must be a valid Game Plan (whatever the changes touched); returns the first
-- problem, or nil. An instruction id the game itself put there (old) is left as it is.
function X.tac_check(b, old)
    for p = 1, 3 do
        local o = 4 + 160 * (p - 1)
        local tag = "preset " .. p .. " "
        for f = 0, 2 do
            local fo, seen = o + 33 * f, {}
            local w = tag .. X.TAC_PHASE[f + 1]
            if b[fo] ~= 0 or b[fo + 11] ~= 3 or b[fo + 12] ~= 52 then return w .. ": slot 1 must be the keeper at y 3, x 52" end
            for sl = 2, 11 do
                local c, y, x = b[fo + sl - 1], b[fo + 11 + 2 * (sl - 1)], b[fo + 12 + 2 * (sl - 1)]
                if c < 1 or c > 12 then return w .. " slot " .. sl .. ": position code 1 to 12 (no second keeper)" end
                if y < 7 or y > 47 or x > 104 then return w .. " slot " .. sl .. ": y 7 to 47, x 0 to 104" end
                if seen[y * 256 + x] then return w .. " slot " .. sl .. ": two players on one spot" end
                seen[y * 256 + x] = true
            end
        end
        for i = 0, 6 do if b[o + 99 + i] > 1 then return tag .. X.TAC_STYLE[i + 1][1] .. ": 0 or 1" end end
        local ids = {}
        for q = 1, 4 do
            local v = b[o + 108 + 8 * (q - 1)]
            local keep = old and old[o + 108 + 8 * (q - 1)] == v
            if not keep and not X.TAC_INSTR_OK[q][v] then return tag .. "instruction " .. q .. ": id " .. v .. " not allowed" end
            if v > 0 and ids[v] then return tag .. "instruction id " .. v .. " twice" end
            ids[v] = true
        end
        for i, nm in ipairs(X.TAC_SLIDER) do
            local v, r = b[o + 140 + i - 1], X.TAC_LEVEL[nm]
            if v < r[1] or v > r[2] then return tag .. nm .. ": " .. r[1] .. " to " .. r[2] end
        end
        if b[o + 156] > 1 then return tag .. "fluid_formation: 0 or 1" end
    end
    if b[537] > 1 then return "switch_preset_tactics: 0 or 1" end
    return nil
end

-- v77: join attack (bytes 530-532, squad indices, 255 = nobody) must be players of the starting
-- eleven (line-up bytes 485-494; 484 is the keeper's place), not the keeper, no one twice
function X.join_check(b, sq)
    local in_xi = {}
    for k = 1, 10 do in_xi[b[484 + k]] = true end
    local seen = {}
    for k = 1, 3 do
        local v = b[530 + k - 1]
        if v ~= 255 then
            local w = "join_attack " .. k .. ": squad index " .. v
            if not sq[v] then return w .. " is not in your squad" end
            if v == b[484] then return w .. " is the goalkeeper" end
            if not in_xi[v] then return w .. " is not in the starting eleven" end
            if seen[v] then return w .. " is chosen twice" end
            seen[v] = true
        end
    end
    return nil
end

-- bytes set_tactics may write (offsets inside the slot)
function X.tac_writable(off)
    if off == 537 or (off >= 530 and off <= 533) then return true end
    if off < 4 or off > 483 then return false end
    local r = (off - 4) % 160
    return r <= 105 or (r >= 108 and r < 140 and ((r - 108) % 8 == 0 or (r - 108) % 8 == 5)) or (r >= 140 and r <= 144) or r == 156
end

-- v104: your club's Game Plan = its own tactics slot; refused while the game's main human-club
-- field is still 0xFFFFFFFF (after a load, before the first Master League day)
function X.plan_addr(cx, human, off)
    if (u32(cx + OFF_HUMAN) or 0xFFFFFFFF) == 0xFFFFFFFF then
        return nil, "your club's Game Plan is ready after the first Master League day"
    end
    local nt = u32(cx + OFF_TEAM_COUNT) or 0
    local slot = human % 16384
    if slot >= nt then return nil, "club slot out of range" end
    return cx + off + slot * 600
end

function X.api.set_tactics(team_id, changes, dry_run)
    local cx, human = X.api_human()
    if not human then return false, "no career loaded" end
    if tonumber(team_id) ~= floor(human / 16384) then return false, "your club only" end
    if type(changes) ~= "table" then return false, "changes must be a table" end
    local off = X.layout and X.layout.tactics
    if not off then return false, "tactics offset not verified for this layout" end
    if X.match_busy(cx) then return false, "a match is being set up or played" end
    local addr, why = X.plan_addr(cx, human, off)
    if not addr then return false, why end
    local raw = rd(addr, 540)
    if not raw or #raw < 540 then return false, "Game Plan not readable" end
    local old, b = {}, {}
    for i = 0, 539 do old[i] = raw:byte(i + 1) b[i] = old[i] end
    if old[4] ~= 0 then return false, "Game Plan slot not recognised" end
    local field, err = X.tac_plan(b, changes)
    if err then return false, err end
    err = X.tac_check(b, old)
    if err then return false, err end
    if changes.join_attack ~= nil then
        err = X.join_check(b, X.squad_index(cx, human))
        if err then return false, err end
    end
    if changes.captain ~= nil then
        -- v78: the captain must be one of the starting eleven (keeper included)
        local v, ok = b[533], false
        for k = 0, 10 do if b[484 + k] == v then ok = true end end
        if not X.squad_index(cx, human)[v] then return false, "captain: squad index " .. v .. " is not in your squad" end
        if not ok then return false, "captain: squad index " .. v .. " is not in the starting eleven" end
    end
    local list = {}
    for i = 0, 539 do
        if b[i] ~= old[i] then
            if not X.tac_writable(i) then return false, string.format("byte %d may not be written", i) end
            list[#list + 1] = { offset = i, old = old[i], new = b[i], field = field[i] }
        end
    end
    if dry_run then return true, list end
    for _, w in ipairs(list) do X.poke(addr + w.offset, string.char(w.new)) end
    local back = rd(addr, 540)
    for _, w in ipairs(list) do
        if not back or back:byte(w.offset + 1) ~= w.new then
            journal("ai_transfers: Technical Area set_tactics: byte %d not confirmed", w.offset)
            return false, "write not confirmed"
        end
    end
    local t = {}
    for _, w in ipairs(list) do t[#t + 1] = string.format("%s %d->%d", w.field, w.old, w.new) end
    journal("ai_transfers: Technical Area changed your Game Plan (%d bytes): %s", #list, table.concat(t, ", "))
    return true, list
end

-- ---------------------------------------------------------------------------------------------
-- set_lineup(team_id, { starters = { 11 squad indices }, bench = { up to 12 }, captain = idx }, dry_run)
-- (v79). Your club's live Game Plan line-up (bytes 484-523): places 1-11 the starting eleven, in
-- the order of the formation's slots (place 1 the keeper's slot), 12-23 the bench (12, as on the
-- Game Plan screen: checked on the Villa save), then the rest of the squad in its current order,
-- 255 after the last. Checks: your club, not during a match, every index in your squad and used
-- once, 11 starters, at most 12 on the bench, the first starter registered as a keeper, nobody
-- injured in the eleven or on the bench. The captain must be in the new eleven (give captain= when
-- the old one is dropped); join-attack places whose player leaves the eleven are cleared (255).
-- Takers are not touched. dry_run writes nothing. Returns true, list or false, reason.
function X.api.set_lineup(team_id, changes, dry_run)
    local cx, human = X.api_human()
    if not human then return false, "no career loaded" end
    if tonumber(team_id) ~= floor(human / 16384) then return false, "your club only" end
    if type(changes) ~= "table" or type(changes.starters) ~= "table" then return false, "changes.starters (11 squad indices) is needed" end
    for k in pairs(changes) do
        if k ~= "starters" and k ~= "bench" and k ~= "captain" then return false, "unknown change: " .. tostring(k) end
    end
    local off = X.layout and X.layout.tactics
    if not off then return false, "tactics offset not verified for this layout" end
    if X.match_busy(cx) then return false, "a match is being set up or played" end
    local addr, why = X.plan_addr(cx, human, off)
    if not addr then return false, why end
    local raw = rd(addr, 540)
    if not raw or #raw < 540 then return false, "Game Plan not readable" end
    local old, b = {}, {}
    for i = 0, 539 do old[i] = raw:byte(i + 1) b[i] = old[i] end
    if old[4] ~= 0 then return false, "Game Plan slot not recognised" end
    local sq = X.squad_index(cx, human)
    local nsq = 0
    while sq[nsq] do nsq = nsq + 1 end
    local used, order = {}, {}
    local function take(v, what)
        if type(v) ~= "number" or v ~= floor(v) or not sq[v] then return what .. ": squad index " .. tostring(v) .. " is not in your squad" end
        if used[v] then return what .. ": squad index " .. v .. " is used twice" end
        local e = sq[v]
        local r = e.slot and rd(cx + e.slot * PLAYER_STRIDE, PLAYER_STRIDE)
        if not r or u32s(r, 0x30) ~= e.player_id then return what .. ": squad index " .. v .. ": player record not found" end
        if r:byte(0x148 + 1) > 0 then
            return what .. ": " .. r:sub(0x39, 0x39 + 45):match("^[^%z]*") .. " is injured (" .. r:byte(0x148 + 1) .. " days)"
        end
        used[v] = true
        order[#order + 1] = v
        return nil, r
    end
    local st = changes.starters
    if #st ~= 11 then return false, "starters: exactly 11 squad indices" end
    for k = 1, 11 do
        local err, r = take(st[k], "starter " .. k)
        if err then return false, err end
        if k == 1 and bits(r, 0x07, 4, 4) ~= 0 then return false, "starter 1 (the keeper's place) must be a goalkeeper" end
    end
    local bench = changes.bench or {}
    if type(bench) ~= "table" or #bench > 12 then return false, "bench: at most 12 squad indices" end
    for k = 1, #bench do
        local err = take(bench[k], "bench " .. k)
        if err then return false, err end
    end
    -- empty bench places, then the rest of the squad in the order the game has it now
    for k = #bench + 1, 12 do order[#order + 1] = false end
    for k = 0, 39 do
        local v = old[484 + k]
        if v ~= 255 and sq[v] and not used[v] then used[v] = true order[#order + 1] = v end
    end
    for v = 0, nsq - 1 do if not used[v] then used[v] = true order[#order + 1] = v end end
    -- an empty bench place takes the next reserve, so the list has no gaps
    local packed = {}
    for _, v in ipairs(order) do if v then packed[#packed + 1] = v end end
    if #packed > 40 then return false, "squad larger than the 40 line-up places" end
    for k = 0, 39 do b[484 + k] = packed[k + 1] or 255 end
    local in_xi = {}
    for k = 0, 10 do in_xi[b[484 + k]] = true end
    if changes.captain ~= nil then
        if not in_xi[changes.captain] then return false, "captain: squad index " .. tostring(changes.captain) .. " is not in the new eleven" end
        b[533] = changes.captain
    elseif not in_xi[b[533]] then
        return false, "the captain leaves the eleven: give captain = a squad index of the new eleven"
    end
    for k = 0, 2 do if b[530 + k] ~= 255 and not in_xi[b[530 + k]] then b[530 + k] = 255 end end
    local list = {}
    for i = 484, 533 do
        if b[i] ~= old[i] then
            if i >= 524 and i <= 529 then return false, "byte " .. i .. " may not be written" end
            local f = (i <= 523 and ("line-up place " .. (i - 483))) or (i == 533 and "captain") or ("join_attack " .. (i - 529))
            list[#list + 1] = { offset = i, old = old[i], new = b[i], field = f }
        end
    end
    if dry_run then return true, list end
    for _, w in ipairs(list) do X.poke(addr + w.offset, string.char(w.new)) end
    local back = rd(addr, 540)
    for _, w in ipairs(list) do
        if not back or back:byte(w.offset + 1) ~= w.new then
            journal("ai_transfers: Technical Area set_lineup: byte %d not confirmed", w.offset)
            return false, "write not confirmed"
        end
    end
    local names = {}
    for k = 1, 11 do
        local e = sq[b[483 + k]]
        local r = e and e.slot and rd(cx + e.slot * PLAYER_STRIDE + 0x38, 46)
        names[k] = r and r:match("^[^%z]*") or "?"
    end
    journal("ai_transfers: Technical Area set your line-up (%d bytes): %s", #list, table.concat(names, ", "))
    return true, list
end

-- keeper_stats(team_id or nil, competition_id or nil, player_id or nil) (v79), from the match
-- records of this season: per keeper matches, starts, minutes, clean sheets, goals conceded.
-- The first line-up entry of a side is the keeper's place (checked: 12,257 of 12,257 sides on the
-- Villa save are registered keepers); a keeper who came off the bench counts too. A clean sheet:
-- his side conceded nothing and he was its only keeper in that match. Conceded: the side's goals
-- against in matches where he was the only keeper; matches with two keepers are counted in
-- shared (the records have no goal minutes). Saves are not in the records.
function X.api.keeper_stats(team_id, competition_id, player_id)
    local cx, human = X.api_ready()
    if not cx then return nil, "no career loaded" end
    local m = X.blocks(cx)
    if not m then return nil, "match records not ready" end
    local w = X.world(cx)
    local ident = team_id and w.ident_of[tonumber(team_id)]
    if team_id and not ident then return nil, "team not in this career" end
    local want
    local cid = tonumber(competition_id)
    if cid then
        local g = X.classify(cx, m).by_id[cid]
        local set = {}
        if g then for _, run in ipairs(g.runs) do set[run] = true end end
        local cl = X.classify(cx, m)
        want = function(run) return set[run] or run.comp == cid or cl.parent[run] == cid end
    else
        want = function() return true end
    end
    local np = u32(cx + OFF_PLAYER_COUNT) or 0
    local t = {}
    local function is_gk(slot) return slot < np and (rd(cx + slot * PLAYER_STRIDE + 7, 1) or "\0"):byte(1) < 16 end
    X.each_record(cx, m, want, function(s, q)
        if not X.played(s, q) then return end
        local sc = X.score(s, q)
        for side = 0, 1 do
            local club = u32s(s, q + 36 + side * 4)
            if not ident or club == ident then
                local against = side == 0 and sc.as or sc.hs
                local b = q + 52 + side * 272
                local keepers = {}
                for i = 0, 16 do
                    local e = b + i * 16
                    local slot, pid = u32s(s, e), u32s(s, e + 4)
                    local mins = u32s(s, e + 12) % 128
                    if slot < 0xFFFF and pid ~= 0 and (i == 0 or (mins > 0 and is_gk(slot))) then
                        keepers[#keepers + 1] = { pid = pid, slot = slot, start = i == 0, mins = mins }
                    end
                end
                for _, k in ipairs(keepers) do
                    if not player_id or k.pid == tonumber(player_id) then
                        local r = t[k.pid]
                        if not r then
                            r = { player_id = k.pid, team_id = floor(club / 16384), matches = 0, starts = 0, minutes = 0,
                                  clean_sheets = 0, conceded = 0, shared = 0, slot = k.slot }
                            t[k.pid] = r
                        end
                        r.matches, r.minutes = r.matches + 1, r.minutes + k.mins
                        if k.start then r.starts = r.starts + 1 end
                        if #keepers == 1 then
                            r.conceded = r.conceded + against
                            if against == 0 then r.clean_sheets = r.clean_sheets + 1 end
                        else
                            r.shared = r.shared + 1
                        end
                    end
                end
            end
        end
    end)
    local out = {}
    for _, r in pairs(t) do
        local nm = rd(cx + r.slot * PLAYER_STRIDE + 0x38, 46)
        r.name, r.slot = nm and nm:match("^[^%z]*") or "", nil
        local solo = r.matches - r.shared
        r.conceded_per_match = solo > 0 and floor(r.conceded * 100 / solo + 0.5) / 100 or nil
        out[#out + 1] = r
    end
    table.sort(out, function(a, b2)
        if a.clean_sheets ~= b2.clean_sheets then return a.clean_sheets > b2.clean_sheets end
        return a.player_id < b2.player_id
    end)
    return out
end

-- ---------------------------------------------------------------------------------------------
-- Writes for Technical Area (v71): form arrow and days out, live memory only, your club only.
-- Same bytes the game uses: +0x147 bits 0-2 form (4 up .. 0 down, the other bits are kept) and
-- +0x148 days out injured (the game counts them down each day and leaves injured players out of
-- line-ups; injuries_for_all writes the same byte). Refused while a match is being set up or
-- played: the line-ups are fixed by then (from set_teams until MatchEnd.json is read, the date
-- changes, or X.MATCH_GUARD_SECS pass). Each write is checked by reading it back and logged.
X.MATCH_GUARD_SECS = 2700
-- v76 (Manager Overlay chat, 25 Nov): the game calls set_teams on every career load too (it
-- prepares the next fixture, kits and stadium included), and livecpk_rewrite never brought
-- MatchEnd.json (it stops at the first module that answers; this one sits at position 103), so
-- the v71 guard stayed on in the menus. Now:
--  - a live match: Sider's match.stats() (match-stats.enabled = 1 in sider.ini) is not nil, and
--    for X.AFTER_MATCH_SECS after it goes;
--  - the pre-match menus: armed when the game loads a match-menu flow file (path holding
--    "matchmenu", seen through livecpk_data_ready, which every module gets), cleared when the
--    match is over, when the menus are left (cmnpostmenureturn.json) or after X.MATCH_GUARD_SECS.
-- set_teams is only logged. Each change of state is logged, to confirm the signals in game.
X.AFTER_MATCH_SECS = 30

function X.live_match()
    if type(match) ~= "table" or type(match.stats) ~= "function" then return false end
    return match.stats() ~= nil
end

-- called from display_frame: notes when a match goes live and when it is over
function X.track_match()
    if X.live_match() then
        if not X.live then
            X.live = true
            journal("ai_transfers: match live: Technical Area writes paused")
        end
        X.live_last = os.time()
    elseif X.live then
        X.live, X.prematch_t = false, nil
        journal("ai_transfers: match over: Technical Area writes allowed again in %d s", X.AFTER_MATCH_SECS)
    end
end

function X.match_busy(cx)
    if X.live or X.live_match() then return true end
    if X.live_last and os.time() - X.live_last < X.AFTER_MATCH_SECS then return true end
    if X.prematch_t then
        if os.time() - X.prematch_t < X.MATCH_GUARD_SECS then return true end
        X.prematch_t = nil
        journal("ai_transfers: pre-match pause timed out after %d minutes", floor(X.MATCH_GUARD_SECS / 60))
    end
    return false
end

-- the record of one of your players: the one your club's squad list points to
-- v110: dry runs are logged once per minute per identical line (fl27_regens polls sign_to_user
-- dry runs: 5,444 identical lines between 1 and 3 Dec)
function X.dry_journal(fmt, ...)
    local line = string.format(fmt, ...)
    local now = os.time()
    X.dry_seen = X.dry_seen or {}
    local t = X.dry_seen[line]
    if t and now - t < 60 then return end
    X.dry_seen[line] = now
    journal("%s", line)
end

function X.own_record(id)
    local cx, human = X.api_human()
    if not human then return nil, "no career loaded" end
    id = tonumber(id)
    if not id or id <= 0 or id ~= floor(id) then return nil, "bad player id" end
    if X.match_busy(cx) then return nil, "a match is being set up or played" end
    local np = u32(cx + OFF_PLAYER_COUNT) or 0
    local list = rd(cx + OFF_TEAMS + (human % 16384) * TEAM_STRIDE + 0x14C, 64 * 8)
    for k = 0, list and 63 or -1 do
        local key, pid = u32s(list, k * 8), u32s(list, k * 8 + 4)
        if pid == 0 then break end
        if pid == id then
            local slot = X.list_slot(cx, key, pid, np)
            if not slot then return nil, "player record not found" end
            local pa = cx + slot * PLAYER_STRIDE
            local r = rd(pa, PLAYER_STRIDE)
            if not r or u32s(r, 0x30) ~= id or u32s(r, 0x12C) ~= human then return nil, "player record check failed" end
            return pa, r
        end
    end
    return nil, "not in your squad"
end

function X.write_byte(pa, off, v)
    X.poke(pa + off, string.char(v))
    local b = rd(pa + off, 1)
    return b and b:byte(1) == v
end

-- form arrow: 0 down, 1 slightly down, 2 steady, 3 slightly up, 4 up. Returns true or false, reason.
function X.api.set_form(player_id, form)
    form = tonumber(form)
    if not form or form ~= floor(form) or form < 0 or form > 4 then return false, "form must be 0 to 4" end
    local pa, r = X.own_record(player_id)
    if not pa then return false, r end
    local old = r:byte(0x147 + 1)
    if not X.write_byte(pa, 0x147, old - old % 8 + form) then return false, "write not confirmed" end
    X.touch(tonumber(player_id), "form")
    journal("ai_transfers: Technical Area set the form of %s (%d): %d -> %d", r:sub(0x39, 0x39 + 45):match("^[^%z]*"),
        tonumber(player_id), old % 8, form)
    return true
end

-- v96: match fitness, the game's stamina bar between matches: +0x146 bits 0-6, 0 to 100 (bit 7 is
-- the blinking form arrow and is kept). Found in the fit dumps (below 100 on a match day after a
-- match, back to 100 after rest) and named "Stamina Bar" in the FL25/FL26 Cheat Engine tables.
-- Returns true or false, reason.
function X.api.set_fitness(player_id, fitness)
    fitness = tonumber(fitness)
    if not fitness or fitness ~= floor(fitness) or fitness < 0 or fitness > 100 then return false, "fitness must be 0 to 100" end
    local pa, r = X.own_record(player_id)
    if not pa then return false, r end
    local old = r:byte(0x146 + 1)
    if not X.write_byte(pa, 0x146, old - old % 128 + fitness) then return false, "write not confirmed" end
    X.touch(tonumber(player_id), "fitness")
    journal("ai_transfers: Technical Area set the fitness of %s (%d): %d -> %d", r:sub(0x39, 0x39 + 45):match("^[^%z]*"),
        tonumber(player_id), old % 128, fitness)
    return true
end

-- days out (0 heals, up to 255, the game's limit). Returns true or false, reason.
function X.api.set_unavailable(player_id, days)
    days = tonumber(days)
    if not days or days ~= floor(days) or days < 0 or days > 255 then return false, "days must be 0 to 255" end
    local pa, r = X.own_record(player_id)
    if not pa then return false, r end
    local old = r:byte(0x148 + 1)
    if not X.write_byte(pa, 0x148, days) then return false, "write not confirmed" end
    X.touch(tonumber(player_id), "unavailable")
    journal("ai_transfers: Technical Area set %s (%d) out for %d days (was %d)", r:sub(0x39, 0x39 + 45):match("^[^%z]*"),
        tonumber(player_id), days, old)
    return true
end

-- Moves into your club, contracts and numbers for Technical Area. Both moves go through the same
-- cave CPU signings use (game release 0xF142B0 for a player with a club, finalize 0xF13E90, the
-- game's contract part skipped with the dummy reference); this module then writes his salary
-- (+0x15C, a year in units of 100 EUR), contract end (+0x138: 30 June, `years` seasons ahead) and,
-- when the game leaves him without one, the lowest free shirt number. wage: euros a week as the
-- game shows it. A move completes a moment later; sign_result(player_id) gives { done, ok, reason }.
--   sign_to_user(player_id, wage, years, dry_run): a free agent, any day.
--   buy_to_user(player_id, fee, wage, years, dry_run): from a CPU club, in a transfer window only
--     (27 Nov). The fee (euros) comes off your transfer budget (layout.budget, the field
--     the budget module also writes) when the move lands, and is booked as the seller's sale in the
--     moved file, so the seller has it at the next window's finances.
-- Both return true, info or false, reason.
X.SIGN_MAX_SQUAD, X.BUY_MIN_SELLER = 40, 16
X.sign_results = {}

function X.contract_end_year(cx, yrs)
    local d = rd(cx + OFF_DATE, 4)
    local y, mo = memory.unpack("u16", d:sub(1, 2)), d:byte(3)
    return ((mo >= 7) and y or y - 1) + yrs
end

function X.squad_size(cx, ident)
    local list = rd(cx + OFF_TEAMS + (ident % 16384) * TEAM_STRIDE + 0x14C, 64 * 8)
    if not list then return nil end
    local n = 0
    while n < 64 and u32s(list, n * 8 + 4) ~= 0 do n = n + 1 end
    return n
end

function X.budget_units(cx)
    return X.layout.budget and u32(cx + X.layout.budget)
end

-- shared checks for both moves; returns the request or nil, reason
function X.move_request(player_id, wage, years)
    local id, w, yrs = tonumber(player_id), tonumber(wage), tonumber(years)
    if not id or id <= 0 or id ~= floor(id) then return nil, "bad player id" end
    if not w or w < 0 or w > 5000000 then return nil, "wage must be 0 to 5,000,000 a week" end
    if not yrs or yrs ~= floor(yrs) or yrs < 1 or yrs > 5 then return nil, "years must be 1 to 5" end
    if not cave then return nil, "the transfer hook is not installed" end
    local cx, human = X.api_human()
    if not cx then return nil, "no career loaded" end
    if not human or human == NO_CLUB or human == 0 then return nil, "your club is not known" end
    if X.match_busy(cx) then return nil, "a match is being set up or played" end
    if X.sign then return nil, "another move is still running" end
    local slot = X.pid_slot(cx, id)
    local r = slot and rd(cx + slot * PLAYER_STRIDE, PLAYER_STRIDE)
    if not r or u32s(r, 0x30) ~= id then return nil, "player not found" end
    local n = X.squad_size(cx, human)
    if not n then return nil, "your squad could not be read" end
    if n >= X.SIGN_MAX_SQUAD then return nil, string.format("your squad is full (%d players)", n) end
    local end_year = X.contract_end_year(cx, yrs)
    return { cx = cx, human = human, pid = id, slot = slot, r = r, src = u32s(r, PLAYER_CLUB), dst = human,
             units = floor(w * 52 / 100 + 0.5), end_year = end_year, wage = w, n = n,
             name = r:sub(0x39, 0x39 + 45):match("^[^%z]*") }
end

function X.move_queue(q, kind, dry_run, extra)
    local info = { name = q.name, contract_end = string.format("%04d-06-30", q.end_year), salary_year = q.units * 100,
                   squad_after = q.n + 1 }
    for k, v in pairs(extra or {}) do info[k] = v end
    if dry_run then
        X.dry_journal("ai_transfers: %s dry run: %s (%d), %d a week to 30 June %d, squad %d -> %d%s", kind, q.name, q.pid, q.wage,
            q.end_year, q.n, q.n + 1, q.fee_units and string.format(", fee %.2fM", q.fee_units / 10000) or "")
        return true, info
    end
    q.kind, q.cx, q.r = kind, nil, nil
    X.sign = q
    X.sign_results[q.pid] = { done = false }
    journal("ai_transfers: %s: %s (%d) queued for your club, %d a week to 30 June %d%s", kind, q.name, q.pid, q.wage, q.end_year,
        q.fee_units and string.format(", fee %.2fM", q.fee_units / 10000) or "")
    return true, info
end

function X.api.sign_to_user(player_id, wage, years, dry_run)
    local q, why = X.move_request(player_id, wage, years)
    if not q then return false, why end
    if q.src ~= NO_CLUB then return false, "not a free agent" end
    return X.move_queue(q, "sign_to_user", dry_run)
end

function X.api.buy_to_user(player_id, fee, wage, years, dry_run)
    local f = tonumber(fee)
    if not f or f < 0 or f > 2000000000 then return false, "fee must be 0 to 2,000,000,000 euros" end
    local q, why = X.move_request(player_id, wage, years)
    if not q then return false, why end
    local d = rd(q.cx + OFF_DATE, 4)
    if not resolve_window(memory.unpack("u16", d:sub(1, 2)), d:byte(3), d:byte(4)) then return false, "outside the transfer windows" end
    if q.src == NO_CLUB then return false, "a free agent: use sign_to_user" end
    if q.src == q.human then return false, "already your player" end
    if q.src % 16384 >= (u32(q.cx + OFF_TEAM_COUNT) or 0) then return false, "his club could not be read" end
    local hid = floor(q.human / 16384)
    for _, l in ipairs(load_loans(hid)) do
        if l.pid == q.pid then return false, "on loan there, not his club's to sell" end
    end
    local sn = X.squad_size(q.cx, q.src) or 0
    if sn - 1 < X.BUY_MIN_SELLER then return false, string.format("his club would be left with %d players", sn - 1) end
    local budget = X.budget_units(q.cx)
    if not budget then return false, "your transfer budget is not known in this layout" end
    q.fee_units, q.pay = floor(f / 100 + 0.5), true
    if q.fee_units > budget then return false, string.format("fee %.2fM is above your transfer budget %.2fM", f / 1e6, budget / 1e4) end
    local _, wkey = resolve_window(memory.unpack("u16", d:sub(1, 2)), d:byte(3), d:byte(4))
    q.seller_id, q.seller_name, q.key = floor(q.src / 16384), X.team_name(q.cx, q.src), wkey
    q.day = day_number(memory.unpack("u16", d:sub(1, 2)), d:byte(3), d:byte(4))
    q.age = bits(q.r, 0x1C, 0, 6)
    return X.move_queue(q, "buy_to_user", dry_run, { fee = q.fee_units * 100, seller = q.seller_name,
        budget_after = (budget - q.fee_units) * 100 })
end

function X.api.sign_result(player_id)
    return X.sign_results[tonumber(player_id)]
end

function X.sign_done(ok, reason)
    local s = X.sign
    X.sign_results[s.pid] = { done = true, ok = ok, reason = reason }
    X.sign = nil
    journal("ai_transfers: %s: %s (%d) %s", s.kind, s.name, s.pid, ok and ("done: " .. reason) or ("failed: " .. reason))
end

-- salary, contract end and number of one of your players (writes, then a summary)
function X.write_terms(cx, s, pa)
    local old_sal, old_end = u32(pa + 0x15C), rd(pa + 0x138, 4)
    if s.units then X.poke(pa + 0x15C, memory.pack("u32", s.units)) end
    if s.end_year then X.poke(pa + 0x138, memory.pack("u16", s.end_year) .. string.char(6, 30)) end
    local ta = cx + OFF_TEAMS + (s.dst % 16384) * TEAM_STRIDE
    local list, nums = rd(ta + 0x14C, 64 * 8), rd(ta + 0x29A, 64 * 2)
    local k, used = nil, {}
    for i = 0, 63 do
        local p = u32s(list, i * 8 + 4)
        if p == 0 then break end
        if p == s.pid then k = i else used[u16s(nums, i * 2)] = true end
    end
    local numtxt = "not in the squad list"
    if k then
        local num = u16s(nums, k * 2)
        if num >= 1 and num <= 99 and not used[num] then
            numtxt = string.format("number %d (the game's)", num)
        else
            local free = 1
            while used[free] and free < 99 do free = free + 1 end
            X.poke(ta + 0x29A + k * 2, memory.pack("u16", free))
            numtxt = string.format("number %d (game gave %d)", free, num)
        end
    end
    local e = rd(pa + 0x138, 4)
    return k, string.format("squad place %s, %s; salary %d -> %d (x100 EUR a year), contract end %04d-%02d-%02d (was %04d-%02d-%02d)",
        tostring(k), numtxt, old_sal or 0, u32(pa + 0x15C) or 0, memory.unpack("u16", e:sub(1, 2)), e:byte(3), e:byte(4),
        memory.unpack("u16", old_end:sub(1, 2)), old_end:byte(3), old_end:byte(4))
end

-- called from display_frame; true while a move holds the game's transfer step
function X.sign_step(cx)
    local s = X.sign
    if not s then return false end
    if not s.started then
        if state.busy or rd(cave + OFF_STATE, 1) ~= "\0" then return true end
        if X.match_busy(cx) then X.sign_done(false, "a match started before the move") return false end
        local key = rd(cx + s.slot * PLAYER_STRIDE + 0x2C, 8)
        if not key or memory.unpack("u32", key:sub(5, 8)) ~= s.pid then X.sign_done(false, "player record moved") return false end
        if u32(cx + s.slot * PLAYER_STRIDE + PLAYER_CLUB) ~= s.src then X.sign_done(false, "he is no longer at the same club") return false end
        if s.pay and (X.budget_units(cx) or 0) < s.fee_units then X.sign_done(false, "transfer budget too low now") return false end
        local rec = memory.pack("u32", 0) .. key .. memory.pack("u32", s.dst) .. memory.pack("u32", s.src)
            .. string.rep("\0", 12) .. memory.pack("u64", cave + OFF_FAKE_REF) .. string.rep("\0", 8)
        memory.write(cave + OFF_RECORD, rec)
        memory.write(cave + SLOT_RELEASE, memory.pack("u64", (s.src == NO_CLUB) and (cave + OFF_RET) or (base + RVA_RELEASE)))
        -- v106: a release to the free agents has no club to join (as CPU releases)
        memory.write(cave + SLOT_FINAL, memory.pack("u64", (s.dst == NO_CLUB) and (cave + OFF_RET) or (base + RVA_FINALIZE)))
        memory.write(cave + OFF_STATE, "\1")
        s.started, s.t0 = true, os.time()
        return true
    end
    if rd(cave + OFF_STATE, 1) ~= "\3" then
        if not s.warned and os.time() - s.t0 > 60 then
            s.warned = true
            journal("ai_transfers: %s: %s still waiting for the game to run the move (60 s)", s.kind, s.name)
        end
        return true
    end
    memory.write(cave + OFF_STATE, "\0")
    local pa = cx + s.slot * PLAYER_STRIDE
    if u32(pa + PLAYER_CLUB) ~= s.dst or u32(pa + 0x30) ~= s.pid then
        X.sign_done(false, string.format("did not land at your club (club now 0x%08X)", u32(pa + PLAYER_CLUB) or 0))
        return false
    end
    local ok, txt = (s.finish or X.fin_in)(cx, s, pa)
    if ok and s.dst == X.sign_human then X.record_signing(cx, s, pa) end
    X.touch(s.pid, "club")
    X.sign_done(ok, txt)
    return false
end

-- a fee between your transfer budget and a CPU club: sign = -1 you pay, +1 you receive. The CPU
-- side goes into the moved file (buyer|seller|fee M|window key), like a CPU move.
function X.book_fee(cx, s, sign, buyer_id, seller_id)
    local before = X.budget_units(cx)
    X.poke(cx + X.layout.budget, memory.pack("u32", math.max(0, before + sign * s.fee_units)))
    local hid = floor(X.sign_human / 16384)
    X.hist_append(hid, string.format("%d|%d|%d|%d|%.2f|%s|a%d", s.pid, s.day, buyer_id, seller_id, s.fee_units / 10000, s.key, s.age))
    return string.format("fee %.2fM, transfer budget %.2fM -> %.2fM", s.fee_units / 10000, before / 10000, (X.budget_units(cx) or 0) / 10000)
end

-- signing or buying: his terms, then the fee
function X.fin_in(cx, s, pa)
    X.sign_human = s.dst
    local k, txt = X.write_terms(cx, s, pa)
    if s.fee_units then
        txt = string.format("%s; from %s, %s", txt, s.seller_name, X.book_fee(cx, s, -1, floor(s.dst / 16384), s.seller_id))
    end
    return k ~= nil, txt
end

-- set_contract(player_id, wage, years, dry_run): a renewal for one of your players, any day.
-- The game's Salary Budget is the wage ceiling minus the squad's salaries, so it follows by itself.
function X.api.set_contract(player_id, wage, years, dry_run)
    local w, yrs = tonumber(wage), tonumber(years)
    if not w or w < 0 or w > 5000000 then return false, "wage must be 0 to 5,000,000 a week" end
    if not yrs or yrs ~= floor(yrs) or yrs < 1 or yrs > 5 then return false, "years must be 1 to 5" end
    local pa, r = X.own_record(player_id)
    if not pa then return false, r end
    local cx, human = X.api_human()
    local s = { pid = tonumber(player_id), dst = human, units = floor(w * 52 / 100 + 0.5), end_year = X.contract_end_year(cx, yrs) }
    local name = r:sub(0x39, 0x39 + 45):match("^[^%z]*")
    local info = { name = name, contract_end = string.format("%04d-06-30", s.end_year), salary_year = s.units * 100,
                   salary_year_before = u32s(r, 0x15C) * 100 }
    if dry_run then
        X.dry_journal("ai_transfers: set_contract dry run: %s (%d), %d a week to 30 June %d", name, s.pid, w, s.end_year)
        return true, info
    end
    local _, txt = X.write_terms(cx, s, pa)
    if u32(pa + 0x15C) ~= s.units or u16s(rd(pa + 0x138, 2), 0) ~= s.end_year then return false, "write not confirmed" end
    X.touch(s.pid, "contract")
    journal("ai_transfers: set_contract: %s (%d) %s", name, s.pid, txt)
    return true, info
end

-- set_squad_number(player_id, number): 1 to 99, refused when another of your players has it
function X.api.set_squad_number(player_id, number)
    local num = tonumber(number)
    if not num or num ~= floor(num) or num < 1 or num > 99 then return false, "number must be 1 to 99" end
    local pa, r = X.own_record(player_id)
    if not pa then return false, r end
    local cx, human = X.api_human()
    local ta = cx + OFF_TEAMS + (human % 16384) * TEAM_STRIDE
    local list, nums = rd(ta + 0x14C, 64 * 8), rd(ta + 0x29A, 64 * 2)
    local id, k = tonumber(player_id), nil
    for i = 0, 63 do
        local p = u32s(list, i * 8 + 4)
        if p == 0 then break end
        if p == id then k = i
        elseif u16s(nums, i * 2) == num then
            local o = X.pid_slot(cx, p)
            local orr = o and rd(cx + o * PLAYER_STRIDE, PLAYER_STRIDE)
            return false, string.format("number %d is taken by %s", num, orr and orr:sub(0x39, 0x39 + 45):match("^[^%z]*") or tostring(p))
        end
    end
    if not k then return false, "not in your squad list" end
    local old = u16s(nums, k * 2)
    X.poke(ta + 0x29A + k * 2, memory.pack("u16", num))
    if u16s(rd(ta + 0x29A + k * 2, 2), 0) ~= num then return false, "write not confirmed" end
    journal("ai_transfers: set_squad_number: %s (%d) %d -> %d", r:sub(0x39, 0x39 + 45):match("^[^%z]*"), id, old, num)
    return true
end

-- free_agents(filter): free agents, best overall first. filter (all optional): position ("CMF"),
-- min_overall, max_age, min_age, name (part, case ignored), limit (default 50, at most 500).
-- Rows: player_id, name, age, position, overall, market_value (euros, as the game shows it),
-- weekly_wage (his last wage, euros a week). The list is built once per game day.
function X.api.free_agents(filter)
    local cx, human = X.api_human()
    if not cx then return nil end
    local day = X.api_day(cx)
    if not X.fa_cache or X.fa_cache.day ~= day or X.fa_cache.cx ~= cx then
        local np, rows = u32(cx + OFF_PLAYER_COUNT) or 0, {}
        for i0 = 0, np - 1, 2000 do
            local n = math.min(2000, np - i0)
            local s = rd(cx + i0 * PLAYER_STRIDE, n * PLAYER_STRIDE)
            for k = 0, s and n - 1 or -1 do
                local o = k * PLAYER_STRIDE
                if u32s(s, o + PLAYER_CLUB) == NO_CLUB and u32s(s, o + 0x30) ~= 0 then
                    local r = s:sub(o + 1, o + PLAYER_STRIDE)
                    local pi = bits(r, 0x07, 4, 4) + 1
                    local ab = X.read_abilities(r)
                    local ovr = (ab and POS[pi]) and overall(ab, pi, X.rbit(r, 276, 2) + 1) or nil
                    local units, mk = u32s(r, 0x174), r:byte(0x179 + 1)
                    rows[#rows + 1] = { player_id = u32s(r, 0x30), name = r:sub(0x39, 0x39 + 45):match("^[^%z]*"),
                        age = bits(r, 0x1C, 0, 6), position = POS[pi], overall = ovr,
                        market_value = (ovr and mk > 0) and floor(units * ovr / mk) * 100 or units * 100,
                        weekly_wage = floor(u32s(r, 0x15C) * 100 / 52 / 100) * 100 }
                end
            end
        end
        table.sort(rows, function(a, b) return (a.overall or 0) > (b.overall or 0) end)
        X.fa_cache = { day = day, cx = cx, rows = rows }
    end
    -- a player signed today leaves the list at once
    filter = filter or {}
    local lim = math.min(tonumber(filter.limit) or 50, 500)
    local nm = filter.name and string.lower(filter.name)
    local out = {}
    for _, p in ipairs(X.fa_cache.rows) do
        if (not filter.position or p.position == filter.position)
            and (not filter.min_overall or (p.overall or 0) >= filter.min_overall)
            and (not filter.max_age or p.age <= filter.max_age) and (not filter.min_age or p.age >= filter.min_age)
            and (not nm or string.find(string.lower(p.name), nm, 1, true))
            and u32(cx + X.pid_slot(cx, p.player_id) * PLAYER_STRIDE + PLAYER_CLUB) == NO_CLUB then
            out[#out + 1] = p
            if #out >= lim then break end
        end
    end
    return out
end

-- Sales and loans for Technical Area (v84). Same cave and guards as buy_to_user: a transfer window,
-- no match, one move at a time, results through sign_result(player_id).
--   sell_from_user(player_id, to_team_id, fee, dry_run): your player to a CPU club; the fee is added
--     to your transfer budget and booked as that club's purchase.
--   loan_from_user(player_id, to_team_id, wage_share_pct, fee, dry_run): your player to a CPU club
--     until 1 July; they pay wage_share_pct of his salary. His salary leaves your payroll with him,
--     so your part (100 - share) is charged by lowering your wage ceiling by that much, given back
--     when he returns (27 Nov: exact both ways; the budget module's January/July cap must
--     subtract loan_wage_charge(), see findings 66).
--   loan_to_user(player_id, fee, wage_share_pct, dry_run): a CPU club's player joins you until
--     1 July; his salary on your books is wage_share_pct of his salary, the full salary is put back
--     when he returns. The fee comes off your budget.
-- User loans: modules\fl27_ai_userloans_<club>.txt, one line per loan:
--   dir|pid|parent ident|loan club ident|share|salary|charge|return day|window key|name
-- (dir out = your player away, in = a CPU player with you; salary and charge in 100 EUR a year).
-- On the first ML day on or after the return day the player is moved back (any day, no window).
X.BUY_MIN_OWN = 16

function X.uloan_path(hid) return string.format("%smodules\\fl27_ai_userloans_%s.txt", sider_dir, X.ftag(hid)) end

function X.uloans(hid)
    if X.ul and X.ul.hid == hid then return X.ul.list end
    local list = {}
    local f = open_read(X.uloan_path(hid))
    if f then
        for line in f:lines() do
            local d, pid, par, club, sh, sal, ch, back, key, nm = line:match("^(%a+)|(%d+)|(%d+)|(%d+)|(%d+)|(%d+)|(%d+)|(%d+)|([^|]*)|(.*)$")
            if d then
                list[#list + 1] = { dir = d, pid = tonumber(pid), parent = tonumber(par), club = tonumber(club), share = tonumber(sh),
                    salary = tonumber(sal), charge = tonumber(ch), back = tonumber(back), key = key, name = nm }
            end
        end
        f:close()
    end
    X.ul = { hid = hid, list = list }
    return list
end

function X.uloans_save(hid)
    local list = X.uloans(hid)
    rewrite(X.uloan_path(hid), function(f)
        -- a header line: an empty file would make the reader fall back to the .bak copy
        f:write("# dir|pid|parent|club|share|salary|charge|return day|window|name\n")
        for _, l in ipairs(list) do
            f:write(string.format("%s|%d|%d|%d|%d|%d|%d|%d|%s|%s\n", l.dir, l.pid, l.parent, l.club, l.share, l.salary, l.charge,
                l.back, l.key or "", l.name or ""))
        end
    end)
end

function X.uloan_of(hid, pid)
    for _, l in ipairs(X.uloans(hid)) do if l.pid == pid then return l end end
    return nil
end

function X.uloan_drop(hid, pid)
    local list = X.uloans(hid)
    for i = #list, 1, -1 do if list[i].pid == pid then table.remove(list, i) end end
    X.uloans_save(hid)
end

-- your wage ceiling lowered for your share of players loaned out (100 EUR a year), for the budget module
function X.api.loan_wage_charge()
    local cx, human = X.api_human()
    if not human then return 0 end
    local n = 0
    for _, l in ipairs(X.uloans(floor(human / 16384))) do if l.dir == "out" then n = n + l.charge end end
    return n
end

-- your loans now: { direction, player_id, name, parent_id, club_id, wage_share_pct, returns }
function X.api.loans()
    local cx, human = X.api_human()
    if not human then return nil end
    local out = {}
    for _, l in ipairs(X.uloans(floor(human / 16384))) do
        local by = 2000
        while by < 2100 and day_number(by, 7, 1) < l.back do by = by + 1 end
        out[#out + 1] = { direction = l.dir, player_id = l.pid, name = l.name, parent_id = floor(l.parent / 16384),
            club_id = floor(l.club / 16384), wage_share_pct = l.share, returns = string.format("%04d-07-01", by),
            our_wage_cost_year = (l.dir == "out" and l.charge or floor(l.salary * l.share / 100 + 0.5)) * 100 }
    end
    return out
end

function X.wage_field() return X.layout.budget and X.layout.budget + 0x14 end

-- the day number of 1 July after today's season
function X.return_day(cx)
    local d = rd(cx + OFF_DATE, 4)
    local y, mo = memory.unpack("u16", d:sub(1, 2)), d:byte(3)
    local sy = (mo >= 7) and y or y - 1
    return day_number(sy + 1, 7, 1), sy + 1
end

-- checks for a move out of your club; returns the request or nil, reason
function X.out_request(player_id, to_team_id, fee)
    local f = tonumber(fee)
    if not f or f < 0 or f > 2000000000 then return nil, "fee must be 0 to 2,000,000,000 euros" end
    if not cave then return nil, "the transfer hook is not installed" end
    if X.sign then return nil, "another move is still running" end
    local pa, r = X.own_record(player_id)
    if not pa then return nil, r end
    local cx, human = X.api_human()
    local id = tonumber(player_id)
    local d = rd(cx + OFF_DATE, 4)
    local y, mo, dd = memory.unpack("u16", d:sub(1, 2)), d:byte(3), d:byte(4)
    local _, wkey = resolve_window(y, mo, dd)
    if not wkey then return nil, "outside the transfer windows" end
    local hid = floor(human / 16384)
    if X.uloan_of(hid, id) then return nil, "he is on a loan already" end
    local w = X.world(cx)
    local dst = w.ident_of[tonumber(to_team_id) or -1]
    if not dst then return nil, "unknown club" end
    if dst == human then return nil, "that is your club" end
    local ta = cx + OFF_TEAMS + (dst % 16384) * TEAM_STRIDE
    if u16s(rd(ta + 0x2EC, 2), 0) == 65535 then return nil, "not a league club" end
    local bn = X.squad_size(cx, dst) or 40
    if bn >= X.SIGN_MAX_SQUAD then return nil, string.format("%s's squad is full (%d players)", X.team_name(cx, dst), bn) end
    local n = X.squad_size(cx, human) or 0
    if n - 1 < X.BUY_MIN_OWN then return nil, string.format("your squad would be left with %d players", n - 1) end
    if not X.budget_units(cx) then return nil, "your transfer budget is not known in this layout" end
    return { pid = id, slot = X.pid_slot(cx, id), src = human, dst = dst, name = r:sub(0x39, 0x39 + 45):match("^[^%z]*"),
             fee_units = floor(f / 100 + 0.5), key = wkey, day = day_number(y, mo, dd), age = bits(r, 0x1C, 0, 6),
             salary = u32s(r, 0x15C), buyer_id = floor(dst / 16384), buyer_name = X.team_name(cx, dst), hid = hid, human = human, cx = cx }
end

function X.queue_move(q, kind, dry_run, info, finish)
    if dry_run then
        X.dry_journal("ai_transfers: %s dry run: %s (%d) %s", kind, q.name, q.pid, info.summary or "")
        return true, info
    end
    q.kind, q.finish, q.cx = kind, finish, nil
    X.sign = q
    X.sign_results[q.pid] = { done = false }
    journal("ai_transfers: %s: %s (%d) queued: %s", kind, q.name, q.pid, info.summary or "")
    return true, info
end

function X.api.sell_from_user(player_id, to_team_id, fee, dry_run)
    local q, why = X.out_request(player_id, to_team_id, fee)
    if not q then return false, why end
    local info = { name = q.name, to = q.buyer_name, fee = q.fee_units * 100, budget_after = (X.budget_units(q.cx) + q.fee_units) * 100 }
    info.summary = string.format("to %s for %.2fM", q.buyer_name, q.fee_units / 10000)
    return X.queue_move(q, "sell_from_user", dry_run, info, function(cx, s, pa)
        X.sign_human = s.src
        return true, string.format("now at %s; %s", s.buyer_name, X.book_fee(cx, s, 1, s.buyer_id, s.hid))
    end)
end

function X.api.loan_from_user(player_id, to_team_id, wage_share_pct, fee, dry_run)
    local sh = tonumber(wage_share_pct)
    if not sh or sh ~= floor(sh) or sh < 0 or sh > 100 then return false, "wage share must be 0 to 100" end
    local q, why = X.out_request(player_id, to_team_id, fee)
    if not q then return false, why end
    if not X.wage_field() then return false, "your wage ceiling is not known in this layout" end
    local back, by = X.return_day(q.cx)
    q.share, q.charge, q.back = sh, floor(q.salary * (100 - sh) / 100 + 0.5), back
    local info = { name = q.name, to = q.buyer_name, fee = q.fee_units * 100, wage_share_pct = sh,
                   our_wage_cost_year = q.charge * 100, returns = string.format("%04d-07-01", by) }
    info.summary = string.format("on loan to %s until 1 July %d, they pay %d%%, our part %.2fM a year, fee %.2fM", q.buyer_name, by, sh,
        q.charge / 10000, q.fee_units / 10000)
    return X.queue_move(q, "loan_from_user", dry_run, info, function(cx, s, pa)
        X.sign_human = s.src
        local txt = X.book_fee(cx, s, 1, s.buyer_id, s.hid)
        local wf = cx + X.wage_field()
        local c0 = u32(wf)
        X.poke(wf, memory.pack("u32", math.max(0, c0 - s.charge)))
        local list = X.uloans(s.hid)
        list[#list + 1] = { dir = "out", pid = s.pid, parent = s.src, club = s.dst, share = s.share, salary = s.salary,
                            charge = s.charge, back = s.back, key = s.key, name = s.name }
        X.uloans_save(s.hid)
        return true, string.format("on loan at %s; %s; wage ceiling %.2fM -> %.2fM", s.buyer_name, txt, c0 / 10000, (u32(wf) or 0) / 10000)
    end)
end

function X.api.loan_to_user(player_id, fee, wage_share_pct, dry_run)
    local sh = tonumber(wage_share_pct)
    if not sh or sh ~= floor(sh) or sh < 0 or sh > 100 then return false, "wage share must be 0 to 100" end
    -- the buy checks (window, not a free agent, seller keeps 16, fee within budget); wage and years unused
    local ok, info = X.api.buy_to_user(player_id, fee, 0, 1, true)
    if not ok then return false, info end
    local q = X.move_request(player_id, 0, 1)
    local hid = floor(q.human / 16384)
    if X.uloan_of(hid, q.pid) then return false, "he is on a loan already" end
    local d = rd(q.cx + OFF_DATE, 4)
    local y, mo, dd = memory.unpack("u16", d:sub(1, 2)), d:byte(3), d:byte(4)
    local _, wkey = resolve_window(y, mo, dd)
    local back, by = X.return_day(q.cx)
    q.fee_units, q.key, q.day, q.age = floor(tonumber(fee) / 100 + 0.5), wkey, day_number(y, mo, dd), bits(q.r, 0x1C, 0, 6)
    q.seller_id, q.seller_name, q.hid, q.share, q.back, q.pay = floor(q.src / 16384), X.team_name(q.cx, q.src), hid, sh, back, true
    q.salary = u32s(q.r, 0x15C)
    q.units, q.end_year = floor(q.salary * sh / 100 + 0.5), nil
    local inf = { name = q.name, from = q.seller_name, fee = q.fee_units * 100, wage_share_pct = sh, our_wage_year = q.units * 100,
                  returns = string.format("%04d-07-01", by), budget_after = info.budget_after }
    inf.summary = string.format("on loan from %s until 1 July %d, we pay %d%% (%.2fM a year), fee %.2fM", q.seller_name, by, sh,
        q.units / 10000, q.fee_units / 10000)
    q.r = nil
    return X.queue_move(q, "loan_to_user", dry_run, inf, function(cx, s, pa)
        X.sign_human = s.dst
        local k, txt = X.write_terms(cx, s, pa)
        txt = string.format("%s; %s", txt, X.book_fee(cx, s, -1, s.hid, s.seller_id))
        local list = X.uloans(s.hid)
        list[#list + 1] = { dir = "in", pid = s.pid, parent = s.src, club = s.dst, share = s.share, salary = s.salary,
                            charge = 0, back = s.back, key = s.key, name = s.name }
        X.uloans_save(s.hid)
        return k ~= nil, txt
    end)
end

-- returns: on the first ML day on or after a loan's return day, one move at a time (any day)
-- Loans of a club you managed before a job change in this career (29 Nov: they keep
-- running): returned on their day like your own, but with no wage ceiling change (that field is your
-- new club's now) and no squad-size wait. Old clubs come from fl27_ai_follow.txt lines for your club.
function X.uloan_due(cx)
    if X.sign or not cave then return false end
    local human = X.human_live(cx)
    if not human or human == NO_CLUB or human == 0 then return false end
    local hid = floor(human / 16384)
    if X.old_hids_for ~= hid then
        X.old_hids_for, X.old_hids = hid, {}
        local f = open_read(X.follow_path())
        if f then
            for line in f:lines() do
                local new, old = line:match("^(%d+)|(%d+)|")
                if tonumber(new) == hid and tonumber(old) ~= hid then X.old_hids[#X.old_hids + 1] = tonumber(old) end
            end
            f:close()
        end
    end
    for _, oh in ipairs(X.old_hids) do
        if X.uloan_step(cx, oh, human, true) then return true end
    end
    return X.uloan_step(cx, hid, human, false)
end

function X.uloan_step(cx, hid, human, old)
    local list = X.uloans(hid)
    if #list == 0 then return false end
    local today = X.api_day(cx)
    for _, l in ipairs(list) do
        local slot = X.pid_slot(cx, l.pid)
        local club = slot and u32(cx + slot * PLAYER_STRIDE + PLAYER_CLUB)
        if today and today < l.back and club ~= l.club and not old then
            -- an older save from before the loan: it never happened here, nothing to give back
            X.uloan_drop(hid, l.pid)
            journal("ai_transfers: loan of %s (%d) is not in this save (he is not at the loan club), record dropped", l.name, l.pid)
            return true
        end
        if today and today >= l.back and not X.match_busy(cx) then
            local s = { pid = l.pid, slot = slot, name = l.name, hid = hid, kind = l.dir == "out" and "loan return (to you)" or "loan return (to " .. X.team_name(cx, l.parent) .. ")" }
            if club ~= l.club then
                -- not where we left him (released at the end of his contract, or moved by the game)
                if l.dir == "out" and not old then
                    local wf = cx + X.wage_field()
                    X.poke(wf, memory.pack("u32", u32(wf) + l.charge))
                end
                X.uloan_drop(hid, l.pid)
                journal("ai_transfers: loan of %s (%d) ended without a move: he is not at the loan club any more (club 0x%08X)%s", l.name, l.pid,
                    club or 0, (l.dir == "out" and not old) and string.format(", wage ceiling +%.2fM back", l.charge / 10000) or "")
                return true
            end
            s.src, s.dst = l.club, l.parent
            if old then
                s.kind = "loan return (old club " .. X.team_name(cx, l.parent) .. ")"
                s.finish = function(cx2, s2, pa)
                    if l.dir == "in" then X.poke(pa + 0x15C, memory.pack("u32", l.salary)) end
                    X.uloan_drop(hid, l.pid)
                    return true, string.format("back at %s%s (loan arranged before your job change)", X.team_name(cx2, l.parent),
                        l.dir == "in" and string.format(", salary %d restored", l.salary) or "")
                end
            elseif l.dir == "out" then
                if (X.squad_size(cx, human) or 40) >= X.SIGN_MAX_SQUAD then
                    if not l.warned then l.warned = true journal("ai_transfers: %s cannot come back from loan, your squad is full", l.name) end
                    return false
                end
                s.finish = function(cx2, s2, pa)
                    X.sign_human = human
                    local k, txt = X.write_terms(cx2, s2, pa)
                    local wf = cx2 + X.wage_field()
                    local c0 = u32(wf)
                    X.poke(wf, memory.pack("u32", c0 + l.charge))
                    X.uloan_drop(hid, l.pid)
                    return true, string.format("back from %s, %s; wage ceiling %.2fM -> %.2fM", X.team_name(cx2, l.club), txt, c0 / 10000, (u32(wf) or 0) / 10000)
                end
            else
                s.finish = function(cx2, s2, pa)
                    X.poke(pa + 0x15C, memory.pack("u32", l.salary))
                    X.uloan_drop(hid, l.pid)
                    return true, string.format("back at %s, salary %d restored (x100 EUR a year)", X.team_name(cx2, l.parent), l.salary)
                end
            end
            X.sign = s
            X.sign_results[l.pid] = { done = false }
            journal("ai_transfers: %s: %s (%d) queued", s.kind, l.name, l.pid)
            return true
        end
    end
    return false
end

-- research: the 15 best free agents by overall, for picking a test signing
function X.free_agents_log()
    local cx = find_context()
    if not cx then journal("ai_transfers: freeagents, no ML loaded") return end
    local np, rows = u32(cx + OFF_PLAYER_COUNT) or 0, {}
    for i0 = 0, np - 1, 2000 do
        local n = math.min(2000, np - i0)
        local s = rd(cx + i0 * PLAYER_STRIDE, n * PLAYER_STRIDE)
        for k = 0, s and n - 1 or -1 do
            local o = k * PLAYER_STRIDE
            if u32s(s, o + PLAYER_CLUB) == NO_CLUB and u32s(s, o + 0x30) ~= 0 then
                rows[#rows + 1] = { pid = u32s(s, o + 0x30), ovr = s:byte(o + 0x179 + 1), age = s:byte(o + 0x178 + 1),
                                    name = s:sub(o + 0x39, o + 0x39 + 45):match("^[^%z]*") }
            end
        end
    end
    table.sort(rows, function(a, b) return a.ovr > b.ovr end)
    journal("ai_transfers: freeagents: %d free agents; best 15:", #rows)
    for i = 1, math.min(15, #rows) do
        local r = rows[i]
        journal("ai_transfers: freeagents: %d  %s, %d, age %d", r.pid, r.name, r.ovr, r.age)
    end
end

-- set_teams: logged only (the game calls it on every career load as well as before a match)
function m.set_teams(ctx, home, away)
    journal("ai_transfers: set_teams %s v %s", tostring(home), tostring(away))
end

-- match-menu flow files arm the pre-match pause; leaving the menus clears it
function m.livecpk_data_ready(ctx, filename)
    if type(filename) ~= "string" or #filename > 300 then return end
    local f = filename:lower()
    if f:find("matchmenu", 1, true) then
        if not X.prematch_t and not X.live then
            journal("ai_transfers: pre-match menu (%s): Technical Area writes paused", filename)
        end
        X.prematch_t = os.time()
    elseif X.prematch_t and not X.live and f:find("cmnpostmenureturn.json", 1, true) then
        X.prematch_t = nil
        journal("ai_transfers: pre-match menu left (%s): Technical Area writes allowed again", filename)
    end
end

-- ---------------------------------------------------------------------------------------------
-- League, club and squad figures for Technical Area: leagues, league_table, leaders, squad,
-- club, club_summary, fixtures. Read only, cached per game day. Layouts that carry rec_base,
-- cstats and comps only (GigaPack caps).
--   match records: rec_base = record 0; the season's records start at record 65536, one
--   contiguous block per competition with every fixture of the season, played or not (header
--   +20 u16 competition id = league id for leagues, +24 u16 year, +26 month, +27 day, +36/+40
--   home/away club identity, +44 home goals, +47 away goals; entries from +52, two sides of
--   17 x 16 bytes: u64 key, u8 goals, u8 assists, u16, u32 minutes (bits 0-6) and rating x10
--   (bits 7-13); the first 11 of a side started; a fixture not played yet has no line-ups).
--   cstats: your club's season table, 0x2C a row: u64 key, three blocks of six u16; the third is
--   the season total: club games, appearances, goals, assists, rated games, rating sum x10.
--   comps: the competition table, 0x314 a row: u16 competition id, name.
--   team record: +0x04 name, +0x14C the squad (u64 keys, ended by an invalid key), +0x2EC
--   league id and standings, +0x418 country id (a national team carries its country's id).
--   player record: +0x138 contract end (u16 year, u8 month, u8 day), +0x15C salary a year in
--   units of 100 EUR (the game shows it weekly: / 52).
-- The competition map is built in small steps (X.bscan_step from display_frame), again a week
-- later (cup ties are drawn during the season) and at the season change.
X.REC_SIZE, X.REC_FIRST, X.BSCAN_STEP = 596, 65536, 440

function X.api_day(cx)
    local d = rd(cx + OFF_DATE, 4)
    if not d then return nil end
    local y, mo, dd = memory.unpack("u16", d:sub(1, 2)), d:byte(3), d:byte(4)
    return day_number(y, mo, dd), (mo >= 7) and y or y - 1
end

function X.api_ready()
    local cx, human = X.api_human()
    if human and X.layout and X.layout.rec_base then return cx, human end
    return nil
end

function X.team_name(cx, ident)
    X.tnames = X.tnames or {}
    local nm = X.tnames[ident]
    if not nm then
        local raw = rd(cx + OFF_TEAMS + (ident % 16384) * TEAM_STRIDE + 4, 64)
        nm = raw and raw:match("^[^%z]*") or ""
        X.tnames[ident] = nm
    end
    return nm
end

function X.comp_name(cx, id)
    local t = X.cnames
    if not (t and t.cx == cx) then
        t = { cx = cx }
        local base, n = cx + X.layout.comps, floor((X.layout.rec_base - X.layout.comps) / 0x314)
        for k = 0, n - 1, 64 do
            local s = rd(base + k * 0x314, math.min(64, n - k) * 0x314)
            if not s then break end
            for j = 0, #s / 0x314 - 1 do
                local o = j * 0x314
                local nm = s:sub(o + 3, o + 62):match("^[^%z]*")
                if #nm >= 2 and nm:byte(1) >= 32 then t[u16s(s, o)] = nm end
            end
        end
        X.cnames = t
    end
    return t[id]
end

-- every club of the world: slot of a team id, league of a slot, the leagues with their clubs.
-- Rebuilt each game day (league ids change at the season change).
function X.world(cx)
    local day = X.api_day(cx)
    local w = X.wcache
    if w and w.cx == cx and w.day == day then return w end
    local nt = u32(cx + OFF_TEAM_COUNT) or 0
    w = { cx = cx, day = day, slot_of = {}, ident_of = {}, lid_of = {}, leagues = {}, nation = {}, nation_tid = {} }
    for i = 0, nt - 1 do
        local a = cx + OFF_TEAMS + i * TEAM_STRIDE
        local ident, s, c, conf = u32(a), rd(a + 0x2EC, 2), rd(a + 0x418, 1), rd(a + 0x41C, 1)
        if ident and ident % 16384 == i and ident >= 16384 and s then
            local tid, lid = floor(ident / 16384), s:byte(1) + s:byte(2) * 256
            w.slot_of[tid], w.ident_of[tid] = i, ident
            if lid ~= 65535 then
                w.lid_of[i] = lid
                local l = w.leagues[lid]
                if not l then l = { slots = {}, countries = {} } w.leagues[lid] = l end
                l.slots[#l.slots + 1] = i
                if c then l.countries[c:byte(1)] = (l.countries[c:byte(1)] or 0) + 1 end
            elseif c and conf and conf:byte(1) <= 5 then
                -- a national team (no league, confederation 0-5 at +0x41C) names its country; the
                -- lowest team id wins (national teams come first in the team list)
                local k = c:byte(1)
                if not w.nation_tid[k] or tid < w.nation_tid[k] then
                    w.nation[k], w.nation_tid[k] = X.team_name(cx, ident), tid
                end
            end
        end
    end
    X.wcache = w
    return w
end

-- one step of the competition map: X.BSCAN_STEP records a call
function X.bscan_step()
    local b = X.bscan
    local cx = find_context()
    if cx ~= b.cx or not X.layout.rec_base then X.bscan = nil return end
    local RS = X.REC_SIZE
    local n = math.min(X.BSCAN_STEP, 131000 - b.k)
    local s = n > 0 and rd(cx + X.layout.rec_base + b.k * RS, n * RS)
    if not s then X.bscan = nil return end
    for j = 0, n - 1 do
        local o = j * RS
        local y = u16s(s, o + 24)
        if y >= 2020 and y <= 2070 then
            b.empty = 0
            local comp = u16s(s, o + 20)
            local run = b.runs[#b.runs]
            if not (run and run.comp == comp and run.to == b.k + j - 1) then
                -- rr: every round code under 46 (a round robin); first: its first match day
                run = { comp = comp, from = b.k + j, to = b.k + j, clubs = {}, rr = true,
                        first = day_number(y, s:byte(o + 27), s:byte(o + 28)) }
                b.runs[#b.runs + 1] = run
            end
            run.to = b.k + j
            if s:byte(o + 23) >= 46 then run.rr = false end
            local h, a = u32s(s, o + 36), u32s(s, o + 40)
            if h ~= 0xFFFFFFFF then run.clubs[h] = true end
            if a ~= 0xFFFFFFFF then run.clubs[a] = true end
        else
            b.empty = b.empty + 1
        end
    end
    b.k = b.k + n
    if n <= 0 or b.empty >= 3000 then
        X.bmap = { cx = cx, season = b.season, day = b.day, runs = b.runs }
        X.bscan, X.lgs_cache, X.club_cache, X.cd_cache = nil, {}, {}, {}
    end
end

-- the competition map for this career and season; nil until the first one is built
function X.blocks(cx)
    local day, season = X.api_day(cx)
    local m = X.bmap
    local fresh = m and m.cx == cx and m.season == season
    if not (fresh and day - m.day < 7) and not X.bscan then
        X.bscan = { cx = cx, season = season, day = day, k = X.REC_FIRST, empty = 0, runs = {} }
    end
    return fresh and m or nil
end

-- read the blocks of the runs chosen by want(run) and call each(s, q, run) per record
function X.each_record(cx, m, want, each)
    local RS = X.REC_SIZE
    for _, run in ipairs(m.runs) do
        if want(run) then
            local s = rd(cx + X.layout.rec_base + run.from * RS, (run.to - run.from + 1) * RS)
            if not s or u16s(s, 20) ~= run.comp then X.bmap = nil return false end
            for q = 0, #s - RS, RS do each(s, q, run) end
        end
    end
    return true
end

-- scorers of a played record: { pid, slot, side "home"/"away", goals }, home first. Goals as the record
-- credits them per player. Own goals are not known to be credited to anyone, so the goals may add up to
-- less than the score.
function X.scorers(s, q)
    local out = {}
    for side = 0, 1 do
        local b = q + 52 + side * 272
        for i = 0, 16 do
            local e = b + i * 16
            local slot, pid, g = u32s(s, e), u32s(s, e + 4), s:byte(e + 9)
            if slot < 0xFFFF and pid ~= 0 and g > 0 then
                out[#out + 1] = { pid = pid, slot = slot, side = side == 0 and "home" or "away", goals = g }
            end
        end
    end
    return out
end

-- add one side of a record to per-player totals t[pid] (and the ratings list if r_list)
-- v100: entry u32 at +12: bits 0-6 minutes, 7-13 rating x10, 14-17 a position code, bit 19 a
-- yellow card (seen only in played matches; provisional), bit 21 started (clear = came on), bit 22
-- always set. Simulated matches: 11 a side, all started, 90 minutes, no cards. Bytes +10/+11 always 0.
-- Not in the records: shots, saves, fouls, red cards (no bit found yet).
function X.add_side(s, q, side, t, r_list, dn)
    local b = q + 52 + side * 272
    local pl = X.user_played(s, q)
    local ident = u32s(s, q + 36 + side * 4)
    local sc = X.score(s, q)
    local conceded = side == 0 and sc.as or sc.hs
    local date = string.format("%04d-%02d-%02d", u16s(s, q + 24), s:byte(q + 27), s:byte(q + 28))
    for i = 0, 16 do
        local e = b + i * 16
        local slot, pid = u32s(s, e), u32s(s, e + 4)
        local a = u32s(s, e + 12)
        local mins, r = a % 128, floor(a / 128) % 128
        -- v110: the first word is the player key (not always the slot); empty entries have no id
        if pid ~= 0 and slot ~= 0xFFFF and slot ~= 0xFFFFFFFF and (i < 11 or mins > 0) then
            local p = t[pid]
            if not p then p = { apps = 0, starts = 0, goals = 0, assists = 0, rated = 0, rsum = 0, real = 0, minutes = 0,
                                sub_on = 0, sub_off = 0, yellow = 0, clean_sheets = 0, played_by_you = 0, rsim = 0 } t[pid] = p end
            p.apps, p.goals, p.assists, p.team, p.slot = p.apps + 1, p.goals + s:byte(e + 9), p.assists + s:byte(e + 10), ident, (slot < 0xFFFF) and slot or p.slot
            local started = floor(a / 2097152) % 2 == 1
            if started then p.starts = p.starts + 1 else p.sub_on = p.sub_on + 1 end
            if started and mins < 90 then p.sub_off = p.sub_off + 1 end
            p.minutes = p.minutes + mins
            if floor(a / 524288) % 2 == 1 then p.yellow = p.yellow + 1 end
            if conceded == 0 and mins >= 60 then p.clean_sheets = p.clean_sheets + 1 end
            if pl then p.played_by_you = p.played_by_you + 1 end
            -- v101: every match of the player (club_matches only), for loan_stats
            if r_list then
                p.ml = p.ml or {}
                p.ml[#p.ml + 1] = { date = date, started = started, mins = mins, goals = s:byte(e + 9), assists = s:byte(e + 10),
                                    yellow = floor(a / 524288) % 2 == 1, r = r, pl = pl }
            end
            if r >= 30 and r <= 100 then
                p.rated, p.rsum, p.real = p.rated + 1, p.rsum + r, p.real + X.real_rating(r / 10, pl)
                p.rsim = p.rsim + (pl and X.sim_equiv10(r) or r)
                if r_list then
                    local l = r_list[pid]
                    if not l then l = {} r_list[pid] = l end
                    l[#l + 1] = { dn, r, pl, date, mins }
                end
            end
        end
    end
end

function X.played(s, q) return u32s(s, q + 52) < 0xFFFF end

-- a record's score: goals after extra time (header +44/+47 in 90 minutes, +45/+48 in extra time),
-- shoot-out +46/+49 (nil without one); all nil if not played yet
function X.score(s, q)
    if not X.played(s, q) then return {} end
    local hp, ap = s:byte(q + 47), s:byte(q + 50)
    local pens = hp + ap > 0
    return { hs = s:byte(q + 45) + s:byte(q + 46), as = s:byte(q + 48) + s:byte(q + 49),
             hp = pens and hp or nil, ap = pens and ap or nil }
end

-- player totals of the day over the blocks chosen by want(run), cached under key: t[pid];
-- games = most matches played by one club in them
function X.set_stats(cx, key, want)
    local day = X.api_day(cx)
    local m = X.blocks(cx)
    if not m then return nil end
    local c = X.lgs_cache[key]
    if c and c.day == day then return c end
    local t, n, found = {}, {}, false
    local ok = X.each_record(cx, m, want, function(s, q)
        found = true
        if X.played(s, q) then
            X.add_side(s, q, 0, t) X.add_side(s, q, 1, t)
            for side = 0, 1 do
                local ident = u32s(s, q + 36 + side * 4)
                n[ident] = (n[ident] or 0) + 1
            end
        end
    end)
    if not (ok and found) then return nil end
    local games = 0
    for _, k in pairs(n) do if k > games then games = k end end
    c = { day = day, t = t, games = games }
    X.lgs_cache[key] = c
    return c
end

-- league totals: the league's own block, or its phases (a league played in phases has none)
function X.league_stats(cx, lid)
    local m = X.blocks(cx)
    if not m then return nil end
    local cl = X.classify(cx, m)
    return X.set_stats(cx, "L" .. lid, function(run) return run.comp == lid or cl.parent[run] == lid end)
end

-- one club's matches of the day in every competition: totals t[pid], match ratings rl[pid],
-- fixtures (played or not, by date)
function X.club_matches(cx, ident)
    local day = X.api_day(cx)
    local m = X.blocks(cx)
    if not m then return nil end
    local c = X.club_cache[ident]
    if c and c.day == day then return c end
    local t, rl, fx = {}, {}, {}
    local ok = X.each_record(cx, m, function(run) return run.clubs[ident] end, function(s, q, run)
        local home, away = u32s(s, q + 36), u32s(s, q + 40)
        if home == ident or away == ident then
            local y, mo, d = u16s(s, q + 24), s:byte(q + 27), s:byte(q + 28)
            local dn = day_number(y, mo, d)
            local p = X.played(s, q)
            local sc = X.score(s, q)
            fx[#fx + 1] = { dn = dn, date = string.format("%04d-%02d-%02d", y, mo, d), comp = run.comp, home = home, away = away,
                            hg = sc.hs, ag = sc.as, hp = sc.hp, ap = sc.ap, run = run, k = run.from + q / X.REC_SIZE,
                            code = s:byte(q + 23), scorers = p and X.scorers(s, q) or nil }
            if p then X.add_side(s, q, home == ident and 0 or 1, t, rl, dn) end
        end
    end)
    if not ok then return nil end
    table.sort(fx, function(a, b) return a.dn < b.dn end)
    local ml = {}
    for pid, p in pairs(t) do ml[pid] = p.ml end
    c = { day = day, t = t, rl = rl, fx = fx, ml = ml }
    X.club_cache[ident] = c
    return c
end

function X.avg10(sum, n) return n > 0 and floor(sum / n + 0.5) / 10 or nil end
-- v100: the last five rated matches, newest first: { date, rating, real_rating, played_by_you, minutes }
function X.last5_list(l)
    if not l then return nil end
    table.sort(l, function(a, b) return a[1] > b[1] end)
    local out = {}
    for j = 1, math.min(5, #l) do
        local e = l[j]
        out[j] = { date = e[4], rating = e[2] / 10, real_rating = X.real_rating(e[2] / 10, e[3]), played_by_you = e[3] and true or false,
                   minutes = e[5] }
    end
    return out
end
-- v100: per-player match facts from the records (all competitions of the club this season)
function X.match_facts(t)
    if not t then return nil end
    return { apps = t.apps, starts = t.starts, minutes = t.minutes, sub_on = t.sub_on, sub_off = t.sub_off, goals = t.goals,
             assists = t.assists, yellow_cards = t.yellow, clean_sheets = t.clean_sheets, played_by_you = t.played_by_you,
             avg_rating = X.avg10(t.rsum, t.rated), real_rating = X.avg_real(t) }
end
function X.avg_real(t) return (t and t.rated > 0) and floor(t.real / t.rated * 100 + 0.5) / 100 or nil end

function X.last5(l)
    if not l then return nil end
    table.sort(l, function(a, b) return a[1] > b[1] end)
    local sum, k = 0, math.min(5, #l)
    for j = 1, k do sum = sum + l[j][2] end
    return X.avg10(sum, k)
end

function X.api.leagues()
    local cx, human = X.api_ready()
    if not cx then return nil end
    local w = X.world(cx)
    local mine = w.lid_of[human % 16384]
    local out = {}
    for lid, l in pairs(w.leagues) do
        -- a league has 6 clubs or more; fewer = a cup or play-off left in the clubs' league field
        if #l.slots < 6 and lid ~= mine then goto next end
        local best, n = nil, 0
        for c, k in pairs(l.countries) do if k > n then best, n = c, k end end
        out[#out + 1] = { league_id = lid, name = X.comp_name(cx, lid) or ("League " .. lid), country = best and w.nation[best] or "",
                          country_id = best, clubs = #l.slots, is_user = lid == mine }
        ::next::
    end
    table.sort(out, function(a, b)
        if a.is_user ~= b.is_user then return a.is_user end
        if a.country ~= b.country then return a.country < b.country end
        return a.league_id < b.league_id
    end)
    return out
end

function X.api.league_table(league_id)
    local cx, human = X.api_ready()
    if not cx then return nil end
    local w = X.world(cx)
    local lid = tonumber(league_id) or w.lid_of[human % 16384]
    local l = lid and w.leagues[lid]
    if not l then return nil end
    X.lt_cache = X.lt_cache or {}
    local c = X.lt_cache[lid]
    if c and c.cx == cx and c.day == w.day then return c.rows end
    -- a league played in phases keeps no standings in its team records: the current phase's table
    local ph = X.phase_table(cx, lid, human)
    if ph then
        X.lt_cache[lid] = { cx = cx, day = w.day, rows = ph }
        return ph
    end
    local rows = {}
    for _, i in ipairs(l.slots) do
        local a = cx + OFF_TEAMS + i * TEAM_STRIDE
        local ident, s = u32(a), rd(a + 0x2EC, 16)
        if ident and s then
            rows[#rows + 1] = { team_id = floor(ident / 16384), name = X.team_name(cx, ident),
                points = s:byte(3), played = s:byte(4), won = s:byte(5), drawn = s:byte(6), lost = s:byte(7),
                goals_for = u16s(s, 8), goals_against = u16s(s, 12), is_user = ident == human }
        end
    end
    X.sort_table(rows)
    X.lt_cache[lid] = { cx = cx, day = w.day, rows = rows }
    return rows
end

-- id: a league id (no id = yours) or a competition id from competitions()
function X.api.leaders(n, min_starts, league_id)
    local cx, human = X.api_ready()
    if not cx then return nil end
    local w = X.world(cx)
    local lid = tonumber(league_id) or w.lid_of[human % 16384]
    local c
    if lid and w.leagues[lid] then
        c = X.league_stats(cx, lid)
    elseif lid then
        local m = X.blocks(cx)
        local g = m and X.classify(cx, m).by_id[lid]
        if g then
            local set = {}
            for _, run in ipairs(g.runs) do set[run] = true end
            c = X.set_stats(cx, "C" .. lid, function(run) return set[run] end)
        end
    end
    if not c then return nil end
    n = tonumber(n) or 10
    min_starts = tonumber(min_starts) or math.max(1, floor(c.games / 3))
    local function top(value_of)
        local list = {}
        for pid, t in pairs(c.t) do
            local v = value_of(t)
            if v then list[#list + 1] = { pid = pid, t = t, v = v } end
        end
        table.sort(list, function(a, b)
            if a.v ~= b.v then return a.v > b.v end
            if a.t.apps ~= b.t.apps then return a.t.apps < b.t.apps end
            return a.pid < b.pid
        end)
        local out = {}
        for k = 1, math.min(n, #list) do
            local e = list[k]
            local sl = X.slot_of(cx, e.t.slot, e.pid)
            local r = sl and rd(cx + sl * PLAYER_STRIDE + 0x38, 46)
            out[k] = { player_id = e.pid, name = r and r:match("^[^%z]*") or "", team_name = X.team_name(cx, e.t.team), value = e.v }
        end
        return out
    end
    return {
        league_id = lid,
        goals = top(function(t) return t.goals > 0 and t.goals or nil end),
        assists = top(function(t) return t.assists > 0 and t.assists or nil end),
        rating = top(function(t) return (t.starts >= min_starts and t.rated > 0) and X.avg10(t.rsum, t.rated) or nil end),
        min_starts = min_starts,
    }
end

-- a club's squad from its team record (+0x14C), each player with his record's details;
-- st[pid] = the season-table row of your club (others: nil)
function X.squad_rows(cx, ident, st)
    local np = u32(cx + OFF_PLAYER_COUNT) or 0
    local list = rd(cx + OFF_TEAMS + (ident % 16384) * TEAM_STRIDE + 0x14C, 64 * 8)
    local out = {}
    for k = 0, list and 63 or -1 do
        local key, pid = u32s(list, k * 8), u32s(list, k * 8 + 4)
        if pid == 0 then break end
        local slot = X.list_slot(cx, key, pid, np)
        local r = slot and rd(cx + slot * PLAYER_STRIDE, PLAYER_STRIDE)
        if r and u32s(r, 0x30) == pid then
        local pi = bits(r, 0x07, 4, 4) + 1
        local ab = X.read_abilities(r)
        local cy = u16s(r, 0x138)
        out[#out + 1] = { pid = pid, name = r:sub(0x39, 0x39 + 45):match("^[^%z]*"), pos = POS[pi],
            age = bits(r, 0x1C, 0, 6), ovr = (ab and POS[pi]) and overall(ab, pi, bits(r, 0x22, 4, 2) + 1) or nil,
            contract_end = (cy >= 2000 and cy <= 2100) and string.format("%04d-%02d-%02d", cy, r:byte(0x13B), r:byte(0x13C)) or nil,
            -- weekly, rounded down to 100 as the game shows it
            salary = floor(u32s(r, 0x15C) * 100 / 52 / 100) * 100,
            fitness = r:byte(0x146 + 1) % 128, form = r:byte(0x147 + 1) % 8,
            nat_id = u16s(r, 0x144), nat = X.NATIONS and X.NATIONS[u16s(r, 0x144)] }
        end
    end
    return out
end

-- your club's season table: st[pid] = the row (string)
function X.season_table(cx)
    local st = {}
    if not X.layout.cstats then return st end
    local np = u32(cx + OFF_PLAYER_COUNT) or 0
    for k = 0, 79 do
        local s = rd(cx + X.layout.cstats + k * 0x2C, 0x2C)
        if not s then break end
        local key, pid = u32s(s, 0), u32s(s, 4)
        if pid == 0 then break end
        -- v110: the first word is the player key (record +0x2C), not always the slot
        if X.list_slot(cx, key, pid, np) then st[pid] = s end
    end
    return st
end

-- squad rows for Technical Area. Totals: your club from the game's season table (as on the
-- Overall Records screen), other clubs from the match records. League and last5 from the records
-- (nil until the competition map is ready).
function X.squad_out(cx, ident, human)
    local lid = X.world(cx).lid_of[ident % 16384]
    local lg = lid and X.league_stats(cx, lid)
    local cm = X.club_matches(cx, ident)
    local st = ident == human and X.season_table(cx) or nil
    local out = {}
    for _, p in ipairs(X.squad_rows(cx, ident)) do
        local cu = X.callups(cx)[p.pid]
        local row = { player_id = p.pid, name = p.name, position = p.pos, age = p.age, overall = p.ovr,
                      contract_end = p.contract_end, salary = p.salary, called_up = cu ~= nil,
                      fitness = p.fitness, form = p.form, nationality_id = p.nat_id, nationality = p.nat,
                      national_team_id = cu and cu.team_id or nil, national_team = cu and cu.name or nil }
        if ident == human then
            local sg = X.load_signings(floor(human / 16384)).rows[p.pid]
            if sg then row.signing = { date = sg.date, fee = sg.fee, contract_years = sg.contract_years, contract_end = sg.contract_end, kind = sg.kind } end
            row.home_trained = X.home_trained(cx, human, p.pid)
        end
        if st then
            local s = st[p.pid]
            row.total = { apps = s and u16s(s, 34) or 0, goals = s and u16s(s, 36) or 0, assists = s and u16s(s, 38) or 0,
                          avg_rating = s and X.avg10(u16s(s, 42), u16s(s, 40)) or nil }
        elseif cm then
            local t = cm.t[p.pid]
            row.total = t and { apps = t.apps, goals = t.goals, assists = t.assists, avg_rating = X.avg10(t.rsum, t.rated), real_rating = X.avg_real(t) }
                or { apps = 0, goals = 0, assists = 0 }
        end
        if lg then
            local t = lg.t[p.pid]
            row.league = t and { apps = t.apps, starts = t.starts, goals = t.goals, assists = t.assists, avg_rating = X.avg10(t.rsum, t.rated), real_rating = X.avg_real(t) }
                or { apps = 0, starts = 0, goals = 0, assists = 0 }
        end
        if cm then
            row.last5 = X.last5(cm.rl[p.pid])
            row.last5_matches = X.last5_list(cm.rl[p.pid])
            row.matches = X.match_facts(cm.t[p.pid])
            -- v99: your club's total comes from its own table (no per-match data): the real average from the match records
            if st and row.total then row.total.real_rating = X.avg_real(cm.t[p.pid]) end
        end
        out[#out + 1] = row
    end
    return out
end

function X.api.squad()
    local cx, human = X.api_ready()
    if not cx then return nil end
    return X.squad_out(cx, human, human)
end

-- best GK + 10 best outfield players by overall, average age, league position
function X.summary_of(cx, ident, human, rows)
    if #rows == 0 then return nil end
    local gk, outf, ages = {}, {}, 0
    for _, p in ipairs(rows) do
        ages = ages + p.age
        if p.overall then
            if p.position == "GK" then gk[#gk + 1] = p.overall else outf[#outf + 1] = p.overall end
        end
    end
    table.sort(gk, function(a, b) return a > b end)
    table.sort(outf, function(a, b) return a > b end)
    local sum, n = 0, 0
    if gk[1] then sum, n = gk[1], 1 end
    for k = 1, math.min(10, #outf) do sum, n = sum + outf[k], n + 1 end
    local lid = X.world(cx).lid_of[ident % 16384]
    local pos
    for _, r in ipairs(lid and X.api.league_table(lid) or {}) do if r.team_id == floor(ident / 16384) then pos = r.position end end
    return { name = X.team_name(cx, ident), league_id = lid, league_position = pos,
             average_overall_best11 = n > 0 and floor(sum / n * 10 + 0.5) / 10 or nil,
             average_age = floor(ages / #rows * 10 + 0.5) / 10 }
end

function X.api.club_summary()
    local cx, human = X.api_ready()
    if not cx then return nil end
    local s = X.summary_of(cx, human, human, X.squad_out(cx, human, human))
    if s then s.league_id = nil end
    return s
end

function X.api.club(team_id)
    local cx, human = X.api_ready()
    if not cx then return nil end
    local ident = X.world(cx).ident_of[tonumber(team_id) or -1]
    if not ident then return nil end
    local rows = X.squad_out(cx, ident, human)
    local s = X.summary_of(cx, ident, human, rows) or { name = X.team_name(cx, ident) }
    s.squad = rows
    s.league_id = s.league_id or X.world(cx).lid_of[ident % 16384]
    for k, v in pairs(X.club_detail(cx, ident, human)) do s[k] = v end
    return s
end

-- results(league_id, n): the league's last n played matches, oldest first;
-- fixtures(league_id, n): its next n matches (two arguments; fixtures(n) stays your club's list).
-- Rows: date, home_id, away_id, home, away, home_goals, away_goals (played only), stage,
-- scorers = { player_id, name, side "home"/"away", goals, minute } (minute is nil: the match records
-- keep goals per player, not when they were scored). League = its own block and its phases.
function X.league_matches(cx, lid)
    local day = X.api_day(cx)
    X.lm_cache = X.lm_cache or {}
    local c = X.lm_cache[lid]
    if c and c.day == day and c.cx == cx then return c end
    local m = X.blocks(cx)
    if not m then return nil end
    local cl = X.classify(cx, m)
    local played, nxt = {}, {}
    local ok = X.each_record(cx, m, function(run) return run.comp == lid or cl.parent[run] == lid end, function(s, q, run)
        local home, away = u32s(s, q + 36), u32s(s, q + 40)
        if home == NO_CLUB or away == NO_CLUB then return end
        local y, mo, d = u16s(s, q + 24), s:byte(q + 27), s:byte(q + 28)
        local row = { dn = day_number(y, mo, d), date = string.format("%04d-%02d-%02d", y, mo, d), home_id = floor(home / 16384),
                      away_id = floor(away / 16384), home = X.team_name(cx, home), away = X.team_name(cx, away),
                      stage = (run.comp ~= lid and ((X.comp_name(cx, run.comp) or "") .. ", ") or "") .. "Matchday " .. (s:byte(q + 23) + 1) }
        if X.played(s, q) then
            local sc = X.score(s, q)
            row.home_goals, row.away_goals = sc.hs, sc.as
            row.scorers = {}
            for _, g in ipairs(X.scorers(s, q)) do
                local sl = X.slot_of(cx, g.slot, g.pid)
                local r = sl and rd(cx + sl * PLAYER_STRIDE, 0x70)
                row.scorers[#row.scorers + 1] = { player_id = g.pid, side = g.side, goals = g.goals,
                    name = (r and u32s(r, 0x30) == g.pid) and r:sub(0x39, 0x39 + 45):match("^[^%z]*") or nil }
            end
            played[#played + 1] = row
        else
            nxt[#nxt + 1] = row
        end
    end)
    if not ok then return nil end
    local by = function(a, b) if a.dn ~= b.dn then return a.dn < b.dn end return a.home_id < b.home_id end
    table.sort(played, by)
    table.sort(nxt, by)
    c = { day = day, cx = cx, played = played, nxt = nxt }
    X.lm_cache[lid] = c
    return c
end

function X.api.results(league_id, n)
    local cx = X.api_ready()
    if not cx then return nil end
    local c = X.league_matches(cx, tonumber(league_id))
    if not c then return nil end
    n = tonumber(n) or 10
    local out = {}
    for k = math.max(1, #c.played - n + 1), #c.played do out[#out + 1] = c.played[k] end
    return out
end

function X.league_fixtures(league_id, n)
    local cx = X.api_ready()
    if not cx then return nil end
    local c = X.league_matches(cx, tonumber(league_id))
    if not c then return nil end
    n = tonumber(n) or 10
    local out = {}
    for k = 1, math.min(n, #c.nxt) do out[k] = c.nxt[k] end
    return out
end

-- refresh_fixtures() (v124): drops the per-game-day fixture caches (club matches, league and
-- competition details), so the next fixtures()/club call re-reads the match records. For a fixture
-- another module rewrites mid-day (the friendlies module's all-star swap). The competition map stays.
function X.api.refresh_fixtures()
    X.club_cache, X.lgs_cache, X.cd_cache = {}, {}, {}
    return true
end

function X.api.fixtures(n, league_n)
    if league_n ~= nil then return X.league_fixtures(n, league_n) end
    local cx, human = X.api_ready()
    if not cx then return nil end
    local c = X.club_matches(cx, human)
    if not c then return nil end
    n = tonumber(n) or 5
    local m = X.blocks(cx)
    local cl = m and X.classify(cx, m)
    local w = X.world(cx)
    local last, nxt = {}, {}
    for _, f in ipairs(c.fx) do
        -- the competition: a league (own block or one of its phases) or a cup / European competition
        local g = cl and cl.group_of[f.run]
        local stage, kind, cname, cid
        if g then
            local d = X.comp_detail(cx, g, human)
            stage, kind, cname, cid = d and d.stage_of[f.k], d and d.kind, g.name, g.id
        else
            local lid = (cl and cl.parent[f.run]) or f.comp
            kind, cname, cid = "league", X.comp_name(cx, lid) or ("Competition " .. lid), lid
            stage = (lid ~= f.comp and ((X.comp_name(cx, f.comp) or "") .. ", ") or "") .. "Matchday " .. (f.code + 1)
        end
        local row = { date = f.date, competition = cname, competition_id = cid, competition_kind = kind, stage = stage,
                      home = X.team_name(cx, f.home), away = X.team_name(cx, f.away),
                      home_id = floor(f.home / 16384), away_id = floor(f.away / 16384), is_home = f.home == human,
                      score = f.hg and (f.hg .. "-" .. f.ag) or nil, home_goals = f.hg, away_goals = f.ag,
                      pens = f.hp and (f.hp .. "-" .. f.ap) or nil }
        if f.scorers then
            row.scorers = {}
            for _, g in ipairs(f.scorers) do
                local sl = X.slot_of(cx, g.slot, g.pid)
                local r = sl and rd(cx + sl * PLAYER_STRIDE, 0x70)
                row.scorers[#row.scorers + 1] = { player_id = g.pid, side = g.side, goals = g.goals,
                    name = (r and u32s(r, 0x30) == g.pid) and r:sub(0x39, 0x39 + 45):match("^[^%z]*") or nil }
            end
        end
        if f.hg then last[#last + 1] = row else nxt[#nxt + 1] = row end
    end
    local l = {}
    for k = math.max(1, #last - n + 1), #last do l[#l + 1] = last[k] end
    local x = {}
    for k = 1, math.min(n, #nxt) do x[k] = nxt[k] end
    return { last = l, next = x }
end

-- ---------------------------------------------------------------------------------------------
-- Cups and European competitions (v67). Every block that is not a league's own block is either a
-- phase of a league (a round robin whose clubs all belong to one league, e.g. Scotland's First
-- Phase, Liga MX Apertura) or part of a competition. Parts with the same name in the competition
-- table form one competition, e.g. "UEFA Champions League": qualifying ties (one id per tie, two
-- legs), the league phase (1027), the knockout block (4). A competition's id is its lowest part id.
-- Knockout round codes (header +22): 53 final, 52 semi-finals, 51 quarter-finals, 54 third place;
-- lower codes are earlier rounds. Undrawn ties have both clubs 0xFFFFFFFF.
function X.classify(cx, m)
    if m.cl then return m.cl end
    local w = X.world(cx)
    local cl = { parent = {}, by_name = {}, order = {}, by_id = {}, group_of = {} }
    for _, run in ipairs(m.runs) do
        local own = w.leagues[run.comp]
        if not (own and #own.slots >= 6) then
            local lid, same, n = false, true, 0
            for ident in pairs(run.clubs) do
                n = n + 1
                local l = w.lid_of[ident % 16384] or -1
                if lid == false then lid = l elseif l ~= lid then same = false end
            end
            local pl = lid and w.leagues[lid]
            if run.rr and same and n >= 6 and pl and #pl.slots >= 6 then
                cl.parent[run] = lid
            else
                local nm = X.comp_name(cx, run.comp) or ("Competition " .. run.comp)
                local g = cl.by_name[nm]
                if not g then g = { name = nm, id = run.comp, runs = {} } cl.by_name[nm] = g cl.order[#cl.order + 1] = g end
                g.runs[#g.runs + 1] = run
                if run.comp < g.id then g.id = run.comp end
                cl.group_of[run] = g
            end
        end
    end
    for _, g in ipairs(cl.order) do cl.by_id[g.id] = g end
    m.cl = cl
    return cl
end

-- the matches of one block (cached per day): { k, code, dn, date, home, away, hs, as, hp, ap }
function X.run_matches(cx, m, run)
    local day = X.api_day(cx)
    local key = "R" .. run.from
    local c = X.cd_cache[key]
    if c and c.day == day then return c.list end
    local list = {}
    local ok = X.each_record(cx, m, function(r) return r == run end, function(s, q)
        local y, mo, d = u16s(s, q + 24), s:byte(q + 27), s:byte(q + 28)
        local e = X.score(s, q)
        e.k, e.code, e.dn = run.from + q / X.REC_SIZE, s:byte(q + 23), day_number(y, mo, d)
        e.date = string.format("%04d-%02d-%02d", y, mo, d)
        e.home, e.away = u32s(s, q + 36), u32s(s, q + 40)
        list[#list + 1] = e
    end)
    if not ok then return nil end
    X.cd_cache[key] = { day = day, list = list }
    return list
end

-- a table from round-robin matches, in league_table()'s row shape
function X.table_rows(cx, matches, human)
    local by = {}
    local function row(ident)
        local r = by[ident]
        if not r then
            r = { team_id = floor(ident / 16384), name = X.team_name(cx, ident), points = 0, played = 0, won = 0,
                  drawn = 0, lost = 0, goals_for = 0, goals_against = 0, is_user = ident == human }
            by[ident] = r
        end
        return r
    end
    for _, e in ipairs(matches) do
        if e.home ~= 0xFFFFFFFF and e.away ~= 0xFFFFFFFF then
            local h, a = row(e.home), row(e.away)
            if e.hs then
                h.played, a.played = h.played + 1, a.played + 1
                h.goals_for, h.goals_against = h.goals_for + e.hs, h.goals_against + e.as
                a.goals_for, a.goals_against = a.goals_for + e.as, a.goals_against + e.hs
                if e.hs > e.as then h.won, a.lost, h.points = h.won + 1, a.lost + 1, h.points + 3
                elseif e.hs < e.as then a.won, h.lost, a.points = a.won + 1, h.lost + 1, a.points + 3
                else h.drawn, a.drawn, h.points, a.points = h.drawn + 1, a.drawn + 1, h.points + 1, a.points + 1 end
            end
        end
    end
    local rows = {}
    for _, r in pairs(by) do rows[#rows + 1] = r end
    X.sort_table(rows)
    return rows
end

function X.sort_table(rows)
    table.sort(rows, function(a, b)
        if a.points ~= b.points then return a.points > b.points end
        local ga, gb = a.goals_for - a.goals_against, b.goals_for - b.goals_against
        if ga ~= gb then return ga > gb end
        if a.goals_for ~= b.goals_for then return a.goals_for > b.goals_for end
        return a.name < b.name
    end)
    for k, r in ipairs(rows) do r.position = k end
end

-- one knockout tie from its legs (1 or 2 matches, the first leg's home club is the tie's home)
function X.make_tie(cx, legs)
    local l1, l2 = legs[1], legs[2]
    local drawn = l1.home ~= 0xFFFFFFFF
    local t = { date = l1.date, legs = {} }
    if drawn then
        t.home_id, t.away_id = floor(l1.home / 16384), floor(l1.away / 16384)
        t.home, t.away = X.team_name(cx, l1.home), X.team_name(cx, l1.away)
    end
    for _, e in ipairs(legs) do
        t.legs[#t.legs + 1] = { date = e.date, home_id = drawn and floor(e.home / 16384) or nil,
            away_id = drawn and floor(e.away / 16384) or nil, score = e.hs and (e.hs .. "-" .. e.as) or nil,
            pens = e.hp and (e.hp .. "-" .. e.ap) or nil }
    end
    local last = l2 or l1
    if drawn and l1.hs then
        local a, b = l1.hs, l1.as
        if l2 and l2.hs then a, b = a + l2.as, b + l2.hs end
        if l2 then t.aggregate = a .. "-" .. b end
        if not l2 or l2.hs then
            if a ~= b then t.winner_id = a > b and t.home_id or t.away_id
            elseif last.hp then
                -- the shoot-out of the last leg, whose home club is the tie's away club in a second leg
                local home_won = last.hp > last.ap
                if l2 then home_won = not home_won end
                t.winner_id = home_won and t.home_id or t.away_id
            end
        end
    end
    return t
end

-- the rounds of a set of knockout matches: { name, two_legged, ties, first, matches }
function X.round_of(cx, matches, code)
    local dates, order = {}, {}
    for _, e in ipairs(matches) do if not dates[e.dn] then dates[e.dn] = true order[#order + 1] = e.dn end end
    local two = #order == 2 and #matches % 2 == 0
    if two then for i = 1, #matches - 1, 2 do if matches[i].dn == matches[i + 1].dn then two = false end end end
    local r = { two_legged = two, ties = {}, first = matches[1].dn, code = code, matches = matches }
    local step = two and 2 or 1
    for i = 1, #matches, step do r.ties[#r.ties + 1] = X.make_tie(cx, two and { matches[i], matches[i + 1] } or { matches[i] }) end
    return r
end

function X.round_name(r, nxt)
    local n = #r.ties
    if r.code == 54 then return "Third place" end
    if nxt and #nxt.ties == n then return "Knockout play-off" end
    if n == 1 then return "Final" elseif n == 2 then return "Semi-finals" elseif n == 4 then return "Quarter-finals" end
    if n == 8 or n == 16 or n == 32 or n == 64 then return "Round of " .. (2 * n) end
    return nil
end

-- a competition's stages of the day, the current stage, and the stage name of each record
function X.comp_detail(cx, g, human)
    local day = X.api_day(cx)
    local m = X.blocks(cx)
    if not m then return nil end
    local key = "G" .. g.id
    local c = X.cd_cache[key]
    if c and c.day == day then return c.d end
    local rr_big, rr_small, ko_rounds, ties_by_day = {}, {}, {}, {}
    for _, run in ipairs(g.runs) do
        local list = X.run_matches(cx, m, run)
        if not list then return nil end
        local n = 0
        for _ in pairs(run.clubs) do n = n + 1 end
        if run.rr then
            if n >= 6 then rr_big[#rr_big + 1] = { run = run, list = list } else rr_small[#rr_small + 1] = { run = run, list = list } end
        elseif #list <= 2 then
            -- one tie per id (qualifiers, Conference League play-offs): gather ties of the same first day
            local t = ties_by_day[run.first]
            if not t then t = {} ties_by_day[run.first] = t end
            for _, e in ipairs(list) do t[#t + 1] = e end
        else
            local by_code, codes = {}, {}
            for _, e in ipairs(list) do
                if not by_code[e.code] then by_code[e.code] = {} codes[#codes + 1] = e.code end
                table.insert(by_code[e.code], e)
            end
            for _, cd in ipairs(codes) do ko_rounds[#ko_rounds + 1] = X.round_of(cx, by_code[cd], cd) end
        end
    end
    for _, t in pairs(ties_by_day) do ko_rounds[#ko_rounds + 1] = X.round_of(cx, t, 0) end
    table.sort(ko_rounds, function(a, b) return a.first < b.first end)
    local rr_first
    for _, x in ipairs(rr_big) do rr_first = math.min(rr_first or x.run.first, x.run.first) end
    for _, x in ipairs(rr_small) do rr_first = math.min(rr_first or x.run.first, x.run.first) end
    local stage_of, stages = {}, {}
    local function mark(list, nm) for _, e in ipairs(list) do stage_of[e.k] = nm end end
    -- qualifying rounds (before the league phase or groups), then the main stages by date
    local q, ko = {}, {}
    for _, r in ipairs(ko_rounds) do if rr_first and r.first < rr_first then q[#q + 1] = r else ko[#ko + 1] = r end end
    for i, r in ipairs(q) do r.name = "Qualifying round " .. i mark(r.matches, r.name) end
    for i, r in ipairs(ko) do r.name = X.round_name(r, ko[i + 1]) or ("Round " .. i) mark(r.matches, r.name) end
    local function rounds_out(list)
        local out = {}
        for _, r in ipairs(list) do out[#out + 1] = { name = r.name, two_legged = r.two_legged, ties = r.ties } end
        return out
    end
    if #q > 0 then stages[#stages + 1] = { name = "Qualifying", kind = "knockout", rounds = rounds_out(q), first = q[1].first } end
    for _, x in ipairs(rr_big) do
        stages[#stages + 1] = { name = "League phase", kind = "league phase", table = X.table_rows(cx, x.list, human), first = x.run.first }
        for _, e in ipairs(x.list) do stage_of[e.k] = "League phase, matchday " .. (floor(e.code / 2) + 1) end
    end
    if #rr_small > 0 then
        local groups = {}
        for i, x in ipairs(rr_small) do
            local nm = "Group " .. string.char(64 + math.min(i, 26))
            groups[#groups + 1] = { name = nm, table = X.table_rows(cx, x.list, human) }
            mark(x.list, nm)
        end
        stages[#stages + 1] = { name = "Group stage", kind = "groups", groups = groups, first = rr_first }
    end
    if #ko > 0 then stages[#stages + 1] = { name = "Knockout stage", kind = "knockout", rounds = rounds_out(ko), first = ko[1].first } end
    table.sort(stages, function(a, b) return a.first < b.first end)
    -- the current stage: where the next match to play is (today or later: a few league-phase
    -- slots stay unplayed with past dates)
    local nxt
    for _, run in ipairs(g.runs) do
        for _, e in ipairs(X.run_matches(cx, m, run) or {}) do
            if not e.hs and e.dn >= day and (not nxt or e.dn < nxt.dn) then nxt = e end
        end
    end
    -- v78: your club's next match in this competition (nil if none is drawn or left)
    local un
    for _, run in ipairs(g.runs) do
        for _, e in ipairs(X.run_matches(cx, m, run) or {}) do
            if not e.hs and e.dn >= day and (e.home == human or e.away == human) and (not un or e.dn < un.dn) then un = e end
        end
    end
    local user_next
    if un then
        local opp = un.home == human and un.away or un.home
        user_next = { stage = stage_of[un.k], date = un.date, is_home = un.home == human,
            opponent_id = floor(opp / 16384), opponent = X.team_name(cx, opp) }
    end
    local kind = (#rr_big > 0 and "league phase") or (#rr_small > 0 and "groups") or "knockout"
    local d = { id = g.id, name = g.name, kind = kind, stage = nxt and stage_of[nxt.k] or "Finished", stages = stages,
                stage_of = stage_of, user_next = user_next }
    for _, s in ipairs(stages) do s.first = nil end
    X.cd_cache[key] = { day = day, d = d }
    return d
end

function X.api.competitions()
    local cx, human = X.api_ready()
    if not cx then return nil end
    local m = X.blocks(cx)
    if not m then return nil end
    local cl = X.classify(cx, m)
    local out = {}
    for _, g in ipairs(cl.order) do
        local d = X.comp_detail(cx, g, human)
        if d then
            local ids, mine = {}, false
            for _, run in ipairs(g.runs) do ids[#ids + 1] = run.comp if run.clubs[human] then mine = true end end
            out[#out + 1] = { id = g.id, name = g.name, kind = d.kind, stage = d.stage, part_ids = ids, is_user = mine,
                user_next = d.user_next }
        end
    end
    table.sort(out, function(a, b)
        if a.is_user ~= b.is_user then return a.is_user end
        return a.id < b.id
    end)
    return out
end

function X.api.competition(id)
    local cx, human = X.api_ready()
    if not cx then return nil end
    local m = X.blocks(cx)
    if not m then return nil end
    local g = X.classify(cx, m).by_id[tonumber(id) or -1]
    if not g then return nil end
    local d = X.comp_detail(cx, g, human)
    if not d then return nil end
    return { id = d.id, name = d.name, kind = d.kind, stage = d.stage, stages = d.stages, user_next = d.user_next }
end

-- a league played in phases: the phase being played (the last one that has started), as a table
function X.phase_table(cx, lid, human)
    local m = X.blocks(cx)
    if not m then return nil end
    local cl = X.classify(cx, m)
    local day = X.api_day(cx)
    local cur
    for _, run in ipairs(m.runs) do
        if cl.parent[run] == lid then
            if not cur or (run.first <= day and run.first > cur.first) or (cur.first > day and run.first < cur.first) then cur = run end
        end
    end
    if not cur then return nil end
    local list = X.run_matches(cx, m, cur)
    if not list then return nil end
    local rows = X.table_rows(cx, list, human)
    rows.phase, rows.phase_id = X.comp_name(cx, cur.comp) or ("Phase " .. cur.comp), cur.comp
    return rows
end

-- ---------------------------------------------------------------------------------------------
-- v101 (Technical Area asks, 2 Dec): loan_stats, league_players, nationality, youth club
-- tracking (home_trained), rating_outlook, signing fee and contract length on squad rows.

-- nationality (+0x144 u16), names from the FL25/FL26 Cheat Engine tables
X.NATIONS = {
    [0] = "None", [1] = "Afghanistan", [2] = "Bahrain", [3] = "Bangladesh", [4] = "Bhutan", [5] = "Brunei",
    [6] = "Cambodia", [7] = "China", [8] = "Hong Kong", [9] = "India", [10] = "Indonesia", [11] = "Iran",
    [12] = "Iraq", [13] = "Japan", [14] = "Jordan", [15] = "North Korea", [16] = "South Korea",
    [17] = "Kuwait", [18] = "Laos", [19] = "Lebanon", [20] = "Macao", [21] = "Malaysia", [22] = "Maldives",
    [23] = "Mongolia", [24] = "Myanmar", [25] = "Nepal", [26] = "Oman", [27] = "Pakistan",
    [28] = "Palestine", [29] = "Philippines", [30] = "Qatar", [31] = "Saudi Arabia", [32] = "Singapore",
    [33] = "Sri Lanka", [34] = "Syria", [36] = "Thailand", [37] = "Uae", [38] = "Vietnam", [39] = "Yemen",
    [40] = "Kyrgyz Republic", [41] = "Tajikistan", [42] = "Turkmenistan", [43] = "East Timor",
    [44] = "Algeria", [45] = "Angola", [46] = "Benin", [47] = "Botswana", [48] = "Burkina Faso",
    [49] = "Burundi", [50] = "Cameroon", [51] = "Cape Verde", [52] = "Central African Rep.", [53] = "Chad",
    [54] = "The Comoros", [55] = "Congo Dr", [56] = "Côte d'Ivoire", [57] = "Djibouti", [58] = "Egypt",
    [59] = "Equatorial Guinea", [60] = "Eritrea", [61] = "Ethiopia", [62] = "Gabon",
    [63] = "Republic of the Gambia", [64] = "Ghana", [65] = "Guinea", [66] = "Guinea-Bissau", [67] = "Kenya",
    [68] = "Lesotho", [69] = "Liberia", [70] = "Libya", [71] = "Madagascar", [72] = "Malawi", [73] = "Mali",
    [74] = "Mauritania", [75] = "Mauritius", [76] = "Morocco", [77] = "Mozambique", [78] = "Namibia",
    [79] = "Niger", [80] = "Nigeria", [81] = "Rwanda", [82] = "Sao Tomé and Principe", [83] = "Senegal",
    [84] = "Seychelles", [85] = "Sierra Leone", [86] = "Somalia", [87] = "South Africa", [88] = "Sudan",
    [89] = "Swaziland", [90] = "Tanzania", [91] = "Togo", [92] = "Tunisia", [93] = "Uganda", [94] = "Zambia",
    [95] = "Zimbabwe", [98] = "Congo", [100] = "Réunion", [103] = "Anguilla", [104] = "Antiqua and Barbuda",
    [105] = "Aruba", [106] = "The Bahamas", [107] = "Barbados", [108] = "Belize", [109] = "Bermuda",
    [110] = "Canada", [111] = "Cayman Islands", [112] = "Costa Rica", [113] = "Cuba", [114] = "Dominica",
    [115] = "Dominican Republic", [116] = "El Salvador", [117] = "Grenada", [118] = "Guadeloupe",
    [119] = "Guatemala", [120] = "Haiti", [121] = "Honduras", [122] = "Jamaica", [123] = "Martinique",
    [124] = "Mexico", [125] = "Montserrat", [126] = "Netherlands Antilles", [127] = "Nicaragua",
    [128] = "Panama", [129] = "Puerto Rico", [130] = "Saint Kitts and Nevis", [131] = "Saint Lucia",
    [132] = "St Vincent and Grenadines", [133] = "Trinidad and Tobago", [134] = "Turks and Caicos Is.",
    [135] = "United States", [136] = "British Virgin Islands", [137] = "U.S. Virgin Islands",
    [138] = "French Guiana", [139] = "Suriname", [140] = "Curaçao", [144] = "Argentina", [145] = "Bolivia",
    [146] = "Brazil", [147] = "Chile", [148] = "Colombia", [149] = "Ecuador", [150] = "Paraguay",
    [151] = "Peru", [152] = "Uruguay", [153] = "Venezuela", [159] = "Gyuana", [161] = "American Samoa",
    [162] = "Australia", [163] = "Cook Islands", [164] = "Fiji", [165] = "New Caledonia",
    [166] = "New Zealand", [167] = "Papua New Guinea", [168] = "Samoa", [169] = "Solomon Islands",
    [170] = "Tahiti", [171] = "Tonga", [172] = "Vanuatu", [176] = "Guam", [184] = "Palau", [189] = "Israel",
    [190] = "Turkey", [191] = "Albania", [192] = "Andorra", [193] = "Armenia", [194] = "Austria",
    [195] = "Azerbaijan", [196] = "Belarus", [197] = "Belgium", [198] = "Bosnia and Herzegovina",
    [199] = "Bulgaria", [200] = "Croatia", [201] = "Cyprus", [202] = "Czech Republic", [203] = "Denmark",
    [204] = "England", [205] = "Estonia", [206] = "Faroe Islands", [207] = "Finland", [208] = "France",
    [209] = "Georgia", [210] = "Germany", [211] = "Greece", [212] = "Hungary", [213] = "Iceland",
    [214] = "Ireland", [215] = "Italy", [216] = "Kazakhstan", [217] = "Latvia", [218] = "Liechtenstein",
    [219] = "Lithuania", [220] = "Luxembourg", [221] = "Macedonia", [222] = "Malta", [223] = "Moldova",
    [224] = "Netherlands", [225] = "Northern Ireland", [226] = "Norway", [227] = "Poland",
    [228] = "Portugal", [229] = "Romania", [230] = "Russia", [231] = "San Marino", [232] = "Scotland",
    [234] = "Slovakia", [235] = "Slovenia", [236] = "Spain", [237] = "Sweden", [238] = "Switzerland",
    [239] = "Ukraine", [240] = "Uzbekistan", [241] = "Wales", [245] = "Gibraltar", [250] = "Monaco",
    [260] = "Others", [298] = "Taiwan", [303] = "Serbia", [304] = "Montenegro", [310] = "Sint Maarten",
    [311] = "Kosovo", [312] = "South Sudan"
}
function X.nationality(r)
    local id = u16s(r, 0x144)
    return id, X.NATIONS[id] or ("Nation " .. id)
end

-- one player's record (string) and position name, or nil
function X.prec(cx, pid)
    local slot = X.pid_slot(cx, pid)
    if not slot then return nil end
    local r = rd(cx + slot * PLAYER_STRIDE, PLAYER_STRIDE)
    if not r or u32s(r, 0x30) ~= pid then return nil end
    return r, POS[bits(r, 0x07, 4, 4) + 1], slot
end

-- 1. loan_stats(player_id): his current club's matches this season, by month (all competitions).
-- Loan matches are simulated: starts and minutes are flat there; apps, goals, assists, ratings real.
function X.api.loan_stats(player_id)
    local pid = tonumber(player_id)
    local cx, human = X.api_human()
    if not (pid and human) then return nil end
    local r = X.prec(cx, pid)
    if not r then return nil end
    local club = u32s(r, 0x12C)
    if club == NO_CLUB then return nil end
    local cm = X.club_matches(cx, club)
    if not cm then return nil end
    local months, order, total = {}, {}, { apps = 0, starts = 0, minutes = 0, goals = 0, assists = 0, yellow_cards = 0, rated = 0, rsum = 0, real = 0 }
    for _, m in ipairs((cm.ml or {})[pid] or {}) do
        local key = m.date:sub(1, 7)
        local t = months[key]
        if not t then
            t = { month = key, apps = 0, starts = 0, minutes = 0, goals = 0, assists = 0, yellow_cards = 0, rated = 0, rsum = 0, real = 0 }
            months[key] = t
            order[#order + 1] = key
        end
        for _, x in ipairs({ t, total }) do
            x.apps, x.minutes, x.goals, x.assists = x.apps + 1, x.minutes + m.mins, x.goals + m.goals, x.assists + m.assists
            if m.started then x.starts = x.starts + 1 end
            if m.yellow then x.yellow_cards = x.yellow_cards + 1 end
            if m.r >= 30 and m.r <= 100 then x.rated, x.rsum, x.real = x.rated + 1, x.rsum + m.r, x.real + X.real_rating(m.r / 10, m.pl) end
        end
    end
    table.sort(order)
    local function fin(x)
        x.avg_rating, x.real_rating = X.avg10(x.rsum, x.rated), X.avg_real(x)
        x.rsum, x.real = nil, nil
        return x
    end
    local out = { player_id = pid, club_id = floor(club / 16384), club = X.team_name(cx, club), months = {}, total = fin(total) }
    for k, key in ipairs(order) do out.months[k] = fin(months[key]) end
    return out
end

-- 2. league_players(league_id, min_apps): every player with a match in the league this season
function X.api.league_players(league_id, min_apps)
    local lid = tonumber(league_id)
    local cx, human = X.api_human()
    if not (lid and human) then return nil end
    local c = X.league_stats(cx, lid)
    if not c then return nil end
    min_apps = tonumber(min_apps) or 0
    local out = {}
    for pid, t in pairs(c.t) do
        if t.apps >= min_apps then
            local r, pos = X.prec(cx, pid)
            local row = X.match_facts(t)
            row.player_id, row.club_id, row.club = pid, t.team and floor(t.team / 16384), t.team and X.team_name(cx, t.team)
            if r then row.position, row.age, row.name = pos, bits(r, 0x1C, 0, 6), r:sub(0x39, 0x39 + 45):match("^[^%z]*") end
            if t.minutes > 0 then
                row.goals_per90 = floor(t.goals * 90 / t.minutes * 100 + 0.5) / 100
                row.assists_per90 = floor(t.assists * 90 / t.minutes * 100 + 0.5) / 100
            end
            out[#out + 1] = row
        end
    end
    table.sort(out, function(a, b) return a.player_id < b.player_id end)
    return { league_id = lid, games = c.games, players = out }
end

-- 3. youth clubs: on the first day of each season (and once when first seen) every player aged 20
-- or under is recorded with his club and its league: pid|season|team_id|league_id. Exact from the
-- season this started; earlier seasons are not known (the game keeps no club history).
function X.youth_path(hid) return string.format("%smodules\\fl27_ai_youth_%s.txt", sider_dir, X.ftag(hid)) end

function X.load_youth(hid)
    local c = X.youth_cache
    if c and c.hid == hid then return c end
    c = { hid = hid, seasons = {}, rows = {}, first = nil }
    local f = open_read(X.youth_path(hid))
    if f then
        for line in f:lines() do
            local sn = line:match("^season|(%d+)")
            if sn then
                sn = tonumber(sn)
                c.seasons[sn] = true
                if not c.first or sn < c.first then c.first = sn end
            else
                local p, s, t, l = line:match("^(%d+)|(%d+)|(%d+)|(%d+)")
                if p then
                    p = tonumber(p)
                    local list = c.rows[p] or {}
                    list[#list + 1] = { season = tonumber(s), team_id = tonumber(t), league_id = tonumber(l) }
                    c.rows[p] = list
                end
            end
        end
        f:close()
    end
    X.youth_cache = c
    return c
end

function X.youth_snapshot(cx, human, season)
    local hid = floor(human / 16384)
    if X.youth_done == hid .. ":" .. season then return end
    X.youth_done = hid .. ":" .. season
    if X.load_youth(hid).seasons[season] then return end
    local np = u32(cx + OFF_PLAYER_COUNT) or 0
    local raw = np > 0 and rd(cx, np * PLAYER_STRIDE)
    if not raw then return end
    local lines, leagues = { string.format("season|%d", season) }, {}
    for i = 0, np - 1 do
        local o = i * PLAYER_STRIDE
        local age = raw:byte(o + 0x1C + 1) % 64
        if age <= 20 and age >= 13 then
            local pid, club = u32s(raw, o + 0x30), u32s(raw, o + PLAYER_CLUB)
            if pid and pid ~= 0 and club and club ~= NO_CLUB then
                local lg = leagues[club]
                if not lg then
                    local t = rd(cx + OFF_TEAMS + (club % 16384) * TEAM_STRIDE + 0x2EC, 2)
                    lg = t and memory.unpack("u16", t) or 65535
                    leagues[club] = lg
                end
                lines[#lines + 1] = string.format("%d|%d|%d|%d", pid, season, floor(club / 16384), lg)
            end
        end
    end
    local f = io.open(X.youth_path(hid), "a")
    if not f then return end
    f:write(table.concat(lines, "\n"), "\n")
    f:close()
    X.youth_cache = nil
    journal("ai_transfers: youth clubs recorded for season %d: %d players aged 20 or under", season, #lines - 1)
end

-- home_trained(player_id): { first_season_recorded, seasons = { { season, team_id, league_id,
-- our_club } }, at_our_club, recorded } (seasons aged 20 or under that are on record)
function X.home_trained(cx, human, pid)
    local c = X.load_youth(floor(human / 16384))
    local list = c.rows[pid] or {}
    local our, out = floor(human / 16384), {}
    local n = 0
    for k, e in ipairs(list) do
        out[k] = { season = e.season, team_id = e.team_id, league_id = e.league_id, our_club = e.team_id == our }
        if e.team_id == our then n = n + 1 end
    end
    return { first_season_recorded = c.first, seasons = out, recorded = #out, at_our_club = n }
end
function X.api.home_trained(player_id)
    local cx, human = X.api_human()
    local pid = tonumber(player_id)
    if not (human and pid) then return nil end
    return X.home_trained(cx, human, pid)
end

-- 4. rating_outlook(player_id): what the July rule gives today if the season ended now, luck left
-- out (no noise, no bad season, rounding at .5). Same parts as season_review(). Form is measured
-- against players of his kind of position in his league; the July update uses every club.
function X.api.rating_outlook(player_id)
    local pid = tonumber(player_id)
    local cx, human = X.api_human()
    if not (pid and human) then return nil end
    local hid = floor(human / 16384)
    local r, pos = X.prec(cx, pid)
    if not r then return nil end
    local vals, vseason = load_values(hid)
    local b = vals and vals[pid]
    if not b then return nil end
    local R = CFG.ratings
    local salt = career_salt(hid)
    local pi = bits(r, 0x07, 4, 4) + 1
    -- ceiling, as in X.rate_players
    local pot, src = b.pot, b.src or 0
    local rg = X.regen_potentials()[pid]
    if rg and src ~= 1 and (not vseason or math.abs(b.age - (rg.age + vseason - rg.season)) <= 1) then
        pot, src = math.max(rg.pot, b.ovr), 1
    elseif CFG.potential_override[pid] and not (rg and src == 1) then
        pot, src = CFG.potential_override[pid], 2
    elseif not pot or pot == 0 then
        pot = X.rating_potential(b.ovr, b.age, unit(salt, pid, 3), unit(salt, pid, 4))
    end
    local fix = (src == 2) and 0 or (src == 1) and R.potential_fix_regen or ((b.aref or b.age) <= 23 and R.potential_fix_young or R.potential_fix_old)
    local cv = career_curve(salt, pid, POS[pi], pot, fix, src == 2)
    -- playing time and form this season so far
    local club = u32s(r, 0x12C)
    local share, form, rated = nil, nil, 0
    if club == NO_CLUB then share = 0
    else
        local cm = X.club_matches(cx, club)
        if cm then
            local games = 0
            for _, f in ipairs(cm.fx) do if f.hg then games = games + 1 end end
            local t = cm.t[pid]
            if games > 0 then share = clamp(((t and t.starts) or 0) / games, 0, 1) end
            rated = t and t.rated or 0
            local lid = memory.unpack("u16", rd(cx + OFF_TEAMS + (club % 16384) * TEAM_STRIDE + 0x2EC, 2))
            local ls = lid ~= 65535 and X.league_stats(cx, lid)
            if t and rated >= R.form_min_games and ls then
                local g, n, sum = X.RATE_GROUP[POS[pi]], {}, {}
                for opid, ot in pairs(ls.t) do
                    local ob = vals[opid]
                    if ob and ot.rated >= R.form_min_games then
                        local orr, opos = X.prec(cx, opid)
                        if orr and X.RATE_GROUP[opos] == g then
                            n[ob.ovr] = (n[ob.ovr] or 0) + 1
                            sum[ob.ovr] = (sum[ob.ovr] or 0) + ot.rsim / ot.rated / 10
                        end
                    end
                end
                local e
                for _, w in ipairs({ 3, 4, 5, 6, 8, 10, 15 }) do
                    local k, s = 0, 0
                    for o = b.ovr - w, b.ovr + w do k, s = k + (n[o] or 0), s + (sum[o] or 0) end
                    if k >= 15 then e = s / k break end
                end
                if e then form = clamp((t.rsim / rated / 10 - e) * R.form_scale, -1, 1) * R.form_max end
            end
        end
    end
    -- training (your club, Technical Area's file for this season)
    local tr
    if club == human and R.your_club then
        local sy = vseason or 0
        local tin, paid = X.load_training(hid, sy)
        local ti = (tin and tin[pid]) or {}
        local steps = ti.steps or 0
        local q = 0.45 * math.min(1, steps / 5) + 0.30 * clamp(((ti.sharp or 35) - 35) / 40, 0, 1)
            + 0.25 * clamp(1 - ((ti.tired or 35) - 35) / 40, 0, 1) - math.min(0.3, (ti.lost or 0) / 120)
        tr = { q = clamp(q, 0, 1), steps = steps, paid = (paid and paid[pid]) or 0 }
    end
    local d, parts = rating_delta(b.age, b.ovr, pot, share, form, cv, 0.5, 0.25, 1, 0.5, tr)
    for k, v in pairs(parts) do parts[k] = floor(v * 10 + 0.5) / 10 end
    local ab = X.read_abilities(r)
    return { player_id = pid, base = b.ovr, base_age = b.age, current = ab and overall(ab, pi, bits(r, 0x22, 4, 2) + 1) or nil,
             projected_change = d, projected_rating = b.ovr + d, parts = parts, playing_share = share,
             games_rated = rated, training_q = tr and floor(tr.q * 100 + 0.5) / 100, training_steps = tr and tr.steps }
end

-- 5. signings into your club made through this module: pid|date|fee_eur|contract_end|years
function X.signings_path(hid) return string.format("%smodules\\fl27_ai_signings_%s.txt", sider_dir, X.ftag(hid)) end
function X.record_signing(cx, s, pa)
    local d = rd(cx + OFF_DATE, 4)
    local y, mo, dd = memory.unpack("u16", d:sub(1, 2)), d:byte(3), d:byte(4)
    local c = rd(pa + 0x138, 4)
    local ey, em, ed = memory.unpack("u16", c:sub(1, 2)), c:byte(3), c:byte(4)
    local years = floor((day_number(ey, em, ed) - day_number(y, mo, dd)) / 365.25 * 10 + 0.5) / 10
    local f = io.open(X.signings_path(floor(X.sign_human / 16384)), "a")
    if not f then return end
    f:write(string.format("%d|%04d-%02d-%02d|%d|%04d-%02d-%02d|%.1f|%s\n", s.pid, y, mo, dd, (s.fee_units or 0) * 100, ey, em, ed, years, s.kind or "?"))
    f:close()
    X.signings_cache = nil
end
function X.load_signings(hid)
    local c = X.signings_cache
    if c and c.hid == hid then return c end
    c = { hid = hid, rows = {} }
    local f = open_read(X.signings_path(hid))
    if f then
        for line in f:lines() do
            local p, dt, fee, ce, yrs, kind = line:match("^(%d+)|([%d-]+)|(%d+)|([%d-]+)|([%d.]+)|?(.*)")
            if p then c.rows[tonumber(p)] = { date = dt, fee = tonumber(fee), contract_end = ce, contract_years = tonumber(yrs), kind = kind } end
        end
        f:close()
    end
    X.signings_cache = c
    return c
end

-- ---------------------------------------------------------------------------------------------
-- v102 (friendlies, All-Star match): best_players(position, n, rule, exclude_team_id, min_games)
-- A daily index of every club player (registered position, overall, season match ratings at club
-- level) is built in the background, a few milliseconds a frame. Until it is ready the call
-- returns nil, "building"; call again later. best_players_ready() says whether it is ready.
X.BP_SLICE = 0.004
-- v103: Sider has no coroutine, so the index is built by a stepper: X.bp_step() does up to
-- X.BP_SLICE seconds of work a frame (players in chunks of 200, then match records in chunks of 50)
function X.bp_start(cx, day)
    X.bp_job = { cx = cx, day = day, phase = 0, i = 0, idx = {}, bypid = {}, isclub = {}, ri = 1, q = 0, n = 0 }
end

function X.bp_club_ok(j, ident)
    local v = j.isclub[ident]
    if v == nil then
        local t = rd(j.cx + OFF_TEAMS + (ident % 16384) * TEAM_STRIDE + 0x2EC, 2)
        v = t ~= nil and memory.unpack("u16", t) ~= 65535
        j.isclub[ident] = v
    end
    return v
end

-- one chunk of work; returns true when the index is finished
function X.bp_chunk(j)
    local cx = j.cx
    if j.phase == 0 then
        j.np = u32(cx + OFF_PLAYER_COUNT) or 0
        j.raw = j.np > 0 and rd(cx, j.np * PLAYER_STRIDE)
        if not j.raw then return true end
        j.phase = 1
    elseif j.phase == 1 then
        local raw = j.raw
        local last = math.min(j.np - 1, j.i + 199)
        for i = j.i, last do
            local o = i * PLAYER_STRIDE
            local pid, club = u32s(raw, o + 0x30), u32s(raw, o + PLAYER_CLUB)
            if pid ~= 0 and club ~= NO_CLUB and X.bp_club_ok(j, club) then
                local r = raw:sub(o + 1, o + PLAYER_STRIDE)
                local pi = bits(r, 0x07, 4, 4) + 1
                local ab = POS[pi] and X.read_abilities(r)
                if ab then
                    local e = { pid = pid, slot = i, club = club, pi = pi, ovr = overall(ab, pi, bits(r, 0x22, 4, 2) + 1), rated = 0, rsum = 0, real = 0 }
                    local list = j.idx[pi - 1] or {}
                    list[#list + 1] = e
                    j.idx[pi - 1], j.bypid[pid] = list, e
                    j.n = j.n + 1
                end
            end
        end
        j.i = last + 1
        if j.i >= j.np then j.raw, j.phase = nil, 2 end
    elseif j.phase == 2 then
        -- the match records' block map (built in the background by X.bscan); give up after ~60 s
        j.m = X.blocks(cx)
        if j.m then j.phase = 3
        else
            j.wait = (j.wait or 0) + 1
            if j.wait > 3600 then j.phase = 4 end
            return false, true
        end
    elseif j.phase == 3 then
        local run = j.m.runs[j.ri]
        if not run then j.phase = 4 return false end
        local RS = X.REC_SIZE
        if not j.s then
            j.s = rd(cx + X.layout.rec_base + run.from * RS, (run.to - run.from + 1) * RS)
            j.q = 0
            if not j.s or u16s(j.s, 20) ~= run.comp then j.s, j.ri = nil, j.ri + 1 return false end
        end
        local s = j.s
        local stop = math.min(#s - RS, j.q + RS * 49)
        for q = j.q, stop, RS do
            if X.played(s, q) then
                local pl = X.user_played(s, q)
                for side = 0, 1 do
                    if X.bp_club_ok(j, u32s(s, q + 36 + side * 4)) then
                        local b = q + 52 + side * 272
                        for k = 0, 16 do
                            local e = b + k * 16
                            local p = j.bypid[u32s(s, e + 4)]
                            if p then
                                local r = floor(u32s(s, e + 12) / 128) % 128
                                if r >= 30 and r <= 100 then
                                    p.rated, p.rsum, p.real = p.rated + 1, p.rsum + r, p.real + X.real_rating(r / 10, pl)
                                end
                            end
                        end
                    end
                end
            end
        end
        j.q = stop + RS
        if j.q > #s - RS then j.s, j.ri = nil, j.ri + 1 end
    else
        X.bp_index = { day = j.day, idx = j.idx }
        journal("ai_transfers: best players index ready: %d club players%s", j.n, j.m and "" or " (no match records: ratings empty)")
        return true
    end
    return false
end

function X.bp_step()
    local j = X.bp_job
    local t0 = os.clock()
    repeat
        local done, idle = X.bp_chunk(j)
        if done then X.bp_job = nil return end
        if idle then return end
    until os.clock() - t0 > X.BP_SLICE
end

function X.api.best_players_ready()
    local cx, human = X.api_human()
    return human ~= nil and X.bp_index ~= nil and X.bp_index.day == X.api_day(cx)
end

-- position: PES code 0 (GK) to 12 (CF), the registered position. rule "overall" or "match_rating"
-- (season average on the real-life scale, club matches only, at least min_games rated, default 10).
-- Rows: { player_id, name, club_id, club, position, overall, games_rated, avg_rating (game scale),
-- real_rating }, best first.
function X.api.best_players(position, n, rule, exclude_team_id, min_games)
    local cx, human = X.api_human()
    if not human then return nil, "no career" end
    position, n = tonumber(position), tonumber(n) or 11
    if not position or position < 0 or position > 12 then return nil, "position must be 0 to 12" end
    rule = rule or "overall"
    if rule ~= "overall" and rule ~= "match_rating" then return nil, "rule must be overall or match_rating" end
    local day = X.api_day(cx)
    if not (X.bp_index and X.bp_index.day == day) then
        if not (X.bp_job and X.bp_job.day == day) then X.bp_start(cx, day) end
        return nil, "building"
    end
    local ex, mg = tonumber(exclude_team_id), tonumber(min_games) or 10
    local pick = {}
    for _, e in ipairs(X.bp_index.idx[position] or {}) do
        if floor(e.club / 16384) ~= ex and (rule == "overall" or e.rated >= mg) then pick[#pick + 1] = e end
    end
    if rule == "overall" then
        table.sort(pick, function(a, b) if a.ovr ~= b.ovr then return a.ovr > b.ovr end return a.rated > b.rated end)
    else
        table.sort(pick, function(a, b) return a.real / a.rated > b.real / b.rated end)
    end
    local out = {}
    for k = 1, math.min(n, #pick) do
        local e = pick[k]
        local r = rd(cx + e.slot * PLAYER_STRIDE, PLAYER_STRIDE)
        out[k] = { player_id = e.pid, name = r and r:sub(0x39, 0x39 + 45):match("^[^%z]*") or "", club_id = floor(e.club / 16384),
                   club = X.team_name(cx, e.club), position = POS[e.pi], overall = e.ovr, games_rated = e.rated,
                   avg_rating = X.avg10(e.rsum, e.rated), real_rating = e.rated > 0 and floor(e.real / e.rated * 100 + 0.5) / 100 or nil }
    end
    return out
end

-- ---------------------------------------------------------------------------------------------
-- v106: release_player(player_id, dry_run) for Technical Area (3 Dec).
-- Cost (v107, 3 Dec, models B + G): his remaining wages in full, paid over time: his annual
-- wage stays off your wage ceiling until his old contract would have ended (no transfer-budget charge). He goes to the club that fits best (planner free-agent tests: open club, room in the
-- squad, a gap in his position group, he is at most 2 above its best-11 average, and it is at most
-- 6 below him); outside the transfer windows, or when no club fits, he becomes a free agent.
-- Refused: not your player, on loan, signed in the current window, budget too low, during a match.
-- Needs the best_players index (built in the background): until it is ready, nil, "building".
-- Returns { ok, pending = true, club_id, club, fee_paid, free_agent } (sign_result(player_id) when
-- done) or nil, reason. dry_run moves nothing.
X.RELEASE_FACTOR = 1.25
function X.releases_path(hid) return string.format("%smodules\\fl27_ai_releases_%s.txt", sider_dir, X.ftag(hid)) end

-- the wage charges of released players (releases file lines: pid|date|club_id|wage_eur|until|years)
function X.release_rows(hid)
    local out = {}
    local f = open_read(X.releases_path(hid))
    if not f then return out end
    for l in f:lines() do
        local p, dt, club, w, u = l:match("^(%d+)|([%d-]+)|(%d+)|(%d+)|(%d+%-%d+%-%d+)|")
        if p then out[#out + 1] = { pid = tonumber(p), date = dt, club_id = tonumber(club), wage = tonumber(w), until_date = u } end
    end
    f:close()
    return out
end
function X.season_of(cx)
    local d = rd(cx + OFF_DATE, 4)
    local y, mo = memory.unpack("u16", d:sub(1, 2)), d:byte(3)
    return mo >= 7 and y or y - 1
end
function X.relwage_path(hid) return string.format("%smodules\\fl27_ai_relwage_%s.txt", sider_dir, X.ftag(hid)) end
function X.relwage_load(hid)
    local f = open_read(X.relwage_path(hid))
    if not f then return nil end
    local sn, c = (f:read("*l") or ""):match("^(%d+)|(%d+)")
    f:close()
    return tonumber(sn), tonumber(c)
end
function X.relwage_save(hid, season, ceiling)
    local f = io.open(X.relwage_path(hid), "w")
    if f then f:write(string.format("%d|%d\n", season, ceiling)) f:close() end
end
-- once a season (first day): charges that ended give their wage back; if the ceiling was reset since
-- the last season (by the game or the Budget module), the charges still running are taken off again
-- v108: off. The Budget module (v6.16, confirmed 3 Dec) subtracts release_charges().total_per_year
-- whenever it sets the wage ceiling (1 January, 1 July); ended contracts drop out of that total.
X.RELEASE_SEASON_REAPPLY = false
function X.release_season(cx, human)
    if not X.RELEASE_SEASON_REAPPLY then return end
    local hid = floor(human / 16384)
    local season = X.season_of(cx)
    if X.relwage_done == hid .. ":" .. season then return end
    X.relwage_done = hid .. ":" .. season
    local last, kept = X.relwage_load(hid)
    if not last or last >= season or not X.wage_field() then return end
    local rows = X.release_rows(hid)
    if #rows == 0 then return end
    local start = string.format("%04d-07-01", season)
    local ended, running = 0, 0
    for _, e in ipairs(rows) do
        if e.until_date >= start then running = running + e.wage / 100
        elseif e.until_date >= string.format("%04d-07-01", last) then ended = ended + e.wage / 100 end
    end
    local wf = cx + X.wage_field()
    local c = u32(wf) or 0
    local new
    if c == kept then new = c + ended else new = math.max(0, c - running) end
    if new ~= c then X.poke(wf, memory.pack("u32", new)) end
    X.relwage_save(hid, season, new)
    journal("ai_transfers: release wages for season %d: ceiling %s, %.2fM back from ended contracts, %.2fM still charged: %.2fM -> %.2fM",
        season, c == kept and "kept" or "reset", ended / 10000, running / 10000, c / 10000, new / 10000)
end
-- v109 (Budget chat, 3 Dec): give the wage back on the first ML day after a released player's old
-- contract end (the day release_charges() stops listing him), any day of the season, once per player
-- (recorded in fl27_ai_relback_<career>.txt: pid|until|date given back). Budget v6.16 only lowers
-- the ceiling on cap days, so this is the only place a released wage comes back.
function X.relback_path(hid) return string.format("%smodules\\fl27_ai_relback_%s.txt", sider_dir, X.ftag(hid)) end
function X.release_giveback(cx, human)
    local hid = floor(human / 16384)
    local d = rd(cx + OFF_DATE, 4)
    if not d then return end
    local today = string.format("%04d-%02d-%02d", memory.unpack("u16", d:sub(1, 2)), d:byte(3), d:byte(4))
    if X.relback_day == hid .. ":" .. today then return end
    X.relback_day = hid .. ":" .. today
    if not X.wage_field() then return end
    local rows = X.release_rows(hid)
    if #rows == 0 then return end
    local done = {}
    local f = open_read(X.relback_path(hid))
    if f then
        for l in f:lines() do local p, u = l:match("^(%d+)|([%d-]+)") if p then done[p .. "|" .. u] = true end end
        f:close()
    end
    local wf = cx + X.wage_field()
    for _, e in ipairs(rows) do
        local k = e.pid .. "|" .. e.until_date
        if e.until_date < today and not done[k] then
            local c0 = u32(wf) or 0
            local c1 = c0 + floor(e.wage / 100 + 0.5)
            X.poke(wf, memory.pack("u32", c1))
            local o = io.open(X.relback_path(hid), "a")
            if o then o:write(string.format("%s|%s\n", k, today)) o:close() end
            done[k] = true
            journal("ai_transfers: released player %d: his old contract ended %s, %.2fM a year back on the wage ceiling (%.2fM -> %.2fM)",
                e.pid, e.until_date, e.wage / 1000000, c0 / 10000, c1 / 10000)
        end
    end
end

-- release_charges(): { total_per_year, players = { { player_id, name, per_year, until_date, club_id, date } } } (still running)
function X.api.release_charges()
    local cx, human = X.api_human()
    if not human then return nil end
    local d = rd(cx + OFF_DATE, 4)
    local today = string.format("%04d-%02d-%02d", memory.unpack("u16", d:sub(1, 2)), d:byte(3), d:byte(4))
    local out, total = { players = {} }, 0
    for _, e in ipairs(X.release_rows(floor(human / 16384))) do
        if e.until_date >= today then
            local r = X.prec(cx, e.pid)
            out.players[#out.players + 1] = { player_id = e.pid, name = r and r:sub(0x39, 0x39 + 45):match("^[^%z]*") or nil,
                per_year = e.wage, until_date = e.until_date, club_id = e.club_id ~= 0 and e.club_id or nil, date = e.date }
            total = total + e.wage
        end
    end
    out.total_per_year = total
    return out
end

function X.arrived_this_window(cx, hid, pid, wkey, y, mo, dd)
    local f = open_read(history_path(hid))
    if f then
        for l in f:lines() do
            local p, _, buyer, _, _, key = l:match("^(%d+)|(%d+)|(%d+)|(%d+)|([%d.]+)|([^|]+)")
            if tonumber(p) == pid and tonumber(buyer) == hid and key == wkey then f:close() return true end
        end
        f:close()
    end
    local sg = X.load_signings(hid).rows[pid]
    if sg then
        local sy, sm, sd = sg.date:match("^(%d+)-(%d+)-(%d+)")
        local _, k = resolve_window(tonumber(sy), tonumber(sm), tonumber(sd))
        if k == wkey then return true end
    end
    return false
end

X.RELEASE_STARTERS = { GK = 1, CB = 2, FB = 2, MID = 3, WIDE = 2, ATT = 2 }
function X.release_club(cx, human, pid)
    local idx = X.bp_index.idx
    local me, clubs = nil, {}
    for pc, list in pairs(idx) do
        local g = GROUP[POS[pc + 1]]
        for _, e in ipairs(list) do
            if e.pid == pid then me = e end
            if e.club ~= human then
                local c = clubs[e.club]
                if not c then c = { ovrs = {}, have = {} } clubs[e.club] = c end
                c.ovrs[#c.ovrs + 1] = e.ovr
                if g then
                    c.have[g] = (c.have[g] or 0) + 1
                    c.best = c.best or {}
                    c.best[g] = c.best[g] or {}
                    local b = c.best[g]
                    b[#b + 1] = e.ovr
                end
            end
        end
    end
    if not me then return nil end
    local g = GROUP[POS[me.pi]]
    local cands = {}
    for ident, c in pairs(clubs) do
        local tid = floor(ident / 16384)
        if not CFG.excluded[tid] and #c.ovrs >= 11 then
            table.sort(c.ovrs, function(a, b) return a > b end)
            local s = 0
            for k = 1, 11 do s = s + c.ovrs[k] end
            local xi = s / 11
            local gap = (CFG.targets[g] or 0) - (c.have[g] or 0)
            -- v117: a club with no gap still takes him when he would start there (better than its
            -- X.RELEASE_STARTERS[g]-th best in his group): a 27-year-old 80 CB was a free agent 6 times in 10
            local b = c.best and c.best[g] or {}
            table.sort(b, function(x, y) return x > y end)
            local k = X.RELEASE_STARTERS[g] or 1
            local starts = me.ovr > (b[k] or 0)
            if (gap > 0 or starts) and me.ovr <= xi + 2 and xi >= me.ovr - 6 and (X.squad_size(cx, ident) or 40) < X.SIGN_MAX_SQUAD then
                local score = math.max(gap, 0) * 10 + (starts and 5 or 0) - math.abs(xi - me.ovr)
                cands[#cands + 1] = { ident = ident, score = score }
            end
        end
    end
    if #cands == 0 then return nil, me end
    -- v117: one of the 5 best fits, picked by player and day, so the dry run and the move agree and
    -- released players do not all go to the same club
    table.sort(cands, function(a, b) if a.score ~= b.score then return a.score > b.score end return a.ident < b.ident end)
    local pick = (pid * 7 + (X.api_day(cx) or 0)) % math.min(5, #cands) + 1
    return cands[pick].ident, me
end

function X.api.release_player(player_id, dry_run)
    if not cave then return nil, "the transfer hook is not installed" end
    if X.sign then return nil, "another move is still running" end
    local pa, r = X.own_record(player_id)
    if not pa then return nil, r end
    local cx, human = X.api_human()
    if X.match_busy(cx) then return nil, "a match is being set up or played" end
    local pid, hid = tonumber(player_id), floor(human / 16384)
    if X.uloan_of(hid, pid) then return nil, "he is on loan" end
    local day = X.api_day(cx)
    if not (X.bp_index and X.bp_index.day == day) then
        if not (X.bp_job and X.bp_job.day == day) then X.bp_start(cx, day) end
        return nil, "building"
    end
    local d = rd(cx + OFF_DATE, 4)
    local y, mo, dd = memory.unpack("u16", d:sub(1, 2)), d:byte(3), d:byte(4)
    local _, wkey = resolve_window(y, mo, dd)
    if wkey and X.arrived_this_window(cx, hid, pid, wkey, y, mo, dd) then return nil, "he joined in this transfer window" end
    local n = X.squad_size(cx, human) or 0
    if n - 1 < X.BUY_MIN_OWN then return nil, string.format("your squad would be left with %d players", n - 1) end
    -- cost: his annual wage (units of 100 euros) stays off the wage ceiling until his contract end
    local salary = u32s(r, 0x15C)
    local ey, em, ed = u16s(r, 0x138), r:byte(0x13A + 1), r:byte(0x13B + 1)
    local years = math.max(0, (day_number(ey, em, ed) - day_number(y, mo, dd)) / 365.25)
    local fee_units = floor(salary * years + 0.5)
    if not X.wage_field() then return nil, "your wage ceiling is not known in this layout" end
    local budget = X.budget_units(cx) or 0
    local dst = wkey and X.release_club(cx, human, pid) or nil
    local name = r:sub(0x39, 0x39 + 45):match("^[^%z]*")
    local q = { pid = pid, slot = X.pid_slot(cx, pid), src = human, dst = dst or NO_CLUB, name = name, fee_units = fee_units,
                key = wkey or string.format("release-%d", y), day = day_number(y, mo, dd), age = bits(r, 0x1C, 0, 6), salary = salary,
                buyer_id = dst and floor(dst / 16384) or 0, buyer_name = dst and X.team_name(cx, dst) or "free agents", hid = hid,
                human = human, cx = cx, years_left = years, salary_units = salary,
                until_date = string.format("%04d-%02d-%02d", ey, em, ed) }
    local wc = u32(cx + X.wage_field()) or 0
    local info = { ok = true, pending = not dry_run, club_id = dst and floor(dst / 16384) or nil, club = dst and q.buyer_name or nil,
                   fee_paid = fee_units * 100, wage_charge_per_year = salary * 100, charge_until = q.until_date,
                   free_agent = dst == nil, years_left = floor(years * 100 + 0.5) / 100,
                   wage_ceiling_after = math.max(0, wc - salary) * 100, budget_after = budget * 100 }
    info.summary = string.format("released (%.2f years left, %.2fM a year off the wage ceiling until %s, %.2fM in all) to %s",
        years, salary / 10000, q.until_date, fee_units / 10000, q.buyer_name)
    local ok, res = X.queue_move(q, "release_player", dry_run, info, function(cx2, s, pa2)
        X.sign_human = s.src
        local wf = cx2 + X.wage_field()
        local c0 = u32(wf) or 0
        local c1 = math.max(0, c0 - s.salary_units)
        X.poke(wf, memory.pack("u32", c1))
        -- the move itself in the moved file (no transfer fee); the wage charge in the releases file
        X.hist_append(s.hid, string.format("%d|%d|%d|%d|0.00|%s|a%d", s.pid, s.day, s.buyer_id, s.hid, s.key, s.age))
        local dd2 = rd(cx2 + OFF_DATE, 4)
        local f = io.open(X.releases_path(s.hid), "a")
        if f then
            f:write(string.format("%d|%04d-%02d-%02d|%d|%d|%s|%.2f\n", s.pid, memory.unpack("u16", dd2:sub(1, 2)), dd2:byte(3), dd2:byte(4),
                s.buyer_id, s.salary_units * 100, s.until_date, s.years_left))
            f:close()
        end
        X.relwage_save(s.hid, X.season_of(cx2), c1)
        return true, string.format("now at %s; %.2fM a year off the wage ceiling until %s (%.2fM -> %.2fM)", s.buyer_name,
            s.salary_units / 10000, s.until_date, c0 / 10000, c1 / 10000)
    end)
    if not ok then return nil, res end
    return res
end

-- ---------------------------------------------------------------------------------------------
-- v110: boost_player(player_id, { overall = n, value_pct = p }) for awards (TA: Ballon d'Or). Any
-- club. overall: +n (1 to 10) on his overall at his position, abilities raised as the July update
-- does; recorded in fl27_ai_boosts_<career>.txt so the July update starts from the boosted rating.
-- value_pct: market value +p% (0 to 200). Returns { ok, overall_before, overall_after,
-- value_before, value_after } (euros) or nil, reason.
function X.api.boost_player(player_id, opts)
    local cx, human = X.api_human()
    if not human then return nil, "no career loaded" end
    if X.match_busy(cx) then return nil, "a match is being set up or played" end
    local pid = tonumber(player_id)
    opts = type(opts) == "table" and opts or {}
    local n, pct = tonumber(opts.overall) or 0, tonumber(opts.value_pct) or 0
    if n ~= floor(n) or n < 0 or n > 10 then return nil, "overall must be 0 to 10" end
    if pct < 0 or pct > 200 then return nil, "value_pct must be 0 to 200" end
    local slot = pid and X.pid_slot(cx, pid)
    if not slot then return nil, "unknown player" end
    local a = cx + slot * PLAYER_STRIDE
    local r = rd(a, PLAYER_STRIDE)
    if not r or u32s(r, 0x30) ~= pid then return nil, "player record check failed" end
    local pi, wf = bits(r, 0x07, 4, 4) + 1, bits(r, 0x22, 4, 2) + 1
    local ab = X.read_abilities(r)
    if not (ab and POS[pi]) then return nil, "abilities not readable" end
    local now = overall(ab, pi, wf)
    local out = { ok = true, overall_before = now, overall_after = now }
    local hid = floor(human / 16384)
    if n > 0 then
        local nab, reached = retarget(ab, pi, wf, math.min(99, now + n))
        if reached > now then
            X.poke(a, X.pack_abilities(r, nab))
            out.overall_after = reached
            local _, vseason = load_values(hid)
            local f = io.open(string.format("%smodules\\fl27_ai_boosts_%s.txt", sider_dir, X.ftag(hid)), "a")
            if f then f:write(string.format("%d|%d|%d\n", pid, vseason or 0, reached - now)) f:close() end
            X.touch(pid, "rating")
        end
    end
    local units = u32(a + 0x174) or 0
    out.value_before, out.value_after = units * 100, units * 100
    if pct > 0 then
        local nu = math.min(4000000000, floor(units * (1 + pct / 100) + 0.5))
        X.set_value(a, nu, bits(r, 0x1C, 0, 6), out.overall_after)
        out.value_after = nu * 100
    end
    journal("ai_transfers: boost_player %s (%d): overall %d -> %d, value %.2fM -> %.2fM", r:sub(0x39, 0x39 + 45):match("^[^%z]*"), pid,
        out.overall_before, out.overall_after, out.value_before / 1000000, out.value_after / 1000000)
    return out
end

X.VERSION = "v125"
X.api.version = X.VERSION

-- Sider overlay page (space bar, then the module keys to reach it): the state of this career and
-- four switches. Switches last until the game is closed; the ini files keep the defaults.
X.OV_KEYS = { [0x32] = "transfers", [0x33] = "ratings", [0x34] = "values", [0x35] = "testlog" }
function m.overlay_on(ctx)
    local function onoff(b) return b and "ON" or "OFF" end
    local lines = { "FL27 CPU transfers and player development  " .. tostring(X.VERSION) }
    local cx, human = X.api_human()
    if not cx or not human then
        lines[#lines + 1] = "No Master League loaded."
    elseif state.idle then
        lines[#lines + 1] = "Not running in this career: " .. tostring(state.idle)
    else
        local hid = floor(human / 16384)
        X.ov_name = X.ov_name or {}
        X.ov_name[hid] = X.ov_name[hid] or X.human_club_name(cx, human) or tostring(hid)
        X.ov_tick = (X.ov_tick or 0) + 1
        if X.ov_tick % 300 == 1 or X.ov_hid ~= hid then X.ov_vs, X.ov_hid = X.values_season_of(hid), hid end
        local p = state.plan
        lines[#lines + 1] = string.format("Your club: %s.  Window: %s%s.  Moves this session: %d",
            X.ov_name[hid], state.key or "closed", p and string.format(" (plan of %d moves)", #p.rows) or "", X.session_moves or 0)
        if X.last_move then lines[#lines + 1] = "Last move: " .. X.last_move end
        lines[#lines + 1] = string.format("Season update (ratings, then values) last done: July %s", X.ov_vs and tostring(X.ov_vs) or "not yet")
    end
    lines[#lines + 1] = ""
    lines[#lines + 1] = string.format("[2] CPU transfers: %s", paused and "PAUSED" or "ON")
    lines[#lines + 1] = string.format("[3] Season-end ratings: %s", onoff(CFG.ratings.enabled and CFG.revalue ~= "off"))
    lines[#lines + 1] = string.format("[4] Season-end values: %s%s", onoff(CFG.revalue ~= "off"), CFG.revalue == "off" and "  (ratings need values on)" or "")
    lines[#lines + 1] = string.format("[5] Test log: %s", onoff(CFG.test_log))
    lines[#lines + 1] = "Switches last until the game is closed; the ini files keep the defaults."
    return table.concat(lines, "\n")
end

function m.key_down(ctx, vkey)
    local what = X.OV_KEYS[vkey]
    if not what then return end
    if what == "transfers" then
        paused = not paused
        journal("ai_transfers: CPU transfers %s from the overlay", paused and "paused" or "resumed")
    elseif what == "ratings" then
        CFG.ratings.enabled = not CFG.ratings.enabled
        journal("ai_transfers: season-end ratings switched %s from the overlay", CFG.ratings.enabled and "on" or "off")
    elseif what == "values" then
        CFG.revalue = (CFG.revalue == "off") and (X.revalue_default or "auto") or "off"
        journal("ai_transfers: season-end values switched %s from the overlay", CFG.revalue)
    elseif what == "testlog" then
        CFG.test_log = not CFG.test_log
        X.test_snap, state.test_day = nil, nil
        journal("ai_transfers: test log switched %s from the overlay", CFG.test_log and "on" or "off")
    end
end

function m.init(ctx)
    if not (ffi and bit) then
        log("ai_transfers: needs luajit.ext.enabled = 1 in sider.ini (ffi and bit), the module stays off")
        return
    end
    -- ctx.sider_dir is used in the guide's examples but not listed in ctx: fall back to _FILE
    sider_dir = ctx.sider_dir or (type(_FILE) == "string" and _FILE:match("^(.*\\)modules\\[^\\]*$"))
    if not sider_dir then log("ai_transfers: cannot tell the sider folder, the module stays off") return end
    read_settings(function(fmt, ...) log(string.format(fmt, ...)) end)
    if not CFG.enabled then log("ai_transfers: disabled in the ini") return end
    if not install() then return end
    if CFG.block_game then install_filter() end
    if X.install_clause() then log("ai_transfers: CPU release clause hook installed") end
    X.revalue_default = CFG.revalue ~= "off" and CFG.revalue or "auto"
    ctx.register("display_frame", m.display_frame)
    ctx.register("overlay_on", m.overlay_on)
    ctx.register("key_down", m.key_down)
    ctx.register("set_teams", m.set_teams)
    ctx.register("livecpk_data_ready", m.livecpk_data_ready)
    ctx.fl27 = ctx.fl27 or {}
    ctx.fl27.transfers = X.api
    log(string.format("ai_transfers: ready (coroutines %s)", (coroutine and coroutine.create) and "yes" or "no"))
    journal("ai_transfers: %s loaded (ratings %s, values %s, test log %s)", X.VERSION, tostring(CFG.ratings.enabled), CFG.revalue,
        CFG.test_log and "on" or "off")
end

return m

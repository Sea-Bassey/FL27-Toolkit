-- fl27_ml_home.lua: the Master League home screen arranged around Technical Area.
-- ML Home chat. Needs Sider 7 with lua, livecpk and luajit.ext enabled; load after technical_area.lua.
--
-- What it changes, only after checking every byte it touches is the stock FL27 27.1.x value:
--   * the club menu rows (tabs and their dropdowns) of the ML home screen, per layout;
--   * two item labels (the "More" tab uses the game's own "Other" text; the Technical Area
--     item uses our own "Technical Area" text, see below, or the game's "Manager Menu" before that);
--   * the game's text file <lang>/string/all.str: the first time the game reads it, we keep a copy
--     with one entry added ("Technical Area", group 75) in content\fl27-ml-home\text\. From the next
--     start we serve that copy, for that language only, while its source cpk is unchanged. If a start
--     with our copy never reaches the top menu, we stop serving it (boot guard).
--   * flow events: item 106 (loadlegend, unused, label ".") now goes through the game's own
--     "return to home" step. A press on it, seen as that step right after the home screen,
--     opens Technical Area. Layouts that hide home choices also send those choices there
--     (column: standings; lobby: journal + standings), from their own flow file in content\fl27-ml-home\flow\.
--   * the home screen layout: each layout but "game" has its own edit of this build's stock file in
--     content\fl27-ml-home\layout\<layout>.bin, served in place of the game's only while the checks pass.
--     Each edit moves off-screen exactly the game panels whose space TA draws its panel in:
--       column: standings (panel and its choice) + followers   dock: fixtures strip + followers
--       lobby:  all five panels and the three choices         native: followers, fixtures strip 4 -> 3 cards
--   * the theme, once at start-up: for any theme but "dazn" we hand UIColors.lua (loaded above us) its own
--     DAZN map with three colour groups changed, and UIColors writes it (Admin chat's rule: never write the
--     table ourselves). The game reads the table only at start-up, so a theme change shows after a restart.
--     Colours baked into screen files stay DAZN.
-- Text the player sees comes from the game's own string table, so it follows the game language.
-- Nothing is searched in memory. Layout "game" leaves the menu as the game ships it.

local m = { version = "0.6.0" }

local BASE = 0x140000000
local HOME = "common\\script\\flow\\ml\\mlmainmanu.json"
local LAYOUT = "common\\menu\\general\\modemainmenufl.bin"
local RETURN = "common\\script\\flow\\common\\cmnpostmenureturn.json"
local FLOW = "common\\script\\flow\\"

-- Club menu rows: 7 rows of 11 u32 (parent id, then children), from RVA 0x26AE2E0.
local ROWS_AT = 0x26AE2E0
local STOCK_ROWS = {
    {1, 2, 3, 4, 5, 7, 8},
    {2, 9, 11, 10, 16, 12, 13, 14, 15},
    {3, 18, 6, 19, 20, 21, 23, 25},
    {4, 39, 38, 40, 41, 42},
    {5, 59, 50, 46, 49, 47, 57},
    {7, 60, 61, 30, 90, 88, 89},
    {8, 64, 65, 66, 106, 67},
}
-- Item rows we relabel: first 8 bytes = u32 id, u16 string id, u16 string group.
local ITEMS = {
    -- Database tab (id 7): stock "Database" (557, 26) -> "Other" (147, 102)
    { at = 0x26ADD60, id = 7, stock = {557, 26}, ours = {147, 102} },
    -- loadlegend (id 106): stock missing string (75, 260) -> "Manager Menu" (206, 560)
    { at = 0x26AE040, id = 106, stock = {75, 260}, ours = {206, 560} },
}

local DEFAULTS = { layout = "game", auto_open = "after", wheel = false, theme = "dazn", uncovered = "tab" }
local ALLOWED = {
    layout = { lobby = true, dock = true, column = true, native = true, game = true },
    auto_open = { always = true, after = true, never = true },
    theme = { dazn = true, midnight = true, claret = true, pitch = true, paper = true, club = true },
    uncovered = { tab = true, hide = true },
}
local THEMES = {
    dazn     = { bg = "#121315", bar = "#2A2823", accent = "#F2E600", accent_text = "#111111", text = "#E8E8EA" },
    midnight = { bg = "#0B1424", bar = "#14223A", accent = "#D9B45A", accent_text = "#0B1424", text = "#E9EDF5" },
    claret   = { bg = "#1A0F14", bar = "#4A1626", accent = "#F0D9A8", accent_text = "#2A1018", text = "#F5ECE6" },
    pitch    = { bg = "#0C1A12", bar = "#123222", accent = "#7FE0A0", accent_text = "#0C1A12", text = "#E6F2EA" },
    paper    = { bg = "#F2EFE8", bar = "#D9D3C6", accent = "#1F3A5F", accent_text = "#FFFFFF", text = "#1B1D22" },
    club     = { bg = "#121315", bar = "#7A1F2B", accent = "#F4C542", accent_text = "#121315", text = "#F2F2F2" },
}
-- Game colours per theme, RRGGBBAA, for UIColors' 80-entry text colour table. Only entries that the DAZN
-- map (content\ui-colors\map_exe.txt) already sets are changed, so handing back the DAZN map undoes all of it.
-- The game's backgrounds stay DAZN dark, so every theme here keeps light text and bright accents
-- (paper uses a light blue in the game for that reason). fill = about 80% of accent, as DAZN does.
local GAME_GROUPS = {
    accent = {2, 6, 7, 8, 11, 12, 13, 14, 15, 16, 27, 28, 29, 30, 31, 32, 35, 36, 37, 55, 56, 57, 58, 59},
    fill   = {3, 5, 19, 20, 21, 22, 23, 24},
    text   = {9, 10, 17, 26, 33, 43, 53, 77},
}
local GAME_THEMES = {
    midnight = { accent = "D9B45AFF", fill = "AE9048FF", text = "E9EDF5FF" },
    claret   = { accent = "F0D9A8FF", fill = "C0AE86FF", text = "F5ECE6FF" },
    pitch    = { accent = "7FE0A0FF", fill = "66B380FF", text = "E6F2EAFF" },
    paper    = { accent = "9DC1EAFF", fill = "7E9ABBFF", text = "F2F2F2FF" },
    club     = { accent = "F4C542FF", fill = "C39E35FF", text = "F2F2F2FF" },
}

-- Panel rectangles as screen fractions, for TA's home panels.
-- Each is exactly the space its layout file frees (pixels on 1920 x 1080 in the comment).
local PANELS = {
    column = { x = 0.7172, y = 0.1074, w = 0.2281, h = 0.7806 },                -- 1377, 116, 438 x 843
    dock   = { x = 0.0547, y = 0.6185, w = 0.8906, h = 0.2694 },                -- 105, 668, 1710 x 291
    lobby  = { x = 0.0547, y = 0.1074, w = 0.8906, h = 0.7806 },                -- 105, 116, 1710 x 843
    native = { x = 0.5516, y = 0.6185, w = 0.3938, h = 0.2694, kind = "card" }, -- 1059, 668, 756 x 291
}

local settings = {}
local settings_path
local flow_files = {}            -- "default" and layouts with their own flow file -> path
local layout_files = {}          -- layout name -> path of our layout file, for those present
local enabled = false
local applied = "none"
local home_active = false
local last_flow = nil
local after_match = false
local pending_page, pending_frames, pending_tries = nil, 0, 0
local frames_seen = 0
local ctx_ref = nil

-- Our own label text, per game language; English is the fallback (module rule 1).
local LABEL_TEXT = { eng = "Technical Area" }
local LABEL_GROUP = 75          -- group of the game's "Manager's Office" text
local text_dir = nil
local label_id = nil            -- id of our entry once the game has loaded our copy
local served = {}               -- lang -> meta of the copy we served this run
local cap = nil                 -- capture in progress: { lang, total, got, parts, cpk }
local guard_lang = nil          -- lang whose copy we served and that must reach the top menu

local function log_(fmt, ...) log(string.format("MLHOME " .. fmt, ...)) end

local function num(v)
    if v == nil then return nil end
    if type(v) == "number" then return v end
    local t = tostring(v)
    local d = t:match("^(%d+)U?L?L?$")
    if d then return tonumber(d) end
    local h = t:match("0x(%x+)")
    return h and tonumber(h, 16) or nil
end

local function pack_row(ids)
    local parts = {}
    for i = 1, 11 do parts[i] = memory.pack("u32", ids[i] or 0) end
    return table.concat(parts)
end

local function pack_item(item, pair)
    return memory.pack("u32", item.id) .. memory.pack("u16", pair[1]) .. memory.pack("u16", pair[2])
end

-- VirtualProtect under a name of our own, so it cannot clash with other modules' ffi.cdef.
local have_ffi = type(ffi) == "table"
if have_ffi then
    ffi.cdef[[ int MLHOME_VirtualProtect(void *addr, size_t size, uint32_t newp, uint32_t *oldp) __asm__("VirtualProtect"); ]]
end

local function write_ro(addr, bytes)
    local old, tmp = ffi.new("uint32_t[1]"), ffi.new("uint32_t[1]")
    local p = ffi.cast("void *", addr)
    if ffi.C.MLHOME_VirtualProtect(p, #bytes, 0x04, old) == 0 then return false end
    memory.write(addr, bytes)
    ffi.C.MLHOME_VirtualProtect(p, #bytes, old[0], tmp)
    return memory.read(addr, #bytes) == bytes
end

-- Every byte we may touch must be the stock value, or we leave the game alone.
local function check_stock()
    if memory.read(BASE, 2) ~= "MZ" then return "no MZ at 0x140000000" end
    if memory.read(BASE + 0x26AE088, 10) ~= "skipmatch\0" then return "word at 0x26AE088 differs" end
    for i, ids in ipairs(STOCK_ROWS) do
        if memory.read(BASE + ROWS_AT + 44 * (i - 1), 44) ~= pack_row(ids) then
            return "club menu row " .. (i - 1) .. " differs (another menu mod?)"
        end
    end
    for _, item in ipairs(ITEMS) do
        if memory.read(BASE + item.at, 8) ~= pack_item(item, item.stock) then
            return string.format("item %d differs", item.id)
        end
    end
    return nil
end

local function plan(s)
    if s.layout == "game" then
        return STOCK_ROWS, false
    end
    local rows = {}
    for i, r in ipairs(STOCK_ROWS) do rows[i] = r end
    local root = (s.layout == "lobby") and {1, 2, 5, 7, 8} or {1, 2, 3, 4, 5, 7, 8}
    if s.uncovered == "hide" then
        local r = {}
        for _, id in ipairs(root) do if id ~= 7 then r[#r + 1] = id end end
        root = r
    end
    rows[1] = root
    if s.layout == "lobby" then
        rows[2] = {2, 9, 11, 10, 16, 12, 13, 14, 15, 18, 39}   -- Matchday: match items, Game Plan, Schedule
    end
    rows[3] = {3, 18}                                          -- Team Management: Game Plan
    rows[4] = {4, 39}                                          -- My Team Info: Schedule
    rows[5] = {5, 106}                                         -- Technical Area item
    rows[6] = {7, 23, 25, 90, 88, 89, 66}                      -- More: squad numbers, national teams, titles, rankings, team data
    rows[7] = {8, 64, 65, 67}                                  -- System: save, auto-save, general settings
    return rows, true
end

local function apply()
    if not enabled then return end
    local rows, ours = plan(settings)
    for i, ids in ipairs(rows) do
        local addr = BASE + ROWS_AT + 44 * (i - 1)
        local want = pack_row(ids)
        if memory.read(addr, 44) ~= want and not write_ro(addr, want) then
            log_("write failed on row %d, putting the stock menu back", i - 1)
            for j, sids in ipairs(STOCK_ROWS) do write_ro(BASE + ROWS_AT + 44 * (j - 1), pack_row(sids)) end
            for _, item in ipairs(ITEMS) do write_ro(BASE + item.at, pack_item(item, item.stock)) end
            enabled = false
            return
        end
    end
    for _, item in ipairs(ITEMS) do
        local pair = ours and item.ours or item.stock
        if item.id == 106 and label_id then pair = { label_id, LABEL_GROUP } end
        local want = pack_item(item, pair)
        if memory.read(BASE + item.at, 8) ~= want then write_ro(BASE + item.at, want) end
    end
    applied = settings.layout .. "/" .. settings.uncovered
    log_("menu set: layout=%s uncovered=%s (shows on the next home screen load)", settings.layout, settings.uncovered)
end

-- Settings file: key=value lines.
local function save_settings()
    local f = io.open(settings_path, "w")
    if not f then log_("cannot write %s", settings_path) return end
    for _, k in ipairs({"layout", "auto_open", "wheel", "theme", "uncovered"}) do
        f:write(k, "=", tostring(settings[k]), "\n")
    end
    f:close()
end

local function set_one(k, v)
    if k == "wheel" then
        if v == true or v == "true" then settings.wheel = true return true end
        if v == false or v == "false" then settings.wheel = false return true end
    elseif ALLOWED[k] and ALLOWED[k][v] then
        settings[k] = v
        return true
    end
    log_("ignored setting %s=%s", tostring(k), tostring(v))
    return false
end

local function load_settings()
    for k, v in pairs(DEFAULTS) do settings[k] = v end
    local f = io.open(settings_path, "r")
    if not f then return end
    for line in f:lines() do
        local k, v = line:match("^%s*([%w_]+)%s*=%s*([%w_]+)%s*$")
        if k then set_one(k, v) end
    end
    f:close()
end

-- Theme for the game's own colours, applied once at start-up (UIColors runs before us).
local function apply_theme_at_start()
    local name = settings.theme
    local t = GAME_THEMES[name]
    if not t then return end                        -- "dazn": UIColors' own colours stay
    local c = ctx_ref and ctx_ref.ui_colors
    if not (c and type(c.ui_exe_colors_map) == "table" and type(c.patch_memory) == "function"
            and ctx_ref.ui_colors_exe and ctx_ref.ui_colors_exe.addr) then
        log_("theme %s: UIColors not loaded or found no colour table, game colours stay as they are", name)
        return
    end
    local map, changed = {}, 0
    for i, v in pairs(c.ui_exe_colors_map) do map[i] = { v[1] } end
    for group, ids in pairs(GAME_GROUPS) do
        for _, i in ipairs(ids) do
            if map[i] then map[i] = { t[group] }; changed = changed + 1 end
        end
    end
    c.ui_exe_colors_map = map
    local ok, err = c.patch_memory(ctx_ref)
    if ok then
        log_("theme %s: UIColors wrote the game colours (%d entries changed from DAZN)", name, changed)
    else
        log_("theme %s: UIColors refused (%s), game colours stay as they are", name, tostring(err))
    end
end

local function copy(t)
    local c = {}
    for k, v in pairs(t) do c[k] = v end
    return c
end

-- The game's text file ------------------------------------------------------------------

local function u32s(str, pos) return num(memory.unpack("u32", str:sub(pos, pos + 3))) end
local function u16s(str, pos) return num(memory.unpack("u16", str:sub(pos, pos + 1))) end

local function utf8_len(str)
    local n = 0
    for i = 1, #str do
        local b = str:byte(i)
        if b < 0x80 or b >= 0xC0 then n = n + 1 end
    end
    return n
end

-- Adds one entry to the group with this code. Layout (all little endian): u32 group count, then
-- 12-byte entries (name offset, block offset, block size); a block is u32 count, u32 code, then
-- 12-byte records (u32 id, u16 bytes incl. the 0, u16 characters, u32 text offset from the block),
-- then the texts. The new block goes at the end of the file; the old one is left unused.
local function add_entry(raw, code, text)
    local n = u32s(raw, 1)
    for i = 0, n - 1 do
        local e = 5 + 12 * i
        local bo, bs = u32s(raw, e + 4), u32s(raw, e + 8)
        if bo and bs and bo + 8 <= #raw and bo + bs <= #raw and u32s(raw, bo + 5) == code then
            local cnt = u32s(raw, bo + 1)
            if 8 + 12 * cnt > bs then return nil, "bad block" end
            local recs, last = {}, -1
            for k = 0, cnt - 1 do
                local r = bo + 9 + 12 * k
                local id, sz, ln, off = u32s(raw, r), u16s(raw, r + 4), u16s(raw, r + 6), u32s(raw, r + 8)
                recs[#recs + 1] = memory.pack("u32", id) .. memory.pack("u16", sz) .. memory.pack("u16", ln) .. memory.pack("u32", off + 12)
                last = id
            end
            local texts = raw:sub(bo + 9 + 12 * cnt, bo + bs)
            local t = text .. "\0"
            local new_id = last + 1
            recs[#recs + 1] = memory.pack("u32", new_id) .. memory.pack("u16", #t) .. memory.pack("u16", utf8_len(text))
                .. memory.pack("u32", 8 + 12 * (cnt + 1) + #texts)
            local block = memory.pack("u32", cnt + 1) .. memory.pack("u32", code) .. table.concat(recs) .. texts .. t
            local pad = (16 - #raw % 16) % 16
            local at = #raw + pad
            local out = raw:sub(1, e + 3) .. memory.pack("u32", at) .. memory.pack("u32", #block) .. raw:sub(e + 12)
                .. string.rep("\0", pad) .. block
            return out, new_id
        end
    end
    return nil, "group not found"
end

local function file_size(path)
    local f = io.open(path, "rb")
    if not f then return -1 end
    local size = f:seek("end")
    f:close()
    return size or -1
end

local function read_meta(lang)
    local f = io.open(text_dir .. lang .. ".meta", "r")
    if not f then return nil end
    local t = {}
    for line in f:lines() do
        local k, v = line:match("^([%w_]+)=(.*)$")
        if k then t[k] = v end
    end
    f:close()
    return t
end

local function write_meta(lang, t)
    local f = io.open(text_dir .. lang .. ".meta", "w")
    if not f then return end
    for _, k in ipairs({"id", "cpk", "cpk_size", "total", "state"}) do f:write(k, "=", tostring(t[k] or ""), "\n") end
    f:close()
end

local function build_copy(lang, whole, cpk)
    local raw, err = zlib.unpack(whole)
    if not raw or #raw <= #whole then log_("text file %s not unpacked (%s)", lang, tostring(err)) return end
    local out, id = add_entry(raw, LABEL_GROUP, LABEL_TEXT[lang] or LABEL_TEXT.eng)
    if not out then log_("text file %s not changed: %s", lang, tostring(id)) return end
    local packed, perr = zlib.pack(out)
    if not packed then log_("text file %s not packed: %s", lang, tostring(perr)) return end
    local f = io.open(text_dir .. lang .. "_all.str", "wb")
    if not f then log_("cannot write %s", text_dir .. lang .. "_all.str") return end
    f:write(packed)
    f:close()
    write_meta(lang, { id = id, cpk = cpk, cpk_size = file_size(cpk), total = #whole, state = "ready" })
    log_("label text ready for %s (entry %d in group %d): shows from the next start", lang, id, LABEL_GROUP)
end

-- the copy we may serve for this language, or nil
local function usable_copy(lang)
    local meta = read_meta(lang)
    if not meta or (meta.state ~= "ready" and meta.state ~= "ok") then return nil end
    local size = file_size(meta.cpk or "")
    if tonumber(meta.cpk_size) ~= size then
        log_("text copy for %s is out of date (%s changed): rebuilding", lang, tostring(meta.cpk))
        meta.state = "stale"
        write_meta(lang, meta)
        return nil
    end
    local f = io.open(text_dir .. lang .. "_all.str", "rb")
    if not f then return nil end
    f:close()
    return meta
end

-- API for Technical Area (ctx.fl27.mlhome).
local api = {}
function api.get_settings() return copy(settings) end
function api.set_settings(t)
    if type(t) ~= "table" then return copy(settings) end
    local before = settings.layout .. "/" .. settings.uncovered
    for k, v in pairs(t) do set_one(k, v) end
    save_settings()
    if settings.layout .. "/" .. settings.uncovered ~= before then apply() end
    if t.theme ~= nil then log_("theme %s chosen: the game's colours change at the next start", settings.theme) end
    return copy(settings)
end
function api.home_active() return home_active end
function api.panel()
    local p = PANELS[settings.layout]
    if not p then return nil end
    return { kind = p.kind or settings.layout, x = p.x, y = p.y, w = p.w, h = p.h }
end
function api.theme()
    local t = copy(THEMES[settings.theme] or THEMES.dazn)
    t.name = settings.theme
    return t
end
function api.status()
    return { version = m.version, enabled = enabled, applied = applied }
end

local function ta()
    local c = ctx_ref
    return c and c.fl27 and c.fl27.ta
end

local function layout_file()
    return enabled and layout_files[settings.layout] or nil
end

-- The layout file's cache key follows the chosen layout, so switching layout during a session
-- makes Sider ask again.
function m.make_key(ctx, filename)
    if type(filename) == "string" and filename:lower():gsub("/", "\\") == LAYOUT then
        return filename .. "#mlhome-" .. (layout_file() and settings.layout or "stock")
    end
    return nil
end

function m.get_filepath(ctx, filename)
    if type(filename) ~= "string" then return nil end
    local name = filename:lower():gsub("/", "\\")
    if name == HOME then
        local path = (enabled and flow_files[settings.layout]) or flow_files.default
        if path then return path end
    end
    if name == LAYOUT and layout_file() then
        log_("serving our home layout file (%s)", settings.layout)
        return layout_file()
    end
    local lang = name:match("^(%a%a%a)\\string\\all%.str$")
    if lang and text_dir then
        local meta = usable_copy(lang)
        if meta then
            served[lang] = meta
            guard_lang = lang
            meta.state = "pending"
            write_meta(lang, meta)
            log_("serving our text copy for %s", lang)
            return text_dir .. lang .. "_all.str"
        end
    end
    return nil
end

function m.data_ready(ctx, filename, data, size, total_size, offset, cpk_filename)
    if type(filename) ~= "string" then return end
    local name = filename:lower():gsub("/", "\\")
    local lang = name:match("^(%a%a%a)\\string\\all%.str$")
    if lang then
        if served[lang] then
            if offset == 0 then
                label_id = tonumber(served[lang].id)
                log_("game loaded our text copy for %s: Technical Area label is entry %s", lang, tostring(label_id))
                apply()
            end
        elseif text_dir then
            if offset == 0 then cap = { lang = lang, total = total_size, got = 0, parts = {}, cpk = cpk_filename } end
            if cap and cap.lang == lang and cap.total == total_size then
                cap.parts[#cap.parts + 1] = memory.read(data, size)
                cap.got = cap.got + size
                if cap.got >= cap.total then
                    local c = cap
                    cap = nil
                    if not usable_copy(lang) then build_copy(lang, table.concat(c.parts), tostring(c.cpk)) end
                end
            end
        end
        return
    end
    if offset ~= 0 then return end
    if name:sub(1, #FLOW) ~= FLOW then return end
    log_("flow %s (after %s)", name:sub(#FLOW + 1), last_flow and last_flow:sub(#FLOW + 1) or "-")
    if guard_lang and name:find("topmenu\\", #FLOW + 1, true) then
        local meta = served[guard_lang]
        meta.state = "ok"
        write_meta(guard_lang, meta)
        log_("text copy for %s passed the start-up check", guard_lang)
        guard_lang = nil
    end
    if name == RETURN and last_flow == HOME then
        -- the return step straight from the home screen: our item was pressed
        pending_page = "office"
        log_("Technical Area item pressed (frames so far: %d)", frames_seen)
        -- ask TA right away, so its wait overlaps the home screen reload
        local t = ta()
        if t and t.request_open then
            local ok = t.request_open("office", "ml_home")
            log_("asking Technical Area to open on office at the press (request_open -> %s)", tostring(ok))
            if ok then pending_page = nil end   -- not accepted yet: asked again when the home screen is back
        end
    end
    if name:find("cmnmatchonlydatacopy", 1, true) or name:find("cmnupdateskipmatch", 1, true) then
        after_match = true
    end
    if name == HOME then
        home_active = true
        pending_frames, pending_tries = 0, 0
        if settings.auto_open == "always" or (settings.auto_open == "after" and after_match) then
            pending_page = pending_page or "office"
        end
        after_match = false
        -- TA 0.80+ opens itself once the home screen is up; older TA: our frame code below
        local t = ta()
        if pending_page and t and t.request_open then
            local ok = t.request_open(pending_page, "ml_home")
            log_("asking Technical Area to open on %s (request_open -> %s)", pending_page, tostring(ok))
            if ok then pending_page = nil end   -- not accepted: the frame code below keeps trying open()
        end
    else
        home_active = false
    end
    last_flow = name
end

function m.frame(ctx)
    frames_seen = frames_seen + 1
    if frames_seen == 1 then log_("display_frame reaches this module") end
    if not pending_page or not home_active then return end   -- a press waits for the home screen to come back
    pending_frames = pending_frames + 1
    if pending_frames < 30 or pending_frames % 30 ~= 0 then return end
    local t = ta()
    pending_tries = pending_tries + 1
    if not (t and t.open and t.is_open) then
        log_("try %d: Technical Area API not found (ctx.fl27.ta)", pending_tries)
        if pending_tries >= 10 then pending_page = nil end
        return
    end
    local was_open = t.is_open()
    local ok = was_open or t.open(pending_page)
    log_("try %d: open(%s) -> %s (was open: %s, open now: %s)", pending_tries, pending_page, tostring(ok), tostring(was_open), tostring(t.is_open()))
    if ok or pending_tries >= 10 then pending_page = nil end
end

function m.init(ctx)
    ctx_ref = ctx
    local dir = ctx.sider_dir or ".\\"
    if dir:sub(-1) ~= "\\" and dir:sub(-1) ~= "/" then dir = dir .. "\\" end
    settings_path = dir .. "content\\fl27-ml-home\\settings.txt"
    for _, name in ipairs({"default", "column", "lobby"}) do
        local path = dir .. "content\\fl27-ml-home\\flow\\MLMainManu" .. (name == "default" and "" or "_" .. name) .. ".json"
        local f = io.open(path, "r")
        if f then f:close(); flow_files[name] = path
        else log_("flow file missing (%s)", path) end
    end
    if not flow_files.default then log_("no default flow file: the Technical Area item will not open TA") end
    for _, name in ipairs({"column", "dock", "lobby", "native"}) do
        local path = dir .. "content\\fl27-ml-home\\layout\\" .. name .. ".bin"
        local lf = io.open(path, "rb")
        if lf then lf:close(); layout_files[name] = path
        else log_("layout file missing (%s): layout %s keeps the game's page", path, name) end
    end
    load_settings()
    text_dir = dir .. "content\\fl27-ml-home\\text\\"
    if fs and fs.make_dirs then fs.make_dirs(text_dir) end
    for _, lang in ipairs({"eng","fra","ger","ita","spa","por","bra","mex","nld","swe","tur","rus","gre","ara","jpn","kor","chi","zha"}) do
        local meta = read_meta(lang)
        if meta and meta.state == "pending" then
            meta.state = "off"
            write_meta(lang, meta)
            log_("boot guard: the last start with our %s text copy did not reach the top menu; copy switched off", lang)
        end
    end
    local why
    if have_ffi then why = check_stock() else why = "ffi not available (set luajit.ext.enabled = 1 in sider.ini)" end
    if why then
        log_("menu changes OFF: %s. The game's own menu stays.", why)
    else
        enabled = true
        apply()
    end
    apply_theme_at_start()
    ctx.fl27 = ctx.fl27 or {}
    ctx.fl27.mlhome = api
    ctx.register("livecpk_make_key", m.make_key)
    ctx.register("livecpk_get_filepath", m.get_filepath)
    ctx.register("livecpk_data_ready", m.data_ready)
    ctx.register("display_frame", m.frame)
    log_("%s loaded: layout=%s auto_open=%s theme=%s uncovered=%s, menu changes %s, own layout file %s",
        m.version, settings.layout, settings.auto_open, settings.theme, settings.uncovered, enabled and "on" or "off",
        layout_file() and "on" or "off")
    return m
end

m.add_entry = add_entry   -- exposed for offline tests
return m

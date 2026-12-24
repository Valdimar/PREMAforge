--[[
ui.lua: PREMAforge's windows, drawn with nui (libs/_premaforge.dll) in the game's own window frames,
fonts, gauges and item icons.

  local ui = require('ui')
  ui.init{say = say}                       -- once, at load
  local win = ui.window{id = 1, z = 10, title = 'PREMAforge', pos = settings.window.pos,
                        on_click = function(action) ... end, on_move = function(x, y) ... end}
  local d = ui.doc{width = 360}            -- nil width = as wide as the content
  d:header('\\cs(255,205,110)2 weapons\\cr', {{label = 'Atma', on = true, action = 'atma'}}, 'min')
  d:heading('Chloris', {200, 170, 255}, 16)
  d:line('\\cs(110,220,110)13 / 50\\cr', {action = {...}})
  win:render(d)
  win:show(true)

Text is given in Windower's text-box markup (\cs(r,g,b) ... \cr), so the same strings work in the
fallback below. Runs of two or more spaces in a line snap the text after them to a column, which
keeps the old fixed-width tables lined up in the game's proportional font.

nui only draws. Clicks, hovering and dragging are handled here: every window keeps a list of hit
boxes, and the mouse handler finds the one under the cursor.

When the DLL is missing, or nui can't hook this client (a game patch it doesn't know yet), every
window falls back to a plain Windower text box with the same lines, so the addon keeps working.
]]

local texts = require('texts')

local ui = {
    mode = 'off',      -- off | waiting (DLL loaded, hook not found yet) | nui | fallback
    why = '',          -- why it's in fallback mode, for //pf ui
    line_h = 17,       -- pixels per line of body text: the game font's 16 px cell plus 1 px between lines
    font = 'Consolas', -- fallback text boxes
    size = 10,
    hidden = false,    -- every window off (zoning, cutscenes)
    scale = 'ui',      -- 'ui': the game's own UI size | 'one': 1:1 screen pixels | a number
    f = 1,             -- one of our units in screen pixels (what scale works out to)
}

local fmt, concat, floor, max, min = string.format, table.concat, math.floor, math.max, math.min

-------------------------------------------------------------------------------
-- The DLL
-------------------------------------------------------------------------------
local nui            -- the module table, once loaded
local widths         -- body font advances, ASCII 0x20..0x7F (96)
local title_m        -- the serif's glyphs {w, h, top}, ASCII 0x20..0x7E (95)
local wtitle_m       -- the window title font's advances, ASCII 0x20..0x7E (95)
local cell_w = 7     -- one column of an old fixed-width table, in pixels
local say = function() end
local on_mode = function() end
local start_at, give_up_at, retry_note = 0, 0, false
local style_clock, style_now = 0, nil

-- Pixels of body text
local function tw(s)
    if not widths then return #s * 7 end
    local w = 0
    for i = 1, #s do
        local b = s:byte(i)
        w = w + (widths[(b >= 0x20 and b < 0x80) and (b - 0x1F) or 32] or 7)
    end
    return w
end
ui.width = tw

-- Pixels of serif text at cap height px
local function hw(s, px)
    if not title_m or not title_m[46] or (title_m[46][2] or 0) <= 0 then return tw(s) end
    local k = px / title_m[46][2]          -- 'M' is 0x4D, index 46
    local w = 0
    for i = 1, #s do
        local b = s:byte(i)
        if b == 32 then w = w + 4 * k
        else
            local g = title_m[(b >= 0x20 and b < 0x7F) and (b - 0x1F) or 32]
            -- the glyph's own width plus a pixel between letters, so the text after a serif
            -- name (a card's "Lv85") never runs into it
            w = w + (((g and g[1]) or 6) + 1) * k
        end
    end
    return w
end

-- Drop what a layer line can't carry: tabs and newlines split commands, and the font is ASCII only
local function clean(s)
    return (tostring(s or ''):gsub('[\t\r\n]', ' '):gsub('[\128-\255]', '?'))
end

-- {r, g, b[, a]} -> 'RRGGBBAA'
local function hex(c, a)
    return fmt('%02X%02X%02X%02X', c[1] or 255, c[2] or 255, c[3] or 255, a or c[4] or 255)
end
ui.hex = hex

local function px(n) return fmt('%d', floor(n + 0.5)) end

local redraw_all
-- The game window's size in pixels (Windower's mouse coordinates are in these)
local function screen_px()
    local ws = windower.get_windower_settings() or {}
    local w, h = ws.x_res or ws.ui_x_res or 1920, ws.y_res or ws.ui_y_res or 1080
    if w < 320 or h < 240 then w, h = 1920, 1080 end
    return w, h
end

-- The screen in our units (window positions, centring)
function ui.screen()
    local w, h = screen_px()
    return floor(w / ui.f), floor(h / ui.f)
end

-- Work out the scale and hand it to nui: everything is drawn f times bigger, and the mouse is
-- divided by f. 'ui' matches the game's own windows (its UI resolution, e.g. 1920 wide on a 4K
-- screen gives f = 2), when nui has found it.
local function apply_scale()
    if not nui then return end
    local w, h = screen_px()
    local f = tonumber((tostring(ui.scale):gsub('x$', ''))) or 1   -- 'one' and '1x' are 1
    if ui.scale == 'ui' then
        local ok, st = pcall(nui.status)
        if ok and type(st) == 'table' and st.ui_found and (st.ui_w or 0) > 0 then
            f = w / st.ui_w
        else
            local ws = windower.get_windower_settings() or {}
            if (ws.ui_x_res or 0) > 0 then f = w / ws.ui_x_res end
        end
    end
    if not (f >= 0.25 and f <= 4) then f = 1 end
    ui.f = f
    nui.screen(w, h, true, f)
end

-- //pf scale: 'ui', 'one' or a number. Window spots are kept in our units (screen px / f), so a new
-- f would move every window (x2 sends a window near the right edge off the screen). With keep_spot
-- (6.3; the command) every saved spot ui.spots() lists is converted so each window stays where it
-- is on the screen, only bigger or smaller.
function ui.set_scale(v, keep_spot)
    local old = ui.f
    ui.scale = v
    apply_scale()
    local k = old / ui.f
    if keep_spot and k ~= 1 and ui.spots then
        local seen = {}
        for _, p in ipairs(ui.spots()) do
            local x, y = tonumber(p.x), tonumber(p.y)
            if not seen[p] and x and y and not (x == -1 and y == -1) then
                p.x, p.y = floor(x * k + 0.5), floor(y * k + 0.5)
            end
            seen[p] = true
        end
    end
    for _, w in ipairs(ui.windows or {}) do
        if w.pos and not w.center then w:move(w.pos.x, w.pos.y) end
        w:send()
    end
end

local function set_mode(m, why)
    if ui.mode == m then return end
    ui.mode, ui.why = m, why or ui.why
    on_mode(m)          -- the addon draws its windows again
    redraw_all()        -- and anything it didn't is moved over as it was
end

-- Ask nui to start; called again from the frame loop until it works or gives up for good
local function try_start()
    local ok, msg, retry = nui.start()
    if ok then
        local m = nui.metrics()
        if m and m.moji then
            widths, title_m = m.moji, (m.title_font ~= false) and m.title or nil
            wtitle_m = m.wtitle
            -- one column = the average letter and digit
            local sum, n = 0, 0
            for b = 0x30, 0x7A do
                local c = string.char(b)
                if c:match('%w') then sum, n = sum + (widths[b - 0x1F] or 7), n + 1 end
            end
            if n > 0 then cell_w = max(5, floor(sum / n + 0.5)) end
        end
        style_now = nui.wtread()
        if style_now then nui.wintype(style_now) end
        apply_scale()        -- now nui knows the game's UI size
        set_mode('nui')
        return
    end
    if retry then
        start_at = os.clock() + max(0.5, (tonumber(retry) or 1000) / 1000)
        if os.clock() > give_up_at then
            -- Still no hook after a while: use text boxes now, and keep trying in the background
            if not retry_note then
                retry_note = true
                say('nui has not found the game\'s renderer yet (' .. tostring(msg) .. '); using plain text windows until it does')
            end
            set_mode('fallback', tostring(msg))
            start_at = os.clock() + 5
        end
        return
    end
    -- Final: a client nui can't hook. Text boxes from here on.
    say('nui can\'t draw on this client: ' .. tostring(msg) .. '. Using plain text windows (//pf ui for details)')
    start_at = math.huge
    set_mode('fallback', tostring(msg))
end

-- Load the DLL and start. opts.say: chat function; opts.on_mode(mode): redraw everything
function ui.init(opts)
    opts = opts or {}
    say = opts.say or say
    on_mode = opts.on_mode or on_mode
    ui.font, ui.size = opts.font or ui.font, opts.size or ui.size
    if opts.line_h then ui.line_h = opts.line_h end
    if opts.scale then ui.scale = opts.scale end
    if opts.force_fallback then
        set_mode('fallback', 'turned off with //pf ui text')
        return
    end
    local path = windower.addon_path:gsub('\\', '/')
    package.cpath = path .. 'libs/?.dll;' .. package.cpath
    local ok, mod = pcall(require, '_premaforge')
    if not ok or type(mod) ~= 'table' then
        say('libs/_premaforge.dll is missing or won\'t load, so the windows are plain text. Download it again from the PREMAforge GitHub page (it\'s in libs/), or see the README.')
        set_mode('fallback', 'no DLL: ' .. tostring(mod))
        return
    end
    nui = mod
    apply_scale()
    ui.mode = 'waiting'
    give_up_at = os.clock() + 20
    try_start()
end

-- Every frame: keep trying to start, and follow the game's window style
function ui.tick()
    if nui and ui.mode ~= 'nui' and os.clock() >= start_at then try_start() end
    if ui.mode == 'nui' and os.clock() - style_clock > 2 then
        style_clock = os.clock()
        local s = nui.wtread()
        if s and s ~= style_now then style_now = s; nui.wintype(s) end
    end
end

-- For //pf ui
function ui.status()
    local L = {('mode %s%s'):format(ui.mode, ui.why ~= '' and (' (' .. ui.why .. ')') or '')}
    if nui then
        local ok, s = pcall(nui.status)
        if ok and type(s) == 'table' then
            L[#L + 1] = ('nui %s: hook %s, %s'):format(tostring(nui.version and nui.version() or '?'),
                tostring(s.hook_state or s.hook), tostring(s.describe or s.message or ''))
            L[#L + 1] = ('drawing %s, %s quads in %s batches, last draw %s us, window style %s')
                :format(tostring(s.drawing), tostring(s.quads), tostring(s.batches), tostring(s.last_us), tostring(style_now))
            local sw, sh = screen_px()
            L[#L + 1] = ('screen %dx%d, game UI %s, scale %s = x%.2f'):format(sw, sh,
                s.ui_found and ((s.ui_w or 0) .. 'x' .. (s.ui_h or 0)) or 'not found', tostring(ui.scale), ui.f)
        end
    end
    return L
end

-------------------------------------------------------------------------------
-- Markup: Windower's \cs(r,g,b) ... \cr colour codes
-------------------------------------------------------------------------------
local DEFAULT = {230, 230, 230}

-- A markup string as a list of {text, colour}
local function parse(m)
    local out, i, cur = {}, 1, DEFAULT
    m = tostring(m or '')
    while i <= #m do
        local s1, e1, r, g, b = m:find('\\cs%((%d+),%s*(%d+),%s*(%d+)%)', i)
        local s2, e2 = m:find('\\cr', i, true)
        local s, e, c
        if s1 and (not s2 or s1 < s2) then s, e, c = s1, e1, {tonumber(r), tonumber(g), tonumber(b)}
        elseif s2 then s, e, c = s2, e2, DEFAULT end
        if not s then out[#out + 1] = {m:sub(i), cur}; break end
        if s > i then out[#out + 1] = {m:sub(i, s - 1), cur} end
        cur, i = c, e + 1
    end
    return out
end
ui.parse = parse

-- The text of a markup string without its codes
local function strip(m)
    return (tostring(m or ''):gsub('\\cs%(%d+,%s*%d+,%s*%d+%)', ''):gsub('\\cr', ''))
end
ui.strip = strip

-- Lay a markup line out from x: returns pieces {x, text, colour} and the right edge.
-- Text after two or more spaces starts at its column (cell_w pixels per character), or just
-- after the text before it if that's further right.
local function lay(m, x0)
    local pieces, col, cur_x = {}, 0, x0
    local chunk_open, spaces = false, 0
    local SP = widths and widths[1] or 4
    for _, span in ipairs(parse(m)) do
        local text, c = clean(span[1]), span[2]
        local i = 1
        while i <= #text do
            local a, b = text:find(' +', i)
            local word_end = a and a - 1 or #text
            if word_end >= i then
                local word = text:sub(i, word_end)
                if not chunk_open or spaces >= 2 then
                    -- a new column: at its grid position, or after what's already there
                    local gx = x0 + col * cell_w
                    cur_x = (cur_x > x0) and max(gx, cur_x + SP) or max(gx, cur_x)
                    chunk_open = true
                elseif spaces > 0 then
                    -- one space inside a run of text: same colour joins the piece before
                    local last = pieces[#pieces]
                    if last and last[3] == c then
                        last[2] = last[2] .. string.rep(' ', spaces) .. word
                        cur_x = cur_x + SP * spaces + tw(word)
                        col, spaces = col + #word, 0
                        word = nil
                    else
                        cur_x = cur_x + SP * spaces
                    end
                end
                if word then
                    local last = pieces[#pieces]
                    if last and last[3] == c and spaces == 0 and chunk_open and last[1] + tw(last[2]) == cur_x then
                        last[2] = last[2] .. word        -- a colour change back mid-word
                    else
                        pieces[#pieces + 1] = {cur_x, word, c}
                    end
                    cur_x = cur_x + tw(word)
                    col = col + #word
                    spaces = 0
                end
            end
            if a and a <= #text then
                local n = b - a + 1
                spaces, col = spaces + n, col + n
                i = b + 1
            else
                i = #text + 1
            end
        end
    end
    return pieces, cur_x
end

-------------------------------------------------------------------------------
-- Docs: a window's content, row by row, laid out in pixels
-------------------------------------------------------------------------------
local Doc = {}
Doc.__index = Doc

-- opts.width: fixed content width in pixels (nil: as wide as the content); opts.pad: margin
function ui.doc(opts)
    opts = opts or {}
    return setmetatable({
        rows = {}, boxes = {}, y = 0, indent = 0, fixed = opts.width, pad = opts.pad or 9,
        top = opts.top, bottom = opts.bottom or 7, plain = {}, plain_rows = {}, minw = opts.minw or 0,
    }, Doc)
end

-- A row of items. Items, left to right (align = 'right' ones from the right edge):
--   {m = markup}                       text; {w = n} reserves at least n pixels for it
--   {icon = item_id, size = 16, grey}  an item icon
--   {gauge = 0..1, w = 80, c = {r,g,b}} a gauge
--   {h = text, c = {r,g,b}, px = 14}   serif text (cap height px)
--   {mark = {r,g,b}, size = 8}         a small square
--   {button = label, on = bool, action = a}
--   {at = n}                           move to n pixels from the row's start
-- opts: action (clicked), hover (highlight under the mouse), h (height), plain (fallback text)
--       button_only (only the buttons click in nui; action is for the text-box line)
function Doc:row(items, opts)
    opts = opts or {}
    -- Never shorter than one line of text, so lines can't run into each other
    local h = max(opts.h or 0, ui.line_h)
    for _, it in ipairs(items) do
        if it.icon then h = max(h, (it.size or 16) + 1) end
        if it.h then h = max(h, math.ceil((it.px or 14) * 1.45)) end   -- caps, accents and descenders
        if it.button then h = max(h, it.bh or (ui.line_h + 2)) end
    end
    -- button_only: in game windows only the row's buttons are clickable; the text-box version
    -- (no buttons) still clicks the whole line
    local bo = opts.button_only
    local r = {items = items, y = self.y, h = h, indent = self.indent, action = (not bo) and opts.action or nil,
               hover = (not bo) and opts.hover or nil}
    self.rows[#self.rows + 1] = r
    self.y = self.y + h + (opts.after or 0)
    -- the fallback's line
    local p = opts.plain
    if p == nil then
        local parts = {}
        for _, it in ipairs(items) do
            if it.m then parts[#parts + 1] = it.m
            elseif it.h then parts[#parts + 1] = '\\cs(' .. concat(it.c or DEFAULT, ',', 1, 3) .. ')' .. it.h .. '\\cr'
            elseif it.gauge then
                local n = floor(max(0, min(1, it.gauge)) * 10 + 0.5)
                parts[#parts + 1] = '[' .. string.rep('#', n) .. string.rep('-', 10 - n) .. ']'
            elseif it.button then parts[#parts + 1] = '[' .. it.button .. ']'
            end
        end
        p = concat(parts, ' ')
    end
    if p ~= false then
        self.plain[#self.plain + 1] = string.rep(' ', floor(self.indent / 8)) .. p
        self.plain_rows[#self.plain] = opts.action
    end
    return r
end

-- A line only the text-box version shows (clickable there with action)
function Doc:plain_line(m, action)
    self.plain[#self.plain + 1] = m
    self.plain_rows[#self.plain] = action
end

-- One line of markup
function Doc:line(m, opts)
    opts = opts or {}
    return self:row({{m = m}}, opts)
end

-- Serif heading, with optional markup after it
function Doc:heading(text, c, size, tail, opts)
    local items = {{h = text, c = c, px = size or 14}}
    if tail then items[#items + 1] = {m = tail} end
    return self:row(items, opts)
end

-- Empty space
function Doc:gap(n)
    self.y = self.y + (n or 4)
    if (n or 4) >= 4 and self.plain[#self.plain] ~= '' then self.plain[#self.plain + 1] = '' end
end

-- A boxed area: everything drawn until box_end sits inside a bordered panel
function Doc:box_begin(border, fill)
    self.open_box = {y0 = self.y, indent = self.indent, border = border or {110, 200, 245}, fill = fill or {22, 34, 46, 200}}
    self.y = self.y + 4
    self.indent = self.indent + 7
end
function Doc:box_end()
    local b = self.open_box
    if not b then return end
    self.y = self.y + 4
    b.y1 = self.y
    self.indent = b.indent
    self.boxes[#self.boxes + 1] = b
    self.open_box = nil
end

-- The header row: markup on the left, buttons on the right. Only the buttons click (the rest
-- is for dragging); `action` is what clicking the text-box version's header line does.
function Doc:header(left, buttons, action)
    local items = {{m = left}}
    for _, b in ipairs(buttons) do
        items[#items + 1] = {button = b.label, on = b.on, action = b.action, align = 'right', w = b.w, bh = b.bh, pair = b.pair}
    end
    return self:row(items, {action = action, after = 2, button_only = true})
end

-- Measure an item's width (markup items are laid out when drawn)
local function item_w(it)
    if it.m then local _, r = lay(it.m, 0); return max(r, it.w or 0) end
    if it.icon then return (it.size or 16) end
    if it.gauge then return it.w or 80 end
    if it.h then return max(math.ceil(hw(clean(it.h), it.px or 14)) + 4, it.w or 0) end
    if it.mark then return it.size or 8 end
    -- pair: the button can show either of two labels (- / +) and is as wide as the wider one, plus
    -- 14, as Nexus draws its - / + (7.4); w: a fixed width
    if it.button then
        local bw = tw(clean(it.button))
        if it.pair then for _, l in ipairs(it.pair) do bw = max(bw, tw(l)) end end
        return max(bw + 14, it.w or 0)
    end
    return 0
end

-- Turn the rows into layer commands (local coordinates, 0,0 = the window's top left).
-- Returns the commands, the width and height, and the hit boxes.
function Doc:build(has_title)
    -- the frame's title hangs down from its top edge on the right, over where the header's
    -- buttons are, so a titled window starts its first row below it
    local pad, top = self.pad, self.top or (has_title and 12 or 7)
    -- Content width: the widest row, and never less than the fixed width. A fixed-width
    -- window grows when a row's text wouldn't fit, rather than letting text overlap.
    local cw = self.fixed or 0
    for _, r in ipairs(self.rows) do
        local w = r.indent
        for _, it in ipairs(r.items) do
            if it.at and it.align ~= 'right' then w = max(w, r.indent + it.at) end
            w = w + item_w(it) + 6
        end
        cw = max(cw, w - 6)
    end
    cw = max(cw, self.minw)
    local W, H = cw + pad * 2, self.y + top + self.bottom
    local out, hits = {}, {}
    local function add(...) out[#out + 1] = concat({...}, '\t') end

    -- Boxes first, so text sits on them
    for _, b in ipairs(self.boxes) do
        local x0, y0, x1, y1 = pad + b.indent - 2, top + b.y0, pad + cw + 2, top + b.y1
        add('R', px(x0), px(y0), px(x1), px(y1), hex(b.border, 200))
        add('R', px(x0 + 1), px(y0 + 1), px(x1 - 1), px(y1 - 1), hex(b.fill))
    end

    for _, r in ipairs(self.rows) do
        local x, y, h = pad + r.indent, top + r.y, r.h
        if r.action then
            hits[#hits + 1] = {x0 = pad - 4, y0 = y, x1 = pad + cw + 4, y1 = y + h, action = r.action, hover = r.hover}
        end
        -- right-aligned items, from the right edge leftwards
        local right = pad + cw
        local placed = {}
        for i = #r.items, 1, -1 do
            local it = r.items[i]
            if it.align == 'right' then
                local w = item_w(it)
                right = right - w
                placed[i] = right
                right = right - 4
            end
        end
        local cx = x
        for i, it in ipairs(r.items) do
            -- a column starts at its place, or after the text before it if that runs long
            if it.at and not placed[i] then cx = max(cx, x + it.at) end
            local ix = placed[i] or cx
            local w = item_w(it)
            local mid = y + floor((h - ui.line_h) / 2)
            if it.m then
                local pieces = lay(it.m, ix)
                for _, p in ipairs(pieces) do add('T', px(p[1]), px(mid), hex(p[3]), p[2]) end
            elseif it.icon then
                local s = it.size or 16
                add('I', px(ix), px(y + floor((h - s) / 2)), px(s), fmt('%d', it.icon), 'FFFFFFFF', it.grey and '2' or '0')
            elseif it.gauge then
                local gh = it.gh or 7
                add('G', px(ix), px(y + floor((h - gh) / 2)), px(w), px(gh), fmt('%.4f', max(0, min(1, it.gauge))), hex(it.c or DEFAULT))
            elseif it.h then
                local s = it.px or 14
                if title_m then
                    -- y is the top of the capitals; the glyphs run about 0.35 x px below the baseline
                    add('H', px(ix), px(y + floor((h - s * 1.35) / 2 + 0.5)), fmt('%g', s), hex(it.c or DEFAULT), clean(it.h))
                else
                    add('T', px(ix), px(mid), hex(it.c or DEFAULT), clean(it.h))
                end
            elseif it.mark then
                local s = it.size or 8
                local my = y + floor((h - s) / 2)
                add('R', px(ix), px(my), px(ix + s), px(my + s), hex(it.mark))
            elseif it.button then
                -- bh: a fixed height, centred in the row (the + / - buttons are all one size,
                -- whatever row they're on); otherwise the row's height
                local by0, by1 = y + 1, y + h - 1
                if it.bh then by0 = y + floor((h - it.bh) / 2); by1 = by0 + it.bh end
                add('R', px(ix), px(by0), px(ix + w), px(by1), hex({130, 150, 190}, 210))
                add('R', px(ix + 1), px(by0 + 1), px(ix + w - 1), px(by1 - 1),
                    it.on and '3C8255D0' or '2D374BC8')
                -- (7.4) drawn the way Nexus draws its buttons, so they match across the addons: the
                -- label 7 px in from the left, its top level with the box's top
                local lx, ty = ix + 7, by0
                add('T', px(lx), px(ty), it.on and 'F0F0F0FF' or 'B4BCC8FF', clean(it.button))
                if it.action then
                    hits[#hits + 1] = {x0 = ix, y0 = by0, x1 = ix + w, y1 = by1, action = it.action, button = true, hover = true,
                                       label = clean(it.button), lx = lx, ty = ty, on = it.on}
                end
            end
            if not placed[i] then cx = cx + w + 6 end
        end
    end
    return concat(out, '\n'), W, H, hits
end

-------------------------------------------------------------------------------
-- Windows
-------------------------------------------------------------------------------
local windows = {}   -- every window, for the mouse handler (top first)
ui.windows = windows

local Win = {}
Win.__index = Win

-- opts: id (nui layer 1-16), z (higher on top), title, pos ({x, y}, kept up to date as it's dragged),
-- on_click(action), on_move(x, y), draggable (default true), center ('top' or 'third': placed
-- in the middle of the screen; dragging one, if it's draggable, makes it stay where it's put),
-- focus (the brighter frame)
function ui.window(opts)
    local w = setmetatable({
        id = opts.id, z = opts.z or opts.id, title = opts.title or '', pos = opts.pos or {x = 200, y = 200},
        on_click = opts.on_click, on_move = opts.on_move, draggable = opts.draggable ~= false,
        center = opts.center, focus = opts.focus, shown = false, w = 0, h = 0, hits = {}, hover = nil,
        cmds = '', sent = nil, frameless = opts.frameless, big = opts.big,
    }, Win)
    windows[#windows + 1] = w
    table.sort(windows, function(a, b) return a.z > b.z end)
    return w
end

-- Where the window's top left is now
function Win:xy()
    if self.center then
        local sw, sh
        if ui.mode == 'nui' then
            sw, sh = ui.screen()
        else
            local ws = windower.get_windower_settings()
            sw, sh = ws.ui_x_res or ws.x_res, ws.ui_y_res or ws.y_res
        end
        local y = self.center == 'top' and floor(sh * 0.18) or floor((sh - self.h) / 3)
        return floor((sw - self.w) / 2), y
    end
    return self.pos.x, self.pos.y
end

-- (6.3) Keep a window on the screen: at least 60 x 24 of it showing, so it can be grabbed. A spot
-- saved at another scale or screen size could be past the edge, and the window would just be gone.
function Win:keep_on_screen()
    if self.center or not self.pos or ui.mode ~= 'nui' then return end
    local x, y = tonumber(self.pos.x), tonumber(self.pos.y)
    if not x or not y or (x == -1 and y == -1) then return end
    local sw, sh = ui.screen()
    local nx = max(0, min(x, sw - min(self.w or 60, 60)))
    local ny = max(0, min(y, sh - 24))
    if nx ~= x or ny ~= y then
        self.pos.x, self.pos.y = nx, ny
        if self.on_move then pcall(self.on_move, nx, ny) end
    end
end

-- Send the layer (nui) or the text box (fallback)
function Win:send()
    if self.mode_drawn and self.mode_drawn ~= ui.mode then self:clear() end
    self.mode_drawn = ui.mode
    local visible = self.shown and not ui.hidden
    if ui.mode == 'nui' then
        if not visible then
            if self.sent then nui.layer(self.id); self.sent = nil end
            return
        end
        self:keep_on_screen()
        local parts = {}
        if not self.frameless then
            parts[1] = concat({'W', '0', '0', px(self.w), px(self.h), clean(self.title), self.focus and '1' or '0'}, '\t')
        end
        local hv = self.hover and self.hits[self.hover]
        if hv and hv.hover and not hv.button then
            parts[#parts + 1] = concat({'R', px(hv.x0), px(hv.y0), px(hv.x1), px(hv.y1), '5A78B450'}, '\t')
        end
        parts[#parts + 1] = self.cmds
        -- (7.4) a button under the mouse is drawn again on top with a lighter fill, the way Nexus
        -- shows it (same border, same label colour), so buttons look alike across the addons
        if hv and hv.button then
            parts[#parts + 1] = concat({'R', px(hv.x0 + 1), px(hv.y0 + 1), px(hv.x1 - 1), px(hv.y1 - 1),
                hv.on and '4A9664D0' or '3C4B64D0'}, '\t')
            if hv.label then
                parts[#parts + 1] = concat({'T', px(hv.lx or (hv.x0 + 7)), px(hv.ty), hv.on and 'F0F0F0FF' or 'B4BCC8FF', hv.label}, '\t')
            end
        end
        local text = concat(parts, '\n')
        local x, y = self:xy()
        if text ~= self.sent then
            local n, err = nui.layer(self.id, self.z, text)
            if not n and err then
                self.error = tostring(err)
            end
            self.sent = text
        end
        nui.layer_pos(self.id, x, y)
    elseif ui.mode == 'fallback' then
        local t = self.tbox
        if not t then
            t = texts.new('', {
                pos = {x = self.pos.x, y = self.pos.y},
                bg = {visible = true, alpha = 200, red = 14, green = 18, blue = 26},
                text = {font = ui.font, size = self.big and (ui.size + 8) or ui.size, alpha = 255, red = 230, green = 230, blue = 230,
                        stroke = {width = 1, alpha = 180, red = 0, green = 0, blue = 0}},
                flags = {draggable = self.draggable, bold = self.big},
                padding = 6,
            })
            self.tbox = t
        end
        if not visible then t:hide(); return end
        local lines = {}
        if self.title ~= '' and not self.frameless then lines[1] = '\\cs(255,205,110)' .. clean(self.title):upper() .. '\\cr' end
        self.plain_first = #lines
        for _, l in ipairs(self.plain or {}) do lines[#lines + 1] = l end
        t:text(concat(lines, '\n'))
        if self.center then
            local ew, eh = t:extents()
            self.w, self.h = ew or self.w, eh or self.h
            local x, y = self:xy()
            t:pos(x, y)
        end
        t:show()
    end
end

-- Remove whatever this window has on screen (both kinds)
function Win:clear()
    if nui and self.sent then pcall(nui.layer, self.id); self.sent = nil end
    if self.tbox then self.tbox:hide() end
end

-- New content
-- Pixels of a window title (the frame's title font)
local function title_px(s)
    local w = 0
    for i = 1, #s do
        local b = s:byte(i)
        w = w + ((wtitle_m and wtitle_m[(b >= 0x20 and b < 0x7F) and (b - 0x1F) or 1]) or 9)
    end
    return w
end

ui.title_width = title_px

function Win:render(doc)
    self.cmds, self.w, self.h, self.hits = doc:build(self.title ~= '' and not self.frameless)
    -- nui draws the title right-aligned, 47 pixels in from the right edge: keep it inside the frame
    if ui.mode == 'nui' and self.title ~= '' and not self.frameless then
        self.w = max(self.w, title_px(self.title) + 47 + 14)
    end
    self.plain, self.plain_rows = doc.plain, doc.plain_rows
    if self.hover and not self.hits[self.hover] then self.hover = nil end
    self:send()
end

function Win:show(on)
    if self.shown == on then return end
    self.shown = on
    if not on then self.hover = nil end
    self:send()
end

-- Move it (saved by the caller through on_move)
function Win:move(x, y)
    self.pos.x, self.pos.y = floor(x), floor(y)
    if ui.mode == 'nui' and self.sent then nui.layer_pos(self.id, self.pos.x, self.pos.y)
    elseif self.tbox then self.tbox:pos(self.pos.x, self.pos.y) end
end

-- Is the point over this window (as drawn now)?
function Win:inside(x, y)
    if not self.shown or ui.hidden then return false end
    if ui.mode == 'nui' then
        local wx, wy = self:xy()
        return x >= wx and y >= wy and x <= wx + self.w and y <= wy + self.h
    elseif self.tbox then
        return self.tbox:hover(x, y)
    end
    return false
end

-- The hit box under the point (window-local index), last one added wins (buttons over rows)
function Win:hit_at(x, y)
    if ui.mode == 'nui' then
        local wx, wy = self:xy()
        local lx, ly = x - wx, y - wy
        for i = #self.hits, 1, -1 do
            local h = self.hits[i]
            if lx >= h.x0 and lx <= h.x1 and ly >= h.y0 and ly <= h.y1 then return i, h.action end
        end
    elseif self.tbox and self.plain then
        -- Text box: which line is under the mouse
        local tx, ty = self.tbox:pos()
        local _, eh = self.tbox:extents()
        local n = self.plain_first + #self.plain
        if eh and n > 0 then
            local line = floor((y - ty - 6) / ((eh - 12) / n)) + 1 - self.plain_first
            local a = self.plain_rows and self.plain_rows[line]
            if a then return -line, a end
        end
    end
    return nil
end

redraw_all = function()
    for _, w in ipairs(windows) do w:send() end
end
ui.redraw_all = redraw_all

-- Hide every window (zoning, cutscenes) or bring them back
function ui.set_hidden(on)
    if ui.hidden == on then return end
    ui.hidden = on
    ui.redraw_all()
end

-------------------------------------------------------------------------------
-- The mouse: hover, clicks and drags for every window
-------------------------------------------------------------------------------
local press   -- {win, x, y, wx, wy, hit, action, moved}

windower.register_event('mouse', function(type, x, y)
    if ui.mode ~= 'nui' and ui.mode ~= 'fallback' then return end
    -- the mouse is in screen pixels; nui windows are in our units (screen pixels / f)
    if ui.mode == 'nui' then x, y = x / ui.f, y / ui.f end
    -- 0 move, 1 left down, 2 left up
    if type == 0 then
        if press then
            local w = press.win
            if not press.moved and math.abs(x - press.x) + math.abs(y - press.y) > 3 then press.moved = true end
            if press.moved and w.draggable and not ui.locked and ui.mode == 'nui' then   -- (5.3) //pf lock
                -- a centred window that's dragged stays where it's put from now on
                if w.center then w.center = nil end
                w:move(press.wx + x - press.x, press.wy + y - press.y)
            end
            return ui.mode == 'nui'
        end
        if ui.mode == 'nui' then
            for _, w in ipairs(windows) do
                if w:inside(x, y) then
                    local i = w:hit_at(x, y)
                    if i ~= w.hover then w.hover = i; w:send() end
                    for _, o in ipairs(windows) do
                        if o ~= w and o.hover then o.hover = nil; o:send() end
                    end
                    return
                end
            end
            for _, w in ipairs(windows) do if w.hover then w.hover = nil; w:send() end end
        end
        return
    end
    if type == 1 then
        for _, w in ipairs(windows) do
            if w:inside(x, y) then
                local i, a = w:hit_at(x, y)
                local wx, wy = w:xy()      -- (a centred window's real spot, not its saved one)
                if w.tbox and ui.mode == 'fallback' then wx, wy = w.tbox:pos() end
                press = {win = w, x = x, y = y, wx = wx, wy = wy, hit = i, action = a, moved = false}
                -- text boxes drag themselves; let the event through so they can
                return ui.mode == 'nui' or a ~= nil
            end
        end
        return
    end
    if type == 2 and press then
        local p = press
        press = nil
        local w = p.win
        if ui.mode == 'fallback' and w.tbox then
            local tx, ty = w.tbox:pos()
            if tx ~= p.wx or ty ~= p.wy then
                w.pos.x, w.pos.y = tx, ty
                w.center = nil
                if w.on_move then w.on_move(tx, ty) end
                return
            end
        end
        if p.moved then
            if ui.mode == 'nui' and w.on_move then w.on_move(w.pos.x, w.pos.y) end
        elseif p.action ~= nil and w.on_click then
            local i, a = w:hit_at(x, y)
            if i == p.hit then w.on_click(a) end
        end
        return ui.mode == 'nui' or p.action ~= nil
    end
end)

-- (5.2) for Nexus (nexus_client.lua): the module while it's drawing, and the boxes of the windows on screen
function ui.module() return ui.mode == 'nui' and nui or nil end
function ui.nexus_rects(box)
    local out = {}
    if ui.mode ~= 'nui' or ui.hidden then return out end
    for _, w in ipairs(windows) do
        if w.shown and w.sent and w.w > 0 and w.h > 0 then
            local x, y = w:xy()
            out[#out + 1] = box(x, y, w.w, w.h, ui.f, w.frameless or w.title == '')
        end
    end
    return out
end

-- Leave the hook before anything else unloads (nui asks for this)
windower.register_event('unload', function()
    if nui then pcall(nui.stop) end
    for _, w in ipairs(windows) do if w.tbox then w.tbox:destroy() end end
end)

return ui

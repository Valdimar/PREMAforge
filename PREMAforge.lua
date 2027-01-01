--[[
PREMAforge: a builder for FFXI's ultimate weapons, drawn with nui (github.com/jintawk/nui) in the
game's own window frames, fonts, gauges and item icons.

  Empyrean (14)  the Abyssea NM chains (Lv80-90), Heavy Metal, Rift items, Oboro to 119 III
  Relic (16)     Dynamis Stage 1-3 and Lv75, Trial of the Magians to 99, Oboro to 119 III
  Mythic (20)    the Aht Urhgan quests, Trial of the Magians to 99, Oboro to 119 III
  Ergon (2)      Runje Desaali's four steps, Oboro to 119 III
  Aeonic (16)    Temprix: the Malformed key item, Geas Fete, Fragment and Attestation

Pick the weapons you're building and the window shows the step each one is on (worked out
from the forms of the weapon in your bags) and everything that step needs, counted from
your bags and key items.

  //pf help    (or //premaforge, //prema)

Files:
  PREMAforge.lua       this file: weapon data, tracking, windows' content and commands
  families.lua          every weapon's forms and steps (generated from BG Wiki and Windower's
                        item list)
  ui.lua                drawing (nui), windows, clicks, hover and dragging; text boxes when
                        the DLL is missing or can't hook the game
  libs/_premaforge.dll  nui, built from plugin/ (ships ready-built; plugin/build.bat to build your own)

Lua lets the main chunk have only 200 locals and a function only 60 outside
locals, so some sections sit inside do ... end blocks or their own function,
and the commands are split into three parts.
]]

-- Addon details Windower shows in //lua list, and the chat commands it answers to
_addon.name     = 'PREMAforge'
_addon.author   = 'Valdimar @ Phoenix'
_addon.version  = '10.2'
_addon.commands = {'pf', 'premaforge', 'prema'}

-- Windower libraries: logger (chat helpers), config (XML settings files) and resources
-- (the game's item, key item and zone lists); ui is this addon's windows (ui.lua)
require('logger')
local config = require('config')
local res    = require('resources')
local ui     = require('ui')
-- (5.2) Nexus, the manager for the nui addons, decides which window is drawn on top where two
-- overlap; this tells it where PREMAforge's windows are (nexus_client.lua finds Nexus by itself).
local nexus  = require('nexus_client')
-- extdata (Windower's item-data reader): the Magian trial on a weapon, when it can be read
local extdata = (function() local ok, m = pcall(require, 'extdata') return ok and m or nil end)()

-- First load: bring over PREMAforge's, EmpyForge's or EmpyBuilder's saved spots and other characters'
-- counts (once; each character's own file comes over the first time they log in, in
-- load_character). Returns the addon it came from, or false.
local function import_old(file)
    local mine = windower.addon_path .. 'data/' .. file
    if windower.file_exists(mine) then return false end
    local old, from
    for _, a in ipairs({'PREMA-Forge', 'EmpyForge', 'EmpyBuilder'}) do
        local f = windower.addon_path .. '../' .. a .. '/data/' .. file
        if windower.file_exists(f) then old, from = f, a break end
    end
    if not old then return false end
    local f = io.open(old, 'rb')
    if not f then return false end
    local body = f:read('*a')
    f:close()
    windower.create_dir(windower.addon_path .. 'data')
    local g = io.open(mine, 'wb')
    if not g then return false end
    g:write(body)
    g:close()
    return from
end
import_old('marks.xml')
import_old('shared_counts.xml')

-------------------------------------------------------------------------------
-- Settings
-------------------------------------------------------------------------------
local defaults = {
    window = {
        pos     = {x = 720, y = 120},
        min_pos = {x = -1, y = -1},   -- where the PREMA Forge bar sits (-1: just above the window)
    },
    tall_width   = 360,     -- the tall layout's content width in pixels
    window_scale = 'ui',    -- window size: ui (like the game's windows) | one (1:1 pixels) | '1.5x'
                            -- (always text: a number here would clash with the text default; 5.5)
    scale_moved  = false,   -- (6.2) the old 'scale' has been moved over (once, per character)
    soon_min     = 1,       -- (6.4) minutes before a timed NM's window that the 'soon' alert fires
    line_h       = 17,      -- pixels per line of text (the game font's cell is 16; 16-24)
    text_only    = false,   -- plain text boxes instead of nui (//pf ui text)
    hide_in_cutscene = true,
    -- (8.8) NPCs the windows stay up for while you talk to them (names, or the start of one; //pf keepnpc)
    keep_npc     = 'Gorpa-Masorpa,Delivery Crate,Magian Moogle,Oboro',
    font         = 'Consolas',   -- the plain text boxes' font and size
    size         = 10,
    weapons      = '',      -- old shared list; weapons now live per character in data/<Name>.xml
    goal_override = 0,      -- 0: 50 for Lv80/85, 75 for Lv90; else this for every stage
    compact      = true,    -- hide what's under a step you already have
    only_in_zone = false,   -- only show NMs for the Abyssea zone you're in
    announce     = true,    -- chat line on new key items and on reaching the goal
    red_alerts   = true,    -- RED!!! tags on key items that need a red proc
    minimized    = false,   -- the big window hidden (the PREMA Forge bar's - / + toggles it)
    locked       = false,   -- (5.3) //pf lock: the windows can't be dragged
    rescan       = 60,      -- full bag + key item search every N seconds
    show_in      = 'always', -- where the window appears: always | farm | abyssea
    show_in_v8   = false,   -- the one-time switch to 'always' (0.9) has been done
    folded       = '',      -- tracker sections minimized ("kis:chloris,red")
    open_card    = '',      -- the one card that's open (the others show two lines each)
    empy_buttons = false,   -- //pf empy on: Atma/Procs/Lights buttons outside Abyssea too
    picker_pos   = {x = -1, y = -1},  -- where the picker was dragged to (-1: the middle of the screen)
    near_rate    = 3,       -- seconds between "nearest conflux" checks (0 = off)
    layout       = 'tall',  -- always the cards now (1.4 removed the wide columns)
    sounds       = true,    -- play a sound with alerts
    flash        = true,    -- show alerts big on screen
    alerts = {              -- which events alert
        soon     = true,    -- a timed NM's window opens soon (soon_min minutes before)
        respawn  = true,    -- a timed NM's respawn window opens
        up       = false,   -- a timed NM's window has passed: it should be up
        atma     = true,    -- you target an NM whose Atma you don't have
        weakness = true,    -- the log names your target's weakness
        redproc  = true,    -- a red proc lands
        goal     = true,    -- you reach 50 / 75 of an item
        time     = true,    -- 10 and 5 minutes of Abyssea time left
    },
    atma = {                -- the separate Atma window
        visible = false,
        pos     = {x = 60, y = 520},
    },
    procs = {               -- the separate red proc weapon skill window
        visible = false,
        pos     = {x = 340, y = 60},
    },
    roe = {                 -- //pf roe4: the Peculiar Foes (RoE Quests 4) window
        visible = false,
        page    = 1,
        pos     = {x = 1120, y = 120},   -- right of the main window
    },
    lights = {              -- the separate lights window
        visible = false,
        pos     = {x = 60, y = 60},
    },
    visible      = true,
}
-- (6.5) Every setting is the character's own: data/settings_<Name>.xml, read fresh from the defaults
-- at each login. settings.xml (Windower's shared file with a section per character) let a value
-- missing from its shared section carry over from the last character, and a save to 'all' wiped
-- every character's section. Before you log in the defaults apply and nothing is saved.
local function deep_copy(t)
    if type(t) ~= 'table' then return t end
    local o = {}
    for k, v in pairs(t) do o[k] = deep_copy(v) end
    return o
end
-- Make dst hold exactly src's values, keeping dst's own sub-tables (the windows keep pointers to
-- settings.window.pos and the others, so those tables must stay the same ones)
local function assign(dst, src)
    for k in pairs(dst) do if src[k] == nil then dst[k] = nil end end
    for k, v in pairs(src) do
        if type(v) == 'table' then
            if type(dst[k]) ~= 'table' then dst[k] = {} end
            assign(dst[k], v)
        else
            dst[k] = v
        end
    end
end
local settings = deep_copy(defaults)
ui.settings = settings   -- the live table (the test harness reads it)
local settings_file      -- the logged-in character's file (a config table), nil before login
local function save_settings()
    if not settings_file then return end
    assign(settings_file, settings)
    config.save(settings_file, 'all')
end
-- 5.5: the size used to be 'scale', which held 'ui' or a number. Move it to window_scale, always
-- as text ('1.5x'), once (scale_moved), only a real number, and never over a size already chosen.
function ui.migrate_scale(s)
    local old = s.scale
    s.scale = nil
    if old == nil or s.scale_moved then return end
    local n = tonumber(old)
    if n and s.window_scale == 'ui' then s.window_scale = ('%gx'):format(n) end
    s.scale_moved = true
end
local function load_settings_for(name)
    if not name or name == '' then return end
    local path = 'data/settings_' .. name .. '.xml'
    local had = windower.file_exists(windower.addon_path .. path)
    local t = config.load(path, deep_copy(defaults))
    if not had and windower.file_exists(windower.addon_path .. 'data/settings.xml') then
        -- first time on this character: start from what settings.xml holds for it (the shared
        -- section with its own section on top; Windower reads it for whoever is logged in)
        assign(t, config.load('data/settings.xml', deep_copy(defaults)))
    end
    ui.migrate_scale(t)
    -- 0.9: the window shows everywhere by default; settings from before then said 'farm'
    t.layout = 'tall'
    if not t.show_in_v8 then t.show_in, t.show_in_v8 = 'always', true end
    settings_file = t
    assign(settings, t)
    save_settings()
end
do
    local p = windower.ffxi.get_player()
    if p and p.name then load_settings_for(p.name) end
end
-- At login: that character's settings, before anything else reads them (this runs first of the
-- addon's login handlers; the one further down applies the size and moves the windows)
windower.register_event('login', function(name) load_settings_for(name) end)
windower.register_event('logout', function() save_settings(); settings_file = nil end)
nexus.setup{
    command = 'pf',
    nui = function() return ui.module() end,
    rects = function() return ui.nexus_rects(nexus.box) end,
    state = function() return {shown = settings.visible and true or false, locked = settings.locked and true or false} end,
    verbs = {show = 'show', hide = 'hide', toggle = 'toggle', lock = 'lock', unlock = 'unlock'},
}

-------------------------------------------------------------------------------
-- Data: every stage NM (Lv80, Lv85, Lv90) and its pop chain, then the materials
-- (Lv95, Lv99, Lv119). Each NM entry has its name, zone, the ??? spot, the item
-- it drops (with its short and long names) and the key items that pop it.
--   ki   = key item              item = accepted names (short / long)
--   from = what drops it         at   = map position
--   vc   = Veridical Conflux nearest `from` (from the BG Wiki farming flowcharts;
--          left out where the wiki gives none, and the NM it feeds is used with ~)
--   red  = needs a red proc      kids = what pops the NM in `from`
-------------------------------------------------------------------------------
local NMS = {
    -- Lv80: Verethragna, Redemption, Rhongomiant
    chloris = {
        name = 'Chloris', zone = 'Abyssea - Tahrongi', at = '(I-8)', vc = 2,
        drop = {'2Lf. Chloris Bud', 'Two-leaf Chloris Bud', '2Leaf Chloris Bud'},
        kids = {
            { ki = 'Torn bat wing', from = 'Treble Noctules', at = '(I-9)', vc = 2, red = true, kids = {
                { item = {'Bloody Fang'},     from = 'Blood Bat',    at = '(I-9)', vc = 2 },
                { item = {'Exorcised Skull'}, from = 'Cannered Noz', at = '(F-6)', vc = 4, kids = {
                    { item = {'Baleful Skull'}, from = 'Caoineag', at = '(F-6)', vc = 4 },
                }},
            }},
            { ki = 'Gory scorpion claw', from = 'Hedetet', at = '(F-7)', vc = 4, red = true, kids = {
                { item = {'Venomous Scorpion Stinger', 'Venom. Scorp. Stinger', 'Ven. Scorp. Stinger'},
                  from = 'Canyon Scorpion', at = '(F-7)', vc = 4 },
                { item = {'Acidic Humus'}, from = 'Gancanagh', at = '(H-8)', vc = 2, kids = {
                    { item = {'Alkaline Humus'}, from = 'Pachypodium', at = '(H/I-8)', vc = 7 },
                }},
            }},
            { ki = 'Veinous hecteyes eyelid', from = 'Ophanim', at = '(G-9)', vc = 2, red = true, kids = {
                { item = {'Bloodshot Hecteye', 'Bl. Hecteye'}, from = 'Beholder', at = '(G-9)', vc = 2 },
                { item = {'Shriveled Wing'}, from = 'Halimede', at = '(G-12)', vc = 1, kids = {
                    { item = {'High-Quality Clionid Wing', 'H.Q. Clionid Wing', 'HQ Clionid Wing'}, from = 'Gully Clionid', at = '(I-12)', vc = 1 },
                }},
                { item = {'Tarnished Pincer'}, from = 'Vetehinen', at = '(H-10)', vc = 1, kids = {
                    { item = {'High-Quality Limule Pincer', 'H.Q. Limule Pincer', 'HQ Limule Pincer'}, from = 'Gulch Limule', at = '(H-11)', vc = 1 },
                }},
            }},
            { ki = 'Mossy adamantoise shell', from = 'Chukwa', at = '(F-5)', vc = 6, red = true, note = 'timed', respawn = {10, 15} },
        },
    },

    -- Lv80: Twashtar, Ukonvasara
    glavoid = {
        name = 'Glavoid', zone = 'Abyssea - Tahrongi', at = '(I-5)', vc = 8,
        drop = {'Glavoid Shell'},
        kids = {
            { ki = 'Fat-lined cockatrice skin', from = 'Alectryon', at = '(H-8)', vc = 4, red = true, kids = {
                { item = {'Cockatrice Tailmeat', 'Ctrice. Tailmeat', 'Chunk of Cockatrice Tailmeat'},
                  from = 'Cluckatrice', at = '(H-8)', vc = 4 },
                { item = {'Quivering Eft Egg', 'Qvr. Eft Egg'}, from = 'Abas', at = '(K-10)', vc = 2, kids = {
                    { item = {'Eft Egg'}, from = 'Canyon Eft', at = '(J-10/11)', vc = 2 },
                }},
            }},
            { ki = 'Luxuriant manticore mane', from = 'Muscaliet', at = '(I-6)', vc = 7, red = true, kids = {
                { item = {'Resilient Mane'}, from = 'Hieracosphinx', at = '(J-6)', vc = 7 },
                { item = {'Smooth Whisker'}, from = 'Tefenet', at = '(G-6)', vc = 6, kids = {
                    { item = {'Shocking Whisker'}, from = 'Jaguarundi', at = '(H-6)', vc = 6 },
                }},
            }},
            { ki = 'Sticky gnat wing',     from = 'Adze',     at = '(G-5)', vc = 6, red = true, note = 'timed', respawn = {10, 15} },
            { ki = 'Sodden sandworm husk', from = 'Minhocao', at = '(I-6)', vc = 7, red = true, note = 'timed', respawn = {10, 15} },
        },
    },

    -- Lv80: Almace, Kannagi
    briareus = {
        name = 'Briareus', zone = 'Abyssea - La Theine', at = '(G-6)', vc = 4,
        drop = {'Helm of Briareus', 'Briareus\'s Helm', 'Briareus Helm'},
        kids = {
            { ki = 'Dented Gigas shield', from = 'Adamastor', at = '(C-4)', vc = 1, red = true, kids = {
                { item = {'Trophy Shield'}, from = 'Bathyal Gigas', at = '(C-4/5)', vc = 1 },
            }},
            { ki = 'Warped Gigas armband', from = 'Pantagruel', at = '(F-7)', vc = 2, red = true, kids = {
                { item = {'Oversized Sock'}, from = 'Hadal Gigas', at = '(F-6/7)', vc = 2 },
            }},
            { ki = 'Severed Gigas collar', from = 'Grandgousier', at = '(F-10)', vc = 2, red = true, kids = {
                { item = {'Massive Armband'}, from = 'Demersal Gigas', at = '(E/F-9)', vc = 2 },
            }},
        },
    },

    -- Lv80: Caladbolg, Masamune, Armageddon
    carabosse = {
        name = 'Carabosse', zone = 'Abyssea - La Theine', at = '(H-7)', vc = 4,
        drop = {"Carabosse's Gem", 'Carabosse Gem'},
        kids = {
            { ki = 'Pellucid fly eye', from = 'La Theine Liege', at = '(I-7)', vc = 4, red = true, kids = {
                { item = {'Transparent Insect Wing', 'Trans. Insect Wing', 'Transp. Insect Wing'},
                  from = 'Plateau Glider', at = '(H-7/8)', vc = 4 },
            }},
            { ki = 'Shimmering pixie pinion', from = 'Baba Yaga', at = '(H-7)', vc = 4, red = true, kids = {
                { item = {'Piceous Scale'}, from = 'Farfadet', at = '(G/H-7)', vc = 4 },
            }},
        },
    },

    -- Lv80: Hvergelmir
    kukulkan = {
        name = 'Kukulkan', zone = 'Abyssea - Konschtat', at = '(H-5)', vc = 8,
        drop = {"Kukulkan's Fang", 'Kukulkan Fang'},
        kids = {
            { ki = 'Mucid ahriman eyeball', from = 'Arimaspi', at = '(K-6)', vc = 7, red = true, kids = {
                { item = {'Clouded Lens'}, from = 'Deep Eye', at = '(J-6/7)', vc = 7 },
            }},
            { ki = 'Tattered hippogryph wing', from = 'Alkonost', at = '(H-6)', vc = 5, red = true, kids = {
                { item = {'Giant Bugard Tusk', 'Gnt. Bugard Tusk'}, from = 'Ypotryll', at = '(I-6)', vc = 5 },
            }},
            { ki = 'Cracked wivre horn', from = 'Keratyrannos', at = '(G-6)', vc = 5, red = true, kids = {
                { item = {'Armored Dragonhorn', 'Arm. Dragonhorn'}, from = 'Mesa Wivre', at = '(G/H-6)', vc = 5 },
            }},
        },
    },

    -- Lv80: Farsha, Gambanteinn, Gandiva
    fistule = {
        name = 'Fistule', zone = 'Abyssea - Konschtat', at = '(G-3)', vc = 6,
        drop = {'Vial of Fistule Discharge', 'Fistule Discharge', 'Fistule Dischrg.'},
        timed = 'Pops when you bring the NM Guimauve next to it, at (G-3) by Conflux #6.',
        respawn = {15, 20},
        info = 'Find Guimauve (G-4, #6), claim it and pull it to Fistule at (G-3).',
        kids = {},
    },

    ---------------------------------------------------------------------------
    -- Level 85 (50 each): Attohwa, Misareaux, Vunkerl
    ---------------------------------------------------------------------------
    -- Lv85: Verethragna, Redemption, Rhongomiant
    ulhuadshi = {
        name = 'Ulhuadshi', zone = 'Abyssea - Attohwa', at = '(J/K-7)', vc = 3, stage = 85,
        drop = {"Ulhuadshi's Fang", 'Ulhuadshi Fang', 'Ulhu. Fang'},
        kids = {
            { ki = 'Mucid worm segment', from = 'Pallid Percy', at = '(J-7)', vc = 3, red = true, kids = {
                { item = {'Blanched Silver'}, from = 'Entozoon', at = '(J-7)', vc = 3 },
            }},
            { ki = 'Shriveled hecteyes stalk', from = 'Amun', at = '(K-9)', vc = 8, red = true,
              note = 'timed', respawn = {10, 15} },
        },
    },

    -- Lv85: Twashtar, Ukonvasara
    itzpapalotl = {
        name = 'Itzpapalotl', zone = 'Abyssea - Attohwa', at = '(K-10)', vc = 7, stage = 85,
        drop = {"Itzpapalotl's Scale", 'Itzpapalotl Scale', 'Itzpa. Scale', 'Itzpapa. Scale'},
        kids = {
            { ki = 'Bulbous crawler cocoon', from = 'Blazing Eruca', at = '(J-10)', vc = 1, red = true, kids = {
                { item = {'Eruca Egg'}, from = 'Ignis Eruca', at = '(I-10)', vc = 1 },
            }},
            { ki = 'Venomous wamoura feeler', from = 'Granite Borer', at = '(K-10)', vc = 7, red = true, kids = {
                { item = {'Withered Cocoon'}, from = 'Gullycampa', at = '(K-10)', vc = 7 },
            }},
            { ki = 'Distended chigoe abdomen', from = 'Tunga', at = '(K-9/10)', vc = 7, red = true,
              note = 'timed', respawn = {10, 15} },
        },
    },

    -- Lv85: Almace, Kannagi
    sobek = {
        name = 'Sobek', zone = 'Abyssea - Misareaux', at = '(J-11)', vc = 7, stage = 85,
        drop = {"Sobek's Skin", 'Sobek Skin'},
        kids = {
            { ki = 'Bloodstained bugard fang', from = 'Minax Bugard', at = '(K-10)', vc = 7, red = true, kids = {
                { item = {'Bewitching Tusk'}, from = 'Abyssobugard', at = '(K-10/11)', vc = 7 },
            }},
            { ki = 'Gnarled lizard nail', from = 'Sirrush', at = '(I-11)', vc = 7, red = true, kids = {
                { item = {'Molt Scraps'}, from = 'Dusk Lizard', at = '(J-11)', vc = 7 },
            }},
            { ki = 'Molted peiste skin', from = 'Gukumatz', at = '(J-11)', vc = 7, red = true,
              note = 'timed', respawn = {10, 15} },
        },
    },

    -- Lv85: Caladbolg, Masamune, Armageddon
    cireincroin = {
        name = 'Cirein-croin', zone = 'Abyssea - Misareaux', at = '(J/K-7)', vc = 3, stage = 85,
        drop = {"Cirein-croin's Lantern", 'Cirein. Lantern', 'Cirein-croin Lantern'},
        kids = {
            { ki = 'Glistening orobon liver', from = 'Cep-Kamuy', at = '(F-5)', vc = 5, red = true, kids = {
                { item = {'Orobon Cheekmeat', 'Orbn. Cheekmeat', 'Orobon Chkmeat.'}, from = 'Ancient Orobon', at = '(F-5)', vc = 5 },
            }},
            { ki = 'Doffed poroggo hat', from = 'Heqet', at = '(I-6)', vc = 0, red = true,
              note = 'timed', respawn = {10, 15} },
        },
    },

    -- Lv85: Hvergelmir
    sedna = {
        name = 'Sedna', zone = 'Abyssea - Vunkerl', at = '(K-6)', vc = 3, stage = 85,
        drop = {"Sedna's Tusk", 'Sedna Tusk'},
        kids = {
            { ki = 'Glossy sea monk sucker', from = 'Iku-Turso', at = '(J-7)', vc = 3, red = true, kids = {
                { item = {'Moonbeam Clam'}, from = 'Jasconius', at = '(I/J-7)', vc = 3 },
            }},
            { ki = 'Shimmering pugil scale', from = 'Hrosshvalur', at = '(J/K-6)', vc = 3, red = true,
              note = 'timed', respawn = {10, 15} },
        },
    },

    -- Lv85: Farsha, Gambanteinn, Gandiva
    bukhis = {
        name = 'Bukhis', zone = 'Abyssea - Vunkerl', at = '(G-10)', vc = 4, stage = 85,
        drop = {"Bukhis's Wing", 'Bukhis Wing'},
        kids = {
            { ki = 'Ingrown taurus nail', from = 'Khalkotaur', at = '(H-10)', vc = 4, red = true, kids = {
                { item = {'Gnarled Taurus Horn', 'Gnrl. Taurus Horn'}, from = 'Aestutaur', at = '(G-9/10)', vc = 4 },
            }},
            { ki = 'Ossified gargouille hand', from = 'Quasimodo', at = '(G-11)', vc = 4, red = true, kids = {
                { item = {'Gargouille Stone'}, from = 'Gruesome Gargouille', at = '(F-10)', vc = 4 },
            }},
            { ki = 'Imbrued vampyr fang', from = 'Lord Varney', at = '(G/H-10)', vc = 5, red = true,
              note = 'timed', respawn = {10, 15} },
        },
    },

    ---------------------------------------------------------------------------
    -- Level 90 (75 each): Altepa, Uleguerand, Grauberg
    ---------------------------------------------------------------------------
    -- Lv90: Verethragna, Redemption, Rhongomiant
    dragua = {
        name = 'Dragua', zone = 'Abyssea - Altepa', at = '(G-9)', vc = 4, stage = 90,
        drop = {"Dragua's Scale", 'Dragua Scale'},
        kids = {
            { ki = 'Bloodied dragon ear', from = 'Hazhdiha', at = '(G/H-9/10)', vc = 4, red = true,
              note = 'timed', respawn = {10, 15} },
        },
    },

    -- Lv90: Twashtar, Ukonvasara
    orthrus = {
        name = 'Orthrus', zone = 'Abyssea - Altepa', at = '(F-7)', vc = 7, stage = 90,
        drop = {"Orthrus's Claw", 'Orthrus Claw'},
        kids = {
            -- Amarok's trade items follow BG Wiki's flowchart (Sharabha, Camelopardalis and Ansherekh feed it)
            { ki = 'Steaming cerberus tongue', from = 'Amarok', at = '(G-5)', vc = 3, red = true, kids = {
                { item = {'Sharabha Hide'}, from = 'Sharabha', at = '(G-5)', vc = 3, kids = {
                    { item = {'Sand-caked Fang', 'Sand-caked fang'}, from = 'Dune Manticore', at = '(F-5/6)', vc = 7 },
                }},
                { item = {'H.Q. Dhalmel Hide', 'High-Quality Dhalmel Hide'}, from = 'Camelopardalis', at = '(F-6/7)', vc = 7 },
                { item = {'Tiger King Hide'}, from = 'Ansherekh', at = '(F-7/8)', vc = 7, note = 'timed', respawn = {10, 15},
                  hint = 'spawns among Manigordo' },
            }},
        },
    },

    -- Lv90: Almace, Kannagi
    apademak = {
        name = 'Apademak', zone = 'Abyssea - Uleguerand', at = '(F-6)', vc = 7, stage = 90,
        drop = {"Apademak's Horn", 'Apademak Horn'},
        kids = {
            { ki = 'Torn khimaira wing', from = 'Dhorme Khimaira', at = '(G-7)', vc = 7, red = true, kids = {
                { item = {'Snow God Core'}, from = 'Upas-Kamuy', at = '(G-5)', vc = 7, kids = {
                    { item = {'Gelid Arm'}, from = 'Snowflake', vc = 7 },
                }},
                { item = {'Sisyphus Fragment'}, from = 'Sisyphus', at = '(F/G-6)', vc = 7, note = 'timed', respawn = {10, 15},
                  hint = 'spawns among Verglas Golems' },
                { item = {'H.Q. Marid Hide', 'High-Quality Marid Hide'}, from = 'Olyphant', vc = 7 },
            }},
        },
    },

    -- Lv90: Caladbolg, Masamune, Armageddon
    isgebind = {
        name = 'Isgebind', zone = 'Abyssea - Uleguerand', at = '(I-5)', vc = 6, stage = 90,
        drop = {"Isgebind's Heart", 'Isgebind Heart'},
        kids = {
            { ki = 'Begrimed dragon hide', from = 'Kur', at = '(I/J-5)', vc = 6, red = true, note = 'timed', respawn = {10, 15},
              hint = 'spawns among Adasaurus' },
        },
    },

    -- Lv90: Farsha, Gambanteinn, Gandiva
    alfard = {
        name = 'Alfard', zone = 'Abyssea - Grauberg', at = '(J-8)', vc = 8, stage = 90,
        drop = {"Alfard's Fang", 'Alfard Fang'},
        kids = {
            { ki = 'Venomous hydra fang', from = 'Ningishzida', at = '(I-7/8)', vc = 8, red = true, kids = {
                { item = {'Minaruja Skull'}, from = 'Minaruja', at = '(I-10)', vc = 3, kids = {
                    { item = {"Pursuer's Wing", 'Pursuer Wing'}, from = 'Faunus Wyvern', at = '(I-9/10)', vc = 3 },
                }},
                { item = {'Jaculus Wing'}, from = 'Jaculus', at = '(I-8/9)', vc = 3, note = 'timed', respawn = {10, 15},
                  hint = 'spawns among Putrid Peapuk' },
                { item = {'H.Q. Wivre Hide', 'High-Quality Wivre Hide'}, from = 'Glade Wivre', at = '(I-8)', vc = 8 },
            }},
        },
    },

    -- Lv90: Hvergelmir
    azdaja = {
        name = 'Azdaja', zone = 'Abyssea - Grauberg', at = '(C-8)', vc = 7, stage = 90,
        drop = {"Azdaja's Horn", 'Azdaja Horn'},
        kids = {
            { ki = 'Vacant bugard eye', from = 'Deelgeed', at = '(F-9)', vc = 7, red = true,
              note = 'timed', respawn = {10, 15}, hint = 'spawns among Deimobugard' },
        },
    },
}
-------------------------------------------------------------------------------
-- After Lv90 the trades are materials, not one NM's drop. Quantities from the
-- Trial of the Magians lists as posted on the official forums (Lv99, Lv119)
-- and BG Wiki (Lv95).
-------------------------------------------------------------------------------
-- Lv95: Heavy Metal plates (tradeable, so other characters' counts can be added in)
NMS.heavymetal = {
    name = 'Heavy Metal', material = true, stage = 95, goal = 1500, tradeable = true,
    drop = {'Heavy Metal'}, kids = {},
    info = {'From Ambuscade (Gorpa-Masorpa, Mhaura G-9) and Voidwatch', 'Riftworn Pyxis (Kaggen, Akvan, Pil, Botulus Rex...)',
            'Trade at a Trial of the Magians moogle'},
}
-- Lv99, half of the weapons: Riftcinder
NMS.riftcinder = {
    name = 'Riftcinder', material = true, stage = 99, goal = 60,
    drop = {'Riftcinder'}, kids = {},
    info = {'From Voidwatch Riftworn Pyxis', 'Trade at a Trial of the Magians moogle'},
}
-- Lv99, the other half: Riftdross
NMS.riftdross = {
    name = 'Riftdross', material = true, stage = 99, goal = 60,
    drop = {'Riftdross'}, kids = {},
    info = {'From Voidwatch Riftworn Pyxis', 'Trade at a Trial of the Magians moogle'},
}
-- Lv119: Riftborn Boulders
NMS.boulder = {
    name = 'Riftborn Boulder', material = true, stage = 119, goal = 300,
    drop = {'Riftborn Boulder', 'Riftborn Bldr.'}, kids = {},
    info = {'From Voidwatch Riftworn Pyxis', 'Upgrades the Lv99 weapon to Lv119'},
}

-- The order NMs are searched and listed in: Lv80, Lv85, Lv90, then the materials
local NM_ORDER = {'chloris', 'glavoid', 'briareus', 'carabosse', 'kukulkan', 'fistule',
                  'ulhuadshi', 'itzpapalotl', 'sobek', 'cireincroin', 'sedna', 'bukhis',
                  'dragua', 'orthrus', 'apademak', 'isgebind', 'alfard', 'azdaja',
                  'heavymetal', 'riftcinder', 'riftdross', 'boulder'}

-- Stage defaults: the six Lv80 NMs have no stage field, so they get 80 here, and
-- every NM gets the item count its trial needs. From here on nm.stage is a label
-- ('Lv80', 'Stage 1', 'Lv119 III') and nm.order the number it sorts by.
do
    local STAGE_GOAL = {[80] = 50, [85] = 50, [90] = 75}
    for _, nm in pairs(NMS) do
        local st = nm.stage or 80
        nm.goal = nm.goal or STAGE_GOAL[st]
        nm.stage, nm.order = 'Lv' .. st, st
    end
end

-- Where to get an NM's item, for chat lines
local function source_of(nm)
    if nm.task then return nm.where or nm.name end
    if nm.material then return nm.info[1] end
    return ('%s (%s)'):format(nm.name, nm.zone)
end

-- Where each Veridical Conflux stands (x, y in game coordinates). Positions from
-- the SuperWarp addon by Akaden (BSD licence): https://github.com/AkadenTK/superwarp
local CONFLUX = {
    ['Abyssea - La Theine'] = {
        {1, -480.0, 764.0}, {2, -593.8, 30.2}, {3, -123.0, -39.0}, {4, -54.6, 175.3},
        {5, 201.7, -398.2}, {6, 595.4, -507.2}, {7, 494.2, 333.1}, {8, 215.1, -198.9},
    },
    ['Abyssea - Konschtat'] = {
        {1, 126.0, -834.0}, {2, -164.0, -276.0}, {3, -644.0, 124.0}, {4, 20.0, 45.0},
        {5, -125.0, 282.0}, {6, -316.0, 564.0}, {7, 476.0, 124.0}, {8, 244.0, 636.0},
    },
    ['Abyssea - Tahrongi'] = {
        {1, 7.8, -636.8}, {2, 24.0, -171.6}, {3, -290.8, -171.7}, {4, -239.9, 166.2},
        {5, -56.1, 547.4}, {6, -64.6, 331.8}, {7, 120.1, 155.1}, {8, 324.2, 433.3},
    },
    ['Abyssea - Attohwa'] = {
        {1, -140.0, -200.0}, {2, -485.5, -4.9}, {3, 258.9, -21.2}, {4, -603.9, 191.9},
        {5, 466.8, 78.0}, {6, -247.1, 283.6}, {7, 378.8, -141.9}, {8, 1.4, 150.8},
        {0, -280.0, 0.0},
    },
    ['Abyssea - Misareaux'] = {
        {1, 634.0, 286.0}, {2, 399.4, 33.2}, {3, -96.8, 254.3}, {4, 141.4, -222.4},
        {5, -40.9, 439.3}, {6, -231.3, 208.8}, {7, 289.0, -407.2}, {8, 648.3, -476.1},
        {0, 276.0, 236.0},
    },
    ['Abyssea - Vunkerl'] = {
        {1, -322.0, 676.0}, {2, -24.5, 370.2}, {3, 202.5, 312.1}, {4, -266.9, -111.4},
        {5, -118.7, -477.4}, {6, -100.0, -764.0}, {7, -675.1, -555.6}, {8, -291.0, 282.6},
        {0, 158.0, -158.0},
    },
    ['Abyssea - Altepa'] = {
        {1, 404.0, 288.0}, {2, 639.0, -126.0}, {3, -80.0, 437.0}, {4, -323.0, -263.0},
        {5, -477.0, -684.0}, {6, -640.0, -242.0}, {7, -604.0, -39.0}, {8, -826.0, -591.0},
    },
    ['Abyssea - Uleguerand'] = {
        {1, -202.0, -506.0}, {2, -381.1, -169.2}, {3, -300.8, -34.2}, {4, 137.4, -368.5},
        {5, 576.0, -8.4}, {6, 338.9, 500.1}, {7, -257.4, 236.8}, {8, -583.0, 45.5},
    },
    ['Abyssea - Grauberg'] = {
        {1, -514.0, -756.0}, {2, 321.8, -558.0}, {3, 424.0, -174.1}, {4, -26.5, -464.5},
        {5, -165.4, 405.6}, {6, 102.2, 497.3}, {7, -323.1, 113.7}, {8, 490.8, 340.6},
    },
}

-- Every weapon (Prime, Relic, Empyrean, Mythic, Ergon, Aeonic) with its forms and steps:
-- families.lua. A step either names an NM above (nm = 'chloris'), a shared step
-- (shared = 'pluton300'), or carries its own task: requirements and notes.
local FAM = require('families')
local WEAPONS = FAM.weapons
-- The family buttons in the picker, in this order
local FAMILIES = {'Prime', 'Relic', 'Empyrean', 'Mythic', 'Ergon', 'Aeonic'}

-- Sort order of a step label: Base < Stage 1-3 < Lv75 ... Lv119 III
local function stage_rank(label)
    label = tostring(label or '')
    local n = tonumber(label:match('^Lv(%d+)'))
    if n then return n + (label:find(' III$') and 0.2 or (label:find(' II$') and 0.1 or 0)) end
    local st = tonumber(label:match('^Stage (%d)'))
    if st then return 60 + st end
    if label == 'Base' then return 60 end
    if label == 'Incomplete' then return 70 end
    if label == 'Malformed KI' then return 100 end
    if label == 'Aeonic' then return 119.5 end
    return 110 + select(2, label:gsub('I', ''))   -- Lexeme Blade (II, III)
end

-- Turn each weapon's steps into NMS entries: tasks get their own entry (shared ones
-- one between them), and every step knows its weapon's NMS key
do
    -- A task's entry: its requirements, notes, and the main item to count (the biggest pile)
    local function make_task(t, label)
        local main
        for _, r in ipairs(t.reqs) do
            if r.item and not r.unless and not r.geas and (not main or (r.n or 1) > (main.n or 1)) then main = r end
        end
        return {name = t.name, task = true, material = true, reqs = t.reqs, where = t.where, info = t.info or {},
                stage = label, order = stage_rank(label), main = main,
                drop = {main and main.item or t.name}, goal = main and (main.n or 1) or 1, kids = {}}
    end
    for _, w in ipairs(WEAPONS) do
        w.nm, w.step_by = {}, {}
        for i, st in ipairs(w.steps) do
            st.index = i
            w.step_by[st.key] = st
            local key = st.nm
            if st.shared then
                key = st.shared
                if not NMS[key] then NMS[key] = make_task(FAM.shared[key], st.label); NM_ORDER[#NM_ORDER + 1] = key end
            elseif st.task then
                key = w.name:lower():gsub('[^%w]', '') .. '_' .. st.key
                NMS[key] = make_task(st.task, st.label)
                NM_ORDER[#NM_ORDER + 1] = key
            end
            w.nm[st.key] = key
        end
    end
end

-------------------------------------------------------------------------------
-- Helpers
-------------------------------------------------------------------------------
-- Lower-case a string (nil becomes ''), for matching names without caring about case
local function lc(s) return s and s:lower() or '' end
-- A chat line in the addon's colour (207) with the [PREMAforge] prefix
local function say(s) windower.add_to_chat(207, '[PREMAforge] ' .. s) end

-- //pf debug: one mode that records everything to one file per session,
-- data/debug/debug_<date>_<time>.log: kills and item counts (why something was or wasn't
-- counted), every chat line with its mode (NPC dialog, trial progress...), each NPC menu
-- that opens, the choices you make in it, trades, and items and key items gained or lost.
-- Only kills of NMs being tracked and count changes also show in chat. Off at each load.
local dbg = {on = false, file = nil}
-- note: the text; important: also show it in chat
local function dbg_say(note, important)
    if not dbg.on then return end
    if important then windower.add_to_chat(8, '[PREMAforge debug] ' .. note) end
    local f = dbg.file and io.open(dbg.file, 'a')
    if f then
        f:write(os.date('%H:%M:%S  ') .. note .. '\n')
        f:close()
    end
end

-- Other names people use for the weapon types
local TYPE_ALIASES = {
    ['h2h'] = 'Hand-to-Hand', ['hand to hand'] = 'Hand-to-Hand', ['handtohand'] = 'Hand-to-Hand',
    ['knuckles'] = 'Hand-to-Hand', ['fists'] = 'Hand-to-Hand', ['instrument'] = 'Instrument', ['horn'] = 'Instrument',
    ['flute'] = 'Instrument', ['shield'] = 'Shield', ['crossbow'] = 'Crossbow', ['xbow'] = 'Crossbow',
    ['gs'] = 'Great Sword', ['greatsword'] = 'Great Sword', ['2h sword'] = 'Great Sword',
    ['ga'] = 'Great Axe', ['greataxe'] = 'Great Axe', ['2h axe'] = 'Great Axe',
    ['gk'] = 'Great Katana', ['greatkatana'] = 'Great Katana', ['gkt'] = 'Great Katana',
    ['lance'] = 'Polearm', ['spear'] = 'Polearm', ['pole'] = 'Polearm',
    ['knife'] = 'Dagger', ['dag'] = 'Dagger',
    ['mace'] = 'Club', ['rod'] = 'Club',
    ['marksmanship'] = 'Gun', ['archery'] = 'Bow',
}

-- Letters you'd have to change to turn a into b (for typos like "Rhongomaint")
local function distance(a, b)
    if a == b then return 0 end
    local prev = {}
    for j = 0, #b do prev[j] = j end
    for i = 1, #a do
        local cur = {[0] = i}
        for j = 1, #b do
            local cost = (a:sub(i, i) == b:sub(j, j)) and 0 or 1
            cur[j] = math.min(prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + cost)
        end
        prev = cur
    end
    return prev[#b]
end

-- Weapons matching a name or a type. Returns a list (a type can match one weapon only,
-- but a typo can be close to two names) and how it matched.
local function find_weapons(q)
    -- Tidy the query: lower case, no spaces at the ends, single spaces inside
    q = lc(q):gsub('^%s+', ''):gsub('%s+$', ''):gsub('%s+', ' ')
    if q == '' then return {}, nil end
    -- A family word first narrows the search: "relic scythe", "mythic dagger", "empy polearm"
    local fam
    local first, restq = q:match('^(%S+)%s+(.+)$')
    local FAM_WORDS = {empyrean = 'Empyrean', empy = 'Empyrean', relic = 'Relic', mythic = 'Mythic', ergon = 'Ergon', aeonic = 'Aeonic', prime = 'Prime'}
    if first and FAM_WORDS[first] then fam, q = FAM_WORDS[first], restq end
    -- Every weapon that passes test(w)
    local function where(test)
        local out = {}
        for _, w in ipairs(WEAPONS) do if (not fam or w.family == fam) and test(w) then out[#out + 1] = w end end
        return out
    end
    local found
    -- 1. exact name, 2. exact type or alias
    found = where(function(w) return lc(w.name) == q end)
    if #found > 0 then return found, 'name' end
    local t = lc(TYPE_ALIASES[q] or q)
    found = where(function(w) return lc(w.kind) == t end)
    if #found > 0 then return found, 'type' end
    -- 3. start of a name, 4. start of a type ("great" matches all three great weapons)
    found = where(function(w) return lc(w.name):sub(1, #q) == q end)
    if #found > 0 then return found, 'name' end
    found = where(function(w) return lc(w.kind):sub(1, #q) == q end)
    if #found > 0 then return found, 'type' end
    -- 5. close spelling of a name or type (about one wrong letter in four)
    if #q >= 4 then
        local best, list = math.huge, {}
        for _, w in ipairs(WEAPONS) do
            local d = (fam and w.family ~= fam) and math.huge or math.min(distance(q, lc(w.name)), distance(q, lc(w.kind)))
            if d < best then best, list = d, {w} elseif d == best then list[#list + 1] = w end
        end
        if best <= math.max(1, math.floor(#q / 4)) then return list, 'spelling' end
    end
    return {}, nil
end

-- One weapon, or nil (with the candidates when the query is ambiguous)
local function find_weapon(q)
    local list = find_weapons(q)
    if #list == 1 then return list[1] end
    return nil, list
end

-- Each character keeps its own weapon list in data/<CharacterName>.xml
local char = {name = nil, data = nil}

-- 10000 -> '10,000'
local function commas(n)
    local s = tostring(math.floor(n or 0))
    local out = s:reverse():gsub('(%d%d%d)', '%1,'):reverse()
    return (out:gsub('^,', ''))
end

-- Short counts for at-a-glance lines: 9,999 / 724K / 1.78M
local function short(n)
    n = math.floor(n or 0)
    if n < 10000 then return commas(n) end
    if n < 1000000 then return math.floor(n / 1000 + 0.5) .. 'K' end
    return (('%.2f'):format(n / 1000000):gsub('0+$', ''):gsub('%.$', '')) .. 'M'
end

-- How long ago, readably: 'just now', '12 min ago', '3h 20m ago', '2d 3h ago'
local function ago(t)
    local sec = math.max(0, os.time() - (t or os.time()))
    if sec < 60 then return 'just now' end
    local m = math.floor(sec / 60)
    if m < 60 then return m .. ' min ago' end
    local h = math.floor(m / 60)
    if h < 24 then return ('%dh %dm ago'):format(h, m % 60) end
    return ('%dd %dh ago'):format(math.floor(h / 24), h % 24)
end

-- Currencies from the game's Currencies 2 menu (Gallimaufry, Escha Beads, Bayld, stored Ergon
-- stones...). The server sends them in packet 0x118, the answer to the 0x115 the menu sends.
-- PREMAforge reads every 0x118 (so opening the menu updates it), and only asks for one itself
-- when you press Check Currencies (or //pf currency), at most once every 5 minutes. The last
-- reading is kept in the character's file, so it's there at the next login.
local currency = (function()
    local M = {}
    -- the fields it keeps (names as in Windower's packets/fields.lua)
    local FIELDS = {'Gallimaufry', 'Escha Beads', 'Escha Silt', 'Bayld', 'Mweya Plasm Corpuscles',
                    'Ghastly Stones Stored', 'Verdigris Stones Stored', 'Wailing Stones Stored',
                    -- (9.0) from Currencies 1 (packet 0x113, asked for with 0x10F): the Mythic
                    -- quest items bought with them (Balrahn's Eyepatch, W. Areuhat)
                    'Therion Ichor', 'Nyzul Tokens', 'Zeni', 'Imperial Standing'}
    local vals, at, last_req = {}, nil, 0
    local ok, packets = pcall(require, 'packets')
    if not ok then packets = nil end

    -- This character's last reading, from their file
    function M.load()
        vals, at = {}, nil
        if not char.data then return end
        for k, v in tostring(char.data.currency or ''):gmatch('([^=;]+)=(%-?%d+)') do vals[k] = tonumber(v) end
        at = tonumber(char.data.currency_at)
        if at == 0 then at = nil end
    end
    function M.get(k) return vals[k] end
    function M.fields() return FIELDS end
    function M.at() return at end
    function M.available() return packets ~= nil end

    local COOLDOWN = 300
    -- Seconds until it may ask again (0 = now)
    function M.wait() return math.max(0, last_req + COOLDOWN - os.time()) end
    -- Ask the server for Currencies 2 (what the menu does), at most once every 5 minutes.
    -- Returns true when it asked, else false and the seconds left to wait.
    function M.request()
        if not packets then return false, 0 end
        local w = M.wait()
        if w > 0 then return false, w end
        last_req = os.time()
        -- (9.0) Currencies 1 as well (Therion Ichor, Nyzul Tokens...)
        pcall(function() packets.inject(packets.new('outgoing', 0x10F, {})) end)
        return (pcall(function() packets.inject(packets.new('outgoing', 0x115, {})) end)), 0
    end

    -- A 0x118 arrived: keep the fields, save them. Returns true when a value changed.
    function M.read(data)
        if not packets then return false end
        local okp, p = pcall(packets.parse, 'incoming', data)
        if not okp or type(p) ~= 'table' then return false end
        local changed = false
        for _, f in ipairs(FIELDS) do
            local v = p[f]
            if type(v) == 'number' then
                if vals[f] ~= v then changed = true end
                vals[f] = v
            end
        end
        at = os.time()
        if char.data then
            local parts = {}
            for _, f in ipairs(FIELDS) do if vals[f] then parts[#parts + 1] = f .. '=' .. vals[f] end end
            char.data.currency, char.data.currency_at = table.concat(parts, ';'), at
            config.save(char.data, 'all')
        end
        return changed
    end

    -- (5.7) Live totals from the log, e.g. in Sortie:
    --   "Valdimar received 100 gallimaufry for a total of 2167833."
    -- Only your own lines, and only the currencies kept above. Saved at most every 30 s
    -- (and when the addon unloads or you log out, through the usual save).
    local last_save = 0
    local function save_now()
        if not char.data then return end
        local parts = {}
        for _, f in ipairs(FIELDS) do if vals[f] then parts[#parts + 1] = f .. '=' .. vals[f] end end
        char.data.currency, char.data.currency_at = table.concat(parts, ';'), at
        config.save(char.data, 'all')
        last_save = os.time()
    end
    M.save_now = save_now
    function M.from_chat(line)
        local text = line:gsub('[\30\31]%Z', ''):gsub('[\127\239].', '')
        local who, what, total = text:match('^(%S+) received [%d,]+ (.-) for a total of ([%d,]+)')
        if not who then return false end
        if char.name and who:lower() ~= char.name:lower() then return false end
        what = what:lower()
        for _, f in ipairs(FIELDS) do
            if f:lower() == what then
                local v = tonumber((total:gsub(',', '')))
                if not v then return false end
                local changed = vals[f] ~= v
                vals[f], at = v, os.time()
                if os.time() - last_save >= 30 then save_now() end
                return changed
            end
        end
        return false
    end
    windower.register_event('logout', function() if os.time() - last_save > 0 then save_now() end end)
    windower.register_event('unload', function() if char.data and at then save_now() end end)
    return M
end)()

-- Load (or create) a character's file: weapons, stages, full mode, Atmas seen and
-- the kill log. Returns false when there's no name yet.
-- Geas Fete kills for Aeonic weapons, from Temprix's menu. When you talk to him the server
-- sends his menu (packet 0x034) with a flag per NM: word 2 is Escha - Zi'Tah (25), word 3
-- Escha - Ru'Aun (32), word 4 Reisenjima (28), each tier after the other in the order below
-- (checked 2026-11-28 against Valdimar's kills). Which flag is which NM inside a tier isn't
-- known, so a tier shows how many are done, and its NMs by name.
local geas = (function()
    local M = {}
    M.ZONES = {
        zitah = {word = 2, name = "Escha - Zi'Tah", tiers = {
            {'Lv119', {'Aglaophotis', 'Angrboda', 'Cunnast', 'Ferrodon', 'Gestalt', 'Gulltop', 'Lustful Lydia',
                       'Revetaur', 'Tangata Manu', 'Vidala', 'Vyala', 'Wepwawet'}},
            {'Lv125', {'Brittlis', 'Ionos', 'Kamohoalii', 'Nosoi', 'Sensual Sandy', 'Umdhlebi'}},
            {'Lv135', {'Fleetstalker', 'Shockmaw', 'Urmahlullu', 'Alpluachra, Bucca & Puca', 'Blazewing', 'Pazuzu', 'Wrathare'}}}},
        ruaun = {word = 3, name = "Escha - Ru'Aun", tiers = {
            {'Lv119', {'Asida', 'Bia', 'Emputa', 'Khon', 'Khun', 'Ma', 'Met', 'Peirithoos', 'Ruea', 'Sava Savanovic',
                       'Tenodera', 'Wasserspeier'}},
            {'Lv125', {'Amymone', 'Hanbi', 'Kammavaca', 'Naphula', 'Palila', 'Yilan'}},
            {'Lv135', {'Duke Vepar', 'Pakecet', "Vir'ava"}},
            {'Lv140', {'Ark Angel EV', 'Ark Angel GK', 'Ark Angel HM', 'Ark Angel MR', 'Ark Angel TT',
                       'Byakko', 'Genbu', 'Kirin', 'Seiryu', 'Suzaku'}},
            {'Lv150', {'Warder of Courage'}}}},
        reisen = {word = 4, name = 'Reisenjima', tiers = {
            {'Lv129', {'Belphegor', 'Crom Dubh', 'Dazzling Dolores', 'Golden Kist', 'Kabandha', 'Mauve-wristed Gomberry',
                       'Oryx', 'Sabotender Royal', 'Sang Buaya', 'Selkit', 'Taelmoth the Diremaw', 'Zduhac'}},
            {'Lv135', {'Bashmu', 'Gajasimha', 'Ironside', 'Old Shuck', 'Sarsaok', 'Strophadia'}},
            {'Lv145', {'Maju', 'Neak', 'Yakshi'}},
            {'Lv150', {'Albumen', 'Erinys', 'Onychophora', 'Schah', 'Teles', 'Vinipata', 'Zerde'}}}},
    }
    local words = nil   -- the last reading's words (1-based), or nil
    -- Flags whose NM is known (tier label -> flag's place in the tier, 0-based -> name):
    -- Valdimar's one Lv150 kill, Onychophora, set the 6th Lv150 flag (2026-11-28)
    M.KNOWN = {reisen = {Lv150 = {[5] = 'Onychophora'}}}

    function M.load()
        words = nil
        local t = char.data and tostring(char.data.temprix or '') or ''
        if t ~= '' then
            words = {}
            for v in t:gmatch('%d+') do words[#words + 1] = tonumber(v) end
        end
    end
    local function bit_on(w, i) return math.floor(w / 2 ^ i) % 2 == 1 end
    -- Each tier's done count for a zone: {{label, names, done}, ...}, or nil before a reading
    function M.tiers(key)
        local z = M.ZONES[key]
        if not (z and words and words[z.word]) then return nil end
        local w, i, out = words[z.word], 0, {}
        for _, t in ipairs(z.tiers) do
            local done, known = 0, (M.KNOWN[key] or {})[t[1]] or {}
            local left = {}
            for _, name in ipairs(t[2]) do left[#left + 1] = name end
            for j = 0, #t[2] - 1 do
                if bit_on(w, i) then
                    done = done + 1
                    -- a flag whose NM is known: off the list of what's left
                    if known[j] then
                        for k, name in ipairs(left) do if name == known[j] then table.remove(left, k) break end end
                    end
                end
                i = i + 1
            end
            out[#out + 1] = {t[1], t[2], done, left}
        end
        return out
    end
    -- How many of a zone's NMs are done (nil before a reading)
    function M.done(key)
        local t = M.tiers(key)
        if not t then return nil end
        local n = 0
        for _, x in ipairs(t) do n = n + x[3] end
        return n
    end
    -- What's left in a zone, as one line: the first tier not finished
    function M.next(key)
        local z, t = M.ZONES[key], M.tiers(key)
        if not t then return 'talk to Temprix to read your Geas Fete kills' end
        for _, x in ipairs(t) do
            if x[3] < #x[2] then
                local left = #x[2] - x[3]
                return ('%s: %d of %d %s NMs left%s'):format(z.name, left, #x[2], x[1],
                    (#x[4] == left) and (' (' .. table.concat(x[4], ', ') .. ')') or '')
            end
        end
        return z.name .. ': all done, talk to Temprix'
    end
    function M.at() return char.data and tonumber(char.data.temprix_at) or nil end

    -- Temprix's menu opening: keep its words
    local okp, packets = pcall(require, 'packets')
    windower.register_event('incoming chunk', function(id, data)
        if id ~= 0x034 or not okp or not char.data then return end
        local okq, p = pcall(packets.parse, 'incoming', data)
        if not okq or type(p) ~= 'table' then return end
        local m = p['NPC'] and windower.ffxi.get_mob_by_id(p['NPC'])
        if not (m and m.name == 'Temprix') then return end
        local params = p['Menu Parameters']
        if type(params) ~= 'string' or #params < 16 then return end
        local ws = {}
        for i = 0, 3 do
            local b1, b2, b3, b4 = params:byte(i * 4 + 1, i * 4 + 4)
            ws[#ws + 1] = b1 + b2 * 256 + b3 * 65536 + b4 * 16777216
        end
        char.data.temprix, char.data.temprix_at = table.concat(ws, ','), os.time()
        config.save(char.data, 'all')
        M.load()
        if M.changed then M.changed() end
    end)
    return M
end)()

local function load_character(name)
    if not name or name == '' then return false end
    if char.name == name and char.data then return true end
    char.name = name
    local from = import_old(name .. '.xml')
    if from then say('brought over ' .. name .. '\'s weapons, stages and kill log from ' .. from) end
    -- stages: "Redemption=85,Twashtar=auto"; full: also show the later stages
    char.data = config.load('data/' .. name .. '.xml', {weapons = '', picked = false, stages = '', full = false,
        atmas = '', atmas_seeded = false, killlog = '', currency = '', currency_at = 0, untracked = '', temprix = '', temprix_at = 0, relic_wait = '', magian_done = '', trial_left = '', roe4 = ''})
    currency.load()
    geas.load()
    -- One-time move from the old shared list (EmpyBuilder 2.0/2.1)
    if char.data.weapons == '' and (settings.weapons or '') ~= '' then
        char.data.weapons, char.data.picked = settings.weapons, true
        config.save(char.data, 'all')
    end
    return true
end

-- Weapons on the list that the progress window doesn't show (the menu's Tracking page)
local function untracked_set()
    local set = {}
    if not char.data then return set end
    for name in tostring(char.data.untracked or ''):gmatch('[^,]+') do set[name:match('^%s*(.-)%s*$')] = true end
    return set
end

-- The weapons this character is building, as WEAPONS entries (from their saved names). Only
-- the tracked ones (shown in the progress window) unless all is true.
local function selected_weapons(all)
    local list = {}
    if not char.data then return list end
    local skip = (not all) and untracked_set() or {}
    for name in tostring(char.data.weapons or ''):gmatch('[^,]+') do
        local w = find_weapon(name:match('^%s*(.-)%s*$'))
        if w and not skip[w.name] then list[#list + 1] = w end
    end
    return list
end

-- Save the list of weapons this character is building (and that they've picked)
local function save_weapons(list)
    if not char.data then return end
    local names = {}
    for _, w in ipairs(list) do names[#names + 1] = w.name end
    char.data.weapons = table.concat(names, ',')
    char.data.picked = true
    config.save(char.data, 'all')
end

-------------------------------------------------------------------------------
-- Stages. Each weapon has its own steps (families.lua). The step you're on comes
-- from the most advanced form of the weapon in your bags (or key items), unless
-- you set it by hand with //pf stage.
-------------------------------------------------------------------------------
local detected = {}   -- weapon name -> step key worked out from your bags, or 'done'

-- Stages set by hand with //pf stage: weapon name -> step key or 'done'
local function stage_overrides()
    local map = {}
    if not char.data then return map end
    for name, v in tostring(char.data.stages or ''):gmatch('([^,=]+)=([^,]+)') do map[name] = v end
    return map
end

-- Set (or, with nil, clear) a weapon's stage by hand, and save it
local function set_stage(w, v)   -- v: a step key | 'done' | nil (auto)
    if not char.data then return end
    local map = stage_overrides()
    map[w.name] = v
    local parts = {}
    for name, val in pairs(map) do parts[#parts + 1] = name .. '=' .. tostring(val) end
    table.sort(parts)
    char.data.stages = table.concat(parts, ',')
    config.save(char.data, 'all')
end

-- The first step: the one done from nothing
local function first_step(w)
    for _, st in ipairs(w.steps) do if not st.from then return st.key end end
    return w.steps[1].key
end

-- The step a weapon is on (a step key or 'done'), and whether it was set by hand
local function stage_of(w)
    local o = stage_overrides()[w.name]
    if o and (o == 'done' or w.step_by[o]) then return o, true end
    return detected[w.name] or first_step(w), false
end

-- The main-path step after one (side steps like 119 II are skipped); 'done' at the end
local function stage_after(w, key)
    local st = w.step_by[key]
    if not st then return 'done' end
    local form = st.gives or st.key
    for _, n in ipairs(w.steps) do
        if n.from == form and not n.side then return n.key end
    end
    return 'done'
end

-- A step's label ('Lv119 III'), or 'done'
local function stage_label(w, key)
    if key == 'done' then return 'done' end
    local st = w.step_by[key]
    return st and st.label or tostring(key)
end

-- Find a step from what someone typed: '80', 'lv80', '119iii', 'stage 1', 'base'
local function parse_stage(w, text)
    local t = lc(text):gsub('%s+', '')
    if t == '' then return nil end
    if t == 'done' or t == 'auto' then return t end
    for _, st in ipairs(w.steps) do
        if not st.side and (lc(st.key) == t or lc(st.label):gsub('%s+', '') == t or ('lv' .. lc(st.key)) == t) then return st.key end
    end
    return nil
end

-- Full build mode (//pf full): also show each weapon's later stages
local function full_mode() return char.data and char.data.full == true end

-------------------------------------------------------------------------------
-- Name -> ID lookup, done once
-------------------------------------------------------------------------------
-- Zone name -> zone id, filled in by resolve()
local zone_ids = {}

-- Look up the ids of every item, key item and weapon by name in Windower's
-- resources, so nothing is hard-coded. Each chain step gets n.ids (the ids that
-- count for it) and n.label (the name shown); each NM gets nm.drop_node for its item.
local function resolve()
    local want_items, want_kis = {}, {}
    -- Note that any of these item names counts for step n
    local function want(list, n)
        for _, nm in ipairs(list) do
            want_items[lc(nm)] = want_items[lc(nm)] or {}
            table.insert(want_items[lc(nm)], n)
        end
    end
    -- Go through a chain: items and key items get an empty id list to fill in
    local function walk(n)
        if n.item then
            n.ids, n.label = {}, n.item[1]
            want(n.item, n)
        elseif n.ki then
            n.ids, n.label = {}, n.ki
            want_kis[lc(n.ki)] = want_kis[lc(n.ki)] or {}
            table.insert(want_kis[lc(n.ki)], n)
        end
        for _, k in ipairs(n.kids or {}) do walk(k) end
    end
    for key, nm in pairs(NMS) do
        nm.key = key
        nm.drop_node = {ids = {}, label = nm.drop[1]}
        want(nm.drop, nm.drop_node)
        walk(nm)
        -- A task's requirements: each item and key item gets its own id list
        for _, r in ipairs(nm.reqs or {}) do
            if r.cur or r.geas then
                r.node = {ids = {}, label = r.item}     -- a currency (Currencies 2) or Geas Fete kills (Temprix)
            elseif r.item then
                r.node = {ids = {}, label = r.item}
                want({r.item}, r.node)
            elseif r.ki then
                r.node = {ids = {}, label = r.ki}
                want_kis[lc(r.ki)] = want_kis[lc(r.ki)] or {}
                table.insert(want_kis[lc(r.ki)], r.node)
            end
        end
    end
    -- Each weapon's forms: ids from families.lua, or item / key item names looked up here
    for _, w in ipairs(WEAPONS) do
        w.icon_ids = {}
        for _, f in ipairs(w.forms) do
            f.key, f.idset, f.kiset = f[1], {}, {}
            for _, id in ipairs(f.ids or {}) do f.idset[id] = true; w.icon_ids[id] = true end
            if f.items then want(f.items, {ids = f.idset}) end
            if f.ki then
                want_kis[lc(f.ki)] = want_kis[lc(f.ki)] or {}
                table.insert(want_kis[lc(f.ki)], {ids = f.kiset})
            end
        end
    end

    -- One pass over every item in the game: match short (en) and long (enl) names
    for id, it in pairs(res.items) do
        for _, key in ipairs({lc(it.en), lc(it.enl)}) do
            for _, n in ipairs(want_items[key] or {}) do n.ids[id] = true end
        end
    end
    -- Key items, by name
    for id, k in pairs(res.key_items) do
        for _, n in ipairs(want_kis[lc(k.en)] or {}) do n.ids[id] = true end
    end
    -- Zones, by name
    for id, z in pairs(res.zones) do zone_ids[z.en] = id end
end
resolve()   -- once, when the addon loads

-------------------------------------------------------------------------------
-- The windows. ui.lua draws them with nui (libs/_premaforge.dll): the game's own
-- window frames, fonts, gauges and item icons, in the window style you picked in
-- the game's config menu. Without the DLL they're plain text boxes.
-------------------------------------------------------------------------------
-- Click handlers and redraws, filled in further down (they call functions defined later)
local hooks = {redraw = {}}

ui.init{say = say, font = settings.font, size = settings.size, line_h = settings.line_h, scale = settings.window_scale,
        force_fallback = settings.text_only,
        on_mode = function() for _, f in ipairs(hooks.redraw) do f() end end}

-- The main window (layer 1). Drag it anywhere; clicks go to hooks.main_click.
local main_win = ui.window{id = 1, z = 10, title = 'PREMAforge', pos = settings.window.pos,
    on_click = function(a) if hooks.main_click then hooks.main_click(a) end end,
    on_move = function() save_settings() end}

-- (6.8) The PREMA Forge bar: its own small window, always there while the tracker is, with one
-- button: - while the big window is showing, + while it's hidden. Its spot is window.min_pos,
-- the big window's window.pos; drag either one anywhere.
local bar_win = ui.window{id = 8, z = 11, title = 'PREMA Forge', pos = settings.window.min_pos,
    on_click = function(a) if hooks.main_click then hooks.main_click(a) end end,
    on_move = function() save_settings() end}
local function place_main()
    local wp = settings.window
    -- no spot yet (or the old one, the same as the window's, from when the bar replaced it): just
    -- above the window, or beside it when there's no room above
    local bx, by = tonumber(wp.min_pos.x) or -1, tonumber(wp.min_pos.y) or -1
    if bx < 0 or (bx == tonumber(wp.pos.x) and by == tonumber(wp.pos.y)) then
        local x, y = tonumber(wp.pos.x) or 0, tonumber(wp.pos.y) or 0
        if y >= 36 then wp.min_pos.x, wp.min_pos.y = x, y - 34
        else wp.min_pos.x, wp.min_pos.y = x + (tonumber(settings.tall_width) or 360) + 8, y end
    end
    main_win.pos, bar_win.pos = wp.pos, wp.min_pos
    main_win:move(wp.pos.x, wp.pos.y)
    bar_win:move(wp.min_pos.x, wp.min_pos.y)
end
place_main()
-- (6.3) every saved window spot, for //pf scale to convert when the size changes
function ui.spots()
    return {settings.window.pos, settings.window.min_pos, settings.lights.pos, settings.atma.pos,
            settings.procs.pos, settings.roe.pos, settings.picker_pos}
end

-------------------------------------------------------------------------------
-- Alerts: a sound (sounds/*.wav) and a big line of text at the top of the
-- screen for a few seconds. Each kind can be turned off with //pf alert.
-------------------------------------------------------------------------------
-- The sound and the colour of each kind of alert
local ALERT_SOUND = {soon = 'chime.wav', up = 'chime.wav', atma = 'chime.wav', respawn = 'chime.wav', weakness = 'chime.wav', redproc = 'success.wav',
                     goal = 'success.wav', time = 'alert.wav', test = 'chime.wav'}
local ALERT_RGB = {soon = {240, 210, 90}, up = {110, 220, 110}, atma = {200, 170, 255}, respawn = {110, 200, 245},
                   weakness = {255, 205, 110}, redproc = {110, 220, 110}, goal = {110, 220, 110}, time = {255, 90, 90},
                   test = {255, 205, 110}}

-- The alert's window: centred near the top of the screen, in the game's serif
local flash_win = ui.window{id = 6, z = 30, title = '', center = 'top', draggable = false, big = true}
-- os.clock() time when the flash should go away (0 = not showing)
local flash_until = 0

-- Raise an alert: play its sound and flash its text, unless that kind is turned off
local function alert(kind, text)
    if kind ~= 'test' and settings.alerts[kind] == false then return end
    if settings.sounds then
        windower.play_sound(windower.addon_path .. 'sounds/' .. (ALERT_SOUND[kind] or 'chime.wav'))
    end
    if settings.flash then
        local d = ui.doc{pad = 14, top = 8, bottom = 8}
        d:heading(text, ALERT_RGB[kind] or {255, 205, 110}, 20)
        flash_win:render(d)
        flash_win:show(true)
        flash_until = os.clock() + 3.5
    end
end

-- Hide the flash when its time is up
local function flash_tick()
    if flash_until ~= 0 and os.clock() > flash_until then
        flash_win:show(false)
        flash_until = 0
    end
end

-- Tall layout: which key item's steps you clicked open, per NM
local tall = {pick = {}}
-- Minimized sections of the tall layout (saved): 'card:<nm>' the whole card but its top row,
-- 'next:<nm>' the NEXT box, 'kis:<nm>' the key item list, 'steps:<nm>' the steps,
-- 'needs:<nm>' a step's NEEDS box, 'red' the red proc helper
function tall.is(key)
    -- cards: only one is open at a time (settings.open_card); the rest are minimized
    if key:find('^card:') then return settings.open_card ~= key:sub(6) end
    if not tall.fold then
        tall.fold = {}
        for k in tostring(settings.folded or ''):gmatch('[^,]+') do tall.fold[k] = true end
    end
    return tall.fold[key] == true
end
function tall.toggle(key)
    if key:find('^card:') then
        local k = key:sub(6)
        settings.open_card = (settings.open_card == k) and '' or k
        save_settings()
        return
    end
    tall.is(key)
    tall.fold[key] = (not tall.fold[key]) or nil
    local keys = {}
    for k in pairs(tall.fold) do keys[#keys + 1] = k end
    table.sort(keys)
    settings.folded = table.concat(keys, ',')
    save_settings()
end
-- Slim: minimize every card (or open every card)
function tall.slim(on)
    settings.open_card = ''
    tall.is('')
    for k in pairs(tall.fold) do if k:find('^card:') then tall.fold[k] = nil end end
    if on then for key in pairs(NMS) do tall.fold['card:' .. key] = true end end
    local keys = {}
    for k in pairs(tall.fold) do keys[#keys + 1] = k end
    table.sort(keys)
    settings.folded = table.concat(keys, ',')
    save_settings()
end
-- Cut text to fit px pixels, ending in '...'
function tall.trunc(text, px)
    text = tostring(text or '')
    if ui.width(text) <= px then return text end
    while #text > 0 and ui.width(text .. '...') > px do text = text:sub(1, -2) end
    return (text:gsub('%s+$', '')) .. '...'
end

-- Whether the main window is on screen right now
local shown = false
-- Show or hide the tracker: the PREMA Forge bar always, the big window unless it's minimized
local function set_visible(on)
    shown = on
    bar_win:show(on)
    main_win:show(on and not settings.minimized)
end

-------------------------------------------------------------------------------
-- Searching bags and key items
-------------------------------------------------------------------------------
-- Every bag that's searched, with the short name shown when an item is in one
local BAGS = {
    {'inventory', 'INV'}, {'satchel', 'SATCH'}, {'sack', 'SACK'}, {'case', 'CASE'},
    {'safe', 'SAFE'}, {'safe2', 'SAFE2'}, {'storage', 'STOR'}, {'locker', 'LOCK'},
    {'wardrobe', 'WARD'}, {'wardrobe2', 'WARD2'}, {'wardrobe3', 'WARD3'}, {'wardrobe4', 'WARD4'},
    {'wardrobe5', 'WARD5'}, {'wardrobe6', 'WARD6'}, {'wardrobe7', 'WARD7'}, {'wardrobe8', 'WARD8'},
}

-- Read every bag and your key items. Returns have (item id -> {inv = in inventory,
-- total = everywhere, where = first other bag}) and kis (key item id -> true).
local function scan()
    local have = {}   -- id -> {inv = n, total = n, where = 'SACK'}
    local items = windower.ffxi.get_items()
    local lids = tall.ledger_ids and tall.ledger_ids() or {}
    if items then tall.ledger_ext = {} end
    if items then
        for _, bag in ipairs(BAGS) do
            local b = items[bag[1]]
            if type(b) == 'table' and b.max then
                for i = 1, b.max do
                    local it = b[i]
                    if it and it.id and it.id ~= 0 then
                        local h = have[it.id] or {inv = 0, total = 0}
                        local n = it.count or 1
                        -- (9.3) an Assault log from Paparoon: keep its data (the completions)
                        if lids[it.id] and type(it.extdata) == 'string' then tall.ledger_ext[lids[it.id]] = it.extdata end
                        h.total = h.total + n
                        if bag[1] == 'inventory' then h.inv = h.inv + n
                        elseif not h.where then h.where = bag[2] end
                        -- a weapon's Magian trial (its Trial Insignia), from the item's data
                        if extdata and it.extdata and not h.trial then
                            local ok, e = pcall(extdata.decode, it)
                            if ok and type(e) == 'table' and tonumber(e.trial_number) and e.trial_number > 0 then
                                h.trial, h.trial_done = e.trial_number, e.trial_complete and true or false
                            end
                        end
                        have[it.id] = h
                    end
                end
            end
        end
    end
    local kis = {}
    for _, id in ipairs(windower.ffxi.get_key_items() or {}) do kis[id] = true end
    return have, kis
end

-- Fills n.state: 'have' | 'away' | 'ready' | 'need' | 'unknown'
local function evaluate(n, have, kis)
    for _, k in ipairs(n.kids or {}) do evaluate(k, have, kis) end
    if not n.ids then return end
    if next(n.ids) == nil then n.state = 'unknown' return end

    if n.ki then
        for id in pairs(n.ids) do if kis[id] then n.state = 'have' return end end
    else
        n.count, n.where = 0, nil
        for id in pairs(n.ids) do
            local h = have[id]
            if h then n.count = n.count + h.inv; n.where = n.where or h.where end
        end
        if n.count > 0 then n.state = 'have' return end
        if n.where then n.state = 'away' return end
    end

    if n.kids and #n.kids > 0 then
        local all = true
        for _, k in ipairs(n.kids) do if k.state ~= 'have' then all = false break end end
        if all then n.state = 'ready' return end
    end
    n.state = 'need'
end

-- How many of an NM's upgrade item you hold, across every bag. A task counts each of
-- its requirements (r.have, r.inv), knows whether every item is there (nm.ready), and
-- keeps a signature of all its counts so a change anywhere is noticed.
local function count_drop(nm, have, kis)
    local total, inv = 0, 0
    for id in pairs(nm.drop_node.ids) do
        local h = have[id]
        if h then total, inv = total + h.total, inv + h.inv end
    end
    nm.count, nm.count_inv = total, inv
    -- (8.1) A material handed in to the Delivery Crate in parts (Heavy Metal...): what the trial
    -- says is already in counts too, read from "Trial 2900: 1488 objectives remain."
    nm.deposited = nil
    if not nm.task and tall.mat_deposited then
        local dep = tall.mat_deposited(nm)
        if dep > 0 then nm.deposited = dep; total = total + dep; nm.count = total end
    end
    if not nm.task then nm.sig = total return end
    local sig, ready, met, countable = {}, true, 0, 0
    local marks = tall.req_marks and tall.req_marks() or {}
    for _, r in ipairs(nm.reqs) do
        r.marked = marks[nm.key .. ':' .. (tall.req_label(r) or '')] or nil
        -- (9.6) done once per character (Captain rank and An Imperial Heist): one mark covers every
        -- weapon that lists it
        if r.once and marks['once:' .. r.once] then r.marked = true end
        if r.item then
            r.have, r.inv, r.unknown, r.stored_n, r.skipped = 0, 0, nil, nil, nil
            if r.geas then
                -- Geas Fete kills: Temprix's last list (unknown until you've talked to him)
                local v = geas.done(r.geas)
                r.unknown = v == nil
                r.have = v or 0
                r.inv = r.have
            elseif r.cur then
                -- a currency: the last Currencies 2 reading (unknown until there's been one)
                local v = currency.get(r.cur)
                r.unknown = v == nil
                r.have = v or 0
                r.inv = r.have
            else
                for id in pairs(r.node.ids) do
                    local h = have[id]
                    if h then r.have, r.inv = r.have + h.total, r.inv + h.inv end
                end
                -- plus what's stored with an NPC (Ergon stones)
                if r.stored then
                    local v = currency.get(r.stored)
                    if v and v > 0 then r.stored_n = v; r.have = r.have + v end
                end
            end
            -- met once you hold another item (the Ergon crystal makes the plasm moot)
            if r.unless then
                for _, o in ipairs(nm.reqs) do
                    if o.item == r.unless and (o.have or 0) > 0 then r.skipped = true end
                end
            end
            -- (8.9) marked done by hand: counts as all there
            if r.marked then r.have, r.unknown = math.max(r.have, r.n or 1), nil end
            countable = countable + 1
            if r.skipped or r.have >= (r.n or 1) then met = met + 1 else ready = false end
            sig[#sig + 1] = r.have
        elseif r.ki then
            r.have = 0
            for id in pairs(r.node.ids) do if kis and kis[id] then r.have = 1 end end
            if r.marked then r.have = 1 end
        elseif r.assault and not r.marked and tall.assaults then
            -- (9.0) the Assault log counts once it's been read: 50 missions
            local _, total = tall.assaults()
            if total then
                countable = countable + 1
                if total >= 50 then met = met + 1 else ready = false end
                sig[#sig + 1] = total
            end
        end
    end
    -- (9.1) requirements shown as one row (the three Zeni NM items): each still counts,
    -- and each knows the others
    local groups = {}
    for _, r in ipairs(nm.reqs or {}) do
        if r.group then
            groups[r.group] = groups[r.group] or {}
            local g = groups[r.group]
            g[#g + 1] = r
            r.grp = g
        end
    end
    nm.ready, nm.met, nm.countable = ready and countable > 0, met, countable
    nm.sig = table.concat(sig, ',')
    -- the big count is the main pile, whether it's an item or a currency
    if nm.main then nm.count, nm.count_inv = nm.main.have or 0, nm.main.inv or 0 end
end

-- Work out each weapon's step from the most advanced form in your bags (or key items):
-- the step done from that form, or 'done' when nothing follows it
-- A weapon handed to an NPC to upgrade (Switchstix's Relic stages): until the new weapon is in
-- your bags, the weapon is on that step and waiting. Saved per character as
-- "Gungnir=s2@<ready time>,...".
local waiting = {}
function waiting.all()
    local t = {}
    for name, key, at in tostring(char.data and char.data.relic_wait or ''):gmatch('([^=,]+)=([^@,]+)@(%d+)') do
        t[name] = {key = key, at = tonumber(at)}
    end
    return t
end
function waiting.save(t)
    if not char.data then return end
    local parts = {}
    for name, v in pairs(t) do parts[#parts + 1] = ('%s=%s@%d'):format(name, v.key, v.at) end
    table.sort(parts)
    char.data.relic_wait = table.concat(parts, ',')
    config.save(char.data, 'all')
end
-- Magian trials finished but not yet handed in ("You have completed Trial 1401."): the weapon,
-- the form it was then and the trial. Saved per character as "Rhongomiant=75:1401,...".
function waiting.trials()
    local t = {}
    for name, form, trial in tostring(char.data and char.data.magian_done or ''):gmatch('([^=,]+)=([^:,]+):(%d+)') do
        t[name] = {form = form, trial = tonumber(trial)}
    end
    return t
end
function waiting.save_trials(t)
    if not char.data then return end
    local parts = {}
    for name, v in pairs(t) do parts[#parts + 1] = ('%s=%s:%d'):format(name, v.form, v.trial) end
    table.sort(parts)
    char.data.magian_done = table.concat(parts, ',')
    config.save(char.data, 'all')
end
-- Kill / weapon skill trials in progress, from "Trial 4402: 2 objectives remain."
-- Saved per character as "4402=2,...". Returns objectives left, or nil.
function waiting.trial_left(n, set)
    if not char.data then return nil end
    local t = {}
    for k, v in tostring(char.data.trial_left or ''):gmatch('(%d+)=(%d+)') do t[tonumber(k)] = tonumber(v) end
    if set == nil then return t[n] end
    t[n] = set ~= false and set or nil
    local parts = {}
    for k, v in pairs(t) do parts[#parts + 1] = k .. '=' .. v end
    table.sort(parts)
    char.data.trial_left = table.concat(parts, ',')
    config.save(char.data, 'all')
end
-- A trial step's progress: done, total (total from "Defeat 3 ..." when it says), or nil
function waiting.trial_progress(nm)
    local n = nm and nm.task and tonumber((nm.name or ''):match('Trial (%d+)'))
    local left = n and waiting.trial_left(n)
    if not left then return nil end
    local total
    for _, r in ipairs(nm.reqs or {}) do
        local x = r.text and tonumber(r.text:match('(%d[%d,]*)') and r.text:match('(%d[%d,]*)'):gsub(',', '') or nil)
        if x then total = x break end
    end
    return total and math.max(0, total - left) or nil, total, left
end
-- (8.1) Trials that take a material in parts at the Delivery Crate: trial number -> the material
-- (NMS key, e.g. 'heavymetal'). Saved per character as "2900=heavymetal,...". With no key: all
function waiting.trial_mat(n, key)
    local t = {}
    for k, v in tostring(char.data and char.data.trial_mat or ''):gmatch('(%d+)=([%w_]+)') do t[tonumber(k)] = v end
    if key == nil then return t end
    if not char.data then return t end
    t[n] = key ~= false and key or nil
    local parts = {}
    for k, v in pairs(t) do parts[#parts + 1] = k .. '=' .. v end
    table.sort(parts)
    char.data.trial_mat = table.concat(parts, ',')
    config.save(char.data, 'all')
    return t
end
-- How many of a material are already in the crate: its trial's total less what's left
function tall.mat_deposited(nm)
    nm.trials = nil
    if not char.data then return 0 end
    local dep = 0
    for n, key in pairs(waiting.trial_mat()) do
        if key == nm.key then
            local left = waiting.trial_left(n)
            if left then
                dep = dep + math.max(0, (nm.goal or 0) - left)
                -- (8.8) the trial numbers, for the card
                if n > 0 then nm.trials = nm.trials or {}; nm.trials[#nm.trials + 1] = n end
            end
        end
    end
    if nm.trials then table.sort(nm.trials) end
    return dep
end
-- (8.9) Requirements marked done by hand (//pf done): handed in to an NPC already, so they're no
-- longer in your bags (30,000 Alexandrite to Paparoon...). Per character, "<step key>:<label>|..."
function tall.req_marks()
    local t = {}
    for k in tostring(char.data and char.data.req_done or ''):gmatch('[^|]+') do t[k] = true end
    return t
end
function tall.req_mark(key, label, on)
    if not char.data then return end
    local t = tall.req_marks()
    t[key .. ':' .. label] = on or nil
    local parts = {}
    for k in pairs(t) do parts[#parts + 1] = k end
    table.sort(parts)
    char.data.req_done = table.concat(parts, '|')
    config.save(char.data, 'all')
end
function tall.req_label(r) return r.item or r.ki or r.text end
-- How long until a time, readably ('now' when it's passed)
function waiting.left(at)
    local sec = (at or 0) - os.time()
    if sec <= 0 then return nil end
    if sec < 3600 then return math.ceil(sec / 60) .. 'm' end
    return ('%dh %dm'):format(math.floor(sec / 3600), math.ceil((sec % 3600) / 60))
end

-- (7.3) A weapon leaves your bags for a moment when you trade it to upgrade it (the Magian Moogle
-- takes it, then hands back the next one). For this long after its best form was last seen, a
-- lower one (or none) doesn't move it back: weapon name -> {i = form index, at = os.time()}
local HOLD_SEC = 180
local last_best = {}

local function detect_stages(have, kis)
    local wait = waiting.all()
    local cleared = false
    local trials, tcleared = waiting.trials(), false
    for _, w in ipairs(WEAPONS) do
        local best
        for i, f in ipairs(w.forms) do
            local own = false
            for id in pairs(f.idset or {}) do if have[id] then own = true break end end
            if not own then for id in pairs(f.kiset or {}) do if kis and kis[id] then own = true break end end end
            if own then best = i end
        end
        -- just traded away (see HOLD_SEC): stay on the form it was, unless a better one turns up
        local lb, tnow = last_best[w.name], os.time()
        w.held_away = nil
        if lb and (best or 0) < lb.i and tnow - lb.at < HOLD_SEC then
            best, w.held_away = lb.i, true
        else
            last_best[w.name] = best and {i = best, at = tnow} or nil
        end
        if best and not w.held_away then last_best[w.name].at = tnow end
        w.owned_form = best and w.forms[best].key or nil
        -- the copy you hold of that form: its item id, whether it's in your inventory, its trial
        w.held_id, w.held_inv, w.trial, w.trial_done = nil, false, nil, nil
        if best then
            for id in pairs(w.forms[best].idset or {}) do
                local h = have[id]
                if h then
                    w.held_id, w.held_inv, w.trial, w.trial_done = id, (h.inv or 0) > 0, h.trial, h.trial_done
                    break
                end
            end
        end
        if not best then
            detected[w.name] = first_step(w)
        else
            local key = 'done'
            for _, st in ipairs(w.steps) do
                if st.from == w.owned_form then key = st.key break end
            end
            detected[w.name] = key
        end
        -- a finished Magian trial on the copy you hold (from the chat line, or the item's data);
        -- forgotten once that copy has been upgraded
        w.magian_done = nil
        local td = trials[w.name]
        if td and best and td.form ~= w.owned_form then trials[w.name], tcleared = nil, true
        elseif td and best then w.magian_done = td end
        if not w.magian_done and w.trial and w.trial_done then w.magian_done = {form = w.owned_form, trial = w.trial} end
        -- handed to an NPC: on that step and waiting, until its new weapon is in the bags
        w.waiting = nil
        local p = wait[w.name]
        local st = p and w.step_by[p.key]
        if st then
            local gives, have_it = st.gives or st.key, false
            for i, f in ipairs(w.forms) do
                if f.key == gives then
                    for j = i, #w.forms do if best and best >= j then have_it = true end end
                end
            end
            if have_it then
                wait[w.name], cleared = nil, true   -- collected
            else
                detected[w.name], w.waiting = p.key, p.at
            end
        elseif p then
            wait[w.name], cleared = nil, true
        end
    end
    if cleared then waiting.save(wait) end
    if tcleared then waiting.save_trials(trials) end
end

-------------------------------------------------------------------------------
-- Rendering
-------------------------------------------------------------------------------
-- Text colours (Windower's \cs(r,g,b) codes)
local C = {
    head = '\\cs(255,205,110)', good = '\\cs(110,220,110)', warn = '\\cs(240,210,90)',
    bad  = '\\cs(235,95,95)',   pop  = '\\cs(110,200,245)', dim  = '\\cs(140,145,155)',
    text = '\\cs(230,230,230)', red  = '\\cs(255,60,60)',   redd = '\\cs(150,55,55)',
    nm   = '\\cs(200,170,255)',
}

-- Colour a piece of text, then reset the colour
local function col(c, s) return c .. s .. '\\cr' end
-- The same colours as {r, g, b}, for what the windows draw (gauges, marks, headings)
local RGB = {
    head = {255, 205, 110}, good = {110, 220, 110}, warn = {240, 210, 90}, bad = {235, 95, 95},
    pop = {110, 200, 245}, dim = {140, 145, 155}, text = {230, 230, 230}, red = {255, 60, 60},
    nm = {200, 170, 255}, off = {80, 88, 104},
}
-- One item id from a step's id list (for its icon), or nil
local function first_id(ids)
    local best
    for id in pairs(ids or {}) do if not best or id < best then best = id end end
    return best
end

-- The small + / - at the right of a heading (the whole heading is what you click)
-- (7.4) Every + / - button is drawn like Nexus's bar button: as wide as the wider of - and +, plus
-- 14, and (7.5) 17 tall, the same as Nexus's bar and PREMAforge's Menu / Atma buttons, on any row
-- (a card's, a heading's, the NEXT box's, the bar)
tall.BTN_PAIR, tall.BTN_H = {'+', '-'}, 17
-- The + / - button that minimizes or opens a section (the only thing that does: 6.7)
function tall.btn(key, open)
    if open == nil then open = not tall.is(key) end
    return {button = open and '-' or '+', action = {fold = key}, align = 'right', pair = tall.BTN_PAIR, bh = tall.BTN_H}
end

-- Column widths (in characters) for the wide layout
local NAME_W, SRC_W, TAG_W = 30, 24, 8

-- Pad (or cut, ending with .) a string to exactly w characters, for columns
local function pad(s, w)
    s = tostring(s)
    if #s > w then return s:sub(1, w - 1) .. '.' end
    return s .. string.rep(' ', w - #s)
end


-- flash_on blinks the RED!!! tag of the NM you're targeting; target_name is that NM
local flash_on = false
local target_name

-- The RED!!! tag for a step that needs a red proc (blinking 'proc it' when targeted)
-- (8.0) NMs you've red proc'd, by name -> when: the tag turns green until it dies, you zone, or
-- 10 minutes pass
tall.procd = {}
function tall.is_procd(name)
    local at = name and tall.procd[name]
    if at and os.time() - at > 600 then tall.procd[name] = nil; at = nil end
    return at ~= nil
end
local function red_tag(n)
    if not (settings.red_alerts and n.red) or n.state == 'have' then return '' end
    if tall.is_procd(n.from) then return ' ' .. col(C.good, "RED PROC'D") end
    if target_name == n.from then
        return ' ' .. col(flash_on and C.red or C.warn, 'RED!!! proc it')
    end
    return ' ' .. col(C.red, 'RED!!!')
end

-------------------------------------------------------------------------------
-- Timed NMs (Chukwa, Adze, Minhocao, Fistule and the Lv85/90 ones) take 10-15
-- or 15-20 minutes to respawn after they die. We note when one dies (from the
-- game's defeat message or the chat log) and count down to its window.
-------------------------------------------------------------------------------
local killed = {}   -- NM name -> os.time() it died

-- 'cooling' (can't be up yet), 'window' (may be up), 'up' (window over), or nil (no kill seen)
local function respawn_state(name, rng)
    local t = killed[name]
    if not t or not rng then return nil end
    local ago = os.time() - t
    local lo, hi = rng[1] * 60 - ago, rng[2] * 60 - ago
    if lo > 0 then return 'cooling', lo, hi end
    if hi > 0 then return 'window', lo, hi end
    return 'up', lo, hi
end

-- Seconds -> whole minutes, rounded up, never below 1
local function mins(sec) return math.max(1, math.ceil(sec / 60)) end


-- A full line for the NEXT box
local function respawn_line(name, rng)
    local st, lo, hi = respawn_state(name, rng)
    if st == 'cooling' then
        return col(C.warn, ('respawns in %d-%d min'):format(mins(lo), mins(hi)))
            .. col(C.dim, (' (died %s)'):format(os.date('%H:%M', killed[name])))
    elseif st == 'window' then
        return col(C.pop, 'respawn window open') .. col(C.dim, (': up within %d min'):format(mins(hi)))
    elseif st == 'up' then
        return col(C.good, 'should be up now') .. col(C.dim, (' (died %s)'):format(os.date('%H:%M', killed[name])))
    end
    return col(C.dim, ('timed: respawns %d-%d min after it dies'):format(rng[1], rng[2]))
end

-------------------------------------------------------------------------------
-- Farming flow: each key item's chain as steps in the order you do them.
-- A step is "kill/pop/camp <mob>  >  get <item>  ->  it pops <next NM>".
-------------------------------------------------------------------------------
-- How many steps deep a chain goes under n
local function chain_depth(n)
    local d = 0
    for _, k in ipairs(n.kids or {}) do d = math.max(d, chain_depth(k) + 1) end
    return d
end

-- Steps for a branch, deepest sub-chain first so each item lands right
-- before the NM it pops. `feeds` is what this step's item is used to pop.
local function flow_steps(n, feeds, out, feeds_vc, feeds_at)
    out = out or {}
    if not (settings.compact and n.state == 'have') then
        local kids = {}
        for i, k in ipairs(n.kids or {}) do kids[#kids + 1] = {k = k, i = i, d = chain_depth(k)} end
        table.sort(kids, function(a, b) if a.d ~= b.d then return a.d > b.d end return a.i < b.i end)
        for _, e in ipairs(kids) do flow_steps(e.k, n.from, out, n.vc, n.at) end
    end
    out[#out + 1] = {n = n, feeds = feeds, feeds_vc = feeds_vc, feeds_at = feeds_at}
    return out
end

-- A map square without its brackets: '(I-8)' -> 'I-8'
local function bare(at) return at and (at:gsub('[()]', '')) or nil end

-- Where to go for a step: nearest Veridical Conflux and map square.
-- For an NM that's its ???. When the wiki gives none for a regular mob, the
-- NM its item pops is used instead, marked ~ (you'll be heading there anyway).
-- Returns the text, the conflux number, and whether it was borrowed.
local function where(s)
    local n = s.n
    local vc, at, borrowed = n.vc, bare(n.at), false
    if not vc and not at then vc, at, borrowed = s.feeds_vc, bare(s.feeds_at), true end
    local parts = {}
    if vc then parts[#parts + 1] = '#' .. vc end
    if at then parts[#parts + 1] = at end
    local text = (borrowed and '~' or '') .. table.concat(parts, ' ')
    return text, vc, borrowed
end

-- An NM's own spot for headers: "#2 I-8", or just "F-6" where no conflux is known
local function nm_spot(nm, star)
    local parts = {}
    if nm.vc then parts[#parts + 1] = '#' .. nm.vc .. (star and '*' or '') end
    parts[#parts + 1] = bare(nm.at)
    return table.concat(parts, ' ')
end

-- Old name kept for chat output: the same as where(), without the borrowed flag
local function vc_text(s)
    local text, vc = where(s)
    return text, vc
end

-- Which conflux you're standing nearest, checked every few seconds
-- near: the nearest conflux number, its distance and zone; zone_names: zone id -> name
local near = {n = nil, dist = nil, zone = nil}
local zone_names
-- Work out the nearest conflux from where you stand. Returns true when it changed.
local function update_near()
    if not zone_names then
        zone_names = {}
        for name, id in pairs(zone_ids) do zone_names[id] = name end
    end
    local was = near.n
    near.n, near.dist, near.zone = nil, nil, nil
    local info = windower.ffxi.get_info()
    local zname = info and zone_names[info.zone]
    local list = zname and CONFLUX[zname]
    local me = list and windower.ffxi.get_mob_by_target('me')
    if me and me.x and me.y then
        local best, bd = nil, math.huge
        for _, c in ipairs(list) do
            local dx, dy = me.x - c[2], me.y - c[3]
            local d = math.sqrt(dx * dx + dy * dy)
            if d < bd then best, bd = c[1], d end
        end
        near.n, near.dist, near.zone = best, bd, zname
    end
    return near.n ~= was
end

-- Is this conflux number the one you're nearest, in this NM's zone?
local function is_near(nm, n)
    return n ~= nil and near.n == n and near.zone == nm.zone
end

-------------------------------------------------------------------------------
-- Marks. //pf mark saves where you're standing as the spot for an NM's ???
-- (or a mob's area); steps then show how far it is and which way. Marks are
-- shared by all your characters, in data/marks.xml.
-------------------------------------------------------------------------------
-- Saved as one line: 'Zone|Name|x|y;Zone|Name|x|y...'
local marks_file = config.load('data/marks.xml', {list = ''})
local marks = {}   -- 'Zone|Name' -> {x, y}
for zone, name, x, y in tostring(marks_file.list or ''):gmatch('([^|;]+)|([^|;]+)|([-%d%.]+)|([-%d%.]+)') do
    marks[zone .. '|' .. name] = {tonumber(x), tonumber(y)}
end

-- Write every mark back to data/marks.xml
local function save_marks()
    local parts = {}
    for key, p in pairs(marks) do parts[#parts + 1] = ('%s|%.1f|%.1f'):format(key, p[1], p[2]) end
    table.sort(parts)
    marks_file.list = table.concat(parts, ';')
    config.save(marks_file, 'all')
end

-- The name of the zone you're in, or nil
local function zone_name_now()
    local info = windower.ffxi.get_info()
    local z = info and res.zones[info.zone]
    return z and z.en or nil
end

-- mark_dir is set inside the block, so DIRS stays out of the main chunk's locals
local mark_dir
do
-- The eight compass points, clockwise from north
local DIRS = {'N', 'NE', 'E', 'SE', 'S', 'SW', 'W', 'NW'}

-- "140y NE" from where you stand to a marked spot; nil if it isn't marked or
-- you're not in its zone. x runs west to east and y south to north.
function mark_dir(zone, name)
    if not zone or not name then return nil end
    local p = marks[zone .. '|' .. name]
    if not p or zone_name_now() ~= zone then return nil end
    local me = windower.ffxi.get_mob_by_target('me')
    if not me or not me.x then return nil end
    local dx, dy = p[1] - me.x, p[2] - me.y
    local d = math.sqrt(dx * dx + dy * dy)
    if d < 5 then return 'here' end
    local ang = (math.deg(math.atan2(dx, dy)) + 360) % 360
    return ('%dy %s'):format(math.floor(d + 0.5), DIRS[math.floor((ang + 22.5) / 45) % 8 + 1])
end
end



-- The verb for a step: Camp (timed NM), Pop (has pop items) or Kill. (Abyssea has no lottery
-- spawns: Kur and Sisyphus, once marked so, are timed spawns, 6.6)
local function step_verb(n)
    if n.note == 'timed' then return 'Camp' end
    if n.kids and #n.kids > 0 then return 'Pop' end
    return 'Kill'
end

-- The step to do next: an NM you can pop now, else the first thing left to farm.
-- A timed NM that can't have respawned yet waits until there's nothing else.
local function next_step(steps)
    for i, s in ipairs(steps) do if s.n.state == 'ready' then return i end end
    local waiting
    for i, s in ipairs(steps) do
        local n = s.n
        if n.state == 'away' then return i end
        if n.state == 'need' and not (n.kids and #n.kids > 0) then
            if respawn_state(n.from, n.respawn) == 'cooling' then
                waiting = waiting or i
            else
                return i
            end
        end
    end
    return waiting
end

-- Column widths for a step line: source, where, what you get, what it feeds
local SRC_COL, VC_COL, GET_COL, FEED_COL = 21, 13, 28, 20



-- Items needed for this NM's trade: 50 for Lv80 and Lv85, 75 for Lv90, the
-- material's own amount after that, or //pf goal if one is set
-- What one weapon's trade takes
local function goal_each(nm)
    local o = tonumber(settings.goal_override) or 0
    if nm.task then return nm.goal end
    return o > 0 and o or nm.goal
end
-- The whole pile: weapons that share an NM (Redemption and Rhongomiant on Chloris) each need
-- their own, so two of them on the step need 100 buds
local function goal_of(nm)
    if nm.task then return nm.goal end
    return goal_each(nm) * math.max(1, nm.share or 1)
end

-- What a step needs, in a few words: '13 / 50 Glavoid Shell', 'Trial 1855', '2 / 4 items'
local function step_summary(nm)
    if not nm then return '' end
    if nm.task then
        if nm.main and (nm.main.n or 1) > 1 then
            if nm.main.unknown then return ('? / %s %s (open Currencies 2)'):format(commas(nm.goal), nm.drop[1]) end
            return ('%s / %s %s'):format(commas(nm.count), commas(nm.goal), nm.drop[1])
        end
        if (nm.countable or 0) > 0 then return ('%d / %d items'):format(nm.met or 0, nm.countable) end
        return nm.name
    end
    return ('%s / %s %s'):format(commas(nm.count), commas(goal_of(nm)), nm.drop[1])
end

-- '13 / 50', coloured by progress, plus '(9 in inv)' when some are in other bags
local function count_text(nm)
    if nm.task and not (nm.main and (nm.main.n or 1) > 1) then
        if (nm.countable or 0) == 0 then return col(C.pop, nm.name) end
        local c = nm.ready and C.good or ((nm.met or 0) > 0 and C.warn or C.bad)
        return col(c, ('%d / %d items'):format(nm.met or 0, nm.countable))
    end
    local goal = goal_of(nm)
    if nm.task and nm.main and nm.main.unknown then return col(C.dim, '? / ' .. commas(goal)) end
    local c = (nm.count or 0) >= goal and C.good or ((nm.count or 0) > 0 and C.warn or C.bad)
    local s = col(c, commas(nm.count) .. ' / ' .. commas(goal))
    if nm.deposited then
        local tr = nm.trials and (', Trial ' .. table.concat(nm.trials, ', ')) or ''
        s = s .. col(C.dim, (' (%s in the crate%s)'):format(commas(nm.deposited), tr))
    elseif (nm.count or 0) > (nm.count_inv or 0) and not (nm.main and nm.main.cur) then
        s = s .. col(C.dim, (' (%d in inv)'):format(nm.count_inv or 0))
    end
    return s
end

-- How many of an NM's pop key items you hold, and how many it needs
local function kis_got(nm)
    local got = 0
    for _, k in ipairs(nm.kids) do if k.state == 'have' then got = got + 1 end end
    return got, #nm.kids
end

-- The NM (or material) a weapon needs now, and its stage (nil NM when it's done)
local function current_nm(w)
    local st = stage_of(w)
    return (st ~= 'done') and NMS[w.nm[st]] or nil, st
end

-- The NMs to show. Each weapon contributes the NM for the stage it's on; in
-- full mode, also the NMs for its later stages (shown short, as "later").
-- Weapons sharing an NM share its section. Also returns the weapons that are done.
local function active_nms()
    local info = windower.ffxi.get_info() or {}
    local seen, list, done = {}, {}, {}
    -- Add a weapon's NM to the list (one section per NM, however many weapons share it)
    local function add(key, w, later)
        local nm = NMS[key]
        local g = seen[key]
        if not g then
            g = {nm = nm, weapons = {}, later = true}
            seen[key] = g
            nm.share = 0
            if not settings.only_in_zone or not nm.zone or zone_ids[nm.zone] == info.zone then list[#list + 1] = g end
        end
        if not later then g.later = false; nm.share = (nm.share or 0) + 1 end
        table.insert(g.weapons, w.name .. (later and (' (' .. nm.stage .. ', later)') or ''))
        g.ws = g.ws or {}
        table.insert(g.ws, w)
    end
    -- Each weapon: its current stage, and in full mode the stages after it
    for _, w in ipairs(selected_weapons()) do
        local st = stage_of(w)
        if st == 'done' then
            done[#done + 1] = w.name
        else
            add(w.nm[st], w, false)
            if full_mode() then
                local s = stage_after(w, st)
                while s ~= 'done' do add(w.nm[s], w, true); s = stage_after(w, s) end
            end
        end
    end
    -- Current stages first, then later ones, each in stage order
    table.sort(list, function(a, b)
        if a.later ~= b.later then return not a.later end
        if a.nm.order ~= b.nm.order then return a.nm.order < b.nm.order end
        return a.nm.name < b.nm.name
    end)
    return list, done
end



-- When bags were last searched, the key items found then, and whether you're
-- targeting an NM that needs a red proc (for the blinking tag)
local last_scan = 0
local last_kis = {}   -- key item ids you hold, from the last search
local any_red_targeted = false

-------------------------------------------------------------------------------
-- Red proc helper: which weapon skills trigger a red proc, which of them you
-- can use right now, and what the chat log has said about your target
-------------------------------------------------------------------------------
-- The 13 weapon skills that can red proc in Abyssea, by element (none is Water)
local RED_WS = {
    {el = 'Fire',      ws = {{'Red Lotus Blade', 'Sword'}}},
    {el = 'Ice',       ws = {{'Freezebite', 'Great Sword'}}},
    {el = 'Wind',      ws = {{'Cyclone', 'Dagger'}, {'Tachi: Jinpu', 'Great Katana'}}},
    {el = 'Earth',     ws = {{'Earth Crusher', 'Staff'}}},
    {el = 'Lightning', ws = {{'Raiden Thrust', 'Polearm'}}},
    {el = 'Light',     ws = {{'Seraph Blade', 'Sword'}, {'Seraph Strike', 'Club'},
                             {'Tachi: Koki', 'Great Katana'}, {'Sunburst', 'Staff'}}},
    {el = 'Dark',      ws = {{'Shadow of Death', 'Scythe'}, {'Energy Drain', 'Dagger'}, {'Blade: Ei', 'Katana'}}},
}
-- Words the chat log uses for each element -> the element's name
local EL_WORDS = {fire = 'Fire', ice = 'Ice', wind = 'Wind', earth = 'Earth', lightning = 'Lightning',
                  thunder = 'Lightning', water = 'Water', light = 'Light', dark = 'Dark', darkness = 'Dark'}
-- Element -> its red proc weapon skills
local RED_BY_EL = {}
for _, e in ipairs(RED_WS) do RED_BY_EL[e.el] = e.ws end

-- What the log has told us, by mob id: weakness element, red proc landed
local fiend = {}   -- id -> {el = 'Ice', red = true, name = 'Hedetet', at = os.time()}

-- Red proc weapon skills you can use with what you have equipped now
-- my_red_ws is set inside the block; it's only re-checked every 2 seconds
local my_red_ws
do
-- The last result, and when it was worked out
local my_red_cache, my_red_at = {}, 0
function my_red_ws()
    if os.time() - my_red_at < 2 then return my_red_cache end
    my_red_at = os.time()
    local known = {}
    local ab = windower.ffxi.get_abilities()
    -- The weapon skills you know right now (they change with the weapon you hold)
    for _, id in ipairs(ab and ab.weapon_skills or {}) do
        local w = res.weapon_skills[id]
        if w then known[lc(w.en)] = true end
    end
    local out = {}
    -- Keep the red proc ones
    for _, e in ipairs(RED_WS) do
        for _, w in ipairs(e.ws) do
            if known[lc(w[1])] then out[#out + 1] = {name = w[1], el = e.el, kind = w[2]} end
        end
    end
    my_red_cache = out
    return out
end
end

-- Your target (or battle target), and what the log has said about it
local function current_fiend()
    local t = windower.ffxi.get_mob_by_target('t') or windower.ffxi.get_mob_by_target('bt')
    if not t then return nil end
    local f = fiend[t.id]
    -- forget a fiend that died, or one we heard about long ago (it may have respawned)
    if f and ((t.hpp or 100) == 0 or os.time() - f.at > 600 or f.name ~= t.name) then
        fiend[t.id], f = nil, nil
    end
    return t, f
end

-- Join items into lines no longer than `width`, the first one starting with `lead`
local function wrap_list(items, lead, width, color)
    local out, line, plain = {}, col(C.dim, lead), lead
    local indent = string.rep(' ', #lead)
    for i, it in ipairs(items) do
        local piece = it .. (i < #items and ', ' or '')
        if #plain + #piece > width and #plain > #lead then
            out[#out + 1] = line
            line, plain = col(C.dim, indent), indent
        end
        line, plain = line .. col(color or C.text, piece), plain .. piece
    end
    out[#out + 1] = line
    return out
end

-- The section at the bottom of the window. Shown while any NM you're working
-- on still has a key item that needs a red proc.
local function red_section(groups, width)
    if not settings.red_alerts then return nil end
    -- NMs you still need a red proc on: NM name -> the key item it gives
    local need = {}
    for _, g in ipairs(groups) do
        if not g.later then
            for _, ki in ipairs(g.nm.kids) do
                if ki.red and ki.state ~= 'have' then need[ki.from] = ki end
            end
        end
    end
    if next(need) == nil then return nil end

    -- The red proc weapon skills: for your target's weakness when it's known (from the chat
    -- log, with the Abyssite of Discernment), else the ones the weapon in your hand can do
    local L = {col(C.red, 'RED PROC')}
    -- without the Abyssite of Discernment the log never names a weakness
    if not tall.discern then
        tall.discern = {}
        for id, k in pairs(res.key_items) do if lc(k.en) == 'abyssite of discernment' then tall.discern[id] = true end end
    end
    local has_d = false
    for id in pairs(tall.discern) do if last_kis[id] then has_d = true end end
    if next(tall.discern) and not has_d and next(last_kis) then
        L[#L + 1] = col(C.warn, 'No Abyssite of Discernment: weaknesses won\'t show')
        L[#L + 1] = col(C.dim, 'from the quest Emissaries of God (Heroes of Abyssea)')
    end
    local mine = my_red_ws()
    local t, f = current_fiend()
    if t and ((f and f.red) or tall.is_procd(t.name)) then
        L[#L + 1] = col(C.good, 'Red proc landed: the key item will drop')
    elseif t and f and f.el then
        local list = RED_BY_EL[f.el]
        if not list then
            L[#L + 1] = col(C.dim, 'weak to ') .. col(C.head, f.el) .. col(C.dim, ': no weapon skill red procs ' .. f.el)
        else
            local names = {}
            for _, w in ipairs(list) do names[#names + 1] = w[1] .. ' (' .. w[2] .. ')' end
            for _, l in ipairs(wrap_list(names, 'weak to ' .. f.el .. ': ', width, C.head)) do L[#L + 1] = l end
            local have = {}
            for _, m in ipairs(mine) do if m.el == f.el then have[#have + 1] = m.name end end
            if #have > 0 then
                for _, l in ipairs(wrap_list(have, 'use now: ', width, C.good)) do L[#L + 1] = l end
            else
                local kinds = {}
                for _, w in ipairs(list) do kinds[#kinds + 1] = w[2] end
                for _, l in ipairs(wrap_list(kinds, 'not on this weapon; swap to ', width, C.warn)) do L[#L + 1] = l end
            end
        end
    elseif #mine > 0 then
        local names = {}
        for _, m in ipairs(mine) do names[#names + 1] = m.name .. ' (' .. m.el .. ')' end
        for _, l in ipairs(wrap_list(names, 'yours now: ', width)) do L[#L + 1] = l end
    else
        L[#L + 1] = col(C.warn, 'no red proc weapon skill on this weapon')
    end
    return L
end

-------------------------------------------------------------------------------
-- Tall layout (B): big count, a NEXT box with the one thing to do now, one
-- line per key item, and the steps for one key item (click another to switch)
-------------------------------------------------------------------------------
-- Steps done / total over a key item's whole chain (anything under an item
-- you hold counts as done)
local function progress(n, up)
    local covered = up or n.state == 'have'
    local d, t = covered and 1 or 0, 1
    for _, k in ipairs(n.kids or {}) do
        local a, b = progress(k, covered)
        d, t = d + a, t + b
    end
    return d, t
end

-- Each key item's steps, and the best next step for this NM: something you
-- can pop now beats farming, and the conflux you're at beats travelling
local function plan(nm)
    local list, best, bscore = {}, nil, -1
    for i, ki in ipairs(nm.kids) do
        local e = {ki = ki, i = i}
        e.done, e.total = progress(ki)
        if ki.state ~= 'have' then
            e.steps = flow_steps(ki, nm.name, nil, nm.vc, nm.at)
            e.nxt = next_step(e.steps)
            if e.nxt then
                local s = e.steps[e.nxt]
                local _, vc = where(s)
                local score = ((s.n.state == 'ready' or s.n.state == 'away') and 2 or 0) + (is_near(nm, vc) and 1 or 0)
                if score > bscore then best, bscore = e, score end
            end
        end
        list[#list + 1] = e
    end
    return list, best
end

-- Conflux + square for a step, with * on the conflux you're at
local function star_where(s, nm)
    local text, vc = where(s)
    if is_near(nm, vc) then text = text:gsub('#' .. vc, '#' .. vc .. '*', 1) end
    return text, is_near(nm, vc)
end

-- How wide the tall layout is
local TALL_W = 44   -- characters

-- The NEXT box of the tall layout: the one step to do now for this NM
-- title: the key item you picked to work on ("NEXT: Mossy adamantoise shell"), else just NEXT
local function next_box(nm, best, title)
    local L = {}
    -- The box's first line: NEXT, with a note on the right
    -- (the note goes in L.right, drawn right-aligned beside the title so a long title can't hit it)
    local function head(right, rc)
        L[#L + 1] = col(C.pop, title and ('NEXT: ' .. title) or 'NEXT')
        L.right = right and col(rc, right) or nil
    end

    -- An NM with no pop items (Fistule): camp its spawn point
    if nm.timed then
        head()
        L[#L + 1] = col(C.text, pad('Camp ' .. nm.name, 22)) .. col(is_near(nm, nm.vc) and C.good or C.head,
            'spawn ' .. nm_spot(nm, is_near(nm, nm.vc)))
        L[#L + 1] = respawn_line(nm.name, nm.respawn)
        local d = mark_dir(nm.zone, nm.name)
        if d then L[#L + 1] = col(C.dim, 'spawn point is ') .. col(C.good, d) end
        L[#L + 1] = col(C.dim, 'no pop items: pull the NM Guimauve')
        L[#L + 1] = col(C.dim, '(G-4, #6) next to it to make it pop')
        return L
    end

    -- Every key item in hand: pop the NM itself
    if not best then
        head("ready", C.good)
        L[#L + 1] = col(C.text, pad('Pop ' .. nm.name, 22)) .. col(is_near(nm, nm.vc) and C.good or C.head,
            '??? ' .. nm_spot(nm, is_near(nm, nm.vc)))
        L[#L + 1] = col(C.good, 'all key items in hand: examine the ???')
        local d = mark_dir(nm.zone, nm.name)
        if d then L[#L + 1] = col(C.dim, '??? is ') .. col(C.good, d) end
        return L
    end

    -- Otherwise the best next step: where to go (the heading says if you're there already)
    local s = best.steps[best.nxt]
    local n = s.n
    local wtext, here = star_where(s, nm)
    local _, vc = where(s)
    head(here and "you're here" or (vc and ('warp to #' .. vc) or nil), here and C.good or C.head)

    -- The item is in another bag: move it
    if n.state == 'away' then
        L[#L + 1] = col(C.text, 'Move ' .. n.label)
        L[#L + 1] = col(C.dim, 'from ' .. n.where .. ' to your inventory')
    else
        -- Pop an NM (with the items to trade and whether you have them) or kill/camp a mob
        local is_pop = n.kids and #n.kids > 0
        L[#L + 1] = col(C.text, pad(step_verb(n) .. ' ' .. n.from, 22))
            .. col(here and C.good or C.head, (is_pop and '??? ' or '') .. wtext)
        local d = mark_dir(nm.zone, n.from)
        if d then
            L[#L + 1] = col(C.dim, is_pop and '??? is ' or 'spot is ') .. col(C.good, d)
        elseif here and is_pop then
            L[#L + 1] = col(C.dim, 'stand at the ??? and //pf mark to save it')
        end
        if is_pop then
            for k, kid in ipairs(n.kids) do
                local tag
                if kid.state == 'have' then tag = col(C.good, '[x] have')
                elseif kid.state == 'away' then tag = col(C.warn, '[~] in ' .. kid.where)
                else tag = col(C.bad, '[ ] need') end
                L[#L + 1] = col(C.dim, k == 1 and 'trade ' or '      ') .. col(C.text, pad(kid.label, 22)) .. tag
            end
        elseif n.respawn then
            L[#L + 1] = respawn_line(n.from, n.respawn)
        elseif n.hint then
            L[#L + 1] = col(C.dim, n.hint .. ': kill them until it appears')
        end
        L[#L + 1] = col(C.dim, 'get   ') .. col(n.ki and C.pop or C.text, n.label .. (n.ki and ' (KI)' or ''))
    end

    -- What the item leads to: the NM itself, or the next NM up the chain
    if n == best.ki then
        L[#L + 1] = col(C.dim, 'then  -> ') .. col(C.nm, nm.name .. ' (??? ' .. bare(nm.at) .. ')')
    elseif s.feeds == best.ki.from then
        L[#L + 1] = col(C.dim, 'then  -> ' .. s.feeds .. ' -> ') .. col(C.pop, best.ki.label)
    else
        L[#L + 1] = col(C.dim, 'then  -> ' .. s.feeds .. ' -> ... -> ') .. col(C.pop, best.ki.label)
    end
    -- Remind you to red proc when the key item needs one
    if n.red and settings.red_alerts and n.state ~= 'have' then
        if tall.is_procd(n.from) then
            L[#L + 1] = col(C.good, "RED PROC'D") .. col(C.dim, '  the key item will drop')
        else
            L[#L + 1] = red_tag(n):gsub('^ ', '') .. col(C.dim, '  to be sure of the key item')
        end
    end
    return L
end

-------------------------------------------------------------------------------
-- Kill log. Kills of each stage NM (Chloris, Glavoid...) and how many of its
-- upgrade item turned up within 3 minutes of a kill, per character. From that,
-- an estimate of the kills (and, from this session's pace, time) left.
-------------------------------------------------------------------------------
local STAGE_NM_NAMES = {}   -- 'Chloris' -> 'chloris'
for key, nm in pairs(NMS) do
    if not nm.material then STAGE_NM_NAMES[nm.name] = key end
end

local session_kills = {}    -- NM key -> {os.time() of each kill this session}
local last_kill_at = {}     -- NM key -> os.time() of the last kill

-- This character's kill log: NM key -> {kills, items}, from 'key|kills|items;...'
local function killlog()
    local map = {}
    if not char.data then return map end
    for key, k, it in tostring(char.data.killlog or ''):gmatch('([^|;]+)|(%d+)|(%d+)') do
        map[key] = {kills = tonumber(k), items = tonumber(it)}
    end
    return map
end

-- Write the kill log back to the character's file
local function save_killlog(map)
    local parts = {}
    for key, v in pairs(map) do parts[#parts + 1] = ('%s|%d|%d'):format(key, v.kills, v.items) end
    table.sort(parts)
    char.data.killlog = table.concat(parts, ';')
    config.save(char.data, 'all')
end

-- A stage NM died: count it
local function record_kill(name)
    local key = STAGE_NM_NAMES[name]
    if not key or not char.data then return end
    local map = killlog()
    local v = map[key] or {kills = 0, items = 0}
    v.kills = v.kills + 1
    map[key] = v
    save_killlog(map)
    last_kill_at[key] = os.time()
    session_kills[key] = session_kills[key] or {}
    table.insert(session_kills[key], os.time())
end

-- Your count of an NM's item went up: if it's soon after a kill, it's a drop
local function record_drop(nm, gained)
    local t = last_kill_at[nm.key]
    if not t or os.time() - t > 180 or not char.data then return end
    local map = killlog()
    local v = map[nm.key] or {kills = 0, items = 0}
    v.items = v.items + gained
    map[nm.key] = v
    save_killlog(map)
end



-------------------------------------------------------------------------------
-- Counts on your other characters, for items you can trade between them
-- (Heavy Metal; anything not Rare/Ex). Each character's counts are kept in a
-- shared file, so they're as of that character's last login.
-------------------------------------------------------------------------------
-- Saved as 'Char|nmkey|count;...' and read into shared
local shared_file = config.load('data/shared_counts.xml', {list = ''})
local shared = {}   -- 'Char|nmkey' -> count
for who, key, n in tostring(shared_file.list or ''):gmatch('([^|;]+)|([^|;]+)|(%d+)') do
    shared[who .. '|' .. key] = tonumber(n)
end

-- Can this NM's item be traded between characters? Heavy Metal is marked so in
-- its data; otherwise the item must not be Ex (the game's 0x4000 flag).
local function nm_tradeable(nm)
    if nm.tradeable ~= nil then return nm.tradeable end
    local ok = false
    local band = bit and bit.band
    local any = false
    for id in pairs(nm.drop_node and nm.drop_node.ids or {}) do
        local it = res.items[id]
        any = true
        if band and it and type(it.flags) == 'number' and band(it.flags, 0x4000) == 0 then ok = true end
    end
    if any then nm.tradeable = ok end   -- decide once the item ids are known
    return ok
end

-- Store this character's counts of tradeable items (when they change)
local function share_counts()
    if not char.name then return end
    local changed = false
    for key, nm in pairs(NMS) do
        if nm_tradeable(nm) then
            local k = char.name .. '|' .. key
            local n = nm.count or 0
            if (shared[k] or 0) ~= n then
                shared[k] = n > 0 and n or nil
                changed = true
            end
        end
    end
    if changed then
        local parts = {}
        for k, n in pairs(shared) do parts[#parts + 1] = k .. '|' .. n end
        table.sort(parts)
        shared_file.list = table.concat(parts, ';')
        config.save(shared_file, 'all')
    end
end

-- "+300 on Valdmule = 1,420 / 1,500", or nil
local function others_line(nm)
    if not nm_tradeable(nm) or not char.name then return nil end
    local total, who = 0, {}
    for k, n in pairs(shared) do
        local name, key = k:match('^(.-)|(.*)$')
        if key == nm.key and name ~= char.name and n > 0 then
            total = total + n
            who[#who + 1] = name .. ' ' .. n
        end
    end
    if total == 0 then return nil end
    local all, goal = (nm.count or 0) + total, goal_of(nm)
    return col(C.dim, '+' .. total .. ' on ' .. table.concat(who, ', ') .. ' = ')
        .. col(all >= goal and C.good or C.warn, ('%d / %d'):format(all, goal))
end

-------------------------------------------------------------------------------
-- Abyssea time. The game says "Your visitant status will wear off in 25
-- minutes." now and then; each line sets the clock, and it counts down between.
-------------------------------------------------------------------------------
-- ends: os.time() your Abyssea time runs out; warned: which alerts have gone off
local visit = {ends = nil, warned = {}}

-- Seconds of Abyssea time left, or nil when it isn't known
local function visit_left()
    if not visit.ends then return nil end
    return math.max(0, visit.ends - os.time())
end

-- Header text: plain (for padding) and coloured. Empty when not known.
-- Leaving Abyssea with under 5 minutes left means an hour before you can go
-- back in, so between 10 and 5 minutes it also counts down to that point.
local function visit_tag()
    local left = visit_left()
    if not left then return '', '' end
    local text = (left < 60 and (left .. 's') or (math.ceil(left / 60) .. 'm'))
    if left <= 600 and left > 300 then
        text = text .. ' (leave in ' .. math.ceil((left - 300) / 60) .. 'm)'
    elseif left <= 300 and left > 0 then
        text = text .. ' (1h lockout)'
    end
    local c = left <= 300 and C.bad or (left <= 600 and C.warn or C.good)
    return 'Time: ' .. text, col(C.dim, 'Time: ') .. col(c, text)
end

-- The header buttons: the three side windows (green while on) and minimize
-- In an Abyssea zone (or //pf empy on): when the Abyssea helpers show (the Atma, Procs and
-- Lights buttons, and the RED PROC section)
function tall.abyssea()
    if settings.empy_buttons then return true end
    local info = windower.ffxi.get_info() or {}
    local z = info.zone and res.zones[info.zone]
    return z ~= nil and (z.en or z.english or ''):find('^Abyssea') ~= nil
end

local function header_buttons()
    local b = {{label = 'Menu', on = false, action = {cmd = 'pf menu'}}}
    -- a Prime weapon on the list: an ROE button for the Peculiar Foes window
    for _, w in ipairs(selected_weapons()) do
        if w.family == 'Prime' then
            b[#b + 1] = {label = 'ROE', on = settings.roe and settings.roe.visible, action = {cmd = 'pf roe4'}}
            break
        end
    end
    -- Atma, Procs and Lights are for Abyssea: only in an Abyssea zone, unless //pf empy on
    if tall.abyssea() then
        b[#b + 1] = {label = 'Atma',   on = settings.atma.visible,   action = {cmd = 'pf atma'}}
        b[#b + 1] = {label = 'Procs',  on = settings.procs.visible,  action = {cmd = 'pf procs'}}
        b[#b + 1] = {label = 'Lights', on = settings.lights.visible, action = {cmd = 'pf lights'}}
    end
    -- (6.8: the - / + is on the PREMA Forge bar)
    return b
end

-- The header's text: Abyssea time, then the conflux you're at (or how many weapons)
local function header_text(wcount, with_near)
    local right
    if with_near and near.n and settings.near_rate > 0 then
        right = col(C.dim, 'Loc: ') .. col(C.good, ('#%d* %dy'):format(near.n, math.floor(near.dist + 0.5)))
    else
        right = wcount == 0 and col(C.warn, 'pick a weapon') or ''
    end
    local tplain, tcol = visit_tag()
    return (tplain ~= '' and (tcol .. '   ') or '') .. right
end

-- Split text into lines that fit px pixels of the game font
local function wrap(text, px)
    local lines, cur = {}, ''
    for word in tostring(text or ''):gmatch('%S+') do
        local try = (cur == '') and word or (cur .. ' ' .. word)
        if cur ~= '' and ui.width(try) > px then
            lines[#lines + 1] = cur
            cur = word
        else
            cur = try
        end
    end
    if cur ~= '' then lines[#lines + 1] = cur end
    return lines
end

-- A notes section under a card: a NOTES heading that minimizes it (key: 'notes:<nm>')
-- A minimizable heading in a side window. starts_closed: the key in the fold list means open.
-- Returns whether the section is open.
function tall.head(d, text, key, starts_closed, right)
    local set = tall.is(key)
    local open = starts_closed and set or (not set)
    local row = {{m = text}}
    if right then row[#row + 1] = {m = right, align = 'right'} end
    row[#row + 1] = tall.btn(key, open)
    d:row(row, {action = {fold = key}, button_only = true, plain = text .. (right and ('  ' .. right) or '') .. col(C.dim, open and '  [-]' or '  [+]')})
    return open
end

function tall.notes(d, nm, W)
    if not nm.info or #nm.info == 0 then return end
    local k = 'notes:' .. nm.key
    d:gap(2)
    d:row({{m = col(C.dim, 'NOTES')}, tall.btn(k)},
          {action = {fold = k}, button_only = true, plain = col(C.dim, 'NOTES' .. (tall.is(k) and '  [+]' or '  [-]'))})
    if tall.is(k) then return end
    for _, l in ipairs(nm.info) do
        for _, part in ipairs(wrap(l, W)) do d:line(col(C.dim, part)) end
    end
end


-- A step that's a task (Relic, Mythic, Ergon, Aeonic, Oboro): the weapon or main item's
-- icon, the step's name and stage, the main pile big on the right with a gauge, then
-- a NEEDS box with every requirement (items counted from your bags, key items, notes)
-- An item or currency requirement: whether it's met and what the count column says
local function req_state(r)
    local n, have = r.n or 1, r.have or 0
    if r.skipped then return true, 'not needed' end
    if r.marked then return true, 'done' end
    if r.unknown then return false, '? / ' .. commas(n) end
    local ok = have >= n
    return ok, (n > 1) and (commas(have) .. ' / ' .. commas(n)) or (ok and 'have' or 'need')
end

-- (9.0) The Assault log (Mythic: every Assault mission in the five logs). The game sends the
-- missions you've completed in packet 0x056 (type 0x00C0, "Completed Assaults": a flag per
-- mission), at login and when you zone. Read as ten missions per area, in this order. Kept
-- per character as the flags in hex.
tall.ASSAULT_AREAS = {'Leujaoam', 'Mamool Ja T.G.', 'Lebros Cavern', 'Periqia', 'Ilrusi Atoll'}
do
    local okp, packets = pcall(require, 'packets')
    function tall.assault_read(data)
        if not okp then return false end
        local ok, p = pcall(packets.parse, 'incoming', data)
        if not ok or type(p) ~= 'table' or p['Type'] ~= 0x00C0 or type(p['Completed Assaults']) ~= 'string' then return false end
        local hex = (p['Completed Assaults']:gsub('.', function(c) return ('%02x'):format(c:byte()) end))
        if not char.data or char.data.assaults == hex then return false end
        char.data.assaults = hex
        config.save(char.data, 'all')
        return true
    end
end
-- (9.3) Duties, Tasks, and Deeds wants every Assault done AGAIN, each one recorded by trading
-- that area's log (from Paparoon) to the Rune of Release at the end. The log item keeps the
-- record itself: its help text shows a row of 10 marks. So the count comes from the five log
-- items in your bags (their item data), not from the game's list of Assaults you've ever done.
tall.ASSAULT_LOGS = {'Leujaoam Log', 'Mamool Ja Journal', 'Lebros Chronicle', 'Periqia Diary', 'Ilrusi Ledger'}
tall.ASSAULT_LONG = {'Leujaoam observation log', 'Mamool Ja battle journal', 'Lebros exploration chronicle',
    'Periqia adventure diary', 'Ilrusi travel ledger'}
-- (9.4) each area's ten missions, Private Second Class to First Lieutenant (BG Wiki's Assault
-- Missions Chart). The squares go left to right in this order.
tall.ASSAULT_RANKS = {'PSC', 'PFC', 'SP', 'LC', 'C', 'S', 'SM', 'CS', 'SL', 'FL'}
tall.ASSAULT_MISSIONS = {
    {'Leujaoam Cleansing', 'Orichalcum Survey', 'Escort Professor Chanoix', 'Shanarha Grass Conservation',
     'Counting Sheep', 'Supplies Recovery', 'Azure Experiments', 'Imperial Code', 'Red Versus Blue', 'Bloody Rondo'},
    {'Imperial Agent Rescue', 'Preemptive Strike', 'Sagelord Elimination', 'Breaking Morale', 'The Double Agent',
     'Imperial Treasure Retrieval', 'Blitzkrieg', 'Marids in the Mist', 'Azure Ailments', 'The Susanoo Shuffle'},
    {'Excavation Duty', 'Lebros Supplies', 'Troll Fugitives', 'Evade and Escape', 'Siegemaster Assassination',
     'Apkallu Breeding', 'Wamoura Farm Raid', 'Egg Conservation', 'Operation: Black Pearl', 'Better Than One'},
    {'Seagull Grounded', 'Requiem', 'Saving Private Ryaaf', 'Shooting Down the Baron', 'Building Bridges',
     'Stop the Bloodshed', 'Defuse the Threat', 'Operation: Snake Eyes', 'Wake the Puppet', 'The Price is Right'},
    {'Golden Salvage', 'Lamia No.13', 'Extermination', 'Demolition Duty', 'Searat Salvation', 'Apkallu Seizure',
     'Lost and Found', 'Deserter', 'Desperately Seeking Cephalopods', "Bellerophon's Bliss"},
}
-- the first mission not recorded yet in an area: name, rank
function tall.assault_next(per, a)
    for m = 1, 10 do
        if not per[a].bits[m] then return tall.ASSAULT_MISSIONS[a][m], tall.ASSAULT_RANKS[m] end
    end
end
tall.ledger_ext = {}     -- area index -> the log's raw item data, from the last bag search
function tall.ledger_ids()
    if tall.ledger_id_set then return tall.ledger_id_set end
    local set, want = {}, {}
    for a, name in ipairs(tall.ASSAULT_LOGS) do want[name:lower()] = a; want[tall.ASSAULT_LONG[a]:lower()] = a end
    for id, it in pairs(res.items) do
        local a = want[(it.en or ''):lower()] or want[(it.enl or ''):lower()]
        if a then set[id] = a end
    end
    tall.ledger_id_set = set
    return set
end
-- {done per area (5), total done}, or nil when none of the five logs is in your bags.
-- Assumed: the 10 marks are the first 10 bits of the item's data (bit 0 = the lowest-rank
-- mission). //pf ledgers shows the raw data to check that against the help text.
function tall.assaults()
    local per, total, any = {}, 0, false
    for a = 1, 5 do
        local ext = tall.ledger_ext[a]
        per[a] = {n = 0, bits = {}, have = ext ~= nil}
        if ext then any = true end
        local b1, b2 = (ext or ''):byte(1, 2)
        local v = (b1 or 0) + (b2 or 0) * 256
        for m = 1, 10 do
            local on = math.floor(v / 2 ^ (m - 1)) % 2 == 1
            per[a].bits[m] = on
            if on then per[a].n = per[a].n + 1; total = total + 1 end
        end
    end
    if not any then return nil end
    return per, total
end

-- (9.0) The requirement a step's card follows: the one you clicked in NEEDS (saved per
-- character), else the first one still to get. The card's count, the PREMA Forge bar and the
-- minimized line all show that one. Returns the requirement and its count, goal, label, unknown.
function tall.req_count(r)
    if r.grp then
        -- (9.1) a group: how many of its items you have
        local got = 0
        for _, m in ipairs(r.grp) do if (req_state(m)) then got = got + 1 end end
        return got, #r.grp, r.group
    end
    if r.item then
        local ok = req_state(r)
        if r.via and not ok then
            local v = currency.get(r.via)
            return v or 0, r.via_n or 1, r.via, v == nil
        end
        return r.have or 0, r.n or 1, r.item, r.unknown
    elseif r.ki then
        return (r.have or 0) > 0 and 1 or 0, 1, r.ki
    elseif r.assault then
        local _, total = tall.assaults()
        if r.marked then return 50, 50, 'Assault missions' end
        return total or 0, 50, 'Assault missions', total == nil
    end
    return r.marked and 1 or 0, 1, r.text
end
function tall.req_ok(r)
    if r.grp then
        local c, g = tall.req_count(r)
        return c >= g
    end
    if r.item then return (req_state(r)) end
    if r.ki then return (r.have or 0) > 0 or r.marked end
    if r.assault then
        local c, g = tall.req_count(r)
        return c >= g
    end
    return r.marked == true
end
function tall.focus(nm)
    if not nm.task or not nm.reqs then return nil end
    -- (9.7) a requirement that comes before all the rest (Captain rank and An Imperial Heist,
    -- before the Mythic items): followed until it's marked done, whatever was clicked
    for k, r in ipairs(nm.reqs) do
        if r.first and not r.marked then return r, k end
    end
    local saved = char.data and (',' .. tostring(char.data.req_focus or '')):match(',' .. nm.key:gsub('%p', '%%%0') .. '=(%d+)')
    local i = tonumber(saved)
    if i and nm.reqs[i] and not tall.req_ok(nm.reqs[i]) then return nm.reqs[i], i end
    -- else the first one left that can be counted (plain text lines are skipped)
    for k, r in ipairs(nm.reqs) do
        if (r.item or r.ki or r.assault) and not tall.req_ok(r) then return r, k end
    end
    return nil
end
function tall.set_focus(key, i)
    if not char.data then return end
    local t = {}
    for k, v in tostring(char.data.req_focus or ''):gmatch('([^=,]+)=(%d+)') do t[k] = v end
    t[key] = i and tostring(i) or nil
    local parts = {}
    for k, v in pairs(t) do parts[#parts + 1] = k .. '=' .. v end
    table.sort(parts)
    char.data.req_focus = table.concat(parts, ',')
    config.save(char.data, 'all')
end

-- A card's summary line: which weapon, which step, and what it takes
--   "Rhongomiant - Lv80 - 50x 2Lf. Chloris Bud", "Bravura - Stage 1 - 3x 100 Byne Bill",
--   "Apocalypse - Lv80 - Trial 1855", "Redemption, Rhongomiant - Lv80 - 50x ..."
-- What to do next on a step, as one short plain line (slim / minimized cards):
--   an NM: the NEXT box's action ("Pop Cannered Noz ??? #4 F-6"); a step: its first missing
--   requirement ("get Wootz Ingot", "get 723,596 more Gallimaufry", the trial's objective)
local function next_action(nm)
    -- (an NM's route is worked out again at most every 2 seconds: minimized cards redraw often)
    tall.na = tall.na or {}
    local c = tall.na[nm.key]
    if c and os.clock() - c.t < 2 and c.sig == (nm.sig or '') .. tostring(nm.count) then return c.v end
    local v = tall.next_action_raw(nm)
    tall.na[nm.key] = {t = os.clock(), v = v, sig = (nm.sig or '') .. tostring(nm.count)}
    return v
end
function tall.next_action_raw(nm)
    local function plain(m) return (m:gsub('\\cs%(%d+,%d+,%d+%)', ''):gsub('\\cr', ''):gsub('%s+', ' '):gsub('^ ', ''):gsub(' $', '')) end
    if nm.task then
        if nm.ready then return 'everything is here: ' .. (nm.where or 'make the trade') end
        -- (9.0) the requirement the card follows
        local fr = tall.focus(nm)
        if fr then
            local c, g, label, u = tall.req_count(fr)
            if u then return 'check Currencies for your ' .. label end
            if fr.via then return ('get %s more %s (%s, %s)'):format(short(math.max(0, g - c)), label, fr.item, fr.via_where or '') end
            if fr.grp then return ('get %d more %s (%s)'):format(g - c, label, fr.group_where or '') end
            if fr.assault then
                local per = tall.assaults()
                if per then
                    for a, area in ipairs(tall.ASSAULT_AREAS) do
                        local nx, rk = tall.assault_next(per, a)
                        if nx and per[a].have then return ('%d Assaults left; next %s: %s (%s)'):format(g - c, area, nx, rk) end
                    end
                end
                return 'get the five Assault logs from Paparoon (Nashmau G-7)'
            end
            if fr.item and g > 1 then return 'get ' .. short(g - c) .. ' more ' .. label end
            if fr.item then return 'get ' .. label end
            if fr.ki then return 'get the key item ' .. label .. (fr.note and (' (' .. fr.note .. ')') or '') end
        end
        for _, r in ipairs(nm.reqs) do
            if r.item then
                local ok = req_state(r)
                if not ok then
                    if r.geas then return geas.next(r.geas) end
                    if r.unknown then return 'check Currencies for your ' .. r.item end
                    local left = (r.n or 1) - (r.have or 0)
                    return (r.n or 1) > 1 and ('get ' .. short(left) .. ' more ' .. r.item) or ('get ' .. r.item)
                end
            elseif r.ki then
                if (r.have or 0) == 0 then return 'get the key item ' .. r.ki .. (r.note and (' (' .. r.note .. ')') or '') end
            elseif r.text then
                if not r.marked then return r.text end
            end
        end
        return 'talk to ' .. (nm.where or 'the NPC')
    end
    if nm.material then
        return ('collect %s more %s'):format(short(math.max(0, goal_of(nm) - (nm.count or 0))), nm.drop[1])
    end
    if (nm.count or 0) >= goal_of(nm) then return (tall.trade_lines(nm)) end
    local list, best = {}, nil
    if not nm.timed then list, best = plan(nm) end
    local pick = tall.pick[nm.key]
    if pick and list[pick] and list[pick].nxt then best = list[pick] end   -- the key item you picked
    local L = next_box(nm, best)
    return plain(L[2] or ('kill ' .. nm.name))
end

-- A card's top: the weapon first. One row (icon, weapon, step, bar, short count, + / -),
-- and when the card is minimized, one more line: what to do next. Its + / - button opens the
-- card (closing the one that was open) or minimizes it (6.7: the rest of the row doesn't).
-- Ready: everything this step needs is here (go and trade / pop)
function tall.ready(nm, w)
    -- a weapon waiting with an NPC: ready when its time has come
    if w and w.waiting then return os.time() >= w.waiting end
    if w and w.magian_done then return true end
    if nm.task then return nm.ready == true end
    return (nm.count or 0) >= goal_of(nm)
end

-- An Empyrean NM step with every item in hand: what to trade, and where.
-- Returns the short line (minimized cards) and the lines for the open card.
function tall.trial_done(ws)
    for _, w in ipairs(ws or {}) do if w.magian_done then return w end end
end
function tall.trade_lines(nm, ws)
    local goal, item = goal_each(nm), nm.drop and nm.drop[1] or ''
    local wd = tall.trial_done(ws)
    if wd then
        -- items already in the crate: just the hand-in left
        local it = wd.held_id and res.items[wd.held_id]
        local nmw = it and (it.en or it.name) or wd.name
        local lines = {
            ('Trial %d is complete'):format(wd.magian_done.trial),
            ('Trade %s to the Magian Moogle'):format(nmw),
            "Ru'Lude Gardens (H-5), for the upgrade",
        }
        if wd.held_id and not wd.held_inv then table.insert(lines, 2, 'Move ' .. nmw .. ' to your inventory first') end
        return ('trial %d done: trade %s to the Magian Moogle'):format(wd.magian_done.trial, nmw), lines, true
    end
    local names, trial, away = {}, nil, {}
    for _, w in ipairs(ws or {}) do
        local it = w.held_id and res.items[w.held_id]
        local nmw = it and (it.en or it.name) or w.name
        names[#names + 1] = nmw
        trial = trial or w.trial
        if w.held_id and not w.held_inv then away[#away + 1] = nmw end
    end
    local weapon = #names > 0 and table.concat(names, ' then ') or 'your weapon'
    local tr = trial and (' (Trial ' .. trial .. ')') or ''
    local short_l = ('trade %s + %d %s to the Delivery Crate%s'):format(weapon, goal, item, tr)
    local first = #names > 1
        and ('Trade each weapon with its own %d %s to the Delivery Crate: %s'):format(goal, item, table.concat(names, ', '))
        or ('Trade %s and %d %s to the Delivery Crate%s'):format(weapon, goal, item, tr)
    if #names > 1 then short_l = ('trade %s, each + %d %s, to the Delivery Crate'):format(table.concat(names, ' and '), goal, item) end
    local lines = {
        first,
        "Ru'Lude Gardens (H-5), next to the Magian Moogle",
        'Then trade the weapon to the Magian Moogle for the upgrade',
    }
    local inv, need = nm.count_inv or 0, goal_of(nm)
    if inv < need then
        table.insert(lines, 1, ('Move %d %s to your inventory first'):format(need - inv, item))
        short_l = ('move %d %s to your inventory, then %s'):format(need - inv, item, short_l)
    end
    if #away > 0 then table.insert(lines, 1, 'Move ' .. table.concat(away, ', ') .. ' to your inventory first') end
    return short_l, lines
end

-- A card's progress: the main pile, or how many requirements are met (also used by the
-- PREMA Forge bar). Returns count, goal, unknown, and the trial's done / total / left.
function tall.card_count(nm)
    local count, goal, unknown
    local tdone, ttotal, tleft = waiting.trial_progress(nm)
    local fr = nm.task and not nm.ready and tall.focus(nm)
    if fr and (fr.via or (fr.n or 1) > 1 or fr.assault or fr.grp) then
        -- (9.0) the requirement the card follows
        local c, g, _, u = tall.req_count(fr)
        count, goal, unknown = c, g, u
    elseif fr and ttotal then count, goal = tdone, ttotal
    elseif fr and (nm.countable or 0) > 0 then count, goal = nm.met or 0, nm.countable
    elseif nm.task then
        if nm.main and (nm.main.n or 1) > 1 then count, goal, unknown = nm.count or 0, nm.goal, nm.main.unknown
        elseif ttotal then count, goal = tdone, ttotal
        elseif (nm.countable or 0) > 0 then count, goal = nm.met or 0, nm.countable end
    else
        count, goal = nm.count or 0, goal_of(nm)
    end
    return count, goal, unknown, tdone, ttotal, tleft
end

local function card_head(d, g, W)
    local nm, ws = g.nm, g.ws or {}
    local ck = 'card:' .. nm.key
    local open = not tall.is(ck)
    local names = {}
    for i, w in ipairs(ws) do names[i] = w.name end
    local label = ws[1] and stage_label(ws[1], stage_of(ws[1])) or (nm.stage or '')
    -- (9.8) a step that starts with its own steps (Imperial Heist, then the Vigil trade, before
    -- the Mythic items) shows the one you're on, like any other step
    if nm.task and nm.reqs then
        for _, r in ipairs(nm.reqs) do
            if r.first and r.step and not r.marked then label = r.step break end
        end
    end
    -- progress: the main pile, or how many requirements are met
    local count, goal, unknown, tdone, ttotal, tleft = tall.card_count(nm)
    -- colour says status only: green ready, amber under way, grey not started / can't count
    local w1 = ws[1]
    local ready = tall.ready(nm, w1) or tall.trial_done(ws) ~= nil
    if w1 and w1.waiting then
        -- handed to the NPC: no count, just when it's ready
        count, goal = nil, nil
    end
    local row = {{icon = ws[1] and first_id(ws[1].icon_ids) or first_id(nm.drop_node and nm.drop_node.ids or {}), size = 24},
                 {at = 30, h = table.concat(names, ', '), c = ready and RGB.good or RGB.text, px = 13},
                 {m = col(C.dim, label)}}
    if ready then row[#row + 1] = {m = col(C.good, 'READY')} end
    local ctext = ''
    if goal then
        local crgb = count >= goal and RGB.good or (count > 0 and RGB.warn or RGB.dim)
        local cc = count >= goal and C.good or (count > 0 and C.warn or C.dim)
        ctext = unknown and ('? / ' .. short(goal)) or (short(count) .. ' / ' .. short(goal))
        if nm.task and not (nm.main and (nm.main.n or 1) > 1) and not ttotal then ctext = ctext .. ' items' end
        row[#row + 1] = {gauge = unknown and 0 or math.min(1, count / goal), w = 54, c = crgb, align = 'right'}
        row[#row + 1] = {m = col(cc, ctext), align = 'right'}
    end
    if tleft and not ttotal then
        ctext = tleft .. ' left'
        row[#row + 1] = {m = col(C.warn, ctext), align = 'right'}
    end
    if w1 and w1.waiting and not ready then
        ctext = 'ready in ' .. (waiting.left(w1.waiting) or 'a moment')
        row[#row + 1] = {m = col(C.warn, ctext), align = 'right'}
    end
    row[#row + 1] = tall.btn(ck)
    d:row(row, {h = 26, action = {fold = ck}, button_only = true,
        plain = col(C.nm, table.concat(names, ', ')) .. col(C.head, '  ' .. label) .. '  ' .. col(C.text, ctext)
            .. col(C.dim, open and '  [-]' or '  [+]')})
    if not open then
        local line = next_action(nm)
        if tleft and not ready then line = ('%s: %d objective%s left'):format(nm.name, tleft, tleft == 1 and '' or 's') .. ' - ' .. line end
        if ready and not nm.material and (not nm.task or tall.trial_done(ws)) then line = (tall.trade_lines(nm, ws)) end
        if w1 and w1.waiting then
            local npc = (nm.where or 'the NPC'):match('^([^,]+)') or 'the NPC'
            line = ready and ('collect it from ' .. (nm.where or npc)) or ('with ' .. npc .. ': ready in ' .. (waiting.left(w1.waiting) or 'a moment'))
        end
        d:row({{at = 30, m = col(ready and C.good or C.text, tall.trunc(line, W - 30))}})
    end
    return open
end

local function render_task_card(d, g, W)
    local nm = g.nm
    local w1 = g.ws and g.ws[1]
    local main = nm.main
    local big = main and (main.n or 1) > 1
    local count = nm.count or 0
    local icon = (main and first_id(main.node.ids)) or (w1 and first_id(w1.icon_ids))
    local crgb = count >= nm.goal and RGB.good or (count > 0 and RGB.warn or RGB.bad)
    -- the step label is left off when the name already says it ("Oboro: Lv119 III")
    if not card_head(d, g, W) then return end   -- minimized: the top row and what to do next
    local w1 = g.ws and g.ws[1]
    if w1 and w1.waiting then
        -- handed to the NPC: only when and where to collect it
        local left = waiting.left(w1.waiting)
        d:row({{at = 30, m = col(C.nm, nm.name)}})
        d:row({{at = 30, m = col(left and C.warn or C.good, left and ('Traded: ready in ' .. left) or 'Ready: collect it')}})
        for _, l in ipairs(wrap(nm.where or '', W - 30)) do d:row({{at = 30, m = col(C.dim, l)}}) end
        return
    end
    if w1 and w1.magian_done then
        -- the trial's done: only the hand-in is left
        local _, TL = tall.trade_lines(nm, g.ws)
        d:gap(3)
        d:box_begin(RGB.good)
        d:row({{m = col(C.good, 'TRIAL COMPLETE')}})
        for _, l in ipairs(TL) do
            for _, part in ipairs(wrap(l, W - 12)) do d:line(col(C.text, part)) end
        end
        d:box_end()
        return
    end
    -- a trial in progress (from the chat log)
    local tdone, ttotal, tleft = waiting.trial_progress(nm)
    if tleft then
        d:row({{at = 30, m = col(C.warn, ('%d objective%s left'):format(tleft, tleft == 1 and '' or 's')
            .. (ttotal and ('  (' .. tdone .. ' / ' .. ttotal .. ')') or ''))}})
    end
    -- open: the step, where, and the full count
    local fr = tall.focus(nm)
    local right = big and col(C.dim, (main.unknown and '?' or commas(count)) .. ' / ' .. commas(nm.goal) .. ' ' .. main.item) or ''
    if fr and not nm.ready then
        local c, g, label, u = tall.req_count(fr)
        if g > 1 then right = col(C.dim, (u and '?' or commas(c)) .. ' / ' .. commas(g) .. ' ' .. label)
        else right = col(C.dim, 'next: ' .. tall.trunc(label, 24)) end
    end
    d:row({{at = 30, m = col(C.nm, nm.name)}, {m = right, align = 'right'}})
    for _, l in ipairs(wrap(nm.where or '', W - 30)) do d:row({{at = 30, m = col(C.dim, l)}}) end

    -- NEEDS: one row per requirement
    d:gap(3)
    d:box_begin(nm.ready and RGB.good or RGB.pop)
    local nk = 'needs:' .. nm.key
    local summary = (nm.countable or 0) == 0 and '' or col(nm.ready and C.good or C.dim, nm.ready and 'all here' or (nm.met .. ' of ' .. nm.countable .. ' items'))
    d:row({{m = col(C.pop, 'NEEDS')}, {m = summary, align = 'right'}, tall.btn(nk)},
          {plain = col(C.pop, 'NEEDS  ') .. summary .. col(C.dim, tall.is(nk) and '  [+]' or '  [-]'), action = {fold = nk}, button_only = true})
    if tall.is(nk) then d:box_end(); tall.notes(d, nm, W); return end   -- minimized: just the heading
    local focus_r = (not nm.ready) and tall.focus(nm)
    local gate = focus_r and focus_r.first and focus_r or nil
    for ri, r in ipairs(nm.reqs) do
        -- (9.0) click a requirement and the card (and the bar) follow it; (9.7) not while the
        -- step's first requirement is still to do
        local pick = (not gate) and {cmd = 'pf focus ' .. nm.key .. ' ' .. ri} or nil
        if gate and not r.first and ri > 1 and nm.reqs[ri - 1].first then
            d:row({{at = 22, m = col(C.dim, 'after that (' .. (gate.once and '//pf mythic done captain' or '//pf mythic done trade') .. '), the rest:')}})
        end
        local on = r == focus_r or (r.grp and focus_r and focus_r.grp == r.grp)
        if r.first and r.marked then
            -- (9.8) a first step that's done: gone from the list, like a finished step
        elseif gate and r.first and r ~= gate then
            -- (9.8) only the first step you're on shows, not the ones after it
        elseif r.grp and r.grp[1] ~= r then
            -- (9.1) shown on the group's row
        elseif r.grp then
            -- (9.1) one row for the group (the three Zeni NM items), counted from your bags
            local c, g, label = tall.req_count(r)
            local ok = c >= g
            local gpick = (not gate) and {cmd = 'pf focus ' .. nm.key .. ' ' .. ri} or nil
            -- (10.2) the group opens with its + to show each item; closed (the default) it's
            -- just the count
            local gk = 'grpopen:' .. nm.key .. ':' .. r.group
            local gopen = tall.is(gk)
            d:row({{icon = first_id(r.node.ids), size = 16, grey = ok},
                   {at = 22, m = col(ok and C.good or (on and C.pop or (c > 0 and C.warn or C.text)), label)},
                   {m = col(ok and C.good or (c > 0 and C.warn or C.dim), c .. ' / ' .. g .. ' items'), align = 'right'},
                   {gauge = c / g, w = 46, c = ok and RGB.good or RGB.warn, align = 'right'},
                   tall.btn(gk, gopen)},
                  {action = (not ok) and gpick or nil, hover = not ok,
                   plain = (ok and col(C.good, '[x] ') or (on and col(C.pop, '>   ') or col(C.dim, '[ ] '))) .. col(ok and C.dim or C.text, pad(label, 22)) .. ' ' .. c .. ' / ' .. g .. ' items'})
            if gopen then
                for _, m in ipairs(r.grp) do
                    local mok, mright = req_state(m)
                    d:row({{at = 22, icon = first_id(m.node.ids), size = 16, grey = mok},
                           {at = 42, m = col(mok and C.good or C.text, m.item)},
                           {m = col(mok and C.good or C.dim, mright), align = 'right'}},
                          {plain = '    ' .. (mok and col(C.good, '[x] ') or col(C.dim, '[ ] ')) .. col(mok and C.dim or C.text, m.item) .. ' ' .. mright})
                end
            end
        elseif r.item then
            local n, have = r.n or 1, r.have or 0
            local ok, right = req_state(r)
            local row = {{icon = first_id(r.node.ids), size = 16, grey = ok},
                         {at = 22, m = col(ok and C.good or (on and C.pop or (have > 0 and C.warn or C.text)), r.item)},
                         {m = col(ok and C.good or (have > 0 and C.warn or C.dim), right), align = 'right'}}
            if n > 1 and not r.skipped then row[#row + 1] = {gauge = math.min(1, have / n), w = 46, c = ok and RGB.good or RGB.warn, align = 'right'} end
            -- (9.5) an item bought with a currency: its currency line minimizes with a - / + here;
            -- minimized, the count shows on this row instead
            local vk = 'via:' .. nm.key .. ':' .. ri
            local vfold = r.via and not ok and tall.is(vk)
            if r.via and not ok then
                if vfold then
                    local v = currency.get(r.via)
                    row[3] = {m = col(C.dim, (v and short(v) or '?') .. ' / ' .. short(r.via_n or 1)), align = 'right'}
                end
                row[#row + 1] = tall.btn(vk)
            end
            d:row(row, {action = (not ok) and pick or nil, hover = not ok,
                        plain = (ok and col(C.good, '[x] ') or (on and col(C.pop, '>   ') or col(C.dim, '[ ] '))) .. col(ok and C.dim or C.text, pad(r.item, 22)) .. ' ' .. right})
            -- bought with a currency: how much of it you have
            if r.via and not ok and not vfold then
                local v = currency.get(r.via)
                local vn = r.via_n or 1
                d:row({{at = 22, m = col(on and C.pop or C.dim, r.via)},
                       {m = col((v or 0) >= vn and C.good or C.dim, (v and commas(v) or '?') .. ' / ' .. commas(vn)), align = 'right'},
                       {gauge = math.min(1, (v or 0) / vn), w = 46, c = (v or 0) >= vn and RGB.good or RGB.warn, align = 'right'}},
                      {action = pick, hover = true})
                if v == nil then d:row({{at = 22, m = col(C.dim, 'open Currencies in the main menu, or Check below')}}) end
            end
            if r.geas then
                -- the tiers: done ones in green, the rest with what's left
                local tiers = geas.tiers(r.geas)
                if not tiers then
                    d:row({{at = 22, m = col(C.dim, 'talk to Temprix to read your kills')}})
                elseif not ok then
                    for _, x in ipairs(tiers) do
                        local full = x[3] >= #x[2]
                        local text = ('%s %d/%d'):format(x[1], x[3], #x[2]) .. ((not full and x[3] == 0) and (': ' .. table.concat(x[2], ', ')) or '')
                        for i, l in ipairs(wrap(text, W - 30)) do
                            d:row({{at = 22, m = col(full and C.good or (x[3] > 0 and C.warn or C.dim), (i > 1 and '   ' or '') .. l)}})
                        end
                        if not full and x[3] > 0 then
                            -- (x[4]: the tier's NMs less the ones known to be done)
                            local names = x[4]
                            local text = (#names == #x[2] - x[3]) and ('   left: ' .. table.concat(names, ', '))
                                or ('   ' .. (#x[2] - x[3]) .. ' left of: ' .. table.concat(names, ', '))
                            for _, l in ipairs(wrap(text, W - 30)) do
                                d:row({{at = 22, m = col(C.dim, l)}})
                            end
                        end
                    end
                end
            elseif r.unknown then
                d:row({{at = 22, m = col(C.dim, 'open Currencies 2 in the main menu, or Check below')}})
            elseif r.stored_n and not ok then
                d:row({{at = 22, m = col(C.dim, ('%s of them stored'):format(commas(r.stored_n)))}})
            elseif not ok and not r.cur and have > (r.inv or 0) and (r.inv or 0) < n then
                d:row({{at = 22, m = col(C.dim, ('%s in your inventory'):format(commas(r.inv or 0)))}})
            end
        elseif r.ki then
            local ok = (r.have or 0) > 0
            d:row({{at = 5, mark = ok and RGB.good or (on and RGB.pop or RGB.off), size = 8},
                   {at = 22, m = col(ok and C.good or (on and C.pop or C.text), r.ki)},
                   {m = col(ok and C.good or C.dim, ok and 'have' or 'key item'), align = 'right'}},
                  {action = (not ok) and pick or nil, hover = not ok})
            if not ok and r.note then
                for _, l in ipairs(wrap(r.note, W - 40)) do d:row({{at = 22, m = col(C.dim, l)}}) end
            end
        else
            local tok = tall.req_ok(r)
            -- (9.5) the Assault log's grid minimizes with a - / + on its first line
            local ak = 'assault:' .. nm.key
            local afold = r.assault and tall.is(ak)
            for i, l in ipairs(wrap(r.text, W - (r.assault and 70 or 40))) do
                local row = {}
                if i == 1 then row[1] = {at = 7, mark = tok and RGB.good or (on and RGB.pop or RGB.dim), size = 5} end
                row[#row + 1] = {at = 22, m = col(tok and C.good or (on and C.pop or C.text), l)}
                if i == 1 and tok then row[#row + 1] = {m = col(C.good, 'done'), align = 'right'} end
                if i == 1 and r.assault and not r.marked then
                    if afold then
                        local _, total = tall.assaults()
                        row[#row + 1] = {m = col(C.dim, (total or '?') .. '/50'), align = 'right'}
                    end
                    row[#row + 1] = tall.btn(ak)
                end
                d:row(row, {action = (r.assault and not tok) and pick or nil, hover = r.assault and not tok,
                            plain = (i == 1 and (tok and col(C.good, '[x] ') or col(C.dim, ' -  ')) or '    ') .. col(tok and C.good or C.text, l)})
            end
            -- (9.0) the Assault log, like the Limbus tracker: ten squares per area
            if r.assault and not r.marked and not afold then
                local per, total = tall.assaults()
                if not per then
                    d:row({{at = 22, m = col(C.dim, 'get the five Assault logs from Paparoon (Nashmau G-7)')}})
                else
                    -- (9.2) the squares start in one column, past the longest area name
                    local sx = 0
                    for _, name in ipairs(tall.ASSAULT_AREAS) do sx = math.max(sx, ui.width(name)) end
                    sx = 22 + sx + 10
                    for a, name in ipairs(tall.ASSAULT_AREAS) do
                        local row = {{at = 22, m = col(per[a].n >= 10 and C.good or (per[a].have and C.text or C.dim), name)}}
                        for m = 1, 10 do
                            row[#row + 1] = {at = sx + (m - 1) * 11, mark = per[a].bits[m] and RGB.good or RGB.off, size = 8}
                        end
                        row[#row + 1] = {m = col(per[a].n >= 10 and C.good or C.dim, per[a].have and (per[a].n .. '/10') or 'no log'), align = 'right'}
                        d:row(row, {plain = col(C.text, pad(name, 16)) .. ' ' .. per[a].n .. '/10'})
                        -- (9.4) the next mission to record there, by rank
                        local nx, rk = tall.assault_next(per, a)
                        if nx and per[a].have then
                            d:row({{at = 30, m = col(C.dim, tall.trunc('next: ' .. nx .. ' (' .. rk .. ')', W - 70))}})
                        end
                    end
                    d:row({{at = 22, m = col(total >= 50 and C.good or C.dim, total .. ' of 50 done')}})
                end
            end
        end
    end
    -- A currency on this step: a button to ask the game for Currencies 2 (once per 5 minutes)
    local uses_cur = false
    for _, r in ipairs(nm.reqs) do if r.cur or r.stored then uses_cur = true end end
    if uses_cur then
        local wait, at = currency.wait(), currency.at()
        local age = not at and 'not read yet'
            or ('read ' .. ago(at))
        local note = wait > 0 and (age .. ', again in ' .. ('%d:%02d'):format(math.floor(wait / 60), wait % 60)) or age
        d:gap(2)
        d:row({{button = 'Check Currencies', on = wait == 0, action = {cmd = 'pf currency'}},
               {m = col(C.dim, note)}}, {plain = false})
        d:plain_line(col(wait == 0 and C.pop or C.dim, '[ Check Currencies ]  ') .. col(C.dim, note), {cmd = 'pf currency'})
    end
    d:box_end()
    tall.notes(d, nm, W)
end

-- (7.1) What the PREMA Forge bar says: how much is left on the open card (the top card when
-- none is open): "28 to go" for a pile, "2 items to go" for a step's list of requirements,
-- "2 objectives to go" for a Magian trial. Green "0 to go" once it's all there; empty with no
-- weapons. Returns the markup and the plain text.
function tall.bar_text(groups)
    groups = groups or {}
    local pick
    for _, g in ipairs(groups) do
        if not g.later and g.nm.key and not tall.is('card:' .. g.nm.key) then pick = g; break end
    end
    if not pick then for _, g in ipairs(groups) do if not g.later then pick = g; break end end end
    if not pick then return '', '' end
    local nm, w1 = pick.nm, pick.ws and pick.ws[1]
    if w1 and w1.waiting then
        local t = 'ready in ' .. (waiting.left(w1.waiting) or 'a moment')
        return col(C.warn, t), t
    end
    -- (9.7) a step whose first requirement isn't done yet says so
    if nm.task and not nm.ready then
        local fr = tall.focus(nm)
        if fr and fr.first then return col(C.warn, fr.first), fr.first end
    end
    local count, goal, unknown, tdone, ttotal, tleft = tall.card_count(nm)
    local what = ''
    if nm.task and not (nm.main and (nm.main.n or 1) > 1) then
        what = ttotal and ' objectives' or ' items'
    end
    if goal and goal > 0 then
        local left = math.max(0, goal - (count or 0))
        if what ~= '' and left == 1 then what = what:sub(1, -2) end
        local t = (unknown and '?' or short(left)) .. what .. ' to go'
        return col(left == 0 and not unknown and C.good or C.warn, t), t
    end
    if tleft then local t = tleft .. (tleft == 1 and ' objective' or ' objectives') .. ' to go'; return col(C.warn, t), t end
    return '', ''
end

-- Draw the PREMA Forge bar: its text, and - while the big window shows, + while it's hidden.
-- Wide enough for the frame's title (drawn 47 px in from the right) and the button; it grows
-- to fit longer text. groups: from the last render (the once-a-second refresh reuses them).
function tall.draw_bar(groups)
    if groups then tall.bar_groups = groups end
    local m, plain = tall.bar_text(tall.bar_groups)
    tall.bar_said = plain
    local d = ui.doc{width = math.max(96, ui.title_width('PREMA Forge') + 47 + 14 - 18)}
    -- the same width for - and + (they differ by a pixel or two), so clicking doesn't resize the bar
    d:header(m, {{label = settings.minimized and '+' or '-', action = 'min', pair = tall.BTN_PAIR, bh = tall.BTN_H}}, 'min')
    bar_win:render(d)
    bar_win:show(shown)
end

-- Draw the tall layout: one card per NM with its item's icon, the count in the
-- game's serif and a gauge, the NEXT step in a box, then the key items (click one
-- for its steps)
local function render_tall()
    local groups, done_w = active_nms()
    -- ready steps first (the ones you can act on now), the rest in their usual order
    do
        local first, rest = {}, {}
        for _, g in ipairs(groups) do
            if not g.later and (tall.ready(g.nm, g.ws and g.ws[1]) or tall.trial_done(g.ws)) then first[#first + 1] = g else rest[#rest + 1] = g end
        end
        for _, g in ipairs(rest) do first[#first + 1] = g end
        groups = first
    end
    local wcount = #selected_weapons()
    local W = math.max(260, tonumber(settings.tall_width) or 360)
    -- the PREMA Forge bar: - while the big window shows, + while it's minimized; wide enough
    -- for the frame's title (drawn 47 px in from the right) and the button
    tall.draw_bar(groups)
    main_win:show(shown and not settings.minimized)
    if settings.minimized then return end
    local d = ui.doc{width = W}
    d:header(header_text(wcount, true), header_buttons(), 'min')

    -- Nothing to show yet: no weapon, or none of their NMs in this zone
    if wcount == 0 then
        d:line(col(C.dim, 'No weapon picked yet.'))
        d:line(col(C.text, '//pf pick') .. col(C.dim, ' or ') .. col(C.text, '//pf add <weapon>'), {action = {cmd = 'pf pick'}, hover = true})
    elseif #groups == 0 and #done_w > 0 and #done_w == wcount then
        -- (finished weapons aren't drawn: the menu's Completed page lists them)
        d:line(col(C.good, 'Every weapon you\'re tracking is finished.'))
        d:line(col(C.text, 'Menu') .. col(C.dim, ' to pick or track another'), {action = {cmd = 'pf menu'}, hover = true})
    elseif #groups == 0 then
        d:line(col(C.dim, 'None of your weapons\' NMs are in this zone.'))
        d:line(col(C.dim, '//pf zone off to show them all'))
    end

    local any_ki = false
    for gi, g in ipairs(groups) do
        local nm = g.nm
        local goal, count = goal_of(nm), nm.count or 0
        local crgb = count >= goal and RGB.good or (count > 0 and RGB.warn or RGB.bad)
        local zone = nm.task and (nm.where or '') or (nm.zone and (nm.zone:gsub('^Abyssea %- ', '')) or 'Trial of the Magians')
        d:gap(gi > 1 and 5 or 2)

        if nm.task and not g.later then
            render_task_card(d, g, W)
        elseif g.later then
            -- A later stage (full mode): one short row
            local ids = nm.task and ((nm.main and nm.main.node.ids) or (g.ws and g.ws[1] and g.ws[1].icon_ids)) or nm.drop_node.ids
            d:row({{icon = first_id(ids or {}), size = 16, grey = true},
                   {m = col(C.dim, 'LATER  ') .. col(C.nm, nm.name) .. col(C.head, '  ' .. nm.stage) .. col(C.dim, '  ' .. zone)},
                   {m = count_text(nm), align = 'right'}})
            d:line(col(C.dim, (nm.task and step_summary(nm) or nm.drop[1]) .. '  for ' .. table.concat(g.weapons, ', ')), {indent = 0})
        else
            -- The card: icon, NM name and stage, the count big on the right
            if card_head(d, g, W) then   -- the rest of the card, when it's the open one
            d:row({{icon = first_id(nm.drop_node.ids), size = 16},
                   {at = 30, m = col(C.nm, nm.name) .. col(C.dim, '  ') .. col(C.text, nm.drop[1])
                     .. (count > (nm.count_inv or 0) and col(C.dim, ('  %d in inv'):format(nm.count_inv or 0)) or '')},
                   {m = col(C.dim, zone), align = 'right'}})
            local others = others_line(nm)
            if others then d:line(others) end
            -- several weapons on this NM: enough for one of them already?
            if (nm.share or 1) > 1 and count < goal and count >= goal_each(nm) then
                d:line(col(C.good, ('%d is enough to trade one weapon now (%d each)'):format(count, goal_each(nm))))
            end
            -- (the kill estimate and the key items are under More info, in Abyssea)

            if nm.material then
                tall.notes(d, nm, W)
            elseif count >= goal or tall.trial_done(g.ws) then
                -- Everything's here: the trade, in place of the farming route
                local _, TL, handin = tall.trade_lines(nm, g.ws)
                d:gap(3)
                d:box_begin(RGB.good)
                d:row({{m = col(C.good, handin and 'TRIAL COMPLETE' or 'READY TO TRADE')},
                       {m = col(C.dim, handin and 'items delivered' or (commas(count) .. ' / ' .. commas(goal))), align = 'right'}})
                for _, l in ipairs(TL) do
                    for _, part in ipairs(wrap(l, W - 12)) do d:line(col(C.text, part)) end
                end
                d:box_end()
            else
                -- The NEXT box, with the icon of what that step gets you
                -- (a key item you clicked in KEY ITEMS takes over NEXT; before any click, NEXT
                -- starts on the best one)
                local list, best = {}, nil
                if not nm.timed then list, best = plan(nm) end
                local pick = tall.pick[nm.key]
                local title
                if pick and list[pick] and list[pick].nxt then
                    best, title = list[pick], list[pick].ki.label
                elseif pick then
                    tall.pick[nm.key] = nil   -- that key item is done now
                end
                local L = next_box(nm, best, title)
                local step = best and best.steps[best.nxt] and best.steps[best.nxt].n
                local icon = step and step.item and first_id(step.ids)
                local nk = 'next:' .. nm.key
                d:gap(3)
                d:box_begin(RGB.pop)
                for i, l in ipairs(L) do
                    if i == 1 then
                        local row = {{m = l}}
                        if L.right then row[#row + 1] = {m = L.right, align = 'right'} end
                        if icon then row[#row + 1] = {icon = icon, size = 20, align = 'right'} end
                        row[#row + 1] = tall.btn(nk)
                        d:row(row, {plain = l .. (L.right and ('   ' .. L.right) or '') .. col(C.dim, tall.is(nk) and '  [+]' or '  [-]'), action = {fold = nk}, button_only = true})
                    elseif not tall.is(nk) then
                        d:line(l)
                    end
                end
                d:box_end()

                -- More info (in Abyssea; closed at first): the key items with their steps
                local ik = 'info:' .. nm.key
                local info_open = tall.abyssea() and tall.is(ik)
                if tall.abyssea() and not nm.timed then
                    d:gap(3)
                    d:row({{button = info_open and 'Less info' or 'More info', action = {fold = ik}}},
                          {action = {fold = ik}, button_only = true,
                           plain = col(C.pop, info_open and '[ Less info ]' or '[ More info ]')})
                end

                if not nm.timed and info_open then
                    any_ki = true
                    -- The key item NEXT is working on (your pick, or the automatic one)
                    local show = best and best.i

                    -- One clickable row per key item: its progress as a gauge
                    local got, total = kis_got(nm)
                    d:gap(4)
                    local kk = 'kis:' .. nm.key
                    d:row({{m = col(C.head, 'KEY ITEMS')},
                           {m = col(got == total and C.good or C.warn, got .. '/' .. total), align = 'right'},
                           tall.btn(kk)},
                          {plain = col(C.head, 'KEY ITEMS  ') .. col(got == total and C.good or C.warn, got .. '/' .. total)
                               .. col(C.dim, tall.is(kk) and '  [+]' or '  [-]'), action = {fold = kk}, button_only = true})
                    for _, e in ipairs(tall.is(kk) and {} or list) do
                        if e.ki.state == 'have' then
                            d:row({{mark = RGB.good, size = 7}, {at = 14, m = col(C.dim, e.ki.label)},
                                   {m = col(C.good, 'done'), align = 'right'}},
                                  {plain = col(C.good, '[x] ') .. col(C.dim, pad(e.ki.label, 24)) .. string.rep(' ', 10) .. col(C.good, 'done')})
                        else
                            local on = e.i == show
                            d:row({{mark = on and RGB.pop or RGB.off, size = 7},
                                   {at = 14, m = col(on and C.pop or C.text, e.ki.label) .. red_tag(e.ki)},
                                   {m = col(C.text, e.done .. '/' .. e.total), align = 'right'},
                                   {gauge = e.done / e.total, w = 56, c = e.done > 0 and RGB.warn or RGB.dim, align = 'right'}},
                                  {action = {nm = nm.key, i = e.i}, hover = true,
                                   plain = col(on and C.pop or C.dim, on and '>   ' or '[ ] ') .. col(on and C.pop or C.text, pad(e.ki.label, 24))
                                       .. col(C.text, e.done .. '/' .. e.total) .. red_tag(e.ki)})
                        end
                    end

                end
            end
            end       -- (the card's minimized check)
        end
    end

    -- The footer: click hint, red proc helper, and when bags were last searched
    if any_ki then d:gap(4); d:line(col(C.dim, 'Click a key item to work on it in NEXT')) end
    local red = tall.abyssea() and red_section(groups, TALL_W)
    if red then
        d:gap(5)
        for i, l in ipairs(red) do
            if i == 1 then
                d:row({{m = l}, tall.btn('red')}, {plain = l .. col(C.dim, tall.is('red') and '  [+]' or '  [-]'), action = {fold = 'red'}, button_only = true})
            elseif not tall.is('red') then
                d:line(l)
            end
        end
    end
    -- (when the bags were last searched: //pf status)
    main_win:render(d)
end

-- Draw the window (the card layout is the only one: the wide, EmpyBuilder-style columns are gone)
local function render() return render_tall() end

-------------------------------------------------------------------------------
-- Refresh: search, evaluate, announce, draw
-------------------------------------------------------------------------------
local scan_prev = {}   -- each NM's count at the last search (NM key -> count)
local before   -- what the last search found {kis = owned key items, counts = item counts}, for announcements

-- The Abyssea zones the Empyrean NMs live in (Lv80, 85 and 90)
local FARM_ZONES = {}
for _, nm in pairs(NMS) do if nm.zone then FARM_ZONES[nm.zone] = true end end
-- Zone ids of the farm zones, and of every Abyssea zone
local farm_zone_ids, abyssea_zone_ids = {}, {}
for name, id in pairs(zone_ids) do
    if FARM_ZONES[name] then farm_zone_ids[id] = true end
    if name:sub(1, 10) == 'Abyssea - ' then abyssea_zone_ids[id] = true end
end

-- 'farm' = the nine Empyrean NM zones, 'abyssea' = any Abyssea zone, 'always' = everywhere
-- Material stages (Heavy Metal, Rift items) aren't farmed in Abyssea, so when
-- everything you're working on is a material, the window shows anywhere.
local function only_materials()
    -- (now: any current step that isn't an Abyssea NM, so Relic / Mythic / Oboro steps
    -- show wherever you are)
    for _, w in ipairs(selected_weapons()) do
        local st = stage_of(w)
        if st ~= 'done' then
            local nm = NMS[w.nm[st]]
            if nm and nm.material then return true end
        end
    end
    return false
end

-- Should the main window show in this zone (by the //pf where setting)?
local function window_zone_ok(zone)
    if settings.show_in == 'always' then return true end
    if only_materials() then return true end
    if settings.show_in == 'abyssea' then return abyssea_zone_ids[zone] == true end
    return farm_zone_ids[zone] == true
end

-- Search bags and key items, update every count and state, work out stages, say
-- what changed, and draw the window (or hide it outside the zones it shows in)
local function refresh()
    local info = windower.ffxi.get_info()
    if not info or not info.logged_in then
        if shown then set_visible(false) end
        return
    end

    -- Search, then update every NM: chain states, item counts, drops for the kill log
    local have, kis = scan()
    last_kis = kis
    last_scan = os.time()
    for _, key in ipairs(NM_ORDER) do
        local nm = NMS[key]
        evaluate(nm, have, kis)
        count_drop(nm, have, kis)
    end

    -- A count that changed since the last search isn't trusted yet: while items
    -- move between bags, the game can briefly show one in both (a "ghost" 43 that's
    -- really 42). Search again in a second, and only announce, log drops and share
    -- counts once two searches in a row agree.
    local stable = true
    for _, key in ipairs(NM_ORDER) do
        local nm = NMS[key]
        if scan_prev[key] ~= nm.sig then
            if scan_prev[key] then
                dbg_say(('%s %s -> %s (%d in inventory), checking again'):format(nm.drop[1], tostring(scan_prev[key]),
                    tostring(nm.sig), nm.count_inv or 0), true)
            end
            stable = false
        end
        scan_prev[key] = nm.sig
    end
    if not stable and before then
        hooks.recheck()   -- search again in a second (mark(), defined below)
        return
    end
    -- Drops for the kill log: what went up since the last confirmed search
    if before then
        for _, key in ipairs(NM_ORDER) do
            local nm = NMS[key]
            local was = before.counts[key]
            if was and nm.count > was and not nm.task then record_drop(nm, nm.count - was) end
        end
    end
    share_counts()

    -- Which stage each weapon is on, from the copy in your bags
    local stage_was = {}
    for _, w in ipairs(selected_weapons()) do stage_was[w.name] = stage_of(w) end
    detect_stages(have, kis)
    -- A stage set by hand gives way once your bags show you're past it
    for _, w in ipairs(WEAPONS) do
        local o = stage_overrides()[w.name]
        local function rank(k) return k == 'done' and math.huge or (w.step_by[k] and stage_rank(w.step_by[k].label)) end
        local ro, rd = rank(o), rank(detected[w.name])
        if o and ro and rd and rd > ro then
            set_stage(w, nil)
            stage_was[w.name] = o
        end
    end

    -- Announcements for the NMs you're working on
    -- What you hold now, to compare with the last search
    local now = {kis = {}, counts = {}, ready = {}}
    for _, key in ipairs(NM_ORDER) do
        local nm = NMS[key]
        now.counts[key] = nm.count
        now.ready[key] = nm.ready
        for _, k in ipairs(nm.kids) do if k.state == 'have' then now.kis[k.ki] = true end end
    end
    -- New key items, higher counts, goals reached
    if settings.announce and before then
        for _, g in ipairs(active_nms()) do
            local nm = g.nm
            for _, k in ipairs(nm.kids) do
                if now.kis[k.ki] and not before.kis[k.ki] then
                    local got, total = kis_got(nm)
                    say(('got %s (%s %d/%d)'):format(k.ki, nm.name, got, total))
                end
            end
            local was, goal = before.counts[nm.key] or 0, goal_of(nm)
            if nm.count > was and not g.later and (not nm.task or nm.main) then
                -- (5.8) no line per gain for a currency (Gallimaufry goes up with every Sortie log line)
                local is_cur = nm.main and (nm.main.cur or nm.main.stored)
                if not is_cur then say(('%s %s / %s'):format(nm.drop[1], commas(nm.count), commas(goal))) end
                if was < goal and nm.count >= goal and not nm.task then
                    say(('%d %s reached: ready for the %s trade for %s'):format(goal, nm.drop[1], nm.stage,
                        table.concat(g.weapons, ', ')))
                    alert('goal', ('%d %s: ready for %s'):format(goal, nm.drop[1], nm.stage))
                end
            end
            -- A task whose items are all in your bags now
            if nm.task and nm.ready and not before.ready[nm.key] and not g.later then
                say(('%s: every item is here, ready for %s (%s)'):format(nm.name, nm.stage, table.concat(g.weapons, ', ')))
                alert('goal', ('%s: ready for %s'):format(nm.name, nm.stage))
            end
        end
        -- A weapon moved up a stage (you traded and got the next level)
        for _, w in ipairs(selected_weapons()) do
            local st, manual = stage_of(w)
            if not manual and stage_was[w.name] and st ~= stage_was[w.name] then
                -- (7.3) up, or (once the weapon's really gone, see HOLD_SEC) back down
                local function rank(k) return k == 'done' and math.huge or (w.step_by[k] and stage_rank(w.step_by[k].label)) or 0 end
                local nm = st ~= 'done' and NMS[w.nm[st]]
                if st == 'done' then
                    say(('%s is complete'):format(w.name))
                elseif rank(st) > rank(stage_was[w.name]) then
                    say(('%s moved up: next is %s, %s (%s)'):format(w.name, stage_label(w, st), step_summary(nm), source_of(nm)))
                else
                    say(('%s: the weapon isn\'t in your bags any more, so it\'s back to %s, %s'):format(w.name, stage_label(w, st), step_summary(nm)))
                end
            end
        end
    end
    before = now

    -- Counts stay up to date everywhere; the window only appears where you farm
    if not settings.visible or not window_zone_ok(info.zone) then
        if shown then set_visible(false) end
        return
    end
    render()
    if not shown then set_visible(true) end
end

-------------------------------------------------------------------------------
-- Frame loop
-------------------------------------------------------------------------------
-- dirty: os.clock() of the last change (search once things have been quiet for a
-- second, so a burst of item moves is read once, settled), or false; last: when the last search ran
-- (os.clock); last_flash: the RED!!! blink; last_tick: the once-a-second redraw;
-- last_try: when the last timed search ran (os.time)
local dirty, last, last_flash, last_tick, last_try = 0, 0, 0, 0, 0
-- Ask for a fresh search soon (items or key items changed)
local function mark() dirty = os.clock() end
-- (5.7) live currency totals from the log (Sortie's gallimaufry lines)
windower.register_event('incoming text', function(original)
    if currency.from_chat(original) then mark() end
end)
hooks.recheck = mark

-- Note what you're targeting, and whether it's an NM you still need a red proc on
local function update_target()
    local t = windower.ffxi.get_mob_by_target('t')
    local name = t and t.name or nil
    local hit = false
    if name then
        for _, g in ipairs(active_nms()) do
            for _, k in ipairs(g.nm.kids) do
                if k.red and k.from == name and k.state ~= 'have' then hit = true end
            end
        end
    end
    if name ~= target_name then target_name = name; if shown then render() end end
    any_red_targeted = hit
end

do -- (in a do block to keep the main chunk under Lua's 200-local limit)
-- Every frame: target check (5x a second), nearest conflux, the RED!!! blink,
-- the search (after a change, or on the timer), a redraw once a second; also nui's
-- start-up retries and hiding every window during cutscenes and while zoning
local target_clock, near_wall = 0, 0
-- Zoning: hidden from the moment you leave a zone until 3 seconds after the new one loads (or
-- 60 seconds, if the zone change never comes). Leaving is caught three ways, whichever is first:
-- the game asking to leave (outgoing 0x00D), the server's zone-out (incoming 0x00B), and your
-- own character vanishing from the game's list (which it does while the next zone loads).
local zoning_since, zoned_at = nil, nil
windower.register_event('incoming chunk', function(id)
    if id == 0x00B then zoning_since, zoned_at = os.clock(), nil end
end)
windower.register_event('outgoing chunk', function(id)
    if id == 0x00D then zoning_since, zoned_at = os.clock(), nil end
end)
windower.register_event('zone change', function()
    zoning_since, zoned_at = nil, os.clock()
end)
-- (8.7) NPCs the windows stay up for while you talk to them: Gorpa-Masorpa sells the Ambuscade
-- rewards (Heavy Metal and the rest the later stages need), so the counts stay in view
-- (8.8) plus the Delivery Crate, the Magian Moogles and Oboro, where the upgrades happen; the
-- list is per character (settings.keep_npc) and a name matches anything starting with it
function tall.keep_list()
    local t = {}
    for n in tostring(settings.keep_npc or ''):gmatch('[^,]+') do
        n = n:gsub('^%s+', ''):gsub('%s+$', '')
        if n ~= '' then t[#t + 1] = n end
    end
    return t
end
do
    local okp, packets = pcall(require, 'packets')
    windower.register_event('incoming chunk', function(id, data)
        if (id ~= 0x032 and id ~= 0x034) or not okp then return end
        local ok, p = pcall(packets.parse, 'incoming', data)
        local mob = ok and p and p['NPC'] and windower.ffxi.get_mob_by_id(p['NPC'])
        tall.talk_npc = mob and mob.name or nil
    end)
end
function tall.keep_in_cutscene()
    local n = tall.talk_npc
    if not n then
        local t = windower.ffxi.get_mob_by_target('t')
        n = t and t.name
    end
    if not n then return false end
    n = n:lower()
    for _, k in ipairs(tall.keep_list()) do
        if n:sub(1, #k) == k:lower() then return true end
    end
    return false
end
windower.register_event('prerender', function()
    local now, wall = os.clock(), os.time()
    ui.tick()
    ui.locked = settings.locked and true or false   -- (5.3) follows the character's setting
    nexus.tick()
    local me = windower.ffxi.get_player()
    if zoning_since and now - zoning_since > 60 then zoning_since = nil end
    -- logged in, but your character isn't in the game's list: between zones
    local gone = me ~= nil and windower.ffxi.get_mob_by_target('me') == nil
    local zoning = gone or zoning_since ~= nil or (zoned_at ~= nil and now - zoned_at < 3)
    if me and me.status ~= 4 then tall.talk_npc = nil end
    ui.set_hidden(zoning or (settings.hide_in_cutscene and me ~= nil and me.status == 4 and not tall.keep_in_cutscene()))

    if now - target_clock > 0.2 then
        target_clock = now
        update_target()
    end
    -- Nearest conflux: re-checked every near_rate seconds
    if settings.near_rate > 0 and wall - near_wall >= settings.near_rate then
        near_wall = wall
        if update_near() and shown then render() end
    elseif settings.near_rate <= 0 and near.n then
        near.n = nil
        if shown then render() end
    end
    if any_red_targeted and now - last_flash > 0.5 then
        last_flash, flash_on = now, not flash_on
        if shown then render() end
    end

    if (dirty and now - dirty >= 1 and now - last > 0.3) or (settings.rescan > 0 and wall - last_try >= settings.rescan) then
        dirty, last, last_try = false, now, wall
        refresh()
    elseif shown and wall ~= last_tick then
        last_tick = wall
        render()
    end
end)
end

-- Items coming and going, and zoning, ask for a fresh search (zoning also
-- forgets what the log said about mobs)
windower.register_event('add item', mark)
windower.register_event('remove item', mark)
windower.register_event('zone change', function() fiend = {}; tall.procd = {}; mark() end)

-- Timed NMs, by lower-case name -> {name, respawn}
local TIMED = {}
for _, key in ipairs(NM_ORDER) do
    local nm = NMS[key]
    if nm.respawn then TIMED[lc(nm.name)] = {name = nm.name, respawn = nm.respawn} end
    local function walk(n)
        if n.respawn then TIMED[lc(n.from)] = {name = n.from, respawn = n.respawn} end
        for _, k in ipairs(n.kids or {}) do walk(k) end
    end
    for _, k in ipairs(nm.kids) do walk(k) end
end
tall.TIMED = TIMED

-- Something died: start a timed NM's respawn timer, and count stage NM kills.
-- Both the game's defeat event and the chat line can report the same kill, so
-- a repeat within 30 seconds is ignored.
do -- (in a do block to keep the main chunk under Lua's 200-local limit)
-- Lower-case name -> proper name, for every NM a kill means something for
local DEFEAT_NAMES = {}
for low, t in pairs(TIMED) do DEFEAT_NAMES[low] = t.name end
for name in pairs(STAGE_NM_NAMES) do DEFEAT_NAMES[lc(name)] = name end

-- NM name -> os.time() its last kill was counted
local defeat_seen = {}

-- Count a kill: the kill log for stage NMs, the respawn timer for timed NMs.
-- Returns true when the name was one it tracks. how = where it was seen.
local function on_defeat(raw, how)
    if not raw or raw == '' then return false end
    -- Match without caring about case or a leading "the "
    local low = lc(raw):gsub('^the ', '')
    local name = DEFEAT_NAMES[low]
    if not name then return false end
    if defeat_seen[name] and os.time() - defeat_seen[name] <= 30 then
        dbg_say(name .. ' (' .. how .. '): already counted', true)
        return true
    end
    defeat_seen[name] = os.time()
    tall.procd[name] = nil   -- (8.0) the next one has to be red proc'd again
    dbg_say(name .. ' defeated (' .. how .. ')', true)
    -- Each part is protected, so a problem in one can't stop the others
    if STAGE_NM_NAMES[name] then
        local ok, err = pcall(record_kill, name)
        if not ok then dbg_say('kill log error: ' .. tostring(err), true) end
    end
    local t = TIMED[low]
    if t then
        killed[t.name] = os.time()
        if settings.announce then
            say(('%s down: respawns in %d-%d min (about %s-%s)'):format(t.name, t.respawn[1], t.respawn[2],
                os.date('%H:%M', os.time() + t.respawn[1] * 60), os.date('%H:%M', os.time() + t.respawn[2] * 60)))
        end
    end
    if shown then
        local ok, err = pcall(render)
        if not ok then dbg_say('redraw error: ' .. tostring(err), true) end
    end
    return true
end

-- The game's defeat messages ("X defeats Y", "Y falls to the ground", ...). Some
-- name the one that died as the target and some as the actor, so try both.
local DEFEAT_MSG = {[6] = true, [20] = true, [113] = true, [406] = true, [605] = true, [646] = true}
local function mob_name(id, index)
    local m = (id and id > 0 and windower.ffxi.get_mob_by_id(id)) or (index and index > 0 and windower.ffxi.get_mob_by_index(index))
    return m and m.name or nil
end
windower.register_event('action message', function(actor_id, target_id, actor_index, target_index, message_id)
    if not DEFEAT_MSG[message_id] then return end
    local tname, aname = mob_name(target_id, target_index), mob_name(actor_id, actor_index)
    dbg_say(('defeat message %d: actor %s, target %s'):format(message_id, tostring(aname), tostring(tname)))
    if not on_defeat(tname, 'game message') then on_defeat(aname, 'game message') end
end)

-- Backup: the chat lines "<you> defeats (the) Chukwa." / "Chukwa falls to the ground."
windower.register_event('incoming text', function(original)
    if not original then return end
    local text = lc(original:gsub('[\30\31]%Z', ''):gsub('[\127\239].', ''))
    -- Skip PREMAforge's own lines: a debug note that mentions a defeat would
    -- otherwise be read back as a new chat line and echoed again, over and over
    if text:find('[prema-forge', 1, true) then return end
    if not (text:find('defeat', 1, true) or text:find('falls to the ground', 1, true)) then return end
    dbg_say('chat: ' .. text)
    local hit = false
    for low in pairs(DEFEAT_NAMES) do
        if text:find('defeats ' .. low, 1, true) or text:find('defeats the ' .. low, 1, true)
            or text:find(low .. ' falls to the ground', 1, true) or text:find(low .. ' was defeated', 1, true) then
            hit = on_defeat(low, 'chat') or hit
        end
    end
    if not hit then dbg_say('chat line names no NM being tracked') end
end)
end

-- Read the chat log for what your target is weak to, and for a red proc landing:
--   "The fiend appears vulnerable to <element> elemental weapon skills!"  (Abyssite of Discernment)
--   "The fiend is frozen in its tracks."                                    (red proc)
windower.register_event('incoming text', function(original)
    if not original or not original:find('fiend', 1, true) then return end
    local text = lc(original:gsub('[\30\31]%Z', ''):gsub('[\127\239].', ''))
    -- The element word may come wrapped in colour or auto-translate marks: keep its letters
    local raw = text:match('vulnerable to (.-) elemental weapon skills')
    local el = raw and raw:match('(%a+)%A*$')
    if el and not EL_WORDS[el] then el = raw:match('%a+') end
    local red = text:find('frozen in its tracks', 1, true)
    if not el and not red then return end

    -- Note it against the mob you're fighting (battle target), else your target; new fiend
    -- record if needed. (8.0) The battle target comes first: your weapon skill hit that one
    local t = windower.ffxi.get_mob_by_target('bt') or windower.ffxi.get_mob_by_target('t')
    if not t then return end
    local f = fiend[t.id]
    if not f or f.name ~= t.name then f = {name = t.name}; fiend[t.id] = f end
    f.at = os.time()
    -- A weakness: alert with the red proc weapon skills you have for it
    if el then
        f.el = EL_WORDS[el] or (el:sub(1, 1):upper() .. el:sub(2))
        -- (7.7) No chat line for it: the game's own line already says it. The alert (flash and
        -- sound) stays, and it and the RED PROC section name the weapon skill to use
        if RED_BY_EL[f.el] then
            local have = {}
            for _, m in ipairs(my_red_ws()) do if m.el == f.el then have[#have + 1] = m.name end end
            alert('weakness', ('%s: weak to %s%s'):format(t.name, f.el,
                #have > 0 and (', use ' .. table.concat(have, ' or ')) or ''))
        end
    end
    -- A red proc: alert once per fiend
    if red and not f.red then alert('redproc', 'Red proc on ' .. t.name .. '!') end
    if red then f.red = true; tall.procd[t.name] = os.time() end
    if shown then render() end
    if red and tall.procs_redraw then tall.procs_redraw() end
end)
-- Hide the window on logout; key item packets (0x055) and inventory packets
-- (0x01D, 0x020) ask for a fresh search
windower.register_event('logout', function() set_visible(false) end)
windower.register_event('incoming chunk', function(id)
    if id == 0x055 or id == 0x01D or id == 0x020 then mark() end
end)

-------------------------------------------------------------------------------
-- Weapon picker: a window in the middle of the screen, shown when a character
-- hasn't picked yet (and on //pf pick). Each weapon is a row with its icon and its
-- current item; click rows to tick them, then Save.
-------------------------------------------------------------------------------
-- Its own function, so its locals don't count toward the main chunk's limit of 200
local picker_show, open_picker, scan_bags = (function()
-- open: showing; sel: weapons ticked; menu: showing the family menu (the first page at setup);
-- setup: opened because this character hasn't picked yet; found: weapons found in the bags
-- track_page: the Tracking page; untracked: weapons ticked but not shown in the progress window
local picker = {open = false, sel = {}, menu = false, setup = false, found = {}, done_page = false,
                track_page = false, untracked = {}}

-- Weapons you've finished: the last form is in your bags (nothing comes after it)
local function completed_weapons()
    local list = {}
    for _, w in ipairs(WEAPONS) do
        if w.owned_form and detected[w.name] == 'done' then list[#list + 1] = w end
    end
    return list
end

-- What each family's menu button says under it
local FAMILY_INFO = {
    Prime    = 'Gallimaufry, ores and Voracious Psyche at Gama-Shama',
    Relic    = 'Dynamis stages, Magian trials, then Pluton to 119',
    Empyrean = 'Abyssea NMs, then Heavy Metal and Boulders to 119',
    Aeonic   = 'the Malformed key item from Temprix, then Geas Fete',
    Mythic   = 'Nyzul and Alexandrite, Magian trials, then Beitetsu to 119',
    Ergon    = 'the Ergon quests and Bayld, then Beitetsu to 119',
}
local MENU_ORDER = {'Prime', 'Relic', 'Empyrean', 'Aeonic', 'Mythic', 'Ergon'}

-- Look through the bags (and key items) for any form of any weapon, and add each one found
-- to this character's list as a weapon in progress. Returns the weapons it added.
local function scan_bags(quiet)
    if not char.data then return {} end
    refresh()                         -- counts the bags for the windows
    detect_stages(scan())             -- and each weapon's form, even while counts are settling
    local list, have, added = selected_weapons(true), {}, {}
    for _, w in ipairs(list) do have[w.name] = true end
    for _, w in ipairs(WEAPONS) do
        -- finished weapons aren't in progress: they're listed under Completed instead
        if w.owned_form and detected[w.name] ~= 'done' then
            picker.found[w.name] = true
            if not have[w.name] then
                list[#list + 1] = w
                added[#added + 1] = w
                have[w.name] = true
                if picker.open then picker.sel[w.name] = true end
            end
        end
    end
    if #added > 0 then
        -- save the list; 'picked' stays as it was, so a first setup still shows the menu
        local picked = char.data.picked
        save_weapons(list)
        char.data.picked = picked
        config.save(char.data, 'all')
        if not quiet then
            local names = {}
            for _, w in ipairs(added) do names[#names + 1] = w.name .. ' (' .. stage_label(w, stage_of(w)) .. ')' end
            say('found in your bags, added as in progress: ' .. table.concat(names, ', '))
        end
        before = nil
        mark()
        if picker.open then picker.redraw() end
    end
    return added
end
local win     -- the window (made below, once picker_click exists)

-- The picker's family: the one you clicked, else the family of a weapon you're building
local function picker_family()
    if picker.family then return picker.family end
    for _, w in ipairs(WEAPONS) do if picker.sel[w.name] then return w.family end end
    return 'Empyrean'
end

-- Write the picker: family buttons, then a row per weapon of that family (icon, name,
-- type, jobs, the step it's on and what that needs), then Save and Not now
-- The family menu: what kind of weapon, one button per family
local function menu_render()
    local d = ui.doc{pad = 10}
    d:heading('What kind of weapon do you want to build?', RGB.head, 14)
    d:line(col(C.dim, 'Pick one to see its weapons. You can tick weapons from more than one family.'))
    d:gap(6)
    for _, f in ipairs(MENU_ORDER) do
        local n, got = 0, 0
        for _, w in ipairs(WEAPONS) do
            if w.family == f then
                n = n + 1
                if picker.sel[w.name] then got = got + 1 end
            end
        end
        local note = got > 0 and col(C.good, got .. ' picked') or col(C.dim, n .. ' weapons')
        d:row({{button = f, on = got > 0, w = 92, action = {family = f}},
               {at = 104, m = col(C.text, FAMILY_INFO[f] or '')},
               {m = note, align = 'right'}}, {plain = false})
        d:plain_line(col(C.pop, '   [' .. f .. ']  ') .. col(C.dim, FAMILY_INFO[f] or '') .. '  ' .. note, {family = f})
        d:gap(2)
    end
    -- What the bag search found
    local names = {}
    for _, w in ipairs(WEAPONS) do if picker.found[w.name] then names[#names + 1] = w.name end end
    -- Tracking: which of the picked weapons the progress window shows
    local np, nt = 0, 0
    for _, w in ipairs(WEAPONS) do
        if picker.sel[w.name] and stage_of(w) ~= 'done' then
            np = np + 1
            if not picker.untracked[w.name] then nt = nt + 1 end
        end
    end
    if np > 0 then
        d:gap(4)
        d:row({{button = 'Tracking', on = true, w = 92, action = {tracking = true}},
               {at = 104, m = col(C.text, 'which weapons the progress window shows')},
               {m = col(nt == np and C.good or C.warn, nt .. ' of ' .. np .. ' shown'), align = 'right'}}, {plain = false})
        d:plain_line(col(C.good, '   [Tracking]  ') .. col(C.dim, nt .. ' of ' .. np .. ' weapons shown in the progress window'), {tracking = true})
    end
    -- Completed: the weapons whose last form is in your bags
    local done = completed_weapons()
    if #done > 0 then
        d:gap(4)
        d:row({{button = 'Completed', on = true, w = 92, action = {completed = true}},
               {at = 104, m = col(C.text, 'weapons you\'ve finished')},
               {m = col(C.good, #done .. ' found'), align = 'right'}}, {plain = false})
        d:plain_line(col(C.good, '   [Completed]  ') .. col(C.dim, #done .. (#done == 1 and ' finished weapon found' or ' finished weapons found')), {completed = true})
    end
    -- (only at setup or after a search: opened from Menu, it didn't search)
    if #names > 0 then
        d:gap(5)
        d:line(col(C.good, 'Found in your bags, added as in progress:'))
        for _, l in ipairs(wrap(table.concat(names, ', '), 470)) do d:line(col(C.text, l)) end
    elseif picker.setup then
        d:gap(5)
        d:line(col(C.dim, 'No ultimate weapons found in your bags yet.'))
    end
    d:gap(6)
    local n = 0
    for _ in pairs(picker.sel) do n = n + 1 end
    d:row({{button = 'Save', on = true, action = {save = true}},
           {m = col(C.dim, n == 0 and 'nothing picked yet' or (n .. ' picked'))},
           {button = 'Not now', action = {skip = true}, align = 'right'}},
          {plain = false})
    d:plain_line(col(C.pop, '   [ Save ]  ') .. col(C.dim, n == 0 and 'nothing picked yet' or (n .. ' picked')), {save = true})
    d:plain_line(col(C.dim, '   [ Not now ]  ask again next time, or //pf pick'), {skip = true})
    win:render(d)
end

-- The Completed page: every finished weapon found in your bags
local function completed_render()
    local d = ui.doc{pad = 10}
    d:heading('Completed weapons', RGB.head, 14)
    d:line(col(C.dim, 'Found in your bags in their final form.'))
    d:gap(5)
    local done = completed_weapons()
    if #done == 0 then d:line(col(C.dim, 'None found yet.')) end
    for _, w in ipairs(done) do
        -- the form it's in: the label of the step that gives it, else its key
        local label = w.owned_form
        for _, st in ipairs(w.steps) do
            if (st.gives or st.key) == w.owned_form then label = st.label end
        end
        d:row({{icon = first_id(w.icon_ids), size = 20},
               {at = 26, m = col(C.good, w.name)},
               {at = 160, m = col(C.dim, w.family)},
               {at = 240, m = col(C.dim, w.kind)},
               {at = 350, m = col(C.head, label)}},
              {plain = col(C.good, ' [x] ') .. col(C.good, pad(w.name, 18)) .. col(C.dim, pad(w.family, 10) .. pad(w.kind, 13)) .. col(C.head, label)})
    end
    d:gap(6)
    d:row({{button = '< Main Menu', action = {menu = true}}}, {plain = false})
    d:plain_line(col(C.pop, '   [ < Main Menu ]  ') .. col(C.dim, 'back to the weapon types'), {menu = true})
    win:render(d)
end

-- The Tracking page: every weapon you've picked, ticked if the progress window shows it
local function tracking_render()
    local d = ui.doc{pad = 10}
    d:heading('Tracking', RGB.head, 14)
    d:line(col(C.dim, 'Tick the weapons to show in the progress window. Unticked ones stay on'))
    d:line(col(C.dim, 'your list with their progress, ready to track again.'))
    d:gap(5)
    local n, nt = 0, 0
    for _, f in ipairs(FAMILIES) do
        for _, w in ipairs(WEAPONS) do
            -- (finished weapons aren't listed: there's nothing to track; Completed has them)
            local nm, st = current_nm(w)
            if w.family == f and picker.sel[w.name] and st ~= 'done' then
                n = n + 1
                local on = not picker.untracked[w.name]
                if on then nt = nt + 1 end
                d:row({{mark = on and RGB.good or RGB.off, size = 9},
                       {at = 18, icon = first_id(w.icon_ids), size = 20, grey = not on},
                       {at = 44, m = col(on and C.good or C.dim, w.name)},
                       {at = 170, m = col(C.dim, w.family)},
                       {at = 250, m = col(on and C.head or C.dim, st == 'done' and 'complete' or stage_label(w, st))},
                       {m = col(on and C.good or C.dim, on and 'shown' or 'hidden'), align = 'right'}},
                      {action = {track = w}, hover = true,
                       plain = (on and col(C.good, ' [x] ') or col(C.dim, ' [ ] ')) .. col(on and C.good or C.dim, pad(w.name, 18))
                           .. col(C.dim, pad(w.family, 10)) .. col(C.head, st == 'done' and 'complete' or stage_label(w, st))})
            end
        end
    end
    if n == 0 then d:line(col(C.dim, 'No weapons in progress: pick a weapon type first.')) end
    d:gap(6)
    d:row({{button = 'Save', on = true, action = {save = true}},
           {button = '< Main Menu', action = {menu = true}},
           {m = col(C.dim, nt .. ' of ' .. n .. ' shown'), align = 'right'}}, {plain = false})
    d:plain_line(col(C.pop, '   [ Save ]  ') .. col(C.dim, nt .. ' of ' .. n .. ' shown'), {save = true})
    d:plain_line(col(C.pop, '   [ < Main Menu ]  ') .. col(C.dim, 'back to the weapon types'), {menu = true})
    win:render(d)
end

local function picker_render()
    if picker.track_page then return tracking_render() end
    if picker.done_page then return completed_render() end
    if picker.menu then return menu_render() end
    local fam = picker_family()
    local d = ui.doc{pad = 10}
    d:heading('Which weapons are you building?', RGB.head, 14)
    d:line(col(C.dim, 'Pick a family, click weapons to tick them (any families), then Save'
        .. (char.name and (' (saved for ' .. char.name .. ')') or '') .. '.'))
    d:gap(4)
    -- Family buttons (the one you're on is lit)
    local tabs = {}
    for _, f in ipairs(FAMILIES) do
        tabs[#tabs + 1] = {button = f, on = (f == fam), action = {family = f}}
    end
    tabs[#tabs + 1] = {button = '< Main Menu', action = {menu = true}, align = 'right'}
    d:row(tabs, {plain = false})
    d:plain_line(col(C.pop, '   [ < Main Menu ]  ') .. col(C.dim, 'back to the weapon types'), {menu = true})
    for _, f in ipairs(FAMILIES) do
        d:plain_line(col(f == fam and C.pop or C.dim, '   [' .. f .. ']'), {family = f})
    end
    d:gap(5)
    -- The columns are as wide as their widest entry on this tab, so nothing runs into the next
    -- one; Have is right-aligned at the edge
    local rows, wid = {}, {name = ui.width('Weapon'), kind = ui.width('Type'), jobs = ui.width('Jobs'),
                           step = ui.width('Next step'), item = 0}
    for _, w in ipairs(WEAPONS) do
        if w.family == fam then
            local nm, st = current_nm(w)
            local r = {w = w, nm = nm, st = st}
            if nm then
                r.step = stage_label(w, st)
                r.item = nm.task and (nm.main and nm.main.item or nm.name) or nm.drop[1]
                r.icon = nm.task and (nm.main and first_id(nm.main.node.ids)) or (not nm.task and first_id(nm.drop_node.ids))
                -- (nothing to count, like a Magian trial: the name is already in the item column)
                r.have = (nm.task and (nm.countable or 0) == 0) and '' or count_text(nm)
            else
                r.step = 'complete'
            end
            wid.name = math.max(wid.name, ui.width(w.name))
            wid.kind = math.max(wid.kind, ui.width(w.kind))
            wid.jobs = math.max(wid.jobs, ui.width(w.jobs))
            wid.step = math.max(wid.step, ui.width(r.step))
            wid.item = math.max(wid.item, ui.width(r.item or ''))
            rows[#rows + 1] = r
        end
    end
    local GAP = 14
    local x_name = 44
    local x_kind = x_name + wid.name + GAP
    local x_jobs = x_kind + wid.kind + GAP
    local x_step = x_jobs + wid.jobs + GAP
    local x_icon = x_step + wid.step + GAP
    local x_item = x_icon + 20
    d:row({{at = x_name, m = col(C.dim, 'Weapon')}, {at = x_kind, m = col(C.dim, 'Type')}, {at = x_jobs, m = col(C.dim, 'Jobs')},
           {at = x_step, m = col(C.dim, 'Next step')}, {m = col(C.dim, 'Have'), align = 'right'}},
          {plain = col(C.dim, '     ' .. pad('Weapon', 18) .. pad('Type', 13) .. pad('Next step', 12) .. 'Have')})
    for _, r in ipairs(rows) do
        local w, nm, st = r.w, r.nm, r.st
        local on = picker.sel[w.name]
        local items = {
            {mark = on and RGB.good or RGB.off, size = 9},
            {at = 18, icon = first_id(w.icon_ids), size = 20, grey = not on},
            {at = x_name, m = col(on and C.good or C.text, w.name)},
            {at = x_kind, m = col(C.dim, w.kind)},
            {at = x_jobs, m = col(C.dim, w.jobs)},
        }
        if nm then
            items[#items + 1] = {at = x_step, m = col(C.head, r.step)}
            if r.icon then items[#items + 1] = {at = x_icon, icon = r.icon, size = 16} end
            items[#items + 1] = {at = x_item, m = col(C.nm, r.item)}
            -- (at least a gap past the longest item, so a long count pushes the window wider)
            items[#items + 1] = {at = x_item + wid.item + GAP, m = ''}
            items[#items + 1] = {m = r.have, align = 'right'}
        else
            items[#items + 1] = {at = x_step, m = col(C.good, 'complete')}
        end
        d:row(items, {action = {weapon = w}, hover = true,
            plain = (on and col(C.good, ' [x] ') or col(C.dim, ' [ ] '))
                .. col(on and C.good or C.text, pad(w.name, 18)) .. col(C.dim, pad(w.kind, 13))
                .. (nm and (col(C.head, pad(r.step, 12)) .. r.have) or col(C.good, 'complete'))})
    end
    d:gap(6)
    local n = 0
    for _ in pairs(picker.sel) do n = n + 1 end
    d:row({{button = 'Save', on = true, action = {save = true}},
           {button = '< Main Menu', action = {menu = true}},
           {m = col(C.dim, n == 0 and 'nothing picked yet' or (n .. ' picked'))},
           {button = 'Not now', action = {skip = true}, align = 'right'}},
          {plain = false})
    -- The text-box version clicks by line, so Save and Not now get a line each there
    d:plain_line(col(C.pop, '   [ Save ]  ') .. col(C.dim, n == 0 and 'nothing picked yet' or (n .. ' picked')), {save = true})
    d:plain_line(col(C.pop, '   [ < Main Menu ]  ') .. col(C.dim, 'back to the weapon types'), {menu = true})
    d:plain_line(col(C.dim, '   [ Not now ]  ask again next time, or //pf pick'), {skip = true})
    win:render(d)
end

picker.redraw = function() picker_render() end

-- Show or hide the picker
local function picker_show(on)
    picker.open = on
    win:show(on)
end

-- Open the picker with this character's current weapons ticked
-- setup: the first time for this character: search the bags, then start on the family menu
-- menu: start on the weapon-type menu (the header's Menu button)
local function open_picker(setup, menu)
    if not char.data then say('log in first') return end
    picker.sel, picker.family, picker.found, picker.done_page, picker.track_page = {}, nil, {}, false, false
    detect_stages(scan())
    picker.setup = setup and true or false
    if setup then scan_bags() end
    for _, w in ipairs(selected_weapons(true)) do picker.sel[w.name] = true end
    picker.untracked = untracked_set()
    -- the family menu first at setup, or when nothing is picked yet
    picker.menu = menu or picker.setup or next(picker.sel) == nil
    picker_render()
    picker_show(true)
end

-- Clicking a row or button: tick/untick a weapon, Save the list, or Not now
local function picker_click(action)
    if type(action) ~= 'table' then return end
    if action.family then
        picker.family, picker.menu, picker.done_page, picker.track_page = action.family, false, false, false
        picker_render()
    elseif action.completed then
        picker.done_page, picker.track_page = true, false
        picker_render()
    elseif action.tracking then
        picker.track_page, picker.done_page = true, false
        picker_render()
    elseif action.menu then
        picker.menu, picker.done_page, picker.track_page = true, false, false
        picker_render()
    elseif action.track then
        local name = action.track.name
        picker.untracked[name] = (not picker.untracked[name]) or nil
        picker_render()
    elseif action.weapon then
        local name = action.weapon.name
        picker.sel[name] = (not picker.sel[name]) or nil
        if not picker.sel[name] then picker.untracked[name] = nil end   -- a newly ticked weapon is tracked
        picker_render()
    elseif action.save then
        local list, hidden = {}, {}
        for _, w in ipairs(WEAPONS) do
            if picker.sel[w.name] then
                list[#list + 1] = w
                if picker.untracked[w.name] then hidden[#hidden + 1] = w.name end
            end
        end
        save_weapons(list)
        char.data.untracked = table.concat(hidden, ',')
        config.save(char.data, 'all')
        picker_show(false)
        if #list == 0 then
            say('no weapon picked; //pf pick to choose later')
        else
            local names = {}
            for _, w in ipairs(list) do
                if not picker.untracked[w.name] then names[#names + 1] = w.name end
            end
            say((#names > 0 and ('tracking ' .. table.concat(names, ', ')) or 'no weapon tracked')
                .. (#hidden > 0 and ('; on your list, not shown: ' .. table.concat(hidden, ', ')) or '')
                .. ' (saved for ' .. char.name .. ')')
            local info = windower.ffxi.get_info()
            if info and not window_zone_ok(info.zone) then
                say('your //pf where setting shows the window only in Abyssea; //pf where always shows it everywhere')
            end
        end
        before = nil
        mark()
    elseif action.skip then
        picker_show(false)
        say('no problem; //pf pick when you are ready')
    end
end

-- The window: on top of everything, in the middle of the screen until you drag it somewhere
local placed = (tonumber(settings.picker_pos.x) or -1) >= 0
win = ui.window{id = 2, z = 20, title = 'PREMAforge', focus = true, on_click = picker_click,
                center = (not placed) and 'third' or nil, pos = placed and settings.picker_pos or nil,
                on_move = function(x, y)
                    settings.picker_pos.x, settings.picker_pos.y = x, y
                    save_settings()
                end}

-- While it's open: redraw once a second, so the counts stay current
local picker_tick = 0
windower.register_event('prerender', function()
    if not picker.open then return end
    local now = os.time()
    if now ~= picker_tick then
        picker_tick = now
        -- at setup the bags may still be loading: keep looking for weapons for a while
        if picker.setup and now % 3 == 0 then scan_bags() end
        picker_render()
    end
end)
hooks.redraw[#hooks.redraw + 1] = function() if picker.open then picker_render() end end

    -- Hand back the two functions the rest of the addon uses
    return picker_show, open_picker, scan_bags
end)()

-- The loading echo, in the same style as the other addons:
--   [PREMAforge] Author: Valdimar @ Phoenix 3.0  -  //pf help for commands
--   [PREMAforge] Loaded profile for Valdimar: Redemption (Lv85), Rhongomiant (Lv85).
local function load_echo()
    say(('Author: %s %s  -  //pf help for commands'):format(_addon.author, _addon.version))
    if char.name then
        refresh()   -- read your bags first, so the stages are right
        local list, hidden = {}, untracked_set()
        for _, w in ipairs(selected_weapons(true)) do
            local st = stage_of(w)
            list[#list + 1] = w.name .. (st == 'done' and ' (complete)' or (' (' .. stage_label(w, st) .. ')'))
                .. (hidden[w.name] and ' (not tracked)' or '')
        end
        say(('Loaded profile for %s: %s.'):format(char.name,
            #list > 0 and table.concat(list, ', ') or 'no weapon picked yet'))
    end
end

-- On login (or when the addon loads while logged in): load that character's
-- list, ask which weapons if they haven't picked yet, and show the loading echo
local function on_character(name)
    if not load_character(name) then return end
    before = nil
    mark()
    if not char.data.picked then open_picker(true) end
    coroutine.schedule(load_echo, 2)
end

-- Currencies 2: read every answer the game sends (opening the menu, or the Check button)
windower.register_event('incoming chunk', function(id, data)
    if (id == 0x118 or id == 0x113) and currency.read(data) then mark() end
    -- (9.0) the Assault log: which missions you've completed (0x056, type 0x00C0)
    -- (9.3) the game's "Completed Assaults" list (0x056) is every Assault ever done, which isn't
    -- what the Mythic quest counts, so it's still saved but not shown
    if id == 0x056 and tall.assault_read then tall.assault_read(data) end
end)
-- Temprix's list arrived: count again and redraw
geas.changed = function() before = nil; mark() end

-- Login loads the character; logout closes the picker and forgets the character
windower.register_event('login', function(name) on_character(name) end)
windower.register_event('logout', function()
    picker_show(false)
    char.name, char.data = nil, nil
end)

-- Clicks on the main window (ui.lua finds what's under the mouse; dragging is its job too):
-- the PREMA Forge bar's - / + toggles minimized, a header button runs its command, a key item row in the
-- tall layout shows that key item's steps (click it again to go back to the NEXT one)
hooks.main_click = function(a)
    if a == 'min' then
        settings.minimized = not settings.minimized
        save_settings()
        render()
    elseif type(a) == 'table' and a.cmd then
        windower.send_command(a.cmd)
    elseif type(a) == 'table' and a.nm then
        tall.pick[a.nm] = a.i     -- NEXT works on the key item you clicked
        render()
    elseif type(a) == 'table' and a.fold then
        tall.toggle(a.fold)
        render()
    end
end
-- When nui starts (or gives up), draw the main window again in the new way
hooks.redraw[#hooks.redraw + 1] = function() if shown then render() end end

-- On unload: save the settings (ui.lua leaves nui first)
windower.register_event('unload', function()
    nexus.unload()
    save_settings()
end)

-------------------------------------------------------------------------------
-- Lights window. A separate panel (//pf lights) that tallies the lights the
-- log says you gained in this Abyssea visit, shows exact values when a Conflux
-- Surveyor reports them, and lists which of your pop items gold chests here
-- can give.
-------------------------------------------------------------------------------
-- Its own function, so its locals don't count toward the main chunk's limit of 200
local lights_update, lights_is_shown = (function()
-- The seven lights, in the order shown: what each does, its cap, and how to raise it
local LIGHTS = {
    {key = 'pearlescent', name = 'Pearlescent', cap = 230, what = 'more chests of every kind',
     how = 'kill with a melee hit, job ability, avatar or DoT'},
    {key = 'azure',       name = 'Azure',       cap = 255, what = 'more and better blue chests',
     how = 'kill with magic'},
    {key = 'ruby',        name = 'Ruby',        cap = 255, what = 'more and better red chests',
     how = 'kill with a melee weapon skill'},
    {key = 'amber',       name = 'Amber',       cap = 255, what = 'more and better gold chests',
     how = 'kill with a magical weapon skill'},
    {key = 'golden',      name = 'Golden',      cap = 200, what = 'more EXP from kills',
     how = 'red chests (a stronger effect)'},
    {key = 'silvery',     name = 'Silvery',     cap = 200, what = 'more cruor from kills',
     how = 'red chests (a stronger effect)'},
    {key = 'ebon',        name = 'Ebon',        cap = 200, what = 'boosts every light (exact effect unknown)',
     how = 'red chests (a stronger effect), or kill NMs'},
}
-- Each light's text colour
local LIGHT_COLOR = {pearlescent = '\\cs(235,235,245)', azure = '\\cs(110,160,255)', ruby = '\\cs(255,90,110)',
                     amber = '\\cs(255,180,70)', golden = '\\cs(255,215,80)', silvery = '\\cs(200,205,215)',
                     ebon = '\\cs(150,120,190)'}

-- In the newer zones the maps list which key items gold chests give; in the
-- first six zones any pop item or key item can come from one.
local GOLD_LIST = {
    ['Abyssea - Uleguerand'] = {['Begrimed dragon hide'] = true, ['Decaying diremite fang'] = true},
    ['Abyssea - Altepa']     = {['Bloodied dragon ear'] = true, ['Resplendent roc quill'] = true},
    ['Abyssea - Grauberg']   = {['Vacant bugard eye'] = true, ['Variegated uragnite shell'] = true},
}

local lights = {}   -- per visit: [key] = {exact = n or nil, faint = n, mild = n, strong = n}
local lights_checked   -- os.time() of the last Conflux Surveyor report
-- Start a fresh tally (on entering a zone)
local function lights_reset()
    lights, lights_checked = {}, nil
    for _, l in ipairs(LIGHTS) do lights[l.key] = {faint = 0, mild = 0, strong = 0} end
end
lights_reset()

-- The lights window (layer 3): drag it anywhere, the spot is saved
local lights_redraw = {}   -- (lights_redraw.fn is set once lights_render exists)
local lights_win = ui.window{id = 3, z = 5, title = 'Lights', pos = settings.lights.pos,
                             on_move = function() save_settings() end,
                             on_click = function(a)
                                 if type(a) == 'table' and a.fold then
                                     tall.toggle(a.fold)
                                     if lights_redraw.fn then lights_redraw.fn() end
                                 end
                             end}
tall.lights_win = lights_win   -- (5.6) for the login handler, which is outside this block
-- Whether the lights window is on screen
local lights_shown = false

-- Needed pop items / key items for your current NMs that a gold chest here can give
local function gold_items(zone)
    local out, seen = {}, {}
    local list = GOLD_LIST[zone]
    local groups = active_nms()
    for _, g in ipairs(groups) do
        if not g.later and g.nm.zone == zone then
            local function walk(n)
                if n.label and n.state ~= 'have' and not seen[n.label] and (not list or list[n.label]) then
                    seen[n.label] = true
                    out[#out + 1] = n.label
                end
                if n.state ~= 'have' then for _, k in ipairs(n.kids or {}) do walk(k) end end
            end
            for _, k in ipairs(g.nm.kids) do walk(k) end
        end
    end
    return out
end

-- Write the lights window: each light's exact value (from a Surveyor) plus the
-- gains the log has shown since, then the gold chest list
local function lights_render()
    local L = {}
    L[#L + 1] = col(C.head, 'LIGHTS') .. col(C.dim, '  this visit' .. (lights_checked
        and ('   exact at ' .. os.date('%H:%M', lights_checked)) or ''))
    -- one row per light: name, value (exact / cap, or this visit's gains), and what it does
    local rows = {}
    for _, l in ipairs(LIGHTS) do
        local v = lights[l.key]
        local gains = {}
        if v.strong > 0 then gains[#gains + 1] = v.strong .. ' strong' end
        if v.mild > 0 then gains[#gains + 1] = v.mild .. ' mild' end
        if v.faint > 0 then gains[#gains + 1] = v.faint .. ' faint' end
        local val
        if v.exact then
            local c = v.exact >= l.cap and C.good or C.text
            val = col(c, v.exact .. ' / ' .. l.cap) .. col(C.dim, #gains > 0 and ('  +' .. table.concat(gains, ' +')) or '')
        else
            val = col(C.text, #gains > 0 and table.concat(gains, ', ') or '-') .. col(C.dim, '  (cap ' .. l.cap .. ')')
        end
        rows[#rows + 1] = {l = l, val = val}
    end
    if not lights_checked then
        L[#L + 1] = col(C.dim, 'Exact values: talk to a Conflux Surveyor')
    end

    local zone = zone_name_now()
    local gold = zone and gold_items(zone) or {}
    local d = ui.doc{}
    -- the light rows, in columns (name, value, what it does), under a heading that minimizes them
    local wname, wval = 0, 0
    for _, r in ipairs(rows) do
        wname = math.max(wname, ui.width(r.l.name))
        wval = math.max(wval, ui.width(ui.strip(r.val)))
    end
    local rows_open = tall.head(d, L[1], 'lights_rows')
    for _, r in ipairs(rows_open and rows or {}) do
        d:row({{m = (LIGHT_COLOR[r.l.key] or '') .. r.l.name .. '\\cr'},
               {at = wname + 12, m = r.val},
               {at = wname + wval + 26, m = col(C.dim, r.l.what)}},
              {plain = (LIGHT_COLOR[r.l.key] or '') .. pad(r.l.name, 12) .. '\\cr' .. r.val .. col(C.dim, '  ' .. r.l.what)})
    end
    -- how to raise each one (its + / - button shows or hides it)
    d:gap(4)
    if tall.head(d, col(C.head, 'HOW TO RAISE THEM'), 'lights_how', true) then
        d:line(col(C.dim, 'Every light: a red chest (Red Sturdy Pyxis) can give it'))
        for _, r in ipairs(rows) do
            d:row({{m = (LIGHT_COLOR[r.l.key] or '') .. r.l.name .. '\\cr'}, {at = wname + 12, m = col(C.text, r.l.how)}})
        end
    end
    for i = 2, #L do if L[i] == '' then d:gap(4) else d:line(L[i]) end end
    -- the pop items a gold chest here can give, under its own heading
    if #gold > 0 then
        d:gap(4)
        if tall.head(d, col(C.head, 'GOLD CHESTS HERE CAN GIVE YOU'), 'lights_gold', false, col(C.dim, tostring(#gold))) then
            for _, l in ipairs(wrap_list(gold, '', 46, C.pop)) do d:line(l) end
        end
    end
    lights_win:render(d)
end
lights_redraw.fn = lights_render

-- Show the lights window when it's turned on and you're in Abyssea, else hide it
local function lights_update()
    local info = windower.ffxi.get_info()
    local want = settings.lights.visible and info and info.logged_in and abyssea_zone_ids[info.zone] == true
    if want then
        lights_render()
        if not lights_shown then lights_win:show(true); lights_shown = true end
    elseif lights_shown then
        lights_win:show(false); lights_shown = false
    end
end

-- Lights reset when you leave Abyssea, and so does the Abyssea clock
windower.register_event('zone change', function(new_id)
    lights_reset()
    if not abyssea_zone_ids[new_id] then visit.ends, visit.warned = nil, {} end
    lights_update()
end)

hooks.redraw[#hooks.redraw + 1] = function() if lights_shown then lights_render() end end

-- The chat log: lights you gain, Surveyor reports, and Abyssea time
--   "Valdimar's body emits a strong golden light!"
--   "Visitant Light Intensity Pearlescent: 120 / Ebon: 30 Golden: 75 / Silvery: 40"
--   "Azure: 90 / Ruby: 60 / Amber: 45"
--   "Your visitant status will wear off in 25 minutes."
windower.register_event('incoming text', function(original)
    if not original then return end
    local text = lc(original:gsub('[\30\31]%Z', ''):gsub('[\127\239].', ''))

    -- A light you gained (only your own name counts)
    local who, how, color = text:match("(%S+)'s body emits a (%a+) (%a+) light")
    if who then
        local me = windower.ffxi.get_player()
        if me and lc(me.name) == who and lights[color] and lights[color][how] then
            lights[color][how] = lights[color][how] + 1
            if lights_shown then lights_render() end
        end
        return
    end

    -- A Conflux Surveyor report (two lines): exact values replace the tally
    local p, e, g, s = text:match('pearlescent: (%d+) / ebon: (%d+) golden: (%d+) / silvery: (%d+)')
    if p then
        for key, v in pairs({pearlescent = p, ebon = e, golden = g, silvery = s}) do
            lights[key] = {exact = tonumber(v), faint = 0, mild = 0, strong = 0}
        end
        lights_checked = os.time()
        if lights_shown then lights_render() end
        return
    end
    local a, r, am = text:match('azure: (%d+) / ruby: (%d+) / amber: (%d+)')
    if a then
        for key, v in pairs({azure = a, ruby = r, amber = am}) do
            lights[key] = {exact = tonumber(v), faint = 0, mild = 0, strong = 0}
        end
        lights_checked = os.time()
        if lights_shown then lights_render() end
        return
    end

    -- Abyssea time: set the clock, add an extension, or end it when you're sent out
    local n, unit = text:match('visitant status will wear off in (%d+) (%a+)')
    if n then
        visit.ends = os.time() + tonumber(n) * (unit:find('second', 1, true) and 1 or 60)
        if shown then render() end
        return
    end
    local ext = text:match('visitant status has been extended by (%d+) minute')
    if ext and visit.ends then
        visit.ends = visit.ends + tonumber(ext) * 60
        if shown then render() end
        return
    end
    if text:find('returning to the searing ward', 1, true) then
        visit.ends = os.time()
    end
end)
    -- Hand back the update function, and a way to ask whether the window is showing
    return lights_update, function() return lights_shown end
end)()

-- (6.4) How early the 'soon' alert fires, in minutes (0.5-10), and minutes as text ("2.5 min")
function tall.soon_lead()
    local m = tonumber(settings.soon_min) or 1
    return math.max(0.5, math.min(10, m))
end
function tall.mins(m)
    if m < 1 then return ('%d sec'):format(math.floor(m * 60 + 0.5)) end
    return ('%g min'):format(math.floor(m * 2 + 0.5) / 2)
end

-- Once a second: respawn windows opening, Abyssea time running low, and the
-- lights window; every frame: the flash
do -- (in a do block to keep the main chunk under Lua's 200-local limit)
-- respawn_seen: each timed NM's state last second; respawn_soon: the kill the
-- 'soon' warning was given for; tick_wall: the last second handled
local respawn_seen, respawn_soon, tick_wall = {}, {}, 0
windower.register_event('prerender', function()
    flash_tick()
    local wall = os.time()
    if wall == tick_wall then return end
    tick_wall = wall
    -- the PREMA Forge bar's countdowns (only redrawn when its text changes)
    if tall.bar_groups and tall.bar_text then
        local _, plain = tall.bar_text(tall.bar_groups)
        if plain ~= tall.bar_said then tall.draw_bar() end
    end

    -- Respawn alerts: soon_min minutes before the window, when it opens, when it's passed
    for name, t in pairs(TIMED) do
        local st, lo = respawn_state(t.name, t.respawn)
        -- A warning soon_min minutes ahead (//pf alert soon <minutes>), once per kill
        local lead = tall.soon_lead()
        if st == 'cooling' and lo <= lead * 60 and respawn_soon[name] ~= killed[t.name] then
            respawn_soon[name] = killed[t.name]
            alert('soon', ('%s: window opens in %s'):format(t.name, tall.mins(math.min(lead, lo / 60))))
        end
        if st == 'window' and respawn_seen[name] == 'cooling' then
            alert('respawn', t.name .. ' may be up now')
        end
        if st == 'up' and respawn_seen[name] == 'window' then
            alert('up', t.name .. ' should be up now')
        end
        respawn_seen[name] = st
    end

    local left = visit_left()
    if left then
        -- Under 10 minutes: leave (or extend) before it drops under 5, or you
        -- wait an hour to get back in
        local TIME_ALERTS = {
            {10, 'Under 10 min of Abyssea time: leave or extend in the next 5 min',
                 'Under 10 minutes of Abyssea time left. Leave (or extend your time) before it drops under 5 minutes: leaving with less than 5 left means waiting an hour to re-enter.'},
            {5,  'Under 5 min: leaving now means a 1-hour wait to re-enter',
                 'Under 5 minutes of Abyssea time left: if you leave now you\'ll have to wait an hour to enter again. Extend your time to avoid it.'},
        }
        for _, a in ipairs(TIME_ALERTS) do
            local m = a[1]
            if left <= m * 60 and left > 0 and not visit.warned[m] then
                visit.warned[m] = true
                alert('time', a[2])
                say(a[3])
            elseif left > m * 60 + 30 then
                visit.warned[m] = nil
            end
        end
    end

    lights_update()
end)
end

-------------------------------------------------------------------------------
-- Atma window. A separate panel (//pf atma) listing the NMs in this zone
-- that drop an Atma, and whether you have each one. Targeting an NM whose Atma
-- you don't have gives an alert.
-------------------------------------------------------------------------------
-- Its own function, so its locals don't count toward the main chunk's limit of 200
local atma_update, atma_is_shown, atma_unknown = (function()
-- NM Atmas by zone (BG Wiki, Category:Abyssea Atma): {NM name, Atma it drops}.
-- Synthetic Atmas from the Atma Fabricant aren't monster drops, so they're not here.
local ATMAS = {
    ['Abyssea - La Theine'] = {
        {'Hadhayosh', 'Atma of the Lion'},
        {'Briareus', 'Atma of the Stout Arm'},
        {'Karkinos', 'Atma of the Twin Claw'},
        {'Carabosse', 'Atma of Allure'},
        {'Ruminator', 'Atma of Eternity'},
        {'Ovni', 'Atma of the Heavens'},
        {'Lugarhoo', 'Atma of the Baying Moon'},
        {'Dozing Dorian', 'Atma of the Ebon Hoof'},
        {'Megamaw Mikey', 'Atma of Tremors'},
        {'Megantereon', 'Atma of the Savage Tiger'},
    },
    ['Abyssea - Konschtat'] = {
        {'Eccentric Eve', 'Atma of the Voracious Violet'},
        {'Bloodeye Vileberry', 'Atma of Cloak and Dagger'},
        {'Turul', 'Atma of the Stormbird'},
        {'Kukulkan', 'Atma of the Noxious Fang'},
        {'Fistule', 'Atma of Vicissitude'},
        {'Hadal Satiator', 'Atma of the Beyond'},
        {'Balaur', 'Atma of Stormbreath'},
        {'Alkonost', 'Atma of Gales'},
        {'Raskovnik', 'Atma of Thrashing Tendrils'},
        {'Khalamari', 'Atma of the Drifter'},
    },
    ['Abyssea - Tahrongi'] = {
        {'Lacovie', 'Atma of the Stronghold'},
        {'Chloris', 'Atma of the Harvester'},
        {'Glavoid', 'Atma of Dunes'},
        {'Iratham', 'Atma of the Cosmos'},
        {'Usurper', 'Atma of the Siren Shadow'},
        {'Myrmecoleon', 'Atma of the Impaler'},
        {'Chukwa', 'Atma of the Adamantine'},
        {'Adze', 'Atma of Calamity'},
        {'Cuelebre', 'Atma of the Claw'},
        {'Mictlantecuhtli', 'Atma of Baleful Bones'},
    },
    ['Abyssea - Attohwa'] = {
        {'Itzpapalotl', 'Atma of the Clawed Butterfly'},
        {'Ulhuadshi', 'Atma of the Desert Worm'},
        {'Titlacauan', 'Atma of the Undying'},
        {'Yaanei', 'Atma of the Impregnable Tower'},
        {'Smok', 'Atma of the Smoldering Sky'},
        {'Lusca', 'Atma of the Demonic Skewer'},
        {'Kampe', 'Atma of the Golden Claw'},
        {'Berstuk', 'Atma of the Glutinous Ooze'},
        {'Maahes', 'Atma of the Lightning Beast'},
        {'Nightshade', 'Atma of the Noxious Bloom'},
    },
    ['Abyssea - Misareaux'] = {
        {'Sobek', 'Atma of the Gnarled Horn'},
        {'Amhuluk', 'Atma of the Strangling Wind'},
        {'Cirein-croin', 'Atma of the Deep Devourer'},
        {'Kutharei', 'Atma of the Mounted Champion'},
        {'Ironclad Pulverizer', 'Atma of the Razed Ruins'},
        {'Tristitia', 'Atma of the Bludgeoning Brute'},
        {'Nehebkau', 'Atma of the Rapid Reptilian'},
        {'Avalerion', 'Atma of the Winged Enigma'},
        {'Karkatakam', 'Atma of the Cradle'},
        {'Nonno', 'Atma of the Untouched'},
    },
    ['Abyssea - Vunkerl'] = {
        {'Bukhis', 'Atma of the Sanguine Scythe'},
        {'Sedna', 'Atma of the Tusked Terror'},
        {'Durinn', 'Atma of the Minikin Monstrosity'},
        {'Sippoy', 'Atma of the Would-Be King'},
        {'Karkadann', 'Atma of the Blinding Horn'},
        {'Ketea', 'Atma of the Demonic Lash'},
        {'Seps', 'Atma of Apparitions'},
        {'Xan', 'Atma of the Shimmering Shell'},
        {'Chhir Batti', 'Atma of the Murky Miasma'},
        {'Hanuman', 'Atma of the Avaricious Ape'},
    },
    ['Abyssea - Altepa'] = {
        {'Rani', 'Atma of the Merciless Matriarch'},
        {'Orthrus', 'Atma of the Brother Wolf'},
        {'Dragua', 'Atma of the Earth Wyrm'},
        {'Bennu', 'Atma of the Ascending One'},
        {'Hedjedjet', 'Atma of the Scorpion Queen'},
        {'Cuijatender', 'Atma of a Thousand Needles'},
        {'Brulo', 'Atma of the Burning Effigy'},
        {'Ironclad Smiter', 'Atma of the Smiting Blow'},
        {'Amarok', 'Atma of the Lone Wolf'},
        {'Hazhdiha', 'Atma of the Crimson Scale'},
        {'Ouzelum', 'Atma of the Scarlet Wing'},
        {'Shaula', 'Atma of the Raised Tail'},
        {'Emperador de Altepa', 'Atma of the Sand Emperor'},
    },
    ['Abyssea - Uleguerand'] = {
        {'Pantokrator', 'Atma of the Omnipotent'},
        {'Apademak', 'Atma of the War Lion'},
        {'Isgebind', 'Atma of the Frozen Fetters'},
        {'Resheph', 'Atma of the Plaguebringer'},
        {'Empousa', 'Atma of the Shrieking One'},
        {'Indrik', 'Atma of the Holy Mountain'},
        {'Ogopogo', 'Atma of the Lake Lurker'},
        {'Ironclad Triturator', 'Atma of the Crushing Cudgel'},
        {'Dhorme Khimaira', 'Atma of Purgatory'},
        {'Kur', 'Atma of Blighted Breath'},
        {'Awahondo', 'Atma of the Persistent Predator'},
        {'Blanga', 'Atma of the Stone God'},
        {'Yaguarogui', 'Atma of the Sun Eater'},
    },
    ['Abyssea - Grauberg'] = {
        {'Raja', 'Atma of the Despot'},
        {'Alfard', 'Atma of the Solitary One'},
        {'Azdaja', 'Atma of the Winged Gloom'},
        {'Amphitrite', 'Atma of the Sea Daughter'},
        {'Fuath', 'Atma of the Hateful Stream'},
        {'Fleshflayer Killakriq', 'Atma of the Foe Flayer'},
        {'Maere', 'Atma of the Endless Nightmare'},
        {'Ironclad Sunderer', 'Atma of the Sundering Slash'},
        {'Ningishzida', 'Atma of Entwined Serpents'},
        {'Deelgeed', 'Atma of the Horned Beast'},
        {'Melo Melo', 'Atma of Aquatic Ardor'},
        {'Teugghia', 'Atma of the Fallen One'},
        {'Bomblix Flamefinger', 'Atma of Fires and Flares'},
    },
    ['Abyssea - Empyreal Paradox'] = {
        {'Shinryu', 'Atma of the Apocalypse'},
    },
}
local ATMA_BY_NM = {}   -- NM name -> {atma = name, zone = zone, ids = {key item ids}}
local atma_unknown = {} -- Atma names the game's key item list doesn't have
do
    -- Find each Atma's key item id by name, and list any the game's list doesn't know
    local want = {}
    for zone, list in pairs(ATMAS) do
        for _, e in ipairs(list) do
            local rec = {atma = e[2], zone = zone, ids = {}}
            ATMA_BY_NM[e[1]] = rec
            want[lc(e[2])] = rec
        end
    end
    for id, k in pairs(res.key_items) do
        local rec = want[lc(k.en)]
        if rec then rec.ids[id] = true end
    end
    for _, rec in pairs(ATMA_BY_NM) do
        if next(rec.ids) == nil then atma_unknown[#atma_unknown + 1] = rec.atma end
    end
end

-- Abyssites that drop from monsters in each Abyssea zone (BG Wiki, Category:Abyssea Abyssite):
-- {monsters that drop it, key item, what it does}. Quest, mission and Cruor Prospector ones aren't here.
local ABYSSITES = {
    ['Abyssea - Konschtat'] = {
        {{'Tonberry Bedeviler', 'Cryptonberry Occultist'}, 'azure abyssite of celerity', 'traverser stones refill faster'},
        {{'Ephemeral Limule', 'Pavan'}, 'azure abyssite of lenity', 'less EXP lost on KO'},
        {{'Fear Gorta'}, 'azure abyssite of the reaper', 'more cruor'},
    },
    ['Abyssea - Tahrongi'] = {
        {{'Ephemeral Clionid', 'Manananggal', 'Quetzalli'}, 'viridian abyssite of avarice', 'hold more traverser stones'},
        {{'Cuelebre', 'Ephemeral Limule', 'Manananggal'}, 'viridian abyssite of destiny', 'better gold chests'},
        {{'Bhumi', 'Manananggal', 'Mictlantecuhtli'}, 'viridian abyssite of merit', '+10% HP / +5% MP'},
    },
    ['Abyssea - La Theine'] = {
        {{'Mangy-tailed Marvin'}, 'scarlet abyssite of lenity', 'less EXP lost on KO'},
        {{'Chasmic Hornet'}, 'scarlet abyssite of perspicacity', 'more EXP'},
        {{'Ovni'}, 'scarlet abyssite of sojourn', '+3 min visitant time'},
    },
    ['Abyssea - Attohwa'] = {
        {{'Wherwetrice'}, 'jade abyssite of expertise', 'martellos more often'},
        {{'Warbler'}, 'jade abyssite of merit', '+10% HP / +5% MP'},
        {{'Mielikki'}, 'jade abyssite of sojourn', '+3 min visitant time'},
    },
    ['Abyssea - Misareaux'] = {
        {{'Npfundlwa'}, 'sapphire abyssite of fortune', 'more chests'},
        {{'Flame Skimmer'}, 'sapphire abyssite of furtherance', '+10 attribute bonus'},
        {{'Tuskertrap'}, 'sapphire abyssite of lenity', 'less EXP lost on KO'},
    },
    ['Abyssea - Vunkerl'] = {
        {{'Armillaria'}, 'crimson abyssite of acumen', 'chest lock hints'},
        {{'Pascerpot'}, 'crimson abyssite of confluence', 'cheaper confluxes'},
        {{'Iktomi'}, 'crimson abyssite of destiny', 'better gold chests'},
    },
    ['Abyssea - Altepa'] = {
        {{'Koios'}, 'emerald abyssite of acumen', 'chest lock hints'},
        {{'Long-Barreled Chariot'}, 'emerald abyssite of fortune', 'more chests'},
        {{'Waugyl'}, 'emerald abyssite of sojourn', '+3 min visitant time'},
    },
    ['Abyssea - Uleguerand'] = {
        {{'Veri Selen'}, 'vermillion abyssite of guerdon', 'temporary items on entry'},
        {{'Impervious Chariot'}, 'vermillion abyssite of kismet', 'better blue chests'},
        {{'Chione'}, 'verm. abyssite of perspicacity', 'more EXP'},
    },
    ['Abyssea - Grauberg'] = {
        {{'Xibalba'}, 'indigo abyssite of merit', '+10% HP / +5% MP'},
        {{'Assailer Chariot'}, 'indigo abyssite of sojourn', '+3 min visitant time'},
        {{'Gamayun'}, 'indigo abyssite of the reaper', 'more cruor'},
    },
}
local ABYSSITE_BY_NM = {}   -- monster name -> {{name, effect, ids}, ...} (Manananggal drops three)
do
    local by_name = {}
    for id, k in pairs(res.key_items) do
        local n = lc(k.en)
        if n:find('abyssite') then by_name[n] = by_name[n] or {}; by_name[n][id] = true end
    end
    for _, list in pairs(ABYSSITES) do
        for _, e in ipairs(list) do
            e.ids = by_name[lc(e[2])] or {}
            if next(e.ids) == nil then atma_unknown[#atma_unknown + 1] = e[2] end
            for _, nm in ipairs(e[1]) do
                ABYSSITE_BY_NM[nm] = ABYSSITE_BY_NM[nm] or {}
                table.insert(ABYSSITE_BY_NM[nm], e)
            end
        end
    end
end
-- the abyssite's name as the game shows it: "Azure Abyssite of Celerity"
local function abyssite_title(n) return (n:gsub('^verm%.', 'Vermillion'):gsub("(%a)([%w']*)", function(a, b) return a:upper() .. b end):gsub(' Of ', ' of '):gsub(' The ', ' the ')) end
local function has_ki(ids)
    if next(ids) == nil then return nil end
    for id in pairs(ids) do if last_kis[id] then return true end end
    return false
end

-- true / false, or nil when the game's key item list doesn't know that Atma
local function has_atma(rec)
    if next(rec.ids) == nil then return nil end
    for id in pairs(rec.ids) do if last_kis[id] then return true end end
    return false
end

-- NM names that appear anywhere in the chains you're working on now
local function chain_names()
    local set = {}
    for _, g in ipairs(active_nms()) do
        if not g.later and not g.nm.material then
            set[g.nm.name] = true
            local function walk(n)
                if n.from then set[n.from] = true end
                for _, k in ipairs(n.kids or {}) do walk(k) end
            end
            for _, k in ipairs(g.nm.kids) do walk(k) end
        end
    end
    return set
end

-- The Atma window (layer 4): drag it anywhere, the spot is saved
local atma_redraw = {}
local atma_win = ui.window{id = 4, z = 5, title = 'Atma', pos = settings.atma.pos,
                           on_move = function() save_settings() end,
                           on_click = function(a)
                               if type(a) == 'table' and a.fold then
                                   tall.toggle(a.fold)
                                   if atma_redraw.fn then atma_redraw.fn() end
                               end
                           end}
tall.atma_win = atma_win   -- (5.6) for the login handler, which is outside this block
-- Whether the Atma window is on screen
local atma_shown = false

-- Write the Atma window: how many of this zone's Atmas you own, your target's
-- Atma, then every Atma NM here (missing ones first, those in your chains on top)
local function atma_render()
    local zone = zone_name_now()
    local list = zone and ATMAS[zone] or {}
    local inchain = chain_names()
    local got, known = 0, 0
    for _, e in ipairs(list) do
        local h = has_atma(ATMA_BY_NM[e[1]])
        if h ~= nil then known = known + 1 end
        if h then got = got + 1 end
    end

    local L = {}
    L[#L + 1] = col(C.head, 'ATMA') .. col(C.dim, '  ' .. (zone and (zone:gsub('^Abyssea %- ', '')) or ''))
        .. '   ' .. col(got == known and C.good or C.warn, ('%d/%d owned'):format(got, known))

    -- What you're targeting, if it drops an Atma
    local t = windower.ffxi.get_mob_by_target('t')
    local tr = t and ATMA_BY_NM[t.name]
    if tr then
        local h = has_atma(tr)
        L[#L + 1] = col(C.dim, 'target: ') .. col(C.text, t.name .. '  ')
            .. (h == false and col(C.bad, 'MISSING ' .. tr.atma) or col(C.good, 'Atma owned'))
    end
    L[#L + 1] = ''

    -- Missing first (NMs in your chains at the top), then owned
    local rows = {}
    for _, e in ipairs(list) do
        local h = has_atma(ATMA_BY_NM[e[1]])
        rows[#rows + 1] = {nm = e[1], atma = (e[2]:gsub('^Atma of ', '')), have = h, chain = inchain[e[1]]}
    end
    table.sort(rows, function(a, b)
        if (a.have == true) ~= (b.have == true) then return a.have ~= true end
        if (a.chain == true) ~= (b.chain == true) then return a.chain == true end
        return a.nm < b.nm
    end)
    local owned = {}
    for _, r in ipairs(rows) do
        local mark = r.have == true and col(C.good, '[x] ') or (r.have == nil and col(C.dim, '[?] ') or col(C.bad, '[ ] '))
        local line = mark .. col(r.have and C.dim or C.text, pad(r.nm, 22))
            .. col(r.have and C.dim or C.nm, pad(r.atma, 24))
            .. ((r.chain and not r.have) and col(C.pop, 'your chain') or '')
        if r.have == true then owned[#owned + 1] = line else L[#L + 1] = line end
    end
    if #list == 0 then L[#L + 1] = col(C.dim, 'No Atma NMs in this zone') end
    local d = ui.doc{}
    -- the heading minimizes the Atma list; the ones you own are under their own heading
    if tall.head(d, L[1], 'atma_list') then
        for i = 2, #L do if L[i] == '' then d:gap(4) else d:line(L[i]) end end
        if #owned > 0 then
            d:gap(3)
            if tall.head(d, col(C.dim, 'OWNED'), 'atma_owned', true, col(C.good, tostring(#owned))) then
                for _, l in ipairs(owned) do d:line(l) end
            end
        end
    end
    -- Abyssites that monsters here drop (missing first): their own section, shown even
    -- while the Atma list above is minimized
    do
        local ab = zone and ABYSSITES[zone] or {}
        if #ab > 0 then
            local arows, agot = {}, 0
            for _, e in ipairs(ab) do
                local h = has_ki(e.ids)
                if h then agot = agot + 1 end
                arows[#arows + 1] = {e = e, have = h}
            end
            table.sort(arows, function(a, b) return (a.have == true) ~= (b.have == true) and a.have ~= true end)
            d:gap(4)
            if tall.head(d, col(C.head, 'ABYSSITES'), 'atma_abyssite', nil,
                         col(agot == #ab and C.good or C.warn, ('%d/%d owned'):format(agot, #ab))) then
                -- what you're targeting, if it drops one
                for i, e in ipairs(t and ABYSSITE_BY_NM[t.name] or {}) do
                    local h = has_ki(e.ids)
                    d:line((i == 1 and (col(C.dim, 'target: ') .. col(C.text, t.name .. '  ')) or '        ')
                        .. (h == false and col(C.bad, 'MISSING ' .. abyssite_title(e[2])) or col(C.good, abyssite_title(e[2]) .. ' owned')))
                end
                for _, r in ipairs(arows) do
                    local mark = r.have == true and col(C.good, '[x] ') or (r.have == nil and col(C.dim, '[?] ') or col(C.bad, '[ ] '))
                    d:line(mark .. col(r.have and C.dim or C.nm, abyssite_title(r.e[2]))
                        .. col(C.dim, '  ' .. r.e[3]))
                    d:line('    ' .. col(r.have and C.dim or C.text, table.concat(r.e[1], ', ')))
                end
            end
        end
    end
    atma_win:render(d)
end
atma_redraw.fn = atma_render

-- Show the Atma window when it's turned on and this zone has Atma NMs, else hide it
local function atma_update()
    local info = windower.ffxi.get_info()
    local zone = zone_name_now()
    local want = settings.atma.visible and info and info.logged_in and zone and ATMAS[zone] ~= nil
    if want then
        atma_render()
        if not atma_shown then atma_win:show(true); atma_shown = true end
    elseif atma_shown then
        atma_win:show(false); atma_shown = false
    end
end

hooks.redraw[#hooks.redraw + 1] = function() if atma_shown then atma_render() end end

-- Say so when you get an Atma this character has never had before. Each
-- character's Atmas are remembered in its save file, so reloading or logging
-- in (when the game sends key items a few at a time) doesn't list them again.
-- The first time, they're saved quietly.
local function atma_check_new()
    if next(last_kis) == nil or not char.data then return end
    local saved = {}
    for a in tostring(char.data.atmas or ''):gmatch('[^;]+') do saved[a] = true end
    local added = {}
    for _, rec in pairs(ATMA_BY_NM) do
        if has_atma(rec) and not saved[rec.atma] then
            saved[rec.atma] = true
            added[#added + 1] = rec.atma
        end
    end
    if #added == 0 then return end
    if char.data.atmas_seeded and settings.announce then
        for _, a in ipairs(added) do say('new Atma: ' .. a) end
    end
    local list = {}
    for a in pairs(saved) do list[#list + 1] = a end
    table.sort(list)
    char.data.atmas = table.concat(list, ';')
    char.data.atmas_seeded = true
    config.save(char.data, 'all')
end

-- Every frame: has the target changed? Alert for an NM whose Atma you don't
-- have (once per NM every 5 minutes). Once a second: the window and new Atmas.
local atma_target, atma_alerted, atma_wall = nil, {}, 0
windower.register_event('prerender', function()
    local t = windower.ffxi.get_mob_by_target('t')
    local name = t and t.name or nil
    if name ~= atma_target then
        atma_target = name
        local rec = name and ATMA_BY_NM[name]
        if rec and next(last_kis) ~= nil and has_atma(rec) == false and (os.time() - (atma_alerted[name] or 0)) > 300 then
            atma_alerted[name] = os.time()
            alert('atma', ('%s drops %s: you don\'t have it'):format(name, rec.atma))
            say(('%s drops %s, which you don\'t have'):format(name, rec.atma))
        end
        if name and next(last_kis) ~= nil and (os.time() - (atma_alerted['ab:' .. name] or 0)) > 300 then
            for _, e in ipairs(ABYSSITE_BY_NM[name] or {}) do
                if has_ki(e.ids) == false then
                    atma_alerted['ab:' .. name] = os.time()
                    alert('atma', ('%s drops %s: you don\'t have it'):format(name, abyssite_title(e[2])))
                    say(('%s drops %s, which you don\'t have'):format(name, abyssite_title(e[2])))
                    break
                end
            end
        end
        if atma_shown then atma_render() end
    end
    local wall = os.time()
    if wall ~= atma_wall then
        atma_wall = wall
        atma_update()
        atma_check_new()
    end
end)
    -- Hand back the update function, a way to ask whether it's showing, and the
    -- Atmas the key item list doesn't know (listed by //pf atma)
    return atma_update, function() return atma_shown end, atma_unknown
end)()

-------------------------------------------------------------------------------
-- Procs window. A separate panel (//pf procs, or the Procs button in the
-- header) listing the weapon skills that red proc in Abyssea, by element: the
-- ones you can use with your weapon now are ticked, and when the log has said
-- what your target is weak to, that element is marked.
-------------------------------------------------------------------------------
-- Its own function, so its locals don't count toward the main chunk's limit of 200
local procs_update, procs_is_shown = (function()
-- Each element's text colour
local EL_COLOR = {
    Fire = '\\cs(255,110,80)', Ice = '\\cs(140,210,255)', Wind = '\\cs(110,220,140)', Earth = '\\cs(210,170,100)',
    Lightning = '\\cs(220,140,255)', Light = '\\cs(255,245,180)', Dark = '\\cs(170,150,200)',
}

-- The Procs window (layer 5): drag it anywhere, the spot is saved
local procs_redraw = {}
local procs_win = ui.window{id = 5, z = 5, title = 'Red procs', pos = settings.procs.pos,
                            on_move = function() save_settings() end,
                            on_click = function(a)
                                if type(a) == 'table' and a.fold then
                                    tall.toggle(a.fold)
                                    if procs_redraw.fn then procs_redraw.fn() end
                                end
                            end}
tall.procs_win = procs_win   -- (5.6) for the login handler, which is outside this block
-- Whether the Procs window is on screen
local procs_shown = false

-- Write the window: your target's weakness (if known), then each element and
-- its weapon skills, ticking the ones you have now
local function procs_render()
    local mine = {}
    for _, m in ipairs(my_red_ws()) do mine[m.name] = true end
    local t, f = current_fiend()
    local weak = f and f.el or nil

    local L = {}
    L[#L + 1] = col(C.head, 'RED PROC WEAPON SKILLS')
    if t and weak then
        L[#L + 1] = col(C.dim, 'target: ') .. col(C.text, t.name) .. col(C.dim, '  weak to ')
            .. (EL_COLOR[weak] or C.text) .. weak .. '\\cr'
            .. (f.red and col(C.good, '  proc landed') or '')
    elseif t then
        L[#L + 1] = col(C.dim, 'target: ') .. col(C.text, t.name)
            .. ((f and f.red) and col(C.good, '  proc landed') or col(C.dim, '  weakness not known yet'))
    end
    local function element(d, e)
        local here = (weak == e.el)
        d:line((here and col(C.pop, '> ') or '  ') .. (EL_COLOR[e.el] or C.text) .. e.el .. '\\cr'
            .. (here and col(C.pop, '  <- your target') or ''))
        for _, w in ipairs(e.ws) do
            local have = mine[w[1]]
            d:line('    ' .. (have and col(C.good, '[x] ') or col(C.dim, '[ ] '))
                .. col(have and C.good or C.text, pad(w[1], 18)) .. col(C.dim, w[2]))
        end
    end
    local d = ui.doc{}
    -- heading ([x] = usable with your weapon now); your target's element first, the rest below
    tall.head(d, L[1], 'procs_head', false, col(C.dim, '[x] usable now'))
    for i = 2, #L do d:line(L[i]) end
    if tall.is('procs_head') then procs_win:render(d) return end
    d:gap(3)
    for _, e in ipairs(RED_WS) do if weak == e.el then element(d, e) end end
    if tall.head(d, col(C.dim, weak and 'OTHER ELEMENTS' or 'BY ELEMENT'), 'procs_others') then
        for _, e in ipairs(RED_WS) do if weak ~= e.el then element(d, e) end end
    end
    procs_win:render(d)
end
procs_redraw.fn = procs_render
tall.procs_redraw = function() if procs_shown then procs_render() end end

-- Show the window when it's turned on (and you're logged in), else hide it
local function procs_update()
    local info = windower.ffxi.get_info()
    local want = settings.procs.visible and info and info.logged_in
    if want then
        procs_render()
        if not procs_shown then procs_win:show(true); procs_shown = true end
    elseif procs_shown then
        procs_win:show(false); procs_shown = false
    end
end

hooks.redraw[#hooks.redraw + 1] = function() if procs_shown then procs_render() end end

-------------------------------------------------------------------------------
-- //pf roe4: RoE Quests 4 (Peculiar Foes I-XV), five to a page. Each foe, where its
-- Peculiar Footprints are, and the quickest way there. Sources: BG Wiki / FFXIclopedia
-- "Records of Eminence: Other" and the PFtracker addon's route list.
do
    -- {numeral, foe, zone, where in it, quickest way, TVR mission that unlocks it, if that fails}
    local FOES = {
        {'I',    'Awoken Hildesvini',      'Wajaom Woodlands', '(H-13)',         'Unity 135 tele to Wajaom Woodlands', '4-4'},
        {'II',   'Awoken Mokkuralfi',      'Mount Zhayolm', '(I-10)',            'Voidwatch tele to Mount Zhayolm', '4-4'},
        {'III',  'Awoken Vampyr Jarl',     'Caedarva Mire', 'Hediva Isle (I-6)', 'Unity 135 tele to Caedarva Mire', '4-4',
                 'no Unity warp: Nyzul Isle Staging Point, NE teleporter (H-8), then East teleporter, exit to Caedarva Mire'},
        {'IV',   'Awoken Gorgimera',       'Beaucedine Glacier', '(K-6)',        "HP Fei'Yin, cast Escape", '5-5',
                 "or Unity 128 tele to Fei'Yin and run back out"},
        {'V',    'Awoken Ariri Samariri',  'Palborough Mines', 'map 3 (G-10)',   'HP #1 Palborough Mines', '5-5'},
        {'VI',   'Awoken Hrungnir',        'Aydeewa Subterrane', 'map 2 (E-7)',  'Survival Guide to Aydeewa Subterrane', '6-3'},
        {'VII',  'Awoken Morbol Emperor',  'Arrapago Reef', 'map 3 (H-6)',       'Survival Guide to Caedarva Mire, run east into Arrapago Reef', '6-3'},
        {'VIII', 'Awoken Stoorworm',       'Reisenjima', 'Ethereal Ingress #9',  'Dimensional Ring to Reisenjima, warp to Ingress #9', '7-4',
                 'no #9 yet: warp to Ingress #5, walk south in the river along column J to the "???" Ingress'},
        {'IX',   'Awoken Dendainsonne',    'Western Altepa Desert', '(I-6)',     'Unity 125 tele to W. Altepa, footprints NW of where you zone in', '7-4'},
        {'X',    'Awoken Freke',           'Batallia Downs', '(J-7)',            'HP #1 Upper Jeuno, zone into Batallia; on the road toward the middle of J-7', '8-3'},
        {'XI',   'Awoken Tanngrisnir',     'Qufim Island', '(G-8)',              'HP Qufim Island', '8-3'},
        {'XII',  'Awoken Nihhus',          'Kamihr Drifts', '(F-8)',             "HP Ra'Kaznar Inner Court, cast Escape", '9-4',
                 "or waypoint to Outer Ra'Kaznar and walk out the door"},
        {'XIII', 'Awoken Hakenmann',       'Rala Waterways', '(N-5)',            'HP #1 Eastern Adoulin, enter Rala Waterways at (F-7)', '9-4'},
        {'XIV',  'Awoken Andhrimnir',      'Newton Movalpolos', '(L-9)',         'HP #1 Newton Movalpolos', '10-6'},
        {'XV',   'Awoken Angantyr, Hjorvarth, Hrani', 'Xarcabard', '(D-8)',      'HP Castle Zvahl Keep, cast Escape', '10-6',
                 'or Survival Guide to Castle Zvahl Baileys and run back. All three must die; then see Elijah for the items'},
    }
    local PER = 5
    local pages = math.ceil(#FOES / PER)
    local BY_NUM = {}
    for i, f in ipairs(FOES) do BY_NUM[f[1]] = i end
    -- the game's completion flag for each foe (0x112), shown as a "?" by a foe not ticked
    tall.roe_flags = tall.roe_flags or {}

    -- Which you've done this month, per character: "IX=<epoch>,...", from the game's
    -- "You have completed the following Records of Eminence objective: Peculiar Foes IX (M)."
    -- They reset at each monthly version update; an entry from before the 1st of this month
    -- (Japan time, when the updates go out) no longer counts.
    -- They reset at the monthly version update (around the 10th, a different day each month).
    -- The game itself says which are done: its Records of Eminence packets (0x112, the completed
    -- objectives, sent at login; 0x111, the ones you have set). Each foe's objective number is
    -- learned the first time you complete it (it drops out of your set objectives just then), and
    -- from then on those packets tick and untick it, so the version update clears it by itself.
    -- Until a foe's number is known, a tick simply lapses after 31 days.
    local function done_all()
        local t, since = {}, os.time() - 31 * 86400
        for k, v in tostring(char.data and char.data.roe4 or ''):gmatch('([IVX]+)=(%d+)') do
            if tonumber(v) >= since then t[k] = tonumber(v) end
        end
        return t
    end
    local function done_save(t)
        if not char.data then return end
        local parts = {}
        for k, v in pairs(t) do parts[#parts + 1] = k .. '=' .. v end
        table.sort(parts)
        char.data.roe4 = table.concat(parts, ',')
        config.save(char.data, 'all')
    end
    -- the 15th just got ticked: close the window (//pf roe4 opens it again)
    local close_if_all
    function close_if_all(t)
        local n = 0
        for _ in pairs(t) do n = n + 1 end
        if n < #FOES then return false end
        say('All 15 Peculiar Foes done this month. Closing the RoE window (//pf roe4 opens it again).')
        settings.roe.visible = false
        save_settings()
        return true
    end
    local redraw = {}
    local shown = false
    local win = ui.window{id = 7, z = 5, title = 'RoE Quests 4', pos = settings.roe.pos,
        on_move = function() save_settings() end,
        on_click = function(a)
            if type(a) ~= 'table' then return end
            if a.roe then
                local p = (tonumber(settings.roe.page) or 1) + a.roe
                if p < 1 then p = pages elseif p > pages then p = 1 end   -- wraps round
                settings.roe.page = p
                save_settings()
            elseif a.roe_close then
                settings.roe.visible = false
                save_settings()
            end
            if redraw.fn then redraw.fn() end
        end}

    local function render()
        local page = math.max(1, math.min(pages, tonumber(settings.roe.page) or 1))
        local here = res.zones[(windower.ffxi.get_info() or {}).zone or 0]
        here = here and here.en or ''
        local first, last = (page - 1) * PER + 1, math.min(#FOES, page * PER)
        local done = done_all()
        local ndone = 0
        for _ in pairs(done) do ndone = ndone + 1 end
        local d = ui.doc{width = 380}
        d:header(col(C.head, 'PECULIAR FOES ') .. col(C.dim, ('%s-%s  (%d/%d)  '):format(FOES[first][1], FOES[last][1], page, pages))
                 .. col(ndone == #FOES and C.good or C.warn, ndone .. '/' .. #FOES .. ' done'),
                 {{label = '<', action = {roe = -1}}, {label = '>', action = {roe = 1}}, {label = 'x', action = {roe_close = true}}})
        for i = first, last do
            local f = FOES[i]
            local at = f[3] == here
            d:gap(i > first and 4 or 2)
            local when = done[f[1]]
            local mark = when and col(C.good, '[x] ') or col(C.dim, '[ ] ')
            d:line(mark .. (at and col(C.pop, '> ') or '') .. col(when and C.dim or (at and C.good or C.nm), 'Peculiar Foes ' .. f[1])
                .. col(C.dim, ' - ') .. col(when and C.dim or C.text, f[2])
                .. (when and col(C.good, '  done ' .. os.date('%b %d', when)) or '')
                .. ((not when and tall.roe_flags[f[1]]) and col(C.warn, '  ?') or ''))
            if not when then
                if tall.roe_flags[f[1]] then
                    d:line('    ' .. col(C.warn, '? the game says completed, maybe an earlier month: ') .. col(C.dim, '//pf roe4 done ' .. f[1]))
                end
                d:line('    ' .. col(C.head, f[3] .. ' ' .. f[4]) .. (at and col(C.good, '  you are here') or ''))
                for _, part in ipairs(wrap(f[5], 380 - 34)) do d:line('    ' .. col(C.pop, part)) end
                if f[7] then
                    for _, part in ipairs(wrap(f[7], 380 - 34)) do d:line('    ' .. col(C.dim, part)) end
                end
            end
        end
        win:render(d)
    end
    redraw.fn = render

    local function update()
        local info = windower.ffxi.get_info()
        local want = settings.roe.visible and info and info.logged_in
        if want then
            render()
            if not shown then win:show(true); shown = true end
        elseif shown then
            win:show(false); shown = false
        end
    end
    hooks.redraw[#hooks.redraw + 1] = function() if shown then render() end end

    -- //pf roe4 [on|off|next|prev|<page>]
    function tall.roe4(arg, arg2)
        arg = lc(arg)
        local num = arg2 and arg2:upper()
        -- a plain number works too: 6 = VI
        if num and tonumber(num) and FOES[tonumber(num)] then num = FOES[tonumber(num)][1] end
        if (arg == 'done' or arg == 'undo') and not (num and BY_NUM[num]) then
            say('Which one? //pf roe4 ' .. arg .. ' <1-15 or I-XV>')
            return
        end
        if (arg == 'done' or arg == 'undo') and num and BY_NUM[num] then
            local t = done_all()
            t[num] = arg == 'done' and os.time() or nil
            done_save(t)
            say(('Peculiar Foes %s marked %s'):format(num, arg == 'done' and 'done' or 'not done'))
            if arg == 'done' then close_if_all(t) end
            update()
            return
        elseif arg == 'reset' then
            done_save({})
            say('Peculiar Foes: all marked not done')
            update()
            return
        elseif arg == 'next' or arg == 'prev' then
            settings.roe.visible = true
            win.on_click({roe = arg == 'next' and 1 or -1})
        elseif tonumber(arg) then
            settings.roe.visible = true
            settings.roe.page = math.max(1, math.min(pages, tonumber(arg)))
        else
            if arg == 'on' then settings.roe.visible = true
            elseif arg == 'off' then settings.roe.visible = false
            else settings.roe.visible = not settings.roe.visible end
        end
        save_settings()
        update()
    end

    local wall = 0
    windower.register_event('prerender', function()
        local t = os.time()
        if t ~= wall then wall = t; update() end
    end)
    -- "You have completed the following Records of Eminence objective: Peculiar Foes IX (M)."
    windower.register_event('incoming text', function(original)
        if not original or not char.data then return end
        -- the foe's name is coloured in the log: strip the colour and auto-translate codes first
        local clean = original:gsub('[\30\31]%Z', ''):gsub('[\127\239].', '')
        local num = clean:match('Records of Eminence objective:%s*Peculiar Foes ([IVX]+)')
        if not num or not BY_NUM[num] then return end
        tall.roe_learn(num)
        local t = done_all()
        if t[num] then return end
        t[num] = os.time()
        done_save(t)
        local nxt
        for i = BY_NUM[num] + 1, #FOES do if not t[FOES[i][1]] then nxt = FOES[i] break end end
        say(('Peculiar Foes %s done.'):format(num) .. (nxt and (' Next: %s %s - %s'):format(nxt[1], nxt[2], nxt[5]) or ''))
        if close_if_all(t) then update() elseif shown then render() end
    end)
    windower.register_event('login', function()
        coroutine.schedule(function() win.pos = settings.roe.pos; win:move(settings.roe.pos.x, settings.roe.pos.y) end, 1)
    end)

    -- Objective numbers learned so far, "VI=4321,...": the same for every character, so they're in
    -- their own shared file (6.5; settings are per character now). Ones learned before 6.5 sit in
    -- the character's settings.roe.ids and are moved over the first time they're needed.
    local roe_file = config.load('data/roe_ids.xml', {ids = ''})
    -- (7.0) The 15 objective numbers, built in: Peculiar Foes I-XV are objectives 3789-3803 (the same in
    -- the PeculiarFoes and MogStocker addons). Kills from before PREMAforge watched are then known too,
    -- and nothing has to be learned. Learned numbers are still read, but these win.
    local BUILTIN = {}
    for i, f in ipairs(FOES) do BUILTIN[f[1]] = 3788 + i end
    local function ids()
        local t = {}
        for k, v in tostring(roe_file.ids or ''):gmatch('([IVX]+)=(%d+)') do t[k] = tonumber(v) end
        local moved = false
        for k, v in tostring(settings.roe.ids or ''):gmatch('([IVX]+)=(%d+)') do
            if not t[k] then t[k], moved = tonumber(v), true end
        end
        if moved then
            local parts = {}
            for k, v in pairs(t) do parts[#parts + 1] = k .. '=' .. v end
            table.sort(parts)
            roe_file.ids = table.concat(parts, ',')
            config.save(roe_file, 'all')
        end
        for k, v in pairs(BUILTIN) do t[k] = v end
        return t
    end
    -- 0x111: the objectives you have set, 30 slots of (12-bit id, 20-bit progress)
    local active, prev_active, active_at = {}, {}, 0
    local learn = nil   -- {num, before, at}: a completion line waiting for the 0x111 that follows it
    local function try_learn()
        if not learn then return end
        local gone = {}
        for id in pairs(learn.before) do if not active[id] then gone[#gone + 1] = id end end
        if #gone == 1 then
            local t = ids()
            t[learn.num] = gone[1]
            local parts = {}
            for k, v in pairs(t) do parts[#parts + 1] = k .. '=' .. v end
            table.sort(parts)
            roe_file.ids = table.concat(parts, ',')
            config.save(roe_file, 'all')
            learn = nil
        elseif os.clock() - learn.at > 15 then learn = nil end
    end
    function tall.roe_learn(num)
        if ids()[num] then return end
        -- the completion line can come just before or just after the 0x111 that drops it
        if os.clock() - active_at < 3 then
            -- the 0x111 that just came may already have dropped it
            learn = {num = num, before = prev_active, at = os.clock()}
            try_learn()
            if not learn then return end
        end
        learn = {num = num, before = active, at = os.clock()}
    end
    windower.register_event('incoming chunk', function(id, data)
        if id == 0x111 and #data >= 124 then
            prev_active, active, active_at = active, {}, os.clock()
            for i = 0, 29 do
                local b1, b2 = data:byte(5 + i * 4, 6 + i * 4)
                local qid = b1 + (b2 % 16) * 256
                if qid > 0 then active[qid] = true end
            end
            try_learn()
            -- a foe whose objective is set again isn't done (a new month)
            if not char.data then return end
            local t, changed = done_all(), false
            for num, qid in pairs(ids()) do
                if active[qid] and t[num] then t[num] = nil; changed = true end
            end
            if changed then done_save(t); if shown then render() end end
        elseif id == 0x112 and #data >= 136 and char.data then
            -- the completed objectives: 1024 per packet, 'Order' says which 1024
            local order = data:byte(133) + data:byte(134) * 256
            local t, changed = done_all(), false
            for num, qid in pairs(ids()) do
                if math.floor(qid / 1024) == order then
                    local i = qid % 1024
                    local done = math.floor(data:byte(5 + math.floor(i / 8)) / 2 ^ (i % 8)) % 2 == 1
                    -- (7.0) This flag may mean "ever completed", not "this month" (the PeculiarFoes
                    -- addon found it does), so it never ticks a foe; it only shows a "?" by it. A clear
                    -- flag does mean not done, so that still unticks.
                    if (tall.roe_flags[num] or false) ~= done then tall.roe_flags[num] = done; changed = true end
                    if not done and t[num] then t[num] = nil; changed = true end
                end
            end
            if changed then done_save(t); if shown then render() end end
        end
    end)
end

-- Once a second: show/hide and redraw (your weapon and target change as you play)
local procs_wall = 0
windower.register_event('prerender', function()
    local wall = os.time()
    if wall ~= procs_wall then
        procs_wall = wall
        procs_update()
    end
end)

-- Hand back the update function, and a way to ask whether it's showing
return procs_update, function() return procs_shown end
end)()

-- Names you can //pf mark here: the NMs and mobs in your current chains in this zone
local function mark_names(zone)
    local out = {}
    for _, g in ipairs(active_nms()) do
        if g.nm.zone == zone then
            out[#out + 1] = g.nm.name
            local function walk(n)
                if n.from then out[#out + 1] = n.from end
                for _, k in ipairs(n.kids or {}) do walk(k) end
            end
            for _, k in ipairs(g.nm.kids) do walk(k) end
        end
    end
    return out
end

-- What //pf mark with no name means: the NEXT step's NM (or the big NM's ??? when you have every key item)
local function mark_default(zone)
    for _, g in ipairs(active_nms()) do
        if not g.later and g.nm.zone == zone and not g.nm.material then
            if g.nm.timed then return g.nm.name end
            local _, best = plan(g.nm)
            if not best then return g.nm.name end
            local s = best.steps[best.nxt]
            if s.n.state ~= 'away' then return s.n.from end
        end
    end
    return nil
end

-- Read 'on' / 'off' from a command; anything else flips the current value
local function onoff(arg, current)
    arg = lc(arg)
    if arg == 'on' then return true elseif arg == 'off' then return false end
    return not current
end

-- //pf weapons [family]: every weapon in chat with its step and what it needs
local function print_weapons(only)
    local picked = {}
    for _, w in ipairs(selected_weapons(true)) do picked[w.name] = true end
    local hidden = untracked_set()
    -- nothing: the weapons you're building; a family: all of it; 'all': every weapon
    local fam, all = nil, lc(only) == 'all'
    for _, f in ipairs(FAMILIES) do if lc(f) == lc(only) or (only and lc(only) == 'empy' and f == 'Empyrean') then fam = f end end
    for _, f in ipairs(FAMILIES) do
        local any = false
        for _, w in ipairs(WEAPONS) do
            if w.family == f and (all or fam == f or (not fam and picked[w.name])) then any = true end
        end
        if any then
            say(f .. ':')
            for _, w in ipairs(WEAPONS) do
                if w.family == f and (all or fam == f or (not fam and picked[w.name])) then
                    local nm, st = current_nm(w)
                    local _, manual = stage_of(w)
                    windower.add_to_chat(207, ('  %s%-18s %-12s %-11s%s %s'):format(picked[w.name] and (hidden[w.name] and '- ' or '* ') or '  ', w.name, w.kind,
                        stage_label(w, st), manual and '!' or ' ', nm and step_summary(nm) or 'complete'))
                end
            end
        end
    end
    if not fam and not all and next(picked) == nil then say('no weapons picked yet; //pf pick') end
    windower.add_to_chat(207, '  (* = tracked, - = on your list but not shown, ! = stage set by hand)  //pf weapons <family|all>   //pf stage <step|auto> <weapon>')
end

-- Every step of one weapon, in chat (side steps like 119 II only when you're on them)
local function print_path(w)
    local st = stage_of(w)
    say(('%s (%s %s, %s): %s'):format(w.name, w.family, w.kind, w.jobs, st == 'done' and 'complete' or ('on ' .. stage_label(w, st))))
    local cur = w.step_by[st]
    local cur_rank = cur and stage_rank(cur.label) or math.huge
    for _, step in ipairs(w.steps) do
        if not step.side or step.key == st then
            local nm = NMS[w.nm[step.key]]
            local r = stage_rank(step.label)
            local mark = (step.key == st) and '>>' or ((st == 'done' or r < cur_rank) and 'ok' or '  ')
            windower.add_to_chat(207, ('  %s %-12s %-22s %s'):format(mark, step.label, nm.name, step_summary(nm)))
        end
    end
end

-- //pf chain: one NM's key items and the steps still to do, in chat
local function print_chain(nm)
    if nm.task then
        windower.add_to_chat(207, ('%s %s: %s  (%s)'):format(nm.name, nm.stage, step_summary(nm), nm.where or ''))
        for _, r in ipairs(nm.reqs) do
            if r.item then
                local ok, right = req_state(r)
                windower.add_to_chat(207, ('  %s %s %s'):format(ok and 'ok' or '  ', r.item, right))
            elseif r.ki then
                windower.add_to_chat(207, ('  %s %s (key item)'):format((r.have or 0) > 0 and 'ok' or '  ', r.ki))
            else
                windower.add_to_chat(207, '   - ' .. r.text)
            end
        end
        return
    end
    if nm.material then
        windower.add_to_chat(207, ('%s %s: %d/%d  (%s)'):format(nm.name, nm.stage, nm.count or 0, goal_of(nm), nm.info[1]))
        return
    end
    windower.add_to_chat(207, ('%s %s  %s ??? %s: %s %d/%d'):format(nm.name, nm.stage, nm.zone, nm_spot(nm),
        nm.drop[1], nm.count or 0, goal_of(nm)))
    if nm.timed then windower.add_to_chat(207, '  ' .. nm.timed) end
    for _, ki in ipairs(nm.kids) do
        windower.add_to_chat(207, '  ' .. ki.label .. ' (KI)' .. (ki.state == 'have' and '  owned' or ''))
        if ki.state ~= 'have' then
            local steps = flow_steps(ki, nm.name, nil, nm.vc, nm.at)
            local nxt = next_step(steps)
            for i, s in ipairs(steps) do
                local n = s.n
                local vc = vc_text(s)
                windower.add_to_chat(207, ('    %s %s %s%s > %s -> %s%s  (%s)'):format(
                    i == nxt and '>>' or ('%2d'):format(i), step_verb(n), n.from,
                    vc ~= '' and (' at ' .. vc) or '',
                    n.label, s.feeds, n.red and '  RED!!!' or '', n.state or '?'))
            end
        end
    end
end

-- //pf help [topic]. Each topic is {name, title, {{command, what it does}...}}.
-- help holds everything to do with help and command names, in one table (to keep
-- the main chunk under Lua's 200-local limit)
local help = {}
help.TOPICS = {
    {'weapons', 'Weapons and stages', {
        {'pick', 'choose your weapons in a window (Prime, Relic, Empyrean, Mythic, Ergon, Aeonic)'},
        {'scan', 'search your bags for weapons and add them as in progress'},
        {'menu', 'the weapon-type menu, to switch weapons (or click Menu in the header)'},
        {'currency', 'Gallimaufry, Escha Beads and the rest from Currencies 2 (asks again, once per 5 min)'},
        {'ledgers', 'the five Assault logs from Paparoon and their raw item data (to check the Mythic Assault count)'},
        {'focus <step> <n>', 'follow that requirement on the card and the bar (or click it in NEEDS)'},
        {'<type> done <requirement> [weapon] | <type> undone ...', 'mark one weapon type\'s requirement done by hand: mythic done captain, relic done ..., prime/empyrean/ergon/aeonic too; <type> done alone lists them'},
        {'done <requirement> [weapon] | undone ...', 'mark a step\'s requirement done by hand, e.g. done alexandrite (handed to Paparoon)'},
        {'crate <trial> <handed in> [item] | crate clear <trial>', 'what you already handed to the Delivery Crate for a trial (crate 2900 12; help crate)'},
        {'add <name|[family] type>', 'add a weapon: add Apocalypse, add relic scythe (or just //pf apocalypse)'},
        {'remove <name|type|all>', 'take one weapon off, or all of them'},
        {'weapons [family]', 'your weapons (or a whole family) with the step each is on and what it needs'},
        {'stage [step|done|auto] [weapon]', 'show every step, or set one by hand: 80, 119iii, stage1 (auto = from your bags)'},
        {'next [weapon]', 'move a weapon (or all) to its next step'},
        {'full [on|off]', 'also show the later stages, marked LATER'},
        {'chain', 'your NMs\' pop chains and status in chat'},
    }},
    {'window', 'The window', {
        {'show | hide | toggle', 'turn the window on or off'},
        {'min', 'hide or show the big window (or click - / + on the PREMA Forge bar)'},
        {'lock | unlock', 'stop the windows being dragged, or allow it again'},
        {'slim', 'minimize every card (its + opens it; one is open at a time)'},
        {'where [always|farm|abyssea]', 'everywhere (default), or for Empyrean NM steps only their zones / any Abyssea zone'},
        {'zone [on|off]', 'only the NMs for the zone you are in'},
        {'compact [on|off]', 'hide what is under a step you already have'},
        {'red [on|off]', 'RED!!! tags on key items that need a red proc'},
        {'width <pixels>', 'the tall layout\'s width (default 360)'},
        {'scale [ui|one|<n>]', 'window size: like the game\'s windows (default), 1:1 pixels, or a number'},
        {'spacing <16-24>', 'pixels per line of text (default 17)'},
        {'pos <x> <y>', 'window position (or drag it)'},
        {'ui [text|nui]', 'nui status / switch to plain text boxes / back to the game\'s windows'},
        {'size <n>', 'text size of the plain text boxes'},
        {'lights [on|off]', 'the Abyssea lights window (off by default; or click Lights in the header)'},
        {'empy [on|off]', 'show the Atma, Procs and Lights buttons and RED PROC outside Abyssea too (off: only in Abyssea)'},
        {'atma [on|off]', 'the Atma window (off by default; or click Atma in the header)'},
        {'procs [on|off]', 'red proc weapon skills by element (or click Procs in the header)'},
        {'roe4 [on|off|next|prev|<page>]', 'RoE Quests 4: the Peculiar Foes, five to a page, and how to get to each'},
        {'roe4 done|undo <1-15|I-XV> / roe4 reset', 'mark a Peculiar Foe done or not by hand / clear them all'},
    }},
    {'tracking', 'Timers and tracking', {
        {'timer', 'running respawn timers'},
        {'timer <nm> [min ago] | timer clear', 'start a timer for a kill you missed / clear them'},
        {'kills | kills reset [nm]', 'kills and drops per NM (for the estimate) / clear the log'},
        {'time [minutes|clear]', 'Abyssea time: say it, set it, or clear it'},
        {'mark [nm] | mark list | mark clear <nm>', 'save a ??? spot for distance and direction'},
        {'keepnpc [add|remove <name>]', 'NPCs the windows stay up for while you talk to them (Gorpa-Masorpa, Delivery Crate...)'},
        {'near [on|off|<seconds>]', 'nearest conflux (alone: say it now)'},
    }},
    {'alerts', 'Alerts', {
        {'alert', 'list the alerts and whether each is on'},
        {'alert <kind> [on|off] | alert test', 'turn one on or off / try one'},
        {'alert soon <minutes>', 'how long before a timed NM\'s respawn window the warning comes (0.5-10, default 1)'},
        {'sound [on|off] | flash [on|off]', 'alert sounds / big on-screen text'},
        {'announce [on|off]', 'chat lines for new key items and counts'},
    }},
    {'general', 'General', {
        {'status', 'every setting at a glance'},
        {'refresh', 'search bags and key items now'},
        {'every <seconds>', 'how often to search (default 60, 0 = only on changes)'},
        {'goal <n>', 'items needed for every stage (0 = the real amounts)'},
        {'about | reload', 'the loading lines again / reload the addon'},
        {'debug [on|off]', 'record everything (chat, NPC menus and choices, trades, items, kills) to data/debug/'},
    }},
}

-- Old names and short forms, so nothing you're used to stops working
help.ALIAS = {
    weapon = 'add', w = 'add', choose = 'pick', rm = 'remove', del = 'remove', clear = 'remove',
    list = 'chain', chains = 'chain', path = 'stage',
    killed = 'timer', died = 'timer', timers = 'timer', killlog = 'kills',
    minimize = 'min', tall = 'layout', wide = 'layout', alpha = 'opacity', fade = 'opacity', nui = 'ui',
    sounds = 'sound', alerts = 'alert', atmas = 'atma', proc = 'procs', redproc = 'procs', ws = 'procs', conflux = 'near', vc = 'near',
    interval = 'every', version = 'about', settings = 'status', ['?'] = 'help',
}

-- //pf help: no topic = one line per topic; a topic (or its first letters) = that
-- topic in full; 'all' = everything
-- (8.6) A longer explanation for a command: //pf help <command>
help.DETAIL = {
    crate = {
        'The Delivery Crate takes a trial\'s items a few at a time (Heavy Metal, Riftcinder,',
        'Riftdross, Riftborn Boulders, and the Lv80-90 NM drops like Dragua\'s Scales). Each hand-in',
        'leaves your bags, so the card would count down. PREMAforge adds what\'s already in the crate:',
        '  bags + crate, e.g. 1,212 / 1,500 (12 in the crate)',
        'Usually it does this by itself: after a hand-in the game prints',
        '  "Trial 2900: 1488 objectives remain."  and the trial is tied to what you just handed in.',
        'For hand-ins it didn\'t see (made before this version, or with the addon unloaded):',
        '  //pf crate 2900 12          12 already handed in toward Trial 2900',
        '  //pf crate 2900 12 heavy    the same, naming the item when you\'re on more than one',
        '  //pf crate clear 2900       forget what\'s counted for Trial 2900',
        'Each trial is kept on its own (two weapons on Heavy Metal = two trials). The game\'s next',
        '"objectives remain" line for that trial replaces your number with the real one, and',
        '"You have completed Trial 2900" clears it. Saved per character.',
    },
}
function help.print(topic)
    topic = lc(topic)
    if help.DETAIL[topic] then
        say('//pf ' .. topic)
        for _, l in ipairs(help.DETAIL[topic]) do windower.add_to_chat(207, '  ' .. l) end
        return
    end
    local function section(h)
        say(h[2] .. '  (//pf help ' .. h[1] .. ')')
        for _, c in ipairs(h[3]) do
            windower.add_to_chat(207, ('  %-36s %s'):format(c[1], c[2]))
        end
    end
    if topic == 'all' then
        for _, h in ipairs(help.TOPICS) do section(h) end
        return
    end
    for _, h in ipairs(help.TOPICS) do
        if topic ~= '' and h[1]:sub(1, #topic) == topic then section(h); return end
    end
    say('commands: //pf <command>   (//pf help <topic> for more)')
    for _, h in ipairs(help.TOPICS) do
        local names = {}
        for _, c in ipairs(h[3]) do names[#names + 1] = (c[1]:match('^(%S+)')) end
        windower.add_to_chat(207, ('  %-9s %s'):format(h[1], table.concat(names, ', ')))
    end
    windower.add_to_chat(207, '  help all  every command at once;  help crate  how //pf crate works')
end

-- //pf status: every setting on a few lines
function help.status()
    local function o(v) return v and 'on' or 'off' end
    say(('status  (%s %s)'):format(_addon.name, _addon.version))
    if last_scan > 0 then
        windower.add_to_chat(207, ('  bags last searched %s (%ds ago)'):format(os.date('%H:%M:%S', last_scan), os.time() - last_scan))
    end
    windower.add_to_chat(207, ('  window %s%s, width %d, where %s, zone only %s, drawing %s'):format(
        o(settings.visible), settings.minimized and ' (minimized)' or '', settings.tall_width, settings.show_in,
        o(settings.only_in_zone), ui.mode))
    windower.add_to_chat(207, ('  compact %s, red tags %s, announce %s, search every %s, goal %s'):format(
        o(settings.compact), o(settings.red_alerts), o(settings.announce),
        settings.rescan > 0 and (settings.rescan .. 's') or 'change only',
        (settings.goal_override or 0) > 0 and tostring(settings.goal_override) or 'normal'))
    windower.add_to_chat(207, ('  lights window %s, Atma window %s, Procs window %s, nearest conflux %s, sound %s, flash %s'):format(
        o(settings.lights.visible), o(settings.atma.visible), o(settings.procs.visible),
        settings.near_rate > 0 and ('every ' .. settings.near_rate .. 's') or 'off', o(settings.sounds), o(settings.flash)))
    local parts = {}
    for _, k in ipairs({'soon', 'respawn', 'up', 'atma', 'weakness', 'redproc', 'goal', 'time'}) do
        parts[#parts + 1] = k .. ' ' .. o(settings.alerts[k]) .. (k == 'soon' and (' (' .. tall.mins(tall.soon_lead()) .. ')') or '')
    end
    windower.add_to_chat(207, '  alerts: ' .. table.concat(parts, ', '))
    if char.data then
        windower.add_to_chat(207, ('  %s: full build %s, %d weapon%s, %d tracked'):format(char.name, o(char.data.full),
            #selected_weapons(true), #selected_weapons(true) == 1 and '' or 's', #selected_weapons()))
    end
end

-- Commands that need a character loaded (they read or write its file)
help.NEEDS_LOGIN = {add = true, remove = true, stage = true, next = true, full = true, kills = true}

-- The commands, in three parts (a Lua function can only reach 60 outside
-- locals). Each returns false when the command isn't one of its own, nil when
-- it's done, or 'save' to save the settings afterwards.
local cmd_parts = {}
-- Part 1: help, weapons, the window, searching
cmd_parts[1] = function(cmd, args, rest)
    if false then
    -- //pf help [topic] and //pf status
    elseif cmd == '' or cmd == 'help' then
        help.print(args[1])
        return
    elseif cmd == 'status' then
        help.status()
        return

    -- //pf pick: the weapon picker window
    -- //pf menu: the picker, on the weapon-type menu (the header's Menu button)
    elseif cmd == 'menu' then
        refresh(); open_picker(false, true); return
    elseif cmd == 'pick' then
        refresh(); open_picker(); return
    -- //pf scan: search the bags for weapons and add them as in progress
    -- //pf currency: what Currencies 2 said last, and ask again
    -- (8.5) The Empyrean steps that take items at the Delivery Crate: the Lv80-90 NM drops (75
    -- Dragua's Scales...) and the materials after them. Other families' steps (a Prime weapon's
    -- Gallimaufry at Gama-Shama...) aren't crate trials.
    -- (8.3) //pf crate <trial> <handed in> [material] | crate clear <trial>: what's already in
    -- the Delivery Crate for one trial, for hand-ins made before PREMAforge could see them
    elseif cmd == 'crate' then
        if not char.data then say('log in first') return end
        local sub = lc(args[1])
        local clear = (sub == 'clear')
        local n = tonumber(clear and args[2] or args[1])
        local had = not clear and tonumber(((args[2] or ''):gsub(',', ''))) or nil
        if not n or (not clear and not had) then help.print('crate') return end
        if clear then
            waiting.trial_left(n, false); waiting.trial_mat(n, false)
            say('Trial ' .. n .. ': nothing counted in the crate now')
            refresh(); return
        end
        -- the material: the one this trial is already tied to, else the one named, else the one you're on
        local q = lc(table.concat(args, ' ', 3))
        local bound = waiting.trial_mat()[n]
        local cands, seen = {}, {}
        for _, g in ipairs(active_nms()) do
            local nm = g.nm
            if not nm.task and not g.later and not seen[nm.key] then
                local drop = lc(nm.drop and nm.drop[1] or '')
                local fits = (q ~= '' and (lc(nm.name):sub(1, #q) == q or drop:sub(1, #q) == q))
                    or (q == '' and (not bound or bound == nm.key))
                if fits then seen[nm.key] = true; cands[#cands + 1] = nm end
            end
        end
        if #cands == 0 then
            say(q == '' and 'none of your weapons is on a step that takes items at the Delivery Crate'
                or ('"' .. q .. '" is not an item a step you\'re on takes'))
            return
        end
        if #cands > 1 then
            local names = {}
            for _, nm in ipairs(cands) do names[#names + 1] = nm.drop and nm.drop[1] or nm.name end
            say(('which item is Trial %d for? //pf crate %d %d <%s>'):format(n, n, had, table.concat(names, ' / ')))
            return
        end
        local nm = cands[1]
        local label = nm.drop and nm.drop[1] or nm.name
        if had < 0 or had > (nm.goal or 0) then say('Trial ' .. n .. ' takes 0-' .. commas(nm.goal or 0) .. ' ' .. label) return end
        -- a stand-in kept under 0 by 8.2's //pf crate <n> is replaced by the real trial
        if waiting.trial_mat()[0] == nm.key then waiting.trial_mat(0, false); waiting.trial_left(0, false) end
        waiting.trial_mat(n, nm.key)
        waiting.trial_left(n, (nm.goal or 0) - had)
        say(('Trial %d (%s): %s in the crate, %s of %s still to hand in'):format(n, label, commas(had),
            commas((nm.goal or 0) - had), commas(nm.goal or 0)))
        refresh(); return
    elseif cmd == 'currency' or cmd == 'currencies' then
        if not char.data then say('log in first') return end
        local at = currency.at()
        if not at then
            say('no Currencies 2 reading yet')
        else
            say(('Currencies 2 (read %s):'):format(ago(at)))
            for _, f in ipairs(currency.fields()) do
                local v = currency.get(f)
                if v then windower.add_to_chat(207, ('  %-26s %s'):format(f, commas(v))) end
            end
        end
        local asked, wait = currency.request()
        if asked then
            say('asked the game for a fresh reading; the windows update when it arrives')
            mark()
            coroutine.schedule(mark, 301)     -- redraw the button when it's ready again
        elseif wait > 0 then
            say(('can check again in %d:%02d (or open Currencies 2 in the main menu any time)'):format(math.floor(wait / 60), wait % 60))
        elseif not currency.available() then
            say('can\'t ask the game (Windower\'s packets library didn\'t load); open Currencies 2 in the main menu instead')
        end
        return
    elseif cmd == 'scan' then
        if not char.data then say('log in first') return end
        if #scan_bags() == 0 then say('no new weapons in your bags (the ones found are already on your list)') end
        return
    -- //pf remove all (and the old //pf clear)
    elseif cmd == 'remove' and lc(rest) == 'all' then
        save_weapons({}); say('weapon list cleared')
        before = nil
    -- //pf add / remove <name or type>: find the one weapon meant, then add or remove it
    elseif cmd == 'add' or cmd == 'remove' then
        if rest == '' then say('//pf ' .. cmd .. ' <weapon name or [family] type>' .. (cmd == 'remove' and ' | all' or '')
            .. ', e.g. Apocalypse or relic scythe') return end
        -- No match, or more than one: say so and stop
        local matches, how = find_weapons(rest)
        if #matches == 0 then
            say('no weapon matches "' .. rest .. '"; try a name (Apocalypse) or a family and type (relic scythe). //pf weapons lists them')
            return
        elseif #matches > 1 then
            local names = {}
            for _, x in ipairs(matches) do names[#names + 1] = x.name .. ' (' .. x.family .. ' ' .. x.kind .. ')' end
            say('"' .. rest .. '" could be ' .. table.concat(names, ', ') .. '; name one, or put the family first (relic scythe)')
            return
        end
        -- Say how a type or a typo was read
        local w = matches[1]
        if how == 'spelling' then say('taking "' .. rest .. '" as ' .. w.name) end
        if how == 'type' then say(w.kind .. ' is ' .. w.name) end
        -- Is it on the list already?
        local list, found = selected_weapons(true), nil
        for i, x in ipairs(list) do if x.name == w.name then found = i end end
        -- Add it (and say what its current stage needs), or remove it
        -- either way it's no longer hidden: added means tracked, removed means gone
        local hidden = untracked_set()
        local was_hidden = hidden[w.name]
        if was_hidden then
            hidden[w.name] = nil
            local names = {}
            for _, x in ipairs(WEAPONS) do if hidden[x.name] then names[#names + 1] = x.name end end
            char.data.untracked = table.concat(names, ',')
        end
        if cmd == 'add' then
            if found and was_hidden then
                say(w.name .. ' is tracked again (shown in the progress window)')
                save_weapons(list); before = nil
                return 'save'
            end
            if found then say(w.name .. ' is already on the list') return end
            list[#list + 1] = w
            local nm, st = current_nm(w)
            if nm then
                say(('added %s (%s, %s): %s (%s)'):format(w.name, w.family, stage_label(w, st), step_summary(nm), source_of(nm)))
            else
                say(('added %s: it is already complete'):format(w.name))
            end
            local info = windower.ffxi.get_info()
            if info and not window_zone_ok(info.zone) then
                say('the window appears where that step is done; //pf weapons shows your counts anywhere')
            end
        else
            if not found then say(w.name .. ' is not on the list') return end
            table.remove(list, found)
            say('removed ' .. w.name)
        end
        -- Save, and don't announce what was already there as new
        save_weapons(list)
        before = nil

    -- //pf weapons: list them all
    elseif cmd == 'weapons' then refresh(); print_weapons(args[1]); return
    -- //pf where farm | abyssea | always
    elseif cmd == 'where' then
        local v = lc(args[1])
        if v == 'farm' or v == 'abyssea' or v == 'always' then
            settings.show_in = v
            say(({farm = 'window shows only in the nine Abyssea zones with Empyrean NMs (and anywhere for other families\' steps)',
                  abyssea = 'window shows in any Abyssea zone (and anywhere for other families\' steps)',
                  always = 'window shows everywhere (the default); - in its corner minimizes it'})[v])
        else
            say('where always | farm | abyssea  (now: ' .. settings.show_in .. ')')
            return
        end
    -- //pf show / hide / toggle
    elseif cmd == 'show' or cmd == 'hide' or cmd == 'toggle' then
        if cmd == 'toggle' then settings.visible = not settings.visible else settings.visible = (cmd == 'show') end
        say('window ' .. (settings.visible and 'on' or 'off'))
        local info = windower.ffxi.get_info()
        if settings.visible and info and not window_zone_ok(info.zone) then
            say('your //pf where setting shows it only in Abyssea (//pf where always to show it everywhere)')
        end
    -- (5.3) //pf lock / unlock: stop the windows being dragged, or allow it again
    elseif cmd == 'lock' or cmd == 'unlock' then
        settings.locked = (cmd == 'lock'); ui.locked = settings.locked; save_settings()
        say(settings.locked and 'windows locked: they can\'t be dragged (//pf unlock)' or 'windows unlocked: drag them anywhere')
    -- //pf min: hide the big window (the PREMA Forge bar stays), or show it
    elseif cmd == 'min' then
        settings.minimized = onoff(args[1], settings.minimized); save_settings(); set_visible(shown); render()
        say(settings.minimized and 'window hidden (+ on the PREMA Forge bar brings it back)' or 'window shown')
    -- On/off settings: compact steps, RED!!! tags, this zone's NMs only, chat announcements
    elseif cmd == 'compact' then settings.compact = onoff(args[1], settings.compact); say('compact ' .. (settings.compact and 'on' or 'off'))
    elseif cmd == 'red' then settings.red_alerts = onoff(args[1], settings.red_alerts); say('red proc alerts ' .. (settings.red_alerts and 'on' or 'off'))
    elseif cmd == 'zone' then settings.only_in_zone = onoff(args[1], settings.only_in_zone); say('only this zone\'s NMs ' .. (settings.only_in_zone and 'on' or 'off'))
    elseif cmd == 'announce' then settings.announce = onoff(args[1], settings.announce); say('announce ' .. (settings.announce and 'on' or 'off'))
    -- //pf every <seconds>: how often bags are searched
    elseif cmd == 'every' then
        if not tonumber(args[1]) then say('every <seconds>  (now: ' .. settings.rescan .. ', 0 = only on changes)') return end
        settings.rescan = math.max(0, math.floor(tonumber(args[1])))
        say(settings.rescan > 0 and ('searching every ' .. settings.rescan .. 's (and on every change)')
            or 'timed search off (still searches on every change)')
    -- //pf goal <n>: one goal for every stage (0 = the real amounts)
    elseif cmd == 'goal' then
        if not tonumber(args[1]) then
            say('goal <n>  (now: ' .. (((settings.goal_override or 0) > 0) and settings.goal_override or 'the real amounts') .. ', 0 = the real amounts)')
            return
        end
        settings.goal_override = math.max(0, math.floor(tonumber(args[1])))
        say(settings.goal_override > 0 and ('goal ' .. settings.goal_override .. ' for every stage')
            or 'goal back to the real amount for each stage')
    else return false end
    return 'save'
end

-- Part 2: kill log, timers, stages, about and reload
cmd_parts[2] = function(cmd, args, rest)
    if false then
    -- //pf kills [reset [nm]]
    elseif cmd == 'kills' then
        -- //pf kills: kills and drops per NM;  //pf kills reset [nm]
        -- Reset all of it, or one NM (by its name or the start of it)
        if lc(args[1]) == 'reset' or lc(args[1]) == 'clear' then
            local which = lc(table.concat(args, ' ', 2))
            if which == '' then
                char.data.killlog = ''
                config.save(char.data, 'all')
                session_kills, last_kill_at = {}, {}
                say('kill log cleared')
            else
                local map, hit = killlog(), nil
                for key in pairs(map) do
                    if lc(NMS[key] and NMS[key].name or key):sub(1, #which) == which then hit = key end
                end
                if not hit then say('no kills logged for ' .. which); return end
                map[hit] = nil
                save_killlog(map)
                session_kills[hit], last_kill_at[hit] = nil, nil
                say('kill log cleared for ' .. NMS[hit].name)
            end
            render()
            return
        end
        -- List each NM's kills, drops, drops per kill and this session's kills
        local map, any = killlog(), false
        for _, key in ipairs(NM_ORDER) do
            local v = map[key]
            if v then
                any = true
                local rate = v.kills > 0 and v.items / v.kills or 0
                local ses = session_kills[key] and #session_kills[key] or 0
                windower.add_to_chat(207, ('  %-12s %4d kills  %4d %s  %.2f per kill%s'):format(NMS[key].name, v.kills,
                    v.items, NMS[key].drop[1], rate, ses > 0 and ('  (' .. ses .. ' this session)') or ''))
            end
        end
        if not any then say('no kills logged yet: kill a stage NM (Chloris, Glavoid...) and it counts here') end
    -- //pf timer [<nm> [minutes ago] | clear]
    elseif cmd == 'timer' then
        -- //pf timer: running timers;  //pf timer chukwa [minutes ago];  //pf timer clear
        if lc(args[1]) == 'clear' then killed = {}; say('respawn timers cleared'); render(); return end
        -- No arguments: list the timers running
        if rest == '' then
            local any = false
            for _, t in pairs(TIMED) do
                local st, lo, hi = respawn_state(t.name, t.respawn)
                if st then
                    any = true
                    windower.add_to_chat(207, ('  %-14s %s'):format(t.name,
                        st == 'cooling' and ('respawns in %d-%d min'):format(mins(lo), mins(hi))
                        or st == 'window' and ('window open (closes in %d min)'):format(mins(hi)) or 'should be up'))
                end
            end
            if not any then say('no respawn timers running') end
            windower.add_to_chat(207, '  //pf timer <nm> [min ago]  start one   //pf timer clear  clear them')
            return
        end
        -- A number at the end is how long ago it died; the rest is the NM's name (or its start)
        local ago = tonumber(args[#args])
        local name = lc(table.concat(args, ' ', 1, ago and (#args - 1) or #args))
        local hit
        for low, t in pairs(TIMED) do
            if name ~= '' and low:sub(1, #name) == name then hit = t end
        end
        -- Not a timed NM: list the ones there are
        if not hit then
            local names = {}
            for _, t in pairs(TIMED) do names[#names + 1] = t.name end
            table.sort(names)
            say('timer <nm> [minutes ago], nm = ' .. table.concat(names, ', '))
            return
        end
        -- Start the timer from the time it died
        killed[hit.name] = os.time() - math.floor((ago or 0) * 60)
        local st, lo, hi = respawn_state(hit.name, hit.respawn)
        say(('%s respawn timer started: %s'):format(hit.name,
            st == 'cooling' and ('respawns in %d-%d min'):format(mins(lo), mins(hi))
            or st == 'window' and 'window open now' or 'should be up'))
        render()
        return
    -- //pf stage [level] [weapon] and //pf next [weapon]
    elseif cmd == 'stage' or cmd == 'next' then
        -- Which weapons: one named at the end, or "all" / nothing = every weapon you're building
        local a = {}
        for _, v in ipairs(args) do a[#a + 1] = v end
        local value
        -- //pf stage takes a step (80, 119iii, stage1, done or auto) as its first word;
        -- it's checked against each weapon's own steps below
        if cmd == 'stage' and a[1] then
            local v = lc(a[1])
            if v:match('^%d') or v:match('^lv') or v:match('^stage') or v == 'base' or v == 'done' or v == 'auto'
                or v == 'incomplete' then
                value = v
                table.remove(a, 1)
            end
        end
        -- What's left names the weapon; nothing (or 'all') means every weapon you're building
        local q = table.concat(a, ' ')
        local targets = {}
        if q == '' or lc(q) == 'all' then
            targets = selected_weapons()
        else
            local m = find_weapons(q)
            if #m ~= 1 then
                say(#m == 0 and ('no weapon matches "' .. q .. '"') or ('"' .. q .. '" could be more than one weapon; be more specific'))
                return
            end
            targets = m
        end
        if #targets == 0 then say('no weapons picked; //pf add <weapon>') return end

        -- No level: print each weapon's path through the stages
        if cmd == 'stage' and not value then
            refresh()
            for _, w in ipairs(targets) do print_path(w) end
            windower.add_to_chat(207, '  //pf stage <step|done|auto> [weapon]  (a step: 80, 119iii, stage1 ...)   //pf next [weapon]   //pf full')
            return
        end

        -- Set the stage (next: the one after its current stage) and say what it needs now
        for _, w in ipairs(targets) do
            local v
            if cmd == 'next' then
                local cur = stage_of(w)
                v = (cur == 'done') and 'done' or stage_after(w, cur)
            else
                v = parse_stage(w, value)
            end
            if not v then
                say(('%s has no step "%s"; its steps: %s'):format(w.name, value, (function()
                    local t = {}
                    for _, st in ipairs(w.steps) do if not st.side then t[#t + 1] = st.key end end
                    return table.concat(t, ' ')
                end)()))
            else
                set_stage(w, (v ~= 'auto') and v or nil)
                local st, manual = stage_of(w)
                if st == 'done' then
                    say(w.name .. ': complete')
                else
                    local nm = NMS[w.nm[st]]
                    say(('%s: %s%s, %s (%s)'):format(w.name, stage_label(w, st), manual and '' or ' (from your bags)',
                        step_summary(nm), source_of(nm)))
                end
            end
        end
        before = nil
    -- //pf full: also show each weapon's later stages
    elseif cmd == 'full' then
        char.data.full = onoff(args[1], char.data.full == true)
        config.save(char.data, 'all')
        say(char.data.full and 'full build: also showing the steps still ahead (short, marked LATER)'
            or 'showing only the stage each weapon is on')
    -- //pf about: the loading lines again
    elseif cmd == 'about' then
        load_echo()
        return
    -- //pf debug [on|off]: record everything to a new data/debug/debug_<date>_<time>.log
    elseif cmd == 'debug' then
        local was = dbg.on
        dbg.on = onoff(args[1], dbg.on)
        if dbg.on and not was then
            -- logs go in their own folder, data/debug/
            if windower.create_dir then
                pcall(windower.create_dir, windower.addon_path .. 'data')
                pcall(windower.create_dir, windower.addon_path .. 'data/debug')
            end
            local name = 'debug/debug_' .. os.date('%Y-%m-%d_%H%M%S') .. '.log'
            dbg.file = windower.addon_path .. 'data/' .. name
            dbg.kis = nil
            dbg_say(('PREMAforge %s debug log, %s'):format(_addon.version, char.name or '?'))
            say('debug on: recording chat lines, NPC menus and your choices, trades, items and key items,')
            say('kills and counts to data/' .. name .. ' (//pf debug off to stop)')
        elseif not dbg.on and was then
            dbg_say('debug off')
            say('debug off; the log is in data/debug/' .. (dbg.file and dbg.file:match('[^/\\]+$') or ''))
        else
            say('debug ' .. (dbg.on and 'is already on' or 'is off'))
        end
        return
    -- //pf reload: reload the addon
    elseif cmd == 'reload' then
        -- Reload the addon itself (picks up a new version you copied in)
        say('reloading...')
        save_settings()
        windower.send_command('lua reload ' .. _addon.name)
        return
    else return false end
    return 'save'
end

-- Part 3: the extra windows, Abyssea time, marks, alerts, layout and display
cmd_parts[3] = function(cmd, args, rest)
    if false then
    -- //pf atma [on|off]: the Atma window
    -- //pf empy [on|off]: show the Atma / Procs / Lights buttons outside Abyssea too
    elseif cmd == 'empy' then
        settings.empy_buttons = onoff(args[1], settings.empy_buttons)
        say(settings.empy_buttons and 'Atma, Procs and Lights buttons and RED PROC: shown everywhere'
            or 'Atma, Procs and Lights buttons and RED PROC: only in Abyssea zones')
    elseif cmd == 'atma' then
        settings.atma.visible = onoff(args[1], settings.atma.visible)
        save_settings()
        say(settings.atma.visible and 'Atma window on (it shows in the Abyssea zones)' or 'Atma window off')
        atma_update()
        if settings.atma.visible and not atma_is_shown() then say('you are not in an Abyssea zone right now; it will appear when you are') end
        if #atma_unknown > 0 then
            windower.add_to_chat(167, '[PREMAforge] Atma names not found in the key item list: ' .. table.concat(atma_unknown, ', '))
        end
        return
    -- //pf roe4 [on|off|next|prev|<page>]: the Peculiar Foes (RoE Quests 4) window
    elseif cmd == 'roe4' or cmd == 'roe' or cmd == 'peculiar' then
        tall.roe4(args[1], args[2])
        return
    -- //pf procs [on|off]: the red proc weapon skill window
    elseif cmd == 'procs' then
        settings.procs.visible = onoff(args[1], settings.procs.visible)
        save_settings()
        say(settings.procs.visible and 'Procs window on' or 'Procs window off')
        procs_update()
        return
    -- //pf lights [on|off]: the lights window
    elseif cmd == 'lights' then
        settings.lights.visible = onoff(args[1], settings.lights.visible)
        save_settings()
        say(settings.lights.visible and 'lights window on (it shows while you are in Abyssea)' or 'lights window off')
        lights_update()
        if settings.lights.visible and not lights_is_shown() then say('you are not in Abyssea right now; it will appear when you are') end
        return
    -- //pf time [minutes | clear]: Abyssea time
    elseif cmd == 'time' then
        -- //pf time 45: set the Abyssea clock by hand; //pf time clear
        local a = lc(args[1])
        if a == 'clear' or a == 'off' then
            visit.ends, visit.warned = nil, {}
            say('Abyssea time cleared')
        elseif tonumber(a) then
            visit.ends, visit.warned = os.time() + math.floor(tonumber(a) * 60), {}
            say(('Abyssea time set: %d minutes left'):format(tonumber(a)))
        else
            local left = visit_left()
            say(left and ('Abyssea time left: about %d min (from the last "visitant status" line)'):format(math.ceil(left / 60))
                or 'Abyssea time not known yet: it shows after the game\'s next "visitant status" line, or //pf time <minutes>')
            return
        end
        render()
        return
    -- //pf mark [nm] | mark list | mark clear <nm>
    -- (9.3) //pf ledgers: the five Assault logs' raw item data, to check against their help text
    elseif cmd == 'ledgers' then
        local per = tall.assaults()
        for a, name in ipairs(tall.ASSAULT_LOGS) do
            local ext = tall.ledger_ext[a]
            local hex = ext and (ext:sub(1, 8):gsub('.', function(c) return ('%02X '):format(c:byte()) end)) or 'not in your bags'
            say(('%s: %s%s'):format(name, hex, (per and ext) and ('  -> ' .. per[a].n .. '/10') or ''))
            if per and ext and per[a].n < 10 then
                local left = {}
                for m = 1, 10 do if not per[a].bits[m] then left[#left + 1] = tall.ASSAULT_RANKS[m] .. ' ' .. tall.ASSAULT_MISSIONS[a][m] end end
                say('  still to record: ' .. table.concat(left, ', '))
            end
        end
        return
    -- (9.0) //pf focus <step key> <n>: the NEEDS row you clicked becomes the one the card follows
    elseif cmd == 'focus' then
        local key, i = args[1], tonumber(args[2])
        if not key or not NMS[key] or not NMS[key].task then return end
        tall.set_focus(key, i)
        refresh(); return
    -- (8.9) //pf done <requirement> [weapon] | undone <requirement> [weapon] | done: mark a step's
    -- requirement done by hand, for things handed in to an NPC (Alexandrite to Paparoon)
    elseif cmd == 'done' or cmd == 'undone' then
        if not char.data then say('log in first') return end
        local on = cmd == 'done'
        -- every requirement on the steps you're on now
        local cands = {}
        local fam = tall.done_family
        local pre = fam and ('//pf ' .. lc(fam) .. ' ') or '//pf '
        for _, g in ipairs(active_nms()) do
            -- (10.0) only that weapon type's steps, when one was named
            local ws = {}
            for _, w in ipairs(g.ws or {}) do if not fam or w.family == fam then ws[#ws + 1] = w end end
            if g.nm.task and not g.later and #ws > 0 then
                for _, r in ipairs(g.nm.reqs) do
                    local label = tall.req_label(r)
                    if label then cands[#cands + 1] = {nm = g.nm, r = r, label = label, ws = ws} end
                end
            end
        end
        if #args == 0 then
            local any = false
            for _, c in ipairs(cands) do
                if c.r.marked then
                    any = true
                    local names = {}
                    for _, w in ipairs(c.ws) do names[#names + 1] = w.name end
                    say(('done by hand: %s  (%s, %s)'):format(c.label, table.concat(names, ', '), c.nm.stage or ''))
                end
            end
            if not any then say('nothing marked done by hand' .. (fam and (' on ' .. fam .. ' steps') or '') .. '.  //pf <type> done <requirement> [weapon], e.g. //pf mythic done alexandrite') end
            return
        end
        -- the requirement's start, then (optionally) the weapon's start: try the longest
        -- requirement first, so "done alexandrite carnwenhan" and "done alexandrite" both work
        local hits
        for cut = #args, 1, -1 do
            local rq = lc(table.concat(args, ' ', 1, cut))
            local wq = lc(table.concat(args, ' ', cut + 1))
            local h = {}
            for _, c in ipairs(cands) do
                if lc(c.label):sub(1, #rq) == rq then
                    local wfit = (wq == '')
                    for _, w in ipairs(c.ws) do if lc(w.name):sub(1, #wq) == wq then wfit = true end end
                    if wfit then h[#h + 1] = c end
                end
            end
            if #h > 0 then hits = h break end
        end
        if not hits then say('"' .. rest .. '" is not a requirement on ' .. (fam and (fam .. ' steps') or 'a step') .. ' you\'re on now') return end
        -- (9.6) the same once-per-character requirement on several weapons is one requirement
        if #hits > 1 and hits[1].r.once then
            local same = true
            for _, c in ipairs(hits) do if c.r.once ~= hits[1].r.once then same = false end end
            if same then
                local ws = {}
                for _, c in ipairs(hits) do for _, w in ipairs(c.ws) do ws[#ws + 1] = w end end
                hits = {{nm = hits[1].nm, r = hits[1].r, label = hits[1].label, ws = ws}}
            end
        end
        if #hits > 1 then
            local names = {}
            for _, c in ipairs(hits) do
                for _, w in ipairs(c.ws) do names[#names + 1] = c.label:sub(1, 30) .. ' (' .. w.name .. ')' end
            end
            say('which one? ' .. table.concat(names, ' / ') .. '  (add the weapon: ' .. pre .. cmd .. ' <requirement> <weapon>)')
            return
        end
        local c = hits[1]
        if c.r.once then
            tall.req_mark('once', c.r.once, on)
            tall.req_mark(c.nm.key, c.label, false)
        else
            tall.req_mark(c.nm.key, c.label, on)
        end
        local names = {}
        for _, w in ipairs(c.ws) do names[#names + 1] = w.name end
        say(('%s: %s %s'):format(table.concat(names, ', '), c.label:sub(1, 60),
            on and ('marked done (' .. pre .. 'undone to take it back)') or 'no longer marked done'))
        refresh(); return
    -- (8.8) //pf keepnpc | keepnpc add <name> | keepnpc remove <name> | keepnpc reset
    elseif cmd == 'keepnpc' or cmd == 'keepnpcs' then
        local sub, name = lc(args[1]), table.concat(args, ' ', 2)
        local list = tall.keep_list()
        local function save_list(l)
            settings.keep_npc = table.concat(l, ',')
            save_settings()
        end
        if sub == 'add' and name ~= '' then
            for _, k in ipairs(list) do
                if lc(k) == lc(name) then say(k .. ' is already on the list') return end
            end
            list[#list + 1] = name
            save_list(list)
            say('the windows stay up while you talk to ' .. name)
        elseif (sub == 'remove' or sub == 'del' or sub == 'delete') and name ~= '' then
            local out, gone = {}, nil
            for _, k in ipairs(list) do
                if not gone and lc(k):sub(1, #name) == lc(name) then gone = k else out[#out + 1] = k end
            end
            if not gone then say('"' .. name .. '" is not on the list (//pf keepnpc)') return end
            save_list(out)
            say(gone .. ' taken off: the windows hide again while you talk to it')
        elseif sub == 'reset' then
            settings.keep_npc = 'Gorpa-Masorpa,Delivery Crate,Magian Moogle,Oboro'
            save_settings()
            say('keepnpc back to: Gorpa-Masorpa, Delivery Crate, Magian Moogle, Oboro')
        else
            say('the windows stay up while you talk to: ' .. (#list > 0 and table.concat(list, ', ') or 'nobody')
                .. '  (//pf keepnpc add|remove <name>, reset; a name matches anything starting with it)')
        end
        return
    elseif cmd == 'mark' then
        -- //pf mark [name] | mark list | mark clear <name>
        local zone = zone_name_now()
        local me = windower.ffxi.get_mob_by_target('me')
        local sub = lc(args[1])
        -- mark list: every mark, with how far and which way for this zone's
        if sub == 'list' then
            local n = 0
            for key, p in pairs(marks) do
                local z, name = key:match('^(.-)|(.*)$')
                windower.add_to_chat(207, ('  %s  %s  (%.0f, %.0f)%s'):format(name, z, p[1], p[2],
                    z == zone and ('  ' .. (mark_dir(z, name) or '')) or ''))
                n = n + 1
            end
            if n == 0 then say('no marks yet: stand at a ??? and //pf mark') end
            return
        end
        if not zone or not abyssea_zone_ids[(windower.ffxi.get_info() or {}).zone] then say('marks are for the Abyssea zones') return end
        -- Which NM or mob: the name given (or its start), or the NEXT step's when none is
        local clear = (sub == 'clear' or sub == 'delete')
        local q = lc(table.concat(args, ' ', clear and 2 or 1))
        local name
        if q == '' then
            name = mark_default(zone)
            if not name then say('nothing to mark here: //pf mark <NM name>') return end
        else
            local hits, seen = {}, {}
            for _, nmn in ipairs(mark_names(zone)) do
                if lc(nmn):sub(1, #q) == q and not seen[nmn] then seen[nmn] = true; hits[#hits + 1] = nmn end
            end
            -- (7.6) A name that isn't in your chains (Tablilla, an Atma NM, any ???) can still be
            -- marked: an existing mark in this zone whose name starts with it, else the name as typed
            if #hits == 0 then
                for key in pairs(marks) do
                    local z, nm = key:match('^(.-)|(.*)$')
                    if z == zone and lc(nm):sub(1, #q) == q and not seen[nm] then seen[nm] = true; hits[#hits + 1] = nm end
                end
            end
            if #hits > 1 then say('"' .. q .. '" could be ' .. table.concat(hits, ', ')) return end
            if #hits == 1 then
                name = hits[1]
            elseif clear then
                say('no mark for "' .. q .. '" in this zone (//pf mark list shows them)') return
            else
                name = table.concat(args, ' ', 1):gsub('^%l', string.upper)
            end
        end
        -- Save the spot where you stand (or clear it)
        if clear then
            marks[zone .. '|' .. name] = nil
            say('mark cleared: ' .. name)
        else
            if not me or not me.x then return end
            marks[zone .. '|' .. name] = {me.x, me.y}
            say(('marked %s here (%.0f, %.0f); its steps now show how far and which way'):format(name, me.x, me.y))
        end
        save_marks()
        render()
        return
    -- //pf sound / flash [on|off]: alert sounds and on-screen text
    elseif cmd == 'sound' then
        settings.sounds = onoff(args[1], settings.sounds)
        say('alert sounds ' .. (settings.sounds and 'on' or 'off'))
    elseif cmd == 'flash' then
        settings.flash = onoff(args[1], settings.flash)
        say('on-screen alerts ' .. (settings.flash and 'on' or 'off'))
    -- //pf alert [<kind> [on|off] | test]
    elseif cmd == 'alert' then
        -- //pf alert: list | alert <kind> on|off | alert test
        local kind = lc(args[1])
        -- alert test plays one; an unknown kind (or none) lists them; else turn that kind on/off
        if kind == 'test' then alert('test', 'PREMAforge alert test'); return end
        if settings.alerts[kind] == nil then
            local parts = {}
            for _, k in ipairs({'soon', 'respawn', 'up', 'atma', 'weakness', 'redproc', 'goal', 'time'}) do
                parts[#parts + 1] = k .. (settings.alerts[k] and ' on' or ' off')
                    .. (k == 'soon' and (' (' .. tall.mins(tall.soon_lead()) .. ' ahead)') or '')
            end
            say('alerts: ' .. table.concat(parts, ', ') .. '  (sound ' .. (settings.sounds and 'on' or 'off')
                .. ', flash ' .. (settings.flash and 'on' or 'off') .. ')')
            windower.add_to_chat(207, '  //pf alert <kind> [on|off]   //pf alert soon <minutes>   //pf alert test   //pf sound [on|off]   //pf flash [on|off]')
            return
        end
        -- (6.4) //pf alert soon <minutes>: how long before the respawn window it warns (and on)
        if kind == 'soon' and tonumber(args[2]) then
            local m = tonumber(args[2])
            if m < 0.5 or m > 10 then say('soon alert: give 0.5 to 10 minutes (now ' .. tall.mins(tall.soon_lead()) .. ')'); return end
            settings.soon_min, settings.alerts.soon = m, true
            say(('soon alert on: %s before a timed NM\'s respawn window opens'):format(tall.mins(tall.soon_lead())))
        else
            settings.alerts[kind] = onoff(args[2], settings.alerts[kind])
            say(kind .. ' alert ' .. (settings.alerts[kind] and 'on' or 'off')
                .. (kind == 'soon' and settings.alerts.soon and (' (' .. tall.mins(tall.soon_lead()) .. ' ahead; //pf alert soon <minutes> to change)') or ''))
        end
    -- //pf layout / wide / tall: gone in 1.4 (the cards are the only layout)
    elseif cmd == 'layout' then
        say('there\'s one layout now, the cards; //pf slim minimizes every card to one line of what to do next')
        return
    -- //pf slim [on|off]: minimize every card (top row + what to do next), or open them all
    elseif cmd == 'slim' then
        tall.slim(true)
        say('every card minimized (two lines each); a card\'s + opens it')
        render()
    -- //pf near [on|off|<seconds>]: the nearest conflux
    elseif cmd == 'near' then
        local a = lc(args[1])
        -- off / on / a number of seconds; nothing says the nearest conflux now
        if a == 'off' then
            settings.near_rate = 0; say('nearest conflux off')
        elseif a == 'on' then
            settings.near_rate = (settings.near_rate > 0) and settings.near_rate or 3
            say('nearest conflux on, checked every ' .. settings.near_rate .. 's')
        elseif tonumber(a) then
            settings.near_rate = math.max(0, math.floor(tonumber(a)))
            say(settings.near_rate > 0 and ('nearest conflux checked every ' .. settings.near_rate .. 's') or 'nearest conflux off')
        else
            update_near()
            if near.n then
                say(('nearest Veridical Conflux: #%d, %d yalms away (%s)'):format(near.n, math.floor(near.dist + 0.5), near.zone))
            else
                say('not in an Abyssea zone with Empyrean NMs')
            end
            if shown then render() end
            return
        end
    -- //pf opacity: the windows are the game's own, so they look like your other windows
    elseif cmd == 'opacity' then
        say('the windows use your game window style (System > Config > window type in game), so they match your other windows')
        return
    -- //pf width <pixels>: the tall layout's width
    elseif cmd == 'width' then
        local v = tonumber(args[1])
        if not v then say('width <pixels>  (now: ' .. settings.tall_width .. '; the tall layout)') return end
        settings.tall_width = math.max(260, math.min(900, math.floor(v)))
        say('tall layout width ' .. settings.tall_width)
    -- //pf spacing <16-24>: pixels per line of text (the font is 16 tall; 17 leaves 1 between lines)
    elseif cmd == 'spacing' then
        local v = tonumber(args[1])
        if not v then say(('spacing <16-24>  (now: %d; the game font is 16 tall)'):format(settings.line_h)) return end
        settings.line_h = math.max(16, math.min(24, math.floor(v)))
        ui.line_h = settings.line_h
        for _, f in ipairs(hooks.redraw) do f() end
        say('line spacing ' .. settings.line_h)
    -- //pf scale ui | one | <number>: how big the windows are drawn
    elseif cmd == 'scale' then
        local v = lc(args[1])
        if v == 'ui' or v == 'one' or (tonumber(v) and tonumber(v) >= 0.5 and tonumber(v) <= 4) then
            settings.window_scale = tonumber(v) and ('%gx'):format(tonumber(v)) or v
            ui.set_scale(settings.window_scale, true)   -- (6.3) windows stay where they are
            say(('window scale %s (x%.2f)'):format(settings.window_scale, ui.f))
        else
            say(('scale ui | one | <0.5-4>  (now: %s = x%.2f; ui = the size of the game\'s own windows)'):format(tostring(settings.window_scale), ui.f))
            return
        end
    -- //pf size <n>: the plain text boxes' text size (when nui isn't drawing)
    elseif cmd == 'size' then
        if not tonumber(args[1]) then say('size <n>  (now: ' .. settings.size .. '; only the plain text boxes use it)') return end
        settings.size = tonumber(args[1])
        say('text box size ' .. settings.size .. ' (after //pf reload)')
    -- //pf ui [text|nui]: how the windows are drawn
    elseif cmd == 'ui' then
        local v = lc(args[1])
        if v == 'text' or v == 'nui' then
            settings.text_only = (v == 'text')
            save_settings()
            say(v == 'text' and 'plain text boxes from now on; reloading' or 'the game\'s own windows from now on; reloading')
            windower.send_command('lua reload ' .. _addon.name)
            return
        end
        for _, l in ipairs(ui.status()) do say('ui: ' .. l) end
        say('//pf ui text = plain text boxes, //pf ui nui = the game\'s own windows (both reload the addon)')
        return
    -- //pf pos <x> <y>
    elseif cmd == 'pos' then
        if not (tonumber(args[1]) and tonumber(args[2])) then
            say(('pos <x> <y>  (now: %d %d; you can also drag the window)'):format(settings.window.pos.x, settings.window.pos.y))
            return
        end
        settings.window.pos.x, settings.window.pos.y = tonumber(args[1]), tonumber(args[2])
        say(('window moved to %d, %d'):format(settings.window.pos.x, settings.window.pos.y))
    -- //pf chain: your NMs' chains in chat
    elseif cmd == 'chain' then
        refresh()
        local groups = active_nms()
        if #groups == 0 then say('no weapons picked; //pf add <weapon>') end
        for _, g in ipairs(groups) do print_chain(g.nm) end
        return
    -- //pf refresh: search bags and key items now
    elseif cmd == 'refresh' then
        refresh(); say('searched bags and key items'); return
    else return false end
    return 'save'
end

-- //pf <command> [args]: turn old names and short forms into the current command,
-- check it needs no login it doesn't have, then try each part in turn
windower.register_event('addon command', function(cmd, ...)
    if nexus.command(cmd, ...) then return end
    -- args: the words after the command; rest: them joined; typed: the command as typed
    local args = {...}
    local rest = table.concat(args, ' ')
    cmd = lc(cmd)
    local typed = cmd

    -- //pf weapon <name or type> adds it; //pf weapon on its own lists them
    if (cmd == 'weapon' or cmd == 'w') and rest == '' then cmd = 'weapons' end
    -- "weapons <family|all>" lists; "weapons <name>" adds (the old way)
    if cmd == 'weapons' and rest ~= '' then
        local r, list = lc(rest), false
        if r == 'all' or r == 'empy' then list = true end
        for _, f in ipairs(FAMILIES) do if lc(f) == r then list = true end end
        if not list then cmd = 'add' end
    end
    -- (10.0) //pf <family> done|undone <requirement> [weapon]: marking by hand, one weapon type
    -- at a time (//pf mythic done captain, //pf relic done ...)
    tall.done_family = nil
    do
        local sub = lc(args[1] or '')
        if sub == 'done' or sub == 'undone' then
            for _, f in ipairs(FAMILIES) do
                if lc(f) == cmd or (cmd == 'empy' and f == 'Empyrean') then
                    tall.done_family = f
                    cmd = sub
                    table.remove(args, 1)
                    rest = table.concat(args, ' ')
                    break
                end
            end
        end
    end
    -- //pf clear (old) = remove all
    if cmd == 'clear' then rest = 'all' end
    -- //pf tall / //pf wide
    if cmd == 'tall' or cmd == 'wide' then cmd = 'layout' end
    cmd = help.ALIAS[cmd] or cmd

    if help.NEEDS_LOGIN[cmd] and not char.data then say('log in first'); return end

    -- Each part returns false if the command isn't its own, so try the next
    local r = false
    for _, f in ipairs(cmd_parts) do
        r = f(cmd, args, rest)
        if r ~= false then break end
    end
    -- nil: done (nothing to save); false: no part knew it; 'save': save the settings
    if r == nil then return end
    if r == false then
        -- //pf <weapon name or type> as a shortcut for add
        local q = typed .. (rest ~= '' and (' ' .. rest) or '')
        local w = find_weapon(q)
        if w then
            windower.send_command('pf add ' .. q)
            return
        end
        -- Suggest commands that start the same way
        local hits, seen = {}, {}
        for _, h in ipairs(help.TOPICS) do
            for _, c in ipairs(h[3]) do
                -- the command names: the first word, and the first word after each " | "
                for part in (c[1] .. ' | '):gmatch('(.-) | ') do
                    local name = part:match('^(%a+)')
                    if name and not seen[name] and #typed >= 2 and name:sub(1, #typed) == typed then
                        seen[name] = true; hits[#hits + 1] = name
                    end
                end
            end
        end
        say('unknown command "' .. typed .. '"' .. (#hits > 0 and ('; did you mean ' .. table.concat(hits, ', ') .. '?') or '')
            .. '  //pf help lists them')
        return
    end
    -- A setting changed: save it, keep the window hidden if it was turned off, and redraw
    save_settings()
    if not settings.visible then set_visible(false) end
    mark()
end)

-- When the addon loads: list any item or key item name the game's lists don't have
-- (a spelling to fix), then load the character if you're already logged in
windower.register_event('load', function()
    local missing = {}
    local function walk(n)
        if n.ids and next(n.ids) == nil then missing[#missing + 1] = n.label end
        for _, k in ipairs(n.kids or {}) do walk(k) end
    end
    local seen = {}
    for _, key in ipairs(NM_ORDER) do
        local nm = NMS[key]
        if nm.task then
            -- a task: each item and key item it asks for
            for _, r in ipairs(nm.reqs) do
                local name = r.item or r.ki
                if r.node and not r.cur and not r.geas and next(r.node.ids) == nil and not seen[name] then
                    seen[name] = true
                    missing[#missing + 1] = name
                end
            end
        elseif next(nm.drop_node.ids) == nil then
            missing[#missing + 1] = nm.drop[1]
        end
        walk(nm)
    end
    -- Each weapon's forms
    for _, w in ipairs(WEAPONS) do
        for _, f in ipairs(w.forms) do
            if next(f.idset) == nil and next(f.kiset) == nil then missing[#missing + 1] = w.name .. ' (' .. f.key .. ')' end
        end
    end
    if #missing > 0 then
        windower.add_to_chat(167, '[PREMAforge] Not found in the item list (check spelling): ' .. table.concat(missing, ', '))
    end
    local player = windower.ffxi.get_player()
    if player and player.name then
        on_character(player.name)
    else
        load_echo()   -- not logged in yet: just the author line
    end
    mark()
end)

-- Every setting is per character (6.5: data/settings_<Name>.xml); at login the settings switch
-- to that character's, so apply them and move every window to its spots
windower.register_event('login', function()
    coroutine.schedule(function()
        -- this character's settings (6.5: read at login, see load_settings_for): line spacing,
        -- lock, size, then every window to its spots
        ui.line_h, ui.locked = settings.line_h, settings.locked and true or false
        if ui.scale ~= settings.window_scale then ui.set_scale(settings.window_scale) end
        place_main()
        for _, p in ipairs({{tall.lights_win, settings.lights}, {tall.atma_win, settings.atma}, {tall.procs_win, settings.procs}}) do
            if p[1] and p[2] then
                p[1].pos = p[2].pos
                p[1]:move(p[2].pos.x, p[2].pos.y)
            end
        end
        mark()
    end, 1)
end)

-- //pf debug recorders: chat lines, NPC menus, menu choices, trades, items and key items.
-- They only write while debug is on, and only ever read: nothing is sent or chosen for you.
do
    local okp, packets = pcall(require, 'packets')
    if not okp then packets = nil end
    local function hex(data, max)
        data = tostring(data or ''):sub(1, max or 64)
        return (data:gsub('.', function(c) return ('%02X'):format(c:byte()) end))
    end
    local function parse(dir, data)
        if not packets then return nil end
        local ok, p = pcall(packets.parse, dir, data)
        return ok and type(p) == 'table' and p or nil
    end
    local function who(id)
        local m = id and windower.ffxi.get_mob_by_id(id)
        return m and m.name or tostring(id)
    end
    local function item_name(id)
        local it = id and res.items[id]
        return it and (it.en or it.english) or ('item ' .. tostring(id))
    end

    -- every chat line, with its mode (PREMAforge's own lines left out)
    windower.register_event('incoming text', function(original, modified, mode)
        if not dbg.on or original:find('PREMAforge', 1, true) then return end
        dbg_say(('CHAT [%d] %s'):format(mode or 0, (original:gsub('[%z\1-\31\127]', ' '))))
    end)

    -- an NPC conversation / menu opening, and the NPC's own messages
    windower.register_event('incoming chunk', function(id, data)
        if not dbg.on then return end
        if id == 0x032 or id == 0x034 then
            local p = parse('incoming', data) or {}
            dbg_say(('NPC MENU 0x%03X  %s  menu %s  zone %s  params %s'):format(id, who(p['NPC']),
                tostring(p['Menu ID']), tostring(p['Zone']), hex(p['Menu Parameters'] or data, 64)))
        elseif id == 0x033 or id == 0x036 then
            local p = parse('incoming', data) or {}
            dbg_say(('NPC MESSAGE 0x%03X  %s  message %s  raw %s'):format(id, who(p['Actor'] or p['NPC']),
                tostring(p['Message ID'] or p['Message']), hex(data, 48)))
        end
    end)

    -- your choice in a menu, and trades
    windower.register_event('outgoing chunk', function(id, data)
        if not dbg.on then return end
        if id == 0x05B then
            local p = parse('outgoing', data) or {}
            dbg_say(('CHOICE  option %s  to %s  menu %s  automated %s  raw %s'):format(tostring(p['Option Index']),
                who(p['Target']), tostring(p['Menu ID']), tostring(p['Automated Message']), hex(data, 24)))
        elseif id == 0x036 then
            local p = parse('outgoing', data) or {}
            local items = {}
            for i = 1, 9 do
                local idx, n = p['Item Index ' .. i], p['Item Count ' .. i]
                if idx and idx > 0 and n and n > 0 then
                    local it = windower.ffxi.get_items(0, idx)
                    items[#items + 1] = ('%s x%d'):format(item_name(it and it.id), n)
                end
            end
            dbg_say(('TRADE  to %s: %s'):format(who(p['Target']), #items > 0 and table.concat(items, ', ') or hex(data, 48)))
        end
    end)

    -- items gained and lost
    windower.register_event('add item', function(bag, index, id, count)
        if dbg.on then dbg_say(('ITEM +  %s x%s (bag %s)'):format(item_name(id), tostring(count), tostring(bag))) end
    end)
    windower.register_event('remove item', function(bag, index, id, count)
        if dbg.on then dbg_say(('ITEM -  %s x%s (bag %s)'):format(item_name(id), tostring(count), tostring(bag))) end
    end)

    -- key items gained and lost (checked every 2 seconds)
    local next_ki = 0
    windower.register_event('prerender', function()
        if not dbg.on or os.clock() < next_ki then return end
        next_ki = os.clock() + 2
        local now = {}
        for _, id in ipairs(windower.ffxi.get_key_items() or {}) do now[id] = true end
        if dbg.kis then
            for id in pairs(now) do
                if not dbg.kis[id] then
                    local k = res.key_items[id]
                    dbg_say('KEY ITEM +  ' .. (k and (k.en or k.english) or tostring(id)))
                end
            end
            for id in pairs(dbg.kis) do
                if not now[id] then
                    local k = res.key_items[id]
                    dbg_say('KEY ITEM -  ' .. (k and (k.en or k.english) or tostring(id)))
                end
            end
        end
        dbg.kis = now
    end)
end

-- A Relic weapon traded to Switchstix: the weapon is on its next step and waiting until he has it
-- ready (Stage 1: the next game day; Stage 2: 2 Earth hours; Stage 3: 1 Earth hour, per BG Wiki).
-- One chat line when it's traded, and another when it's ready to collect.
do
    local WAIT = {s1 = 'gameday', s2 = 7200, s3 = 3600}
    local okp, packets = pcall(require, 'packets')
    local function ready_at(kind)
        if kind ~= 'gameday' then return os.time() + kind end
        -- the next Vana'diel midnight: a game minute is 2.4 seconds
        local info = windower.ffxi.get_info()
        local mins = info and tonumber(info.time) or 0
        return os.time() + math.ceil((1440 - (mins % 1440)) * 2.4)
    end
    windower.register_event('outgoing chunk', function(id, data)
        if id ~= 0x036 or not okp or not char.data then return end
        local okq, p = pcall(packets.parse, 'outgoing', data)
        if not okq or type(p) ~= 'table' then return end
        local m = p['Target'] and windower.ffxi.get_mob_by_id(p['Target'])
        if not (m and m.name == 'Switchstix') then return end
        for i = 1, 9 do
            local idx = p['Item Index ' .. i]
            local it = idx and idx > 0 and windower.ffxi.get_items(0, idx)
            if it and it.id and it.id > 0 then
                for _, w in ipairs(WEAPONS) do
                    if w.family == 'Relic' then
                        for _, f in ipairs(w.forms) do
                            if f.idset and f.idset[it.id] then
                                -- the step that takes this weapon
                                for _, st in ipairs(w.steps) do
                                    if st.from == f.key and WAIT[st.key] then
                                        local t = waiting.all()
                                        t[w.name] = {key = st.key, at = ready_at(WAIT[st.key])}
                                        waiting.save(t)
                                        say(('%s traded to Switchstix: %s ready in %s (talk to him then)'):format(
                                            w.name, stage_label(w, st.key), waiting.left(t[w.name].at) or 'a moment'))
                                        before = nil
                                        mark()
                                        return
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end
    end)
    -- Magian: a weapon traded to the Delivery Crate, then "You have completed Trial 1401."
    local crate = nil   -- {names = {weapon names}, at = os.clock()}
    local mat_crate = nil   -- (8.1) {key = 'heavymetal', at = os.clock()}: a material just handed in
    windower.register_event('outgoing chunk', function(id, data)
        if id ~= 0x036 or not okp or not char.data then return end
        local okq, p = pcall(packets.parse, 'outgoing', data)
        if not okq or type(p) ~= 'table' then return end
        local m = p['Target'] and windower.ffxi.get_mob_by_id(p['Target'])
        if not (m and m.name == 'Delivery Crate') then return end
        local names = {}
        for i = 1, 9 do
            local idx = p['Item Index ' .. i]
            local it = idx and idx > 0 and windower.ffxi.get_items(0, idx)
            if it and it.id and it.id > 0 then
                for _, w in ipairs(WEAPONS) do
                    for _, f in ipairs(w.forms) do
                        if f.idset and f.idset[it.id] then names[#names + 1] = w.name end
                    end
                end
                -- (8.1) a material (Heavy Metal...) handed in toward a trial
                for key, nm in pairs(NMS) do
                    if not nm.task and nm.drop_node and nm.drop_node.ids[it.id] then mat_crate = {key = key, at = os.clock()} end
                end
            end
        end
        if #names > 0 then crate = {names = names, at = os.clock()} end
    end)
    windower.register_event('incoming text', function(original)
        if not original or not char.data then return end
        original = original:gsub('[\30\31]%Z', ''):gsub('[\127\239].', '')
        -- progress: "Trial 4402: 2 objectives remain."
        local pn, pleft = original:match('Trial (%d+): (%d+) objectives? remains?')
        if pn then
            local n, left = tonumber(pn), tonumber(pleft)
            waiting.trial_left(n, left)
            -- (8.1) A trial that isn't a Relic / Mythic step is a material handed in at the crate:
            -- tie it to the material just handed in, else the only one you're on that's big enough
            local task_trial = false
            for _, w in ipairs(WEAPONS) do
                for _, st in ipairs(w.steps or {}) do
                    if st.task and tonumber((st.task.name or ''):match('Trial (%d+)')) == n then task_trial = true end
                end
            end
            if not task_trial and not waiting.trial_mat()[n] then
                local key = mat_crate and os.clock() - mat_crate.at < 120 and mat_crate.key or nil
                if not key then
                    local seen, cands = {}, {}
                    for _, g in ipairs(active_nms()) do
                        local nm = g.nm
                        if not nm.task and not g.later and (nm.goal or 0) >= left and not seen[nm.key] then
                            seen[nm.key] = true; cands[#cands + 1] = nm.key
                        end
                    end
                    if #cands == 1 then key = cands[1] end
                end
                if key then waiting.trial_mat(n, key) end
            end
            before = nil
            mark()
            return
        end
        local n = tonumber(original:match('completed Trial (%d+)'))
        if not n then return end
        waiting.trial_left(n, false)
        if waiting.trial_mat()[n] then waiting.trial_mat(n, false) end
        -- which weapon: the one whose item data says this trial, else the one just traded to the crate
        local pick
        for _, w in ipairs(WEAPONS) do if w.trial == n and w.owned_form then pick = w break end end
        -- a Relic / Mythic kill trial: the weapon whose current step is that trial
        if not pick then
            for _, w in ipairs(WEAPONS) do
                for _, st in ipairs(w.steps or {}) do
                    if w.owned_form and st.from == w.owned_form and st.task
                       and tonumber((st.task.name or ''):match('Trial (%d+)')) == n then pick = w break end
                end
                if pick then break end
            end
        end
        if not pick and crate and os.clock() - crate.at < 120 then
            for _, w in ipairs(WEAPONS) do
                if w.name == crate.names[1] and w.owned_form then pick = w break end
            end
        end
        if not pick then return end
        local t = waiting.trials()
        t[pick.name] = {form = pick.owned_form, trial = n}
        waiting.save_trials(t)
        local it = pick.held_id and res.items[pick.held_id]
        say(('Trial %d complete: trade %s to the Magian Moogle, Ru\'Lude Gardens (H-5)'):format(n, it and (it.en or it.name) or pick.name))
        before = nil
        mark()
    end)
    -- ready: say so once
    local told, next_check = {}, 0
    windower.register_event('prerender', function()
        if os.clock() < next_check or not char.data then return end
        next_check = os.clock() + 10
        for name, v in pairs(waiting.all()) do
            local key = name .. v.at
            if os.time() >= v.at and not told[key] then
                told[key] = true
                say(name .. ' is ready: collect it from Switchstix, Castle Zvahl Baileys (I-8)')
                mark()
            end
        end
    end)
end

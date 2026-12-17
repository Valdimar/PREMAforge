# PREMAforge

A tracker for building FFXI's ultimate weapons, drawn with
[nui](https://github.com/jintawk/nui) so every window is built from the game's own art. It
grew out of EmpyForge (EmpyBuilder redrawn with nui) and now covers all six families, the whole of PREMA plus Ergon:

| Family | Weapons | What it tracks |
| --- | --- | --- |
| **Empyrean** | 14 | The Abyssea NM chains (Lv80-90): pops, key items, red procs, conflux, timers. Then Heavy Metal, Rift items and Oboro's Boulders to 119 III |
| **Prime** | 15 | Gama-Shama's five upgrades: Gallimaufry (read from Currencies 2), Eikondrite and the other ores, Voracious Psyche |
| **Relic** | 16 | Dynamis: Stage 1-3 ingredients and currency, the Lv75 trade (Attestation, Necropsyche, Fragment), Magian trials 80-99, then Pluton to 119 III |
| **Mythic** | 20 | The incomplete-weapon quest items (Alexandrite, the four Nyzul items...), Coming Full Circle, Magian trials 80-99, then Beitetsu to 119 III |
| **Ergon** | 2 | Epeolatry (from Lexeme Blade) and Idris (from Nodal Wand): the Ergon quests, Bayld and stones, then Beitetsu to 119 III |
| **Aeonic** | 16 | 50,000 Escha Beads (read from Currencies 2) for the Malformed key item from Temprix, then the Geas Fete trade at Lv119 |

Each weapon is a list of **forms** (the item, or for Aeonic a key item, at each step) and
**steps** between them. PREMAforge looks through your bags for the most advanced form you
own, and shows the step after it: what it needs, how many you have and where to go.

- **Window frames** in your game window style; the game's fonts; HP/MP-style gauges.
- **Real item icons** read from your install by item id.
- **Step cards** for every non-Empyrean step: the big pile (Alexandrite, Beitetsu, Byne Bills,
  Pluton...) as a big count with a gauge, then a NEEDS box with each item, key item and note.

**Author:** Valdimar @ Phoenix  **Version:** 5.9 (test version)  **Commands:** `//pf`, `//premaforge`, `//prema`

> Status: untested in game. The drawing code was checked against nui's command format and run
> headless, but nothing here has been on a live client yet. If a window looks wrong, `//pf ui`
> says what nui is doing; `//pf ui text` switches to plain text boxes.

## Install

PREMAforge draws its windows through its own DLL, `libs/_premaforge.dll`. It isn't included
here, so you build it once with `plugin/build.bat` (a few minutes, mostly installing the
compiler). Without it the addon still works, with plain text boxes instead of game windows.

### 1. Get the addon

- Download it from GitHub: **Code > Download ZIP** on the repo page, then unzip it.
- The folder inside the zip is called `PREMAforge-main`. **Rename it to `PREMAforge`**: Windower
  loads an addon by its folder name, so `//lua load PREMAforge` won't find it otherwise.
- Put it in `Windower4/addons/`, so the addon file is at
  `Windower4/addons/PREMAforge/PREMAforge.lua`.

(With git: `git clone https://github.com/Valdimar/PREMAforge` inside `Windower4/addons/`.)

### 2. Install the compiler (once)

The DLL is built with MinGW-w64 for **32-bit** Windows (the game is 32-bit), from MSYS2:

1. Download and run the installer from [msys2.org](https://www.msys2.org/). Keep the default
   folder, `C:\msys64`: `build.bat` looks for the compiler there.
2. From the Start menu open **MSYS2 MINGW32** (not UCRT64 or MSYS).
3. Type `pacman -S mingw-w64-i686-gcc`, press Enter, and answer `Y`. Close the window when it's
   done.

### 3. Build the DLL with build.bat

1. If the game is running with PREMAforge loaded, unload it first: `//lua unload PREMAforge`. The
   game locks a loaded DLL, so the build can't replace it.
2. Open `Windower4/addons/PREMAforge/plugin/` and **double-click `build.bat`**.
3. A black window opens and compiles for a minute or so. It ends with
   `built libs\_premaforge.dll`, and the file is now in `PREMAforge/libs/` (about 1.4 MB).

If the window closes too fast to read, open a Command Prompt in the `plugin` folder (type `cmd`
in Explorer's address bar there and press Enter) and run `build.bat` from it, so the window
stays open. `Build failed. Is MSYS2's 32-bit g++ installed?` means step 2 didn't finish, or
MSYS2 isn't in `C:\msys64`; in that case add its `mingw32\bin` folder to your PATH, or use the
MSYS2 MINGW32 window: `sh /c/path/to/Windower4/addons/PREMAforge/plugin/build.sh`.

### 4. Load it

In game: `//lua load PREMAforge` (add `lua load PREMAforge` to `Windower4/scripts/init.txt` to
load it every time). The weapon picker opens the first time each character loads it.

You only build the DLL again when `plugin/` changes; a Lua-only update just replaces the `.lua`
files (keep your `libs/` and `data/` folders).

**Moving from EmpyForge / EmpyBuilder:** PREMAforge has its own `data/` folder. The first time it
loads it copies the saved ??? marks and other characters' counts, and the first time each
character logs in that character's weapons, stages and kill log, from `addons/PREMA-Forge/data/`
(the name before 0.8), else `addons/EmpyForge/data/`, else `addons/EmpyBuilder/data/`. Those files
aren't changed. Load only one of these addons at a time. EmpyForge's `_premaforge.dll` won't work
here: build this one.

## Building the DLL by hand

The source is in `plugin/`: `PremaForgeModule.cpp` plus `plugin/nui/`, an unchanged copy of
[nui](https://github.com/jintawk/nui) 1.2.10, compiled into this addon's own DLL: no installer,
nothing shared with other addons.

- **Windows, MSYS2 MINGW32 window:** `sh /c/path/to/Windower4/addons/PREMAforge/plugin/build.sh`
- **Linux or WSL:** `sudo apt install g++-mingw-w64-i686`, then `sh plugin/build.sh`.

## How it draws

- The windows are drawn on top of the game's own menus, so they never hide behind them.
- **Drag any window** by holding the left mouse button anywhere on it (not on a button or a
  clickable row) and moving. The spot is saved. Clicks on a window don't reach the game.
- **Hovering** a clickable row (a key item, a weapon in the picker) highlights it; a button under the
  mouse (**-** / **+**, Menu, Atma...) lights up with a bright border and white text.
- **Size:** by default the windows are drawn at the game's UI scale, so on a 4K screen with a
  1920-wide UI they're twice as big, just like the game's own windows. `//pf scale` changes it; the
  size is saved per character, like the window spots, and comes back at the next login.
- Every window hides while you zone (from leaving until 3 seconds after the new zone loads; leaving
  is caught from the game's zone-out request, the server's zone-out, or your character vanishing
  from the game while the next zone loads) and
  during cutscenes (`hide_in_cutscene` in `data/settings.xml`), like Job-HUD and InfoGear.
- **Text is ASCII only**: the game font nui uses has no other characters. Anything else shows
  as `?`.
- **If nui can't hook the game** (a game update it doesn't know yet), it draws nothing and says
  so in chat, and PREMAforge switches to plain text boxes. `//pf ui` shows nui's status line,
  which is what to report.
- Running another nui addon at the same time is fine: they share one hook and one copy of the
  game's art.

| Command | Does |
| --- | --- |
| `//pf ui` | How the windows are drawn now (nui or text boxes), and nui's status |
| `//pf ui text` | Plain text boxes from now on (reloads) |
| `//pf ui nui` | Back to the game's windows (reloads) |
| `//pf width <pixels>` | Width of the window (default 360) |
| `//pf spacing <16-24>` | Pixels per line of text. The game font is 16 tall; the default 17 leaves 1 pixel between lines |
| `//pf scale [ui\|one\|<n>]` | How big the windows are: `ui` (default) the same size as the game's own windows, `one` 1:1 screen pixels, or a number (`1.5`) |

## The windows

### The tracker

One card per weapon step, built to read at a glance:

- **Every card is two lines while it's minimized.** Line 1: the weapon's icon and name, its step
  (`Stage 1`, `Lv80`, `Lv119 II`), a progress bar, and a short count (`28 / 50`, `1.23M / 2.5M`,
  `12K / 50K`; requirement steps count items, `1 / 3 items`). Line 2: **what to do next**, cut
  to fit: `Pop Cannered Noz ??? #4 F-6`, `get Wootz Ingot`, `get 724K more Gallimaufry`,
  `Catastrophe killing blow on 300 Birds`.
- **Ready steps come first.** When a step has everything it needs, its card moves to the top with
  its weapon name in green and a **READY** tag, and its line reads `everything is here: ...`.
- **Colour means status only:** green is ready, amber is under way, grey is not started or can't be
  counted. Weapon names are white, steps grey.
- **One card is open at a time.** Click a card's row to open it: it shows the NM or step, the full
  count, where to go and everything below. Clicking another card opens that one and minimizes
  the first; clicking the open card minimizes it. `//pf slim` minimizes them all.
- **Everything minimizes, to save screen space.** Click a heading to minimize or open it; the
  small **+** / **-** at its right says which way it is, and it stays that way (also after a
  reload):
  - **Tracker:** each card (to two lines; one open at a time), and inside an open card the NEXT
    box, More info / KEY ITEMS, a step's NEEDS box, its **NOTES**, and the RED PROC helper. The
    whole window minimizes to a small "PREMA Forge" bar with **-** in its corner.
  - **Lights window:** the light list, HOW TO RAISE THEM (closed at first), and GOLD CHESTS HERE
    CAN GIVE YOU.
  - **Atma window:** the Atma list (the ABYSSITES section below it stays open), the Atmas you
    already own (under OWNED, closed at first), and the ABYSSITES section on its own.
  - **Procs window:** the whole window down to its heading, and the elements other than your
    target's weakness (OTHER ELEMENTS).
- No header count and no footer: when the bags were last searched is in `//pf status`.

The cards are the only layout: the wide, EmpyBuilder-style columns were removed in 1.4.

Inside an open Empyrean card:

- **Under the top row:** the NM's name and drop (with how many are in your inventory when some are
  elsewhere) and the zone.
- Other characters' counts.
- **Several weapons on one NM** (Redemption and Rhongomiant both on Chloris): each needs its own
  pile, so the count is against 100, and at 50 the card says `50 is enough to trade one weapon now`.
- **More info** (in Abyssea only; closed at first): click it for the **KEY ITEMS** list (below).
  Click **Less info** to close it again; it stays the way you left it.
- **NEXT box:** the one best step for that NM right now, framed, with the icon of the item that
  step gets you. Same rules as EmpyBuilder: something you can pop or an item to move to your
  inventory comes first, and a step at the conflux you're at beats one that needs a warp.
- **Key items:** one row each with a square (blue: the one NEXT is working on, green: done), its
  name, `RED!!!` when it needs a red proc, and a small gauge for its whole chain. **Click a key
  item** and NEXT switches to it (`NEXT: Mossy adamantoise shell`), showing that key item's next
  step, its respawn timer and what follows; there's no separate steps list. Until you click one,
  NEXT starts on the best key item. The minimized card's line follows your pick too.
- **Header:** the conflux you're nearest (`#2* 38y`) or how many weapons, your Abyssea time,
  and buttons: **Menu**; **ROE** (while a Prime weapon is on your list) opens the RoE Quests 4
  window; **Atma**, **Procs** and **Lights** open those windows (green while open),
  **-** minimizes to the header (**+** brings it back). Clicking the rest of the header does the
  same as **-**.

### Weapon picker

Opens in the middle of the screen the first time a character loads PREMAforge (and on
`//pf pick`). A row per weapon with the weapon's icon (greyed until picked), its type, the
stage it's on, the icon and name of the item that stage needs, and your count. Click rows to
tick them, then **Save**. **Not now** closes it until next time.

### Alerts

The flash text is the game's serif in a game window, centred near the top of the screen, with
the same sounds as before.

### Lights, Atma and Procs

Their buttons (**Atma**, **Procs**, **Lights**) are in the tracker's header **only while you're in an
Abyssea zone**, next to **Menu** and **-**, and so is the **RED PROC** section at the bottom of the
tracker. `//pf empy on` shows them everywhere; `//pf empy off` goes back to Abyssea only.

The same content as EmpyBuilder's windows, each in its own game window with its name on the
frame. They start on the left of the screen (Lights and Atma in one column, Procs beside them),
with the main window to their right; drag any of them where you like.

## Picking your weapons

**First setup.** The first time each character logs in (or whenever it hasn't picked yet),
PREMAforge searches your bags and key items for any form of any weapon it knows (a Relic
Knuckles, an Apocalypse, a Liberator, a Malformed key item...) and adds each one it finds to that
character's list as a weapon in progress, already on the right step. Bags can still be loading
right after login, so it keeps looking every few seconds while the setup window is open.

The setup window then opens on a menu: **What kind of weapon do you want to build?** with a
button for each family (Prime, Relic, Empyrean, Aeonic, Mythic, Ergon), what that family's path looks
like, and how many you've picked in it. Under the buttons it lists what the search found. Click a
family to see its weapons (with tabs for the others, and a **< Main Menu** button at the top right and another beside
**Save** that go back to the weapon types),
tick the ones you want, and **Save**. **Not now** closes it; the weapons found in your bags stay
on your list either way.

**Tracking:** the menu's **Tracking** button (with "4 of 6 shown") opens a list of every weapon
you've picked that isn't finished yet (finished ones are on the **Completed** page). Tick the ones
the progress window should show; unticked ones stay on your list
with all their progress, ready to tick again. **Save** keeps it. `//pf add <weapon>` on a hidden
weapon tracks it again, and `//pf weapons` marks hidden ones with `-`. The progress window no
longer lists finished weapons at the top (the menu's **Completed** page has them).

**Completed weapons:** the bag search doesn't add a weapon that's already in its final form
(nothing left to do). Instead the menu gets a **Completed** button under the weapon types, which
lists every finished weapon in your bags with its family, type and form.

**Moving it:** the picker opens in the middle of the screen; drag it anywhere and it opens there
from then on.

**Switching weapons:** click **Menu** in the tracker's header (or `//pf menu`) to open the
weapon-type menu, pick another type, tick the weapon you want to work on and untick the one you're
setting aside, then **Save**. Nothing is lost by unticking: progress comes from your bags, and
stages set by hand and the kill log are kept per weapon, so when you tick it again it's right where
you left it. You can also build several at once; tick them all.

`//pf pick` opens the picker again any time (on the menu if nothing's picked yet, otherwise on
your weapons). `//pf scan` searches your bags again and adds any weapon it finds that isn't on
your list yet.

In chat, weapons are matched by name (or its first letters), by family and type, or by close
spelling:

- `//pf add Apocalypse`, `//pf add apoc`
- `//pf add relic scythe`, `//pf add mythic dagger` (more than one fits: chat lists them),
  `//pf add aeonic h2h`
- A type alone picks the Empyrean one (`//pf add polearm` is Rhongomiant), as before.
- Types: `h2h`, `dagger`, `sword`, `great sword` / `gs`, `axe`, `great axe` / `ga`, `scythe`,
  `polearm` / `lance`, `katana`, `great katana` / `gk`, `club`, `staff`, `bow`, `gun`,
  `crossbow` / `xbow`, `instrument` / `horn`, `shield`.

`//pf weapons` lists the weapons you're building with their step and count;
`//pf weapons relic` (or any family) lists the whole family; `//pf weapons all` lists all 83.

Each character's list is kept in `addons/PREMAforge/data/<CharacterName>.xml`.

**Where the window shows:** everywhere, all the time. Click **-** in the window's top-right corner
to minimize it to a small **PREMA Forge** bar with just a **+** (which brings it back). The bar has
its own spot: drag it out of the way and the window still opens where it was; both spots are saved, or `//pf hide` / `//pf show` to turn it
off and on. If you'd rather keep it to Abyssea, `//pf where farm` shows it only in the zones with
your Empyrean NMs (and `//pf where abyssea` in any Abyssea zone); steps from the other families
still show anywhere. `//pf where always` goes back to the default.

## Steps for the other families

The step is worked out from your bags: the most advanced form of the weapon you own decides it,
and nothing owned means the first step. `//pf stage <step> <weapon>` sets it by hand
(`//pf stage 95 apocalypse`, `//pf stage auto apocalypse` to go back to automatic), and
`//pf next <weapon>` moves it on. `//pf stage` alone lists every step of your weapons.

**Counts.** Items are counted across all your bags (with "N in your inventory" when some are
elsewhere). Key items are checked too. Currencies come from the game's **Currencies 2** menu
(below). Some things can't be counted and are shown as notes: Dynamis currency trades you've
already made, job points, Magian trial progress (kills or weapon skills), and Geas Fete fights.

### Currencies 2

Gallimaufry, Escha Beads and Escha Silt, Bayld, Mweya Plasm and the Ghastly, Verdigris and Wailing
Stones stored with Runje Desaali aren't items, so they can't be counted in your bags. The game
sends them all in one packet (0x118) whenever the Currencies 2 menu asks for them (0x115).
PREMAforge:

- reads every one of those answers, so **opening Currencies 2 in the main menu always updates it**;
- reads the running totals the game prints as you earn, e.g. in Sortie *Valdimar received 100
  gallimaufry for a total of 2167833.*, so the count keeps up while you play (only your own
  lines; saved at most every 30 seconds, and on logout and unload). It doesn't add a chat line per
  gain: the card shows the new total, and once the step has everything it alerts once;
- never asks on its own. Each step that counts a currency has a **Check Currencies** button in
  its NEEDS box, which sends the same request the menu does. It can be pressed once every
  **5 minutes**; beside it, it says when the last reading was and how long until it can check
  again (`read 3 min ago, again in 2:00`). `//pf currency` does the same and shares the cooldown;
- keeps the last reading in the character's file, so it's there at the next login.

Until the first reading a currency shows as `?` with "open Currencies 2 in the main menu, or Check
below". `//pf currency` also lists the last reading.

Where currencies count:

- **Prime:** Gallimaufry is the big count on each Gama-Shama step.
- **Aeonic:** 50,000 Escha Beads for the Malformed key item.
- **Ergon:** each 200 stones counts the ones you hold plus the ones stored ("150 of them stored");
  the Pristine Yggrete Crystal step shows your Mweya Plasm toward the 2,500,000 it costs, and
  marks that "not needed" once you hold the crystal.

**Relic** (Dynamis, then Magian, then Oboro):

| Step | Needs |
| --- | --- |
| Base → Stage 1 → 2 → 3 | The weapon from the stage before (e.g. Hotspur Lance for Gungnir's Stage 2) plus that stage's ingredients and currency (100 Byne Bills etc.), traded to Switchstix, Castle Zvahl Baileys |
| (after each trade) | Switchstix keeps the weapon until it's ready (below) |
| Stage 3 → Lv75 | The Stage 3 weapon, Necropsyche and the weapon's Fragment, plus its currency |
| Lv75 → 80 → ... → 99 | The Magian trial number at each level and what it asks for. Progress comes from the chat log (`Trial 4402: 2 objectives remain.` shows as `1 / 3`), and `You have completed Trial 4402.` turns the card into **TRIAL COMPLETE: trade it to the Magian Moogle** until the new weapon is in your bags |
| 99 → 119 | 300 Pluton to Oboro; then 10,000 for 119 III (the 119 II and III-afterglow forms are side steps) |

**Trading to Switchstix.** When you trade a Relic weapon to Switchstix, PREMAforge sees which
weapon it was and moves that weapon to its next step right away, instead of thinking you're back
at the start because the weapon left your bags. The card shows **ready in 1h 52m** (minimized:
`with Switchstix: ready in 1h 52m`) until he has it ready: the next game day for Stage 1, 2 Earth
hours for Stage 2, 1 Earth hour for Stage 3. Then it turns green with **READY**, `collect it from
Switchstix, Castle Zvahl Baileys (I-8)`, and chat says so once. As soon as the new weapon is in your
bags, the wait ends and the card moves on to the following step. The wait is saved per character,
so it carries over a reload or logout.

**Mythic:** Incomplete (the quest items: 30,000 Alexandrite, the Nyzul items and the rest) →
Lv75 (Coming Full Circle) → Magian trials 80-99 (99 needs 3 Mulcibar's Scoria) → Beitetsu to
119, 119 III.

The Mythic steps that need Zeni Notorious Monsters (the incomplete weapon's Tinnin's Fang,
Sarameya's Hide and Tyger's Tail, and the Lv90 trial's 3 kills of one of them) show the farming
path from FFXIAH's Zeni NM guide: pops from Sanraku in Aht Urhgan Whitegate (E-8) for Zeni, each
kill's trophy unlocking the next tier; the chain to that NM (Tinnin: Mamool, Cheese Hoarder
Gigiroon > Iriz Ima > Dea / Armed Gears / Gotoh Zha; Sarameya: Troll, Brass Borer / Claret >
Anantaboga / Dextrose > Khromasoul Bhurbular / Achamoth / Nosferatu; Tyger: Lamia, Chigre / Lil
Apkallu / Velionis > Verdelet / Wulgaru > Nuhn / Experimental Lamia / Mahjaef); the key items each
needs (Sicklemoon Salt, Silver Sea Salt, Cyan Deep Salt, Lamian Fang Key); and Zeni from Soul
Plates (Naul in Abyssea - Tahrongi is best).

**Ergon:** each Ergon quest's stones (held plus stored), crystals and High-Purity Bayld → 119 →
10,000 Beitetsu for 119 III.

**Aeonic:** the Malformed key item from Temprix (Scintillating Rhapsody, 50,000 Escha Beads) →
every Geas Fete NM in Escha - Zi'Tah (25), Escha - Ru'Aun (32) and Reisenjima (28), then the
Fragment and Attestation, and the weapon a game day later.

**Geas Fete kills are read from Temprix.** When you talk to him, the game sends his menu with a
flag for every Geas Fete NM, and PREMAforge keeps that reading (saved per character). The card
shows each zone as a row (`Reisenjima Geas Fete NMs 22 / 28`), and under an unfinished zone its
tiers (`Lv129 12/12`, `Lv150 1/7`) with the NMs left, e.g. `left: Albumen, Erinys, Schah, Teles,
Vinipata, Zerde`. The minimized line says what's next (`Reisenjima: 6 of 7 Lv150 NMs left ...`).
Talk to Temprix again after more kills to update it. Within a tier the game doesn't say which flag
is which NM, so a tier shows how many are done; only NMs whose flag is known (so far Onychophora)
drop off the "left" list by name.

**Prime** (Gama-Shama, Silver Knife, after The Voracious Resurgence 9-4 "The Prime Weapons"):

| Step | Needs |
| --- | --- |
| → Base (Prime Sword, Prime Fists...) | 10,000 Gallimaufry |
| Base → Incomplete | 10,000 Gallimaufry, 1 Eikondrite |
| Incomplete → Lv119 | 1,000,000 Gallimaufry, 2 Octahedrite, 5 Voracious Psyche |
| Lv119 → 119 II | 2,500,000 Gallimaufry, 3 Hexahedrite, 10 Voracious Psyche |
| 119 II → 119 III | 5,000,000 Gallimaufry, 4 Mesosiderite, 15 Voracious Psyche |

Voracious Psyche is limited to 5 a month, so 119 III takes at least six months. Eikondrite,
Octahedrite and Hexahedrite drop randomly in Sortie (boxes and bosses); Mesosiderite only from
Aminon on Deepest Dark. The cards say so. Every form is its
own item id, so the bag scan finds Prime weapons at any stage.

If something's wrong or missing, the data is in `families.lua`, one block per weapon.

## Nexus

PREMAforge carries `nexus_client.lua`, so when **Nexus** (the manager for the nui addons) is loaded it
reports in by itself: Nexus decides which window is drawn on top where two overlap (the lower one, so
its frame title isn't covered), and its panel can show, hide, lock and unlock PREMAforge (`//pf show` / `hide` / `lock` / `unlock`). Every
PREMAforge window counts (main, Lights, Atma, Procs, RoE Quests 4), and they move up or down together.
Nothing is sent anywhere while Nexus isn't loaded. See Nexus's README.

## Version

**5.9.** Each update goes up by 0.1, and `//lua list` shows the same number in game. The DLL
keeps its own number (`plugin/PremaForgeModule.cpp`), so it only needs rebuilding when `plugin/`
changes.

- **5.9:** first release on GitHub. The README has step-by-step install instructions: download,
  rename the folder, install MSYS2's 32-bit compiler, double-click `plugin/build.bat`, load.
- **5.8:** no chat line for each currency gain (`Gallimaufry 2,168,133 / 2,500,000` after every Sortie
  log line); the card still updates, and when the step has everything it needs it still alerts
  once. Item counts still announce as before.
- **5.7:** currency totals update live from the log: Sortie's *Valdimar received 100 gallimaufry for a
  total of 2167833.* sets Gallimaufry to the total right away (your own lines only; the same works for
  any Currencies 2 currency the game words that way).
- **5.6:** the window size from `//pf scale` is applied when you log in, not only when the addon
  loads, so each character gets its own saved size even when PREMAforge loads before login. Logging
  in also moves the Lights, Atma and Procs windows to their saved spots again (it had stopped with an
  error).
- **5.5:** `//pf scale 1` (or any number) no longer gives "Mismatched setting types for key 'scale'".
  The size is saved as text now (`window_scale`, e.g. `1.5x`); an old saved number is moved over
  on load.
- **5.4:** a button under the mouse lights up (bright border, lighter fill, white text), like Nexus's
  panel: the **-** / **+** minimize button and every other header button (Menu, ROE, Atma...). The old
  faint tint was hidden under the button's own fill.
- **5.3:** `//pf lock` / `//pf unlock` stop the windows being dragged, or allow it again (saved per
  character); Nexus's panel has Lock / Unlock for PREMAforge.
- **5.2:** works with Nexus (`nexus_client.lua`, new file): it knows where PREMAforge's windows are and
  draws them above or below the other nui windows; its panel can show and hide the window. (The same hooks
  as an earlier "5.1" made in parallel, now on top of this 5.1.)
- **5.1:** Peculiar Foes reset with the monthly version update, not on the 1st: once a foe's
  objective number has been learned (the first time you complete it), the game's own Records of
  Eminence data ticks and unticks it, so the update clears it by itself.
- **5.0:** the RoE Quests 4 window closes itself once all 15 Peculiar Foes are done (`//pf roe4` opens it again).
- **4.9:** the RoE Quests 4 window drops its footer text (set the objective, Elijah, TVR missions).
- **4.8:** `//pf roe4 done 6` works the same as `//pf roe4 done VI` (and `undo`).
- **4.7:** Peculiar Foes completions are read even though the game colours the foe's name in the
  log line (4.6 missed them); the Magian trial lines get the same clean-up. With a Prime weapon on
  your list, the tracker's header has an **ROE** button that opens the RoE Quests 4 window.
- **4.6:** the RoE Quests 4 window ticks off each Peculiar Foe when the game says the objective is
  complete (`[x] ... done Dec 06`, with `3/15 done` in the header) and chat names the next one.
  Routes are now BG Wiki's, with the fallbacks (no Unity warp, no Ingress #9...), and the unlock
  missions are BG Wiki's (4-4, 5-5, 6-3 ...). `//pf roe4 done|undo <I-XV>` and `//pf roe4 reset`.
- **4.5:** `//pf roe4` opens a **RoE Quests 4** window: the 15 Peculiar Foes, five to a page, with
  where each one's footprints are and the quickest way there.
- **4.4:** weapons that share an NM each need their own pile: Redemption and Rhongomiant on Chloris
  count toward 100 buds, with "enough to trade one weapon now" at 50. Relic and Mythic trials show
  **TRIAL COMPLETE** from the "You have completed Trial N." line, and their progress from "Trial 4402:
  2 objectives remain." (`1 / 3` on the card). The ABYSSITES section shows what your target drops,
  even with the Atma list folded. RED PROC says when you don't have the Abyssite of Discernment. Serif
  weapon names leave room for the step after them.
- **4.3:** minimizing the Atma window's ATMA heading folds just the Atma list; the ABYSSITES section
  stays open below it (it has its own heading to fold).
- **4.2:** the Atma window also lists the zone's monster-drop Abyssites (ABYSSITES, with what each
  does and which monsters drop it), and targeting a monster that drops one you're missing alerts you.
- **4.1:** after the Delivery Crate takes your items, the card says **TRIAL COMPLETE: trade Oathkeeper
  to the Magian Moogle** (from the game's "You have completed Trial 1401." line and the weapon you
  traded to the crate) instead of going back to farming at 1 / 50. It moves on to the next NM once the
  upgraded weapon is in your bags. Each Empyrean's Lv75 weapon (Oathkeeper, Kartika, Ultimatum...) is
  now recognised as the start of its Lv80 step.
- **4.0:** an Empyrean NM step with every item in hand stops sending you to farm. The card shows
  READY TO TRADE: trade the weapon and the items to the Delivery Crate in Ru'Lude Gardens (H-5), then
  the weapon to the Magian Moogle. It shows the trial number read from your weapon (e.g. Trial 1401),
  and says first if any items or the weapon need moving to your inventory.
- **3.9:** a Relic weapon traded to Switchstix waits on its next step (ready in ..., then READY: collect
  it) instead of looking like it's back at the start.
- **3.8:** each Relic Dynamis step lists the weapon you trade in with the rest (Relic Lance for Stage 1,
  Hotspur Lance for Stage 2 ...).
- **3.7:** every section can be minimized: step-card NOTES, the Lights list and gold-chest list, the
  Atma list (owned ones closed at first) and the Procs window's other elements. The "//pf ... to
  hide" lines are gone.
- **3.6:** the Aeonic card's notes are just the Attestation and Fragment.
- **3.5:** Aeonic: Geas Fete kills read from Temprix's menu, per zone and tier, with the NMs left.
- **3.4:** debug logs go in their own folder, `data/debug/`.
- **3.3:** the Lights window shows each light's cap and what it does (Amber, not Golden, is gold
  chests), with a HOW TO RAISE THEM section.
- **3.2:** one debug mode: `//pf debug on` records chat lines (with their mode), NPC menus, your menu
  choices, trades, items and key items, kills and counts to `data/debug/debug_<date>_<time>.log`.
- **3.1:** Mythic steps that need Zeni NMs show the ZNM farming path (Sanraku, tier chains, key items,
  Zeni from Soul Plates). Picker family buttons no longer show counts.
- **3.0:** the picker's columns line up: each is as wide as its widest entry on that tab, and Have is
  right-aligned (blank for steps with nothing to count, like Magian trials).
- **2.9:** clicking a key item switches NEXT to it (`NEXT: <key item>`); the separate steps list is gone.
- **2.8:** RED PROC shows the weapon skills for your target's weakness again when the chat log names it.
- **2.7:** the kill estimate line is gone; RED PROC just lists the red-proc weapon skills for the weapon
  you have equipped.
- **2.6:** ready steps first with a green READY tag; colour shows status only. Each character's window
  spots apply when you log in on it. Currency readings say how long ago in hours/days. Prime
  cards say where the ores drop. Unused code removed; minimized cards work out NM routes less
  often.
- **2.5:** RED PROC no longer says "target a RED!!! NM to see its weakness" (the Abyssite of
  Discernment shows procs).
- **2.4:** the header reads `Time: 45m` and `Loc: #1* 51y`.
- **2.3:** an open Empyrean card puts the kill estimate and KEY ITEMS behind **More info** (shown only
  in Abyssea).
- **2.2:** finished weapons are left out of the Tracking list and its count.
- **2.1:** the minimized bar is sized to its "PREMA Forge" title, so the title stays inside the frame
  (every window is now at least as wide as its title).
- **2.0:** minimized, the window is a small "PREMA Forge" bar with only **+**, with its own saved spot
  (the window opens back where it was).
- **1.9:** at-a-glance cards: weapon name first, two fixed lines when minimized (bar + short count,
  then what to do next), one card open at a time, row clicks instead of +/- buttons, no header
  count or footer.
- **1.8:** zoning is caught three ways (the game's zone-out request 0x00D, the server's 0x00B, and
  your character missing while the next zone loads), so the windows hide reliably.
- **1.7:** every window hides while zoning, as well as during cutscenes.
- **1.6:** a **Tracking** page on the menu picks which of your weapons the progress window shows.
  Finished weapons are no longer listed at the top of the progress window.
- **1.5:** the RED PROC section only shows in Abyssea zones too (or with `//pf empy on`).
- **1.4:** slim mode: a minimized card shows one line of what to do next; `//pf slim` minimizes every
  card. The wide layout is gone (cards only).
- **1.3:** each card has a summary line (weapon - step - what it takes) that stays when it's
  minimized. The picker / menu window can be dragged, and remembers where.
- **1.2:** every section of the tracker can be minimized with its own **-**. Atma, Procs and Lights
  buttons only in Abyssea zones (`//pf empy on` to show them everywhere). Finished weapons aren't
  added as in progress; a **Completed** button on the menu lists them.
- **1.1:** a **Menu** button in the tracker's header (and `//pf menu`) opens the weapon-type menu to
  switch weapons; a weapon's progress stays saved while it's unticked.
- **1.0:** every weapon type's page in the picker has a **< Main Menu** button (top right and
  beside Save) back to the weapon types.
- **0.9:** the window shows everywhere by default, not just in Abyssea; **-** in its corner minimizes
  it. Settings from earlier versions are switched to `where always` once.
- **0.8:** renamed PREMAforge (folder `addons/PREMAforge`, `//lua load PREMAforge`); copies your data
  from the old `PREMA-Forge` folder the first time. Commands and the DLL are unchanged.
- **0.7:** Currencies 2 is no longer asked for at login, on zoning or every 10 minutes: a **Check
  Currencies** button on each currency step (and `//pf currency`) asks, once per 5 minutes.
- **0.6:** Prime weapons (15). Currencies 2 is read (packet 0x118, requested with 0x115): Gallimaufry for
  Prime, Escha Beads for Aeonic, stored stones and Mweya Plasm for Ergon. New `//pf currency`.
- **0.5:** first setup searches your bags and adds any weapons it finds as in progress; the setup
  window starts on a family menu (Relic, Empyrean, Aeonic, Mythic, Ergon). New `//pf scan`.
- **0.4:** Aegis's trials filled in (4401 Gu'Dha Effigy, 4402 Overlord's Tombstone, 4403
  Goublefaupe, 4448 Animated Shield) with where each NM is and how it pops; Gjallarhorn's 3591
  confirmed as 5 Umbral Marrow.
- **0.3:** renamed PREMA-Forge (commands `//pf`, DLL `_premaforge.dll`). Relic, Mythic, Ergon and
  Aeonic weapons: forms, steps and step cards; family tabs in the picker; `//pf weapons <family|all>`.
- **0.2 (EmpyForge):** tighter margins and spacing; long text pushes its row (or widens the window)
  instead of overlapping. New `//pf spacing`.
- **0.1 (EmpyForge):** first version.

# Empyrean weapons in detail

Everything below is about the Empyrean family (the Abyssea NM tracking from EmpyBuilder).

## Items by weapon and stage

| Weapon | Type | Lv80 (x50) | Lv85 (x50) | Lv90 (x75) |
| --- | --- | --- | --- | --- |
| Verethragna | Hand-to-Hand | 2Lf. Chloris Bud (Chloris) | Ulhuadshi's Fang (Ulhuadshi) | Dragua's Scale (Dragua) |
| Redemption | Scythe | 2Lf. Chloris Bud (Chloris) | Ulhuadshi's Fang (Ulhuadshi) | Dragua's Scale (Dragua) |
| Rhongomiant | Polearm | 2Lf. Chloris Bud (Chloris) | Ulhuadshi's Fang (Ulhuadshi) | Dragua's Scale (Dragua) |
| Twashtar | Dagger | Glavoid Shell (Glavoid) | Itzpapalotl's Scale (Itzpapalotl) | Orthrus's Claw (Orthrus) |
| Ukonvasara | Great Axe | Glavoid Shell (Glavoid) | Itzpapalotl's Scale (Itzpapalotl) | Orthrus's Claw (Orthrus) |
| Almace | Sword | Helm of Briareus (Briareus) | Sobek's Skin (Sobek) | Apademak's Horn (Apademak) |
| Kannagi | Katana | Helm of Briareus (Briareus) | Sobek's Skin (Sobek) | Apademak's Horn (Apademak) |
| Caladbolg | Great Sword | Carabosse's Gem (Carabosse) | Cirein-croin's Lantern (Cirein-croin) | Isgebind's Heart (Isgebind) |
| Masamune | Great Katana | Carabosse's Gem (Carabosse) | Cirein-croin's Lantern (Cirein-croin) | Isgebind's Heart (Isgebind) |
| Armageddon | Gun | Carabosse's Gem (Carabosse) | Cirein-croin's Lantern (Cirein-croin) | Isgebind's Heart (Isgebind) |
| Farsha | Axe | Fistule Discharge (Fistule) | Bukhis's Wing (Bukhis) | Alfard's Fang (Alfard) |
| Gambanteinn | Club | Fistule Discharge (Fistule) | Bukhis's Wing (Bukhis) | Alfard's Fang (Alfard) |
| Gandiva | Bow | Fistule Discharge (Fistule) | Bukhis's Wing (Bukhis) | Alfard's Fang (Alfard) |
| Hvergelmir | Staff | Kukulkan's Fang (Kukulkan) | Sedna's Tusk (Sedna) | Azdaja's Horn (Azdaja) |

Zones: Lv80 NMs are in La Theine, Konschtat and Tahrongi; Lv85 in Attohwa (Ulhuadshi,
Itzpapalotl), Misareaux (Sobek, Cirein-croin) and Vunkerl (Sedna, Bukhis); Lv90 in Altepa
(Dragua, Orthrus), Uleguerand (Apademak, Isgebind) and Grauberg (Alfard, Azdaja).

Weapons that share an NM share one section in the window, but each weapon needs its own
50 (or 75).

## Stages: building all the way to Lv119

PREMAforge works out each weapon's stage from the highest-level copy of it in your bags:
none means you're working on Lv80, a Lv80 copy means Lv85, a Lv85 copy means Lv90, and Lv90
or higher means done. When you trade up, the window moves on to the next NM by itself and
chat says so (`Redemption is Lv80 now: next is 50 Ulhuadshi's Fang from Ulhuadshi
(Abyssea - Attohwa)`).

- `//pf stage` lists every stage of the weapons you're building, with your counts.
- `//pf stage 85 redemption` sets a stage by hand (`80`, `85`, `90` or `done`); leave the
  weapon off to set every weapon. `//pf stage auto` goes back to reading your bags. A stage
  set by hand clears itself once your bags show you're past it.
- `//pf next redemption` moves a weapon to its next stage, e.g. right after you trade.
- `//pf full` turns on the **full build** view: besides the stage you're on, the window also
  lists the NMs still ahead for each weapon, marked `LATER`, with just their item count. Handy
  for picking up Lv85/Lv90 items early. `//pf full off` goes back.
- `//pf stage twashtar` prints every stage for one weapon in chat.

### After Lv90

| Stage | Trade | Weapons |
| --- | --- | --- |
| Lv95 | 1,500 Heavy Metal | all |
| Lv99 | 60 Riftcinder | Verethragna, Almace, Farsha, Redemption, Rhongomiant, Masamune, Gandiva |
| Lv99 | 60 Riftdross | Twashtar, Caladbolg, Ukonvasara, Kannagi, Gambanteinn, Hvergelmir, Armageddon |
| Lv119 | 300 Riftborn Boulder | all |

These stages have no NM chain, so their section shows the count, a progress bar and where the
material comes from (Ambuscade and Voidwatch). The stage is read from your weapon the same way:
a Lv90 copy means Lv95, Lv95 means Lv99, Lv99 means Lv119, and a Lv119 copy means done.
The Lv95 figure is from BG Wiki; the Lv99 and Lv119 figures are from posts on the official
forums when those upgrades came out, so check them against the Magian moogle.
With `//pf where farm` or `abyssea`, the window still shows **anywhere** once every weapon you're
building is on a material stage (Heavy Metal, Riftcinder, Riftdross, Riftborn Boulder), since
those aren't farmed in Abyssea.

### Counts on your other characters

For items you can trade between your own characters, the window also shows what your other
characters hold, e.g. `+300 on Valdmule = 1,420 / 1,500`. Heavy Metal always counts; for
anything else PREMAforge checks the item itself and only counts it if it isn't Ex, so the
Rare/Ex NM drops stay per character. Each character's counts are saved when it logs in and its
bags are searched (`data/shared_counts.xml`), so log in on your mule once to add it.

The window appears in all nine Abyssea zones with Empyrean NMs.

## Pop chains

| NM | Pop | Key items (NM that drops it → what pops that NM ← where it drops) |
| --- | --- | --- |
| **Chloris** | ??? (I-8) | Torn bat wing (Treble Noctules, I-9: Bloody Fang ← Blood Bat, Exorcised Skull ← Cannered Noz ← Baleful Skull) · Gory scorpion claw (Hedetet, F-7: Venomous Scorpion Stinger ← Canyon Scorpion, Acidic Humus ← Gancanagh ← Alkaline Humus) · Veinous hecteyes eyelid (Ophanim, G-9: Bloodshot Hecteye ← Beholder, Shriveled Wing ← Halimede ← H.Q. Clionid Wing, Tarnished Pincer ← Vetehinen ← H.Q. Limule Pincer) · Mossy adamantoise shell (Chukwa, timed) |
| **Glavoid** | ??? (I-5) | Fat-lined cockatrice skin (Alectryon, H-8: Cockatrice Tailmeat ← Cluckatrice, Quivering Eft Egg ← Abas ← Eft Egg) · Luxuriant manticore mane (Muscaliet, I-6: Resilient Mane ← Hieracosphinx, Smooth Whisker ← Tefenet ← Shocking Whisker) · Sticky gnat wing (Adze, timed) · Sodden sandworm husk (Minhocao, timed) |
| **Briareus** | ??? (G-6) | Dented Gigas shield (Adamastor, C-4: Trophy Shield ← Bathyal Gigas) · Warped Gigas armband (Pantagruel, F-7: Oversized Sock ← Hadal Gigas) · Severed Gigas collar (Grandgousier, F-10: Massive Armband ← Demersal Gigas) |
| **Carabosse** | ??? (H-7) | Pellucid fly eye (La Theine Liege, I-7: Transparent Insect Wing ← Plateau Glider) · Shimmering pixie pinion (Baba Yaga, H-7: Piceous Scale ← Farfadet) |
| **Kukulkan** | ??? (H-5) | Mucid ahriman eyeball (Arimaspi, K-6: Clouded Lens ← Deep Eye) · Tattered hippogryph wing (Alkonost, H-6: Giant Bugard Tusk ← Ypotryll) · Cracked wivre horn (Keratyrannos, G-6: Armored Dragonhorn ← Mesa Wivre) |
| **Fistule** | (G-3), by Conflux #6 | No pop items. Bring the NM Guimauve (G-4, #6) next to it to make it pop |
| **Ulhuadshi** (Lv85) | ??? #3 J/K-7, Attohwa | Mucid worm segment (Pallid Percy, J-7: Blanched Silver ← Entozoon) · Shriveled hecteyes stalk (Amun, K-9, timed) |
| **Itzpapalotl** (Lv85) | ??? #7 K-10, Attohwa | Bulbous crawler cocoon (Blazing Eruca, J-10: Eruca Egg ← Ignis Eruca) · Venomous wamoura feeler (Granite Borer, K-10: Withered Cocoon ← Gullycampa) · Distended chigoe abdomen (Tunga, K-9/10, timed) |
| **Sobek** (Lv85) | ??? #7 J-11, Misareaux | Bloodstained bugard fang (Minax Bugard, K-10: Bewitching Tusk ← Abyssobugard) · Gnarled lizard nail (Sirrush, I-11: Molt Scraps ← Dusk Lizard) · Molted peiste skin (Gukumatz, J-11, timed) |
| **Cirein-croin** (Lv85) | ??? #3 J/K-7, Misareaux | Glistening orobon liver (Cep-Kamuy, F-5: Orobon Cheekmeat ← Ancient Orobon) · Doffed poroggo hat (Heqet, I-6, timed) |
| **Sedna** (Lv85) | ??? #3 K-6, Vunkerl | Glossy sea monk sucker (Iku-Turso, J-7: Moonbeam Clam ← Jasconius) · Shimmering pugil scale (Hrosshvalur, J/K-6, timed) |
| **Bukhis** (Lv85) | ??? #4 G-10, Vunkerl | Ingrown taurus nail (Khalkotaur, H-10: Gnarled Taurus Horn ← Aestutaur) · Ossified gargouille hand (Quasimodo, G-11: Gargouille Stone ← Gruesome Gargouille) · Imbrued vampyr fang (Lord Varney, G/H-10, timed) |
| **Dragua** (Lv90) | ??? #4 G-9, Altepa | Bloodied dragon ear (Hazhdiha, G/H-9/10, timed) |
| **Orthrus** (Lv90) | ??? #7 F-7, Altepa | Steaming cerberus tongue (Amarok, G-5: Sharabha Hide ← Sharabha ← Sand-caked Fang ← Dune Manticore; H.Q. Dhalmel Hide ← Camelopardalis; Tiger King Hide ← Ansherekh, timed) |
| **Apademak** (Lv90) | ??? #7 F-6, Uleguerand | Torn khimaira wing (Dhorme Khimaira, G-7: Snow God Core ← Upas-Kamuy ← Gelid Arm ← Snowflake; Sisyphus Fragment ← Sisyphus, free spawn among Verglas Golems; H.Q. Marid Hide ← Olyphant) |
| **Isgebind** (Lv90) | ??? #6 I-5, Uleguerand | Begrimed dragon hide (Kur, I/J-5, free spawn among Adasaurus) |
| **Alfard** (Lv90) | ??? #8 J-8, Grauberg | Venomous hydra fang (Ningishzida, I-7/8: Minaruja Skull ← Minaruja ← Pursuer's Wing ← Faunus Wyvern; Jaculus Wing ← Jaculus, timed; H.Q. Wivre Hide ← Glade Wivre) |
| **Azdaja** (Lv90) | ??? #7 C-8, Grauberg | Vacant bugard eye (Deelgeed, F-9, timed) |

## Chains, conflux and tags

**Farming flow.** Each key item's chain is laid out as steps in the order you do them. Every
step reads *what to kill or pop* `>` *what it gives you* `->` *the NM that item pops*, so the
item from one step feeds straight into the next NM, ending with the key item `-> Chloris`.

- **Kill** a regular mob, **Pop** an NM with items you trade, **Camp** a timed NM.
- The deepest sub-chain comes first (Gully Clionid → Halimede → Ophanim), so each item sits
  right above the NM it's for.
- `>>` marks the step to do **next**: an NM you can pop right now, otherwise the first thing
  left to farm (or an item to move into your inventory).
- With **compact** on, a step you already have hides the steps under it, and an owned key
  item shrinks to one line.

`//pf chain` prints the same steps in chat.

**Where to go.** Every step has a *where* column with the nearest Veridical Conflux and the
map square, e.g. `#4 F-7` (Conflux #4, square F-7). For an NM that's where its pop ??? is. Each
NM's header shows the same for the big NM's ??? (`??? #2 I-8`). Where no spot is known for a
regular mob (a few in Uleguerand), the column shows where the NM its item pops is, marked `~`
(`~#7 G-5`), since that's where you'll take the item.

**Where you are.** While you're in La Theine, Konschtat or Tahrongi, the top of the window
says which Veridical Conflux you're nearest and how far it is (`You are nearest Conflux #2
(38 yalms)`). Every step and NM by that conflux turns green and gets a `*` (`#2*`), so you can
see at a glance what to do from where you're standing. It's re-checked every **3 seconds**
(`//pf near <seconds>`, `//pf near off`); `//pf near` on its own says it in chat.
Conflux positions come from the [SuperWarp](https://github.com/AkadenTK/superwarp) addon by
Akaden (BSD licence).

| Zone | Conflux | What's near it |
| --- | --- | --- |
| Tahrongi | #1 | Halimede, Vetehinen |
| Tahrongi | #2 | Chloris, Treble Noctules, Blood Bat, Gancanagh, Ophanim, Beholder, Abas |
| Tahrongi | #4 | Cannered Noz, Hedetet, Canyon Scorpion, Alectryon, Cluckatrice |
| Tahrongi | #6 | Chukwa, Tefenet, Adze |
| Tahrongi | #7 | Muscaliet, Hieracosphinx, Minhocao |
| Tahrongi | #8 | Glavoid |
| La Theine | #1 | Adamastor, Bathyal Gigas |
| La Theine | #2 | Pantagruel, Hadal Gigas, Grandgousier, Demersal Gigas |
| La Theine | #4 | Briareus, Carabosse, La Theine Liege, Plateau Glider, Baba Yaga, Farfadet |
| Konschtat | #5 | Alkonost, Ypotryll, Keratyrannos, Mesa Wivre |
| Konschtat | #6 | Fistule, Guimauve |
| Konschtat | #7 | Arimaspi, Deep Eye |
| Konschtat | #8 | Kukulkan |

**Item count** (`13 / 50`): every bag is counted; `(9 in inv)` appears when some are elsewhere. A
count is only announced (and counted as a drop for the kill log) once two searches a second
apart agree, so an item caught mid-move between bags can't show up as a "ghost" extra.
Yellow while you're collecting, green at 50. Chat says when the count goes up and when you
reach 50.

With no weapon picked, the window lists all 14 weapons with their Lv80 item and your count.

| Tag | Means |
| --- | --- |
| `OWNED` / `HAVE` (green) | You have it (items: in your inventory, ready to trade) |
| `IN SACK` etc. (yellow) | You have it, but in another bag; move it to your inventory to trade it |
| `POP IT` (blue) | You're missing this, but you hold everything to pop the NM that drops it |
| `NEED` | Missing; you need the steps above it first |
| `FARM` | Missing; kill the mob on that step (most also come from Gold Sturdy Pyxis) |
| `?name` | The addon couldn't find this name in the game's item list |

## Red proc alerts

In Abyssea, key items dropped by NMs aren't guaranteed. A **red proc** (an elemental weapon
skill that matches the NM's weakness) guarantees the pop key item to whoever claimed the NM.
Every key item in these chains comes from an NM, so each carries `RED!!!` until you own it.
When you **target** that NM, the tag flashes and reads `RED!!! proc it`. Ordinary pop items
(fangs, shields, scales...) need no red proc. `//pf red off` turns the alerts off.

## Abyssea time

The header shows how long your visitant status has left (`Time: 47m`), followed by the nearest
Veridical Conflux (`Loc: #1* 51y`: its number, `*` for the one you're at, and how far in yalms): green, then yellow at
10 minutes and red at 5.

**Leaving with under 5 minutes left means waiting an hour to get back in**, so:

- At **10 minutes** you get an alert to leave (or extend your time) within the next 5 minutes,
  and the header counts down to the cut-off: `Time: 8m (leave in 3m)`.
- At **5 minutes** a second alert warns that leaving now means the 1-hour wait, and the header
  shows `Time: 4m (1h lockout)`.

Each alert fires once; if you extend your time back above the mark, it can fire again later. The game prints *Your visitant status will
wear off in 25 minutes.* now and then; each of those lines sets the clock, and it counts down
in between, so it appears after the first such line of a visit. `//pf time 45` sets it by
hand, `//pf time` says it in chat, `//pf time clear` hides it. It clears when you leave
Abyssea.

## Lights window

The lights window is **off by default**. `//pf lights` turns it on (it only appears while you're in Abyssea), and `//pf lights off` turns it off again. It
tallies the lights you gain this visit, from lines like *Valdimar's body emits a strong golden
light!*: how many faint, mild and strong for each colour. When a Conflux Surveyor reports your
exact lights (*Visitant Light Intensity Pearlescent: 120 / ...*), it shows those numbers and
counts the gains since, as `120 / 230` against each light's cap (green at the cap).

| Light | Does | Cap | How to raise it |
| --- | --- | --- | --- |
| Pearlescent | More chests of every kind | 230 | Kill with a melee hit, job ability, avatar or DoT |
| Azure | More and better blue chests | 255 | Kill with magic |
| Ruby | More and better red chests | 255 | Kill with a melee weapon skill |
| Amber | More and better gold chests | 255 | Kill with a magical weapon skill |
| Golden | More EXP from kills | 200 | Red chests (a stronger effect) |
| Silvery | More cruor from kills | 200 | Red chests (a stronger effect) |
| Ebon | Boosts every light (exact effect unknown) | 200 | Red chests (a stronger effect), or kill NMs |

Any light can also come from a red chest (Red Sturdy Pyxis). The window shows what each light
does and its cap; click **HOW TO RAISE THEM** for the last column. It also lists
which of your still-needed pop items and key items a gold chest in this zone can give (Amber
light raises gold chests):
any of them in the first six zones, and the specific key items the maps list in Uleguerand,
Altepa and Grauberg. Drag it anywhere; the spot is saved. Lights reset when you leave Abyssea.

## Atma window

The Atma window is **off by default**. Click the **Atma** button at the top right of the main
window's header (green while the Atma window is on), or use `//pf atma`, to turn it on. It shows while you're in
one of the nine Abyssea zones (or the Empyreal Paradox). It lists every NM in that zone that
drops an Atma and whether you have it, from your key items:

```
ATMA  Tahrongi   6/10 owned
target: Chloris  MISSING Atma of the Harvester

[ ] Chloris               the Harvester           your chain
[ ] Chukwa                the Adamantine          your chain
[ ] Iratham               the Cosmos
[x] Glavoid               Dunes
...
```

- Missing Atmas come first, with NMs from the chains you're building at the top
  (`your chain`).
- **Target alert:** target an NM whose Atma you don't have and you get an alert (sound and
  on-screen text) plus a chat line, e.g. `Chloris drops Atma of the Harvester, which you
  don't have`. It won't repeat for the same NM within 5 minutes, and it works whether or not
  the window is open. `//pf alert atma off` turns it off.
- When you get an Atma that character has never had before, chat says so, once. Each
  character's Atmas are remembered in its save file, so reloading or logging in doesn't list
  them again.
- Drag the window anywhere; the spot is saved.

**Abyssites.** Under the Atmas, an **ABYSSITES** section (minimizable, with `0/3 owned`) lists the
Abyssites that monsters in this zone drop, missing ones first: its name, what it does, and the
monsters that drop it. Targeting one of those monsters shows `MISSING Viridian Abyssite of Merit`
at the top of the section (it stays there when the Atma list is folded), with the same alert and chat line as a missing Atma. Abyssites from quests,
mission objectives or the Cruor Prospector aren't drops, so they're not listed.

| Zone | Abyssite (monsters) |
| --- | --- |
| Konschtat | Azure: Celerity (Tonberry Bedeviler, Cryptonberry Occultist), Lenity (Ephemeral Limule, Pavan), the Reaper (Fear Gorta) |
| Tahrongi | Viridian: Avarice (Ephemeral Clionid, Manananggal, Quetzalli), Destiny (Cuelebre, Ephemeral Limule, Manananggal), Merit (Bhumi, Manananggal, Mictlantecuhtli) |
| La Theine | Scarlet: Lenity (Mangy-tailed Marvin), Perspicacity (Chasmic Hornet), Sojourn (Ovni) |
| Attohwa | Jade: Expertise (Wherwetrice), Merit (Warbler), Sojourn (Mielikki) |
| Misareaux | Sapphire: Fortune (Npfundlwa), Furtherance (Flame Skimmer), Lenity (Tuskertrap) |
| Vunkerl | Crimson: Acumen (Armillaria), Confluence (Pascerpot), Destiny (Iktomi) |
| Altepa | Emerald: Acumen (Koios), Fortune (Long-Barreled Chariot), Sojourn (Waugyl) |
| Uleguerand | Vermillion: Guerdon (Veri Selen), Kismet (Impervious Chariot), Perspicacity (Chione) |
| Grauberg | Indigo: Merit (Xibalba), Sojourn (Assailer Chariot), the Reaper (Gamayun) |

It covers the 99 NM Atmas from BG Wiki's Atma list plus Shinryu's. Synthetic Atmas (bought
from an Atma Fabricant or earned from quests and missions) aren't monster drops, so they're
not listed. If an Atma's name doesn't match the game's key item list, it shows `[?]`, and
`//pf atma` lists those names so they can be fixed.


## Procs window

The **Procs** button sits just left of the Atma button in the main window's header (green while
the window is on). Click it, or use `//pf procs`, to pop out a window listing the weapon skills
that red proc in Abyssea, by element:

| Element | Weapon skills |
| --- | --- |
| Fire | Red Lotus Blade (Sword) |
| Ice | Freezebite (Great Sword) |
| Wind | Cyclone (Dagger), Tachi: Jinpu (Great Katana) |
| Earth | Earth Crusher (Staff) |
| Lightning | Raiden Thrust (Polearm) |
| Light | Seraph Blade (Sword), Seraph Strike (Club), Tachi: Koki (Great Katana), Sunburst (Staff) |
| Dark | Shadow of Death (Scythe), Energy Drain (Dagger), Blade: Ei (Katana) |

Weapon skills you can use with the weapon you're holding are ticked `[x]`. When the log has said
what your target is weak to, that element is marked `> ... <- your target`, and a landed proc
shows too. The window works anywhere (not just Abyssea), can be dragged, and remembers where you
put it. Off by default.

## RoE Quests 4: Peculiar Foes

`//pf roe4` (or `//pf roe`), or the **ROE** button in the tracker's header (there while a Prime
weapon is on your list), opens a window with the 15 Peculiar Foes objectives (Records of
Eminence > Other > RoE Quests 4), five to a page. It starts to the right of the main window. Click
**<** / **>** in its header to go between pages (it wraps round), **x** to close it. `//pf roe4
next`, `prev` or a page number (`//pf roe4 2`) do the same from chat. Each foe shows as:

```
[ ] Peculiar Foes I - Awoken Hildesvini
    Wajaom Woodlands (H-13)
    Unity 135 tele to Wajaom Woodlands
```

with a dim line under it for the fallback where there is one (no Unity warp, no Ingress #9 yet).
The one in the zone you're in is marked `> ... you are here`.

**Done this month.** When you kill one with its objective set, the game prints *You have completed
the following Records of Eminence objective: Peculiar Foes IX (M).* PREMAforge reads that line,
ticks the foe (`[x] Peculiar Foes IX - Awoken Dendainsonne  done Dec 06`, folded to one line), counts
it in the header (`3/15 done`), and chat names the next one not done with its route. When the 15th
is ticked the window closes itself and chat says so; `//pf roe4` opens it again. It's saved per
character.

**The monthly reset.** The objectives reset with the monthly version update (around the 10th, a
different day each month), not on a calendar date. The game sends which objectives you've completed
when you log in (packet 0x112) and which you have set (0x111), but it only knows them by number.
PREMAforge learns each foe's number the first time you complete it after this version (it drops out
of your set objectives at that moment) and keeps them in `data/settings.xml`. From then on the
game's data ticks and unticks that foe, so after the version update it shows as not done by
itself, and setting the objective again unticks it too. Until a foe's number is learned, its tick
lapses after 31 days, and `//pf roe4 reset` clears them all; `//pf roe4 done IX` / `//pf roe4 undo IX` set one by hand (a plain number works too: `//pf roe4 done 9`).

The window can be dragged and remembers where; the page is saved too. Set each objective (RoE >
Other > Quests 4) before you pop the foe; they're unlocked at Elijah in Upper Jeuno as you clear
the Voracious Resurgence missions in the table.

| # | Foe | Where | Quickest way (BG Wiki) | Unlocked by TVR |
| --- | --- | --- | --- | --- |
| I | Awoken Hildesvini | Wajaom Woodlands (H-13) | Unity 135 tele to Wajaom Woodlands | 4-4 |
| II | Awoken Mokkuralfi | Mount Zhayolm (I-10) | Voidwatch tele to Mount Zhayolm | 4-4 |
| III | Awoken Vampyr Jarl | Caedarva Mire, Hediva Isle (I-6) | Unity 135 tele to Caedarva Mire. No Unity warp: Nyzul Isle Staging Point, NE teleporter (H-8), East teleporter, exit to Caedarva Mire | 4-4 |
| IV | Awoken Gorgimera | Beaucedine Glacier (K-6) | HP Fei'Yin, cast Escape (or Unity 128 tele to Fei'Yin and run back) | 5-5 |
| V | Awoken Ariri Samariri | Palborough Mines map 3 (G-10) | HP #1 Palborough Mines | 5-5 |
| VI | Awoken Hrungnir | Aydeewa Subterrane map 2 (E-7) | Survival Guide to Aydeewa Subterrane | 6-3 |
| VII | Awoken Morbol Emperor | Arrapago Reef map 3 (H-6) | Survival Guide to Caedarva Mire, run east into Arrapago Reef | 6-3 |
| VIII | Awoken Stoorworm | Reisenjima, Ethereal Ingress #9 | Dimensional Ring to Reisenjima, Ingress #9. No #9 yet: Ingress #5, walk south in the river along column J to the "???" Ingress | 7-4 |
| IX | Awoken Dendainsonne | Western Altepa Desert (I-6) | Unity 125 tele to W. Altepa, footprints NW of zone-in | 7-4 |
| X | Awoken Freke | Batallia Downs (J-7) | HP #1 Upper Jeuno, zone into Batallia; on the road toward the middle of J-7 | 8-3 |
| XI | Awoken Tanngrisnir | Qufim Island (G-8) | HP Qufim Island | 8-3 |
| XII | Awoken Nihhus | Kamihr Drifts (F-8) | HP Ra'Kaznar Inner Court, cast Escape (or waypoint to Outer Ra'Kaznar, out the door) | 9-4 |
| XIII | Awoken Hakenmann | Rala Waterways (N-5) | HP #1 Eastern Adoulin, enter Rala Waterways at (F-7) | 9-4 |
| XIV | Awoken Andhrimnir | Newton Movalpolos (L-9) | HP #1 Newton Movalpolos | 10-6 |
| XV | Awoken Angantyr, Hjorvarth, Hrani | Xarcabard (D-8) | HP Castle Zvahl Keep, cast Escape (or Survival Guide to Zvahl Baileys and run back). All three must die; then see Elijah for the items | 10-6 |

Each gives 500 Sparks, 10,000 EXP, 30,000 CP and a Silver Voucher, once per month. Routes and
unlock missions from BG Wiki's Records of Eminence and Elijah pages.

## Marks: how far and which way

Stand at a ??? and type `//pf mark`. It saves that spot for the NM the NEXT step is about
(or name it: `//pf mark gancanagh`; any NM or mob in your chains in this zone works). From
then on that step shows the distance and direction from where you are, e.g. `140y NE`, in
both layouts, and the NEXT box says `??? is 140y NE`. When you're near an unmarked ???, the
NEXT box reminds you to mark it. `//pf mark list` lists your marks, `//pf mark clear
<name>` removes one. Marks are shared by all your characters (`data/marks.xml`).

## Alerts

A sound and a big line of text at the top of the screen for:

| Alert | When | Sound |
| --- | --- | --- |
| `atma` | you target an NM whose Atma you don't have | chime |
| `soon` | a timed NM's respawn window opens in about a minute | chime |
| `respawn` | a timed NM's respawn window opens | chime |
| `up` | a timed NM's window has passed: it should be up (**off** by default) | chime |
| `weakness` | the log names your target's weakness (with the weapon skill to use) | chime |
| `redproc` | a red proc lands | success |
| `goal` | you reach 50 / 75 of an item | success |
| `time` | under 10 minutes (leave within 5) and under 5 minutes (1-hour lockout if you leave) | alert |

`//pf alert` lists them, `//pf alert respawn off` turns one off, `//pf alert test` plays
one. `//pf sound off` keeps the text but drops the sound; `//pf flash off` keeps the sound
but drops the text. The sounds are in the addon's `sounds` folder; swap in your own `.wav`
files with the same names if you like.

## Respawn timers

Chukwa, Adze and Minhocao respawn **10-15 minutes** after they die, and Fistule **15-20
minutes**. PREMAforge sees the kill from the game's own defeat message (with the chat line
*... defeats Chukwa.* / *Chukwa falls to the ground.* as a backup) and counts down:

- **Steps:** a timed NM's line shows `respawn 6-11m` while it can't be up yet, `may be up
  (<4m)` once its window opens, and `should be up` after. Before you've seen it die, the line
  shows `10-15m respawn` as a reminder.
- **NEXT box:** says `respawns in 6-11 min (died 00:31)`, `respawn window open` or `should be
  up now`.
- **Next step:** while a timed NM can't have respawned yet, the NEXT step moves on to
  something else you can do in the meantime, and comes back to it when nothing else is left.
- **Chat:** `Chukwa down: respawns in 10-15 min (about 00:41-00:46)`.
- **Alerts:** a heads-up about a minute before the window opens (`soon`), another when it
  opens (`respawn`), and, if you turn it on with `//pf alert up on`, one when the window has
  passed and it should be up.

If someone else kills it out of your sight, start the timer yourself:
`//pf timer chukwa`, or `//pf timer chukwa 4` if it died 4 minutes ago. `//pf timer`
lists the running timers and `//pf timer clear` clears them. Timers are kept until you reload the addon.

## Kill log

Every kill of a stage NM (Chloris, Glavoid, Ulhuadshi, Dragua...) is counted for that
character, along with how many of its item turned up in your bags within 3 minutes of a kill.
`//pf kills` lists kills, drops and drops per kill for each NM; `//pf kills reset` clears the
log, `//pf kills reset chloris` clears one NM. (The window no longer shows a kill estimate.)

## Red proc helper

A **RED PROC** section at the bottom of the window shows while any NM you're working on still has
a key item left to get.

- **Weakness known** (with the **Abyssite of Discernment**, the chat log names it when you use a
  wrong elemental weapon skill): `weak to Wind: Cyclone (Dagger), Tachi: Jinpu (Great Katana)`, then
  `use now: Cyclone` if your weapon has one, or `not on this weapon; swap to Dagger, Great Katana`.
  After the proc lands: `Red proc landed: the key item will drop`.
- **Otherwise:** just the red-proc weapon skills your equipped weapon can do, e.g.
  `yours now: Cyclone (Wind), Energy Drain (Dark)` (or that it has none).
- **No Abyssite of Discernment:** without it the log never names a weakness, so the section says
  so and where it comes from (the quest Emissaries of God, Heroes of Abyssea).

The 13 weapon skills that can red proc in Abyssea:

| Element | Weapon skills |
| --- | --- |
| Fire | Red Lotus Blade (Sword) |
| Ice | Freezebite (Great Sword) |
| Wind | Cyclone (Dagger), Tachi: Jinpu (Great Katana) |
| Earth | Earth Crusher (Staff) |
| Lightning | Raiden Thrust (Polearm) |
| Light | Seraph Blade (Sword), Seraph Strike (Club), Tachi: Koki (Great Katana), Sunburst (Staff) |
| Dark | Shadow of Death (Scythe), Energy Drain (Dagger), Blade: Ei (Katana) |

No weapon skill red procs Water. What a fiend is weak to is remembered per mob until it dies,
you zone, or 10 minutes pass (weaknesses can change when an NM respawns). `//pf red off`
hides the section along with the `RED!!!` tags.

## Searching

Every bag (inventory, satchel, sack, case, wardrobes, safe, storage, locker) and your key items
are searched right away whenever an item or key item changes or you zone, plus a full search
every **60 seconds** (`//pf every <seconds>`, `0` = changes only), plus `//pf refresh`.

## Commands

`//pf`, `//premaforge` or `//prema`. `//pf help` lists them by topic, `//pf help <topic>` explains
one topic (`weapons`, `window`, `tracking`, `alerts`, `general`), and `//pf help all` shows
everything. Any toggle works with `on`, `off`, or nothing to flip it. A setting command with
nothing after it (`size`, `width`, `pos`, `goal`, `every`, `where`) says its current value. A
mistyped command suggests the ones it might be (`//pf tim` → `timer, time`).

### Weapons and stages

| Command | Does |
| --- | --- |
| `pick` | Open the weapon picker window |
| `scan` | Search your bags for weapons and add them as in progress |
| `menu` | The weapon-type menu, to switch weapons (same as **Menu** in the header) |
| `empy [on\|off]` | Show the Atma, Procs and Lights buttons and RED PROC outside Abyssea too (off: only in Abyssea zones) |
| `currency` | The last Currencies 2 reading (Gallimaufry, Escha Beads...), and ask the game again (once per 5 minutes, same as the button) |
| `add <name\|type>` | Add a weapon: `add Rhongomiant`, `add polearm`, or just `//pf polearm` |
| `remove <name\|type\|all>` | Take one weapon off the list, or all of them |
| `weapons [family\|all]` | Your weapons with step and count; a family, or all 83 |
| `stage [step\|done\|auto] [weapon]` | Alone: every stage of your weapons. With a level: set it by hand (`auto` = from your bags) |
| `next [weapon]` | Move a weapon (or all) to its next stage |
| `full [on\|off]` | Also show the later stages' NMs, marked `LATER` |
| `chain` | Your NMs' pop chains and status in chat |

### The window

| Command | Does |
| --- | --- |
| `show` / `hide` / `toggle` | Turn the window on or off |
| `min` | Minimize to the header (or click **-** in the header) |
| `lock` / `unlock` | Stop the windows being dragged, or allow it again (clicks and buttons still work) |
| `slim` | Minimize every card (each shows its top row and one line of what to do next) |
| `where [always\|farm\|abyssea]` | Everywhere (default), only the Empyrean NM zones, or any Abyssea zone |
| `zone [on\|off]` | Only the NMs for the zone you're in |
| `compact [on\|off]` | Hide what's under a step you already have |
| `red [on\|off]` | `RED!!!` tags on key items that need a red proc |
| `width <pixels>` | Width of the window (default 360) |
| `spacing <16-24>` | Pixels per line of text (default 17) |
| `scale [ui\|one\|<n>]` | Window size: like the game's windows (default), 1:1 pixels, or a number |
| `pos <x> <y>` | Window position (or drag it) |
| `ui [text\|nui]` | nui's status / plain text boxes / back to the game's windows |
| `size <n>` | Text size of the plain text boxes |
| `lights [on\|off]` | The lights window (off by default); the **Lights** button in the header does the same |
| `atma [on\|off]` | The Atma window (off by default); the **Atma** button in the header does the same |
| `procs [on\|off]` | The red proc weapon skill window (off by default); the **Procs** button in the header does the same |
| `roe4 [on\|off\|next\|prev\|<page>]` | The RoE Quests 4 window: the Peculiar Foes, five to a page, and how to get to each |
| `roe4 done\|undo <1-15\|I-XV>` / `roe4 reset` | Tick a Peculiar Foe done or not by hand / clear them all (after the monthly update) |

### Timers and tracking

| Command | Does |
| --- | --- |
| `timer` | Respawn timers that are running |
| `timer <nm> [min ago]` / `timer clear` | Start a timer for a kill you didn't see (`timer chukwa 4`) / clear them |
| `kills` / `kills reset [nm]` | Kills and drops per NM (used for the estimate) / clear the log |
| `time [minutes\|clear]` | Abyssea time: say it, set it, or clear it |
| `mark [nm]` / `mark list` / `mark clear <nm>` | Save a ??? spot for distance and direction |
| `near [on\|off\|<seconds>]` | Nearest conflux; alone, says it in chat |

### Alerts

| Command | Does |
| --- | --- |
| `alert` | List the alerts and whether each is on |
| `alert <kind> [on\|off]` / `alert test` | Turn one on or off / try one |
| `sound [on\|off]` / `flash [on\|off]` | Alert sounds / big on-screen text |
| `announce [on\|off]` | Chat lines for new key items, counts and reaching your goal |

### General

| Command | Does |
| --- | --- |
| `status` | Every setting at a glance |
| `refresh` | Search bags and key items now |
| `every <seconds>` | How often to search (default 60; `0` = only on changes) |
| `goal <n>` | Items needed for every stage; `goal 0` goes back to the real amounts |
| `about` | Show the loading lines again |
| `reload` | Reload the addon (same as `//lua reload PREMAforge`) |
| `debug [on\|off]` | Record everything to a new `data/debug/debug_<date>_<time>.log`: every chat line with its mode (NPC dialog, trial progress), each NPC menu that opens, your menu choices, trades, items and key items gained or lost, and kill / count notes. Chat shows only kills of tracked NMs and count changes. It only records; nothing is sent or chosen for you |

Older names still work: `weapon` (= `add`), `clear` (= `remove all`), `path` (= `stage`),
`list` (= `chain`), `killed` (= `timer`).

Display settings are in `addons/PREMAforge/data/settings.xml`; each
character's weapon list is in `addons/PREMAforge/data/<CharacterName>.xml`.

## Notes

- Every chain is checked against Arciel Spira's Abyssea zone maps (wilddragonchase.com) as well
  as BG Wiki. The maps also gave Uleguerand's conflux numbers, the spots of the Tahrongi
  regular mobs, Fistule's real trigger (Guimauve), and the NMs that spawn among regular mobs:
  Sisyphus (Verglas Golems), Kur (Adasaurus), Jaculus (Putrid Peapuk), Deelgeed (Deimobugard)
  and Ansherekh (Manigordo).
- Timed Lv85/Lv90 NMs (Tunga, Amun, Gukumatz, Heqet, Hrosshvalur, Lord Varney, Hazhdiha,
  Ansherekh, Jaculus, Deelgeed) get the same 10-15 minute respawn timers as Chukwa.

- Items and key items are matched by name against Windower's resources (short and long
  names). The weapons' own forms are item ids, read from the same resources. Any name that isn't found is listed in chat on load.
- The addon can't see an NM's weakness; use your Abyssite of Discernment for the element.

## Credits

- Drawing: [nui](https://github.com/jintawk/nui) by jintawk (BSD 3-Clause, see `plugin/NUI-LICENSE`).
  The art it draws is read from your own game install; none of it ships with the addon.
- Conflux positions from [SuperWarp](https://github.com/AkadenTK/superwarp) by Akaden (BSD licence).
- Chains checked against BG Wiki and Arciel Spira's Abyssea maps. Relic, Mythic, Ergon and Aeonic steps from BG Wiki's Ultimate Weapons pages and the FFXI wiki's Mythic tables.

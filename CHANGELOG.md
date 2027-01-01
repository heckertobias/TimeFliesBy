# Changelog

## [1.6.0] - 2027-01-01
- add statistics window: open it with `/tfb stats` or a right-click on the minimap icon
  - Overview: total time played, time per expansion (per patch on Forever), most played characters and classes
  - Characters and Classes: ranked by time played, for all time or a single expansion; click a class to see its characters, click a character to see its levels
  - Levels: how long each level took, with the average, fastest and slowest one. Levels that were not recorded individually share their time evenly and are shown in grey
  - History: time played per week, recorded since 1.5.5
- class and level of a character are known after its next login with 1.5.5 or later

## [1.5.5] - 2026-12-31
- fix playtime totals across characters missing the last session of every character you are not currently playing; the playtime is now also saved on logout
- record class and level per character and the time played per day, as groundwork for a statistics window; nothing is displayed yet. Each character's class and level are known after its next login

## [1.5.4] - 2026-12-31
- record the played time at which a character reaches each level, as groundwork for showing how long a level took; nothing is displayed yet. Levels completed before this update cannot be recovered

## [1.5.3] - 2026-11-29
- reputation gains for several factions at once (e.g. all Alliance factions) now show the faction with the biggest gain on the bar, instead of whichever one was reported last

## [1.5.2] - 2026-11-28
- Forever: fix a Lua error ("attempt to perform string conversion on a secret string value") on skill-ups in combat; the game hides the skill-up chat message there, so the addon now reads the new rank from the skill window instead
- weapon skill-ups in combat show up on the bar again
- retail is unchanged

## [1.5.1] - 2026-11-21
- Forever: fix characters being counted twice after Forever switched from realms to surnames. Characters are now stored as "Name Surname", and the old "Name-Realm" record is merged into it on the character's next login
- Forever: fix "Time played in Forever Patch 1.60" only counting the time since that switch
- retail is unchanged

## [1.5.0] - 2026-10-16
- add quest XP to the XP bar: shows how much XP the quests in your log will give once turned in, split into quests ready to turn in and quests still in progress
- the bar shows them as two golden segments starting at your current XP, behind the rested XP segment
- the text shows them on their own line ("Quests: +1800 (6%) | +1200 (4%)"); "Next Level in" moves to the third line while it is shown
- bonus objectives and world quests are not counted, since they reward without a turn-in
- add settings under /tfb > Bar Content: "Show Quest XP" (disabled by default), each of the two quest groups on its own, and whether to show bar and text, bar only or text only
- the rested XP segment is no longer dimmed by the bar background

## [1.4.0] - 2026-10-10
- add support for World of Warcraft: Forever (interface 16001); playtime is tracked per content patch (e.g. "Forever Patch 1.60") since Forever has no expansions
- Forever: weapon skills (incl. Defense and Feral Combat) show up on the bar in their own color, and profession progress uses the real skill cap from the skill window
- Forever: renown, paragon, journey and housing features are hidden, since they do not exist there
- add settings page /tfb > Bar Content: choose which sources may take over the bar (reputation, professions, weapon skills, housing, journey) and how long a gain stays visible (5-300 s, default 60 s)
- progress gains can now also replace the XP bar while leveling (can be turned off, with its own duration)
- every source can override both durations individually
- add minimap icon: left click opens the settings, tooltip shows playtime; can be hidden under /tfb
- "Track Journey Progress" moved from the main settings page to Bar Content

## [1.3.3] - 2026-09-16
- fix the bar showing the previous renown level after a level-up (e.g. "Renown 17" although level 18 was just reached); the game reports the new reputation value before the new level, and the follow-up update that only changed the level was ignored. The bar now also refreshes when only the level or rank changes

## [1.3.2] - 2026-09-14
- fix friendship factions at their highest rank (e.g. Captain Tokka, new in patch 12.1.0) showing nonsense progress like "9000 / 1 (900000%)" on every reputation update; the game stops reporting a next threshold at max rank, which the addon mistook for a one-point bar
- factions at max standing no longer take the bar over at all: reputation gains that cannot advance any further leave the playtime display untouched instead of showing a full bar for 60 seconds

## [1.3.1] - 2026-08-30
- fix Blizzard's top center widgets (battleground objectives, capture bars) overlapping the bar when the "Top" position preset is used; they are now pushed down below the bar and its text lines, and move back up automatically when the bar is hidden or positioned elsewhere

## [1.3.0] - 2026-08-30
- add Journey progress to the bar: Journey tracks from the Adventure Guide (Delves: Season N, Preyhunter's Journey) now show up like reputation, skill and housing gains. They live outside the reputation panel and were never picked up before
- Journey tracks are detected generically, so future seasons and new Journeys work without an addon update
- add setting under /tfb: "Track Journey Progress" (enabled by default)

## [1.2.0] - 2026-08-17
- add birthday jingle: plays a short chiptune "Happy Birthday" tune whenever a character completes another full day of total time played (every 24 hours)
- the jingle works in every bar mode, including while leveling
- add settings under /tfb > Birthday Jingle:
  - enable/disable the jingle (disabled by default)
  - sound channel: Master, Sound Effects, Music, Ambience or Dialog
  - play in competitive content (dungeons, raids, battlegrounds, arenas, delves); when disabled the milestone is skipped rather than played back later
  - test button to preview the sound without waiting for a milestone
- fix playtime not advancing for the rest of the session on a newly created character, which also froze the playtime bar
- note: World of Warcraft only indexes sound files when the client starts, so the jingle stays silent until the game has been fully restarted once after this update

## [1.1.3] - 2026-08-13
- fix login crash ("attempt to call a nil value" in IsMaxLevel) that prevented the bar and the paragon list from initializing; the Blizzard helpers IsPlayerAtEffectiveMaxLevel and IsLevelAtEffectiveMaxLevel were removed in patch 12.1.0
- update interface version for game patch 12.1.0

## [1.1.2] - 2026-06-28
- fix integer-overflow error ("attempting to store nan") and disappearing bar when a faction reached max standing (Exalted); now shows a full "Name - Exalted" bar instead
- update interface version for game patch 12.0.7

## [1.1.1] - 2026-06-28
- fix "Next Level in" estimate: now uses remaining XP (not a full level) and a rolling 15-min XP rate that survives level-ups instead of resetting

## [1.1.0] - 2026-04-10
- add Paragon Rewards list: shows factions with a pending paragon reward box
- list is only visible when rewards are available, hidden otherwise
- list is draggable and freely positionable on screen
- add settings under /tfb > Paragon Rewards:
  - enable/disable the list entirely
  - grow direction: list grows down (header top) or up (anchor bottom, header top)
  - text alignment: left or right
  - faction color or white for faction names
  - show/hide background
  - hide in competitive content (dungeons, raids, battlegrounds, arenas, delves)
  - lock position to prevent accidental dragging
  - test mode: shows placeholder entries for positioning

## [1.0.0] - 2026-03-06
- add Blizzard AddOn Options Panel (accessible via /tfb or ESC > Options > AddOns)
- add bar position presets: Top of Screen, Bottom of Screen, Below Chat Window, Free Position
- add free positioning mode with drag & drop support and lock option
- add configurable bar height and bar width (free position mode)
- add Y-Offset slider with manual input field for precise positioning
- add text position (top/bottom) and text alignment (left/center/right) options for free position mode
- add option to keep the Blizzard experience bar while showing the playtime bar simultaneously
- add option to control whether text follows the Y-Offset or stays at default position

## [0.6.0] - 2026-03-05
- add housing XP (favor) tracking with bar display at max level
- show house level, current/max favor and progress percentage for 60 seconds on favor gain

## [0.5.0] - 2026-03-02
- show total playtime across all characters for the current expansion on /played
- fix reputation bar not showing for factions marked as headers (e.g. Silvermoon Court)

## [0.4.2] - 2026-03-02
- fix max skill level display for secondary professions (Fishing, Cooking, Archaeology) using per-expansion lookup table

## [0.4.1] - 2026-02-25
- switch from max level bar back to exp bar when a new expansion starts

## [0.4.0] - 2026-02-25
- switch expansion detection from build version string to GetExpansionLevel() API
- expansion tracking now works correctly across pre-patches where the build version doesn't match the active expansion
- migrate existing playtime data from version-string-based keys to expansion-level-based keys (no data loss)
- add DB version system for future-proof migrations
- automatically re-track playtime when expansion level changes (e.g. Midnight launch)
- show raid warning message when a new expansion is detected

## [0.3.1] - 2026-02-25
- hide Blizzard's status tracking bar on tutorial island (thx blizz for using a different ui there)
- refactor color handling in reputation module to use color utility functions

## [0.3.0] - 2026-02-20
- add profession skill-up tracking with bar display
- show profession name, current/max skill and progress on skill-up
- support expansion-specific skill tiers for all professions (including fishing, cooking and archaeology)

## [0.2.0] - 2026-02-19
- add reputation tracking and notifications
- fix some bugs
- it's possible to set an y-offset for the bar with /tfb offset {number} (need to /reload to take affact). I added this a a temporary fix for a user with a macbook and ui shifted below the nodge. This will be removed again in a later version.

## [0.1.3] - 2026-02-15
- fix problem with switching bar from exp to played when reaching max level

## [0.1.2] - 2026-02-15
- Autodetect time played in current expansion based on time played at level. This is not perfect, but should be close enough for most of the max level characters.

## [0.1.0] - 2026-02-14
- First Version
- Add time tracking over expansions
- ExpBar with time to next level
- PlayedBar for max level chars

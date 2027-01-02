# Ducks in a Row

A WoW Forever addon that stops the World Map's quest log from re-ordering itself, keeps zone headers open or closed the way you left them, puts tracked quests first in each zone, shows where to turn in completed quests, and tracks, untracks or drops quests by zone, colour or type.

| | |
|---|---|
| Status | alpha, version 0.1 |
| Works with | WoW Forever client 1.60.1 (Interface 16001) |
| Depends on | nothing; uses a quest database addon for turn-in NPC names, and shows turn-ins in a quest tracker addon that offers a row hook, when they are loaded |
| License | All rights reserved; free to use from CurseForge (see LICENSE.txt) |

## Quick start

```text
Install and play. The quest log beside the map holds its order from login on.
/ducks opens the settings.
```

## Install

| Step | Do this |
|---|---|
| 1 | Put the `DucksInARow` folder in `_forever_/Interface/AddOns`. |
| 2 | Restart the game once so it finds the new folder. |

## Concepts

| Term | Means |
|---|---|
| Steady | Zones and quests keep the place they had at login; a new quest joins its own zone, beside its neighbours in the game's order. |
| Plain zones | The rows below the log's separator; campaign rows above it keep the game's place. |
| Kept headers | A zone header you opened or closed stays that way when the map opens, instead of the game closing every zone not on the map. |
| Quest groups | In the log's gear menu: Grey, Green, Yellow, Orange, Red (the title colours), Elite, Dungeon, Raid (the log's tags), Group (suggested group of 2 or more), Repeatable. One group at a time. |
| Header actions | Right-click a zone or class header: the game's Track all and Untrack all, plus Ducks in a Row's Quest groups for that zone and Drop all. |
| Turn-in line | Under a completed quest, in the quest tracker, the quest log or both, the game's line becomes `Turn In:` with the turn-in's `Zone:`, `NPC:` and `Coordinates:` on their own lines below it. Click the Coordinates line for a waypoint; hover it for the route when the turn-in is far away. Only quests the game marks complete get one. |
| Tracked first | Inside each zone, tracked quests come first, then the rest; each part keeps the chosen order. |

## Reference

| Call | Arguments | Returns | Notes |
|---|---|---|---|
| `/ducks` | none | opens the settings | Under Options, AddOns, Ducks in a Row. |
| `/ducks debug` | none | prints a report | Hooks, passes, rows moved, last reason nothing moved, headers restored, zones opened, tracks, drops. Counts are saved per character and survive `/reload`. |
| `/ducks debug reset` | none | zeroes the counts | |
| `/ducks debug party` | none | prints a report | Each remembered party member (addon or not, here or away, quests, finished quests), who is still being read, quests someone lacks, then party messages sent, received and dropped and the last 10 lines of the party log (200 kept per character). |
| `/ducks turnin` | none | prints what is known about each completed quest's turn-in | The game's map spot, its own line, the quest database's finisher, and the line shown. |
| Click a turn-in line | a completed quest | sets the game's waypoint and tracks it | Waypoint addons that follow the game's waypoint pick it up, including their close-range marker. |
| Gear menu, Track all quests / Untrack all quests | none | tracks or untracks every quest in the log | Each shows how many it would change; greyed at 0. |
| Gear menu, Quest groups | a group | Track all, Untrack all, Drop all... | Pointing at a group lights its quests in the log. |
| Header right-click, Quest groups | a header and a group | Track all, Untrack all, Drop all... | The gear menu's groups, counting that zone's quests only. |
| Header right-click, Drop all N quests... | a header | opens the drop list | For a zone or a class section. |

### Examples

```text
-- open the settings
/ducks
-- report for a bug: paste the printed lines
/ducks debug
```

## Settings

| Setting | Default | Effect |
|---|---|---|
| Quest log order | Steady | Steady, Alphabetical (zones and quests A to Z), or Game's own (Ducks in a Row leaves the order alone). |
| Keep zone headers as I left them | on | Re-opens or re-closes headers right after the game resets them on opening the map. |
| Expand zones with tracked quests | on | Opens a zone when you track one of its quests. A zone you close stays closed until you track another quest in it. |
| Show where to turn in completed quests | on | Replaces the completed quest's line with the turn-in NPC, zone and coordinates. |
| Show it in | Tracker and quest log | Depends on the setting above: Tracker and quest log, Quest tracker, or Quest log. |
| Share turn-in waypoints with my group | on | Depends on the setting above. Waits for the group messaging library; until then nothing is sent. |
| Sort tracked quests to the top of each zone | on | Tracked quests lead their zone, moving the moment you track or untrack. Works with every order, Game's own included. |

## Behavior and limits

| Situation | What happens |
|---|---|
| Game re-sorts the log (map opened, zone changed, quest tracked) | Rows are moved back into the held order in the same frame, with `SetPoint` only; no Blizzard function is replaced and no key is written on its frames. |
| Login or `/reload` | Steady order is read afresh from the game's log. |
| Order setting changed | Takes effect at the log's next redraw, such as opening the map again. |
| Header state | Saved per character by zone name. A zone never seen opens by default. |
| Keyboard or controller steps through the log | May step in the game's order, not the order shown. |
| Unknown row in the zone section | Nothing moves for that pass; `/ducks debug` names the reason. |
| Track all over the game's limit | Tracks what fits under `MAX_QUEST_WATCHES` and says how many were left out. |
| Drop | Always asks first with a list of the quests, all ticked; unticked ones stay. Quests the game won't let you drop are left out. If the game keeps some, chat says how many were dropped. |
| Empty group | Shown greyed with 0, not hidden. |
| No turn-in data for a quest | The game's own line stays. |
| Turn-in line wraps | The row grows and the rows below move down, with `SetPoint` only. |
| Tracker changes how it draws | Its own line stays; nothing overlaps. |

## Versioning

| Promise | Detail |
|---|---|
| Interface version | No API; saved variables `DucksInARowDB` (settings) and `DucksInARowCharDB` (headers, debug counts, party log). |
| Breaking changes | Saved settings keep working across versions. |

## Development

| Task | Command |
|---|---|
| Run tests | `for t in tests/*.lua; do luajit "$t" || break; done` |
| Install locally | none: this folder is the installed copy; `/reload` picks up edits |
| Release | not set up yet |

## Changelog

See [CHANGELOG.md](CHANGELOG.md).

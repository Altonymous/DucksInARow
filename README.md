# Log Lock

A WoW Forever addon that stops the World Map's quest log from re-ordering itself, keeps zone headers open or closed the way you left them, and tracks, untracks or drops quests by zone, colour or type.

| | |
|---|---|
| Status | alpha, version 0.1 |
| Works with | WoW Forever client 1.60.1 (Interface 16001) |
| Depends on | nothing; works beside OpenMap and EllesmereUI |
| License | All rights reserved; free to use from CurseForge (see LICENSE.txt) |

## Quick start

```text
Install and play. The quest log beside the map holds its order from login on.
/loglock opens the settings.
```

## Install

| Step | Do this |
|---|---|
| 1 | Put the `LogLock` folder in `_forever_/Interface/AddOns`. |
| 2 | Restart the game once so it finds the new folder. |

## Concepts

| Term | Means |
|---|---|
| Steady | Zones and quests keep the place they had at login; a new quest joins its own zone, beside its neighbours in the game's order. |
| Plain zones | The rows below the log's separator; campaign rows above it keep the game's place. |
| Kept headers | A zone header you opened or closed stays that way when the map opens, instead of the game closing every zone not on the map. |
| Quest groups | In the log's gear menu: Grey, Green, Yellow, Orange, Red (the title colours), Elite, Dungeon, Raid (the log's tags), Group (suggested group of 2 or more), Repeatable. One group at a time. |
| Header actions | Right-click a zone or class header: the game's Track all and Untrack all, plus Log Lock's Drop all. |

## Reference

| Call | Arguments | Returns | Notes |
|---|---|---|---|
| `/loglock` | none | opens the settings | Under Options, AddOns, Log Lock. |
| `/loglock debug` | none | prints a report | Hooks, passes, rows moved, last reason nothing moved, headers restored, tracks, drops. |
| Gear menu, Quest groups | a group | Track all, Untrack all, Drop all... | Pointing at a group lights its quests in the log. |
| Header right-click, Drop all N quests... | a header | opens the drop list | For a zone or a class section. |

### Examples

```text
-- open the settings
/loglock
-- report for a bug: paste the printed lines
/loglock debug
```

## Settings

| Setting | Default | Effect |
|---|---|---|
| Quest log order | Steady | Steady, Alphabetical (zones and quests A to Z), or Game's own (Log Lock leaves the order alone). |
| Keep zone headers as I left them | on | Re-opens or re-closes headers right after the game resets them on opening the map. |

## Behavior and limits

| Situation | What happens |
|---|---|
| Game re-sorts the log (map opened, zone changed, quest tracked) | Rows are moved back into the held order in the same frame, with `SetPoint` only; no Blizzard function is replaced and no key is written on its frames. |
| Login or `/reload` | Steady order is read afresh from the game's log, as the EllesmereUI tracker does. |
| Order setting changed | Takes effect at the log's next redraw, such as opening the map again. |
| Header state | Saved per character by zone name. A zone never seen opens by default. |
| Keyboard or controller steps through the log | May step in the game's order, not the order shown. |
| Unknown row in the zone section | Nothing moves for that pass; `/loglock debug` names the reason. |
| Track all over the game's limit | Tracks what fits under `MAX_QUEST_WATCHES` and says how many were left out. |
| Drop | Always asks first with a list of the quests, all ticked; unticked ones stay. Quests the game won't let you drop are left out. If the game keeps some, chat says how many were dropped. |
| Empty group | Shown greyed with 0, not hidden. |

## Versioning

| Promise | Detail |
|---|---|
| Interface version | No API; saved variables `LogLockDB` (settings) and `LogLockCharDB` (headers). |
| Breaking changes | Saved settings keep working across versions. |

## Development

| Task | Command |
|---|---|
| Run tests | `for t in tests/*.lua; do luajit "$t" || break; done` |
| Install locally | none: this folder is the installed copy; `/reload` picks up edits |
| Release | not set up yet |

## Changelog

See [CHANGELOG.md](CHANGELOG.md).

# Changelog

## Unreleased

**Added**
- Completed quests show who to turn in to and where, in the quest tracker, the quest log or both (setting); each shows Zone, NPC and Coordinates on their own lines; click the Coordinates line for a waypoint, hover it for the route.
- Party messages between members running the addon, the groundwork for party quest sharing. The addon learns each party member's quests (through the game for members without it) and remembers them for 30 days; `/ducks debug party` reports both.
- `/ducks turnin` prints what the game and the quest database know about each completed quest's turn-in.
- The World Map's quest log keeps a steady order: zones and quests stay where they were at login, and a new quest joins its own zone.
- Order setting: Steady (default), Alphabetical, or Game's own.
- Zone headers stay open or closed the way you left them when the map opens (on by default).
- Quest groups in the quest log's gear menu: track, untrack or drop all grey, green, yellow, orange, red, elite, dungeon, raid, group or repeatable quests.
- Right-clicking a zone or class header adds Drop all, beside the game's Track all and Untrack all.
- Tracked quests come first in their zone, and tracking a quest opens its zone (two settings, both on).
- Right-clicking a zone header adds Quest groups: track, untrack or drop one colour or type in that zone.
- Track all quests and Untrack all quests in the gear menu.
- The options page groups settings in three boxes: Order, Zone headers, Tracked quests.
- Every drop asks first with a list of the quests; untick any to keep it.
- `/ducks` opens the settings; `/ducks debug` prints a report, with counts that survive `/reload`; `/ducks debug reset` zeroes them.

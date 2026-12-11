# Dungeon Quest Guide

An addon for **World of Warcraft: Forever** that guides you step by step to every quest you can take for a dungeon, before you go in.

## Usage

The guide remembers the dungeon you're on through a /reload or logging out: it comes back on, with its arrow, and the window open or closed as you left it. Right-click the minimap button to turn it off (and again to turn it back on).

Click the minimap button or type `/dqg` to open the dungeon list: every dungeon with quests for your character, by level, with its level range, its bosses' levels, how many quests you can take there, and the XP they give you (the quests you haven't handed in yet, at your level, as the game says; a "~" while some of it is still the Journal's figure, until the game has loaded those quests; hover for the total of all of them). Click a dungeon to start its guide. The window is drawn in WoW Forever's own interface art; drag its corner to make it taller.

The guide numbers the steps in the order you do them (the one you're on is lit, and a bar at the top shows how many quests you have):

1. **Before the dungeon:** everything to do out in the world, as one list. Prerequisite chain steps and the dungeon's own quests aren't kept apart. Anyone to talk to where you stand (in the same city or zone, within 800 yards) comes first, so in Stormwind its pick-ups come before a trip out to Westfall. The order then goes nearest-next, and is shortened as a whole: a stretch of stops is turned round or moved when that makes the whole way shorter (so you're not sent to Loch Modan, back to the Badlands, and up past Loch Modan again to Ironforge). A step only waits for the steps before it in its own chain.
2. **Then the dungeon:** the entrance, and what to do inside (quests picked up inside, items to loot that start a quest, chain steps done or handed in inside).
3. **After the dungeon:** quests whose chain carries on from something inside, like a quest started by an item that drops there (also one that drops outside too: you'll loot it in the run rather than farm a rare drop first). They come last, because you can't start them before the run.

A chain that starts in another dungeon (an item another dungeon drops) is listed under "Not yet", with where it comes from.

Everything at one quest giver is one step ("Hand in Tramping Paws, pick up Fire Taboo"), and whatever that giver, or anyone a few steps away in the same town, has for you is done on the same visit. Steps tick themselves off as you pick quests up and hand them in. The Dungeon Journal's arrow leads to the step you're on, whether that's a quest giver or a quest area (where the mobs to kill or the things to collect are), and TomTom adds a map and minimap pin.

Closing the window doesn't stop the guide: the arrow and the pin stay on the step you're on. Only turning the guide off (right-click the minimap button, or "Turn off") takes them away.

In the step's own zone the Journal's arrow points straight at it, not along the roads. Within 1,000 yards it points at the step itself; farther off in the same zone (up to 2,500 yards) it points at a spot a little ahead on the straight line that moves on as you walk, so the yards it shows count only to that spot. From another zone, or farther, it finds the way there: roads, flights and boats. In the three Stranglethorn ruins the Journal knows wall by wall (Zul'Kunda, Bal'lal, the Vile Reef coast) it keeps its own way round the walls.

Once you're in a quest's area (among the mobs to kill or the things to collect), the arrow and the map pin go away, and they come back when you leave it. Click the step if you want the arrow there anyway. Flying over a quest area doesn't count.

While you're dead and TomTom's arrow points at your corpse, the guide's arrow and pin are off until you're alive again. When TomTom sets no corpse arrow (its "Automatically set a waypoint when I die" is off, its arrow is hidden, or you died inside a dungeon), the guide's arrow stays and the Journal turns it into the way back to your corpse.

The order is worked out a little each frame, so the game never stops for it: a long dungeon's first plan can take a few seconds to appear ("Working out the quickest order..."), and the plan on screen stays up while a new one is worked out. Travel costs between steps are asked of the Journal once and kept until you learn a new flight point.

The step the arrow is on stays the step to do until it's done or you click another: picking up or handing in something else on the way, or crossing into another zone, doesn't re-pick it. The exception is someone to talk to right where you are (say you hearth to Stormwind): they come first. When it's done, the nearest step from where you stand comes next.

Click the arrow to open the guide's window (instead of the world map). The arrow is the Journal's own and stays where you put it: it doesn't move with the guide window, and closing the window leaves it (and the map pin) up. Only turning the guide off takes them away.

If there's no arrow on the step, the window says why at the top (right-clicked away, you got there, another arrow in the journal, and so on).

- Click a step to point the arrow at it instead, or to bring back an arrow you hid.
- **Auto accept** (on by default, a tick box at the bottom): while a dungeon is guided, its quests and every step of their chains are accepted the moment a quest giver or an item offers them. Nothing else is taken and nothing is handed in for you; hold Shift to take one yourself.
- "All dungeons" / "Back to guide" switches between the list and the guide without stopping it.
- **Right-click the minimap button to turn the guide off:** the arrow, the map pin and the window go away, and the icon goes grey. Right-click again to turn it back on with the same dungeon. (The window's "Turn off" button does the same.)
- `/dqg <dungeon>` starts a dungeon directly (short names work too: `/dqg dm`, `/dqg sfk`). `/dqg stop` stops the guide.

## Requirements

All three are required: the guide doesn't load without them.

- **DungeonJournal** (the `ForeverDungeonJournal` folder) by Exehn. The guide reads its dungeons, quests, quest chains and NPC locations, and uses its arrow. You never need to open it.
- **QuestieDB**: quest areas, and quest givers the journal has no location for.
- **TomTom**: map and minimap pins.

## Install

Copy the `DungeonQuestGuide` folder into your WoW `Interface/AddOns` folder, then restart the game.

## Feedback

Anything that guides you wrong: open an issue on GitHub.

## License

MIT

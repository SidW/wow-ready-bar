# Ready Bar

A World of Warcraft: Forever addon (Interface 16001). Two small rows in the look of your action bars:

- **Bottom row, always there:** the things to press in a bad moment: healing potion, escape skills, trinkets with a Use effect, anything you add. Each icon can light up with the game's golden glow when its moment comes: health at or below a percentage, mana at or below a percentage, your pet's health at or below a percentage, or loss of control.
- **Top row, usually empty:** long buffs, each shown only while it is missing or about to run out, and cast or used with a click: class buffs, Well Fed, Well-Rested, a weapon oil, elixirs you carry, for a Rogue the poison on each weapon, and for a Hunter an aspect and the pet (Call Pet when it is away, Revive Pet when it is dead). This row hides in combat.

Forever hides health and mana from addons, so the health and mana triggers hand the hidden percentage to a curve and send the result straight to the glow's opacity. Nothing is compared in Lua.

## Status

Personal for now: version 0.6.0, used on Sid's own characters and tried nowhere else. The source is public here; the addon is not on CurseForge or any other addon site. `ROADMAP.md` lists what stands between this and a release there.

| Class | Starting bottom row | Starting buff row |
|---|---|---|
| Priest | potion, Will to Survive, Desperate Prayer, trinkets | Fortitude, Divine Spirit, Inner Fire, food, Well-Rested, weapon oil |
| Druid | potion, Will to Survive, Barkskin, trinkets | Mark of the Wild, Thorns, food, Well-Rested, weapon oil |
| Rogue | potion, Will to Survive, Evasion, Vanish, trinkets | food, Well-Rested, main-hand poison, off-hand poison |
| Mage | potion, Will to Survive, trinkets | Arcane Intellect, food, Well-Rested, weapon oil |
| Hunter | potion, Will to Survive, Feign Death, Mend Pet (lit by the pet's health), trinkets | pet, Aspect of the Hawk (any aspect counts), Trueshot Aura, food, Well-Rested, weapon oil |
| Others | potion, Will to Survive, trinkets | food, Well-Rested, weapon oil |

A skill the character doesn't know is kept in the list and appears once it is known. English game client only (items are found by their English names).

## Install

Copy `ReadyBar.toc` and `ReadyBar.lua` into `World of Warcraft/_forever_/Interface/AddOns/ReadyBar/`, then `/reload`.

Settings are saved per character. A character that used an older version keeps its own lists; `/rbar defaults` and `/rbar buff defaults` bring in the starting lists of its class.

## Commands

Everything is done with `/rbar` (or `/readybar`). The full list is in the comment at the top of `ReadyBar.lua`; the ones used most:

```
/rbar                         what is on the bar, with numbers
/rbar add <name> [health|mana|pet|control|none] [percent]
/rbar remove <n>
/rbar trigger <n> <health|mana|pet|control|none> [percent]
/rbar buff                    the buff row: what is checked, and how each stands
/rbar buff add <name>         a spell you know, or an item in your bags
/rbar buff remove <n>
/rbar buff warn <minutes>
/rbar test                    lights every icon that has a trigger for 5 seconds
/rbar scale <0.5-2>           Alt + drag an icon moves the bar
```

## Tests

The tests run the addon file in a small stand-in for the game (`tests/mock.lua`), with Lua 5.1 through Python's `lupa`:

```
pip install lupa
python3 tests/test_bar.py          # the bottom row: buttons, look, cooldowns, the glow, moving the bar
python3 tests/test_classes.py      # starting lists by class, the buff row, a Rogue's poisons
python3 tests/test_weapon_api.py   # the game's newer call for what is on a weapon
python3 tests/test_hunter.py       # a Hunter: starting lists, the pet's health glow, the aspect and pet icons
```

They show that the file loads and that the lists and the buff row decide as intended. They cannot show what the real client does: every change still needs a look in the game.

## Licence

MIT, see `LICENSE`.

## Credits

Inspired by ToppedOff Forever by severd8 (MIT licence), which Sid used before writing this.

Versions up to 0.4.0 held passages written following its code. They were rewritten in 0.5.0 in this addon's own structure. Those versions stay in this repository's history, so ToppedOff Forever's notice stays in `THIRD-PARTY.md`.

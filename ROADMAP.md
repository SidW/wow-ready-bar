# Roadmap

The addon grows with Sid's own play. It goes onto an addon site only when the list under "Before a public release" is done.

## Check in the game (0.4.0 and 0.5.0, tested only in the stand-in game so far)

0.5.0 rewrote the heart of the bar, so each of these wants one look:

- The potion's icon lights up when health falls to its percentage, and goes dark again above it.
- A mana trigger does the same (`/rbar add <spell> mana 40`).
- An icon with the control trigger lights up while stunned or feared.
- `/rbar test` lights every icon that has a trigger for five seconds.
- A click drinks the potion, casts the spell, uses the trinket; the cooldown swirl and the potion's count show.
- Alt + drag moves the bar; `/rbar reset` puts it under the middle of the screen.
- The buff row still shows food, the weapon oil or poisons, and class buffs, and a click fixes each.

0.4.0, the Rogue and the Druid:

- Both poison icons appear, the click coats the right weapon, the icon goes away afterwards.
- Does the game tell an addon what is on the off hand? If the off-hand icon says "the game doesn't say what is on your weapon right now" in `/rbar buff`, it does not.
- A sharpening stone and a poison share a weapon in Forever. A stone alone counts here as a coated weapon, so a missing poison is not shown then. Needs a way to tell the two apart (the enchant's id, if the game gives it).
- Druid: is Barkskin the right starting skill for Feral, and is Omen of Clarity a buff that is cast (then it belongs in the buff row) or always on?

## Next for Sid's own characters

- Hunter: aspects and the pet's food are not looked at.
- Sharpening stones and weightstones as a weapon coating.
- A poison's charges: only its time is read.

## Before a public release

1. **Every class** gets its own starting lists (Warrior, Paladin, Hunter, Shaman, Warlock, and Mage's bottom row are missing).
2. **Other languages.** Items are found by English words in their names ("healing potion", "instant poison", "well fed" in a tooltip, "Cozy Sleeping Bag"). Either find them by item and spell id, or say plainly that only the English client works.
3. **A way in without typing:**
   - drag a spell or an item onto the bar to add it;
   - right-click an icon for its trigger, its percentage and "remove";
   - one page under the game's Settings > AddOns for on/off, scale, the warning time and reset.
   The slash commands stay.
4. **Packaging:** a `.pkgmeta` that leaves `tests/` and the `.md` files out of the zip, a tagged release.
5. **A project page:** a name nobody else has, a description that leads with the glow triggers (they work although Forever hides health and mana), screenshots.
6. **Tried by somebody else** on a class Sid doesn't play.

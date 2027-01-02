# Changes

## 0.6.0
- Hunter. The starting bottom row has Feign Death (lit at 35% health) and Mend Pet, and the starting buff row has the pet, Aspect of the Hawk and Trueshot Aura.
- A new trigger, `pet`: the icon lights up when your pet's health is at or below a percentage, through the same hidden path as your own health. It stays dark while no pet is out or the pet is dead. `/rbar trigger <n> pet 50`, or `/rbar add Mend Pet pet 50`.
- The buff row's pet entry shows Call Pet while the pet is away and Revive Pet while its body lies there. It is not asked for while you ride or fly. It is looked at again when a fight ends.
- Any aspect counts for the aspect on the list, so the icon is there only while no aspect is up.
- A Hunter who used an older version gets these entries once; taken off in game, they stay off. Starting skills of other classes, which a Hunter can never learn, are dropped from the list at the same time.
- The pet's happiness is not looked at: the game has no call for it (`GetPetHappiness` gives nothing in Forever).
- `/rbar test` lights the pet trigger too.
- Asked of the game on Sid's Hunter before writing this, out of combat: the game answers for the pet's health percentage, and says plainly whether a pet is out and whether it is dead.
- Not yet tried in the game: this version has run in the tests only.

## 0.5.1
- The buff row: an icon for something that comes out of your bags (the food, the weapon oil or poison, an item you added yourself) shows how many uses are left in its corner, as the action bars do. Charges are counted, so an oil with five charges says 5.
- When such a buff is running out and not yet gone, the time left moves to the top left of the icon, above the count. Icons for spells are unchanged.
- Not yet tried in the game.

## 0.5.0
- The passages that had been written following ToppedOff Forever are rewritten in this addon's own structure: reading values the game hides, the health and mana glow, what is on a weapon, how a button is put together, counts and cooldowns, where the bar starts, the events listened to.
- Nothing is meant to behave differently. `tests/test_bar.py` holds the bottom row's behaviour, and was passed by 0.4.0 before the rewrite began.
- The bar no longer looks for ToppedOff Forever's frame to start beside: it starts under the middle of the screen.
- The plain look (clients without the action bar's art) trims an icon's edge by 8% instead of 7%.
- Tried in the game on a Priest before it went onto `main`.

## 0.4.0
- The starting lists depend on the class. Priest keeps Desperate Prayer, Druid starts with Barkskin, Rogue with Evasion and Vanish.
- Rogue: the buff row checks the poison on each weapon, main hand and off hand, each with its own remembered choice. A Rogue who used an older version gets the off-hand entry added once.
- The addon no longer names ToppedOff Forever as an optional dependency.

## 0.3.7
- The version in use before this repository was started.

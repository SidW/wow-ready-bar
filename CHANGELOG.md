# Changes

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

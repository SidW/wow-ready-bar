"""A Hunter: the starting lists, the pet's health glow, the aspect and pet icons in the buff row,
and the lists of a Hunter who used an older version.

Run:  python3 tests/test_hunter.py [path to ReadyBar.lua]
"""
import sys, io, os
import lupa.lua51 as lupa
HERE = os.path.dirname(os.path.abspath(__file__))
SRC = sys.argv[1] if len(sys.argv) > 1 else os.path.join(HERE, "..", "ReadyBar.lua")
MOCK = io.open(os.path.join(HERE, "mock.lua"), encoding="utf-8").read()
src = io.open(SRC, encoding="utf-8").read()
fails = []
def check(name, cond, extra=""):
    print(("PASS " if cond else "FAIL ") + name + (("  -> " + str(extra)) if not cond else ""))
    if not cond: fails.append(name)

HUNTER = '''
CLASS = "HUNTER" LEVEL = 50
function UnitName() return "Nyra", "Nightstar" end
addItem(5, "Superior Healing Potion", 35)
KNOWN["Feign Death"] = 5384 KNOWN["Mend Pet"] = 13542 KNOWN["Call Pet"] = 883 KNOWN["Revive Pet"] = 982
KNOWN["Aspect of the Hawk"] = 14320
'''
def boot(setup, saved=""):
    L = lupa.LuaRuntime(unpack_returned_tuples=True)
    L.execute(MOCK); L.execute(setup); L.execute(saved)
    L.globals()["SRC"] = src
    L.execute('local f, err = loadstring(SRC, "ReadyBar.lua") assert(f, err) f("ReadyBar", {})')
    L.execute('fire("ADDON_LOADED", "ReadyBar") fire("PLAYER_LOGIN") fire("PLAYER_ENTERING_WORLD") later() later()')
    L.execute('''
      function B(i) return _G["ReadyBarButton" .. i] end
      function alpha(i) return B(i).glow.calls.SetAlpha[1] end
      function slash(text) msgs = {} SlashCmdList["READYBAR"](text) return table.concat(msgs, "\\n") end
      -- what the buff row shows right now: the spell each shown entry's button casts, as /rbar buff tells it
      function buffActs()
        local t, n = {}, 0
        for line in slash("buff"):gmatch("[^\\n]+") do
          if line:find("SHOWN", 1, true) then
            n = n + 1
            local b = _G["ReadyBarBuff" .. n]
            t[#t + 1] = tostring(b and (b.attrs.spell or b.attrs.item or b.attrs.macrotext))
          end
        end
        return table.concat(t, ",")
      end
    ''')
    return L
def ev(L, code): return L.eval(code)
def slots(L): return [(e["what"], e["name"], e["trigger"], e["pct"]) for e in ev(L, "ReadyBarDB.slots").values()]
def buffs(L): return [(e["kind"], e["name"]) for e in ev(L, "ReadyBarDB.buffs").values()]

# ---- 1. a new Hunter: the starting lists
L = boot(HUNTER + 'PET = { health = 1 } AURAS = { "Aspect of the Hawk" }')
s = slots(L)
print(s)
check("starting row: potion, mana potion, Will to Survive, Feign Death, Mend Pet, trinkets",
      [x[:2] for x in s] == [("potion", None), ("manapotion", None), ("spell", "Will to Survive"), ("spell", "Feign Death"), ("spell", "Mend Pet"), ("trinket", None), ("trinket", None)], s)
check("Feign Death lights at 35% health", ("spell", "Feign Death", "health", 35) in s, s)
check("Mend Pet lights at 50% of the pet's health", ("spell", "Mend Pet", "pet", 50) in s, s)
check("no other class's skill", not any(n in ("Desperate Prayer", "Barkskin", "Evasion", "Vanish") for _, n, _, _ in s), s)
b = buffs(L)
check("starting buff row: pet, Aspect of the Hawk, Trueshot Aura, food, rested, weapon",
      b == [("pet", None), ("spell", "Aspect of the Hawk"), ("spell", "Trueshot Aura"), ("food", None), ("rested", None), ("weapon", None)], b)
t = ev(L, 'slash("")'); print(t)
check("/rbar names the pet trigger", "lights up when your pet is at 50% health or less" in t, t)

# ---- 2. the pet's health glow (button 2 is Feign Death, 3 is Mend Pet: the potions and Will to Survive aside)
names = [ev(L, 'B(%d) and B(%d).entry and B(%d).entry.name' % (i, i, i)) for i in range(1, 5)]
mend = names.index("Mend Pet") + 1
feign = names.index("Feign Death") + 1
def pet(h): L.execute('PET = { health = %s } fire("UNIT_HEALTH", "pet")' % h)
pet(1.0);  check("pet at full health: Mend Pet dark", ev(L, 'alpha(%d)' % mend) == 0)
pet(0.45); check("pet at 45%: Mend Pet lit", ev(L, 'alpha(%d)' % mend) == 1)
check("the pet's health leaves Feign Death alone", ev(L, 'alpha(%d)' % feign) == 0)
asked = ev(L, 'PERCENT_ASKED[#PERCENT_ASKED]')
check("asked for the pet, predicted, through a curve", (asked[1], asked[2], asked[3]) == ("health", "pet", True) and asked[4] is not None, list(asked.values()))
pet(0.60); check("pet at 60%: dark again", ev(L, 'alpha(%d)' % mend) == 0)
L.execute('PET = { health = 0, dead = true } fire("UNIT_HEALTH", "pet")')
check("dead pet: dark (nothing to mend)", ev(L, 'alpha(%d)' % mend) == 0)
L.execute('PET = nil fire("UNIT_PET", "player")')
check("no pet out: dark", ev(L, 'alpha(%d)' % mend) == 0)
L.execute('PET = { health = 0.3 } fire("UNIT_PET", "player")')
check("pet called back at 30%: lit at once", ev(L, 'alpha(%d)' % mend) == 1)
L.execute('HEALTH = 0.3 fire("UNIT_HEALTH", "player")')
check("your own health at 30%: Feign Death lit", ev(L, 'alpha(%d)' % feign) == 1)
L.execute('HEALTH = 1 PET = { health = 1 } fire("UNIT_HEALTH", "player") fire("UNIT_HEALTH", "pet")')
entry = [n for _, n, _, _ in slots(L)].index("Mend Pet") + 1     # /rbar trigger takes the entry's number in the list
L.execute('slash("trigger %d pet 70")' % entry)
pet(0.65); check("/rbar trigger n pet 70 moves the threshold", ev(L, 'alpha(%d)' % mend) == 1)
t = ev(L, 'slash("trigger %d pet 95")' % entry)
check("a percentage out of range is refused", "5 to 90" in t, t)
L.execute('PET = nil fire("UNIT_PET", "player") slash("test")')
check("/rbar test lights Mend Pet without a pet", ev(L, 'alpha(%d)' % mend) == 1)

# ---- 3. the buff row: the pet and the aspect
def row(L): L.execute('fire("UNIT_AURA", "player")'); return ev(L, 'buffActs()')
L = boot(HUNTER + 'PET = { health = 1 } AURAS = { "Aspect of the Hawk" }')
check("pet out, Hawk up: nothing shown", row(L) == "", row(L))
L.execute('AURAS = { "Aspect of the Cheetah" }')
check("any aspect counts: Cheetah up, nothing shown", row(L) == "", row(L))
L.execute('AURAS = {}')
check("no aspect: Aspect of the Hawk shown", row(L) == "Aspect of the Hawk", row(L))
L.execute('AURAS = { "Aspect of the Monkey" } PET = nil fire("UNIT_PET", "player")')
check("no pet: Call Pet shown", ev(L, 'buffActs()') == "Call Pet", ev(L, 'buffActs()'))
L.execute('PET = { health = 0, dead = true } fire("UNIT_PET", "player")')
check("dead pet: Revive Pet shown", ev(L, 'buffActs()') == "Revive Pet", ev(L, 'buffActs()'))
L.execute('PET = nil MOUNTED = true fire("UNIT_PET", "player")')
check("riding: the missing pet is not asked for", ev(L, 'buffActs()') == "", ev(L, 'buffActs()'))
t = ev(L, 'slash("buff")'); print(t)
check("/rbar buff lists the pet entry", "pet (Call Pet when it is away, Revive Pet when it is dead)" in t, t)
check("Trueshot Aura waits unseen while it isn't known", "Trueshot Aura" in t and "doesn't know" in t, t)
L.execute('MOUNTED = false PET = { health = 0, dead = true } fire("PLAYER_REGEN_ENABLED")')
check("after a fight the dead pet shows up", ev(L, 'buffActs()') == "Revive Pet", ev(L, 'buffActs()'))

# ---- 4. a Hunter whose lists came from a Priest and an older version (Nyra's, as saved on 2027-01-02)
OLD = '''ReadyBarDB = { applied = {}, warn = 3, actionbar = true, on = true,
  buffs = { { kind = "food" }, { kind = "rested" }, { kind = "weapon" } },
  slots = { { trigger = "health", pct = 20, what = "potion" }, { trigger = "control", name = "Will to Survive", what = "spell" },
    { trigger = "health", pct = 35, name = "Desperate Prayer", what = "spell" },
    { trigger = "none", what = "trinket", slot = 13 }, { trigger = "none", what = "trinket", slot = 14 } } }'''
L = boot(HUNTER + 'PET = { health = 1 }', OLD)
s = slots(L); print(s)
check("Desperate Prayer is gone", not any(n == "Desperate Prayer" for _, n, _, _ in s), s)
check("the Hunter's skills sit before the trinkets, the mana potion second",
      [x[:2] for x in s] == [("potion", None), ("manapotion", None), ("spell", "Will to Survive"), ("spell", "Feign Death"), ("spell", "Mend Pet"), ("trinket", None), ("trinket", None)], s)
b = buffs(L)
check("pet and aspects lead the buff row", b == [("pet", None), ("spell", "Aspect of the Hawk"), ("spell", "Trueshot Aura"), ("food", None), ("rested", None), ("weapon", None)], b)
# taken off in game, they stay off after the next /reload
L.execute('for i = #ReadyBarDB.slots, 1, -1 do if ReadyBarDB.slots[i].name == "Feign Death" then table.remove(ReadyBarDB.slots, i) end end SAVED = ReadyBarDB')
saved = ev(L, 'SAVED')
L2 = lupa.LuaRuntime(unpack_returned_tuples=True)
L2.execute(MOCK); L2.execute(HUNTER)
L2.execute('ReadyBarDB = { applied = { [4] = true }, hunterAdded = true, warn = 3, actionbar = true, on = true, slots = { { trigger = "health", pct = 20, what = "potion" }, { trigger = "pet", pct = 50, name = "Mend Pet", what = "spell" } } }')
L2.globals()["SRC"] = src
L2.execute('local f, err = loadstring(SRC, "ReadyBar.lua") assert(f, err) f("ReadyBar", {})')
L2.execute('fire("ADDON_LOADED", "ReadyBar") fire("PLAYER_ENTERING_WORLD") later() later()')
s2 = [(e["what"], e["name"]) for e in L2.eval("ReadyBarDB.slots").values()]
check("a skill taken off stays off", s2 == [("potion", None), ("spell", "Mend Pet")], s2)

# ---- 5. other classes are untouched
L = boot('CLASS = "PRIEST" LEVEL = 40 KNOWN["Desperate Prayer"] = 100')
s = slots(L)
check("a Priest gets no Hunter entries", not any(n in ("Feign Death", "Mend Pet") for _, n, _, _ in s) and ("spell", "Desperate Prayer", "health", 35) in s, s)
check("a Priest has no pet entry in the buff row", not any(k == "pet" for k, _ in buffs(L)), buffs(L))

print("FAILED:", len(fails), fails)
sys.exit(1 if fails else 0)

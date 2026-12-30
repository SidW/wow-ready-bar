import sys, io, os
HERE = os.path.dirname(os.path.abspath(__file__))
import lupa.lua51 as lupa
SRC = sys.argv[1] if len(sys.argv) > 1 else os.path.join(HERE, "..", "ReadyBar.lua")
MOCK = io.open(os.path.join(HERE, "mock.lua"), encoding="utf-8").read()
src = io.open(SRC, encoding="utf-8").read()
fails = []
def check(name, cond, extra=""):
    print(("PASS " if cond else "FAIL ") + name + (("  -> " + str(extra)) if not cond else ""))
    if not cond: fails.append(name)

def boot(setup, saved=None):
    L = lupa.LuaRuntime(unpack_returned_tuples=True)
    L.execute(MOCK)
    L.execute(setup)
    if saved: L.execute(saved)
    L.globals()["SRC"] = src
    L.execute('local f, err = loadstring(SRC, "ReadyBar.lua") assert(f, err) f("ReadyBar", {})')
    L.execute('fire("ADDON_LOADED", "ReadyBar") fire("PLAYER_LOGIN") fire("PLAYER_ENTERING_WORLD") later()')
    return L
def out(L, cmd):
    L.execute('msgs = {}')
    L.execute('SlashCmdList["READYBAR"](%r)' % cmd)
    return "\n".join(L.eval('msgs').values())

ROGUE = '''
CLASS = "ROGUE" LEVEL = 40
addItem(1, "Instant Poison III", 36) addItem(2, "Crippling Poison", 20) addItem(3, "Deadly Poison", 30)
addItem(4, "Elixir of Poison Resistance", 20) addItem(5, "Healing Potion", 12) addItem(6, "Instant Poison II", 28)
addItem(7, "Instant Poison IV", 44)
WORN[16] = 100 WORN[17] = 101 ITEMS[100] = { name = "Sword", class = 2 } ITEMS[101] = { name = "Dagger", class = 2 }
KNOWN["Evasion"] = 5277
'''
# 1. a new Rogue: starting lists
L = boot(ROGUE)
t = out(L, "")
print(t); print()
check("rogue slots have Evasion", "Evasion" in t, t)
check("rogue slots have Vanish", "Vanish" in t, t)
check("rogue slots have no Desperate Prayer", "Desperate Prayer" not in t, t)
b = out(L, "buff")
print(b); print()
check("main-hand poison shown, best usable Instant", "main-hand poison" in b and b.count("SHOWN") >= 2, b)
check("off-hand poison listed", "off-hand poison" in b, b)
db = L.eval("ReadyBarDB")
kinds = [(e["kind"], e["hand"]) for e in db["buffs"].values()]
check("buff list ends weapon main, weapon off", kinds[-2:] == [("weapon", None), ("weapon", "off")], kinds)
# which item and which slot each button would use
L.execute('''acts = {} for i = 1, 6 do local b = _G["ReadyBarBuff" .. i] if b then acts[#acts + 1] = tostring(b.attrs.macrotext or b.attrs.item) end end''')
acts = list(L.eval("acts").values())
print("buttons:", acts)
check("main button: Instant Poison III on 16 (IV is level 44)", "/use Instant Poison III\n/use 16" in acts, acts)
check("off button: Instant Poison III on 17", "/use Instant Poison III\n/use 17" in acts, acts)
check("resistance elixir never offered", not any("Resistance" in a for a in acts), acts)

# 2. main coated for 30 min, off bare
L.execute('ENCH[16] = 1800 fire("UNIT_INVENTORY_CHANGED", "player") fire("BAG_UPDATE_DELAYED")')
b = out(L, "buff"); print(b); print()
lines = {l.split(".")[0].strip(): l for l in b.splitlines()}
main = [l for l in b.splitlines() if "main-hand poison" in l][0]
off = [l for l in b.splitlines() if "off-hand poison" in l][0]
check("main fine when coated", "fine" in main, main)
check("off still shown", "SHOWN" in off, off)
# 3. both coated, off about to run out (2 min < 3 min warning)
L.execute('ENCH[17] = 120')
b = out(L, "buff")
off = [l for l in b.splitlines() if "off-hand poison" in l][0]
check("off shown when running out", "SHOWN" in off and "runs out" in off, off)
L.execute('ENCH[17] = 1700')
b = out(L, "buff")
check("nothing shown when both coated", "poison: SHOWN" not in b and b.count("SHOWN") == b.count("Well") * 0 + sum(1 for l in b.splitlines() if "SHOWN" in l and "poison" in l), b)
# 4. shield / nothing in the off hand
L.execute('ENCH = {} WORN[17] = nil')
b = out(L, "buff"); off = [l for l in b.splitlines() if "off-hand poison" in l][0]
check("no off-hand weapon: skipped", "not checked" in off and "no off-hand weapon" in off, off)
L.execute('WORN[17] = 102 ITEMS[102] = { name = "Shield", class = 4 }')
b = out(L, "buff"); off = [l for l in b.splitlines() if "off-hand poison" in l][0]
check("shield in off hand: skipped", "not checked" in off, off)
# 5. per-hand default: off hand prefers Crippling once chosen
L.execute('WORN[17] = 101 ReadyBarDB.offhand = "Crippling Poison"')
out(L, "buff")
L.execute('''acts = {} for i = 1, 6 do local b = _G["ReadyBarBuff" .. i] if b then acts[#acts + 1] = tostring(b.attrs.macrotext or b.attrs.item) end end''')
acts = list(L.eval("acts").values()); print("buttons:", acts)
check("off uses its own choice", "/use Crippling Poison\n/use 17" in acts and "/use Instant Poison III\n/use 16" in acts, acts)

# 6. a Rogue's saved list from 0.3.7 gets the off hand once
OLD = '''ReadyBarDB = { on = true, actionbar = true, warn = 3,
  slots = { { what = "potion", trigger = "health", pct = 20 } },
  buffs = { { kind = "food" }, { kind = "weapon" }, { kind = "rested" } } }'''
L = boot(ROGUE, OLD)
db = L.eval("ReadyBarDB")
kinds = [(e["kind"], e["hand"]) for e in db["buffs"].values()]
check("old rogue list: off hand added after main", kinds == [("food", None), ("weapon", None), ("weapon", "off"), ("rested", None)], kinds)
check("old slots untouched", len(list(db["slots"].values())) == 1)
check("marked as done", db["offhandAdded"] == True)
# removed by the player: stays removed
OLD2 = OLD.replace("warn = 3,", "warn = 3, offhandAdded = true,")
L = boot(ROGUE, OLD2)
kinds = [(e["kind"], e["hand"]) for e in L.eval("ReadyBarDB")["buffs"].values()]
check("removed off hand stays removed", kinds == [("food", None), ("weapon", None), ("rested", None)], kinds)

# 7. Priest: unchanged behaviour, oils on the main hand only
PRIEST = '''
CLASS = "PRIEST" LEVEL = 40
addItem(10, "Lesser Wizard Oil", 30) addItem(11, "Instant Poison", 20) addItem(5, "Healing Potion", 12)
WORN[16] = 100 ITEMS[100] = { name = "Staff", class = 2 }
KNOWN["Desperate Prayer"] = 1 KNOWN["Power Word: Fortitude"] = 2 KNOWN["Inner Fire"] = 3
'''
L = boot(PRIEST, OLD)
kinds = [(e["kind"], e["hand"]) for e in L.eval("ReadyBarDB")["buffs"].values()]
check("priest old list untouched", kinds == [("food", None), ("weapon", None), ("rested", None)], kinds)
check("priest not marked", L.eval("ReadyBarDB")["offhandAdded"] is None)
L = boot(PRIEST)
t = out(L, ""); b = out(L, "buff"); print(t); print(b)
check("priest slots keep Desperate Prayer", "Desperate Prayer" in t and "Evasion" not in t, t)
check("priest weapon entry is weapon oil", "weapon oil: SHOWN" in b and "poison" not in b.replace("Instant Poison", ""), b)
L.execute('''acts = {} for i = 1, 8 do local b = _G["ReadyBarBuff" .. i] if b then acts[#acts + 1] = tostring(b.attrs.macrotext or b.attrs.item or b.attrs.spell) end end''')
acts = list(L.eval("acts").values()); print("buttons:", acts)
check("priest oil goes on 16", "/use Lesser Wizard Oil\n/use 16" in acts, acts)

# 8. Druid defaults
DRUID = 'CLASS = "DRUID" LEVEL = 50 KNOWN["Barkskin"] = 1 KNOWN["Mark of the Wild"] = 2'
L = boot(DRUID); t = out(L, ""); b = out(L, "buff")
check("druid slots have Barkskin", "Barkskin" in t and "Desperate Prayer" not in t, t)
check("druid buffs have Mark of the Wild", "Mark of the Wild" in b, b)
# 9. a class with no list of its own
L = boot('CLASS = "WARRIOR" LEVEL = 30'); t = out(L, "")
check("warrior loads with potion and trinkets", "Evasion" not in t and "Desperate" not in t, t)
# 10. the buff row: an icon for something from your bags says how many uses are left
L = boot(PRIEST + 'COUNTS[10] = 17')
L.execute('''
function buffButton(wanted)
    for i = 1, 8 do
        local b = _G["ReadyBarBuff" .. i]
        if b and tostring(b.attrs.macrotext or b.attrs.item or b.attrs.spell):find(wanted, 1, true) then return b end
    end
end
function shown(fs) return fs and fs.calls.SetText and fs.calls.SetText[1] end
''')
check("oil icon: uses left in the corner", L.eval('shown(buffButton("Lesser Wizard Oil").text)') == 17, L.eval('shown(buffButton("Lesser Wizard Oil").text)'))
check("oil icon: charges are counted, the bank is not", L.eval('COUNT_ASKED[10].uses') == True and L.eval('COUNT_ASKED[10].bank') == False)
check("oil icon: missing, so no time", L.eval('shown(buffButton("Lesser Wizard Oil").time)') == "")
check("spell icon: no count", L.eval('shown(buffButton("Power Word: Fortitude").text)') == "", L.eval('shown(buffButton("Power Word: Fortitude").text)'))
# the oil is nearly gone: the count stays in the corner, the time left sits above it
L.execute('COUNTS[10] = 16 ENCH[16] = 100 fire("UNIT_INVENTORY_CHANGED", "player") tick(1.1)')
check("oil running out: count still in the corner", L.eval('shown(buffButton("Lesser Wizard Oil").text)') == 16, L.eval('shown(buffButton("Lesser Wizard Oil").text)'))
t = L.eval('shown(buffButton("Lesser Wizard Oil").time)')
check("oil running out: time left above it", isinstance(t, str) and t != "", t)
print(); print("FAILED: %d" % len(fails), fails)
sys.exit(1 if fails else 0)

import io, sys, os
HERE = os.path.dirname(os.path.abspath(__file__))
import lupa.lua51 as lupa
MOCK = io.open(os.path.join(HERE, "mock.lua"), encoding="utf-8").read()
src = io.open(sys.argv[1] if len(sys.argv) > 1 else os.path.join(HERE, "..", "ReadyBar.lua"), encoding="utf-8").read()
L = lupa.LuaRuntime(unpack_returned_tuples=True)
L.execute(MOCK)
L.execute('''CLASS = "ROGUE" LEVEL = 40 addItem(1, "Instant Poison", 20)
WORN[16] = 100 WORN[17] = 101 ITEMS[100] = { name = "Sword", class = 2 } ITEMS[101] = { name = "Dagger", class = 2 }
Enum = { WeaponSlot = { MainHand = 1, OffHand = 2 }, ItemEnchantType = { Permanent = 0, Temporary = 1 } }
LIST = { [1] = {}, [2] = {} } ASKED = {}
C_Item.GetWeaponEnchantInfo = function(slot) ASKED[#ASKED + 1] = slot return LIST[slot] end''')
L.globals()["SRC"] = src
L.execute('local f, err = loadstring(SRC, "ReadyBar.lua") assert(f, err) f("ReadyBar", {}) fire("ADDON_LOADED", "ReadyBar") fire("PLAYER_LOGIN") fire("PLAYER_ENTERING_WORLD") later()')
def buff():
    L.execute('msgs = {} SlashCmdList["READYBAR"]("buff")')
    return [l.strip() for l in L.eval('msgs').values() if "poison" in l]
print(buff())
L.execute('LIST[2] = { { hasEnchant = true, enchantType = 1, timeLeft = 1500000 } }'); r = buff(); print(r)
assert "SHOWN" in r[0] and "fine" in r[1], r
L.execute('LIST[1] = { { hasEnchant = true, enchantType = 0, timeLeft = 0 } }'); r = buff(); print(r)   # a permanent enchant is no coating
assert "SHOWN" in r[0], r
L.execute('LIST[1] = { { hasEnchant = true, enchantType = 0, timeLeft = 0 }, { hasEnchant = true, enchantType = 1, timeLeft = 60000 } }'); r = buff(); print(r)
assert "runs out" in r[0], r
print("slots asked:", sorted(set(L.eval("ASKED").values())), "OK")

"""The bottom row: buttons, their look, cooldowns, counts, the health / mana / control glow, moving the bar.

Run:  python3 tests/test_bar.py [path to ReadyBar.lua]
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

PRIEST = '''
CLASS = "PRIEST" LEVEL = 40
addItem(5, "Healing Potion", 12)
KNOWN["Desperate Prayer"] = 100 KNOWN["Will to Survive"] = 200
WORN[13] = 300 ITEMS[300] = { name = "Shiny Trinket", use = "Use: shines" }
'''
def boot(setup, before=""):
    L = lupa.LuaRuntime(unpack_returned_tuples=True)
    L.execute(MOCK); L.execute(setup); L.execute(before)
    L.globals()["SRC"] = src
    L.execute('local f, err = loadstring(SRC, "ReadyBar.lua") assert(f, err) f("ReadyBar", {})')
    L.execute('fire("ADDON_LOADED", "ReadyBar") fire("PLAYER_LOGIN") fire("PLAYER_ENTERING_WORLD") later() later()')
    L.execute('''
      function B(i) return _G["ReadyBarButton" .. i] end
      function alpha(i) return B(i).glow.calls.SetAlpha[1] end
      function last(f, method) local c = f.calls[method] if not c then return nil end local t = {} for i = 1, c.n do t[i] = tostring(c[i]) end return table.concat(t, ",") end
      function slash(text) msgs = {} SlashCmdList["READYBAR"](text) return table.concat(msgs, "\\n") end
    ''')
    return L
def ev(L, code): return L.eval(code)

L = boot(PRIEST)
# ---- what each button does when clicked
a = lambda i, k: ev(L, 'B(%d).attrs[%r]' % (i, k))
check("button 1 uses the potion as an item", (a(1, "type"), a(1, "item"), a(1, "unit")) == ("item", "item:5", "player"), (a(1, "type"), a(1, "item"), a(1, "unit")))
check("button 2 casts Will to Survive like an action button", (a(2, "type"), a(2, "spell"), a(2, "unit"), a(2, "item")) == ("spell", "Will to Survive", None, None))
check("button 3 casts Desperate Prayer", (a(3, "type"), a(3, "spell")) == ("spell", "Desperate Prayer"))
check("button 4 uses the trinket by its slot", (a(4, "type"), a(4, "item"), a(4, "unit")) == ("item", "13", "player"))
check("no fifth button (no second trinket)", ev(L, 'B(5) == nil or B(5).count.Hide ~= nil'))
check("Alt + click does nothing", a(1, "alt-type1") == "" and a(1, "alt-type2") == "")
check("clicks on key up and key down", ev(L, 'last(B(1), "RegisterForClicks")') in ("AnyUp,AnyDown", "AnyDown,AnyUp"))
check("a secure action button", ev(L, 'B(1).frameType .. "/" .. B(1).frameTemplate') == "Button/SecureActionButtonTemplate")
check("drag with the left button", ev(L, 'last(B(1), "RegisterForDrag")') == "LeftButton")
# ---- the look, without the action bar's art
tc = ev(L, 'last(B(1).icon, "SetTexCoord")')
nums = [float(x) for x in tc.split(",")] if tc else []
check("plain look: the icon's edge is trimmed evenly", len(nums) == 4 and nums[0] == nums[2] and nums[1] == nums[3] and abs(nums[0] + nums[1] - 1) < 1e-9 and 0.04 < nums[0] < 0.12, tc)
check("plain look: a black backing", ev(L, 'last(B(1).frame, "SetColorTexture")') == "0,0,0,1" and ev(L, 'B(1).art') == "plain")
check("highlight on hover", ev(L, 'last(B(1), "SetHighlightTexture")') == "Interface\\Buttons\\ButtonHilight-Square,ADD")
check("cooldown swirl", ev(L, 'B(1).cooldown.frameType .. "/" .. B(1).cooldown.frameTemplate') == "Cooldown/CooldownFrameTemplate")
check("the count is a number font, bottom right", ev(L, 'last(B(1).text, "SetPoint")') == "BOTTOMRIGHT,-5,5" and ev(L, 'B(1).text.madeWith[4]') == "NumberFontNormal")
# ---- counts and cooldowns
L.execute('fire("BAG_UPDATE_COOLDOWN") fire("SPELL_UPDATE_COOLDOWN") fire("BAG_UPDATE_DELAYED") later()')
check("potion count", ev(L, 'last(B(1).text, "SetText")') == "5")
check("item cooldown", ev(L, 'last(B(1).cooldown, "SetCooldown")') == "15,60")
check("spell cooldown", ev(L, 'last(B(2).cooldown, "SetCooldown")') == "5,230")
check("trinket cooldown", ev(L, 'last(B(4).cooldown, "SetCooldown")') == "7,133")
# ---- the health glow: lit at or below the percentage, dark a little above it
def health(h): L.execute('HEALTH = %s fire("UNIT_HEALTH", "player")' % h)
health(1.0);   check("full health: potion dark", ev(L, 'alpha(1)') == 0)
health(0.20);  check("20%: potion lit", ev(L, 'alpha(1)') == 1)
health(0.212); check("just over 21%: potion dark", ev(L, 'alpha(1)') == 0)
health(0.05);  check("5%: potion lit, prayer lit", ev(L, 'alpha(1)') == 1 and ev(L, 'alpha(3)') == 1)
health(0.30);  check("30%: prayer (35%) lit, potion (20%) dark", ev(L, 'alpha(3)') == 1 and ev(L, 'alpha(1)') == 0)
health(0.40);  check("40%: both dark", ev(L, 'alpha(3)') == 0 and ev(L, 'alpha(1)') == 0)
asked = ev(L, 'PERCENT_ASKED[#PERCENT_ASKED]')
check("health is asked for the player, predicted, through a curve", (asked[1], asked[2], asked[3]) == ("health", "player", True) and asked[4] is not None, list(asked.values()))
n = ev(L, '#CURVES')
for _ in range(6): health(0.5)
check("curves are made once and kept", ev(L, '#CURVES') == n, (n, ev(L, '#CURVES')))
check("no trigger: never lit", ev(L, 'alpha(4)') == 0)
# ---- dead: nothing lit
L.execute('DEAD = true'); health(0.05)
check("dead: dark", ev(L, 'alpha(1)') == 0 and ev(L, 'alpha(3)') == 0)
L.execute('DEAD = false'); health(0.05)
check("alive again: lit", ev(L, 'alpha(1)') == 1)
# ---- mana
out = L.eval('slash("trigger 3 mana 50")'); L.execute('later()')
L.execute('MANA = 0.4 fire("UNIT_POWER_UPDATE", "player")')
check("mana at 40% lights a 50% mana trigger", ev(L, 'alpha(3)') == 1, out)
asked = ev(L, 'PERCENT_ASKED[#PERCENT_ASKED]')
check("mana is asked as power type 0, through a curve", (asked[1], asked[2], asked[3], asked[4]) == ("mana", "player", 0, False) and asked[5] is not None, list(asked.values()))
L.execute('MANA = 0.9 fire("UNIT_POWER_UPDATE", "player")')
check("mana at 90%: dark", ev(L, 'alpha(3)') == 0)
# ---- loss of control
L.execute('LOC = 1 tick(0.2)'); check("lost control: lit", ev(L, 'alpha(2)') == 1)
L.execute('LOC = 0 tick(0.2)'); check("control back: dark", ev(L, 'alpha(2)') == 0)
# ---- /rbar test lights every trigger, then gives way
health(1.0); L.execute('MANA = 1')
L.eval('slash("test")')
check("/rbar test: every trigger lit", [ev(L, 'alpha(%d)' % i) for i in (1, 2, 3)] == [1, 1, 1], [ev(L, 'alpha(%d)' % i) for i in (1, 2, 3)])
L.execute('later() later()')
check("after the test: dark again", [ev(L, 'alpha(%d)' % i) for i in (1, 2, 3)] == [0, 0, 0], [ev(L, 'alpha(%d)' % i) for i in (1, 2, 3)])
# ---- where the bar sits, and moving it
check("starts below the middle of the screen", ev(L, 'last(ReadyBarFrame, "SetPoint")').replace(ev(L, 'tostring(UIParent)'), "UIParent") == "CENTER,UIParent,CENTER,0,-120", ev(L, 'last(ReadyBarFrame, "SetPoint")'))
L.execute('function IsAltKeyDown() return true end B(1).scripts.OnDragStart(B(1))')
check("Alt + drag starts moving the bar", ev(L, 'ReadyBarFrame.count.StartMoving') == 1)
L.execute('B(1).scripts.OnDragStop(B(1))')
pt = ev(L, 'ReadyBarDB.point')
check("the new place is kept", pt is not None and [pt[1], pt[2], pt[3], pt[4]] == ["CENTER", "CENTER", 0, 0], pt and list(pt.values()))
L.execute('function IsAltKeyDown() return false end')
L.eval('slash("reset")'); L.execute('later()')
check("/rbar reset forgets it", ev(L, 'ReadyBarDB.point') is None)
# ---- tooltips don't fail
L.execute('for i = 1, 4 do B(i).scripts.OnEnter(B(i)) B(i).scripts.OnLeave(B(i)) end')
check("tooltips run", True)
# ---- the glow sits on its button
g = ev(L, 'last(B(1).glow, "SetPoint")').replace(ev(L, 'tostring(B(1))'), "button")
check("the glow is centred on its button", g == "CENTER,button,CENTER,0,0", g)

# ---- the action bar's own art, when the client has it
L = boot(PRIEST, "ATLAS = true")
check("action-bar look: masked icon inside the frame art", ev(L, 'B(1).art') == "action bar" and ev(L, 'B(1).icon.count.AddMaskTexture') == 1 and ev(L, 'last(B(1).frame, "SetAtlas")') == "UI-HUD-ActionBar-IconFrame")

# ---- events listened to
want = set("""ADDON_LOADED PLAYER_ENTERING_WORLD PLAYER_REGEN_ENABLED PLAYER_REGEN_DISABLED BAG_UPDATE_DELAYED ACTIONBAR_SLOT_CHANGED
LOSS_OF_CONTROL_ADDED LOSS_OF_CONTROL_UPDATE PLAYER_CONTROL_LOST PLAYER_CONTROL_GAINED SPELLS_CHANGED SPELL_UPDATE_COOLDOWN
BAG_UPDATE_COOLDOWN GET_ITEM_INFO_RECEIVED PLAYER_LEVEL_UP PLAYER_EQUIPMENT_CHANGED ACTIVE_TALENT_GROUP_CHANGED UPDATE_BONUS_ACTIONBAR
UI_SCALE_CHANGED UNIT_HEALTH UNIT_MAXHEALTH UNIT_POWER_UPDATE UNIT_MAXPOWER UNIT_AURA UNIT_INVENTORY_CHANGED UNIT_PET""".split())
L.execute('got = {} for _, f in ipairs(FRAMES()) do for e in pairs(f.events or {}) do got[#got + 1] = e end end')
got = set(L.eval('got').values())
check("the events listened to (UNIT_PET since 0.6.0)", got == want, sorted(got ^ want))

# ---- how long is left, as the buff row words it
L = boot('CLASS = "MAGE" LEVEL = 40 addItem(10, "Lesser Wizard Oil", 30) WORN[16] = 100 ITEMS[100] = { name = "Staff", class = 2 }')
def left(seconds):
    L.execute('ENCH[16] = %s' % seconds)
    t = L.eval('slash("buff")')
    return [l.strip() for l in t.splitlines() if "weapon oil" in l][0]
check("45 seconds left reads 45s", "runs out in 45s" in left(45), left(45))
check("90 seconds left reads 2m", "runs out in 2m" in left(90), left(90))
check("60 seconds left reads 1m", "runs out in 1m" in left(60), left(60))
check("ten minutes left: fine", "fine" in left(600), left(600))
print(); print("FAILED: %d" % len(fails), fails)
sys.exit(1 if fails else 0)

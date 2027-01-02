-- a small stand-in for the game: enough for Ready Bar to load, build its bar and answer /rbar
msgs = {}
function print(...) local t = {} for i = 1, select("#", ...) do t[#t + 1] = tostring(select(i, ...)) end msgs[#msgs + 1] = table.concat(t, " ") end
local frames = {}
FRAMELIST = frames
-- A frame, texture or font string: every method exists. Calls are counted, and the last
-- arguments of each are kept in .calls, so a test can ask what the addon did to it.
local function stub()
    local f = { scripts = {}, attrs = {}, calls = {}, count = {}, made = {} }
    return setmetatable(f, { __index = function(t, k)
        if type(k) ~= "string" then return nil end
        if k == "SetScript" then return function(self, name, fn) self.scripts[name] = fn end end
        if k == "GetScript" then return function(self, name) return self.scripts[name] end end
        if k == "SetAttribute" then return function(self, name, v) self.attrs[name] = v end end
        if k == "GetAttribute" then return function(self, name) return self.attrs[name] end end
        if k == "GetWidth" or k == "GetHeight" or k == "GetScale" or k == "GetEffectiveScale" or k == "GetAlpha" then return function() return 45 end end
        if k == "GetCenter" then return function() return 500, 300 end end
        if k == "GetLeft" or k == "GetBottom" or k == "GetTop" or k == "GetRight" then return function() return 100 end end
        if k == "IsShown" or k == "IsVisible" then return function() return true end end
        if k == "GetName" then return function() return rawget(t, "name") end end
        if k == "GetPoint" then return function() return "CENTER", UIParent, "CENTER", 0, 0 end end
        if k:match("^Create") then return function(self, ...)
            local child = stub()
            child.madeWith = { k, ... }
            self.made[#self.made + 1] = child
            return child
        end end
        if k:match("^Get") then return function() return nil end end
        if k:match("^[A-Z]") then return function(self, ...)
            self.calls[k] = { n = select("#", ...), ... }
            self.count[k] = (self.count[k] or 0) + 1
            if k == "RegisterEvent" or k == "RegisterUnitEvent" then
                self.events = self.events or {}
                self.events[(...)] = true
            end
        end end
        return nil
    end })
end
function CreateFrame(kind, name, parent, template)
    local f = stub()
    f.name, f.frameType, f.frameParent, f.frameTemplate = name, kind, parent, template
    frames[#frames + 1] = f
    if name then _G[name] = f end
    return f
end
UIParent = stub()
GameTooltip = stub()
SlashCmdList = {}
function GetTime() return NOW or 100 end
function InCombatLockdown() return false end
function UnitAffectingCombat() return false end
function UnitLevel() return LEVEL or 40 end
function UnitClass() return CLASS_NAME or "Rogue", CLASS or "ROGUE" end
function RegisterStateDriver() end
C_Timer = { After = function(_, fn) LATER = LATER or {} LATER[#LATER + 1] = fn end, NewTicker = function() return {} end }
-- bags: BAG = { {id=, name=, level=, class=} ... } all in the backpack
BAG = {}
ITEMS = {}
COUNTS, COUNT_ASKED = {}, {}
C_Container = {
    GetContainerNumSlots = function(bag) return bag == 0 and #BAG or 0 end,
    GetContainerItemID = function(bag, slot) return BAG[slot] and BAG[slot].id end,
    GetContainerItemInfo = function(bag, slot) return BAG[slot] and { itemID = BAG[slot].id, stackCount = 5 } end,
}
C_Item = {
    GetItemInfo = function(id) local i = ITEMS[id] if i then return i.name, nil, 1, 1, i.level or 1, "Consumable", "", 20, "", 1234 end end,
    GetItemInfoInstant = function(id) local i = ITEMS[id] if i then return id, "", "", "", 1234, i.class or 0, 0 end end,
    -- COUNTS[id] = how many uses are left (5 when not set); COUNT_ASKED keeps how it was asked
    GetItemCount = function(id, bank, uses) COUNT_ASKED[id] = { bank = bank, uses = uses } return COUNTS[id] or 5 end,
    GetItemNameByID = function(id) return ITEMS[id] and ITEMS[id].name end,
    GetItemIconByID = function() return 1234 end,
}
GetItemInfo = C_Item.GetItemInfo
C_TooltipInfo = { GetItemByID = function(id) return { lines = { { leftText = ITEMS[id] and ITEMS[id].name or "?" }, { leftText = ITEMS[id] and ITEMS[id].use or "" } } } end }
WORN = {}
function GetInventoryItemID(unit, slot) return WORN[slot] end
ENCH = {}   -- [16] / [17] = seconds left, or nil
function GetWeaponEnchantInfo()
    return ENCH[16] ~= nil, (ENCH[16] or 0) * 1000, 0, 0, ENCH[17] ~= nil, (ENCH[17] or 0) * 1000, 0, 0
end
KNOWN = {}
C_Spell = { GetSpellInfo = function(name) if KNOWN[name] then return { name = name, spellID = KNOWN[name], iconID = 99 } end end }
-- your buffs, by name and without an end: AURAS = { "Aspect of the Hawk", ... }
AURAS = {}
C_UnitAuras = { GetAuraDataByIndex = function(unit, index)
    local name = AURAS[index]
    if name then return { name = name, expirationTime = 0, applications = 1 } end
end }
function fire(event, ...)
    for _, f in ipairs(frames) do
        local fn = f.scripts.OnEvent
        if fn then fn(f, event, ...) end
    end
end
function later() local l = LATER or {} LATER = {} for _, fn in ipairs(l) do fn() end end
function addItem(id, name, level, class, use) ITEMS[id] = { name = name, level = level, class = class, use = use } BAG[#BAG + 1] = { id = id } end

-- health and mana, as the game gives them to an addon: only through a curve
HEALTH, MANA = 1, 1          -- 0..1
CURVES, PERCENT_ASKED = {}, {}
C_CurveUtil = { CreateCurve = function()
    local c = { points = {} }
    function c:AddPoint(x, y) self.points[#self.points + 1] = { x, y } end
    function c:At(x)
        local p = self.points
        if #p == 0 then return 0 end
        if x <= p[1][1] then return p[1][2] end
        for i = 2, #p do
            if x <= p[i][1] then
                local a, b = p[i - 1], p[i]
                if b[1] == a[1] then return b[2] end
                return a[2] + (b[2] - a[2]) * (x - a[1]) / (b[1] - a[1])
            end
        end
        return p[#p][2]
    end
    CURVES[#CURVES + 1] = c
    return c
end }
function UnitHealthPercent(unit, predicted, curve)
    PERCENT_ASKED[#PERCENT_ASKED + 1] = { "health", unit, predicted, curve }
    if unit == "pet" then return curve:At(PET and PET.health or 0) end
    return curve:At(HEALTH)
end
function UnitPowerPercent(unit, power, unmodified, curve)
    PERCENT_ASKED[#PERCENT_ASKED + 1] = { "mana", unit, power, unmodified, curve }
    return curve:At(MANA)
end
DEAD = false
-- a Hunter's pet: nil (none out), or { health = 0..1, dead = true when its body lies there }
PET = nil
function UnitExists(unit) if unit == "pet" then return PET ~= nil end return true end
function UnitIsDeadOrGhost(unit) if unit == "pet" then return PET ~= nil and PET.dead == true end return DEAD end
MOUNTED = false
function IsMounted() return MOUNTED end
-- cooldowns: start and length
C_Container.GetItemCooldown = function(id) return 10 + id, 60, 1 end
function GetInventoryItemCooldown(unit, slot) return 7, 120 + slot, 1 end
C_Spell.GetSpellCooldown = function(id) return { startTime = 5, duration = 30 + id } end
C_Item.GetItemSpell = function(id) return ITEMS[id] and ITEMS[id].use end
-- the action bar's own art: ATLAS = true when the client has it
ATLAS = false
C_Texture = { GetAtlasInfo = function(name) return ATLAS and {} or nil end }
-- loss of control: how many effects the game shows
LOC = 0
C_LossOfControl = { GetActiveLossOfControlDataCount = function() return LOC end }
function frameNamed(name) return _G[name] end
function tick(seconds) for _, f in ipairs(frames) do local fn = f.scripts.OnUpdate if fn then fn(f, seconds or 0.2) end end end

function FRAMES() return FRAMELIST end

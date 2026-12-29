-- a small stand-in for the game: enough for Ready Bar to load, build its bar and answer /rbar
msgs = {}
function print(...) local t = {} for i = 1, select("#", ...) do t[#t + 1] = tostring(select(i, ...)) end msgs[#msgs + 1] = table.concat(t, " ") end
local frames = {}
local function stub()
    local f = { scripts = {}, attrs = {} }
    return setmetatable(f, { __index = function(t, k)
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
        if k:match("^Create") then return function() return stub() end end
        if k:match("^Get") then return function() return nil end end
        if k:match("^[A-Z]") then return function() end end
        return nil
    end })
end
function CreateFrame(kind, name, parent, template)
    local f = stub()
    f.name, f.kind = name, kind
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
function UnitIsDeadOrGhost() return false end
C_Timer = { After = function(_, fn) LATER = LATER or {} LATER[#LATER + 1] = fn end, NewTicker = function() return {} end }
-- bags: BAG = { {id=, name=, level=, class=} ... } all in the backpack
BAG = {}
ITEMS = {}
C_Container = {
    GetContainerNumSlots = function(bag) return bag == 0 and #BAG or 0 end,
    GetContainerItemID = function(bag, slot) return BAG[slot] and BAG[slot].id end,
    GetContainerItemInfo = function(bag, slot) return BAG[slot] and { itemID = BAG[slot].id, stackCount = 5 } end,
}
C_Item = {
    GetItemInfo = function(id) local i = ITEMS[id] if i then return i.name, nil, 1, 1, i.level or 1, "Consumable", "", 20, "", 1234 end end,
    GetItemInfoInstant = function(id) local i = ITEMS[id] if i then return id, "", "", "", 1234, i.class or 0, 0 end end,
    GetItemCount = function() return 5 end,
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
C_UnitAuras = { GetAuraDataByIndex = function() return nil end }
function fire(event, ...)
    for _, f in ipairs(frames) do
        local fn = f.scripts.OnEvent
        if fn then fn(f, event, ...) end
    end
end
function later() local l = LATER or {} LATER = {} for _, fn in ipairs(l) do fn() end end
function addItem(id, name, level, class, use) ITEMS[id] = { name = name, level = level, class = class, use = use } BAG[#BAG + 1] = { id = id } end

-- Ready Bar
-- A small bar, in the look of your action bars, for the things to press in a bad moment:
-- your healing potion, escape skills, trinkets with a Use effect, and anything you add.
-- The icons are always there and can be clicked. Each one can have a trigger, and lights
-- up with the game's golden proc glow while the trigger holds:
--   health  -  your health is at or below a percentage
--   mana    -  your mana is at or below a percentage
--   pet     -  your pet's health is at or below a percentage (dark while no pet is out)
--   control -  you have lost control of your character
--   none    -  never lights, just a button with its cooldown
-- Above it sits a second row that is usually empty: your long buffs, each shown only while
-- it is missing or about to run out, and cast or used with a click (class buffs, Well Fed,
-- Well-Rested from the Cozy Sleeping Bag, a weapon oil, elixirs you carry; for a Rogue the
-- poison on each weapon; for a Hunter an aspect, and the pet when it is away or dead). That
-- row hides in combat: the game doesn't let an addon read your
-- buffs or change a button then.
-- The starting lists depend on the class: Priest, Druid, Rogue and Hunter have their own.
-- Inspired by ToppedOff Forever by severd8, which Sid used before writing this.
--
-- Forever hides your health and mana from addons: they can't be compared or calculated
-- with. So the game does the work: a curve turns the hidden percentage into 1 (at or below
-- the threshold) or 0 (above it), and that result goes straight to the glow's opacity.
-- Loss of control is read as the number of effects the game shows on you. The game hides
-- which kind each one is (learned from Sid's game, December 2026: count readable, kind,
-- spell and time left hidden), so any kind lights the icon: a stun, but also a fear.
--
-- /rbar                    what is on the bar, with numbers
-- /rbar add <name>         add a spell or an item in your bags (a spell this character doesn't
--                          know right now, such as a talent of the other spec, is added too
--                          and appears when it is known)
-- /rbar remove <n>         take entry n off
-- /rbar trigger <n> <health|mana|pet|control|none> [percent]
-- /rbar add <name> health 50   the same, with a trigger straight away
-- /rbar test               lights every icon that has a trigger for 5 seconds
-- /rbar buff               the buff row: what is checked, and how each stands
-- /rbar buff add <name>    check a spell you know, or an elixir or other item in your bags
-- /rbar buff remove <n>    stop checking entry n
-- /rbar buff food <item>   the food to eat for Well Fed (auto = the best in your bags, none = don't check)
--                          Foods are found by themselves: every bag item whose tooltip promises
--                          "Well Fed". With several, rest the mouse on the icon for a second and
--                          the others open above it. The food you ate last is the default from
--                          then on, whether you ate it from this bar, from your bags or from an
--                          action button. The weapon oil icon works the same way for clicks here,
--                          and so do a Rogue's two poison icons, each hand with its own default.
-- /rbar buff warn <min>    how long before a buff ends it shows up (3 minutes to start with)
-- /rbar buff defaults      the starting buff list for your class again
-- /rbar on | off           the whole bar
-- /rbar actionbar          also light the potion's button on your action bars, or not
-- /rbar scale <0.5-2>      size, relative to your action bars (1 = the same)
-- /rbar reset              position and size back to the defaults (Alt + drag an icon to move the bar)
-- /rbar defaults           the starting list again
-- /rbar debug              what the game says about the bar, for when something doesn't show
-- /rbar probe              what the game told this addon the last times you lost control

local ADDON = ...
local VERSION = "0.6.0"

local SIZE, GAP = 45, 3     -- an action button's size
local POTION_PCT, PRAYER_PCT, PET_PCT = 20, 35, 50
-- the player's class as the game names it in every language ("PRIEST"), nil when it doesn't say
local function playerClass()
    if not UnitClass then
        return nil
    end
    local ok, _, token = pcall(UnitClass, "player")
    if not ok or type(token) ~= "string" or (issecretvalue ~= nil and issecretvalue(token) == true) then
        return nil
    end
    return token
end
-- each class's own skills for a bad moment (one the character doesn't know yet waits unseen)
local CLASS_SLOTS = {
    PRIEST = { { what = "spell", name = "Desperate Prayer", trigger = "health", pct = PRAYER_PCT } },
    DRUID = { { what = "spell", name = "Barkskin", trigger = "health", pct = PRAYER_PCT } },
    ROGUE = { { what = "spell", name = "Evasion", trigger = "health", pct = PRAYER_PCT },
        { what = "spell", name = "Vanish", trigger = "none" } },
    HUNTER = { { what = "spell", name = "Feign Death", trigger = "health", pct = PRAYER_PCT },
        { what = "spell", name = "Mend Pet", trigger = "pet", pct = PET_PCT } },
}
local function defaultSlots()
    local list = {
        { what = "potion", trigger = "health", pct = POTION_PCT },
        { what = "spell", name = "Will to Survive", trigger = "control" },
    }
    for _, entry in ipairs(CLASS_SLOTS[playerClass() or ""] or {}) do
        list[#list + 1] = { what = entry.what, name = entry.name, trigger = entry.trigger, pct = entry.pct }
    end
    list[#list + 1] = { what = "trinket", slot = 13, trigger = "none" }
    list[#list + 1] = { what = "trinket", slot = 14, trigger = "none" }
    return list
end
local DEFAULTS = { on = true, actionbar = true, warn = 3 }
local db = { on = true, actionbar = true, slots = defaultSlots() }
local TRIGGERS = { health = true, mana = true, pet = true, control = true, none = true }
-- the triggers that take a percentage
local PERCENT_TRIGGERS = { health = true, mana = true, pet = true }

-- what counts as the healing item: a potion first, a Healthstone when there is none
local WANTED = { "healing potion", "healthstone" }
local MANA_POTIONS = { "mana potion" }
-- the action bars' buttons, and the first action slot of each bar when a button doesn't say
local BARS = {
    { "ActionButton", 0 },
    { "MultiBarBottomLeftButton", 60 },
    { "MultiBarBottomRightButton", 48 },
    { "MultiBarRightButton", 24 },
    { "MultiBarLeftButton", 36 },
}

local function say(text)
    print("|cffffd100Ready Bar:|r " .. text)
end
-- what was typed, without the spaces around it
local function trim(text)
    return (tostring(text or "")):match("^%s*(.-)%s*$")
end

-- Forever hides some values from addons: they can be handed on, but not compared, tested
-- or indexed. So every value that comes from the game goes through `readable` before the
-- addon looks at it: the value itself when it isn't hidden and is of the wanted type, nil
-- for anything else. The rest of the file asks through the three small questions below.
local function hidden(value)
    return issecretvalue ~= nil and issecretvalue(value) == true
end
local function readable(value, wanted)
    if hidden(value) or (wanted ~= nil and type(value) ~= wanted) then
        return nil
    end
    return value
end
local function plain(value)      -- a number to calculate with, or nil
    return readable(value, "number")
end
local function isTrue(value)     -- a plain yes
    return readable(value, "boolean") == true
end
local function show(value)       -- as text, for /rbar debug and /rbar probe
    if hidden(value) then
        return "hidden"
    end
    return tostring(value)
end
local function inCombat()
    return InCombatLockdown ~= nil and isTrue(InCombatLockdown())
end

---------------------------------------------------------------------------------------
-- The glow: the game's own proc glow (the golden one action buttons get), always running
-- inside a holder frame. Only the holder's opacity changes: 0, 1, or a hidden value.
---------------------------------------------------------------------------------------
local nativeGlow = false
local function makeGlow()
    local glow = CreateFrame("Frame", nil, UIParent)
    glow:SetSize(56, 56)
    if glow.EnableMouse then
        glow:EnableMouse(false)
    end
    glow:SetAlpha(0)
    local alert
    if ActionButtonSpellAlertMixin then
        local ok, frame = pcall(CreateFrame, "Frame", nil, glow, "ActionButtonSpellAlertTemplate")
        if ok and frame and frame.ProcLoop then
            alert = frame
        elseif ok and frame then
            frame:Hide()
        end
    end
    if alert then
        nativeGlow = true
        glow.factor = 1.4
        alert:SetAllPoints(glow)
        if alert.EnableMouse then
            alert:EnableMouse(false)
        end
        alert:Show()
        local function play()
            pcall(alert.ProcLoop.Play, alert.ProcLoop)
        end
        -- an animation stops when its frame is hidden: start it again each time it shows
        glow:SetScript("OnShow", play)
        play()
    else
        -- no proc glow in this client: a soft gold border that pulses
        glow.factor = 1.75
        local border = glow:CreateTexture(nil, "OVERLAY")
        border:SetAllPoints(glow)
        border:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
        border:SetBlendMode("ADD")
        border:SetVertexColor(1, 0.82, 0.2, 1)
        local clock = 0
        glow:SetScript("OnUpdate", function(_, elapsed)
            clock = (clock + (elapsed or 0)) % 60
            border:SetAlpha(0.6 + 0.4 * math.sin(clock * 6) ^ 2)
        end)
    end
    return glow
end
-- puts a glow on an icon (out of combat when the icon is a clickable button)
local function attachGlow(glow, icon, width)
    if glow.on ~= icon then
        glow.on = icon
        glow:SetParent(icon)
        glow:ClearAllPoints()
        glow:SetPoint("CENTER", icon, "CENTER", 0, 0)
        local level = icon.GetFrameLevel and plain(icon:GetFrameLevel())
        if level and glow.SetFrameLevel then
            glow:SetFrameLevel(level + 5)
        end
    end
    width = plain(width) or 40
    if width <= 0 then
        width = 40
    end
    glow:SetSize(width * glow.factor, width * glow.factor)
    glow:Show()
end
local function setGlow(glow, value)
    -- value may be hidden: it is only ever handed on
    if not pcall(glow.SetAlpha, glow, value) then
        glow:SetAlpha(0)
    end
end

---------------------------------------------------------------------------------------
-- What goes on the bar
---------------------------------------------------------------------------------------
local needItemInfo = false
local function isRecipe(id)
    if C_Item and C_Item.GetItemInfoInstant then
        local ok, _, _, _, _, _, class = pcall(C_Item.GetItemInfoInstant, id)
        return ok and plain(class) == 9
    end
    return false
end
local function itemInfo(id)
    -- name, level needed, icon
    local name, minLevel, icon
    if C_Item and C_Item.GetItemInfo then
        local ok, n, _, _, _, m, _, _, _, _, tex = pcall(C_Item.GetItemInfo, id)
        if ok and type(n) == "string" and not hidden(n) then
            name, minLevel, icon = n, plain(m), tex
        end
    elseif GetItemInfo then
        local ok, n, _, _, _, m, _, _, _, _, tex = pcall(GetItemInfo, id)
        if ok and type(n) == "string" and not hidden(n) then
            name, minLevel, icon = n, plain(m), tex
        end
    end
    if not icon and C_Item and C_Item.GetItemIconByID then
        local ok, tex = pcall(C_Item.GetItemIconByID, id)
        if ok then
            icon = tex
        end
    end
    return name, minLevel or 0, icon
end

-- Does eating this give Well Fed? Read from the item's tooltip: true, false, or nil while
-- the game hasn't loaded the tooltip yet. A yes is
-- kept. A no is read again a few times, some seconds apart, before it is kept: just after
-- logging in the game hands out a tooltip whose "Use:" text hasn't arrived yet.
local wellFedItems = {}
local wellFedReads = {}      -- id -> { count, at } for a no that isn't final yet
local WELL_FED_READS, WELL_FED_GAP = 5, 6
local foodRecheck = false    -- some item's no is still to be read again
local function givesWellFed(id)
    if wellFedItems[id] ~= nil then
        return wellFedItems[id]
    end
    if not (C_TooltipInfo and C_TooltipInfo.GetItemByID) then
        return false
    end
    local now = GetTime and plain(GetTime()) or 0
    local reads = wellFedReads[id]
    if reads and now - reads.at < WELL_FED_GAP then
        foodRecheck = true
        return false      -- no for now; read again when the gap is over
    end
    -- only consumables can be food
    if C_Item and C_Item.GetItemInfoInstant then
        local ok, _, _, _, _, _, class = pcall(C_Item.GetItemInfoInstant, id)
        if ok and plain(class) and class ~= 0 then
            wellFedItems[id] = false
            return false
        end
    end
    local ok, data = pcall(C_TooltipInfo.GetItemByID, id)
    if not ok or hidden(data) or type(data) ~= "table" or type(data.lines) ~= "table" or #data.lines == 0 then
        return nil
    end
    local found = false
    for _, line in ipairs(data.lines) do
        local text = type(line) == "table" and line.leftText
        if type(text) == "string" and not hidden(text) and text:lower():find("well fed", 1, true) then
            found = true
            break
        end
    end
    if found then
        wellFedItems[id], wellFedReads[id] = true, nil
        return true
    end
    reads = reads or { count = 0 }
    reads.count, reads.at = reads.count + 1, now
    if reads.count >= WELL_FED_READS then
        wellFedItems[id], wellFedReads[id] = false, nil
    else
        wellFedReads[id] = reads
        foodRecheck = true
    end
    return false
end

-- Everything in your bags: { id, name, lower, minLevel, icon, wellFed }. Looked through
-- once and kept until the bags change (the buff row asks every second).
local bagsDirty, bagItems = true, {}
-- /rbar buff food: every "no Well Fed" answer is asked again
local function forgetFoodAnswers()
    for id, answer in pairs(wellFedItems) do
        if answer == false then
            wellFedItems[id] = nil
        end
    end
    wellFedReads = {}
    bagsDirty = true
end
local function bagContents()
    if not bagsDirty then
        return bagItems
    end
    if not (C_Container and C_Container.GetContainerNumSlots and C_Container.GetContainerItemID) then
        return bagItems
    end
    local list, complete, seen = {}, true, {}
    foodRecheck = false
    -- the backpack, the four bags and the reagent bag after them (oils and the like end up there)
    local lastBag = math.max(5, plain(NUM_TOTAL_EQUIPPED_BAG_SLOTS) or 0)
    for bag = 0, lastBag do
        local okSlots, slots = pcall(C_Container.GetContainerNumSlots, bag)
        slots = okSlots and plain(slots) or 0
        for slot = 1, slots do
            local okID, id = pcall(C_Container.GetContainerItemID, bag, slot)
            id = okID and plain(id)
            if id and not seen[id] then
                local name, minLevel, icon = itemInfo(id)
                local wellFed = name and givesWellFed(id)
                if name and wellFed ~= nil then
                    seen[id] = true
                    list[#list + 1] = { id = id, name = name, lower = name:lower(), minLevel = minLevel, icon = icon, wellFed = wellFed }
                else
                    complete = false      -- the game hasn't loaded this item yet: looked at again shortly
                    needItemInfo = true
                end
            end
        end
    end
    -- looked through again while an item isn't loaded, or a "no Well Fed" isn't final
    bagItems, bagsDirty = list, not complete or foodRecheck
    return list
end

-- the best item in your bags whose name holds one of the wanted words (earlier words
-- first, then the higher level), that your level can use
local function allInBags(WANTED)
    local level = UnitLevel and plain(UnitLevel("player")) or 60
    local found = {}
    for _, item in ipairs(bagContents()) do
        for rank, wanted in ipairs(WANTED) do
            if item.lower:find(wanted, 1, true) and item.minLevel <= level and not item.lower:find(":", 1, true) and not isRecipe(item.id) then
                found[#found + 1] = { id = item.id, name = item.name, lower = item.lower, icon = item.icon, score = (#WANTED - rank) * 1000 + item.minLevel }
                break
            end
        end
    end
    table.sort(found, function(a, b)
        if a.score ~= b.score then
            return a.score > b.score
        end
        return a.name < b.name
    end)
    return found
end
local function bestInBags(WANTED)
    return allInBags(WANTED)[1]
end
-- the foods in your bags that give Well Fed and that your level can eat, strongest first
local function foodsInBags()
    local level = UnitLevel and plain(UnitLevel("player")) or 60
    local found = {}
    for _, item in ipairs(bagContents()) do
        if item.wellFed and item.minLevel <= level then
            found[#found + 1] = { id = item.id, name = item.name, lower = item.lower, icon = item.icon, score = item.minLevel }
        end
    end
    table.sort(found, function(a, b)
        if a.score ~= b.score then
            return a.score > b.score
        end
        return a.name < b.name
    end)
    return found
end
-- the one you made the default if you carry it, else the first
local function preferred(list, name)
    if type(name) == "string" then
        for _, item in ipairs(list) do
            if item.lower == name:lower() then
                return item
            end
        end
    end
    return list[1]
end
-- the best healing potion in your bags that your level can drink, else a Healthstone
local function findPotion()
    return bestInBags(WANTED)
end

-- a spell is found by name only when your character knows it
local function findSpell(name)
    if C_Spell and C_Spell.GetSpellInfo then
        local ok, info = pcall(C_Spell.GetSpellInfo, name)
        if ok and not hidden(info) and type(info) == "table" and type(info.name) == "string" then
            return { id = info.spellID, name = info.name, icon = info.iconID }
        end
    end
    if GetSpellInfo then
        local ok, found, _, icon, _, _, _, id = pcall(GetSpellInfo, name)
        if ok and not hidden(found) and type(found) == "string" then
            return { id = id, name = found, icon = icon }
        end
    end
end

-- an item in your bags by its name (any case): id, name, icon
local function findItem(wantedName)
    wantedName = wantedName:lower()
    for _, item in ipairs(bagContents()) do
        if item.lower == wantedName then
            return { id = item.id, name = item.name, icon = item.icon, wellFed = item.wellFed }
        end
    end
end

-- the trinket in an equipment slot, when it has a Use effect
local function findTrinket(slot)
    if not GetInventoryItemID then
        return nil
    end
    local okID, id = pcall(GetInventoryItemID, "player", slot)
    id = okID and plain(id)
    if not id then
        return nil, "no trinket in that slot"
    end
    local usable = false
    if C_Item and C_Item.GetItemSpell then
        local ok, spell = pcall(C_Item.GetItemSpell, id)
        usable = ok and not hidden(spell) and spell ~= nil
    elseif GetItemSpell then
        local ok, spell = pcall(GetItemSpell, id)
        usable = ok and not hidden(spell) and spell ~= nil
    end
    local name, _, icon = itemInfo(id)
    if not usable then
        return nil, (name or "the trinket") .. " has no Use effect"
    end
    if GetInventoryItemTexture then
        local ok, texture = pcall(GetInventoryItemTexture, "player", slot)
        if ok and texture ~= nil and not hidden(texture) then
            icon = texture
        end
    end
    return { id = id, name = name or ("Trinket " .. (slot - 12)), icon = icon }
end

---------------------------------------------------------------------------------------
-- The bar and its buttons, in the look of an action button: the icon with rounded corners
-- inside the action bar's frame art, the count at the bottom right, the cooldown swirl.
---------------------------------------------------------------------------------------
local bar
local buttons = {}
local shown = 0          -- how many buttons are in use
local barGlow            -- the glow on the potion's action-bar button
local barTarget, barTargetName, barPct
local skipped = {}       -- entries not on the bar right now: { index, label, why }

local function hasAtlas(name)
    if C_Texture and C_Texture.GetAtlasInfo then
        local ok, info = pcall(C_Texture.GetAtlasInfo, name)
        return ok and info ~= nil
    end
    return false
end

-- the same size on screen as your action buttons, times your own setting
local function barScale()
    local scale = 1
    local model = _G.MultiBarBottomLeftButton1 or _G.ActionButton1
    if type(model) == "table" and model.GetEffectiveScale then
        local ok, ratio = pcall(function()
            return model:GetEffectiveScale() / UIParent:GetEffectiveScale()
        end)
        ratio = ok and plain(ratio)
        if ratio and ratio > 0.3 and ratio < 3 then
            scale = ratio
        end
    end
    return scale * (plain(db.scale) or 1)
end

-- where the bar starts: under the middle of the screen, clear of your character
local START_POINT = { "CENTER", "CENTER", 0, -120 }

local function placeBar()
    local spot = type(db.point) == "table" and db.point or START_POINT
    bar:ClearAllPoints()
    bar:SetPoint(spot[1], UIParent, spot[2], spot[3], spot[4])
end

local TRIGGER_TEXT = {
    health = "lights up at %d%% health or less",
    mana = "lights up at %d%% mana or less",
    pet = "lights up when your pet is at %d%% health or less",
    control = "lights up while you have lost control",
    none = "no trigger",
}
local function triggerText(entry)
    return TRIGGER_TEXT[entry.trigger or "none"]:format(entry.pct or 0)
end

local function tooltip(self)
    if not GameTooltip then
        return
    end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    local done = false
    if self.kind == "trinket" and GameTooltip.SetInventoryItem then
        done = pcall(GameTooltip.SetInventoryItem, GameTooltip, "player", self.slot)
    elseif self.kind == "item" and GameTooltip.SetItemByID then
        done = pcall(GameTooltip.SetItemByID, GameTooltip, self.id)
    elseif self.kind == "spell" and GameTooltip.SetSpellByID then
        done = pcall(GameTooltip.SetSpellByID, GameTooltip, self.id)
    end
    if not done then
        GameTooltip:SetText(self.label or "?")
    end
    GameTooltip:AddLine(("Ready Bar %d: %s"):format(self.index or 0, triggerText(self.entry or {})), 1, 0.82, 0.1)
    GameTooltip:AddLine("Alt + drag to move the bar", 0.6, 0.6, 0.6)
    GameTooltip:Show()
end

-- A button is put together from parts. Each part is added by its own function and kept
-- under the name the rest of the file reads it by: .icon, .frame, .art, .cooldown, .top, .text.
local ICON_TRIM = 0.08    -- how much of an icon's edge the plain look cuts away

-- the icon inside the action bar's own frame art; false when this client doesn't have that art
local function dressLikeActionBar(button)
    if not (button.CreateMaskTexture and hasAtlas("UI-HUD-ActionBar-IconFrame") and hasAtlas("UI-HUD-ActionBar-IconFrame-Mask")) then
        return false
    end
    local mask = button:CreateMaskTexture()
    mask:SetAtlas("UI-HUD-ActionBar-IconFrame-Mask")
    mask:SetPoint("TOPLEFT", -8, 8)
    mask:SetPoint("BOTTOMRIGHT", 8, -8)
    button.icon:AddMaskTexture(mask)
    button.frame = button:CreateTexture(nil, "OVERLAY")
    button.frame:SetAtlas("UI-HUD-ActionBar-IconFrame")
    button.frame:SetPoint("TOPLEFT")
    button.frame:SetSize(SIZE, SIZE + 1)
    return true
end
-- without that art: the icon with its edge trimmed, on a black backing one pixel wider
local function dressPlainly(button)
    button.icon:SetTexCoord(ICON_TRIM, 1 - ICON_TRIM, ICON_TRIM, 1 - ICON_TRIM)
    button.frame = button:CreateTexture(nil, "BACKGROUND")
    button.frame:SetColorTexture(0, 0, 0, 1)
    button.frame:SetPoint("TOPLEFT", -1, 1)
    button.frame:SetPoint("BOTTOMRIGHT", 1, -1)
end
-- the cooldown swirl, and a layer above it for the count
local function addSwirlAndCount(button)
    local swirl = CreateFrame("Cooldown", nil, button, "CooldownFrameTemplate")
    swirl:SetPoint("TOPLEFT", 2, -2)
    swirl:SetPoint("BOTTOMRIGHT", -2, 2)
    local above = CreateFrame("Frame", nil, button)
    above:SetAllPoints()
    above:SetFrameLevel((plain(swirl:GetFrameLevel()) or 2) + 1)
    local count = above:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    count:SetPoint("BOTTOMRIGHT", -5, 5)
    button.cooldown, button.top, button.text = swirl, above, count
end
-- Alt + drag on any button moves the whole bar; where it is let go is remembered
local function startMovingBar()
    if IsAltKeyDown and IsAltKeyDown() and not inCombat() then
        bar.moving = true
        bar:StartMoving()
    end
end
local function stopMovingBar()
    if not bar.moving then
        return
    end
    bar.moving = false
    bar:StopMovingOrSizing()
    local point, _, relative, x, y = bar:GetPoint(1)
    if type(point) == "string" and plain(x) and plain(y) then
        db.point = { point, relative or point, x, y }
    end
end
local function hideTooltip()
    if GameTooltip then
        GameTooltip:Hide()
    end
end
-- grey for "nothing here to use", colour for the rest (an older client's icons can't do it)
local function setGrey(button, grey)
    if button.icon.SetDesaturated then
        button.icon:SetDesaturated(grey)
    end
end
-- what a click on a button does: the secure attributes of an action, the ones it lacks cleared
local ACTION_KEYS = { "type", "spell", "item", "macrotext", "unit" }
local function setAction(button, action)
    for _, key in ipairs(ACTION_KEYS) do
        button:SetAttribute(key, action and action[key] or nil)
    end
end

local function makeButton(name, parent, onEnter)
    local button = CreateFrame("Button", name, parent, "SecureActionButtonTemplate")
    button:Hide()
    button:SetSize(SIZE, SIZE)
    -- key down and key up, both: the game acts on one of them, by its "cast on key down" setting
    button:RegisterForClicks("AnyDown", "AnyUp")
    -- Alt + click does nothing, so Alt + drag can move the bar without drinking the potion
    for mouseButton = 1, 2 do
        button:SetAttribute("alt-type" .. mouseButton, "")
    end
    button.icon = button:CreateTexture(nil, "ARTWORK")
    button.icon:SetAllPoints()
    if dressLikeActionBar(button) then
        button.art = "action bar"
    else
        dressPlainly(button)
        button.art = "plain"
    end
    button:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    addSwirlAndCount(button)
    button:RegisterForDrag("LeftButton")
    button:SetScript("OnDragStart", startMovingBar)
    button:SetScript("OnDragStop", stopMovingBar)
    button:SetScript("OnEnter", onEnter)
    button:SetScript("OnLeave", hideTooltip)
    return button
end
local function newButton(index)
    local b = makeButton("ReadyBarButton" .. index, bar, tooltip)
    b.glow = makeGlow()
    buttons[index] = b
    return b
end

-- When a button's thing is ready again, by what the button holds: whether the game
-- answered, then the cooldown's start and length (they may be hidden: only handed on).
local READY_AGAIN = {
    item = function(button)
        local ask = C_Container and C_Container.GetItemCooldown
        if not ask then
            ask = C_Item and C_Item.GetItemCooldown
        end
        if ask then
            return pcall(ask, button.id)
        end
    end,
    trinket = function(button)
        if GetInventoryItemCooldown then
            return pcall(GetInventoryItemCooldown, "player", button.slot)
        end
    end,
    spell = function(button)
        local ask = C_Spell and C_Spell.GetSpellCooldown
        if ask then
            local ok, times = pcall(ask, button.id)
            times = ok and readable(times, "table")
            if times then
                return true, times.startTime, times.duration
            end
        end
    end,
}
-- how many of an item you carry, under its icon; the icon goes grey at none
local function showCount(button)
    if not (C_Item and C_Item.GetItemCount) then
        return
    end
    local ok, count = pcall(C_Item.GetItemCount, button.id)
    if ok then
        button.text:SetText(count)
        local number = plain(count)
        if number then
            setGrey(button, number == 0)
        end
    end
end
-- how many times an item can still be used: every one in your bags, and for an item with
-- charges (a Wizard Oil) every charge. Handed on as the game gives it, "" when it won't say.
local function usesLeft(id)
    if not (id and C_Item and C_Item.GetItemCount) then
        return ""
    end
    local ok, count = pcall(C_Item.GetItemCount, id, false, true)
    if not ok or count == nil then
        return ""
    end
    return count
end

-- counts and cooldowns: safe in combat
local function refresh()
    for index = 1, shown do
        local button = buttons[index]
        if button.kind == "item" then
            showCount(button)
        end
        local ask = READY_AGAIN[button.kind]
        if ask then
            local ok, start, length = ask(button)
            if ok then
                pcall(button.cooldown.SetCooldown, button.cooldown, start, length)
            end
        end
    end
end

-- the action button that holds the healing item: its frame and the item's name
local function findBarButton()
    local best, bestName, bestRank
    for _, entry in ipairs(BARS) do
        for index = 1, 12 do
            local button = _G[entry[1] .. index]
            if type(button) == "table" then
                local slot = plain(button.action)
                if not slot or slot == 0 then
                    slot = entry[2] + index
                end
                local ok, kind, id = pcall(GetActionInfo, slot)
                if ok and not hidden(kind) and kind == "item" and plain(id) then
                    local name = itemInfo(id)
                    if name then
                        local lower = name:lower()
                        for rank, wanted in ipairs(WANTED) do
                            if lower:find(wanted, 1, true) and (not bestRank or rank < bestRank) then
                                best, bestName, bestRank = button, name, rank
                            end
                        end
                    end
                end
            end
        end
    end
    return best, bestName
end

---------------------------------------------------------------------------------------
-- Lighting
---------------------------------------------------------------------------------------
-- Health and mana can't be read. But the game will run the hidden percentage through a
-- curve of ours and hand back the result, and a frame's opacity takes that result as it
-- is. So every threshold is a step: 1 up to the percentage, 0 from one point above it.
local steps = {}            -- [percentage] = the game's curve for that threshold; false when it couldn't be made
local testing = false       -- /rbar test: a step that is 1 everywhere, so the real path is what lights up
local lostControl = false   -- from the older "control lost" event, used when there is no count

-- a curve of the game's through the points x1, y1, x2, y2, ...; false when the game has none to give
local function newCurve(...)
    local create = C_CurveUtil and C_CurveUtil.CreateCurve
    if not create then
        return false
    end
    local ok, curve = pcall(create)
    if not (ok and curve) then
        return false
    end
    for i = 1, select("#", ...), 2 do
        local x, y = select(i, ...)
        pcall(curve.AddPoint, curve, x, y)
    end
    return curve
end
-- the step for a percentage, made the first time it is asked for
local function stepAt(pct)
    local key = testing and "test" or math.max(1, math.min(99, math.floor(tonumber(pct) or 20)))
    if steps[key] == nil then
        if key == "test" then
            steps[key] = newCurve(0, 1, 1, 1)
        else
            local edge = key / 100
            steps[key] = newCurve(0, 1, edge, 1, math.min(edge + 0.01, 1), 0, 1, 0)
        end
    end
    return steps[key] or nil
end
-- whom to ask for each kind of percentage, given the step to run it through
local PERCENT_OF = {
    health = function(step)
        return UnitHealthPercent("player", true, step)
    end,
    mana = function(step)
        return UnitPowerPercent("player", 0, false, step)   -- 0: mana, among the game's kinds of power
    end,
    pet = function(step)
        return UnitHealthPercent("pet", true, step)
    end,
}

-- the value for one percentage trigger: 0, or what the game's curve gives (hidden)
local function percentValue(kind, pct)
    local step, ask = stepAt(pct), PERCENT_OF[kind]
    if step and ask then
        local ok, value = pcall(ask, step)   -- a client without the call fails here, and stays dark
        if ok then
            return value
        end
    end
    return 0
end

local function isDead()
    local ok, dead = pcall(UnitIsDeadOrGhost, "player")
    return ok and isTrue(dead)
end

-- The pet is out and alive. The game says both plainly (seen in Sid's game, January 2027),
-- while the pet's health is as hidden as your own.
local function petAlive()
    if not UnitExists then
        return false
    end
    local ok, exists = pcall(UnitExists, "pet")
    if not (ok and isTrue(exists)) then
        return false
    end
    local okDead, dead = pcall(UnitIsDeadOrGhost, "pet")
    return not (okDead and isTrue(dead))
end

-- health, mana and pet triggers
local function updatePercent(kind)
    -- with no living pet there is no health to ask about (/rbar test lights the icon all the same)
    local off = not db.on or isDead() or (kind == "pet" and not testing and not petAlive())
    for index = 1, shown do
        local b = buttons[index]
        if b.entry.trigger == kind then
            if off then
                setGlow(b.glow, 0)
            else
                setGlow(b.glow, percentValue(kind, b.entry.pct))
            end
        end
    end
    if kind == "health" and barGlow then
        if off or not barTarget then
            setGlow(barGlow, 0)
        else
            setGlow(barGlow, percentValue("health", barPct))
        end
    end
end

local function setControl(value)
    for index = 1, shown do
        if buttons[index].entry.trigger == "control" then
            setGlow(buttons[index].glow, value)
        end
    end
end
local function updateControl()
    if testing then
        return
    end
    if not db.on then
        return setControl(0)
    end
    -- how many loss-of-control effects the game shows on you
    local ok, count
    if C_LossOfControl and C_LossOfControl.GetActiveLossOfControlDataCount then
        ok, count = pcall(C_LossOfControl.GetActiveLossOfControlDataCount)
    end
    if ok and type(count) == "number" then
        local number = plain(count)
        if number then
            setControl(number > 0 and 1 or 0)
        else
            -- hidden: handed straight on, where 0 is dark and 1 or more is lit
            setControl(count)
        end
        return
    end
    -- no count to be had: the older "control lost" and "control gained" events instead
    -- (a flight path also takes control away)
    local flying = false
    if UnitOnTaxi then
        local okTaxi, onTaxi = pcall(UnitOnTaxi, "player")
        flying = okTaxi and isTrue(onTaxi)
    end
    setControl((lostControl and not flying) and 1 or 0)
end

local function updateAll()
    for index = 1, shown do
        if buttons[index].entry.trigger == "none" then
            setGlow(buttons[index].glow, 0)
        end
    end
    updatePercent("health")
    updatePercent("mana")
    updatePercent("pet")
    updateControl()
end

---------------------------------------------------------------------------------------
-- Laying the bar out. Out of combat only: the game doesn't let an addon place or change a
-- clickable button in combat.
---------------------------------------------------------------------------------------
local function entryLabel(entry)
    if entry.what == "potion" then
        return "healing potion"
    elseif entry.what == "manapotion" then
        return "mana potion"
    elseif entry.what == "trinket" then
        return "trinket " .. ((entry.slot or 13) - 12)
    end
    return tostring(entry.name)
end

-- what an entry is right now: { kind, id, label, icon, slot }, or nil and why not
local function resolve(entry)
    if entry.what == "potion" then
        local potion = findPotion()
        if potion then
            return { kind = "item", id = potion.id, label = potion.name, icon = potion.icon }
        end
        return nil, "no healing potion or Healthstone in your bags"
    elseif entry.what == "manapotion" then
        -- the best mana potion this level can drink
        local potion = bestInBags(MANA_POTIONS)
        if potion then
            return { kind = "item", id = potion.id, label = potion.name, icon = potion.icon }
        end
        return nil, "no mana potion in your bags"
    elseif entry.what == "trinket" then
        local trinket, why = findTrinket(entry.slot)
        if trinket then
            return { kind = "trinket", id = trinket.id, label = trinket.name, icon = trinket.icon, slot = entry.slot }
        end
        return nil, why or "no trinket"
    elseif entry.what == "spell" then
        local spell = findSpell(entry.name)
        if spell then
            return { kind = "spell", id = spell.id, label = spell.name, icon = spell.icon }
        end
        return nil, "this character doesn't know it"
    elseif entry.what == "item" then
        local item = findItem(entry.name)
        if item then
            return { kind = "item", id = item.id, label = item.name, icon = item.icon }
        end
        return nil, "not in your bags"
    end
    return nil, "unknown kind of entry"
end

local checkBuffs
-- REQUESTS: changes made to the bar on Sid's behalf from outside the game (by editing this
-- file). Each has its own id and is applied once, at the first layout after a /reload, for
-- the named character (every character when no name is given). One that has been applied
-- is never applied again, so taking the entry off in game with /rbar remove sticks.
-- add = { what = "spell" | "item" | "manapotion", name = ..., trigger = "health" | "mana" | "pet" | "control" | "none", pct = ... }
-- position = where in the list it goes (the end when left out)
local REQUESTS = {
    -- 2026-12-24: Vampiric Embrace on the bar, lit at 50% health or less
    { id = 1, character = "Catchyou Juju", add = { what = "spell", name = "Vampiric Embrace", trigger = "health", pct = 50 } },
    -- 2026-12-24: the best mana potion in the bags, right after the healing potion, lit at 20% mana or less
    { id = 2, character = "Catchyou Juju", position = 2, add = { what = "manapotion", trigger = "mana", pct = 20 } },
    -- 2026-12-26: Silence at the end of the bar, no trigger (shown while the Shadow talents know it)
    { id = 3, character = "Catchyou Juju", add = { what = "spell", name = "Silence", trigger = "none" } },
    -- 2027-01-02: the Hunter's best mana potion, right after the healing potion, lit at 20% mana or less
    { id = 4, character = "Nyra Nightstar", position = 2, add = { what = "manapotion", trigger = "mana", pct = 20 } },
}
local validSlots
local requestsDone = false
local function applyRequests()
    requestsDone = true
    -- In Forever a character has a first name and a surname ("Catchyou" and "Juju"), and
    -- UnitName gives them as two values. A request may name either the first name or both.
    local names = {}
    if UnitName then
        local ok, first, surname = pcall(UnitName, "player")
        if ok and type(first) == "string" and not hidden(first) then
            names[first] = true
            if type(surname) == "string" and not hidden(surname) and surname ~= "" then
                names[first .. " " .. surname] = true
            end
        end
    end
    if type(db.applied) ~= "table" then
        db.applied = {}
    end
    for _, request in ipairs(REQUESTS) do
        if type(request) == "table" and request.id ~= nil and not db.applied[request.id]
            and (request.character == nil or names[request.character]) then
            local entry = request.add
            if type(entry) == "table" and validSlots({ entry }) then
                local have = false
                for _, existing in ipairs(db.slots) do
                    if existing.what == entry.what and existing.name == entry.name and existing.slot == entry.slot then
                        have = true
                    end
                end
                if not have then
                    local at = #db.slots + 1
                    if type(request.position) == "number" then
                        at = math.max(1, math.min(at, math.floor(request.position)))
                    end
                    table.insert(db.slots, at, { what = entry.what, name = entry.name, slot = entry.slot, trigger = entry.trigger, pct = entry.pct })
                end
            end
            db.applied[request.id] = true
        end
    end
end

local waitingForCombatEnd = false
local function layout()
    if inCombat() then
        waitingForCombatEnd = true
        return
    end
    if not requestsDone then
        applyRequests()
    end
    if not bar then
        bar = CreateFrame("Frame", "ReadyBarFrame", UIParent)
        bar:SetMovable(true)
        bar:SetClampedToScreen(true)
    end
    needItemInfo = false
    local items = {}
    skipped = {}
    if db.on then
        for index, entry in ipairs(db.slots) do
            local found, why = resolve(entry)
            if found then
                found.entry, found.index = entry, index
                items[#items + 1] = found
            else
                skipped[#skipped + 1] = { index = index, label = entryLabel(entry), why = why }
            end
        end
    end
    for position, item in ipairs(items) do
        local b = buttons[position] or newButton(position)
        b.kind, b.id, b.label, b.slot, b.entry, b.index = item.kind, item.id, item.label, item.slot, item.entry, item.index
        if item.kind == "spell" then
            -- cast as from an action bar: on your target when the spell needs one
            setAction(b, { type = "spell", spell = item.label })
        elseif item.kind == "trinket" then
            setAction(b, { type = "item", item = tostring(item.slot), unit = "player" })   -- by its equipment slot
        else
            setAction(b, { type = "item", item = "item:" .. item.id, unit = "player" })
        end
        if item.kind ~= "item" then
            b.text:SetText("")
            setGrey(b, false)
        end
        b.icon:SetTexture(item.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", bar, "TOPLEFT", (position - 1) * (SIZE + GAP), 0)
        b:Show()
        attachGlow(b.glow, b, SIZE)
    end
    for position = #items + 1, #buttons do
        buttons[position]:Hide()
        setGlow(buttons[position].glow, 0)
    end
    shown = #items
    local scale = barScale()
    bar.scale = scale
    bar:SetScale(scale)
    bar:SetSize(math.max(1, #items) * (SIZE + GAP) - GAP, SIZE)
    if not bar.moving then
        placeBar()
    end
    bar:SetShown(#items > 0)

    -- the healing potion's button on your own action bars, if wanted
    barTarget, barTargetName, barPct = nil, nil, nil
    if db.on and db.actionbar then
        for _, entry in ipairs(db.slots) do
            if entry.what == "potion" and entry.trigger == "health" then
                barPct = entry.pct
                barTarget, barTargetName = findBarButton()
                break
            end
        end
    end
    if barTarget then
        barGlow = barGlow or makeGlow()
        local width = barTarget.GetWidth and barTarget:GetWidth()
        attachGlow(barGlow, barTarget, width)
    elseif barGlow then
        barGlow.on = nil
        barGlow:Hide()
        setGlow(barGlow, 0)
    end

    refresh()
    updateAll()
    if checkBuffs then
        checkBuffs()
    end
end

local pending = false
local function layoutSoon()
    if pending then
        return
    end
    pending = true
    C_Timer.After(0.5, function()
        pending = false
        layout()
        if needItemInfo then
            layoutSoon()   -- some items weren't loaded yet
        end
    end)
end

-- The count of loss-of-control effects is read ten times a second, so the glow goes out
-- on time even if the game sends no event for it
local poller = CreateFrame("Frame")
local sinceLast = 0
poller:SetScript("OnUpdate", function(_, elapsed)
    sinceLast = sinceLast + (elapsed or 0)
    if sinceLast >= 0.1 then
        sinceLast = 0
        if shown > 0 then
            updateControl()
        end
    end
end)

---------------------------------------------------------------------------------------
-- The buff row: long buffs that are missing or about to run out. Out of combat only.
---------------------------------------------------------------------------------------
-- a group version counts for the single one
local ALSO = {
    ["power word: fortitude"] = "prayer of fortitude",
    ["divine spirit"] = "prayer of spirit",
    ["shadow protection"] = "prayer of shadow protection",
    ["mark of the wild"] = "gift of the wild",
    ["arcane intellect"] = "arcane brilliance",
}
local CLASS_BUFFS = {
    PRIEST = { "Power Word: Fortitude", "Divine Spirit", "Inner Fire" },
    DRUID = { "Mark of the Wild", "Thorns" },
    MAGE = { "Arcane Intellect" },
    HUNTER = { "Aspect of the Hawk", "Trueshot Aura" },
}
-- A Hunter wears one aspect at a time, so any aspect counts for the one on the list: the
-- icon is there only while no aspect is up at all.
local ASPECT = "aspect of the "
-- The names the game gives the buff from stat food (most foods say "Well Fed", some name
-- the stat instead), and the names of the one you carry while you are still sitting and eating.
local WELL_FED = { "increased agility", "increased intellect", "increased spirit", "increased stamina",
    "increased strength", "mana regeneration", "well fed" }
local EATING = { "food", "food & drink", "refreshment" }
local RESTED = { aura = "well-rested", bag = "Cozy Sleeping Bag", stacks = 3 }
local OILS = { "wizard oil", "mana oil" }
-- a Rogue's poisons: the first kind in your bags is the starting choice for either hand
local POISONS = { "instant poison", "deadly poison", "crippling poison", "wound poison", "mind-numbing poison" }
-- each hand: its equipment slot, where its last choice is kept, and the name of its choice list
local HANDS = {
    main = { slot = 16, key = "oil", kind = "oil", word = "main-hand", enum = "MainHand", legacy = 0 },
    off = { slot = 17, key = "offhand", kind = "offhand", word = "off-hand", enum = "OffHand", legacy = 4 },
}
local function handOf(entry)
    return HANDS[entry.hand == "off" and "off" or "main"]
end
local function coatings()
    if playerClass() == "ROGUE" then
        return POISONS, "poison"
    end
    return OILS, "wizard oil or mana oil"
end
local LEVEL_CAP = 60

local function defaultBuffs()
    local list = {}
    local class = playerClass()
    if class == "HUNTER" then
        list[#list + 1] = { kind = "pet" }
    end
    for _, name in ipairs(CLASS_BUFFS[class or ""] or {}) do
        list[#list + 1] = { kind = "spell", name = name }
    end
    list[#list + 1] = { kind = "food" }
    list[#list + 1] = { kind = "rested" }
    list[#list + 1] = { kind = "weapon" }
    if class == "ROGUE" then
        list[#list + 1] = { kind = "weapon", hand = "off" }
    end
    return list
end

-- Your own buffs: lower-case name -> seconds left (0 = no end), and stacks. The game
-- refuses the read while it hides buffs (in combat): then the last lists are kept.
local auras, auraStacks = {}, {}
local function scanAuras()
    if not (C_UnitAuras and C_UnitAuras.GetAuraDataByIndex) then
        return false
    end
    local found, stacks = {}, {}
    local now = GetTime and plain(GetTime()) or 0
    for index = 1, 40 do
        local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, "player", index, "HELPFUL")
        if not ok or hidden(aura) then
            return false
        end
        if type(aura) ~= "table" then
            break
        end
        local okName, name = pcall(function()
            return aura.name
        end)
        if not okName or hidden(name) then
            return false
        end
        if type(name) == "string" then
            local expires = plain(aura.expirationTime)
            found[name:lower()] = expires and expires > 0 and math.max(0, expires - now) or 0
            stacks[name:lower()] = plain(aura.applications)
        end
    end
    auras, auraStacks = found, stacks
    return true
end

-- the longest-running of some buffs: seconds left (0 = no end), or nil when you have none
local function longest(names)
    local best
    for _, name in ipairs(names) do
        local left = auras[name]
        if left then
            if left == 0 then
                return 0
            end
            if not best or left > best then
                best = left
            end
        end
    end
    return best
end

-- the same for every buff whose name begins with some words (a Hunter's aspects)
local function longestBeginning(words)
    local best
    for name, left in pairs(auras) do
        if name:sub(1, #words) == words then
            if left == 0 then
                return 0
            end
            if not best or left > best then
                best = left
            end
        end
    end
    return best
end

-- riding or on a flight path: the pet is put away by the game, not lost
local function riding()
    if IsMounted then
        local ok, mounted = pcall(IsMounted)
        if ok and isTrue(mounted) then
            return true
        end
    end
    if UnitOnTaxi then
        local ok, onTaxi = pcall(UnitOnTaxi, "player")
        if ok and isTrue(onTaxi) then
            return true
        end
    end
    return false
end

-- The food you ate last is the default. Eating from your bags or from an action button
-- counts too, but only once the game shows you eating: the same right-click sells the
-- food at a merchant and moves it at the bank.
local pendingFood
local EATING_WAIT = 5
local function usedItem(id)
    id = plain(id)
    if not id or db.food == false then
        return
    end
    if givesWellFed(id) then
        local name = itemInfo(id)
        if name then
            pendingFood = { name = name, at = GetTime and plain(GetTime()) or 0 }
        end
    end
end
local function settleFood()
    if not pendingFood then
        return
    end
    if longest(EATING) then
        if db.food ~= false then
            db.food = pendingFood.name
        end
        pendingFood = nil
    elseif (GetTime and plain(GetTime()) or 0) - pendingFood.at > EATING_WAIT then
        pendingFood = nil      -- sold, moved or interrupted: not eaten
    end
end
if hooksecurefunc then
    -- after the game's own function has run; never changes what it does
    if C_Container and C_Container.UseContainerItem and C_Container.GetContainerItemID then
        pcall(hooksecurefunc, C_Container, "UseContainerItem", function(bag, slot)
            pcall(function()
                local ok, id = pcall(C_Container.GetContainerItemID, bag, slot)
                if ok then
                    usedItem(id)
                end
            end)
        end)
    end
    if UseAction and GetActionInfo then
        pcall(hooksecurefunc, "UseAction", function(slot)
            pcall(function()
                local ok, kind, id = pcall(GetActionInfo, slot)
                if ok and kind == "item" then
                    usedItem(id)
                end
            end)
        end)
    end
end

-- What is on a weapon for a while: an oil, a stone, a poison. The game has two calls for
-- it, and each is wrapped here to answer the same way: a list with the seconds left on
-- every coating it found (0 for one with no end, an empty list for a bare weapon), nil
-- when this client doesn't have the call, false when the game keeps the answer hidden.
-- Not told apart yet: in Forever a stone and a poison share a weapon, and a stone alone
-- counts here as a coated weapon.

-- one entry of the newer call's list: the seconds left when it is a coating, nil when it
-- is nothing or an enchanter's lasting work, false when the game hides it
local function coatingSeconds(enchant, lasting)
    if type(enchant) ~= "table" then
        return nil
    end
    local has = enchant.hasEnchant
    if hidden(has) then
        return false
    end
    if not has or (lasting ~= nil and plain(enchant.enchantType) == lasting) then
        return nil
    end
    return (plain(enchant.timeLeft) or 0) / 1000
end
-- the newer call: everything on one weapon, an enchanter's lasting work among it
local function coatingsListed(hand)
    local ask = C_Item and C_Item.GetWeaponEnchantInfo
    local slot = Enum and Enum.WeaponSlot and Enum.WeaponSlot[hand.enum]
    if not ask or slot == nil then
        return nil
    end
    local ok, enchants = pcall(ask, slot)
    enchants = ok and readable(enchants, "table")
    if not enchants then
        return nil
    end
    local lasting = Enum.ItemEnchantType and Enum.ItemEnchantType.Permanent
    local found = {}
    for _, enchant in pairs(enchants) do
        local seconds = coatingSeconds(enchant, lasting)
        if seconds == false then
            return false
        end
        found[#found + 1] = seconds   -- nil (not a coating) adds nothing
    end
    return found
end
-- the older call: one answer for both hands, four values each (has one, milliseconds left, ...)
local function coatingsOldCall(hand)
    if not GetWeaponEnchantInfo then
        return nil
    end
    local answer = { pcall(GetWeaponEnchantInfo) }
    local has, milliseconds = answer[2 + hand.legacy], answer[3 + hand.legacy]
    if not answer[1] or hidden(has) then
        return false
    end
    if not has then
        return {}
    end
    return { (plain(milliseconds) or 0) / 1000 }
end
local COATING_CALLS = { coatingsListed, coatingsOldCall }

-- seconds left of the longest coating on a hand's weapon (0 = no end), nil when the weapon
-- is bare, false when the game doesn't say. hand: one of HANDS (the main hand without it).
local function weaponBuffLeft(hand)
    hand = hand or HANDS.main
    for _, ask in ipairs(COATING_CALLS) do
        local found = ask(hand)
        if found == false then
            return false
        elseif found then
            local most
            for _, seconds in ipairs(found) do
                if seconds == 0 then
                    return 0
                end
                if not most or seconds > most then
                    most = seconds
                end
            end
            return most
        end
    end
    return false
end

-- "45s" under a minute, whole minutes rounded up from there ("2m" for 90 seconds)
local function timeText(seconds)
    local amount, unit = math.floor(seconds), "s"
    if seconds >= 60 then
        amount, unit = math.ceil(seconds / 60), "m"
    end
    return amount .. unit
end

local function buffLabel(entry)
    if entry.kind == "food" then
        local chosen = db.food ~= false and preferred(foodsInBags(), db.food)
        return "Well Fed" .. (chosen and (" (" .. chosen.name .. ")") or (type(db.food) == "string" and (" (" .. db.food .. ")") or ""))
    elseif entry.kind == "rested" then
        return "Well-Rested (" .. RESTED.bag .. ")"
    elseif entry.kind == "pet" then
        return "pet (Call Pet when it is away, Revive Pet when it is dead)"
    elseif entry.kind == "weapon" then
        if playerClass() == "ROGUE" then
            return handOf(entry).word .. " poison"
        end
        return "weapon oil"
    end
    return tostring(entry.name)
end

-- How one entry stands. Returns "ok", "skip" with the reason it isn't checked, or "need"
-- with what to show: { label, icon, text, detail, action }
local function judge(entry, warn)
    -- `counted`: an item that is used up but has no other choices (a named item, an elixir)
    local function need(left, label, icon, action, extra, choices, choiceKind, chosen, counted)
        local text, detail = "", "Missing"
        if left then
            text, detail = timeText(left), "Runs out in " .. timeText(left)
        end
        return "need", { label = label, icon = icon, text = text, detail = detail, action = action, extra = extra,
            choices = choices, choiceKind = choiceKind, chosenID = chosen and chosen.id,
            countID = (counted or chosen) and (counted or chosen).id }
    end
    local function fine(left)
        return left and (left == 0 or left >= warn)
    end
    if entry.kind == "spell" then
        local spell = findSpell(entry.name)
        if not spell then
            return "skip", "this character doesn't know it"
        end
        local lower = spell.name:lower()
        local left = longest({ lower, ALSO[lower] })
        local extra
        if lower:sub(1, #ASPECT) == ASPECT then
            left = left or longestBeginning(ASPECT)
            extra = "No aspect is up"
        end
        if fine(left) then
            return "ok"
        end
        return need(left, spell.name, spell.icon, { type = "spell", spell = spell.name, unit = "player" }, extra)
    elseif entry.kind == "pet" then
        if playerClass() ~= "HUNTER" then
            return "skip", "only a Hunter's pet is looked at"
        end
        if riding() then
            return "skip", "riding"
        end
        if petAlive() then
            return "ok"
        end
        -- a dead pet that still lies there is the only one the game shows as dead
        local okExists, exists = pcall(UnitExists, "pet")
        local dead = okExists and isTrue(exists)
        local spell = findSpell(dead and "Revive Pet" or "Call Pet")
        if not spell then
            return "skip", "this character doesn't know " .. (dead and "Revive Pet" or "Call Pet")
        end
        return need(nil, spell.name, spell.icon, { type = "spell", spell = spell.name, unit = "player" },
            dead and "Your pet is dead" or "Your pet is not with you")
    elseif entry.kind == "food" then
        if db.food == false then
            return "skip", "turned off (/rbar buff food auto turns it on again)"
        end
        local foods = foodsInBags()
        local item = preferred(foods, db.food)
        if type(db.food) == "string" and not (item and item.lower == db.food:lower()) then
            -- a food you named yourself counts even if its tooltip couldn't be read
            item = findItem(db.food) or item
        end
        if not item then
            -- also when the food you ate last has run out: nothing to click, so nothing shown
            return "skip", "no food that gives Well Fed in your bags"
        end
        if longest(EATING) then
            return "ok"   -- eating right now
        end
        local left = longest(WELL_FED)
        if fine(left) then
            return "ok"
        end
        return need(left, "Well Fed", item.icon, { type = "item", item = "item:" .. item.id, unit = "player" }, "Eat " .. item.name, foods, "food", item)
    elseif entry.kind == "rested" then
        local bag = findItem(RESTED.bag)
        if not bag then
            return "skip", "no " .. RESTED.bag .. " in your bags"
        end
        local level = UnitLevel and plain(UnitLevel("player"))
        if level and level >= LEVEL_CAP then
            return "skip", "no experience to gain at level " .. LEVEL_CAP
        end
        local left = auras[RESTED.aura]
        local stacks = left and math.max(1, auraStacks[RESTED.aura] or 1)
        local short = stacks and stacks < RESTED.stacks
        if fine(left) and not short then
            return "ok"
        end
        local status, info = need(left and not fine(left) and left or nil, "Well-Rested", bag.icon,
            { type = "item", item = "item:" .. bag.id, unit = "player" }, "Rest in your " .. bag.name .. ": a minute for each stack, up to " .. RESTED.stacks)
        if left and short then
            info.text = stacks .. "/" .. RESTED.stacks
            info.detail = stacks .. " of " .. RESTED.stacks .. " stacks"
        end
        return status, info
    elseif entry.kind == "weapon" then
        local hand = handOf(entry)
        local wanted, words = coatings()
        local oils = allInBags(wanted)
        local oil = preferred(oils, db[hand.key])
        if not oil then
            return "skip", "no " .. words .. " in your bags"
        end
        local okWeapon, weapon = pcall(GetInventoryItemID, "player", hand.slot)
        weapon = okWeapon and plain(weapon)
        if not weapon then
            return "skip", "no " .. hand.word .. " weapon"
        end
        if hand == HANDS.off and C_Item and C_Item.GetItemInfoInstant then
            -- a shield or a held item takes no coating (item class 2 = weapons)
            local okClass, _, _, _, _, _, class = pcall(C_Item.GetItemInfoInstant, weapon)
            if okClass and plain(class) and class ~= 2 then
                return "skip", "no weapon in the off hand"
            end
        end
        local left = weaponBuffLeft(hand)
        if left == false then
            return "skip", "the game doesn't say what is on your weapon right now"
        end
        if fine(left) then
            return "ok"
        end
        return need(left, oil.name, oil.icon, { type = "macro", macrotext = "/use " .. oil.name .. "\n/use " .. hand.slot }, "Puts " .. oil.name .. " on your " .. hand.word .. " weapon", oils, hand.kind, oil)
    elseif entry.kind == "item" then
        local item = findItem(entry.name)
        if not item then
            return "skip", "not in your bags"
        end
        local left = longest({ entry.aura or item.name:lower() })
        if fine(left) then
            return "ok"
        end
        return need(left, item.name, item.icon, { type = "item", item = "item:" .. item.id, unit = "player" }, "Use " .. item.name, nil, nil, nil, item)
    end
    return "skip", "unknown kind of entry"
end

local buffRow
local buffButtons = {}
local buffShown = 0
local buffState = {}      -- per entry index: { status, info or reason }
local buffSignature

-- The other choices for an icon (your other foods, your other oils) open above it when the
-- mouse rests on it for a second. The one you used last is the default from then on.
local flyout, flyOwner
local flyButtons = {}
local hoverToken = 0
local HOVER_SECONDS, AWAY_SECONDS = 1, 0.4

local function closeFlyout()
    hoverToken = hoverToken + 1
    flyOwner = nil
    if flyout and not inCombat() then
        flyout:Hide()      -- in combat the whole row is hidden by the game already
    end
end

local function flyTooltip(self)
    if not GameTooltip then
        return
    end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    if not (self.choice and GameTooltip.SetItemByID and pcall(GameTooltip.SetItemByID, GameTooltip, self.choice.id)) then
        GameTooltip:SetText(self.choice and self.choice.name or "?")
    end
    GameTooltip:AddLine("Ready Bar: click to use this one (the one you used last is the default)", 1, 0.82, 0.1)
    GameTooltip:Show()
end

local function choiceAction(kind, choice)
    if kind == "oil" or kind == "offhand" then
        return { type = "macro", macrotext = "/use " .. choice.name .. "\n/use " .. (kind == "offhand" and 17 or 16) }
    end
    return { type = "item", item = "item:" .. choice.id, unit = "player" }
end

local function openFlyout(owner)
    if inCombat() or not buffRow or type(owner.choices) ~= "table" then
        return
    end
    local others = {}
    for _, choice in ipairs(owner.choices) do
        if choice.id ~= owner.chosenID then
            others[#others + 1] = choice
        end
    end
    if #others == 0 then
        return
    end
    if not flyout then
        flyout = CreateFrame("Frame", "ReadyBarFlyout", buffRow)
        if flyout.SetFrameStrata then
            flyout:SetFrameStrata("DIALOG")
        end
        -- closes a moment after the mouse has left both the icon and the choices
        flyout.away = 0
        flyout:SetScript("OnUpdate", function(self, elapsed)
            if flyOwner and ((flyOwner.IsMouseOver and flyOwner:IsMouseOver()) or (self.IsMouseOver and self:IsMouseOver())) then
                self.away = 0
                return
            end
            self.away = self.away + (elapsed or 0)
            if self.away >= AWAY_SECONDS then
                closeFlyout()
            end
        end)
    end
    for position, choice in ipairs(others) do
        local b = flyButtons[position]
        if not b then
            b = makeButton("ReadyBarFlyoutButton" .. position, flyout, flyTooltip)
            b:SetScript("PostClick", function(self, _, down)
                if self.choice then
                    if self.choiceKind == "oil" or self.choiceKind == "offhand" then
                        db[self.choiceKind] = self.choice.name
                    else
                        db.food = self.choice.name
                    end
                end
                if not down then
                    closeFlyout()
                end
            end)
            flyButtons[position] = b
        end
        local action = choiceAction(owner.choiceKind, choice)
        for _, key in ipairs({ "type", "spell", "item", "macrotext", "unit" }) do
            b:SetAttribute(key, action[key])
        end
        b.choice, b.choiceKind = choice, owner.choiceKind
        b.icon:SetTexture(choice.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
        if C_Item and C_Item.GetItemCount then
            local ok, count = pcall(C_Item.GetItemCount, choice.id)
            b.text:SetText(ok and count or "")
        end
        b:ClearAllPoints()
        b:SetPoint("BOTTOM", flyout, "BOTTOM", 0, (position - 1) * (SIZE + GAP))
        b:Show()
    end
    for position = #others + 1, #flyButtons do
        flyButtons[position]:Hide()
    end
    flyout:SetSize(SIZE, #others * (SIZE + GAP) - GAP)
    flyout:ClearAllPoints()
    flyout:SetPoint("BOTTOM", owner, "TOP", 0, GAP)
    flyout.away = 0
    flyout:Show()
    flyOwner = owner
end

local function buffTooltip(self)
    local several = type(self.choices) == "table" and #self.choices > 1
    if several then
        -- a second of resting on the icon opens the other choices
        hoverToken = hoverToken + 1
        local token = hoverToken
        C_Timer.After(HOVER_SECONDS, function()
            if token == hoverToken and not inCombat() and (not self.IsMouseOver or self:IsMouseOver()) and (not self.IsVisible or self:IsVisible()) then
                openFlyout(self)
            end
        end)
    end
    if not GameTooltip then
        return
    end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(self.label or "?")
    GameTooltip:AddLine(self.detail or "", 1, 1, 1)
    if self.extra then
        GameTooltip:AddLine(self.extra, 0.6, 0.6, 0.6)
    end
    if several then
        GameTooltip:AddLine(("%d others in your bags: keep the mouse here a moment"):format(#self.choices - 1), 0.6, 0.6, 0.6)
    end
    GameTooltip:AddLine(self.usable and "Ready Bar: click to fix it" or "Ready Bar: nothing to click", 1, 0.82, 0.1)
    GameTooltip:Show()
end

-- Looks at your buffs and shows what is missing or running out. Out of combat only.
function checkBuffs()
    if inCombat() or not bar then
        return
    end
    if not buffRow then
        -- above the bar; hidden in combat by the game itself, since nothing here can change then
        buffRow = CreateFrame("Frame", "ReadyBarBuffRow", UIParent, "SecureHandlerStateTemplate")
        buffRow:SetSize(SIZE, SIZE)
        buffRow:SetPoint("BOTTOMLEFT", bar, "TOPLEFT", 0, GAP)
        RegisterStateDriver(buffRow, "visibility", "[combat] hide; show")
    end
    if type(db.buffs) ~= "table" then
        db.buffs = defaultBuffs()
    end
    scanAuras()
    settleFood()
    local warn = (plain(db.warn) or 3) * 60
    local needs, parts = {}, {}
    buffState = {}
    if db.on then
        for index, entry in ipairs(db.buffs) do
            local status, info = judge(entry, warn)
            buffState[index] = { status = status, info = info }
            if status == "need" then
                info.index = index
                needs[#needs + 1] = info
                local a = info.action
                parts[#parts + 1] = index .. ":" .. tostring(info.icon) .. ":" .. (a and (a.type .. tostring(a.spell or a.item or a.macrotext)) or "-")
            end
        end
    end
    local signature = table.concat(parts, "|") .. "@" .. tostring(bar.scale)
    if signature ~= buffSignature then
        buffSignature = signature
        closeFlyout()
        buffRow:SetScale(bar.scale or 1)
        for position, info in ipairs(needs) do
            local b = buffButtons[position]
            if not b then
                b = makeButton("ReadyBarBuff" .. position, buffRow, buffTooltip)
                -- eaten or put on from the icon itself: that one is the default now
                b:SetScript("PostClick", function(self)
                    if not self.usable or not self.choiceKind or type(self.choices) ~= "table" or (IsAltKeyDown and IsAltKeyDown()) then
                        return
                    end
                    for _, choice in ipairs(self.choices) do
                        if choice.id == self.chosenID then
                            if self.choiceKind == "oil" or self.choiceKind == "offhand" then
                                db[self.choiceKind] = choice.name
                            elseif db.food ~= false then
                                db.food = choice.name
                            end
                            break
                        end
                    end
                end)
                b:SetScript("OnLeave", function()
                    if GameTooltip then
                        GameTooltip:Hide()
                    end
                    if not flyOwner then
                        hoverToken = hoverToken + 1   -- left before the second was up
                    end
                end)
                -- the time left, for an icon whose corner shows how many are left
                b.time = b.top:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
                b.time:SetPoint("TOPLEFT", 4, -4)
                buffButtons[position] = b
            end
            setAction(b, info.action)
            b.icon:SetTexture(info.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
            setGrey(b, info.action == nil)   -- grey: nothing in your bags to fix it with
            b:ClearAllPoints()
            b:SetPoint("BOTTOMLEFT", buffRow, "BOTTOMLEFT", (position - 1) * (SIZE + GAP), 0)
            b:Show()
        end
        for position = #needs + 1, #buffButtons do
            buffButtons[position]:Hide()
        end
        buffShown = #needs
    end
    -- the words change every second; the buttons only when the list does
    for position, info in ipairs(needs) do
        local b = buffButtons[position]
        b.label, b.detail, b.extra, b.usable = info.label, info.detail, info.extra, info.action ~= nil
        b.choices, b.choiceKind, b.chosenID = info.choices, info.choiceKind, info.chosenID
        if info.countID then
            -- something from your bags: how many uses are left in the corner, as on the
            -- action bars, and the time left above it
            b.text:SetText(usesLeft(info.countID))
            b.time:SetText(info.text)
        else
            b.text:SetText(info.text)
            b.time:SetText("")
        end
    end
end

-- once a second out of combat: the time left counts down, and a buff that runs out shows up
local buffTicker = CreateFrame("Frame")
local sinceBuffs = 0
buffTicker:SetScript("OnUpdate", function(_, elapsed)
    sinceBuffs = sinceBuffs + (elapsed or 0)
    if sinceBuffs >= 1 then
        sinceBuffs = 0
        checkBuffs()
    end
end)

---------------------------------------------------------------------------------------
-- What the game says when you lose control of your character, kept for /rbar probe
---------------------------------------------------------------------------------------
local PROBE_FIELDS = { kind = "locType", text = "displayText", spell = "spellID", left = "timeRemaining",
    display = "displayType", priority = "priority" }
local function recordLossOfControl(event)
    if type(db.probe) ~= "table" then
        db.probe = {}
    end
    local entry = { event = event, combat = inCombat() }
    local function call(fn, ...)
        if not fn then
            return "no API"
        end
        local ok, value = pcall(fn, ...)
        if ok then
            return show(value), value
        end
        return "error"
    end
    entry.control = call(HasFullControl)
    entry.count = call(C_LossOfControl and C_LossOfControl.GetActiveLossOfControlDataCount)
    local data
    entry.call, data = call(C_LossOfControl and C_LossOfControl.GetActiveLossOfControlData, 1)
    if entry.call ~= "no API" and entry.call ~= "error" and entry.call ~= "hidden" and type(data) == "table" then
        entry.call = "ok"
        for key, field in pairs(PROBE_FIELDS) do
            local ok, value = pcall(function()
                return data[field]
            end)
            entry[key] = ok and show(value) or "error"
        end
    end
    table.insert(db.probe, 1, entry)
    while #db.probe > 12 do
        table.remove(db.probe)
    end
end

---------------------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------------------
function validSlots(list)
    if type(list) ~= "table" then
        return false
    end
    for _, entry in ipairs(list) do
        if type(entry) ~= "table" or type(entry.what) ~= "string" or not TRIGGERS[entry.trigger or ""] then
            return false
        end
        if (entry.what == "spell" or entry.what == "item") and type(entry.name) ~= "string" then
            return false
        end
        if entry.what == "trinket" and entry.slot ~= 13 and entry.slot ~= 14 then
            return false
        end
    end
    return true
end

local events = CreateFrame("Frame")
-- everything the bar listens to, by what it is for; a name this client doesn't know is passed over
local LISTEN_TO = {
    "ADDON_LOADED", "PLAYER_ENTERING_WORLD", "UI_SCALE_CHANGED",                                    -- starting up
    "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED",                                                -- combat begins and ends
    "BAG_UPDATE_DELAYED", "GET_ITEM_INFO_RECEIVED", "PLAYER_EQUIPMENT_CHANGED",                     -- what you carry and wear
    "SPELLS_CHANGED", "ACTIVE_TALENT_GROUP_CHANGED", "PLAYER_LEVEL_UP",                             -- what you know
    "ACTIONBAR_SLOT_CHANGED", "UPDATE_BONUS_ACTIONBAR",                                             -- your own action bars
    "SPELL_UPDATE_COOLDOWN", "BAG_UPDATE_COOLDOWN",                                                 -- cooldowns
    "LOSS_OF_CONTROL_ADDED", "LOSS_OF_CONTROL_UPDATE", "PLAYER_CONTROL_LOST", "PLAYER_CONTROL_GAINED",
}
for _, name in ipairs(LISTEN_TO) do
    pcall(events.RegisterEvent, events, name)
end
local UNIT_EVENTS = { UNIT_HEALTH = "health", UNIT_MAXHEALTH = "health", UNIT_POWER_UPDATE = "mana", UNIT_MAXPOWER = "mana",
    UNIT_AURA = "buffs", UNIT_INVENTORY_CHANGED = "buffs" }
for name, kind in pairs(UNIT_EVENTS) do
    if events.RegisterUnitEvent then
        if kind == "health" then
            pcall(events.RegisterUnitEvent, events, name, "player", "pet")   -- the pet's health too
        else
            pcall(events.RegisterUnitEvent, events, name, "player")
        end
    else
        pcall(events.RegisterEvent, events, name)
    end
end
-- the pet comes, goes or changes
if events.RegisterUnitEvent then
    pcall(events.RegisterUnitEvent, events, "UNIT_PET", "player")
else
    pcall(events.RegisterEvent, events, "UNIT_PET")
end
local CONTROL_EVENTS = { LOSS_OF_CONTROL_ADDED = true, LOSS_OF_CONTROL_UPDATE = true, PLAYER_CONTROL_LOST = true, PLAYER_CONTROL_GAINED = true }
events:SetScript("OnEvent", function(_, event, arg)
    if event == "ADDON_LOADED" then
        if arg ~= ADDON then
            return
        end
        if type(ReadyBarDB) ~= "table" then
            ReadyBarDB = {}
        end
        db = ReadyBarDB
        for key, value in pairs(DEFAULTS) do
            if type(db[key]) ~= type(value) then
                db[key] = value
            end
        end
        if not validSlots(db.slots) then
            db.slots = defaultSlots()
        end
        if db.scale ~= nil and not (plain(db.scale) and db.scale >= 0.5 and db.scale <= 2) then
            db.scale = nil
        end
        if db.warn < 1 or db.warn > 30 then
            db.warn = DEFAULTS.warn
        end
        if db.food ~= nil and db.food ~= false and type(db.food) ~= "string" then
            db.food = nil
        end
        if db.oil ~= nil and type(db.oil) ~= "string" then
            db.oil = nil
        end
        if db.offhand ~= nil and type(db.offhand) ~= "string" then
            db.offhand = nil
        end
        if db.buffs ~= nil then
            local good = type(db.buffs) == "table"
            for _, entry in ipairs(good and db.buffs or {}) do
                if type(entry) ~= "table" or type(entry.kind) ~= "string"
                    or ((entry.kind == "spell" or entry.kind == "item") and type(entry.name) ~= "string") then
                    good = false
                end
            end
            if not good then
                db.buffs = nil   -- the starting list is made again
            end
        end
        -- a Rogue's list from before 0.4.0 has no off hand: added once, after the main hand
        -- (taken off again with /rbar buff remove, it stays off)
        if type(db.buffs) == "table" and not db.offhandAdded and playerClass() == "ROGUE" then
            local main, off
            for index, entry in ipairs(db.buffs) do
                if entry.kind == "weapon" then
                    if entry.hand == "off" then
                        off = index
                    else
                        main = index
                    end
                end
            end
            if main and not off then
                table.insert(db.buffs, main + 1, { kind = "weapon", hand = "off" })
            end
        end
        if playerClass() == "ROGUE" then
            db.offhandAdded = true
        end
        -- A Hunter's lists from before 0.6.0 get the Hunter's entries once (taken off again in
        -- game, they stay off). Another class's starting skill, which a Hunter can never
        -- learn, goes: a list copied from another character brings those along.
        if playerClass() == "HUNTER" and not db.hunterAdded then
            db.hunterAdded = true
            local foreign = {}
            for class, list in pairs(CLASS_SLOTS) do
                if class ~= "HUNTER" then
                    for _, entry in ipairs(list) do
                        foreign[entry.name] = true
                    end
                end
            end
            for index = #db.slots, 1, -1 do
                if db.slots[index].what == "spell" and foreign[db.slots[index].name] then
                    table.remove(db.slots, index)
                end
            end
            for _, wanted in ipairs(CLASS_SLOTS.HUNTER) do
                local have, at = false, #db.slots + 1
                for index, entry in ipairs(db.slots) do
                    if entry.what == wanted.what and entry.name == wanted.name then
                        have = true
                    end
                    if entry.what == "trinket" and index < at then
                        at = index     -- before the trinkets, as in the starting list
                    end
                end
                if not have then
                    table.insert(db.slots, at, { what = wanted.what, name = wanted.name, trigger = wanted.trigger, pct = wanted.pct })
                end
            end
            if type(db.buffs) == "table" then
                local at = 1
                local function add(wanted)
                    for _, entry in ipairs(db.buffs) do
                        if entry.kind == wanted.kind and entry.name == wanted.name then
                            return
                        end
                    end
                    table.insert(db.buffs, at, wanted)
                    at = at + 1
                end
                add({ kind = "pet" })
                for _, name in ipairs(CLASS_BUFFS.HUNTER) do
                    add({ kind = "spell", name = name })
                end
            end
        end
    elseif UNIT_EVENTS[event] then
        if not hidden(arg) and (arg == nil or arg == "player") then
            if UNIT_EVENTS[event] == "buffs" then
                checkBuffs()
            else
                updatePercent(UNIT_EVENTS[event])
            end
        end
        if UNIT_EVENTS[event] == "health" and not hidden(arg) and (arg == nil or arg == "pet") then
            updatePercent("pet")
        end
    elseif event == "UNIT_PET" then
        updatePercent("pet")
        checkBuffs()
    elseif CONTROL_EVENTS[event] then
        if event == "PLAYER_CONTROL_LOST" then
            lostControl = true
        elseif event == "PLAYER_CONTROL_GAINED" then
            lostControl = false
        end
        updateControl()
        pcall(recordLossOfControl, event)
    elseif event == "SPELL_UPDATE_COOLDOWN" or event == "BAG_UPDATE_COOLDOWN" then
        refresh()
    elseif event == "PLAYER_REGEN_DISABLED" then
        closeFlyout()     -- this event comes just before the game locks the buttons
    elseif event == "PLAYER_REGEN_ENABLED" then
        if waitingForCombatEnd then
            waitingForCombatEnd = false
            layoutSoon()
        end
        checkBuffs()     -- a pet that died in the fight shows up now
    else
        bagsDirty = true
        if event == "BAG_UPDATE_DELAYED" then
            refresh()   -- the count, even in combat
        end
        layoutSoon()
    end
end)

---------------------------------------------------------------------------------------
-- /rbar
---------------------------------------------------------------------------------------
local function list()
    say(("%s. Entries (the number is what /rbar remove and /rbar trigger take):"):format(db.on and "on" or "off"))
    local where = {}
    for position = 1, shown do
        where[buttons[position].index] = buttons[position].label
    end
    local why = {}
    for _, s in ipairs(skipped) do
        why[s.index] = s.why
    end
    for index, entry in ipairs(db.slots) do
        if where[index] then
            print(("  %d. %s: %s"):format(index, where[index], triggerText(entry)))
        else
            print(("  %d. %s: not shown, %s (%s)"):format(index, entryLabel(entry), tostring(why[index] or (db.on and "waiting" or "the bar is off")), triggerText(entry)))
        end
    end
    if #db.slots == 0 then
        print("  nothing. /rbar add <name> adds a spell or an item, /rbar defaults brings the starting list back.")
    end
    if db.actionbar and barTarget then
        print(("  also: %s on your action bars lights up with the healing potion"):format(barTarget.GetName and barTarget:GetName() or "a button"))
    end
end

SLASH_READYBAR1 = "/rbar"
SLASH_READYBAR2 = "/readybar"
SlashCmdList["READYBAR"] = function(msg)
    msg = trim(msg)
    local command, rest = msg:match("^(%S*)%s*(.-)$")
    command = (command or ""):lower()
    local waits = inCombat() and " The bar itself changes when combat ends." or ""
    if command == "" or command == "list" then
        layout()
        list()
    elseif command == "on" or command == "off" then
        db.on = command == "on"
        say((db.on and "on." or "off.") .. waits)
        layout()
        updateAll()
    elseif command == "add" then
        if rest == "" then
            say("/rbar add <the name of a spell you know or an item in your bags>")
            return
        end
        -- a trigger may follow the name: /rbar add Vampiric Embrace health 50
        local trigger, pct = "none", nil
        local name, word, number = rest:match("^(.-)%s+(%a+)%s*(%d*)$")
        if name and name ~= "" and TRIGGERS[word:lower()] and (number == "" or PERCENT_TRIGGERS[word:lower()]) then
            rest, trigger, pct = name, word:lower(), tonumber(number)
        end
        if PERCENT_TRIGGERS[trigger] then
            pct = pct or 20
            if pct < 5 or pct > 90 then
                say("the percentage is 5 to 90.")
                return
            end
        else
            pct = nil
        end
        local spell = findSpell(rest)
        local item = not spell and findItem(rest)
        local entry = { what = (spell or not item) and "spell" or "item", name = (spell or item or { name = rest }).name, trigger = trigger, pct = pct }
        db.slots[#db.slots + 1] = entry
        if not spell and not item then
            -- a talent of the other spec, say: kept, and shown once the character knows it
            say(("added %s as entry %d (%s). This character doesn't know or carry it right now, so it stays off the bar until it does. If that was a typo: /rbar remove %d."):format(
                entry.name, #db.slots, triggerText(entry), #db.slots) .. waits)
        elseif trigger == "none" then
            say(("added %s as entry %d, with no trigger. /rbar trigger %d health 30 gives it one."):format(entry.name, #db.slots, #db.slots) .. waits)
        else
            say(("added %s as entry %d: %s."):format(entry.name, #db.slots, triggerText(entry)) .. waits)
        end
        layout()
    elseif command == "remove" then
        local index = tonumber(rest)
        if not index or not db.slots[index] then
            say("/rbar remove <n>, with a number from /rbar")
            return
        end
        local entry = table.remove(db.slots, index)
        say(("removed %s."):format(entryLabel(entry)) .. waits)
        layout()
    elseif command == "trigger" then
        local index, trigger, pct = rest:match("^(%d+)%s+(%a+)%s*(%d*)$")
        index, trigger, pct = tonumber(index), (trigger or ""):lower(), tonumber(pct)
        if not index or not db.slots[index] or not TRIGGERS[trigger] then
            say("/rbar trigger <n> <health|mana|pet|control|none> [percent], for example /rbar trigger 1 health 25")
            return
        end
        local entry = db.slots[index]
        if PERCENT_TRIGGERS[trigger] then
            pct = pct or entry.pct or 20
            if pct < 5 or pct > 90 then
                say("the percentage is 5 to 90.")
                return
            end
            entry.pct = pct
        else
            entry.pct = nil
        end
        entry.trigger = trigger
        say(("%s: %s."):format(entryLabel(entry), triggerText(entry)))
        if not inCombat() then
            layout()
        end
        updateAll()
    elseif command == "buff" or command == "buffs" then
        local sub, arg = rest:match("^(%S*)%s*(.-)$")
        sub = (sub or ""):lower()
        if type(db.buffs) ~= "table" then
            layout()
        end
        if type(db.buffs) ~= "table" then
            say("the buff row is set up when combat ends.")
            return
        end
        if sub == "" or sub == "list" then
            checkBuffs()
            say(("buff row: shows a buff from %d minutes before it ends%s. Checked:"):format(db.warn, inCombat() and " (hidden in combat; this is how it stood before the fight)" or ""))
            for index, entry in ipairs(db.buffs) do
                local state = buffState[index] or {}
                local how = "not looked at yet"
                if state.status == "ok" then
                    how = "fine"
                elseif state.status == "skip" then
                    how = "not checked, " .. tostring(state.info)
                elseif state.status == "need" then
                    how = "SHOWN: " .. state.info.detail:lower()
                end
                print(("  %d. %s: %s"):format(index, buffLabel(entry), how))
            end
        elseif sub == "add" then
            if arg == "" then
                say("/rbar buff add <a spell you know, or an elixir or other item in your bags>")
                return
            end
            local spell = findSpell(arg)
            local item = not spell and findItem(arg)
            if spell then
                db.buffs[#db.buffs + 1] = { kind = "spell", name = spell.name }
                say(("checking %s."):format(spell.name))
            elseif item then
                -- the buff an item gives carries the name of the item's Use effect
                local aura
                if C_Item and C_Item.GetItemSpell then
                    local ok, effect = pcall(C_Item.GetItemSpell, item.id)
                    if ok and not hidden(effect) and type(effect) == "string" then
                        aura = effect:lower()
                    end
                end
                if not aura then
                    say(("%s has no Use effect, so there is no buff to check."):format(item.name))
                    return
                end
                db.buffs[#db.buffs + 1] = { kind = "item", name = item.name, aura = aura }
                say(("checking %s (its buff is called %s) while you carry one."):format(item.name, aura))
            else
                say(("'%s' isn't a spell this character knows or an item in your bags."):format(arg))
                return
            end
            buffSignature = nil
            checkBuffs()
        elseif sub == "remove" then
            local index = tonumber(arg)
            if not index or not db.buffs[index] then
                say("/rbar buff remove <n>, with a number from /rbar buff")
                return
            end
            say(("no longer checking %s."):format(buffLabel(table.remove(db.buffs, index))))
            buffSignature = nil
            checkBuffs()
        elseif sub == "food" then
            if arg == "" then
                forgetFoodAnswers()   -- asked by hand: look at every item again
            end
            local foods = foodsInBags()
            local names = {}
            for _, f in ipairs(foods) do
                names[#names + 1] = f.name
            end
            local carrying = #names > 0 and ("In your bags: " .. table.concat(names, ", ") .. ".") or "No food that gives Well Fed in your bags."
            if arg == "" then
                local chosen = db.food ~= false and preferred(foods, db.food)
                if db.food == false then
                    say("Well Fed is not checked. /rbar buff food auto turns it on again. " .. carrying)
                else
                    say(("Well Fed: %s. %s The food you ate last is the default; /rbar buff food <item> names one, auto goes back to the best, none stops the check."):format(
                        chosen and ("eating " .. chosen.name .. (type(db.food) == "string" and db.food:lower() == chosen.lower and " (your default)" or " (the best you carry)")) or "nothing to eat",
                        carrying))
                end
                return
            end
            if arg:lower() == "none" then
                db.food = false
                say("Well Fed is no longer checked.")
            elseif arg:lower() == "auto" then
                db.food = nil
                say("Well Fed: the best food in your bags. " .. carrying)
            else
                local item = findItem(arg)
                if item and not item.wellFed and C_TooltipInfo and C_TooltipInfo.GetItemByID then
                    say(("%s doesn't give Well Fed. %s"):format(item.name, carrying))
                    return
                end
                db.food = item and item.name or arg
                say(("Well Fed: %s is the default%s."):format(db.food, item and "" or " (none in your bags right now, so the name is taken as you typed it)"))
            end
            buffSignature = nil
            checkBuffs()
        elseif sub == "warn" then
            local minutes = tonumber(arg)
            if not minutes or minutes < 1 or minutes > 30 then
                say("/rbar buff warn <1 to 30 minutes>")
                return
            end
            db.warn = minutes
            say(("a buff shows up from %d minutes before it ends."):format(minutes))
            checkBuffs()
        elseif sub == "defaults" then
            db.buffs = nil
            buffSignature = nil
            checkBuffs()
            say("the starting buff list for your class is back. /rbar buff shows it.")
        else
            say("/rbar buff (the list), /rbar buff add <name>, /rbar buff remove <n>, /rbar buff food <item>, /rbar buff warn <minutes>, /rbar buff defaults")
        end
    elseif command == "test" then
        layout()
        if shown == 0 and not barTarget then
            say("nothing on the bar to light. /rbar shows why.")
            return
        end
        testing = true
        updatePercent("health")        -- through the real hidden path, with a curve that is always 1
        updatePercent("mana")
        updatePercent("pet")
        setControl(1)
        say("lighting every icon that has a trigger for 5 seconds (health, mana and the pet's health through the same hidden path as the real thing).")
        C_Timer.After(5, function()
            testing = false
            updateAll()
        end)
    elseif command == "actionbar" then
        db.actionbar = not db.actionbar
        say((db.actionbar and "the potion's action-bar button lights up too." or "the action-bar button is left alone.") .. waits)
        layout()
    elseif command == "scale" then
        local scale = tonumber(rest)
        if not scale or scale < 0.5 or scale > 2 then
            say("/rbar scale <0.5 to 2>; 1 is the size of your action buttons.")
            return
        end
        db.scale = scale
        say(("size %.2f times your action buttons."):format(scale) .. waits)
        layout()
    elseif command == "reset" then
        db.point, db.scale = nil, nil
        say("position and size are back to the defaults." .. waits)
        layout()
    elseif command == "defaults" then
        db.slots = defaultSlots()
        say("the starting list is back." .. waits)
        layout()
        list()
    elseif command == "debug" then
        layout()
        local function ask(frame, method, ...)
            if type(frame) ~= "table" or type(frame[method]) ~= "function" then
                return "?"
            end
            local ok, value = pcall(frame[method], frame, ...)
            return ok and show(value) or "error"
        end
        local function describe(what, frame)
            print(("  %s: shown %s, visible %s, %s x %s, level %s, scale %s"):format(what, ask(frame, "IsShown"), ask(frame, "IsVisible"),
                ask(frame, "GetWidth"), ask(frame, "GetHeight"), ask(frame, "GetFrameLevel"), ask(frame, "GetEffectiveScale")))
        end
        local health = percentValue("health", 20)
        say(("version %s, %s, glow: %s, buttons: %s art, health value: %s, %s"):format(VERSION, db.on and "on" or "off",
            nativeGlow and "the game's proc glow" or "border texture", buttons[1] and buttons[1].art or "no", hidden(health) and "hidden" or show(health),
            inCombat() and "in combat" or "out of combat"))
        describe("bar", bar)
        for position = 1, shown do
            describe(position .. ". " .. tostring(buttons[position].label), buttons[position])
        end
        if barTarget then
            describe("action-bar glow", barGlow)
        end
    elseif command == "probe" then
        local entries = type(db.probe) == "table" and db.probe or {}
        if #entries == 0 then
            say("nothing recorded yet: it fills in the next time you are stunned or feared.")
            return
        end
        say("the last times you lost control (newest first):")
        for _, e in ipairs(entries) do
            print(("  %s, %s, count %s, full control %s; details %s: kind %s, display %s, priority %s, spell %s, left %s"):format(tostring(e.event),
                e.combat and "in combat" or "out of combat", tostring(e.count), tostring(e.control), tostring(e.call),
                tostring(e.kind), tostring(e.display), tostring(e.priority), tostring(e.spell), tostring(e.left)))
        end
    else
        say("/rbar (the list), /rbar add <name> [trigger], /rbar remove <n>, /rbar trigger <n> <health|mana|pet|control|none> [percent], /rbar buff, /rbar test, "
            .. "/rbar on, /rbar off, /rbar actionbar, /rbar scale <n>, /rbar reset, /rbar defaults, /rbar debug, /rbar probe")
    end
end

local ADDON_NAME, MW = ...
local VERSION = "0.3.2"
local MAX_SAMPLES = 100
local MIN_BASELINE_DROP_CHANCE = 1.0

local frame = CreateFrame("Frame")
local pendingKills = {}
local processedLootGUIDs = {}
local tooltipRefreshToken = 0

local function chat(msg)
    DEFAULT_CHAT_FRAME:AddMessage("|cff67d5ffMobWorth:|r " .. tostring(msg))
end

local GOLD_COLOR = "|cffffd100"
local SILVER_COLOR = "|cffc7c7cf"
local COPPER_COLOR = "|cffb87333"
local COLOR_RESET = "|r"

local function money(copper)
    copper = math.max(0, math.floor(tonumber(copper) or 0))
    local g = math.floor(copper / 10000)
    local s = math.floor((copper % 10000) / 100)
    local c = copper % 100
    local parts = {}

    if g > 0 then
        parts[#parts + 1] = GOLD_COLOR .. string.format("%dg", g) .. COLOR_RESET
        parts[#parts + 1] = SILVER_COLOR .. string.format("%02ds", s) .. COLOR_RESET
        parts[#parts + 1] = COPPER_COLOR .. string.format("%02dc", c) .. COLOR_RESET
    elseif s > 0 then
        parts[#parts + 1] = SILVER_COLOR .. string.format("%ds", s) .. COLOR_RESET
        parts[#parts + 1] = COPPER_COLOR .. string.format("%02dc", c) .. COLOR_RESET
    else
        parts[#parts + 1] = COPPER_COLOR .. string.format("%dc", c) .. COLOR_RESET
    end

    return table.concat(parts, " ")
end

local function parseNPCID(guid)
    if type(guid) ~= "string" then return nil end
    local unitType, _, _, _, _, npcID = strsplit("-", guid)
    if unitType ~= "Creature" and unitType ~= "Vehicle" then return nil end
    return tonumber(npcID)
end

local function characterKey()
    local name = UnitName("player") or "Unknown"
    local realm = GetRealmName() or "Unknown"
    return realm .. ":" .. name
end

local function ensureDB()
    MobWorthDB = MobWorthDB or {}
    MobWorthDB.version = VERSION
    MobWorthDB.settings = MobWorthDB.settings or {
        enabled = true,
        showBaseline = true,
        showObserved = true,
        showVariance = true,
        showContributors = true,
        conservativeThreshold = 1.0,
        celebrationEnabled = true,
        celebrationDuration = 3,
        celebrationSoundEnabled = true,
        celebrationSound = "cheer1",
    }
    MobWorthDB.popup = MobWorthDB.popup or {
        width = 230,
        height = 125,
        point = "CENTER",
        relativePoint = "CENTER",
        x = 0,
        y = 80,
    }
    if MobWorthDB.settings.celebrationEnabled == nil then MobWorthDB.settings.celebrationEnabled = true end
    if MobWorthDB.settings.celebrationDuration == nil then MobWorthDB.settings.celebrationDuration = 3 end
    if MobWorthDB.settings.celebrationSoundEnabled == nil then MobWorthDB.settings.celebrationSoundEnabled = true end
    if MobWorthDB.settings.celebrationSound == nil then MobWorthDB.settings.celebrationSound = "cheer1" end
    MobWorthDB.characters = MobWorthDB.characters or {}
    local key = characterKey()
    MobWorthDB.characters[key] = MobWorthDB.characters[key] or { mobs = {} }
    MobWorthDB.characters[key].mobs = MobWorthDB.characters[key].mobs or {}
    MW.char = MobWorthDB.characters[key]
end


local celebrationFrame
local celebrationToken = 0
local lootWindowGeneration = 0
local lootWindowProcessed = false
local celebratedLootKeys = {}
local optionsFrame

local EMOTE_SOUNDS = {
    { key = "cheer1", label = "/cheer (Human male 1)", fileDataID = 540694 },
    { key = "cheer2", label = "/cheer (Human male 2)", fileDataID = 540707 },
    { key = "train", label = "/train (Dwarf male)", fileDataID = 539881 },
}

local function selectedSound()
    local key = MobWorthDB and MobWorthDB.settings and MobWorthDB.settings.celebrationSound or "cheer1"
    for _, sound in ipairs(EMOTE_SOUNDS) do
        if sound.key == key then return sound end
    end
    return EMOTE_SOUNDS[1]
end

local function saveCelebrationFramePosition()
    if not celebrationFrame or not MobWorthDB then return end
    local point, _, relativePoint, x, y = celebrationFrame:GetPoint(1)
    MobWorthDB.popup = MobWorthDB.popup or {}
    MobWorthDB.popup.point = point or "CENTER"
    MobWorthDB.popup.relativePoint = relativePoint or "CENTER"
    MobWorthDB.popup.x = math.floor((x or 0) + 0.5)
    MobWorthDB.popup.y = math.floor((y or 0) + 0.5)
    MobWorthDB.popup.width = math.floor(celebrationFrame:GetWidth() + 0.5)
    MobWorthDB.popup.height = math.floor(celebrationFrame:GetHeight() + 0.5)
end

local function layoutCelebrationFrame(f)
    local scale = math.max(0.65, math.min(1.6, f:GetWidth() / 230))
    f.congrats:SetScale(scale)
    f.rare:SetScale(scale)
    f.got:SetScale(scale)
    f.item:SetScale(scale)
end

local function createCelebrationFrame()
    if celebrationFrame then return celebrationFrame end
    local template = BackdropTemplateMixin and "BackdropTemplate" or nil
    local f = CreateFrame("Frame", "MobWorthCelebrationFrame", UIParent, template)
    celebrationFrame = f
    f:SetFrameStrata("DIALOG")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:SetResizable(true)
    f:EnableMouse(true)
    if f.SetResizeBounds then
        f:SetResizeBounds(180, 100, 460, 250)
    else
        if f.SetMinResize then f:SetMinResize(180, 100) end
        if f.SetMaxResize then f:SetMaxResize(460, 250) end
    end
    if f.SetBackdrop then
        f:SetBackdrop({
            bgFile = "Interface\\Buttons\\WHITE8X8",
            edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Gold-Border",
            tile = true, tileSize = 16, edgeSize = 16,
            insets = { left = 4, right = 4, top = 4, bottom = 4 },
        })
        f:SetBackdropColor(0, 0, 0, 0.18)
        f:SetBackdropBorderColor(1, 0.82, 0, 0.80)
    end

    local cfg = MobWorthDB and MobWorthDB.popup or {}
    f:SetSize(tonumber(cfg.width) or 230, tonumber(cfg.height) or 125)
    f:SetPoint(cfg.point or "CENTER", UIParent, cfg.relativePoint or "CENTER", tonumber(cfg.x) or 0, tonumber(cfg.y) or 80)

    local hit = CreateFrame("Button", nil, f)
    hit:SetPoint("TOPLEFT", 6, -6)
    hit:SetPoint("TOPRIGHT", -6, -6)
    hit:SetHeight(24)
    hit:RegisterForDrag("LeftButton")
    hit:SetScript("OnDragStart", function() f:StartMoving() end)
    hit:SetScript("OnDragStop", function() f:StopMovingOrSizing(); saveCelebrationFramePosition() end)

    local resize = CreateFrame("Button", nil, f)
    resize:SetSize(16, 16)
    resize:SetPoint("BOTTOMRIGHT", -2, 2)
    resize:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    resize:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    resize:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    resize:SetScript("OnMouseDown", function(_, button) if button == "LeftButton" then f:StartSizing("BOTTOMRIGHT") end end)
    resize:SetScript("OnMouseUp", function() f:StopMovingOrSizing(); saveCelebrationFramePosition(); layoutCelebrationFrame(f) end)

    local congrats = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    congrats:SetPoint("TOP", 0, -15)
    congrats:SetJustifyH("CENTER")
    congrats:SetTextColor(1.00, 0.82, 0.00)
    congrats:SetText("Congratulations")
    f.congrats = congrats

    local rare = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    rare:SetPoint("TOP", congrats, "BOTTOM", 0, -3)
    rare:SetJustifyH("CENTER")
    rare:SetTextColor(1.00, 0.82, 0.00)
    rare:SetText("You've looted a rare item")
    f.rare = rare

    local got = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    got:SetPoint("TOP", rare, "BOTTOM", 0, -10)
    got:SetJustifyH("CENTER")
    got:SetTextColor(0.10, 0.65, 1.00)
    got:SetText("You Got")
    f.got = got

    local item = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
    item:SetPoint("TOP", got, "BOTTOM", 0, -6)
    item:SetPoint("LEFT", 14, 0)
    item:SetPoint("RIGHT", -14, 0)
    item:SetJustifyH("CENTER")
    item:SetTextColor(1, 1, 1)
    item:SetText("Tiger Meat")
    f.item = item

    f:SetScript("OnSizeChanged", function(self) layoutCelebrationFrame(self) end)
    f:Hide()
    return f
end

local function playCelebrationSound()
    if not MobWorthDB.settings.celebrationSoundEnabled then return end
    local sound = selectedSound()
    if sound and sound.fileDataID and PlaySoundFile then
        PlaySoundFile(sound.fileDataID, "Master")
    else
        local soundID = SOUNDKIT and (SOUNDKIT.UI_EPICLOOT_TOAST or SOUNDKIT.RAID_WARNING or SOUNDKIT.READY_CHECK)
        if soundID then PlaySound(soundID, "Master") end
    end
end

local function fadeAndHide(frameToFade, token)
    local duration = math.max(1, math.min(10, tonumber(MobWorthDB.settings.celebrationDuration) or 3))
    C_Timer.After(duration, function()
        if token ~= celebrationToken or not frameToFade:IsShown() then return end
        local elapsed = 0
        frameToFade:SetScript("OnUpdate", function(self, dt)
            if token ~= celebrationToken then self:SetScript("OnUpdate", nil); self:SetAlpha(1); return end
            elapsed = elapsed + dt
            local alpha = 1 - math.min(1, elapsed / 0.8)
            self:SetAlpha(alpha)
            if elapsed >= 0.8 then
                self:SetScript("OnUpdate", nil)
                self:Hide()
                self:SetAlpha(1)
            end
        end)
    end)
end

local function showCelebration(itemID, itemLink)
    if not MobWorthDB or not MobWorthDB.settings.celebrationEnabled then return end
    local f = createCelebrationFrame()
    local itemName = itemLink and itemLink:match("%[(.-)%]")
    if not itemName then itemName = GetItemInfo(itemID) end
    f.item:SetText(itemName or ("Item " .. tostring(itemID)))
    f:SetAlpha(1)
    f:Show()
    f:Raise()
    celebrationToken = celebrationToken + 1
    local token = celebrationToken
    playCelebrationSound()
    fadeAndHide(f, token)
end

local function createOptionsFrame()
    if optionsFrame then return optionsFrame end
    local template = BackdropTemplateMixin and "BackdropTemplate" or nil
    local f = CreateFrame("Frame", "MobWorthOptionsFrame", UIParent, template)
    optionsFrame = f
    f:SetSize(390, 315)
    f:SetPoint("CENTER")
    f:SetFrameStrata("DIALOG")
    f:SetMovable(true)
    f:EnableMouse(true)
    f:SetClampedToScreen(true)
    if f.SetBackdrop then
        f:SetBackdrop({ bgFile="Interface\\DialogFrame\\UI-DialogBox-Background", edgeFile="Interface\\DialogFrame\\UI-DialogBox-Border", tile=true, tileSize=32, edgeSize=32, insets={left=11,right=12,top=12,bottom=11} })
    end
    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOP", 0, -18)
    title:SetText("MobWorth - Celebration Options")
    local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -5, -5)
    local drag = CreateFrame("Button", nil, f)
    drag:SetPoint("TOPLEFT", 12, -8); drag:SetPoint("TOPRIGHT", -35, -8); drag:SetHeight(28)
    drag:RegisterForDrag("LeftButton")
    drag:SetScript("OnDragStart", function() f:StartMoving() end)
    drag:SetScript("OnDragStop", function() f:StopMovingOrSizing() end)

    local enable = CreateFrame("CheckButton", nil, f, "UICheckButtonTemplate")
    enable:SetPoint("TOPLEFT", 28, -58)
    enable.text:SetText("Enable celebration popup")
    enable:SetScript("OnClick", function(self) MobWorthDB.settings.celebrationEnabled = self:GetChecked() and true or false end)
    f.enable = enable

    local sliderLabel = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    sliderLabel:SetPoint("TOPLEFT", 30, -105)
    sliderLabel:SetText("Start fading after (seconds)")
    local slider = CreateFrame("Slider", "MobWorthDurationSlider", f, "OptionsSliderTemplate")
    slider:SetPoint("TOPLEFT", 38, -135)
    slider:SetWidth(300)
    slider:SetMinMaxValues(1, 10)
    slider:SetValueStep(1)
    slider:SetObeyStepOnDrag(true)
    _G[slider:GetName() .. "Low"]:SetText("1")
    _G[slider:GetName() .. "High"]:SetText("10")
    _G[slider:GetName() .. "Text"]:SetText("3 seconds")
    slider:SetScript("OnValueChanged", function(self, value)
        value = math.floor(value + 0.5)
        MobWorthDB.settings.celebrationDuration = value
        _G[self:GetName() .. "Text"]:SetText(value .. " seconds")
    end)
    f.slider = slider

    local soundEnable = CreateFrame("CheckButton", nil, f, "UICheckButtonTemplate")
    soundEnable:SetPoint("TOPLEFT", 28, -190)
    soundEnable.text:SetText("Enable celebration sound")
    soundEnable:SetScript("OnClick", function(self) MobWorthDB.settings.celebrationSoundEnabled = self:GetChecked() and true or false end)
    f.soundEnable = soundEnable

    local soundLabel = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    soundLabel:SetPoint("TOPLEFT", 30, -232)
    soundLabel:SetText("Celebration sound")
    local dropdown = CreateFrame("Frame", "MobWorthSoundDropdown", f, "UIDropDownMenuTemplate")
    dropdown:SetPoint("TOPLEFT", 145, -218)
    UIDropDownMenu_SetWidth(dropdown, 180)
    UIDropDownMenu_Initialize(dropdown, function(self, level)
        for _, sound in ipairs(EMOTE_SOUNDS) do
            local info = UIDropDownMenu_CreateInfo()
            info.text = sound.label
            info.checked = MobWorthDB.settings.celebrationSound == sound.key
            info.func = function()
                MobWorthDB.settings.celebrationSound = sound.key
                UIDropDownMenu_SetText(dropdown, sound.label)
                playCelebrationSound()
            end
            UIDropDownMenu_AddButton(info, level)
        end
    end)
    f.dropdown = dropdown

    local test = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    test:SetSize(110, 24); test:SetPoint("BOTTOMLEFT", 28, 24); test:SetText("Test Popup")
    test:SetScript("OnClick", function() showCelebration(12202, select(2, GetItemInfo(12202))) end)
    local reset = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    reset:SetSize(110, 24); reset:SetPoint("BOTTOMRIGHT", -28, 24); reset:SetText("Reset Position")
    reset:SetScript("OnClick", function()
        local pop = createCelebrationFrame()
        pop:ClearAllPoints(); pop:SetPoint("CENTER", UIParent, "CENTER", 0, 80); pop:SetSize(230, 125)
        saveCelebrationFramePosition(); chat("Celebration position and size reset.")
    end)

    f:SetScript("OnShow", function(self)
        self.enable:SetChecked(MobWorthDB.settings.celebrationEnabled)
        self.slider:SetValue(tonumber(MobWorthDB.settings.celebrationDuration) or 3)
        self.soundEnable:SetChecked(MobWorthDB.settings.celebrationSoundEnabled)
        UIDropDownMenu_SetText(self.dropdown, selectedSound().label)
    end)
    f:Hide()
    return f
end

local CELEBRATION_MAX_DROP_CHANCE = 2.0

local function bundledDropChance(npcID, itemID)
    npcID = tonumber(npcID)
    itemID = tonumber(itemID)
    if not npcID or not itemID then return nil end

    local row = MobWorthBaselineDB and MobWorthBaselineDB[npcID]
    if not row or type(row.d) ~= "table" then return nil end

    for i = 1, #row.d, 2 do
        if tonumber(row.d[i]) == itemID then
            return tonumber(row.d[i + 1])
        end
    end
    return nil
end

local function isCelebrationDrop(npcID, itemID)
    local chance = bundledDropChance(npcID, itemID)
    return chance ~= nil and chance > 0 and chance <= CELEBRATION_MAX_DROP_CHANCE, chance
end

local function itemInfo(itemID, fallbackName, fallbackSell)
    local name, _, quality, _, _, _, _, _, _, _, sellPrice = GetItemInfo(itemID)
    if not name then
        name = fallbackName or ("Item " .. tostring(itemID))
        sellPrice = fallbackSell or 0
        C_Item.RequestLoadItemDataByID(itemID)
    end
    return name, tonumber(sellPrice) or tonumber(fallbackSell) or 0, tonumber(quality) or 0
end

local function baselineFor(npcID)
    local row = MobWorthBaselineDB and MobWorthBaselineDB[npcID]
    if not row then return nil end

    -- The bundled database is deliberately compact: row.d is a flat array of
    -- itemID, dropChance pairs. Vendor prices come from the live game client.
    local total = 0
    local contributors = {}
    local threshold = tonumber(MobWorthDB.settings.conservativeThreshold) or 1.0
    local conservative = 0
    local pendingItemData = false
    local drops = row.d or {}

    for i = 1, #drops, 2 do
        local itemID = tonumber(drops[i])
        local chance = tonumber(drops[i + 1]) or 0
        if itemID and chance >= MIN_BASELINE_DROP_CHANCE then
            local fallbackName = MobWorthItemNames and MobWorthItemNames[itemID]
            local name, sell = itemInfo(itemID, fallbackName, 0)
            if sell <= 0 then pendingItemData = true end
            local ev = (chance / 100) * sell
            total = total + ev
            if chance >= threshold then conservative = conservative + ev end
            if ev > 0 then
                contributors[#contributors + 1] = { name = name, ev = ev, chance = chance, itemID = itemID, sell = sell }
            end
        end
    end

    table.sort(contributors, function(a, b) return a.ev > b.ev end)
    return {
        full = total,
        conservative = conservative,
        coin = 0,
        contributors = contributors,
        name = row.n,
        pendingItemData = pendingItemData,
        dropCount = math.floor(#drops / 2),
    }
end

local function mobStats(npcID)
    if not MW.char then ensureDB() end
    local key = tostring(npcID)
    MW.char.mobs[key] = MW.char.mobs[key] or { samples = {}, kills = 0, totalLifetime = 0 }
    local stats = MW.char.mobs[key]
    stats.samples = stats.samples or {}
    return stats
end

local function observedFor(npcID)
    local stats = mobStats(npcID)
    local count = #stats.samples
    if count == 0 then return nil, 0 end
    local total = 0
    for _, value in ipairs(stats.samples) do total = total + (tonumber(value) or 0) end
    return total / count, count
end

local function addSample(npcID, npcName, value)
    if not npcID then return end
    local stats = mobStats(npcID)
    stats.name = npcName or stats.name
    stats.kills = (tonumber(stats.kills) or 0) + 1
    stats.totalLifetime = (tonumber(stats.totalLifetime) or 0) + (tonumber(value) or 0)
    table.insert(stats.samples, tonumber(value) or 0)
    while #stats.samples > MAX_SAMPLES do table.remove(stats.samples, 1) end
end

local function safeLootSourceInfo(slot)
    if not GetLootSourceInfo then return {} end
    local info = { GetLootSourceInfo(slot) }
    if info[1] == nil or info[1] == false then return {} end
    return info
end

local function uniqueSourceGUIDs()
    local result, seen = {}, {}
    local numSlots = GetNumLootItems and GetNumLootItems() or 0
    if numSlots <= 0 then return result end
    for slot = 1, numSlots do
        if GetLootSourceInfo then
            local info = safeLootSourceInfo(slot)
            for i = 1, #info, 2 do
                local guid = info[i]
                if guid and not seen[guid] and parseNPCID(guid) then
                    seen[guid] = true
                    result[#result + 1] = guid
                end
            end
        end
    end
    if #result == 0 then
        local newestGUID, newestTime
        for guid, kill in pairs(pendingKills) do
            if not processedLootGUIDs[guid] and (not newestTime or kill.time > newestTime) then
                newestGUID, newestTime = guid, kill.time
            end
        end
        if newestGUID and GetTime() - newestTime <= 30 then result[1] = newestGUID end
    end
    return result
end

local function allocateSlotValue(slot, sourceValues, sources)
    local slotType = GetLootSlotType and GetLootSlotType(slot)
    local value = 0
    if slotType == LOOT_SLOT_MONEY then
        local _, _, quantity = GetLootSlotInfo(slot)
        value = tonumber(quantity) or 0
    elseif LootSlotHasItem and LootSlotHasItem(slot) then
        local link = GetLootSlotLink(slot)
        local _, _, quantity = GetLootSlotInfo(slot)
        local itemID = link and tonumber(link:match("item:(%d+)"))
        if itemID then
            local _, sell = itemInfo(itemID)
            value = sell * (tonumber(quantity) or 1)
        end
    end
    if value <= 0 then return end

    local slotSources = {}
    if GetLootSourceInfo then
        local info = safeLootSourceInfo(slot)
        for i = 1, #info, 2 do
            local guid, qty = info[i], tonumber(info[i + 1]) or 1
            if guid and parseNPCID(guid) then slotSources[#slotSources + 1] = { guid = guid, qty = qty } end
        end
    end

    if #slotSources > 0 then
        local qtyTotal = 0
        for _, s in ipairs(slotSources) do qtyTotal = qtyTotal + s.qty end
        for _, s in ipairs(slotSources) do
            sourceValues[s.guid] = (sourceValues[s.guid] or 0) + value * (s.qty / math.max(1, qtyTotal))
        end
    elseif #sources > 0 then
        local share = value / #sources
        for _, guid in ipairs(sources) do sourceValues[guid] = (sourceValues[guid] or 0) + share end
    end
end

local function expectedItemForNPC(npcID, itemID)
    local row = MobWorthBaselineDB and MobWorthBaselineDB[npcID]
    if not row or not row.d then return false end
    for i = 1, #row.d, 2 do
        if tonumber(row.d[i]) == tonumber(itemID) then return true end
    end
    return false
end

local function recordCurrentLoot()
    local sources = uniqueSourceGUIDs()
    if #sources == 0 then return false end
    local sourceValues = {}
    local unexpectedBySource = {}
    for _, guid in ipairs(sources) do
        sourceValues[guid] = 0
        unexpectedBySource[guid] = {}
    end

    local numSlots = GetNumLootItems and GetNumLootItems() or 0
    for slot = 1, numSlots do
        allocateSlotValue(slot, sourceValues, sources)

        if LootSlotHasItem and LootSlotHasItem(slot) then
            local link = GetLootSlotLink(slot)
            local itemID = link and tonumber(link:match("item:(%d+)"))
            if itemID then
                local slotSources = {}
                if GetLootSourceInfo then
                    local info = safeLootSourceInfo(slot)
                    for i = 1, #info, 2 do
                        local guid = info[i]
                        if guid and parseNPCID(guid) then slotSources[#slotSources + 1] = guid end
                    end
                end
                if #slotSources == 0 then slotSources = sources end
                for _, guid in ipairs(slotSources) do
                    local npcID = parseNPCID(guid)
                    local shouldCelebrate = isCelebrationDrop(npcID, itemID)
                    if shouldCelebrate then
                        local lootKey = tostring(lootWindowGeneration) .. ":" .. tostring(guid) .. ":" .. tostring(itemID)
                        if not celebratedLootKeys[lootKey] then
                            celebratedLootKeys[lootKey] = true
                            showCelebration(itemID, link)
                        end
                    end
                    if npcID and MobWorthBaselineDB[npcID] and not expectedItemForNPC(npcID, itemID) then
                        unexpectedBySource[guid][itemID] = (unexpectedBySource[guid][itemID] or 0) + 1
                    end
                end
            end
        end
    end

    for _, guid in ipairs(sources) do
        if not processedLootGUIDs[guid] then
            local npcID = parseNPCID(guid)
            local kill = pendingKills[guid]
            local name = kill and kill.name or (MobWorthBaselineDB[npcID] and MobWorthBaselineDB[npcID].n)
            addSample(npcID, name, math.floor((sourceValues[guid] or 0) + 0.5))
            local stats = mobStats(npcID)
            stats.unexpected = stats.unexpected or {}
            for itemID, count in pairs(unexpectedBySource[guid] or {}) do
                stats.unexpected[tostring(itemID)] = (stats.unexpected[tostring(itemID)] or 0) + count
            end
            processedLootGUIDs[guid] = GetTime()
            pendingKills[guid] = nil
        end
    end
    return true
end

local cleanup

local function scheduleLootCapture()
    local generation = lootWindowGeneration
    local delays = { 0, 0.03, 0.10, 0.20 }
    for _, delay in ipairs(delays) do
        C_Timer.After(delay, function()
            if generation ~= lootWindowGeneration or lootWindowProcessed then return end
            if recordCurrentLoot() then
                lootWindowProcessed = true
                cleanup()
            end
        end)
    end
end

local function tooltipHasMobWorth(tooltip)
    if not tooltip or not tooltip.NumLines then return false end
    local tooltipName = tooltip:GetName()
    if not tooltipName then return false end
    for i = 1, tooltip:NumLines() do
        local left = _G[tooltipName .. "TextLeft" .. i]
        if left and left:GetText() == "[MobWorth]" then return true end
    end
    return false
end

local function addTooltip(tooltip, expectedGUID)
    if not MobWorthDB or not MobWorthDB.settings or not MobWorthDB.settings.enabled then return end
    if not tooltip or not tooltip:IsShown() then return end

    local _, unit = tooltip:GetUnit()
    if not unit then return end
    local guid = UnitGUID(unit)
    if not guid or (expectedGUID and guid ~= expectedGUID) then return end
    if tooltipHasMobWorth(tooltip) then return end

    local npcID = parseNPCID(guid)
    if not npcID then return end

    local baseline = baselineFor(npcID)
    local observed, samples = observedFor(npcID)
    if not baseline and not observed then return end

    tooltip:AddLine(" ")
    tooltip:AddLine("[MobWorth]", 0.40, 0.84, 1.00)
    if baseline and MobWorthDB.settings.showBaseline then
        tooltip:AddDoubleLine("Est. Vendor (EV)", money(baseline.full), 0.85, 0.85, 0.85, 1, 0.82, 0)
        tooltip:AddDoubleLine("Conservative EV", money(baseline.conservative), 0.70, 0.70, 0.70, 0.85, 0.85, 0.85)
        if baseline.pendingItemData then tooltip:AddLine("Loading some vendor prices...", 0.65, 0.65, 0.65) end
    else
        tooltip:AddLine("Bundled estimate unavailable", 0.65, 0.65, 0.65)
    end

    if observed and MobWorthDB.settings.showObserved then
        tooltip:AddDoubleLine("Your average (last " .. samples .. ")", money(observed), 0.85, 0.85, 0.85, 0.35, 1.00, 0.50)
        if baseline and baseline.full > 0 and MobWorthDB.settings.showVariance then
            local pct = ((observed / baseline.full) - 1) * 100
            local sign = pct >= 0 and "+" or ""
            local r, g, b = pct >= 0 and 0.35 or 1.00, pct >= 0 and 1.00 or 0.35, 0.35
            tooltip:AddDoubleLine("Observed vs estimate", string.format("%s%.1f%%", sign, pct), 0.70, 0.70, 0.70, r, g, b)
        end
    else
        tooltip:AddLine("Your average: no looted kills yet", 0.65, 0.65, 0.65)
    end

    if baseline and MobWorthDB.settings.showContributors then
        local shown = math.min(3, #baseline.contributors)
        if shown > 0 then
            local displayRows = {}
            for i = 1, #baseline.contributors do
                displayRows[i] = baseline.contributors[i]
            end
            table.sort(displayRows, function(a, b)
                if a.chance == b.chance then
                    return a.sell > b.sell
                end
                return a.chance > b.chance
            end)

            tooltip:AddLine("[Top Value Drops]", 0.25, 1.00, 0.10)
            local headerLine = tooltip:NumLines()
            local tooltipName = tooltip:GetName()
            if tooltipName then
                local headerText = _G[tooltipName .. "TextLeft" .. headerLine]
                if headerText and GameTooltipHeaderText then
                    headerText:SetFontObject(GameTooltipHeaderText)
                end
            end
            tooltip:AddLine("------------------------", 0.45, 0.45, 0.45)

            for i = 1, shown do
                local row = displayRows[i]
                tooltip:AddDoubleLine(
                    "  " .. row.name .. string.format(" (%.1f%%)", row.chance),
                    money(row.sell),
                    0.75, 0.75, 0.75,
                    1.00, 1.00, 1.00
                )
            end
        end
    end
    tooltip:Show()
end

local function scheduleTooltipRefresh(tooltip)
    if not tooltip then return end
    local _, unit = tooltip:GetUnit()
    local guid = unit and UnitGUID(unit)
    if not guid or not parseNPCID(guid) then return end

    tooltipRefreshToken = tooltipRefreshToken + 1
    local token = tooltipRefreshToken
    local delays = { 0, 0.03, 0.10 }
    for _, delay in ipairs(delays) do
        C_Timer.After(delay, function()
            if token ~= tooltipRefreshToken then return end
            addTooltip(tooltip, guid)
        end)
    end
end

cleanup = function()
    local now = GetTime()
    for guid, t in pairs(processedLootGUIDs) do if now - t > 600 then processedLootGUIDs[guid] = nil end end
    for guid, kill in pairs(pendingKills) do if now - kill.time > 120 then pendingKills[guid] = nil end end
end

frame:SetScript("OnEvent", function(_, event, ...)
    if event == "PLAYER_LOGIN" then
        ensureDB()
        chat("v" .. VERSION .. " loaded. Hover a mob to see value estimates. /mobworth help")
    elseif event == "COMBAT_LOG_EVENT_UNFILTERED" then
        local _, subevent, _, _, _, _, _, destGUID, destName = CombatLogGetCurrentEventInfo()
        if subevent == "UNIT_DIED" or subevent == "PARTY_KILL" then
            local npcID = parseNPCID(destGUID)
            if npcID then pendingKills[destGUID] = { id = npcID, name = destName, time = GetTime() } end
        end
    elseif event == "LOOT_READY" or event == "LOOT_OPENED" then
        scheduleLootCapture()
    elseif event == "LOOT_CLOSED" then
        lootWindowGeneration = lootWindowGeneration + 1
        lootWindowProcessed = false
        celebratedLootKeys = {}
        cleanup()
    elseif event == "GET_ITEM_INFO_RECEIVED" then
        scheduleTooltipRefresh(GameTooltip)
    end
end)

frame:RegisterEvent("PLAYER_LOGIN")
frame:RegisterEvent("COMBAT_LOG_EVENT_UNFILTERED")
frame:RegisterEvent("LOOT_READY")
frame:RegisterEvent("LOOT_OPENED")
frame:RegisterEvent("LOOT_CLOSED")
frame:RegisterEvent("GET_ITEM_INFO_RECEIVED")

GameTooltip:HookScript("OnTooltipSetUnit", scheduleTooltipRefresh)
GameTooltip:HookScript("OnTooltipCleared", function(tooltip)
    scheduleTooltipRefresh(tooltip)
end)
GameTooltip:HookScript("OnHide", function()
    tooltipRefreshToken = tooltipRefreshToken + 1
end)

SLASH_MOBWORTH1 = "/mobworth"
SlashCmdList.MOBWORTH = function(msg)
    ensureDB()
    local cmd, arg = string.match(msg or "", "^(%S*)%s*(.-)$")
    cmd = string.lower(cmd or "")
    if cmd == "" or cmd == "help" then
        chat("Commands: /mobworth config, on, off, stats, database, reset <npcID>, resetall, threshold <percent>, celebration on|off, sound on|off, duration <1-10>, testcelebration, debug")
    elseif cmd == "on" then
        MobWorthDB.settings.enabled = true; chat("Tooltip display enabled.")
    elseif cmd == "off" then
        MobWorthDB.settings.enabled = false; chat("Tooltip display disabled.")
    elseif cmd == "threshold" then
        local n = tonumber(arg)
        if n and n >= 0 then MobWorthDB.settings.conservativeThreshold = n; chat("Conservative estimate now ignores drops below " .. n .. "%.")
        else chat("Usage: /mobworth threshold 1") end
    elseif cmd == "database" then
        local m = MobWorthDatabaseMeta or {}
        chat(string.format("Database: %d NPCs, %d drop entries, %d items; drops below %.1f%% excluded.", m.npcCount or 0, m.dropCount or 0, m.itemCount or 0, m.minChance or 1))
    elseif cmd == "stats" then
        local guid = UnitGUID("target") or UnitGUID("mouseover")
        local npcID = parseNPCID(guid)
        if not npcID then chat("Target or mouse over a creature first."); return end
        local observed, count = observedFor(npcID)
        local base = baselineFor(npcID)
        chat(string.format("NPC %d: baseline %s, observed %s across %d recent looted kills.", npcID, base and money(base.full) or "unavailable", observed and money(observed) or "unavailable", count))
    elseif cmd == "reset" then
        local npcID = tonumber(arg)
        if not npcID then
            npcID = parseNPCID(UnitGUID("target") or UnitGUID("mouseover"))
        end
        if npcID then MW.char.mobs[tostring(npcID)] = nil; chat("Reset observations for NPC " .. npcID .. ".")
        else chat("Usage: /mobworth reset <npcID>, or target a creature.") end
    elseif cmd == "resetall" then
        MW.char.mobs = {}; chat("Reset all observations for this character.")
    elseif cmd == "config" or cmd == "options" then
        local options = createOptionsFrame(); options:Show(); options:Raise()
    elseif cmd == "duration" then
        local n = tonumber(arg)
        if n and n >= 1 and n <= 10 then MobWorthDB.settings.celebrationDuration = math.floor(n + 0.5); chat("Celebration fade delay set to " .. MobWorthDB.settings.celebrationDuration .. " seconds.")
        else chat("Usage: /mobworth duration <1-10>") end
    elseif cmd == "sound" then
        local value = string.lower(arg or "")
        if value == "on" then MobWorthDB.settings.celebrationSoundEnabled = true; chat("Celebration sound enabled.")
        elseif value == "off" then MobWorthDB.settings.celebrationSoundEnabled = false; chat("Celebration sound disabled.")
        else chat("Usage: /mobworth sound on|off") end
    elseif cmd == "celebration" then
        local value = string.lower(arg or "")
        if value == "on" then MobWorthDB.settings.celebrationEnabled = true; chat("Loot celebrations enabled.")
        elseif value == "off" then MobWorthDB.settings.celebrationEnabled = false; chat("Loot celebrations disabled.")
        else chat("Usage: /mobworth celebration on|off") end
    elseif cmd == "testcelebration" then
        showCelebration(12202, select(2, GetItemInfo(12202)))
        chat("Showing the Tiger Meat celebration test.")
    elseif cmd == "debug" then
        local guid = UnitGUID("target") or UnitGUID("mouseover")
        chat("GUID: " .. tostring(guid) .. " | NPC ID: " .. tostring(parseNPCID(guid)))
    else
        chat("Unknown command. Use /mobworth help")
    end
end

-- Public API for future database packs.
function MobWorth_RegisterBaselineData(data)
    if type(data) ~= "table" then return false end
    MobWorthBaselineDB = MobWorthBaselineDB or {}
    for npcID, row in pairs(data) do MobWorthBaselineDB[tonumber(npcID) or npcID] = row end
    scheduleTooltipRefresh(GameTooltip)
    return true
end

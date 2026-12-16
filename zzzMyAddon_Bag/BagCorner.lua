local addonName = ...
local ns = zzzMyAddonNS
local bagTint = nil
local reagentTints = {}
local lastBagID = nil
local lastSlotID = nil
local isSettingFocus = false

local BAG_COLOR = { 0.02, 0.02, 0.02, 0.88 }
local REAGENT_COLOR = { 0.15, 0.85, 0.65, 0.28 }

local function GetBagButton(bagBar, bagID)
    local ok, btn = pcall(bagBar.GetBagButton, bagBar, bagID)
    return ok and btn or nil
end

local function IsReagentSlot(itemBtn)
    local bID = itemBtn.bagID or (itemBtn.GetBagID and itemBtn:GetBagID())
    if not bID or bID <= 0 then return false end
    if Enum and Enum.BagIndex and Enum.BagIndex.ReagentBag and bID == Enum.BagIndex.ReagentBag then
        return true
    end
    local _, bagFamily = C_Container.GetContainerNumFreeSlots(bID)
    return bagFamily == 2048
end

local function GetOrderedBagButtons(bagBar)
    local ordered = {}
    local maxBag = tonumber(rawget(_G, "NUM_TOTAL_BAG_FRAMES")) or 4
    for bagID = 0, maxBag do
        ordered[#ordered + 1] = GetBagButton(bagBar, bagID)
    end
    local keyringID = rawget(_G, "KEYRING_CONTAINER")
    if keyringID then
        ordered[#ordered + 1] = GetBagButton(bagBar, keyringID)
    end
    return ordered
end

local function IsLockedSlot(frame)
    return type(frame.IsExtended) == "function" and frame:IsExtended() == true
end

local function GetAnchor(frame)
    local ok, point, relTo, relPoint, x, y = pcall(frame.GetPoint, frame, 1)
    if not (ok and point and tonumber(x) and tonumber(y)) then return nil end
    return { point, relTo, relPoint, tonumber(x), tonumber(y) }
end

local function ReorderCells(cellList, barRef)
    local presentMap, bagList, bagSet = {}, {}, {}
    for _, f in ipairs(cellList) do presentMap[f] = true end
    for _, b in ipairs(GetOrderedBagButtons(barRef)) do
        if presentMap[b] and not bagSet[b] then
            bagList[#bagList + 1] = b
            bagSet[b] = true
        end
    end
    if #bagList == 0 then return nil end

    local result, locked, normal = {}, {}, {}
    for _, f in ipairs(cellList) do
        if not bagSet[f] then
            if IsLockedSlot(f) then
                locked[#locked + 1] = f
            else
                normal[#normal + 1] = f
            end
        end
    end
    for idx = #bagList, 1, -1 do result[#result + 1] = bagList[idx] end
    for _, f in ipairs(locked) do result[#result + 1] = f end
    for _, f in ipairs(normal) do result[#result + 1] = f end
    return result, #bagList, bagSet
end

local function CollectGridCells(win, barRef)
    local mainBag = GetBagButton(barRef, 0)
    local baseAnchor = mainBag and GetAnchor(mainBag)
    if not baseAnchor then return {} end

    local pool, seen = {}, {}
    for _, itemBtn in win:EnumerateValidItems() do
        local bID = itemBtn.bagID or itemBtn:GetBagID()
        local bBtn = GetBagButton(barRef, bID)
        if not (bBtn and bBtn.isCollapsed) then
            pool[#pool + 1] = itemBtn
        end
    end
    for bID = 0, (tonumber(rawget(_G, "NUM_TOTAL_BAG_FRAMES")) or 4) do
        local bBtn = GetBagButton(barRef, bID)
        if bBtn and not seen[bBtn] then
            seen[bBtn] = true
            pool[#pool + 1] = bBtn
        end
    end
    local keyID = rawget(_G, "KEYRING_CONTAINER")
    if keyID then
        local kBtn = GetBagButton(barRef, keyID)
        if kBtn and not seen[kBtn] then pool[#pool + 1] = kBtn end
    end

    local cells = {}
    for _, f in ipairs(pool) do
        local a = GetAnchor(f)
        if a and a[1] == baseAnchor[1] and a[2] == baseAnchor[2] and a[3] == baseAnchor[3] then
            cells[#cells + 1] = { frame = f, anchor = a }
        end
    end
    table.sort(cells, function(a, b)
        if math.abs(a.anchor[5] - b.anchor[5]) > 0.5 then return a.anchor[5] < b.anchor[5] end
        return a.anchor[4] > b.anchor[4]
    end)
    return cells
end

local function ClearAllTints()
    if bagTint then bagTint:Hide() end
    for _, tex in ipairs(reagentTints) do tex:Hide() end
end

local function ApplyBagCornerLayout(win)
    ClearAllTints()
    if not (ns.IsGamepadActive and ns.IsGamepadActive()) then return end
    local barRef = rawget(_G, "GamepadBagBar")
    if not barRef or not win or win:IsForbidden() then return end

    local cells = CollectGridCells(win, barRef)
    if #cells == 0 then return end

    local rawFrames = {}
    for idx, entry in ipairs(cells) do rawFrames[idx] = entry.frame end

    local sortedFrames, bagCnt, bagSet = ReorderCells(rawFrames, barRef)
    if not sortedFrames then return end
    if InCombatLockdown() and win:IsProtected() then return end

    for _, f in ipairs(sortedFrames) do
        if f:IsForbidden() or (InCombatLockdown() and f:IsProtected()) then return end
    end

    for idx, f in ipairs(sortedFrames) do
        f:ClearAllPoints()
        f:SetPoint(unpack(cells[idx].anchor))
    end

    if bagCnt and math.abs(cells[1].anchor[5] - cells[bagCnt].anchor[5]) < 0.5 then
        if not bagTint then
            bagTint = win:CreateTexture(nil, "ARTWORK", nil, -8)
        end
        bagTint:SetColorTexture(unpack(BAG_COLOR))
        bagTint:ClearAllPoints()
        bagTint:SetPoint("TOPLEFT", sortedFrames[bagCnt], "TOPLEFT", -3, 3)
        bagTint:SetPoint("BOTTOMRIGHT", sortedFrames[1], "BOTTOMRIGHT", 3, -3)
        bagTint:Show()
    end

    local rIdx = 0
    for _, f in ipairs(sortedFrames) do
        if not bagSet[f] and IsReagentSlot(f) then
            rIdx = rIdx + 1
            local tex = reagentTints[rIdx]
            if not tex then
                tex = win:CreateTexture(nil, "ARTWORK", nil, -8)
                reagentTints[rIdx] = tex
            end
            tex:SetColorTexture(unpack(REAGENT_COLOR))
            tex:ClearAllPoints()
            tex:SetPoint("TOPLEFT", f, "TOPLEFT", -2, 2)
            tex:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 2, -2)
            tex:Show()
        end
    end
end

local function FindSavedOrTopLeftButton(win)
    local topLeftBtn, bestTop, bestLeft = nil, -99999, 99999
    for _, itemBtn in win:EnumerateValidItems() do
        if not IsLockedSlot(itemBtn) and itemBtn:IsShown() then
            local bID = itemBtn.bagID or (itemBtn.GetBagID and itemBtn:GetBagID())
            local sID = itemBtn.GetID and itemBtn:GetID()
            if lastBagID and lastSlotID and bID == lastBagID and sID == lastSlotID then
                return itemBtn
            end
            local top, left = itemBtn:GetTop(), itemBtn:GetLeft()
            if top and left then
                if top > bestTop + 1 or (math.abs(top - bestTop) <= 1 and left < bestLeft) then
                    bestTop, bestLeft, topLeftBtn = top, left, itemBtn
                end
            end
        end
    end
    return topLeftBtn
end

local function HookItemFocus(win)
    for _, itemBtn in win:EnumerateValidItems() do
        if not itemBtn._zzzFocusHooked then
            itemBtn._zzzFocusHooked = true
            itemBtn:HookScript("OnEnter", function(self)
                if ns.IsGamepadActive and ns.IsGamepadActive() then
                    lastBagID = self.bagID or (self.GetBagID and self:GetBagID())
                    lastSlotID = self.GetID and self:GetID()
                end
            end)
        end
    end
end

local function OnTargetPicked(nav, frame, button)
    if isSettingFocus or InCombatLockdown() then return end
    local win = rawget(_G, "ContainerFrameCombinedBags")
    if frame ~= win or not (ns.IsGamepadActive and ns.IsGamepadActive()) then return end

    C_Timer.After(0, function()
        if InCombatLockdown() or not win:IsShown() then return end
        local pick = FindSavedOrTopLeftButton(win)
        if not pick then return end

        isSettingFocus = true
        pcall(nav.SetTargetButtonForFrame, nav, win, pick)
        isSettingFocus = false
    end)
end

local function SetSlotGlow(slot)
	local tex = slot.myGlowTex or slot:CreateTexture(nil, "OVERLAY")
	slot.myGlowTex = tex
	tex:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
	tex:SetBlendMode("ADD")
	tex:SetPoint("CENTER")

	local w, h = slot:GetSize()
	tex:SetSize(w * 1.68, h * 1.68)
	local info = C_Container.GetContainerItemInfo(slot:GetBagID(), slot:GetID())
  	local qInfo = C_Container.GetContainerItemQuestInfo and C_Container.GetContainerItemQuestInfo(slot:GetBagID(), slot:GetID())
	if qInfo and (qInfo.isQuestItem or qInfo.questID) then tex:Hide(); return end
	local q = info and info.quality
	local c = (q and q >= 2) and ITEM_QUALITY_COLORS[q]
	if c then tex:SetVertexColor(c.r, c.g, c.b, 0.95); tex:Show() else tex:Hide() end
end

local initFrame = CreateFrame("Frame")
initFrame:RegisterEvent("PLAYER_LOGIN")
initFrame:SetScript("OnEvent", function()
    local win = rawget(_G, "ContainerFrameCombinedBags")
    if win and type(win.UpdateItemLayout) == "function" then
        hooksecurefunc(win, "UpdateItemLayout", function(w)
            ApplyBagCornerLayout(w)
            HookItemFocus(w)
            for _, itemBtn in w:EnumerateValidItems() do 
                SetSlotGlow(itemBtn) 
            end
        end)
    end
    local nav = rawget(_G, "SmartNavigation")
    if type(nav) == "table" and type(nav.SetTargetButtonForFrame) == "function" then
        hooksecurefunc(nav, "SetTargetButtonForFrame", OnTargetPicked)
    end
end)


local addonName = ...
local ns = zzzMyAddonNS

-- =========================================================================
-- 1. 상수 및 설정 (세트 이름, 아이콘, 사막 지역, 마부 ID)
-- =========================================================================
local SET_NORMAL  = "zzz_평상시"
local SET_DESERT  = "zzz_사막탑승"
local ICON_NORMAL = C_Item.GetItemIconByID(11122) or 134400
local ICON_DESERT = C_Item.GetItemIconByID(274648) or 132261
local ZONES = {
	["타나리스"] = 1, ["Tanaris"] = 1, ["실리더스"] = 1, ["Silithus"] = 1,
	["버섯구름 봉우리"] = 1, ["Thousand Needles"] = 1, ["황야의 땅"] = 1, ["Badlands"] = 1,
	["불모의 땅"] = 1, ["The Barrens"] = 1, ["Barrens"] = 1, ["듀로타"] = 1, ["Durotar"] = 1,
	["잊혀진 땅"] = 1, ["Desolace"] = 1, ["저주받은 땅"] = 1, ["Blasted Lands"] = 1,
	["줄파락"] = 1, ["Zul'Farrak"] = 1,
}

local MOUNT_ENCHANTS = {
	[8]  = { [464] = true }, -- 신발 슬롯(8): 미스릴 박차(464)
	[10] = { [930] = true }, -- 장갑 슬롯(10): 숙련된 조련술(930)
}

local function HasMountEnchant(slot, itemLink)
	local enchTable = MOUNT_ENCHANTS[slot]
	if not enchTable or not itemLink then return false end
	local enchID = tonumber(itemLink:match("item:%d+:(%d+)"))
	return enchID and enchTable[enchID] or false
end

local function FindMountGearInBags(slot)
	for b = 0, 4 do
		for s = 1, (C_Container.GetContainerNumSlots(b) or 0) do
			local link = C_Container.GetContainerItemLink(b, s)
			if link and HasMountEnchant(slot, link) then
				return tonumber(link:match("item:(%d+)"))
			end
		end
	end
	return nil
end

local function CheckMountGearAvailable(slot)
    local link = GetInventoryItemLink("player", slot)
    if HasMountEnchant(slot, link) then return true end
    return FindMountGearInBags(slot) ~= nil
end

-- =========================================================================
-- 2. 장비 세트 저장/적용 및 탈것 아이템 판별 유틸리티
-- =========================================================================
local function IsMountTrinket(id)
	return id == 11122 or id == 274648
end

local function SaveSet(name, icon)
    local id = C_EquipmentSet.GetEquipmentSetID(name)
    if not id then
        C_EquipmentSet.CreateEquipmentSet(name, icon or 134400)
        id = C_EquipmentSet.GetEquipmentSetID(name)
    end
    if not id then return end

    if C_EquipmentSet.ClearIgnoredSlotsForSave then
        C_EquipmentSet.ClearIgnoredSlotsForSave()
    end
    if C_EquipmentSet.IgnoreSlotForSave then
        for slot = 1, 19 do
            local keep = (slot == 13 or slot == 14) 
                or ((slot == 8 or slot == 10) and CheckMountGearAvailable(slot))
            if not keep then
                C_EquipmentSet.IgnoreSlotForSave(slot)
            end
        end
    end

    C_EquipmentSet.SaveEquipmentSet(id, icon or 134400)

    if C_EquipmentSet.ClearIgnoredSlotsForSave then
        C_EquipmentSet.ClearIgnoredSlotsForSave()
    end
end


local function UseSet(name)
	local id = C_EquipmentSet.GetEquipmentSetID(name)
	if id then
		C_EquipmentSet.UseEquipmentSet(id)
		return true
	end
end

-- =========================================================================
-- 3. 마법부여 ID 스캔 및 가방 탐색 유틸리티
-- =========================================================================
local function EquipMountGear()
	for slot in pairs(MOUNT_ENCHANTS) do
		local curLink = GetInventoryItemLink("player", slot)
		if not HasMountEnchant(slot, curLink) then
			local foundID = FindMountGearInBags(slot)
			if foundID then
				C_Item.EquipItemByName(foundID, slot)
			end
		end
	end
end

-- =========================================================================
-- 4. 평상시 백업 및 탑승 장비 자동 교체 로직
-- =========================================================================
local function IsFishingPoleEquipped()
    local mainHandLink = GetInventoryItemLink("player", 16)
    if not mainHandLink then return false end
    local fn = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    if not fn then return false end
    local _, _, _, _, _, _, itemSubType = fn(mainHandLink)
    return itemSubType == "낚싯대" or itemSubType == "낚시대" or itemSubType == "Fishing Poles"
end

local function BackupNormalSet()
	if IsFishingPoleEquipped() then return end
    local mh = GetInventoryItemID("player", 16)
    if not mh or IsFishingPoleEquipped() then return end
	local c13, c14 = GetInventoryItemID("player", 13), GetInventoryItemID("player", 14)
	if c13 and c14 and not IsMountTrinket(c13) and not IsMountTrinket(c14) then
		SaveSet(SET_NORMAL, ICON_NORMAL)
	end
end

local pendingUpdate = false
local function UpdateMountTrinket()
	if InCombatLockdown() then pendingUpdate = true; return end
	pendingUpdate = false

	if IsMounted() then
		local inDesert = ZONES[GetRealZoneText() or ""] or ZONES[GetSubZoneText() or ""]
		local hasRose = (GetInventoryItemID("player", 13) == 274648) or (GetInventoryItemID("player", 14) == 274648)
		for b = 0, 4 do
			for s = 1, (C_Container.GetContainerNumSlots(b) or 0) do
				local info = C_Container.GetContainerItemInfo(b, s)
				if info and info.itemID == 274648 then hasRose = true; break end
			end
		end

		if inDesert and hasRose then
			if UseSet(SET_DESERT) then
				C_Timer.After(0.25, function()
					if InCombatLockdown() or not IsMounted() then return end
					local changed = false
					for slot in pairs(MOUNT_ENCHANTS) do
						local curLink = GetInventoryItemLink("player", slot)
						if not HasMountEnchant(slot, curLink) then
							local foundID = FindMountGearInBags(slot)
							if foundID then C_Item.EquipItemByName(foundID, slot); changed = true end
						end
					end
					if changed then C_Timer.After(0.4, function() if not InCombatLockdown() and IsMounted() then SaveSet(SET_DESERT, ICON_DESERT) end end) end
				end)
			else
				C_Item.EquipItemByName(274648, 13)
				C_Timer.After(0.35, function() C_Item.EquipItemByName(11122, 14); EquipMountGear() end)
				C_Timer.After(0.8, function() if not InCombatLockdown() and IsMounted() then SaveSet(SET_DESERT, ICON_DESERT) end end)
			end
		else
			local targetSlot = (zzzMyAddonCharDB and zzzMyAddonCharDB.mountTrinketSlot == 13) and 13 or 14
			local roseEquipped = (GetInventoryItemID("player", 13) == 274648) or (GetInventoryItemID("player", 14) == 274648)
			if roseEquipped then
				UseSet(SET_NORMAL)
				C_Timer.After(0.25, function()
					if not InCombatLockdown() and IsMounted() then C_Item.EquipItemByName(11122, targetSlot); EquipMountGear() end
				end)
			else
				C_Item.EquipItemByName(11122, targetSlot)
				EquipMountGear()
			end
		end
	else
		UseSet(SET_NORMAL)
	end
end

-- =========================================================================
-- 5. 이벤트 감지 및 자동 실행 트리거
-- =========================================================================
local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_ENTERING_WORLD")
ev:RegisterEvent("PLAYER_MOUNT_DISPLAY_CHANGED")
ev:RegisterEvent("PLAYER_REGEN_ENABLED")
ev:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
ev:RegisterEvent("ZONE_CHANGED_NEW_AREA")
ev:SetScript("OnEvent", function(_, event, arg1)
	if event == "PLAYER_EQUIPMENT_CHANGED" and arg1 and arg1 <= 19 then
		if not IsMounted() then BackupNormalSet() end
		return
	end
	if event == "PLAYER_REGEN_ENABLED" and pendingUpdate then
		C_Timer.After(0.2, UpdateMountTrinket)
		return
	end
	if event == "PLAYER_ENTERING_WORLD" then C_Timer.After(1.0, BackupNormalSet) end
	C_Timer.After(0.25, UpdateMountTrinket)
end)

-- =========================================================================
-- 6. 슬래시 명령어 (/당근, /carrot)
-- =========================================================================
SLASH_ZZZCARROT1, SLASH_ZZZCARROT2 = "/당근", "/carrot"
SlashCmdList["ZZZCARROT"] = function(msg)
	if ns.IsCombatBlocked and ns.IsCombatBlocked() then return end
	zzzMyAddonCharDB = zzzMyAddonCharDB or {}
	msg = strtrim(msg or ""):lower()

    if msg == "초기화" or msg == "reset" then
        for _, name in ipairs({ SET_NORMAL, SET_DESERT }) do
            local id = C_EquipmentSet.GetEquipmentSetID(name)
            if id then C_EquipmentSet.DeleteEquipmentSet(id) end
        end
        if C_EquipmentSet.ClearIgnoredSlotsForSave then
            C_EquipmentSet.ClearIgnoredSlotsForSave()
        end
        ns.Print("장비 세트(" .. SET_NORMAL .. ", " .. SET_DESERT .. ")를 초기화했습니다.")
        if not IsMounted() then BackupNormalSet() end
        return
    end


	if msg == "저장" or msg == "save" then
		local c13, c14 = GetInventoryItemID("player", 13), GetInventoryItemID("player", 14)
		if IsMountTrinket(c13) or IsMountTrinket(c14) then
			ns.Print("|cffff5555당근 또는 사막의 장미가 장착된 상태에서는 저장할 수 없습니다.|r")
		else
			SaveSet(SET_NORMAL, ICON_NORMAL)
			ns.Print("현재 장신구 세팅이 |cff00ff00[" .. SET_NORMAL .. "]|r 세트에 수동 저장되었습니다.")
		end
		return
	end

	local slot = (msg == "1" or msg == "위" or msg == "13") and 13 or (msg == "2" or msg == "아래" or msg == "14") and 14
	if slot then
		zzzMyAddonCharDB.mountTrinketSlot = slot
		ns.Print("탈것 장신구 슬롯: " .. (slot == 13 and "1번(위쪽)" or "2번(아래쪽)"))
		UpdateMountTrinket()
	else
		ns.Print("사용법: /당근 1 | 2 | 저장 | 초기화")
	end
end

-- ==========================================
-- 8. 패드 모드 시 장비 관리창 세트 목록 강제 복구 및 색상 강조
-- ==========================================
local ZZZ_RED_SETS = { ["zzz_평상시"] = true, ["zzz_사막탑승"] = true }

local function ColorizeZzzEquipmentSets(pane)
	if not pane or not pane.ScrollBox then return end
	pane.ScrollBox:ForEachFrame(function(btn)
		if btn.text and ZZZ_RED_SETS[btn.text:GetText()] then
			btn.text:SetTextColor(1, 0.2, 0.2)
		end
	end)
end

local function FixEquipmentManagerLayout()
	local pane = PaperDollFrame and PaperDollFrame.EquipmentManagerPane
	if not pane or not pane:IsShown() then return end

	if ns.IsGamepadActive and ns.IsGamepadActive() and not InCombatLockdown() then
		pane:SetWidth(196)
		if pane.ScrollBox then
			pane.ScrollBox:ClearAllPoints()
			pane.ScrollBox:SetPoint("TOPLEFT", pane, "TOPLEFT", 4, -4)
			pane.ScrollBox:SetPoint("BOTTOMRIGHT", pane, "BOTTOMRIGHT", -24, 4)
		end
		if pane.ScrollBar then
			pane.ScrollBar:ClearAllPoints()
			pane.ScrollBar:SetPoint("TOPLEFT", pane.ScrollBox, "TOPRIGHT", 4, 0)
			pane.ScrollBar:SetPoint("BOTTOMLEFT", pane.ScrollBox, "BOTTOMRIGHT", 4, 0)
		end

		if pane.Update then pane:Update() end
	end
	ColorizeZzzEquipmentSets(pane)
end

local eqFixFrame = CreateFrame("Frame")
eqFixFrame:RegisterEvent("PLAYER_LOGIN")
eqFixFrame:RegisterEvent("EQUIPMENT_SETS_CHANGED")
eqFixFrame:SetScript("OnEvent", function(_, event)
	if event == "PLAYER_LOGIN" then
		local pane = PaperDollFrame and PaperDollFrame.EquipmentManagerPane
		if not pane then return end
		pane:HookScript("OnShow", function()
			C_Timer.After(0, FixEquipmentManagerLayout)
			C_Timer.After(0.05, FixEquipmentManagerLayout)
		end)
		if pane.ScrollBox then
			hooksecurefunc(pane.ScrollBox, "Update", function()
				ColorizeZzzEquipmentSets(pane)
			end)
		end
	end
	C_Timer.After(0.05, FixEquipmentManagerLayout)
end)

-- ==========================================
-- 낚싯대 착용 중 전투 돌입 시 무기 자동 복구
-- ==========================================
local savedMainHand, savedOffHand

-- 클라이언트 버전 호환용 API 래퍼
local GetItemInfoInstantCompat = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
local EquipItemByNameCompat = (C_Item and C_Item.EquipItemByName) or EquipItemByName

-- 주무기(16번)가 낚싯대인지 확인하는 함수
local function IsFishingPoleEquipped()
    local mhID = GetInventoryItemID("player", 16)
    if not mhID or not GetItemInfoInstantCompat then return false end
    local _, _, _, _, _, classID, subClassID = GetItemInfoInstantCompat(mhID)
    -- classID 2 = 무기(Weapon), subClassID 20 = 낚싯대(Fishing Pole)
    return (classID == 2 and subClassID == 20)
end

-- 평상시 주무기/보조무기 상태 저장
local function SaveCurrentWeapons()
    if IsFishingPoleEquipped() then return end -- 낚싯대 착용 중일 때는 덮어쓰지 않음

    local mhID = GetInventoryItemID("player", 16)
    local ohID = GetInventoryItemID("player", 17)
    if mhID then
        savedMainHand = mhID
        savedOffHand = ohID -- 보조무기가 없으면 nil로 저장 (양손무기 대응)
    end
end

-- 기억해 둔 주무기/보조무기 복구
local function RestoreWeapons()
    if not IsFishingPoleEquipped() or not EquipItemByNameCompat then return end

    if savedMainHand then
        EquipItemByNameCompat(savedMainHand, 16)
    end
    if savedOffHand then
        EquipItemByNameCompat(savedOffHand, 17)
    end
end

local weaponFrame = CreateFrame("Frame")
weaponFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
weaponFrame:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
weaponFrame:RegisterEvent("PLAYER_REGEN_DISABLED") -- 전투 돌입 순간

weaponFrame:SetScript("OnEvent", function(self, event, slot)
    if event == "PLAYER_ENTERING_WORLD" then
        C_Timer.After(1.0, SaveCurrentWeapons)
    elseif event == "PLAYER_EQUIPMENT_CHANGED" then
        -- 16번(주무기) 또는 17번(보조무기)이 변경되었을 때만 확인
        if slot == 16 or slot == 17 then
            SaveCurrentWeapons()
        end
    elseif event == "PLAYER_REGEN_DISABLED" then
        RestoreWeapons()
    end
end)

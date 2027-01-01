local addonName = ...
local ns = zzzMyAddonNS or {}

local function PrintLocal(msg)
    if ns then
        ns.Print("|cffffd100[당근]|r " .. msg)
    else
        DEFAULT_CHAT_FRAME:AddMessage("|cffffd100[당근]|r " .. msg)
    end
end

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
}

local MOUNT_ENCHANTS = {
	[8]  = { [464] = true }, -- 신발 슬롯(8): 미스릴 박차(464)
	[10] = { [930] = true }, -- 장갑 슬롯(10): 숙련된 조련술(930)
}

local GetItemInfoInstantCompat = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
local EquipItemByNameCompat = (C_Item and C_Item.EquipItemByName) or EquipItemByName

-- 그리핀/와이번(비행 경로)이 아닌 순수 탈것 탑승 여부 판별
local function IsPlayerOnMount()
	return IsMounted() and not UnitOnTaxi("player")
end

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
-- 2. 무기 및 퀘스트 아이템 판별 유틸리티
-- =========================================================================
local function IsFishingPoleEquipped()
	local mhID = GetInventoryItemID("player", 16)
	if not mhID or not GetItemInfoInstantCompat then return false end
	local _, _, _, _, _, classID, subClassID = GetItemInfoInstantCompat(mhID)
	-- classID 2 = 무기(Weapon), subClassID 20 = 낚싯대(Fishing Pole)
	return (classID == 2 and subClassID == 20)
end

local function IsQuestWeaponEquipped()
	for _, slot in ipairs({ 16, 17 }) do
		local itemID = GetInventoryItemID("player", slot)
		if itemID then
			-- 1) 아이템 분류상 퀘스트 아이템(classID 12)인지 확인
			if GetItemInfoInstantCompat then
				local _, _, _, _, _, classID = GetItemInfoInstantCompat(itemID)
				if classID == 12 then return true end
			end
			-- 2) 퀘스트 시작 아이템 여부 확인
			local _, _, _, _, _, _, _, _, _, _, _, _, _, bindType = C_Item.GetItemInfo(itemID)
			if bindType == 4 then -- LE_ITEM_BIND_QUEST (4)
				return true
			end
		end
	end
	return false
end

local function CanSaveWeaponsToSet()
	if not GetInventoryItemID("player", 16) then return false end
	if IsFishingPoleEquipped() then return false end
	if IsQuestWeaponEquipped() then return false end
	return true
end

-- =========================================================================
-- 3. 장비 세트 저장/적용 및 탈것 아이템 판별 유틸리티
-- =========================================================================
local function IsMountTrinket(id)
	return id == 11122 or id == 274648
end

local function IsEquipmentSetIdentical(id, keepSlots)
	if not C_EquipmentSet.GetItemIDs or not C_EquipmentSet.GetIgnoredSlots then
		return false
	end
	local savedIDs = C_EquipmentSet.GetItemIDs(id)
	local ignored = C_EquipmentSet.GetIgnoredSlots(id)
	if not savedIDs or not ignored then return false end

	for slot = 1, 19 do
		local shouldKeep = keepSlots[slot] and true or false
		local wasIgnored = ignored[slot] and true or false
		if shouldKeep == wasIgnored then
			return false
		end
		if shouldKeep then
			local curID = GetInventoryItemID("player", slot) or 0
			local savedID = savedIDs[slot] or 0
			if curID ~= savedID then
				return false
			end
		end
	end
	return true
end

local function SaveSet(name, icon, silent)
	if not CanSaveWeaponsToSet() then return false end

	local id = C_EquipmentSet.GetEquipmentSetID(name)
	local isNew = false
	if not id then
		C_EquipmentSet.CreateEquipmentSet(name, icon or 134400)
		id = C_EquipmentSet.GetEquipmentSetID(name)
		isNew = true
	end
	if not id then return false end

	local keepSlots = {}
	for slot = 1, 19 do
		local keep = (slot == 13 or slot == 14)
			or (slot == 16 or slot == 17 or slot == 18)
			or ((slot == 8 or slot == 10) and CheckMountGearAvailable(slot))
		if keep then
			keepSlots[slot] = true
		end
	end

	-- 수동 저장(silent)이 아니고 기존 세트와 구성이 완전히 같으면 저장 생략
	if not isNew and not silent and IsEquipmentSetIdentical(id, keepSlots) then
		return false
	end

	if C_EquipmentSet.ClearIgnoredSlotsForSave then
		C_EquipmentSet.ClearIgnoredSlotsForSave()
	end
	if C_EquipmentSet.IgnoreSlotForSave then
		for slot = 1, 19 do
			if not keepSlots[slot] then
				C_EquipmentSet.IgnoreSlotForSave(slot)
			end
		end
	end

	C_EquipmentSet.SaveEquipmentSet(id, icon or 134400)

	if C_EquipmentSet.ClearIgnoredSlotsForSave then
		C_EquipmentSet.ClearIgnoredSlotsForSave()
	end

	if not silent then
		local actionText = isNew and "신규 생성 및 저장" or "자동 갱신 저장"
		PrintLocal("장비 세트 |cff00ff00[" .. name .. "]|r " .. actionText .. " 완료")
	end
	return true
end

local function UseSet(name)
	if IsInInstance() then return false end
	local id = C_EquipmentSet.GetEquipmentSetID(name)
	if id then
		C_EquipmentSet.UseEquipmentSet(id)
		return true
	end
end

-- =========================================================================
-- 4. 마법부여 ID 스캔 및 가방 탐색 유틸리티
-- =========================================================================
local function EquipMountGear()
	if IsInInstance() then return end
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
-- 5. 평상시 백업 및 탑승 장비 자동 교체 로직
-- =========================================================================
local function BackupNormalSet()
	if IsInInstance() then return end
	if not CanSaveWeaponsToSet() then return end
	local c13, c14 = GetInventoryItemID("player", 13), GetInventoryItemID("player", 14)
	if c13 and c14 and not IsMountTrinket(c13) and not IsMountTrinket(c14) then
		SaveSet(SET_NORMAL, ICON_NORMAL)
	end
end

local function NeedsNormalRestore()
	local t1, t2 = GetInventoryItemID("player", 13), GetInventoryItemID("player", 14)
	if t1 == 11122 or t1 == 274648 or t2 == 11122 or t2 == 274648 then return true end
	for _, slot in ipairs({ 8, 10 }) do
		if HasMountEnchant(slot, GetInventoryItemLink("player", slot)) then return true end
	end
	return false
end

local pendingUpdate = false
local function UpdateMountTrinket()
	if IsInInstance() then pendingUpdate = false; return end
	if InCombatLockdown() then pendingUpdate = true; return end
	pendingUpdate = false

	if IsPlayerOnMount() then
		local inDesert = ZONES[GetRealZoneText() or ""] or ZONES[GetSubZoneText() or ""]
		local hasRose = (GetInventoryItemID("player", 13) == 274648) or (GetInventoryItemID("player", 14) == 274648)
		for b = 0, 4 do
			for s = 1, (C_Container.GetContainerNumSlots(b) or 0) do
				local info = C_Container.GetContainerItemInfo(b, s)
				if info and info.itemID == 274648 then hasRose = true; break end
			end
		end

		if inDesert and hasRose then
			local id = C_EquipmentSet.GetEquipmentSetID(SET_DESERT)
			if id then
				if CanSaveWeaponsToSet() and C_EquipmentSet.GetItemIDs then
					local savedIDs = C_EquipmentSet.GetItemIDs(id)
					local weaponChanged = false
					if savedIDs then
						for _, wSlot in ipairs({ 16, 17, 18 }) do
							if (GetInventoryItemID("player", wSlot) or 0) ~= (savedIDs[wSlot] or 0) then
								weaponChanged = true
								break
							end
						end
					end
					if weaponChanged then
						C_Item.EquipItemByName(274648, 13)
						C_Timer.After(0.35, function()
							if IsInInstance() or InCombatLockdown() or not IsPlayerOnMount() then return end
							C_Item.EquipItemByName(11122, 14)
							EquipMountGear()
						end)
						C_Timer.After(0.8, function()
							if not IsInInstance() and not InCombatLockdown() and IsPlayerOnMount() then
								SaveSet(SET_DESERT, ICON_DESERT)
							end
						end)
						return
					end
				end

				UseSet(SET_DESERT)
				C_Timer.After(0.25, function()
					if IsInInstance() or InCombatLockdown() or not IsPlayerOnMount() then return end
					for slot in pairs(MOUNT_ENCHANTS) do
						local curLink = GetInventoryItemLink("player", slot)
						if not HasMountEnchant(slot, curLink) then
							local foundID = FindMountGearInBags(slot)
							if foundID then C_Item.EquipItemByName(foundID, slot) end
						end
					end
				end)
			else
				C_Item.EquipItemByName(274648, 13)
				C_Timer.After(0.35, function()
					if IsInInstance() or InCombatLockdown() or not IsPlayerOnMount() then return end
					C_Item.EquipItemByName(11122, 14)
					EquipMountGear()
				end)
				C_Timer.After(0.8, function()
					if not IsInInstance() and not InCombatLockdown() and IsPlayerOnMount() then
						SaveSet(SET_DESERT, ICON_DESERT)
					end
				end)
			end
		else
			local targetSlot = (zzzMyAddonCharDB and zzzMyAddonCharDB.mountTrinketSlot == 13) and 13 or 14
			local roseEquipped = (GetInventoryItemID("player", 13) == 274648) or (GetInventoryItemID("player", 14) == 274648)
			if roseEquipped then
				UseSet(SET_NORMAL)
				C_Timer.After(0.25, function()
					if not IsInInstance() and not InCombatLockdown() and IsPlayerOnMount() then
						C_Item.EquipItemByName(11122, targetSlot)
						EquipMountGear()
					end
				end)
			else
				C_Item.EquipItemByName(11122, targetSlot)
				EquipMountGear()
			end
		end
	else
		if NeedsNormalRestore() then
			UseSet(SET_NORMAL)
		end
	end
end

-- =========================================================================
-- 6. 이벤트 감지 및 자동 실행 트리거
-- =========================================================================
local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_ENTERING_WORLD")
ev:RegisterEvent("PLAYER_MOUNT_DISPLAY_CHANGED")
ev:RegisterEvent("PLAYER_CONTROL_LOST")
ev:RegisterEvent("PLAYER_CONTROL_GAINED")
ev:RegisterEvent("PLAYER_REGEN_ENABLED")
ev:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
ev:RegisterEvent("ZONE_CHANGED_NEW_AREA")
ev:SetScript("OnEvent", function(_, event, arg1)
	if IsInInstance() then return end

	if event == "ZONE_CHANGED_NEW_AREA" and not IsPlayerOnMount() then
		return
	end
	if event == "PLAYER_EQUIPMENT_CHANGED" and arg1 and arg1 <= 19 then
		if not IsPlayerOnMount() then BackupNormalSet() end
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
-- 7. 슬래시 명령어 (/당근, /carrot)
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
		PrintLocal("장비 세트(" .. SET_NORMAL .. ", " .. SET_DESERT .. ")를 초기화했습니다.")
		if not IsInInstance() and not IsPlayerOnMount() then BackupNormalSet() end
		return
	end

	if msg == "저장" or msg == "save" then
		local c13, c14 = GetInventoryItemID("player", 13), GetInventoryItemID("player", 14)
		if IsMountTrinket(c13) or IsMountTrinket(c14) then
			PrintLocal("|cffff5555당근 또는 사막의 장미가 장착된 상태에서는 저장할 수 없습니다.|r")
		elseif not CanSaveWeaponsToSet() then
			PrintLocal("|cffff5555낚싯대 또는 퀘스트 무기를 장착한 상태에서는 저장할 수 없습니다.|r")
		else
			SaveSet(SET_NORMAL, ICON_NORMAL, true)
			PrintLocal("현재 장신구 및 무기 세팅이 |cff00ff00[" .. SET_NORMAL .. "]|r 세트에 수동 저장되었습니다.")
		end
		return
	end

	local slot = (msg == "1" or msg == "위" or msg == "13") and 13 or (msg == "2" or msg == "아래" or msg == "14") and 14
	if slot then
		zzzMyAddonCharDB.mountTrinketSlot = slot
		PrintLocal("탈것 장신구 슬롯: " .. (slot == 13 and "1번(위쪽)" or "2번(아래쪽)"))
		if not IsInInstance() then
			UpdateMountTrinket()
		end
	else
		PrintLocal("사용법: /당근 1 | 2 | 저장 | 초기화")
	end
end

-- =========================================================================
-- 8. 패드 모드 시 장비 관리창 세트 목록 강제 복구 및 색상 강조
-- =========================================================================
local redNames = { ["zzz_평상시"] = true, ["zzz_사막탑승"] = true }
local eqHook = CreateFrame("Frame")
eqHook:RegisterEvent("PLAYER_LOGIN")
eqHook:SetScript("OnEvent", function()
	local pane = PaperDollFrame and PaperDollFrame.EquipmentManagerPane
	if pane and pane.ScrollBox then
		hooksecurefunc(pane.ScrollBox, "Update", function(box)
			box:ForEachFrame(function(row)
				if row.text and redNames[row.text:GetText()] then row.text:SetTextColor(1, 0.2, 0.2) end
			end)
		end)
	end
end)

-- =========================================================================
-- 9. 낚싯대 착용 중 전투 돌입 시 무기 자동 복구
-- =========================================================================
local savedMainHand, savedOffHand

local function SaveCurrentWeapons()
	if IsInInstance() then return end
	if not CanSaveWeaponsToSet() then return end

	local mhID = GetInventoryItemID("player", 16)
	local ohID = GetInventoryItemID("player", 17)
	if mhID then
		savedMainHand = mhID
		savedOffHand = ohID
	end
end

local function RestoreWeapons()
	if IsInInstance() then return end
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
weaponFrame:RegisterEvent("PLAYER_REGEN_DISABLED")

weaponFrame:SetScript("OnEvent", function(self, event, slot)
	if IsInInstance() then return end

	if event == "PLAYER_ENTERING_WORLD" then
		C_Timer.After(1.0, SaveCurrentWeapons)
	elseif event == "PLAYER_EQUIPMENT_CHANGED" then
		if slot == 16 or slot == 17 then
			SaveCurrentWeapons()
		end
	elseif event == "PLAYER_REGEN_DISABLED" then
		RestoreWeapons()
	end
end)

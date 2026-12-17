
local addonName = ...
local ns = zzzMyAddonNS

local ITEM_CARROT = 11122 -- 당근 달린 지팡이
local ITEM_DESERT_ROSE = 232018 -- 사막의 장미 (와우 포에버/디스커버리 ID)
local ITEM_DESERT_ROSE_NAME = "사막의 장미"

-- 사막의 장미 효과가 적용되는 사막 지역 영문/한글 키워드
local DESERT_ZONES = {
    ["타나리스"] = true, ["Tanaris"] = true,
    ["실리더스"] = true, ["Silithus"] = true,
    ["버섯구름 봉우리"] = true, ["Thousand Needles"] = true,
    ["황야의 땅"] = true, ["Badlands"] = true,
    ["잊혀진 땅"] = true, ["Desolace"] = true,
    ["줄파락"] = true, ["Zul'Farrak"] = true,
    ["안퀴라즈"] = true, ["Ahn'Qiraj"] = true,
    ["안퀴라즈 폐허"] = true, ["Ruins of Ahn'Qiraj"] = true,
    ["안퀴라즈 사원"] = true, ["Temple of Ahn'Qiraj"] = true,
}

local savedTrinketID = nil
local isMountTrinketEquipped = false

local function GetTargetSlot()
    return (zzzMyAddonCharDB and zzzMyAddonCharDB.mountTrinketSlot == 13) and 13 or 14
end

local function HasItemInBags(itemID, itemName)
    for bag = 0, 4 do
        local slots = C_Container.GetContainerNumSlots(bag) or 0
        for slot = 1, slots do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info then
                if info.itemID == itemID or (itemName and info.hyperlink and info.hyperlink:find(itemName, 1, true)) then
                    return info.itemID
                end
            end
        end
    end
    return nil
end

local function IsInDesert()
    local zone = GetRealZoneText() or ""
    local subZone = GetSubZoneText() or ""
    return DESERT_ZONES[zone] or DESERT_ZONES[subZone] or false
end

local function SafeEquipItem(itemID, slot)
    if C_Item and C_Item.EquipItemByName then
        C_Item.EquipItemByName(itemID, slot)
    elseif EquipItemByName then
        EquipItemByName(itemID, slot)
    end
end

local function UpdateMountTrinket()
    if InCombatLockdown() then return end
    local slot = GetTargetSlot()
    local curID = GetInventoryItemID("player", slot)

    if IsMounted() then
        local wantID = nil
        if IsInDesert() then
            wantID = HasItemInBags(ITEM_DESERT_ROSE, ITEM_DESERT_ROSE_NAME) or (curID == ITEM_DESERT_ROSE and curID)
        end
        if not wantID then
            wantID = HasItemInBags(ITEM_CARROT) or (curID == ITEM_CARROT and curID)
        end
        if wantID and curID ~= wantID then
            if curID and curID ~= ITEM_CARROT and curID ~= ITEM_DESERT_ROSE then
                savedTrinketID = curID
                zzzMyAddonCharDB = zzzMyAddonCharDB or {}
                zzzMyAddonCharDB.lastNormalTrinket = curID
            end
            SafeEquipItem(wantID, slot)
            isMountTrinketEquipped = true
        end
    elseif isMountTrinketEquipped or curID == ITEM_CARROT or curID == ITEM_DESERT_ROSE then
        local restoreID = savedTrinketID or (zzzMyAddonCharDB and zzzMyAddonCharDB.lastNormalTrinket)
        if restoreID and curID ~= restoreID and HasItemInBags(restoreID) then
            SafeEquipItem(restoreID, slot)
        end
        isMountTrinketEquipped = false
    end
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:RegisterEvent("PLAYER_MOUNT_DISPLAY_CHANGED")
ev:RegisterEvent("PLAYER_REGEN_ENABLED")
ev:RegisterEvent("ZONE_CHANGED_NEW_AREA")
ev:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then
        zzzMyAddonCharDB = zzzMyAddonCharDB or {}
        local cur = GetInventoryItemID("player", GetTargetSlot())
        if cur and cur ~= ITEM_CARROT and cur ~= ITEM_DESERT_ROSE then
            zzzMyAddonCharDB.lastNormalTrinket = cur
        end
    end
    C_Timer.After(0.1, UpdateMountTrinket)
end)

SLASH_ZZZCARROT1 = "/당근"
SLASH_ZZZCARROT2 = "/carrot"
SlashCmdList["ZZZCARROT"] = function(msg)
    if ns.IsCombatBlocked and ns.IsCombatBlocked() then return end
    zzzMyAddonCharDB = zzzMyAddonCharDB or {}
    local slot = (msg == "1" or msg == "위" or msg == "13") and 13 or (msg == "2" or msg == "아래" or msg == "14") and 14
    if slot then
        zzzMyAddonCharDB.mountTrinketSlot = slot
        ns.Print("탈것 장신구 슬롯이 " .. (slot == 13 and "1번(위쪽)" or "2번(아래쪽)") .. " 칸으로 설정되었습니다.")
        UpdateMountTrinket()
    else
        ns.Print("사용법: /당근 1 (위쪽 칸) 또는 /당근 2 (아래쪽 칸, 기본값)")
    end
end

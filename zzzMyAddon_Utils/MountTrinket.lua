
local addonName = ...
local ns = zzzMyAddonNS
local ZONES = {
    ["타나리스"]=1, ["Tanaris"]=1, ["실리더스"]=1, ["Silithus"]=1,
    ["버섯구름 봉우리"]=1, ["Thousand Needles"]=1, ["황야의 땅"]=1, ["Badlands"]=1,
    ["불모의 땅"]=1, ["The Barrens"]=1, ["Barrens"]=1, ["듀로타"]=1, ["Durotar"]=1,
    ["잊혀진 땅"]=1, ["Desolace"]=1, ["저주받은 땅"]=1, ["Blasted Lands"]=1,
    ["줄파락"]=1, ["Zul'Farrak"]=1,
}

local function IsMountItem(id)
    return id == 11122 or id == 274648
end

local function SaveSet(name, icon)
    if C_EquipmentSet.ClearIgnoredSlotsForSave then C_EquipmentSet.ClearIgnoredSlotsForSave() end
    local id = C_EquipmentSet.GetEquipmentSetID(name)
    if id then C_EquipmentSet.SaveEquipmentSet(id, icon or 134400) else C_EquipmentSet.CreateEquipmentSet(name, icon or 134400) end
end


local function UseSet(name)
    local id = C_EquipmentSet.GetEquipmentSetID(name)
    if id then C_EquipmentSet.UseEquipmentSet(id); return true end
end

local function BackupNormalSet()
    local c13, c14 = GetInventoryItemID("player", 13), GetInventoryItemID("player", 14)
    if c13 and c14 and not IsMountItem(c13) and not IsMountItem(c14) then
        SaveSet("zzz_평상시", 134400)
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
            if not UseSet("zzz_사막탑승") then
                C_Item.EquipItemByName(274648, 13)
                C_Timer.After(0.35, function() C_Item.EquipItemByName(11122, 14) end)
                C_Timer.After(0.8, function() SaveSet("zzz_사막탑승", 132261) end)
            end
        else
            local targetSlot = (zzzMyAddonCharDB and zzzMyAddonCharDB.mountTrinketSlot == 13) and 13 or 14
            local roseEquipped = (GetInventoryItemID("player", 13) == 274648) or (GetInventoryItemID("player", 14) == 274648)
            if roseEquipped then
                UseSet("zzz_평상시")
                C_Timer.After(0.25, function()
                    if not InCombatLockdown() and IsMounted() then C_Item.EquipItemByName(11122, targetSlot) end
                end)
            else
                C_Item.EquipItemByName(11122, targetSlot)
            end
        end
    else
        UseSet("zzz_평상시")
    end
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_ENTERING_WORLD")
ev:RegisterEvent("PLAYER_MOUNT_DISPLAY_CHANGED")
ev:RegisterEvent("PLAYER_REGEN_ENABLED")
ev:RegisterEvent("ZONE_CHANGED_NEW_AREA")
ev:RegisterEvent("ZONE_CHANGED")
ev:RegisterEvent("ZONE_CHANGED_INDOORS")
ev:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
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

SLASH_ZZZCARROT1, SLASH_ZZZCARROT2 = "/당근", "/carrot"
SlashCmdList["ZZZCARROT"] = function(msg)
    if ns.IsCombatBlocked and ns.IsCombatBlocked() then return end
    zzzMyAddonCharDB = zzzMyAddonCharDB or {}
    msg = strtrim(msg or ""):lower()
    if msg == "저장" or msg == "save" then
        local c13, c14 = GetInventoryItemID("player", 13), GetInventoryItemID("player", 14)
        if IsMountItem(c13) or IsMountItem(c14) then
            ns.Print("|cffff5555당근 또는 사막의 장미가 장착된 상태에서는 저장할 수 없습니다.|r")
        else
            SaveSet("zzz_평상시", 134400)
            ns.Print("현재 장신구 세팅이 |cff00ff00[zzz_평상시]|r 세트에 수동 저장되었습니다.")
        end
        return
    end
    local slot = (msg == "1" or msg == "위" or msg == "13") and 13 or (msg == "2" or msg == "아래" or msg == "14") and 14
    if slot then
        zzzMyAddonCharDB.mountTrinketSlot = slot
        ns.Print("탈것 장신구 슬롯: " .. (slot == 13 and "1번(위쪽)" or "2번(아래쪽)"))
        UpdateMountTrinket()
    else
        ns.Print("사용법: /당근 1 (위쪽) | /당근 2 (아래쪽) | /당근 저장 (현재 장비 수동 저장)")
    end
end

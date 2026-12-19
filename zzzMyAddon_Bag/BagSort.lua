local addonName = ...
local ns = zzzMyAddonNS

local DEFAULT_THRESHOLD, isAutoSorting, needsBagSort = 10, false, true

local function GetSortThreshold()
    if type(zzzMyAddonDB) == "table" and type(zzzMyAddonDB.bagSortThreshold) == "number" then
        return zzzMyAddonDB.bagSortThreshold
    end
    return DEFAULT_THRESHOLD
end

local watch = CreateFrame("Frame")
watch:RegisterEvent("BAG_UPDATE_DELAYED")
watch:SetScript("OnEvent", function() if not isAutoSorting then needsBagSort = true end end)

local function GetNormalBagStats()
    local total, free = 0, 0
    for bagID = 0, (NUM_BAG_SLOTS or 4) do
        local slots = C_Container.GetContainerNumSlots(bagID)
        if slots and slots > 0 then
            local f, family = C_Container.GetContainerNumFreeSlots(bagID)
            if family == 0 then total, free = total + slots, free + (f or 0) end
        end
    end
    return (total == 0) and 100 or ((free / total) * 100), free, total
end

local function RunBagSort()
    if InCombatLockdown() or isAutoSorting then return false end
    isAutoSorting, needsBagSort = true, false
    if C_Container and C_Container.SortBags then C_Container.SortBags() elseif SortBags then SortBags() end
    C_Timer.After(0.6, function() isAutoSorting = false end)
    return true
end
ns.DoSortBags = RunBagSort

SLASH_MYSORTBAGS1, SLASH_MYSORTBAGS2 = "/sortbags", "/가방정리"
SlashCmdList["MYSORTBAGS"] = function(rawArg)
    if ns.IsCombatBlocked() then return end
    zzzMyAddonDB = zzzMyAddonDB or {}
    local arg = strtrim(rawArg or ""):lower()
    local ratio, freeCnt, totalCnt = GetNormalBagStats()
    if arg == "" then
        if RunBagSort() then ns.Print("가방을 정리했습니다.") end
        return
    end
    if arg == "상태" or arg == "확인" or arg == "status" then
        local th = GetSortThreshold()
        ns.Print(th < 0 and string.format("자동 정리: |cffff5555꺼짐|r (빈 칸 %d/%d)", freeCnt, totalCnt)
            or string.format("자동 정리 기준: |cffffcc00%d%% 이하|r (빈 칸 %d/%d, %.1f%%)", th, freeCnt, totalCnt, ratio))
        return
    elseif arg == "끄기" or arg == "off" then
        if GetSortThreshold() >= 0 then zzzMyAddonDB.lastBagSortThreshold = GetSortThreshold() end
        zzzMyAddonDB.bagSortThreshold = -1
        ns.Print("자동 가방 정리가 |cffff5555비활성화|r되었습니다.")
        return
    elseif arg == "켜기" or arg == "on" then
        zzzMyAddonDB.bagSortThreshold = zzzMyAddonDB.lastBagSortThreshold or DEFAULT_THRESHOLD
        needsBagSort = true
        ns.Print(string.format("자동 가방 정리가 |cff00ff00활성화|r되었습니다. (%d%% 이하)", zzzMyAddonDB.bagSortThreshold))
        return
    end
    local pct = tonumber((arg:gsub("%%", "")))
    if pct and pct >= 0 and pct <= 100 then
        local v = math.floor(pct)
        zzzMyAddonDB.bagSortThreshold, zzzMyAddonDB.lastBagSortThreshold, needsBagSort = v, v, true
        ns.Print(string.format("자동 정리 기준: |cffffcc00%d%% 이하|r", v))
    else
        ns.Print("사용법: /가방정리 [0~100 | 켜기 | 끄기 | 상태]")
    end
end

local function CheckAutoSortOnOpen()
    if InCombatLockdown() or isAutoSorting or not needsBagSort or GetSortThreshold() < 0 then return end
    local r, _, tot = GetNormalBagStats()
    if tot > 0 and r <= GetSortThreshold() then RunBagSort() end
end

hooksecurefunc("ToggleAllBags", CheckAutoSortOnOpen)
hooksecurefunc("OpenAllBags", CheckAutoSortOnOpen)
hooksecurefunc("ToggleBag", function(id) if id and id >= 0 and id <= 4 then CheckAutoSortOnOpen() end end)

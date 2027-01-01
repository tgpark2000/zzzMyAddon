local addonName = ...
local ns = zzzMyAddonNS

local function PrintLocal(msg)
    if ns then
        ns.Print("|cffffd100[가방정리]|r " .. msg)
    else
        DEFAULT_CHAT_FRAME:AddMessage("|cffffd100[가방정리]|r " .. msg)
    end
end

local DEFAULT_THRESHOLD, isAutoSorting, needsBagSort = 10, false, true

-- 캐릭터별 DB 반환 및 기존 계정 공용 설정 자동 마이그레이션
local function GetCharDB()
    if type(zzzMyAddonCharDB) ~= "table" then
        zzzMyAddonCharDB = {}
    end
    if zzzMyAddonCharDB.bagSortThreshold == nil and type(zzzMyAddonDB) == "table" and type(zzzMyAddonDB.bagSortThreshold) == "number" then
        zzzMyAddonCharDB.bagSortThreshold = zzzMyAddonDB.bagSortThreshold
        zzzMyAddonCharDB.lastBagSortThreshold = zzzMyAddonDB.lastBagSortThreshold
    end
    return zzzMyAddonCharDB
end

local function GetSortThreshold()
    local db = GetCharDB()
    if type(db.bagSortThreshold) == "number" then
        return db.bagSortThreshold
    end
    return DEFAULT_THRESHOLD
end

local watch = CreateFrame("Frame")
watch:RegisterEvent("BAG_UPDATE_DELAYED")
watch:SetScript("OnEvent", function() if not isAutoSorting then needsBagSort = true end end)

-- 일반 가방(0~4번, family == 0)만 집계 (재료 가방 및 특수 가방 완전 제외)
local function GetNormalBagStats()
    local total, free = 0, 0
    local reagentBagID = (Enum and Enum.BagIndex and Enum.BagIndex.ReagentBag) or 5

    for bagID = 0, 4 do
        if bagID ~= reagentBagID then
            local slots = C_Container.GetContainerNumSlots(bagID)
            if slots and slots > 0 then
                local f, family = C_Container.GetContainerNumFreeSlots(bagID)
                -- family == 0 인 일반 가방만 총 슬롯과 빈 슬롯에 포함
                if family == 0 then
                    total = total + slots
                    free = free + (f or 0)
                end
            end
        end
    end

    local ratio = (total == 0) and 100 or ((free / total) * 100)
    return ratio, free, total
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
    local db = GetCharDB()
    local arg = strtrim(rawArg or ""):lower()
    local ratio, freeCnt, totalCnt = GetNormalBagStats()
    if arg == "" then
        if RunBagSort() then PrintLocal("가방을 정리했습니다.") end
        return
    end
    if arg == "상태" or arg == "확인" or arg == "status" then
        local th = GetSortThreshold()
        PrintLocal(th < 0 and string.format("자동 정리: |cffff5555꺼짐|r (빈 칸 %d/%d)", freeCnt, totalCnt)
            or string.format("자동 정리 기준: |cffffcc00%d%% 이하|r (빈 칸 %d/%d, %.1f%%)", th, freeCnt, totalCnt, ratio))
        return
    elseif arg == "끄기" or arg == "off" then
        if GetSortThreshold() >= 0 then db.lastBagSortThreshold = GetSortThreshold() end
        db.bagSortThreshold = -1
        PrintLocal("자동 가방 정리가 |cffff5555비활성화|r되었습니다.")
        return
    elseif arg == "켜기" or arg == "on" then
        db.bagSortThreshold = db.lastBagSortThreshold or DEFAULT_THRESHOLD
        needsBagSort = true
        PrintLocal(string.format("자동 가방 정리가 |cff00ff00활성화|r되었습니다. (%d%% 이하)", db.bagSortThreshold))
        return
    end
    local pct = tonumber((arg:gsub("%%", "")))
    if pct and pct >= 0 and pct <= 100 then
        local v = math.floor(pct)
        db.bagSortThreshold, db.lastBagSortThreshold, needsBagSort = v, v, true
        PrintLocal(string.format("자동 정리 기준: |cffffcc00%d%% 이하|r", v))
    else
        PrintLocal("사용법: /가방정리 [0~100 | 켜기 | 끄기 | 상태]")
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

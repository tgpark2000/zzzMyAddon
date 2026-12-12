local addonName, ns = ...

-- =========================================================================
-- 1. 상태 변수 및 설정값
-- =========================================================================
local waypointQueue = {}
local ARRIVAL_DISTANCE = 15 -- 도착 판정 거리 (15m)

local dbInitFrame = CreateFrame("Frame")
dbInitFrame:RegisterEvent("PLAYER_LOGIN")
dbInitFrame:SetScript("OnEvent", function()
    zzzMyAddonCharDB = zzzMyAddonCharDB or {}
    zzzMyAddonCharDB.waypoints = zzzMyAddonCharDB.waypoints or {}
    waypointQueue = zzzMyAddonCharDB.waypoints

    if #waypointQueue > 0 and not InCombatLockdown() then
        local firstWp = waypointQueue[1]
        local point = UiMapPoint.CreateFromCoordinates(firstWp.mapID, firstWp.x / 100, firstWp.y / 100)
        C_Map.SetUserWaypoint(point)
        C_SuperTrack.SetSuperTrackedUserWaypoint(true)
    end
end)

local ARRIVAL_DISTANCE = 15 -- 도착 판정 거리 (15m)

-- =========================================================================
-- 2. 지역명 검색 및 좌표 파싱 유틸리티
-- =========================================================================
local function FindMapIDByName(searchName)
    if not searchName or searchName == "" then return nil end
    local target = searchName:gsub("%s+", ""):lower()

    for id = 1, 3000 do
        local info = C_Map.GetMapInfo(id)
        if info and info.name and (info.mapType == Enum.UIMapType.Zone or info.mapType == Enum.UIMapType.City) then
            local mapName = info.name:gsub("%s+", ""):lower()
            if mapName == target then
                return id, info.name
            end
        end
    end
    return nil
end

local function ParseWaypointArgs(text)
    -- 앞쪽 지역명(선택), X, Y 좌표, 뒤쪽 메모(선택) 분리
    local zoneInput, xStr, yStr, note = text:match("^(.-)%s*([%d%.]+)[%s,]+([%d%.]+)%s*(.*)$")
    local x, y = tonumber(xStr), tonumber(yStr)
    if not x or not y or x < 0 or x > 100 or y < 0 or y > 100 then
        return nil
    end

    zoneInput = strtrim(zoneInput or "")
    note = strtrim(note or "")
    local mapID, zoneName
    if zoneInput ~= "" then
        mapID, zoneName = FindMapIDByName(zoneInput)
        if not mapID then
            ns.Print(string.format("|cffff5555'%s' 지역을 찾을 수 없습니다.|r", zoneInput))
            return false
        end
    else
        mapID = C_Map.GetBestMapForUnit("player")
        if not mapID then
            ns.Print("|cffff5555현재 지역의 지도 정보를 불러올 수 없습니다.|r")
            return false
        end
        local info = C_Map.GetMapInfo(mapID)
        zoneName = info and info.name or "현재 지역"
    end
    return { mapID = mapID, zoneName = zoneName, x = x, y = y, note = note }
end

local function FormatNoteSuffix(wp)
    if wp.note and wp.note ~= "" then
        return " - |cff88ccff" .. wp.note .. "|r"
    end
    return ""
end

local function SetActivePin(wp)
    if C_Map.HasUserWaypoint() then
        C_Map.ClearUserWaypoint()
    end
    local point = UiMapPoint.CreateFromCoordinates(wp.mapID, wp.x / 100, wp.y / 100)
    C_Map.SetUserWaypoint(point)
    C_SuperTrack.SetSuperTrackedUserWaypoint(true)
end

local function AdvanceQueue(isSkipped)
    local finished = table.remove(waypointQueue, 1)
    local noteTag = ""
    if finished and finished.note and finished.note ~= "" then
        noteTag = string.format("(|cff88ccff%s|r)", finished.note)
    end

    if #waypointQueue > 0 then
        local nextWp = waypointQueue[1]
        SetActivePin(nextWp)
        local actionText = isSkipped and "경유지를 건너뛰었습니다." or string.format("목적지%s에 도착했습니다!", noteTag)
        ns.Print(string.format("%s 다음 핀: %s (|cffffcc00%.1f, %.1f|r)%s [남은 경유지: %d개]", actionText, nextWp.zoneName, nextWp.x, nextWp.y, FormatNoteSuffix(nextWp), #waypointQueue))
    else
        if C_Map.HasUserWaypoint() then
            C_Map.ClearUserWaypoint()
        end
        local endText = isSkipped and "남은 경유지가 없어 핀을 삭제했습니다." or string.format("최종 목적지%s에 도착하여 핀을 삭제했습니다!", noteTag)
        ns.Print(endText)
    end
end


C_Timer.NewTicker(0.5, function()
    if InCombatLockdown() then return end
    if #waypointQueue == 0 or not C_Map.HasUserWaypoint() then return end

    local currentWp = waypointQueue[1]
    local playerMapID = C_Map.GetBestMapForUnit("player")
    if playerMapID ~= currentWp.mapID then return end

    local dist = C_Navigation and C_Navigation.GetDistance and C_Navigation.GetDistance()
    if dist and dist > 0 and dist <= ARRIVAL_DISTANCE then
        AdvanceQueue(false)
    end
end)

SLASH_ZZZPIN1 = "/좌표"
SLASH_ZZZPIN2 = "/pin"

SlashCmdList["ZZZPIN"] = function(msg)
    if ns.IsCombatBlocked and ns.IsCombatBlocked() then return end
    msg = strtrim(msg or "")

    -- 1. 전체 삭제 (/좌표 삭제)
    if msg == "삭제" or msg == "지우기" or msg == "clear" or msg == "c" then
        wipe(waypointQueue)
        if C_Map.HasUserWaypoint() then
            C_Map.ClearUserWaypoint()
            ns.Print("지도 핀과 대기열을 모두 삭제했습니다.")
        else
            ns.Print("|cffff9900현재 찍혀 있는 핀이 없습니다.|r")
        end
        return
    end

    -- 2. 현재 경유지 건너뛰기 (/좌표 다음)
    if msg == "다음" or msg == "스킵" or msg == "next" or msg == "skip" then
        if #waypointQueue > 0 then
            AdvanceQueue(true)
        else
            ns.Print("|cffff9900대기 중인 다음 경유지가 없습니다.|r")
        end
        return
    end

    -- 3. 대기열 목록 확인 (/좌표 목록)
    if msg == "목록" or msg == "list" then
        if #waypointQueue == 0 then
            ns.Print("|cffff9900현재 등록된 경유지가 없습니다.|r")
        else
            ns.Print(string.format("현재 등록된 경유지 (총 %d개):", #waypointQueue))
            for i, wp in ipairs(waypointQueue) do
                local tag = (i == 1) and "|cff00ff00[현재]|r" or string.format("|cffaaaaaa[%d]|r", i)
                print(string.format("  %s %s (|cffffcc00%.1f, %.1f|r)%s", tag, wp.zoneName, wp.x, wp.y, FormatNoteSuffix(wp)))
            end
        end
        return
    end

    -- 4. 대기열에 경유지 추가 (/좌표 추가 ...)
    local addArgs = msg:match("^추가%s+(.+)$") or msg:match("^add%s+(.+)$")
    if addArgs then
        local wp = ParseWaypointArgs(addArgs)
        if wp == false then return end
        if not wp then
            ns.Print("사용법: |cffffff00/좌표 추가 63.7 50.1 [메모]|r 또는 |cffffff00/좌표 추가 던 모로 63.7 50.1 [메모]|r")
            return
        end

        table.insert(waypointQueue, wp)
        if #waypointQueue == 1 then
            SetActivePin(wp)
            ns.Print(string.format("%s (|cffffcc00%.1f, %.1f|r)%s 위치에 핀을 찍었습니다.", wp.zoneName, wp.x, wp.y, FormatNoteSuffix(wp)))
        else
            ns.Print(string.format("대기열 %d번 추가: %s (|cffffcc00%.1f, %.1f|r)%s", #waypointQueue, wp.zoneName, wp.x, wp.y, FormatNoteSuffix(wp)))
        end
        return
    end

    -- 5. 단일 핀 즉시 찍기 및 대기열 초기화 (/좌표 ...)
    local wp = ParseWaypointArgs(msg)
    if wp == false then return end
    if not wp then
        ns.Print("사용법: |cffffff00/좌표 [지역명] X Y [메모]|r | |cffffff00/좌표 추가 [지역명] X Y [메모]|r")
        ns.Print("관리: |cffffff00/좌표 목록|r | |cffffff00/좌표 다음|r | |cffffff00/좌표 삭제|r")
        return
    end

    wipe(waypointQueue)
    table.insert(waypointQueue, wp)
    SetActivePin(wp)
    ns.Print(string.format("%s (|cffffcc00%.1f, %.1f|r)%s 위치에 핀을 찍었습니다.", wp.zoneName, wp.x, wp.y, FormatNoteSuffix(wp)))
end

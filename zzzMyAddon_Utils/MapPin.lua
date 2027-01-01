local addonName = ...
local ns = zzzMyAddonNS

local function PrintLocal(msg)
    if ns then
        ns.Print("|cffffd100[MapPin]|r " .. msg)
    else
        DEFAULT_CHAT_FRAME:AddMessage("|cffffd100[MapPin]|r " .. msg)
    end
end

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
            PrintLocal(string.format("|cffff5555'%s' 지역을 찾을 수 없습니다.|r", zoneInput))
            return false
        end
    else
        mapID = C_Map.GetBestMapForUnit("player")
        if not mapID then
            PrintLocal("|cffff5555현재 지역의 지도 정보를 불러올 수 없습니다.|r")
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
        PrintLocal(string.format("%s 다음 핀: %s (|cffffcc00%.1f, %.1f|r)%s [남은 경유지: %d개]", actionText, nextWp.zoneName, nextWp.x, nextWp.y, FormatNoteSuffix(nextWp), #waypointQueue))
    else
        if C_Map.HasUserWaypoint() then
            C_Map.ClearUserWaypoint()
        end
        local endText = isSkipped and "남은 경유지가 없어 핀을 삭제했습니다." or string.format("최종 목적지%s에 도착하여 핀을 삭제했습니다!", noteTag)
        PrintLocal(endText)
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

-- =========================================================================
-- 3. 멀티라인 일괄 붙여넣기 팝업 UI
-- =========================================================================
local pasteWin = nil

local function ShowWaypointPasteUI()
    if not pasteWin then
        local f = CreateFrame("Frame", "zzzMyAddonWayPasteUI", UIParent, "BasicFrameTemplateWithInset")
        f:SetSize(420, 260)
        f:SetPoint("CENTER")
        f:SetFrameStrata("DIALOG")
        f:EnableMouse(true)
        f:SetMovable(true)
        f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", f.StartMoving)
        f:SetScript("OnDragStop", f.StopMovingOrSizing)

        f.TitleText:SetText("좌표 일괄 붙여넣기 (/way)")

        local sf = CreateFrame("ScrollFrame", nil, f, "UIPanelScrollFrameTemplate")
        sf:SetPoint("TOPLEFT", 14, -32)
        sf:SetPoint("BOTTOMRIGHT", -32, 42)

        local eb = CreateFrame("EditBox", nil, sf)
        eb:SetMultiLine(true)
        eb:SetFontObject(ChatFontNormal)
        eb:SetWidth(365)
        eb:SetAutoFocus(false) -- true에서 false로 변경
        eb:SetScript("OnEscapePressed", function(self)
            self:ClearFocus()
            f:Hide()
        end)
        sf:SetScrollChild(eb)
        f.editBox = eb

        -- 배경 클릭 시에도 입력창 포커스 유지
        sf:EnableMouse(true)
        sf:SetScript("OnMouseDown", function() eb:SetFocus() end)

        local btnAdd = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        btnAdd:SetSize(110, 24)
        btnAdd:SetPoint("BOTTOMRIGHT", -14, 12)
        btnAdd:SetText("일괄 등록")
        btnAdd:SetScript("OnClick", function()
            local rawText = eb:GetText() or ""
            local count = 0
            for line in rawText:gmatch("[^\r\n]+") do
                local trimmed = strtrim(line)
                if trimmed ~= "" then
                    -- 앞의 /way, /좌표, /pin 접두사가 있으면 제거하고 좌표만 추출
                    local body = trimmed:gsub("^/[wW][aA][yY]%s+", "")
                                        :gsub("^/[pP][iI][nN]%s+", "")
                                        :gsub("^/좌표%s+", "")
                    local item = ParseWaypointArgs(body)
                    if item then
                        waypointQueue[#waypointQueue + 1] = item
                        if #waypointQueue == 1 then
                            SetActivePin(item)
                        end
                        count = count + 1
                    end
                end
            end

            if count > 0 then
                PrintLocal(string.format("총 %d개의 경유지가 대기열에 등록되었습니다. (현재 대기열: %d개)", count, #waypointQueue))
            else
                PrintLocal("|cffff9900유효한 좌표 형식을 찾지 못했습니다.|r")
            end

            eb:SetText("")
            f:Hide()
        end)

        local btnClear = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        btnClear:SetSize(90, 24)
        btnClear:SetPoint("RIGHT", btnAdd, "LEFT", -8, 0)
        btnClear:SetText("비우기")
        btnClear:SetScript("OnClick", function()
            eb:SetText("")
            eb:SetFocus()
        end)

        pasteWin = f
    end

    pasteWin.editBox:SetText("")
    pasteWin:Show()
    pasteWin.editBox:SetFocus()
end

SLASH_ZZZPIN1 = "/좌표"
SLASH_ZZZPIN2 = "/pin"
SLASH_ZZZPIN3 = "/way"

SlashCmdList["ZZZPIN"] = function(msg)
    if ns.IsCombatBlocked and ns.IsCombatBlocked() then return end
    msg = strtrim(msg or "")

    -- 1. 전체 삭제 및 초기화 (/좌표 초기화, /좌표 삭제)
    if msg == "초기화" or msg == "삭제" or msg == "지우기" or msg == "clear" or msg == "reset" or msg == "c" then
        wipe(waypointQueue)
        if C_Map.HasUserWaypoint() then
            C_Map.ClearUserWaypoint()
            PrintLocal("지도 핀과 대기열을 모두 초기화했습니다.")
        else
            PrintLocal("|cffff9900현재 찍혀 있는 핀이 없습니다.|r")
        end
        return
    end

        -- 1-1. 일괄 붙여넣기 창 열기 (/좌표 붙여넣기, /way paste)
    if msg == "붙여넣기" or msg == "입력" or msg == "paste" or msg == "p" then
        ShowWaypointPasteUI()
        return
    end

    -- 2. 단독 입력 시 목록 출력 (/좌표)
    if msg == "" then
        if #waypointQueue == 0 then
            PrintLocal("|cffff9900등록된 경유지가 없습니다.|r")
        else
            PrintLocal("경유지 목록 (" .. #waypointQueue .. "개):")
            for i, w in ipairs(waypointQueue) do
                PrintLocal(string.format(" %d. %s (%.1f, %.1f)%s", i, w.zoneName, w.x, w.y, FormatNoteSuffix(w)))
            end
        end
        return
    end

    -- 3. 현재 경유지 건너뛰기 (/좌표 다음)
    if msg == "다음" or msg == "스킵" or msg == "next" or msg == "skip" then
        if #waypointQueue > 0 then AdvanceQueue(true)
        else PrintLocal("|cffff9900대기 중인 다음 경유지가 없습니다.|r") end
        return
    end

    -- 4. 새로운 단일 핀으로 덮어쓰기 (/좌표 새핀 X Y, /way new X Y)
    local newParam = msg:match("^새핀%s+(.+)$") or msg:match("^덮어쓰기%s+(.+)$") or msg:match("^new%s+(.+)$")
    if newParam then
        local item = ParseWaypointArgs(newParam)
        if not item then return end
        waypointQueue = { item }
        zzzMyAddonCharDB.waypoints = waypointQueue
        SetActivePin(item)
        PrintLocal(string.format("%s (%.1f, %.1f)%s 새 핀 설정", item.zoneName, item.x, item.y, FormatNoteSuffix(item)))
        return
    end

    -- 5. 좌표 입력 시 대기열에 자동 등록 (기존 '추가' 키워드도 호환)
    local coordInput = msg:match("^추가%s+(.+)$") or msg:match("^add%s+(.+)$") or msg
    local item = ParseWaypointArgs(coordInput)
    if not item then
        PrintLocal("사용법: /좌표 [지역] X Y [메모] | 새핀 | 다음 | 초기화")
        return
    end

    waypointQueue[#waypointQueue + 1] = item
    if #waypointQueue == 1 then
        SetActivePin(item)
        PrintLocal(string.format("%s (%.1f, %.1f)%s 핀 설정", item.zoneName, item.x, item.y, FormatNoteSuffix(item)))
    else
        PrintLocal(string.format("%s (%.1f, %.1f)%s 대기열 등록 (#%d)", item.zoneName, item.x, item.y, FormatNoteSuffix(item), #waypointQueue))
    end
end

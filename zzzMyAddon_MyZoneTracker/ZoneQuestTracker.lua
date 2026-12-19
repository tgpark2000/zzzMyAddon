local addonName = ...
local ns = zzzMyAddonNS
local QuestieDB, ZoneDB

local f = CreateFrame("Frame", "MyZoneTrackerFrame", UIParent, "BackdropTemplate")
f:SetSize(260, 400)
f:SetPoint("TOPRIGHT", Minimap, "BOTTOMRIGHT", 0, -25)
f:SetBackdrop({ bgFile = "Interface\\Tooltips\\UI-Tooltip-Background", tile = true, tileSize = 16 })
f:SetBackdropColor(0, 0, 0, 0) -- 완전 투명 배경    

-- 블리자드 기본 추적창 숨기기
local function HideDefaultTracker()
    if QuestWatchFrame then
        QuestWatchFrame:Hide()
        QuestWatchFrame:SetScript("OnShow", function(self) self:Hide() end)
    end
    if ObjectiveTrackerFrame then
        ObjectiveTrackerFrame:Hide()
        ObjectiveTrackerFrame:SetScript("OnShow", function(self) self:Hide() end)
    end
end

-- 텍스트 라인 풀(Pool) 관리
local FONT_SIZE = 14 -- 원하는 폰트 크기 (기본 12 / 추천 13~14)
local lines = {}
local function GetLine(index)
    if not lines[index] then
        local fs = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        fs:SetJustifyH("LEFT")
        fs:SetWidth(260) -- 글자가 커진 만큼 가로 폭도 살짝 여유 있게 조정

        -- 외곽선 없이 폰트 크기만 조절하고 진한 그림자 적용
        local fontFile = fs:GetFont()
        fs:SetFont(fontFile, FONT_SIZE, "")
        fs:SetShadowColor(0, 0, 0, 1)
        fs:SetShadowOffset(1.5, -1.5)

        lines[index] = fs
    end
    return lines[index]
end



-- 좌표 테이블(spawns)에 현재 지역 ID가 있는지 확인
local function HasZoneInSpawns(spawns, currentZoneID)
    if type(spawns) ~= "table" then return false end
    if spawns[currentZoneID] or spawns[tostring(currentZoneID)] or spawns[tonumber(currentZoneID)] then
        return true
    end
    return false
end

-- NPC 또는 오브젝트 목록에서 현재 지역 스폰 여부 확인
local function CheckEntitiesInZone(entityList, isObject, currentZoneID)
    if type(entityList) ~= "table" then return false end
    for _, id in pairs(entityList) do
        if type(id) == "number" then
            local spawns = isObject and QuestieDB.QueryObjectSingle(id, "spawns") or QuestieDB.QueryNPCSingle(id, "spawns")
            if HasZoneInSpawns(spawns, currentZoneID) then
                return true
            end
        end
    end
    return false
end

-- Questie DB에서 해당 퀘스트가 현재 지역(currentZoneID)에 속하는지 판별
local function IsQuestInCurrentZone(questID, isComplete, currentZoneID)
    if not QuestieDB or not ZoneDB then return false end
    local quest = QuestieDB.GetQuest(questID)
    if not quest then return false end

    -- 1. 완료된 퀘스트는 '완료 보고 NPC/오브젝트 위치' 확인
    if isComplete == true or isComplete == 1 then
        if quest.Finishes then
            if CheckEntitiesInZone(quest.Finishes.NPC, false, currentZoneID) then return true end
            if CheckEntitiesInZone(quest.Finishes.GameObject, true, currentZoneID) then return true end
            if CheckEntitiesInZone(quest.Finishes[1], false, currentZoneID) then return true end
            if CheckEntitiesInZone(quest.Finishes[2], true, currentZoneID) then return true end
            if CheckEntitiesInZone(quest.Finishes, false, currentZoneID) then return true end
        end
        if QuestieDB.QueryQuestSingle then
            local finishedBy = QuestieDB.QueryQuestSingle(questID, "finishedBy")
            if type(finishedBy) == "table" then
                if CheckEntitiesInZone(finishedBy[1], false, currentZoneID) then return true end
                if CheckEntitiesInZone(finishedBy[2], true, currentZoneID) then return true end
            end
        end
        return false
    end

    -- 2. 진행 중인 퀘스트는 '목표(몬스터/오브젝트/아이템) 스폰 위치' 확인
    local clientObjs = C_QuestLog and C_QuestLog.GetQuestObjectives and C_QuestLog.GetQuestObjectives(questID)
    local hasObjectives = (clientObjs and #clientObjs > 0) or false
    if quest.Objectives then
        if quest.Objectives[1] and #quest.Objectives[1] > 0 then
            hasObjectives = true
            for _, obj in ipairs(quest.Objectives[1]) do
                if HasZoneInSpawns(QuestieDB.QueryNPCSingle(obj[1], "spawns"), currentZoneID) then return true end
            end
        end
        if quest.Objectives[2] and #quest.Objectives[2] > 0 then
            hasObjectives = true
            for _, obj in ipairs(quest.Objectives[2]) do
                if HasZoneInSpawns(QuestieDB.QueryObjectSingle(obj[1], "spawns"), currentZoneID) then return true end
            end
        end
        if quest.Objectives[3] and #quest.Objectives[3] > 0 then
            hasObjectives = true
            for _, obj in ipairs(quest.Objectives[3]) do
                local itemId = obj[1]
                local npcDrops = QuestieDB.QueryItemSingle(itemId, "npcDrops")
                if npcDrops then
                    for _, npcId in ipairs(npcDrops) do
                        if HasZoneInSpawns(QuestieDB.QueryNPCSingle(npcId, "spawns"), currentZoneID) then return true end
                    end
                end
                local objDrops = QuestieDB.QueryItemSingle(itemId, "objectDrops")
                if objDrops then
                    for _, objId in ipairs(objDrops) do
                        if HasZoneInSpawns(QuestieDB.QueryObjectSingle(objId, "spawns"), currentZoneID) then return true end
                    end
                end
            end
        end
    end

    -- 목표(사냥/수집)가 아예 없는 순수 대화·탐험 퀘스트일 때만 기본 지역(zoneOrSort)으로 판별
    if not hasObjectives and quest.zoneOrSort and quest.zoneOrSort == currentZoneID then
        return true
    end

    return false
end

-- 화면 갱신 함수
local function UpdateTracker(debugMode)
    if not QuestieDB and QuestieLoader then
        QuestieDB = QuestieLoader:ImportModule("QuestieDB")
        ZoneDB = QuestieLoader:ImportModule("ZoneDB")
    end
    if not QuestieDB or not ZoneDB then
        if debugMode then print("|cffff0000[MZT] QuestieDB 또는 ZoneDB가 아직 로드되지 않았습니다.|r") end
        return
    end

    for _, fs in ipairs(lines) do
        fs:Hide()
    end

    local uiMapID = C_Map.GetBestMapForUnit("player")
    local currentZoneID = uiMapID and ZoneDB:GetAreaIdByUiMapId(uiMapID)

    local inInstance, instanceType = IsInInstance()
    if inInstance and (instanceType == "party" or instanceType == "raid") then
        local _, _, _, _, _, _, _, instanceID = GetInstanceInfo()
        if instanceID and ZoneDB.instanceIdToAreaId and ZoneDB.instanceIdToAreaId[instanceID] then
            currentZoneID = ZoneDB.instanceIdToAreaId[instanceID]
        end
    end

    if not currentZoneID then
        if debugMode then print("|cffff0000[MZT] 현재 지역의 ZoneID를 찾지 못했습니다. uiMapID:|r", tostring(uiMapID)) end
        return
    end

    local lineIdx = 1
    local yOffset = -8
    local zoneName = GetRealZoneText() or "현재 지역"

    local headerLine = GetLine(lineIdx)
    headerLine:ClearAllPoints()
    headerLine:SetPoint("TOPLEFT", f, "TOPLEFT", 8, yOffset)
    headerLine:SetText(string.format("|cff00ccff[%s 퀘스트]|r", zoneName))
    headerLine:Show()
    lineIdx = lineIdx + 1
    yOffset = yOffset - 20

    local numEntries = C_QuestLog and C_QuestLog.GetNumQuestLogEntries and C_QuestLog.GetNumQuestLogEntries() or 0
    local foundCount = 0

    if debugMode then
        print(string.format("|cff00ccff[MZT 디버그] uiMapID:%s / currentZoneID:%s / 일지항목:%d|r", tostring(uiMapID), tostring(currentZoneID), numEntries))
    end

    for i = 1, numEntries do
        local info = C_QuestLog.GetInfo(i)
        if info and not info.isHeader and info.questID and info.questID > 0 then
            local isComplete = C_QuestLog.IsComplete and C_QuestLog.IsComplete(info.questID) or false
            local matched = IsQuestInCurrentZone(info.questID, isComplete, currentZoneID)

            if debugMode then
                local q = QuestieDB.GetQuest(info.questID)
                local finInfo = "없음"
                if q and q.Finishes then
                    finInfo = string.format("NPC:%s / Obj:%s / [1]:%s", tostring(q.Finishes.NPC), tostring(q.Finishes.GameObject), tostring(q.Finishes[1]))
                end
                print(string.format(" - [%d] %s | 완료:%s | 매칭:%s | Finishes(%s)", info.questID, info.title, tostring(isComplete), tostring(matched), finInfo))
            end

            if matched then
                foundCount = foundCount + 1

                local level = info.level or UnitLevel("player")
                local color = GetQuestDifficultyColor(level)
                local hexColor = string.format("|cff%02x%02x%02x", color.r * 255, color.g * 255, color.b * 255)

                local tagText = ""
                if C_QuestLog.GetQuestTagInfo then
                    local tagInfo = C_QuestLog.GetQuestTagInfo(info.questID)
                    if tagInfo and tagInfo.tagName then
                        tagText = " (" .. tagInfo.tagName .. ")"
                    end
                elseif info.questTag then
                    tagText = " (" .. info.questTag .. ")"
                end

                local titleLine = GetLine(lineIdx)
                titleLine:ClearAllPoints()
                titleLine:SetPoint("TOPLEFT", f, "TOPLEFT", 8, yOffset)

                if isComplete then
                    titleLine:SetText(string.format("%s[%d] %s%s |cff00ff00(완료)|r", hexColor, level, info.title or "", tagText))
                else
                    titleLine:SetText(string.format("%s[%d] %s%s|r", hexColor, level, info.title or "", tagText))
                end
                titleLine:Show()
                lineIdx = lineIdx + 1
                yOffset = yOffset - 16

                local objectives = C_QuestLog.GetQuestObjectives(info.questID)
                if objectives then
                    for _, obj in ipairs(objectives) do
                        if obj.text then
                            local objLine = GetLine(lineIdx)
                            objLine:ClearAllPoints()
                            objLine:SetPoint("TOPLEFT", f, "TOPLEFT", 16, yOffset)
                            if obj.finished then
                                objLine:SetText("|cff888888- " .. obj.text .. "|r")
                            else
                                objLine:SetText("|cffffffff- " .. obj.text .. "|r")
                            end
                            objLine:Show()
                            lineIdx = lineIdx + 1
                            yOffset = yOffset - 14
                        end
                    end
                end
                yOffset = yOffset - 6
            end
        end
    end

    if foundCount == 0 then
        local emptyLine = GetLine(lineIdx)
        emptyLine:ClearAllPoints()
        emptyLine:SetPoint("TOPLEFT", f, "TOPLEFT", 8, yOffset)
        emptyLine:SetText("|cff999999현재 지역에서 진행/완료할 퀘스트 없음|r")
        emptyLine:Show()
        yOffset = yOffset - 20
    end

    f:SetHeight(math.abs(yOffset) + 8)
end

-- 슬래시 명령어 (/mzt) 등록
SLASH_MYZONETRACKER1 = "/mzt"
SlashCmdList["MYZONETRACKER"] = function()
    UpdateTracker(true)
end
-- 이벤트 등록
f:RegisterEvent("PLAYER_ENTERING_WORLD")
f:RegisterEvent("ZONE_CHANGED_NEW_AREA")
f:RegisterEvent("QUEST_LOG_UPDATE")
f:SetScript("OnEvent", function(self, event)
    if event == "PLAYER_ENTERING_WORLD" then
        HideDefaultTracker()
        C_Timer.After(2.0, function() UpdateTracker(false) end)
    else
        UpdateTracker(false)
    end
end)
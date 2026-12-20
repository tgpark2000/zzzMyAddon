local addonName = ...
local ns = zzzMyAddonNS
local QuestieDB, ZoneDB

local f = CreateFrame("Frame", "MyZoneTrackerFrame", UIParent, "BackdropTemplate")
f:SetSize(300, 400)
f:SetPoint("TOPRIGHT", Minimap, "BOTTOMRIGHT", 20, -25)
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
local OBJ_FONT_SIZE = 13 -- 퀘스트 내용(목표) 폰트 크기
local DEFAULT_FONT_FILE = GameFontNormal:GetFont()
local lines = {}
local function GetLine(index)
    if not lines[index] then
        local fs = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        fs:SetJustifyH("LEFT")
        fs:SetWidth(310) -- 글자가 커진 만큼 가로 폭도 살짝 여유 있게 조정

        -- 외곽선 없이 폰트 크기만 조절하고 진한 그림자 적용
        fs:SetFont(DEFAULT_FONT_FILE, FONT_SIZE, "")
        fs:SetShadowColor(0, 0, 0, 1)
        fs:SetShadowOffset(1.5, -1.5)

        lines[index] = fs
    end
    return lines[index]
end

-- 퀘스트 제목 클릭 버튼 풀(Pool) 관리 (무오염 퀘스트 창 오픈 & 선택)
local function OpenAndFocusHeader(questId)
    if WorldMapFrame and not WorldMapFrame:IsShown() then return end
    local targetHeaderIdx = nil
    local curHeaderIdx = nil
    local total = C_QuestLog.GetNumQuestLogEntries()

    for i = 1, total do
        local row = C_QuestLog.GetInfo(i)
        if row and row.isHeader then
            curHeaderIdx = i
        elseif row and row.questID == questId then
            targetHeaderIdx = curHeaderIdx
            break
        end
    end

    if not targetHeaderIdx then return end

    for i = total, 1, -1 do
        local row = C_QuestLog.GetInfo(i)
        if row and row.isHeader and not row.isCollapsed and CollapseQuestHeader then
            CollapseQuestHeader(i)
        end
    end

    for i = 1, C_QuestLog.GetNumQuestLogEntries() do
        local row = C_QuestLog.GetInfo(i)
        if row and row.isHeader then
            curHeaderIdx = i
        elseif row and row.questID == questId then
            if curHeaderIdx and ExpandQuestHeader then
                ExpandQuestHeader(curHeaderIdx)
            end
            if QuestScrollFrame and QuestScrollFrame.SetVerticalScroll then
                QuestScrollFrame:SetVerticalScroll(math.max(0, (curHeaderIdx - 2) * 16))
            end
            return
        end
    end
end

local titleButtons = {}
local function GetTitleButton(index)
    if not titleButtons[index] then
        local btn = CreateFrame("Button", "MyZoneTrackerTitleBtn" .. index, f, "SecureActionButtonTemplate")
        btn:RegisterForClicks("AnyUp", "AnyDown")
        btn:SetAttribute("useOnKeyDown", false)
        btn:SetAttribute("type", "macro")
        btn:SetAttribute("macrotext", "/click [nomod:shift] QuestLogMicroButton")
        btn:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
        btn:SetScript("PostClick", function(self, _, down)
            if down or InCombatLockdown() or not self.questID then return end
            local qID = self.questID
            local activeEdit = ChatEdit_GetActiveWindow and ChatEdit_GetActiveWindow()
            if activeEdit and IsShiftKeyDown() then
                local qLevel = self.questLevel or UnitLevel("player")
                local qTitle = self.questTitle or ""
                local link = (GetQuestLink and GetQuestLink(qID))
                    or string.format("|cffffff00|Hquest:%d:%d|h[%s]|h|r", qID, qLevel, qTitle)
                activeEdit:Insert(link)
            else
                C_Timer.After(0.12, function() OpenAndFocusHeader(qID) end)
            end
        end)
        titleButtons[index] = btn
    end
    return titleButtons[index]
end

local itemButtons = {}
local function GetItemButton(index)
    if not itemButtons[index] then
        local btn = CreateFrame("Button", "MyZoneTrackerItemBtn" .. index, f, "SecureActionButtonTemplate")
        btn:SetSize(32, 32)
        btn:RegisterForClicks("AnyUp", "AnyDown") -- 최신 클라이언트 호환 클릭 등록
        btn:SetAttribute("type", "item")

        -- 아이템 아이콘 텍스처
        btn.icon = btn:CreateTexture(nil, "ARTWORK")
        btn.icon:SetAllPoints(btn)

        -- 마우스 오버 하이라이트 테두리
        btn:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")

        -- 마우스 올렸을 때 툴팁 표시
        btn:SetScript("OnEnter", function(self)
            if self.itemLink then
                GameTooltip:SetOwner(self, "ANCHOR_LEFT")
                GameTooltip:SetHyperlink(self.itemLink)
                GameTooltip:Show()
            end
        end)
        btn:SetScript("OnLeave", function()
            GameTooltip:Hide()
        end)

        itemButtons[index] = btn
    end
    return itemButtons[index]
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

    -- 0. 퀘스트 자체 소속 지역(zoneOrSort)이 현재 지역과 일치하면 무조건 표시 (필드/던전 공통)
    if quest.zoneOrSort and quest.zoneOrSort > 0 and quest.zoneOrSort == currentZoneID then
        return true
    end
    
    -- quest.Objectives 대신 항상 QueryQuestSingle로 정확한 DB 원본 조회
    local objs = QuestieDB.QueryQuestSingle and QuestieDB.QueryQuestSingle(questID, "objectives")

    if type(objs) == "table" then
        -- 몬스터 처치 목표 (objs[1])
        for _, v in ipairs(objs[1] or {}) do
            local npcID = type(v) == "table" and v[1] or v
            if npcID and HasZoneInSpawns(QuestieDB.QueryNPCSingle(npcID, "spawns"), currentZoneID) then return true end
        end
        -- 오브젝트 상호작용 목표 (objs[2])
        for _, obj in ipairs(objs[2] or {}) do
            local objID = type(obj) == "table" and obj[1] or obj
            if objID and HasZoneInSpawns(QuestieDB.QueryObjectSingle(objID, "spawns"), currentZoneID) then return true end
        end
        -- 아이템 수집 목표 (objs[3])
        for _, obj in ipairs(objs[3] or {}) do
            local itemID = type(obj) == "table" and obj[1] or obj
            if itemID then
                -- 몬스터 드랍 확인
                local npcDrops = QuestieDB.QueryItemSingle(itemID, "npcDrops")
                if npcDrops then
                    for _, id in ipairs(npcDrops) do
                        if HasZoneInSpawns(QuestieDB.QueryNPCSingle(id, "spawns"), currentZoneID) then return true end
                    end
                end
                -- 오브젝트(알/상자/수정 등) 드랍 확인
                local objDrops = QuestieDB.QueryItemSingle(itemID, "objectDrops")
                if objDrops then
                    for _, id in ipairs(objDrops) do
                        if HasZoneInSpawns(QuestieDB.QueryObjectSingle(id, "spawns"), currentZoneID) then return true end
                    end
                end
            end
        end
    end


    -- 3. 목표(사냥/수집)가 아예 없는 순수 대화·탐험 퀘스트일 때만 기본 지역(zoneOrSort)으로 판별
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

    -- 전투 중에는 보안 버튼(아이템 클릭 버튼) 위치를 바꿀 수 없으므로 보류
    if InCombatLockdown() then
        f.pendingUpdate = true
        return
    end
    f.pendingUpdate = false

    for _, fs in ipairs(lines) do
        fs:Hide()
    end

    for _, btn in ipairs(itemButtons or {}) do
        btn:Hide()
    end

    for _, btn in ipairs(titleButtons or {}) do
        btn:Hide()
    end

    local uiMapID = C_Map.GetBestMapForUnit("player")
    local currentZoneID = nil
    local checkMapID = uiMapID
    while checkMapID and checkMapID > 0 do
        local mapped = ZoneDB:GetAreaIdByUiMapId(checkMapID)
        if mapped and mapped > 0 then
            currentZoneID = mapped
            break
        end
        local mapInfo = C_Map.GetMapInfo(checkMapID)
        checkMapID = mapInfo and mapInfo.parentMapID
    end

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
    local btnIdx = 1
    local titleBtnIdx = 1
    local yOffset = -8
    local zoneName = GetRealZoneText() or "현재 지역"

    local headerLine = GetLine(lineIdx)
    headerLine:ClearAllPoints()
    headerLine:SetWidth(288)
    headerLine:SetFont(DEFAULT_FONT_FILE, FONT_SIZE, "")
    headerLine:SetPoint("TOPLEFT", f, "TOPLEFT", 8, yOffset)
    headerLine:SetText(string.format("|cff00ccff[%s 퀘스트]|r", zoneName))
    headerLine:Show()
    lineIdx = lineIdx + 1
    yOffset = yOffset - 20

    local numEntries = C_QuestLog and C_QuestLog.GetNumQuestLogEntries and C_QuestLog.GetNumQuestLogEntries() or 0
    local foundCount = 0
    local currentHeaderName = ""
    local realZone = GetRealZoneText() or ""
    local subZone = GetSubZoneText() or ""
    local subZoneAreaID = nil
    if subZone ~= "" and ZoneDB then
        local tbl = (ZoneDB.private and ZoneDB.private.subZoneToParentZone) or ZoneDB.subZoneToParentZone
        if tbl then
            subZoneAreaID = tbl[subZone]
        end
    end

    for i = 1, numEntries do
        local info = C_QuestLog.GetInfo(i)
        if info and info.isHeader then
            currentHeaderName = info.title or ""
        elseif info and not info.isHeader and info.questID and info.questID > 0 then
            local isComplete = C_QuestLog.IsComplete and C_QuestLog.IsComplete(info.questID) or false
            local matched = false

            if inInstance then
                -- 던전/공격대 내부에서는 오직 현재 인스턴스 소속 퀘스트만 표시
                matched = IsQuestInCurrentZone(info.questID, isComplete, currentZoneID)
            else
                -- 필드에서는 현재 지역 + 퀘스트 로그 헤더 + 현재 지도에 핀이 찍힌 비(非)인스턴스 퀘스트 포함
                local headerMatched = (not isComplete) and (
                    (currentHeaderName == realZone)
                    or (subZone ~= "" and currentHeaderName == subZone)
                )
                local onMapNonInstance = (not isComplete)
                    and C_QuestLog.IsOnMap and C_QuestLog.IsOnMap(info.questID)
                    and not (ZoneDB and ZoneDB.instanceIdToAreaId and tContains(ZoneDB.instanceIdToAreaId, QuestieDB.QueryQuestSingle(info.questID, "zoneOrSort")))

                matched = headerMatched
                    or onMapNonInstance
                    or IsQuestInCurrentZone(info.questID, isComplete, currentZoneID)
                    or (subZoneAreaID and IsQuestInCurrentZone(info.questID, isComplete, subZoneAreaID))
            end

            if matched then
                foundCount = foundCount + 1

                -- 해당 퀘스트에 사용 가능한 특수 아이템이 있는지 확인
                local itemLink, itemIcon
                if GetQuestLogSpecialItemInfo then
                    itemLink, itemIcon = GetQuestLogSpecialItemInfo(i)
                end
                local hasUseItem = (itemLink ~= nil and itemIcon ~= nil)

                local level = info.level or UnitLevel("player")
                local color = GetQuestDifficultyColor(level)
                local hexColor = string.format("|cff%02x%02x%02x", color.r * 255, color.g * 255, color.b * 255)

                local tagInfo = C_QuestLog.GetQuestTagInfo and C_QuestLog.GetQuestTagInfo(info.questID)
                local tagText = ""

                local levelPlus = ""
                local tagID = tagInfo and tagInfo.tagID
                local rawTag = (tagInfo and tagInfo.tagName) or info.questTag or ""

                if rawTag == "던전" or rawTag == "Dungeon" or tagID == 81 then
                    levelPlus = "D"
                elseif rawTag == "정예" or rawTag == "공격대" or rawTag == "영웅"
                    or rawTag == "Elite" or rawTag == "Raid" or rawTag == "Heroic"
                    or tagID == 1 or tagID == 62 or tagID == 85 then
                    levelPlus = "+"
                end

                local questTopY = yOffset
                local textLeftX = 8
                local textMaxW  = 288

                if hasUseItem then
                    local itemBtn = GetItemButton(btnIdx)
                    itemBtn:ClearAllPoints()
                    itemBtn:SetPoint("TOPRIGHT", f, "TOPLEFT", -4, questTopY)
                    itemBtn.icon:SetTexture(itemIcon)
                    itemBtn.itemLink = itemLink
                    itemBtn:SetAttribute("item", itemLink)
                    itemBtn:Show()
                    btnIdx = btnIdx + 1
                end

                local titleLine = GetLine(lineIdx)
                titleLine:ClearAllPoints()
                titleLine:SetWidth(textMaxW)
                titleLine:SetFont(DEFAULT_FONT_FILE, FONT_SIZE, "")
                titleLine:SetPoint("TOPLEFT", f, "TOPLEFT", textLeftX, yOffset)
                if isComplete then
                    titleLine:SetText(string.format("%s[%d%s] %s%s |cff00ff00(완료)|r", hexColor, level, levelPlus, info.title or "", tagText))
                else
                    titleLine:SetText(string.format("%s[%d%s] %s%s|r", hexColor, level, levelPlus, info.title or "", tagText))
                end
                titleLine:Show()

                local titleHeight = titleLine:GetStringHeight()
                local tBtn = GetTitleButton(titleBtnIdx)
                tBtn:ClearAllPoints()
                tBtn:SetPoint("TOPLEFT", f, "TOPLEFT", textLeftX - 2, yOffset + 2)
                tBtn:SetSize(textMaxW, titleHeight + 4)
                tBtn.questLogIndex = i
                tBtn.questID = info.questID
                tBtn.questLevel = level
                tBtn.questTitle = info.title or ""
                tBtn:Show()
                titleBtnIdx = titleBtnIdx + 1
                lineIdx = lineIdx + 1
                yOffset = yOffset - (titleHeight + 4)

                local objectives = C_QuestLog.GetQuestObjectives(info.questID)
                if objectives then
                    for _, obj in ipairs(objectives) do
                        if obj.text then
                            local objLine = GetLine(lineIdx)
                            objLine:ClearAllPoints()
                            objLine:SetFont(DEFAULT_FONT_FILE, OBJ_FONT_SIZE, "")
                            objLine:SetWidth(textMaxW - 10)
                            objLine:SetPoint("TOPLEFT", f, "TOPLEFT", textLeftX + 10, yOffset)
                            if obj.finished then
                                objLine:SetText("|cff888888- " .. obj.text .. "|r")
                            else
                                objLine:SetText("|cffffffff- " .. obj.text .. "|r")
                            end
                            objLine:Show()
                            lineIdx = lineIdx + 1
                            local textHeight = objLine:GetStringHeight()
                            yOffset = yOffset - (textHeight + 4)
                        end
                    end
                end

                if hasUseItem then
                    local iconBottom = questTopY - 34
                    if yOffset > iconBottom then
                        yOffset = iconBottom
                    end
                end

                yOffset = yOffset - 6
            end
        end
    end

    if foundCount == 0 then
        local emptyLine = GetLine(lineIdx)
        emptyLine:ClearAllPoints()
        emptyLine:SetWidth(288)
        emptyLine:SetFont(DEFAULT_FONT_FILE, FONT_SIZE, "")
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
f:RegisterEvent("PLAYER_REGEN_ENABLED") -- 전투 종료 시 보류된 UI 갱신
f:SetScript("OnEvent", function(self, event)
    if event == "PLAYER_ENTERING_WORLD" then
        HideDefaultTracker()
        C_Timer.After(2.0, function() UpdateTracker(false) end)
    elseif event == "PLAYER_REGEN_ENABLED" then
        if f.pendingUpdate then
            UpdateTracker(false)
        end
    else
        UpdateTracker(false)
    end
end)

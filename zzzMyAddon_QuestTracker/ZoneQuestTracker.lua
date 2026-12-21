local addonName = ...
local ns = zzzMyAddonNS
local QuestieDB, ZoneDB

local f = CreateFrame("Frame", "MyZoneTrackerFrame", UIParent, "BackdropTemplate")
f:SetSize(300, 400)
f:SetPoint("TOPRIGHT", Minimap, "BOTTOMRIGHT", 20, -25)
f:SetBackdrop({
    bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    tile = true,
    tileSize = 16,
    edgeSize = 12,
    insets = { left = 3, right = 3, top = 3, bottom = 3 },
})
f:SetBackdropColor(0, 0, 0, 0)       -- 기본 완전 투명 배경
f:SetBackdropBorderColor(0, 0, 0, 0) -- 기본 완전 투명 테두리

-- 배경 표시 상태 제어 함수
local function SetTrackerHighlight(show)
    if show then
        f:SetBackdropColor(0, 0, 0, 0.55)
        f:SetBackdropBorderColor(0.6, 0.8, 1.0, 0.8)
    else
        f:SetBackdropColor(0, 0, 0, 0)
        f:SetBackdropBorderColor(0, 0, 0, 0)
    end
end

-- 드래그 이동 설정 (Shift + 좌클릭 드래그)
f:SetMovable(true)
f:SetClampedToScreen(true)
f:EnableMouse(true)
f:RegisterForDrag("LeftButton")

-- 마우스가 추적창 위에 있을 때 Shift 키 상태에 따라 반투명 배경 토글
f:SetScript("OnEnter", function(self)
    self.isMouseOver = true
    if not InCombatLockdown() and IsShiftKeyDown() then
        SetTrackerHighlight(true)
    end
end)

f:SetScript("OnLeave", function(self)
    self.isMouseOver = false
    if not self.isDragging then
        SetTrackerHighlight(false)
    end
end)

f:RegisterEvent("MODIFIER_STATE_CHANGED")

f:SetScript("OnDragStart", function(self)
    if not InCombatLockdown() and IsShiftKeyDown() then
        self.isDragging = true
        SetTrackerHighlight(true)
        self:StartMoving()
    end
end)

f:SetScript("OnDragStop", function(self)
    self.isDragging = false
    self:StopMovingOrSizing()
    if not (self.isMouseOver and IsShiftKeyDown()) then
        SetTrackerHighlight(false)
    end

    local point, _, relativePoint, xOfs, yOfs = self:GetPoint()
    zzzMyAddonCharDB = zzzMyAddonCharDB or {}
    zzzMyAddonCharDB.trackerPos = {
        point = point,
        relativePoint = relativePoint,
        x = xOfs,
        y = yOfs,
    }
end)

-- 캐릭터별 저장된 위치 불러오기 및 초기화 함수
local function RestoreTrackerPosition()
    if zzzMyAddonCharDB and zzzMyAddonCharDB.trackerPos then
        local pos = zzzMyAddonCharDB.trackerPos
        f:ClearAllPoints()
        f:SetPoint(pos.point, UIParent, pos.relativePoint, pos.x, pos.y)
    end
end

local function ResetTrackerPosition()
    if zzzMyAddonCharDB then
        zzzMyAddonCharDB.trackerPos = nil
    end
    f:ClearAllPoints()
    f:SetPoint("TOPRIGHT", Minimap, "BOTTOMRIGHT", 20, -25)
    print("|cff00ccff[MZT]|r 현재 캐릭터의 추적창 위치가 기본값으로 초기화되었습니다.")
end

-- 필드에서 좌표 반경 내 목표를 띄울 기준 거리 (지도 좌표 0~100 기준, 12 = 12% 반경)
local NEARBY_RADIUS = 12.0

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
local FONT_SIZE = 14     -- 원하는 폰트 크기 (기본 12 / 추천 13~14)
local OBJ_FONT_SIZE = 13 -- 퀘스트 내용(목표) 폰트 크기
local DEFAULT_FONT_FILE = GameFontNormal:GetFont()
local lines = {}
local function GetLine(index)
    if not lines[index] then
        local fs = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        fs:SetJustifyH("LEFT")
        fs:SetWidth(310)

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
        -- Shift 또는 Alt 키를 누른 상태에서는 퀘스트 로그 창이 열리지 않도록 조건 변경
        btn:SetAttribute("macrotext", "/click [nomod:shift,nomod:alt] QuestLogMicroButton")
        btn:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
        btn:SetScript("PostClick", function(self, _, down)
            if down or InCombatLockdown() or not self.questID then return end
            local qID = self.questID
            local activeEdit = ChatEdit_GetActiveWindow and ChatEdit_GetActiveWindow()

            if IsAltKeyDown() then
                -- 파티/공격대 참여 중일 때만 공유 실행
                if IsInGroup() then
                    if SelectQuestLogEntry and self.questLogIndex then
                        SelectQuestLogEntry(self.questLogIndex)
                    end
                    if C_QuestLog and C_QuestLog.SetSelectedQuest then
                        C_QuestLog.SetSelectedQuest(qID)
                    end
                    if QuestLogPushQuest then
                        QuestLogPushQuest()
                        print(string.format("|cff00ccff[MZT]|r [%s] 퀘스트를 파티에 공유했습니다.", self.questTitle or ""))
                    end
                else
                    print("|cffff9900[MZT]|r 파티 또는 공격대에 속해 있을 때만 퀘스트를 공유할 수 있습니다.")
                end
            elseif activeEdit and IsShiftKeyDown() then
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
        btn:RegisterForClicks("AnyUp", "AnyDown")
        btn:SetAttribute("type", "item")

        btn.icon = btn:CreateTexture(nil, "ARTWORK")
        btn.icon:SetAllPoints(btn)
        btn:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")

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

-- Questie 대륙 가상 ZoneID(10000+)를 실제 uiMapID로 연결
local SPECIAL_AREA_TO_UIMAP = {
    [10074] = 1415, -- Questie 동부 왕국 대륙 가상 ID -> 동부 왕국 uiMapID
    [10073] = 1414, -- Questie 칼림도어 대륙 가상 ID -> 칼림도어 uiMapID
}

local CITY_UIMAP_IDS = {
    [1453] = true, [1454] = true, [1455] = true,
    [1456] = true, [1457] = true, [1458] = true,
}

-- Questie 스폰 좌표를 플레이어 현재 위치와 비교해 반경 내 존재 여부 확인 (클래식 대륙 좌표 직접 지원)
local function IsCoordsNearbyOnMap(spawnZoneID, coordsList, playerUiMapID, px, py, radius)
    if type(coordsList) ~= "table" or not playerUiMapID or not px or not py then return false end

    local zNum = tonumber(spawnZoneID)
    local spawnUiMapID = (zNum and SPECIAL_AREA_TO_UIMAP[zNum])
        or (ZoneDB and ZoneDB.GetUiMapIdByAreaId and zNum and ZoneDB:GetUiMapIdByAreaId(zNum))
    if not spawnUiMapID then return false end

    -- 대륙 지도(1415 동부 왕국 / 1414 칼림도어) 기준일 경우 대도시 제외 후 거리 비교
    if spawnUiMapID == 1415 or spawnUiMapID == 1414 then
        if CITY_UIMAP_IDS[playerUiMapID] then
            return false
        end

        -- 검은바위 산 및 양쪽 입구 서브존 예외 처리 (대륙 좌표 투영 오차 보정)
        local realZone = GetRealZoneText() or ""
        local subZone = GetSubZoneText() or ""
        if realZone == "검은바위 산"
            or subZone == "석공 작업장"
            or subZone == "갈음질 채석장"
            or subZone == "작열하는 교각" then
            return true
        end

        local contPos = C_Map and C_Map.GetPlayerMapPosition and C_Map.GetPlayerMapPosition(spawnUiMapID, "player")
        if contPos then
            local cpx, cpy = contPos.x * 100, contPos.y * 100
            local contRadius = 4.9
            for _, coord in ipairs(coordsList) do
                if type(coord) == "table" and coord[1] and coord[2] then
                    local dist = math.sqrt((coord[1] - cpx) ^ 2 + (coord[2] - cpy) ^ 2)
                    if contRadius >= dist then
                        return true
                    end
                end
            end
        end
        return false
    end

    -- 일반 지역 지도(uiMapID)가 일치할 경우 직접 비교
    if spawnUiMapID == playerUiMapID then
        for _, coord in ipairs(coordsList) do
            if type(coord) == "table" and coord[1] and coord[2] then
                local dist = math.sqrt((coord[1] - px) ^ 2 + (coord[2] - py) ^ 2)
                if radius >= dist then
                    return true
                end
            end
        end
    end

    return false
end


-- 검은바위 산 내부 인스턴스 ZoneID 목록 (야외/산 입구에서 인던 전용 퀘스트가 섞여 나오는 것을 방지)
local BRM_INSTANCE_ZONES = {
    [1584] = true, -- 검은바위 나락
    [1583] = true, -- 검은바위 첨탑
    [2717] = true, -- 화산 심장부
    [2677] = true, -- 검은날개 둥지
}

-- 좌표 테이블(spawns)이 유효 지역에 있거나, 필드에서 현재 위치 반경 내에 있는지 확인
local function HasValidSpawns(spawns, validZoneSet, isField, playerUiMapID, px, py)
    if type(spawns) ~= "table" then return false end

    -- 필드(인던 바깥) 상태일 때, 목표 스폰에 검은바위 산 인스턴스(나락/첨탑 등)가 포함되어 있으면 인던 전용 퀘스트로 간주해 제외
    if isField then
        for zKey, _ in pairs(spawns) do
            local zNum = tonumber(zKey)
            if zNum and BRM_INSTANCE_ZONES[zNum] then
                return false
            end
        end
    end

    for zKey, coordsList in pairs(spawns) do
        local zNum = tonumber(zKey)
        if (zNum and validZoneSet[zNum]) or validZoneSet[zKey] then
            return true
        end
        if isField and zNum and IsCoordsNearbyOnMap(zNum, coordsList, playerUiMapID, px, py, NEARBY_RADIUS) then
            return true
        end
    end
    return false
end

-- NPC 또는 오브젝트 목록에서 유효 스폰 여부 확인
local function CheckEntitiesInZone(entityList, isObject, validZoneSet, isField, playerUiMapID, px, py)
    if type(entityList) ~= "table" then return false end
    for _, id in pairs(entityList) do
        if type(id) == "number" then
            local spawns = isObject and QuestieDB.QueryObjectSingle(id, "spawns") or
                QuestieDB.QueryNPCSingle(id, "spawns")
            if HasValidSpawns(spawns, validZoneSet, isField, playerUiMapID, px, py) then
                return true
            end
        end
    end
    return false
end

-- 개별 목표(몬스터/오브젝트/아이템)가 현재 유효 지역이나 반경 내에 있는지 확인
local function IsSingleObjectiveInZone(objType, id, validZoneSet, isField, playerUiMapID, px, py)
    if not id then return false end
    if objType == "monster" then
        return HasValidSpawns(QuestieDB.QueryNPCSingle(id, "spawns"), validZoneSet, isField, playerUiMapID, px, py)
    elseif objType == "object" then
        return HasValidSpawns(QuestieDB.QueryObjectSingle(id, "spawns"), validZoneSet, isField, playerUiMapID, px, py)
    elseif objType == "item" then
        local npcDrops = QuestieDB.QueryItemSingle(id, "npcDrops")
        if npcDrops then
            for _, npcID in ipairs(npcDrops) do
                if HasValidSpawns(QuestieDB.QueryNPCSingle(npcID, "spawns"), validZoneSet, isField, playerUiMapID, px, py) then
                    return true
                end
            end
        end
        local objDrops = QuestieDB.QueryItemSingle(id, "objectDrops")
        if objDrops then
            for _, objID in ipairs(objDrops) do
                if HasValidSpawns(QuestieDB.QueryObjectSingle(objID, "spawns"), validZoneSet, isField, playerUiMapID, px, py) then
                    return true
                end
            end
        end
    end
    return false
end

-- Questie DB에서 해당 퀘스트가 현재 위치/지역에 표시되어야 하는지 판별
local function IsQuestValidForLocation(questID, isComplete, validZoneSet, isField, playerUiMapID, px, py)
    if not QuestieDB or not ZoneDB then return false end
    local quest = QuestieDB.GetQuest(questID)
    if not quest then return false end

    -- 1. 완료된 퀘스트는 '완료 보고 NPC/오브젝트 위치' 확인
    if isComplete == true or isComplete == 1 then
        if quest.Finishes then
            if CheckEntitiesInZone(quest.Finishes.NPC, false, validZoneSet, isField, playerUiMapID, px, py) then return true end
            if CheckEntitiesInZone(quest.Finishes.GameObject, true, validZoneSet, isField, playerUiMapID, px, py) then return true end
            if CheckEntitiesInZone(quest.Finishes[1], false, validZoneSet, isField, playerUiMapID, px, py) then return true end
            if CheckEntitiesInZone(quest.Finishes[2], true, validZoneSet, isField, playerUiMapID, px, py) then return true end
            if CheckEntitiesInZone(quest.Finishes, false, validZoneSet, isField, playerUiMapID, px, py) then return true end
        end
        if QuestieDB.QueryQuestSingle then
            local finishedBy = QuestieDB.QueryQuestSingle(questID, "finishedBy")
            if type(finishedBy) == "table" then
                if CheckEntitiesInZone(finishedBy[1], false, validZoneSet, isField, playerUiMapID, px, py) then return true end
                if CheckEntitiesInZone(finishedBy[2], true, validZoneSet, isField, playerUiMapID, px, py) then return true end
            end
        end
        return false
    end

    -- 검은바위 산 내부 및 입구(채석장/교각)에서 수행하는 야외/반인던 파밍 퀘스트 예외 처리 (4286: 좋은 물건)
    if isField and not isComplete and questID == 4286 then
        local realZone = GetRealZoneText() or ""
        local subZone = GetSubZoneText() or ""
        if realZone == "검은바위 산" or subZone == "갈음질 채석장" or subZone == "작열하는 교각" then
            return true
        end
    end

    -- 3. 미완료된 목표(몬스터/오브젝트/아이템)의 스폰 위치 및 필드 좌표 반경 확인
    local clientObjs = C_QuestLog and C_QuestLog.GetQuestObjectives and C_QuestLog.GetQuestObjectives(questID)
    local hasObjectives = (clientObjs and #clientObjs > 0) or false
    local objs = QuestieDB.QueryQuestSingle and QuestieDB.QueryQuestSingle(questID, "objectives")

    if type(objs) == "table" then
        -- Questie DB 목표를 클라이언트 목표 표시 순서(몬스터 -> 오브젝트 -> 아이템)대로 평탄화
        local flatDBObjs = {}
        for _, v in ipairs(objs[1] or {}) do
            local id = type(v) == "table" and v[1] or v
            if id then table.insert(flatDBObjs, { type = "monster", id = id }) end
        end
        for _, v in ipairs(objs[2] or {}) do
            local id = type(v) == "table" and v[1] or v
            if id then table.insert(flatDBObjs, { type = "object", id = id }) end
        end
        for _, v in ipairs(objs[3] or {}) do
            local id = type(v) == "table" and v[1] or v
            if id then table.insert(flatDBObjs, { type = "item", id = id }) end
        end

        -- 클라이언트 목표 수와 DB 목표 수가 일치하면 '미완료(not finished)' 목표만 위치 검사
        if clientObjs and #clientObjs == #flatDBObjs then
            for idx, dbObj in ipairs(flatDBObjs) do
                if not clientObjs[idx].finished then
                    if IsSingleObjectiveInZone(dbObj.type, dbObj.id, validZoneSet, isField, playerUiMapID, px, py) then
                        return true
                    end
                end
            end
        else
            -- 목표 개수가 다른 특수 퀘스트(평판, 탐험 등 혼합)는 기존처럼 전체 목표 검사
            for _, dbObj in ipairs(flatDBObjs) do
                if IsSingleObjectiveInZone(dbObj.type, dbObj.id, validZoneSet, isField, playerUiMapID, px, py) then
                    return true
                end
            end
        end
    end

    -- 3-1. 트리거/이벤트 목표(objs[4]) 좌표 확인
    if type(objs) == "table" and type(objs[4]) == "table" then
        for _, trig in ipairs(objs[4]) do
            local spawns = (type(trig) == "table") and (trig.spawns or trig[2])
            if spawns and HasValidSpawns(spawns, validZoneSet, isField, playerUiMapID, px, py) then
                return true
            end
        end
    end

    -- 4. DB 목표 데이터가 아예 비어 있는 특수/커스텀 퀘스트일 때만 소속 지역으로 표시
    local hasAnyDBObj = type(objs) == "table" and (
        #(objs[1] or {}) > 0 or #(objs[2] or {}) > 0 or #(objs[3] or {}) > 0 or #(objs[4] or {}) > 0
    )
    if (not hasObjectives or not hasAnyDBObj) and quest.zoneOrSort and validZoneSet[quest.zoneOrSort] then
        return true
    end

    -- 4. 목표가 없는 순수 대화·탐험 퀘스트일 때 기본 지역으로 판별
    if not hasObjectives and quest.zoneOrSort and validZoneSet[quest.zoneOrSort] then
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

    if InCombatLockdown() then
        f.pendingUpdate = true
        return
    end
    f.pendingUpdate = false

    for _, fs in ipairs(lines) do fs:Hide() end
    for _, btn in ipairs(itemButtons or {}) do btn:Hide() end
    for _, btn in ipairs(titleButtons or {}) do btn:Hide() end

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
    local isDungeonOrRaid = inInstance and (instanceType == "party" or instanceType == "raid")
    if isDungeonOrRaid then
        local _, _, _, _, _, _, _, instanceID = GetInstanceInfo()
        if instanceID and ZoneDB.instanceIdToAreaId and ZoneDB.instanceIdToAreaId[instanceID] then
            currentZoneID = ZoneDB.instanceIdToAreaId[instanceID]
        end
    end

    if not currentZoneID then
        if debugMode then print("|cffff0000[MZT] 현재 지역의 ZoneID를 찾지 못했습니다. uiMapID:|r", tostring(uiMapID)) end
        return
    end

    -- 현재 위치 좌표 (0~100 스케일) 및 유효 지역 집합 구성
    local px, py = nil, nil
    if not isDungeonOrRaid and uiMapID and C_Map.GetPlayerMapPosition then
        local pos = C_Map.GetPlayerMapPosition(uiMapID, "player")
        if pos then
            px, py = pos.x * 100, pos.y * 100
        end
    end

    local validZoneSet = { [currentZoneID] = true }
    local realZone = GetRealZoneText() or ""
    local subZone = GetSubZoneText() or ""

    if not isDungeonOrRaid and subZone ~= "" and ZoneDB then
        local tbl = (ZoneDB.private and ZoneDB.private.subZoneToParentZone) or ZoneDB.subZoneToParentZone
        if tbl and tbl[subZone] then
            validZoneSet[tbl[subZone]] = true
        end
    end

    local lineIdx = 1
    local btnIdx = 1
    local titleBtnIdx = 1
    local yOffset = -8
    local zoneName = realZone ~= "" and realZone or "현재 지역"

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

    -- 미완료 퀘스트와 완료 퀘스트를 분리 수집하여 정렬
    local incompleteQuests = {}
    local completeQuests = {}

    for i = 1, numEntries do
        local info = C_QuestLog.GetInfo(i)
        if info and not info.isHeader and info.questID and info.questID > 0 then
            local isComplete = (C_QuestLog.IsComplete and C_QuestLog.IsComplete(info.questID)) and true or false
            local matched = false

            if isDungeonOrRaid then
                matched = IsQuestValidForLocation(info.questID, isComplete, validZoneSet, false, nil, nil, nil)
            else
                matched = IsQuestValidForLocation(info.questID, isComplete, validZoneSet, true, uiMapID, px, py)
            end

            if matched then
                local entryData = {
                    questLogIndex = i,
                    info = info,
                    isComplete = isComplete,
                }
                if isComplete then
                    table.insert(completeQuests, entryData)
                else
                    table.insert(incompleteQuests, entryData)
                end
            end
        end
    end

    local sortedQuests = {}
    for _, q in ipairs(incompleteQuests) do
        table.insert(sortedQuests, q)
    end
    for _, q in ipairs(completeQuests) do
        table.insert(sortedQuests, q)
    end

    local foundCount = #sortedQuests

    for _, qData in ipairs(sortedQuests) do
        local i = qData.questLogIndex
        local info = qData.info
        local isComplete = qData.isComplete

        -- 완료된 퀘스트는 사용 아이템을 표시하지 않음
        local itemLink, itemIcon
        if not isComplete and GetQuestLogSpecialItemInfo then
            itemLink, itemIcon = GetQuestLogSpecialItemInfo(i)
        end
        local hasUseItem = (not isComplete) and (itemLink ~= nil and itemIcon ~= nil)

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
            titleLine:SetText(string.format("%s[%d%s] %s%s |cff00ff00(완료)|r", hexColor, level, levelPlus,
                info.title or "", tagText))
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

        -- 완료되지 않은 목표(not obj.finished)만 출력
        local objectives = C_QuestLog.GetQuestObjectives(info.questID)
        if objectives then
            for _, obj in ipairs(objectives) do
                if obj.text and not obj.finished then
                    local objLine = GetLine(lineIdx)
                    objLine:ClearAllPoints()
                    objLine:SetFont(DEFAULT_FONT_FILE, OBJ_FONT_SIZE, "")
                    objLine:SetWidth(textMaxW - 10)
                    objLine:SetPoint("TOPLEFT", f, "TOPLEFT", textLeftX + 10, yOffset)
                    objLine:SetText("|cffffffff- " .. obj.text .. "|r")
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

-- 필드 이동 시 좌표 반경 갱신용 타이머 (위치 변화가 있을 때만 갱신)
local lastCheckX, lastCheckY, lastCheckSubZone = -1, -1, ""
C_Timer.NewTicker(2.0, function()
    if InCombatLockdown() then return end
    local inInstance, instanceType = IsInInstance()
    if inInstance and (instanceType == "party" or instanceType == "raid") then return end

    local subZone = GetSubZoneText() or ""
    local uiMapID = C_Map.GetBestMapForUnit("player")
    local px, py = -1, -1
    if uiMapID and C_Map.GetPlayerMapPosition then
        local pos = C_Map.GetPlayerMapPosition(uiMapID, "player")
        if pos then
            px, py = pos.x * 100, pos.y * 100
        end
    end

    if subZone ~= lastCheckSubZone or math.abs(px - lastCheckX) >= 1.0 or math.abs(py - lastCheckY) >= 1.0 then
        lastCheckSubZone = subZone
        lastCheckX, lastCheckY = px, py
        UpdateTracker(false)
    end
end)

-- 슬래시 명령어 (/mzt, /mzt reset) 등록
SLASH_MYZONETRACKER1 = "/mzt"
SlashCmdList["MYZONETRACKER"] = function(msg)
    msg = (msg or ""):lower():trim()
    if msg == "reset" or msg == "초기화" then
        ResetTrackerPosition()
    else
        UpdateTracker(true)
    end
end

-- 이벤트 등록
f:RegisterEvent("PLAYER_ENTERING_WORLD")
f:RegisterEvent("ZONE_CHANGED_NEW_AREA")
f:RegisterEvent("ZONE_CHANGED")
f:RegisterEvent("ZONE_CHANGED_INDOORS")
f:RegisterEvent("QUEST_LOG_UPDATE")
f:RegisterEvent("PLAYER_REGEN_ENABLED")
f:SetScript("OnEvent", function(self, event)
    if event == "MODIFIER_STATE_CHANGED" then
        if self.isDragging then return end
        if self.isMouseOver and not InCombatLockdown() and IsShiftKeyDown() then
            SetTrackerHighlight(true)
        else
            SetTrackerHighlight(false)
        end
    elseif event == "PLAYER_ENTERING_WORLD" then
        HideDefaultTracker()
        RestoreTrackerPosition()
        C_Timer.After(2.0, function() UpdateTracker(false) end)
    elseif event == "PLAYER_REGEN_ENABLED" then
        if f.pendingUpdate then
            UpdateTracker(false)
        end
    else
        UpdateTracker(false)
    end
end)

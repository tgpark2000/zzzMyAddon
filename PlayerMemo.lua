local ADDON_NAME, ns = ...
local memoWin, OpenMemoEditor

local function GetMemoDB()
    zzzMyAddonDB = zzzMyAddonDB or {}
    zzzMyAddonDB.PlayerMemos = zzzMyAddonDB.PlayerMemos or {}
    return zzzMyAddonDB.PlayerMemos
end

local function PrintLocal(msg)
    DEFAULT_CHAT_FRAME:AddMessage("|cffffd100[메모]|r " .. msg)
end

local function CleanAuthorName(raw)
    if not raw then return nil end
    local namePart = raw:match("^([^:]+)")
    if not namePart then return nil end
    namePart = namePart:gsub("%-.*$", "")
    return namePart:match("^%s*(.-)%s*$")
end

-- 평가 타입별 아이콘 반환
local function GetTypeIcon(memoType)
    if memoType == "good" then
        return "|TInterface\\RaidFrame\\ReadyCheck-Ready:14|t" -- 초록 체크
    elseif memoType == "bad" then
        return "|TInterface\\RaidFrame\\ReadyCheck-NotReady:14|t" -- 빨간 X
    else
        return "|TInterface\\RaidFrame\\ReadyCheck-Waiting:14|t" -- 노란 물음표
    end
end

-- 범위 문자열 파싱 헬퍼 ('1-10', '1~10', 또는 시작 숫자 '11')
local function ParseRange(arg, total)
    local startIdx, endIdx = arg:match("^(%d+)%s*[%-%~]%s*(%d+)$")
    if not startIdx then
        local singleStart = arg:match("^(%d+)$")
        if singleStart then
            startIdx = tonumber(singleStart)
            endIdx = startIdx + 9
        end
    else
        startIdx = tonumber(startIdx)
        endIdx = tonumber(endIdx)
    end

    if not startIdx or not endIdx then return nil, nil end
    if startIdx > endIdx then startIdx, endIdx = endIdx, startIdx end
    if startIdx < 1 then startIdx = 1 end
    if endIdx > total then endIdx = total end
    return startIdx, endIdx
end

-- 리스트 한 줄 출력 헬퍼
local function PrintMemoLine(index, name, data)
    local icon = GetTypeIcon(data.type)
    local delBtn = "|cff888888|Haddon:zzzMyAddonMemo:delete:" .. name .. "|h[삭제]|h|r"
    DEFAULT_CHAT_FRAME:AddMessage(string.format(" |cffaaaaaa%d.|r %s |cffffffff%s|r : %s %s", index, icon, name, data.text, delBtn))
end

local CHAT_EVENTS = {
    "CHAT_MSG_SAY", "CHAT_MSG_YELL", "CHAT_MSG_CHANNEL",
    "CHAT_MSG_GUILD", "CHAT_MSG_OFFICER",
    "CHAT_MSG_PARTY", "CHAT_MSG_PARTY_LEADER",
    "CHAT_MSG_RAID", "CHAT_MSG_RAID_LEADER", "CHAT_MSG_RAID_WARNING",
    "CHAT_MSG_WHISPER", "CHAT_MSG_WHISPER_INFORM",
}

local function MemoChatFilter(_, _, msg, author, ...)
    if issecretvalue and issecretvalue(msg) then return false end
    local db = GetMemoDB()
    if not next(db) or type(author) ~= "string" then return false end

    local who = CleanAuthorName(author)
    local d = who and db[who]
    if not d then return false end

    local iconTag = "|Haddon:zzzMyAddonMemo:" .. who .. "|h" .. GetTypeIcon(d.type) .. "|h"
    return false, msg .. " " .. iconTag, author, ...
end

for _, ev in ipairs(CHAT_EVENTS) do
    ChatFrame_AddMessageEventFilter(ev, MemoChatFilter)
end



-- 아이콘 클릭(내용 조회) 및 [삭제] 클릭 처리
EventRegistry:RegisterCallback("SetItemRef", function(_, link)
    local prefix, addonName, arg1, arg2 = strsplit(":", tostring(link), 4)
    if prefix ~= "addon" or addonName ~= "zzzMyAddonMemo" then return end
    local who = (arg1 == "delete" and arg2) or arg1
    if who and who ~= "" then OpenMemoEditor(who) end
end)


-- 검색 결과 임시 저장용 캐시
local lastSearchResults = {}
local lastSearchHeader = ""

-- 목록 처리 함수 (/메모 목록 ...)
local function HandleListCommand(arg)
    local db = GetMemoDB()
    arg = arg and arg:match("^%s*(.-)%s*$") or ""

    local names = {}
    local goodCnt, badCnt, normalCnt = 0, 0, 0
    for name, data in pairs(db) do
        table.insert(names, name)
        if data.type == "good" then goodCnt = goodCnt + 1
        elseif data.type == "bad" then badCnt = badCnt + 1
        else normalCnt = normalCnt + 1 end
    end
    table.sort(names)

    local total = #names
    if total == 0 then
        PrintLocal("현재 등록된 메모가 없습니다.")
        return
    end

    if arg == "" then
        PrintLocal(string.format("총 |cffffffff%d|r명 등록됨 (|cff00ff00긍정 %d|r / |cffff4444부정 %d|r / |cffffd100일반 %d|r)", total, goodCnt, badCnt, normalCnt))
        PrintLocal("구간 조회: |cffffffff/메모 목록 1-10|r")
        return
    end

        local startIdx, endIdx = ParseRange(arg, total)
    if not startIdx then
        PrintLocal("형식 오류! 예: |cffffffff/메모 목록 1-10|r 또는 |cffffffff/메모 목록 11|r")
        return
    end

    if startIdx > total then
        PrintLocal(string.format("총 %d명만 등록되어 있어 %d번 이후 항목이 없습니다.", total, startIdx))
        return
    end

    PrintLocal(string.format("=== 메모 목록 (%d ~ %d / 전체 %d명) ===", startIdx, endIdx, total))
    for i = startIdx, endIdx do
        local name = names[i]
        PrintMemoLine(i, name, db[name])
    end
end

-- 통합 검색 처리 함수 (mode: "all", "name", "text")
local function HandleSearchCommand(mode, arg)
    local db = GetMemoDB()
    arg = arg and arg:match("^%s*(.-)%s*$") or ""

    local cmdLabel = "/메모 검색"
    local modeDesc = "전체(이름+내용)"
    if mode == "name" then
        cmdLabel = "/메모 이름검색"
        modeDesc = "이름"
    elseif mode == "text" then
        cmdLabel = "/메모 내용검색"
        modeDesc = "내용"
    end

    if arg == "" then
        PrintLocal(string.format("사용법: |cffffffff%s 키워드|r (결과가 많을 경우 |cffffffff%s 11-20|r)", cmdLabel, cmdLabel))
        return
    end

    -- 숫자로만 입력된 경우 기존 검색 캐시에서 구간 조회
    local isRangeOnly = arg:match("^%d+%s*[%-%~]%s*%d+$") or arg:match("^%d+$")
    if isRangeOnly then
        local total = #lastSearchResults
        if total == 0 then
            PrintLocal("최근 검색된 목록이 없습니다. 먼저 키워드로 검색해 주세요.")
            return
        end

        local startIdx, endIdx = ParseRange(arg, total)
        if startIdx > total then
            PrintLocal(string.format("검색 결과는 총 %d건입니다.", total))
            return
        end

        PrintLocal(string.format("=== %s (%d ~ %d / 총 %d건) ===", lastSearchHeader, startIdx, endIdx, total))
        for i = startIdx, endIdx do
            local name = lastSearchResults[i]
            if db[name] then
                PrintMemoLine(i, name, db[name])
            end
        end
        return
    end

    -- 새 키워드 검색 실행 및 임시 리스트 생성
    local names = {}
    for name in pairs(db) do
        table.insert(names, name)
    end
    table.sort(names)

    lastSearchResults = {}
    lastSearchHeader = string.format("%s '%s' 검색 결과", modeDesc, arg)

    for _, name in ipairs(names) do
        local data = db[name]
        local matched = false
        if mode == "name" then
            matched = (name:find(arg, 1, true) ~= nil)
        elseif mode == "text" then
            matched = (data.text:find(arg, 1, true) ~= nil)
        else
            matched = (name:find(arg, 1, true) ~= nil) or (data.text:find(arg, 1, true) ~= nil)
        end

        if matched then
            table.insert(lastSearchResults, name)
        end
    end

    local total = #lastSearchResults
    if total == 0 then
        PrintLocal(string.format("%s에서 '%s'와 일치하는 메모가 없습니다.", modeDesc, arg))
        return
    end

    local showEnd = math.min(total, 10)
    PrintLocal(string.format("=== %s (1 ~ %d / 총 %d건) ===", lastSearchHeader, showEnd, total))
    for i = 1, showEnd do
        local name = lastSearchResults[i]
        PrintMemoLine(i, name, db[name])
    end

    if total > 10 then
        PrintLocal(string.format("결과가 10건을 초과했습니다. 다음 목록 보기: |cffffffff%s 11-%d|r", cmdLabel, math.min(total, 20)))
    end
end

local memoTypeOpts = {
    { key = "good", label = "|cff33ff33긍정|r" },
    { key = "bad",  label = "|cffff3333부정|r" },
    { key = "info", label = "|cff88ccff보통|r" },
}

local function BuildMemoUI()
    if memoWin then return memoWin end
    local f = CreateFrame("Frame", "zzzMemoEditUI", UIParent, "BasicFrameTemplateWithInset")
    f:SetSize(700, 380)  -- 전체 창 크기
    f:SetPoint("CENTER")
    f:SetFrameStrata("DIALOG")
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    tinsert(UISpecialFrames, "zzzMemoEditUI")

    local listBox = CreateFrame("Frame", nil, f, "BackdropTemplate")
    listBox:SetPoint("TOPLEFT", 12, -32)
    listBox:SetPoint("BOTTOMLEFT", 12, 12)
    listBox:SetWidth(248)
    listBox:SetBackdrop({ bgFile = "Interface\\ChatFrame\\ChatFrameBackground", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 12, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
    listBox:SetBackdropColor(0, 0, 0, 0.5)

    local sf = CreateFrame("ScrollFrame", nil, listBox, "UIPanelScrollFrameTemplate")
    sf:SetPoint("TOPLEFT", 6, -6)
    sf:SetPoint("BOTTOMRIGHT", -26, 6)
    local sc = CreateFrame("Frame", nil, sf)
    sc:SetSize(212, 10)
    sf:SetScrollChild(sc)
    f.listParent, f.listRows = sc, {}
    local dd = CreateFrame("Frame", "zzzMemoTypeDD", f, "UIDropDownMenuTemplate")
    dd:SetPoint("TOPLEFT", listBox, "TOPRIGHT", -4, 0)
    UIDropDownMenu_SetWidth(dd, 75)
    f.dd = dd

    local nameBox = CreateFrame("EditBox", nil, f, "InputBoxTemplate")
    nameBox:SetSize(300, 24)
    nameBox:SetPoint("LEFT", dd, "RIGHT", -4, 2)
    nameBox:SetAutoFocus(false)
    nameBox:SetScript("OnEscapePressed", function() f:Hide() end)
    f.nameBox = nameBox


    local box = CreateFrame("Frame", nil, f, "BackdropTemplate")
    box:SetPoint("TOPLEFT", listBox, "TOPRIGHT", 10, -38)
    box:SetPoint("BOTTOMRIGHT", -14, 42)
    box:SetBackdrop({ bgFile = "Interface\\ChatFrame\\ChatFrameBackground", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 12, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
    box:SetBackdropColor(0, 0, 0, 0.7)

    local sf = CreateFrame("ScrollFrame", nil, box, "UIPanelScrollFrameTemplate")
    sf:SetPoint("TOPLEFT", 8, -8)
    sf:SetPoint("BOTTOMRIGHT", -28, 8)

    local eb = CreateFrame("EditBox", nil, sf)
    eb:SetMultiLine(true)
    eb:SetFontObject("ChatFontNormal")
    eb:SetWidth(385)
    eb:SetAutoFocus(false)
    eb:SetScript("OnEscapePressed", function() f:Hide() end)
    eb:SetScript("OnTextChanged", function(self) sf:UpdateScrollChildRect() end)
    eb:SetScript("OnCursorChanged", function(self, _, y, _, h)
        local vs = sf:GetVerticalScroll()
        local sh = sf:GetHeight()
        if -y < vs then sf:SetVerticalScroll(-y)
        elseif -y + h > vs + sh then sf:SetVerticalScroll(-y + h - sh) end
    end)
    sf:SetScrollChild(eb)
    box:SetScript("OnMouseDown", function() eb:SetFocus() end)
    f.eb = eb


    local saveBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    saveBtn:SetSize(80, 24)
    saveBtn:SetPoint("BOTTOMLEFT", listBox, "BOTTOMRIGHT", 12, 0)
    saveBtn:SetText("저장")
    f.saveBtn = saveBtn

    local delBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    delBtn:SetSize(80, 24)
    delBtn:SetPoint("BOTTOMRIGHT", -16, 12)
    delBtn:SetText("삭제")
    f.delBtn = delBtn

    memoWin = f
    return f
end

local function RefreshMemoList()
    local f = BuildMemoUI()
    local db = GetMemoDB()
    local names = {}
    for k in pairs(db) do table.insert(names, k) end
    table.sort(names)

    for _, row in ipairs(f.listRows) do row:Hide() end
    for i, who in ipairs(names) do
        local row = f.listRows[i]
        if not row then
            row = CreateFrame("Button", nil, f.listParent)
            row:SetSize(212, 22)
            row:SetPoint("TOPLEFT", 0, -(i - 1) * 24)
            row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
            row.txt = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            row.txt:SetPoint("LEFT", 4, 0)
            row.txt:SetPoint("RIGHT", -4, 0)
            row.txt:SetJustifyH("LEFT")
            f.listRows[i] = row
        end
        row.txt:SetText(GetTypeIcon(db[who].type) .. " |cffffffff" .. who .. "|r")
        row:SetScript("OnClick", function() OpenMemoEditor(who) end)
        row:Show()
    end
    f.listParent:SetHeight(math.max(10, #names * 24))
end

OpenMemoEditor = function(rawTarget)
    local f = BuildMemoUI()
    RefreshMemoList()
    local db = GetMemoDB()
    local who = rawTarget and CleanAuthorName(rawTarget) or ""
    if who == "" then
        local firstKey
        for k in pairs(db) do if not firstKey or k < firstKey then firstKey = k end end
        who = firstKey or ""
    end

    local cur = (who ~= "") and db[who] or nil
    f.curWho = who
    f.curType = (cur and cur.type) or "bad"
    f.nameBox:SetText(who)
    f.eb:SetText((cur and cur.text) or "")
    f.saveBtn:Enable()
    f.delBtn:SetEnabled(cur ~= nil)

    UIDropDownMenu_Initialize(f.dd, function(_, lv)
        for _, opt in ipairs(memoTypeOpts) do
            local info = UIDropDownMenu_CreateInfo()
            info.text, info.value = opt.label, opt.key
            info.checked = (f.curType == opt.key)
            info.func = function(btn)
                f.curType = btn.value
                UIDropDownMenu_SetSelectedValue(f.dd, btn.value)
            end
            UIDropDownMenu_AddButton(info, lv)
        end
    end)
    UIDropDownMenu_SetSelectedValue(f.dd, f.curType)

    f.saveBtn:SetScript("OnClick", function()
        local target = CleanAuthorName(f.nameBox:GetText() or "")
        local msg = strtrim(f.eb:GetText() or "")
        if not target or target == "" then PrintLocal("이름을 입력해 주세요.") return end
        if msg == "" then PrintLocal("내용을 입력해 주세요.") return end
        db[target] = { type = f.curType, text = msg, updated = time() }
        f.curWho = target
        f.nameBox:SetText(target)
        PrintLocal(string.format("%s |cffffffff%s|r 저장 완료", GetTypeIcon(f.curType), target))
        RefreshMemoList()
        f.delBtn:SetEnabled(true)
    end)

    f.delBtn:SetScript("OnClick", function()
        if f.curWho == "" then return end
        db[f.curWho] = nil
        PrintLocal("|cffffffff" .. f.curWho .. "|r 삭제 완료")
        OpenMemoEditor("")
    end)
    f:Show()
end


-- 통합 슬래시 명령어 (/메모)
-- 통합 슬래시 명령어 (/메모)
SLASH_ZZZMYADDONMEMO1 = "/메모"
SLASH_ZZZMYADDONMEMO2 = "/memo"
SlashCmdList["ZZZMYADDONMEMO"] = function(input)
    if ns.IsCombatBlocked and ns.IsCombatBlocked() then return end
    input = input:match("^%s*(.-)%s*$")

    if input == "" then
        PrintLocal("사용법: /메모 또는 /메모 이름 성")
    end

    OpenMemoEditor(input)
end

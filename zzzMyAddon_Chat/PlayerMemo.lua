local addonName = ...
local ns = zzzMyAddonNS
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

local function AppendMemoTag(line)
    if type(line) ~= "string" or (issecretvalue and issecretvalue(line)) then return line end
    if canaccessvalue and not canaccessvalue(line) then return line end

    local db = GetMemoDB()
    if not next(db) then return line end

    local rawPlayer = line:match("|Hplayer:([^:|]+)")
    local who = CleanAuthorName(rawPlayer)
    local info = who and db[who]
    if not info then return line end

    local tag = "|Haddon:zzzMyAddonMemo:" .. who .. "|h" .. GetTypeIcon(info.type) .. "|h"
    return line .. " " .. tag
end

local function HookMemoChat(cf)
    if not cf or cf._memoHooked then return end
    cf._memoHooked = true
    local oldAdd = cf.AddMessage
    cf.AddMessage = function(self, text, ...)
        return oldAdd(self, AppendMemoTag(text), ...)
    end
end

for idx = 1, (NUM_CHAT_WINDOWS or 10) do
    HookMemoChat(_G["ChatFrame" .. idx])
end

hooksecurefunc("FCF_OpenTemporaryWindow", function()
    for idx = 1, (NUM_CHAT_WINDOWS or 10) do
        HookMemoChat(_G["ChatFrame" .. idx])
    end
end)

local lastWhisperNotify = {}
local WHISPER_COOLDOWN = 300 -- 5분 (300초)

local whisperFrame = CreateFrame("Frame")
whisperFrame:RegisterEvent("CHAT_MSG_WHISPER")
whisperFrame:SetScript("OnEvent", function(_, _, _, author)
    if issecretvalue and issecretvalue(author) then return end
    if type(author) ~= "string" then return end

    local who = CleanAuthorName(author)
    local d = who and GetMemoDB()[who]
    if not d then return end

    local now = GetTime()
    local lastTime = lastWhisperNotify[who]
    -- 5분 이내 재수신 시 타이머만 현재 시간으로 갱신(초기화)하고 알림 생략
    if lastTime and (now - lastTime) < WHISPER_COOLDOWN then
        lastWhisperNotify[who] = now
        return
    end
    lastWhisperNotify[who] = now

    local icon = GetTypeIcon(d.type)
    local link = "|Haddon:zzzMyAddonMemo:" .. who .. "|h|cff66ccff[ " .. who .. " ]|r|h"
    PrintLocal(string.format("%s %s님의 메모가 존재합니다", icon, link))
end)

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

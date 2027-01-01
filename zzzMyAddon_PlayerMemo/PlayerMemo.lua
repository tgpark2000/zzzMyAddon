local addonName = ...
local ns = zzzMyAddonNS
local memoWin, OpenMemoEditor

local function GetMemoDB()
    zzzMyAddonDB = zzzMyAddonDB or {}
    zzzMyAddonDB.PlayerMemos = zzzMyAddonDB.PlayerMemos or {}
    return zzzMyAddonDB.PlayerMemos
end

local function PrintLocal(msg)
    if ns then
        ns.Print("|cffffd100[메모]|r " .. msg, true)
    else
        DEFAULT_CHAT_FRAME:AddMessage("|cffffd100[메모]|r " .. msg)
    end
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

-- =========================================================================
-- 채널 전용 차단 판별 (ShortChannel.lua의 AddMessage에서 호출)
-- =========================================================================
function ns.IsChannelBlockedLine(line)
    if type(line) ~= "string" then return false end
    if issecretvalue and issecretvalue(line) then return false end
    if canaccessvalue and not canaccessvalue(line) then return false end

    -- 공개/거래/수비/사설 채널(|Hchannel:channel:...|h) 메시지일 때만 검사
    if not line:find("|Hchannel:channel:%d+|h") then
        return false
    end

    local rawPlayer = line:match("|Hplayer:([^:|]+)")
    local who = CleanAuthorName(rawPlayer)
    local info = who and GetMemoDB()[who]
    return (info and info.chanBlocked == true) or false
end

function ns.AppendMemoTag(line)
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

-- =========================================================================
-- 귓속말 메모 알림 (비밀 문자열 방어 + C_Timer.After(0)으로 1프레임 분리)
-- =========================================================================
local lastWhisperNotify = {}
local WHISPER_COOLDOWN = 300 -- 5분 (300초)

local whisperFrame = CreateFrame("Frame")
whisperFrame:RegisterEvent("CHAT_MSG_WHISPER")
whisperFrame:SetScript("OnEvent", function(_, _, _, author)
    if type(author) ~= "string" then return end
    if issecretvalue and issecretvalue(author) then return end
    if canaccessvalue and not canaccessvalue(author) then return end

    local who = CleanAuthorName(author)
    local d = who and GetMemoDB()[who]
    if not d then return end

    local now = GetTime()
    local lastTime = lastWhisperNotify[who]
    if lastTime and (now - lastTime) < WHISPER_COOLDOWN then
        lastWhisperNotify[who] = now
        return
    end
    lastWhisperNotify[who] = now

    C_Timer.After(0, function()
        local icon = GetTypeIcon(d.type)
        local link = "|Haddon:zzzMyAddonMemo:" .. who .. "|h|cff66ccff[ " .. who .. " ]|r|h"
        PrintLocal(string.format("%s %s님의 메모가 존재합니다", icon, link))
    end)
end)

-- =========================================================================
-- 채널차단 및 '부정(bad)' 메모 유저 파티 합류 / 파티 찾기(LFG) 지원 감지 경고
-- =========================================================================
local notifiedRoster = {}
local notifiedApplicants = {}

local function IsWatchTarget(info)
    if not info then return false end
    return (info.chanBlocked == true) or (info.type == "bad")
end

local function AlertWatchPlayer(who, contextText, info)
    PlaySound(8959, "Master")
    local tags = {}
    if info.chanBlocked then table.insert(tags, "채널차단") end
    if info.type == "bad" then table.insert(tags, "부정메모") end
    local tagStr = (#tags > 0) and ("[" .. table.concat(tags, "/") .. "] ") or ""

    local reason = (info and info.text and info.text ~= "") and (" - 사유: " .. info.text) or ""
    local link = "|Haddon:zzzMyAddonMemo:" .. who .. "|h|cffff4444[ " .. who .. " ]|r|h"
    PrintLocal(string.format("|cffff3333[경고]|r %s%s 님이 %s!%s", tagStr, link, contextText, reason))
end

local groupWatchFrame = CreateFrame("Frame")
groupWatchFrame:RegisterEvent("GROUP_ROSTER_UPDATE")
groupWatchFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
if C_LFGList and C_LFGList.GetApplicants then
    groupWatchFrame:RegisterEvent("LFG_LIST_APPLICANT_LIST_UPDATED")
    groupWatchFrame:RegisterEvent("LFG_LIST_APPLICANT_UPDATED")
end

groupWatchFrame:SetScript("OnEvent", function(_, event)
    local db = GetMemoDB()
    if not next(db) then return end

    -- 1. 파티 / 공격대 로스터 합류 감지
    if event == "GROUP_ROSTER_UPDATE" or event == "PLAYER_ENTERING_WORLD" then
        if not IsInGroup() then
            wipe(notifiedRoster)
            return
        end

        local currentMembers = {}
        local numMembers = GetNumGroupMembers()
        local prefix = IsInRaid() and "raid" or "party"

        for i = 1, numMembers do
            local unit = (prefix == "party" and i == numMembers) and "player" or (prefix .. i)
            if UnitExists(unit) and not UnitIsUnit(unit, "player") then
                local name = GetUnitName(unit, true)
                local who = CleanAuthorName(name)
                if who then
                    currentMembers[who] = true
                    local info = db[who]
                    if IsWatchTarget(info) and not notifiedRoster[who] then
                        notifiedRoster[who] = true
                        AlertWatchPlayer(who, "파티/공격대에 합류했습니다", info)
                    end
                end
            end
        end

        -- 파티를 떠난 인원은 추적 목록에서 정리 (재합류 시 다시 경고)
        for memberName in pairs(notifiedRoster) do
            if not currentMembers[memberName] then
                notifiedRoster[memberName] = nil
            end
        end
        return
    end

    -- 2. 파티 찾기(LFG) 모집 시 신청자 감지
    if (event == "LFG_LIST_APPLICANT_LIST_UPDATED" or event == "LFG_LIST_APPLICANT_UPDATED") and C_LFGList and C_LFGList.GetApplicants then
        local applicants = C_LFGList.GetApplicants()
        if type(applicants) ~= "table" then return end

        local activeIDs = {}
        for _, appID in ipairs(applicants) do
            activeIDs[appID] = true
            local appInfo = C_LFGList.GetApplicantInfo(appID)
            if appInfo and appInfo.numMembers and not notifiedApplicants[appID] then
                for memberIdx = 1, appInfo.numMembers do
                    local fullName = C_LFGList.GetApplicantMemberInfo(appID, memberIdx)
                    local who = CleanAuthorName(fullName)
                    local info = who and db[who]
                    if IsWatchTarget(info) then
                        notifiedApplicants[appID] = true
                        AlertWatchPlayer(who, "파티에 지원했습니다", info)
                    end
                end
            end
        end

        for appID in pairs(notifiedApplicants) do
            if not activeIDs[appID] then
                notifiedApplicants[appID] = nil
            end
        end
    end
end)

-- =========================================================================
-- 아이콘 클릭(내용 조회) 처리 (hooksecurefunc + 비밀 문자열 방어)
-- =========================================================================
hooksecurefunc("SetItemRef", function(link)
    if type(link) ~= "string" then return end
    if issecretvalue and issecretvalue(link) then return end
    if canaccessvalue and not canaccessvalue(link) then return end

    local prefix, mAddonName, arg1, arg2 = strsplit(":", link, 4)
    if prefix ~= "addon" or mAddonName ~= "zzzMyAddonMemo" then return end
    local who = (arg1 == "delete" and arg2) or arg1
    if who and who ~= "" then OpenMemoEditor(who) end
end)

local memoTypeOpts = {
    { key = "good", label = "|cff33ff33긍정|r" },
    { key = "bad",  label = "|cffff3333부정|r" },
    { key = "info", label = "|cff88ccff보통|r" },
}

local function BuildMemoUI()
    if memoWin then return memoWin end
    local f = CreateFrame("Frame", "zzzMemoEditUI", UIParent, "BasicFrameTemplateWithInset")
    f:SetSize(700, 380)
    f:SetPoint("CENTER")
    f:SetFrameStrata("DIALOG")
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)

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
    nameBox:SetScript("OnEscapePressed", function(self) self:ClearFocus(); f:Hide() end)
    f.nameBox = nameBox

    local box = CreateFrame("Frame", nil, f, "BackdropTemplate")
    box:SetPoint("TOPLEFT", listBox, "TOPRIGHT", 10, -38)
    box:SetPoint("BOTTOMRIGHT", -14, 42)
    box:SetBackdrop({ bgFile = "Interface\\ChatFrame\\ChatFrameBackground", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 12, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
    box:SetBackdropColor(0, 0, 0, 0.7)

    local sfText = CreateFrame("ScrollFrame", nil, box, "UIPanelScrollFrameTemplate")
    sfText:SetPoint("TOPLEFT", 8, -8)
    sfText:SetPoint("BOTTOMRIGHT", -28, 8)

    local eb = CreateFrame("EditBox", nil, sfText)
    eb:SetMultiLine(true)
    eb:SetFontObject("ChatFontNormal")
    eb:SetWidth(385)
    eb:SetAutoFocus(false)
    eb:SetScript("OnEscapePressed", function(self) self:ClearFocus(); f:Hide() end)
    eb:SetScript("OnTextChanged", function(self) sfText:UpdateScrollChildRect() end)
    eb:SetScript("OnCursorChanged", function(self, _, y, _, h)
        local vs = sfText:GetVerticalScroll()
        local sh = sfText:GetHeight()
        if -y < vs then sfText:SetVerticalScroll(-y)
        elseif -y + h > vs + sh then sfText:SetVerticalScroll(-y + h - sh) end
    end)
    sfText:SetScrollChild(eb)
    box:SetScript("OnMouseDown", function() eb:SetFocus() end)
    f.eb = eb

    local saveBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    saveBtn:SetSize(80, 24)
    saveBtn:SetPoint("BOTTOMLEFT", listBox, "BOTTOMRIGHT", 12, 0)
    saveBtn:SetText("저장")
    f.saveBtn = saveBtn

    -- 채널차단 / 차단해제 토글 버튼 (저장 버튼 우측 배치)
    local blockBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    blockBtn:SetSize(96, 24)
    blockBtn:SetPoint("LEFT", saveBtn, "RIGHT", 8, 0)
    blockBtn:SetText("채널차단")
    f.blockBtn = blockBtn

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
        local blockTag = db[who].chanBlocked and " |cffff4444[차단]|r" or ""
        row.txt:SetText(GetTypeIcon(db[who].type) .. " |cffffffff" .. who .. "|r" .. blockTag)
        row:SetScript("OnClick", function() OpenMemoEditor(who) end)
        row:Show()
    end
    f.listParent:SetHeight(math.max(10, #names * 24))
end

local function UpdateBlockButtonState(f)
    local db = GetMemoDB()
    local target = CleanAuthorName(f.nameBox:GetText() or "")
    local cur = (target and target ~= "") and db[target] or nil
    if cur and cur.chanBlocked then
        f.blockBtn:SetText("|cff33ff33차단해제|r")
    else
        f.blockBtn:SetText("|cffff5555채널차단|r")
    end
end

OpenMemoEditor = function(rawTarget)
    local f = BuildMemoUI()
    RefreshMemoList()
    local db = GetMemoDB()
    local who = rawTarget and CleanAuthorName(rawTarget) or ""
    if who == "" then
        local firstKey
        for k in pairs(db) do
            if not firstKey or k < firstKey then
                firstKey = k
            end
        end
        who = firstKey or ""
    end

    local cur = (who ~= "") and db[who] or nil
    f.curWho = who
    f.curType = (cur and cur.type) or "bad"
    f.nameBox:SetText(who)
    f.eb:SetText((cur and cur.text) or "")
    f.saveBtn:Enable()
    f.delBtn:SetEnabled(cur ~= nil)
    UpdateBlockButtonState(f)

    f.nameBox:SetScript("OnTextChanged", function()
        UpdateBlockButtonState(f)
    end)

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
        if not target or target == "" then
            PrintLocal("이름을 입력해 주세요.")
            return
        end
        if msg == "" then
            PrintLocal("내용을 입력해 주세요.")
            return
        end

        local existing = db[target]
        local wasBlocked = existing and existing.chanBlocked or false
        db[target] = {
            type = f.curType,
            text = msg,
            chanBlocked = wasBlocked,
            updated = time(),
        }
        f.curWho = target
        f.nameBox:SetText(target)
        PrintLocal(string.format("%s |cffffffff%s|r 저장 완료", GetTypeIcon(f.curType), target))
        RefreshMemoList()
        UpdateBlockButtonState(f)
        f.delBtn:SetEnabled(true)
    end)

    f.blockBtn:SetScript("OnClick", function()
        local target = CleanAuthorName(f.nameBox:GetText() or "")
        if not target or target == "" then
            PrintLocal("이름을 입력해 주세요.")
            return
        end

        local existing = db[target]
        local newBlocked = not (existing and existing.chanBlocked)
        local msg = strtrim(f.eb:GetText() or "")
        if msg == "" then
            msg = (existing and existing.text ~= "" and existing.text) or "채널 도배 차단"
            f.eb:SetText(msg)
        end

        db[target] = {
            type = (existing and existing.type) or f.curType or "bad",
            text = msg,
            chanBlocked = newBlocked,
            updated = time(),
        }
        f.curWho = target
        f.nameBox:SetText(target)

        if newBlocked then
            PrintLocal(string.format("|cffffffff%s|r 님의 글이 |cffff5555채널(공개/거래/수비/파티찾기 외 사설채널)에서만|r 차단됩니다.", target))
        else
            PrintLocal(string.format("|cffffffff%s|r 님의 채널 차단이 |cff33ff33해제|r되었습니다.", target))
        end

        RefreshMemoList()
        UpdateBlockButtonState(f)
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
        PrintLocal("사용법: /메모 또는 /메모 이름")
    end

    OpenMemoEditor(input)
end


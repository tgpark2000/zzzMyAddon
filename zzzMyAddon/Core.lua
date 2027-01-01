local addonName, ns = ...
zzzMyAddonNS = ns

local function PrintLocal(msg, isBroadcast)
    if ns and ns.Print then
        ns.Print(msg, isBroadcast)
    else
        DEFAULT_CHAT_FRAME:AddMessage("|cff00ff00[zzzMyAddon]|r " .. tostring(msg))
    end
end

zzzSavedErrors = zzzSavedErrors or {}

-- 전투 로그(2번)를 제외한 모든 활성 대화창 탭에 동시 출력
function ns.BroadcastPrint(msg)
    local text = tostring(msg)
    for i = 1, (NUM_CHAT_WINDOWS or 10) do
        if i ~= 2 then
            local cf = _G["ChatFrame" .. i]
            local _, _, _, _, _, _, shown = GetChatWindowInfo(i)
            if cf and (shown or cf:IsShown()) then
                cf:AddMessage(text)
            end
        end
    end
end

-- 현재 활성화된(선택된) 대화창 탭에만 출력
function ns.ActivePrint(msg)
    local target = SELECTED_CHAT_FRAME
    if not target or target == ChatFrame2 or not target.AddMessage then
        target = DEFAULT_CHAT_FRAME
    end
    target:AddMessage(tostring(msg))
end

-- 공통 메시지 출력 함수
-- isBroadcast == true : 전투 로그(2번)를 제외한 모든 활성 대화창에 출력
-- isBroadcast == nil/false : 현재 선택된(활성) 대화창에만 출력 (전투 로그 제외)
function ns.Print(msg, isBroadcast)
    local text = "|cff00ff00[zzzMyAddon]|r " .. tostring(msg)

    if isBroadcast then
        for i = 1, (NUM_CHAT_WINDOWS or 10) do
            if i ~= 2 then
                local cf = _G["ChatFrame" .. i]
                local _, _, _, _, _, _, shown = GetChatWindowInfo(i)
                if cf and (shown or cf:IsShown()) then
                    cf:AddMessage(text)
                end
            end
        end
    else
        local target = SELECTED_CHAT_FRAME
        if not target or target == ChatFrame2 or not target.AddMessage then
            target = DEFAULT_CHAT_FRAME
        end
        target:AddMessage(text)
    end
end

-- 패드 모드 활성화 여부 확인
function ns.IsGamepadActive()
    if Settings and Settings.GetSetting then
        local opt = Settings.GetSetting("GAMEPAD_INTERFACE_TOGGLE")
        if opt then
            local val = opt:GetValue()
            return (val == true or val == 1)
        end
    end
    return GetCVarBool and GetCVarBool("GamePadEnable")
end

function ns.IsCombatBlocked()
    if InCombatLockdown() then
        if UIErrorsFrame then
            UIErrorsFrame:AddMessage("전투 중에는 명령어를 사용할 수 없습니다.", 1.0, 0.85, 0.1, 1.0)
        end
        return true
    end
    return false
end

local taintFrame = CreateFrame("Frame")
taintFrame:RegisterEvent("ADDON_ACTION_FORBIDDEN")
taintFrame:RegisterEvent("ADDON_ACTION_BLOCKED")
local lastTaintTime = 0
taintFrame:SetScript("OnEvent", function(_, eventName, targetAddon, targetFunc)
    local now = GetTime()
    if (now - lastTaintTime) < 5 then return end
    lastTaintTime = now

    ns.ActivePrint(string.format("|cffff3333[오류]|r %s: %s (%s)", eventName, tostring(targetAddon), tostring(targetFunc)))
    local trace = debugstack(2, 15, 0)
    if trace and trace ~= "" then
        ns.ActivePrint("|cffffaa00[추적]|r " .. trace:gsub("\n", " -> "))
    end
end)

-- Lua 오류 발생 시 자동 파일 저장 + 팝업 숨김 + 채팅창 알림 출력
local lastErrorMsg = ""
local lastErrorTime = 0

local function SaveAndNotifyLuaError(errMsg)
    local now = GetTime()
    local msgStr = tostring(errMsg or "알 수 없는 오류")

    -- 5초 이내 동일 오류 도배 방지 (저장 및 알림 공통)
    if msgStr == lastErrorMsg and (now - lastErrorTime) < 5 then
        return
    end
    lastErrorMsg = msgStr
    lastErrorTime = now

    -- 파일(SavedVariables)에 자동 저장 (최대 10개)
    if type(zzzSavedErrors) == "table" then
        local entry = {
            time = date("%m/%d %H:%M:%S"),
            msg = msgStr,
            stack = debugstack(3)
        }
        table.insert(zzzSavedErrors, 1, entry)
        if #zzzSavedErrors > 10 then
            table.remove(zzzSavedErrors)
        end
    end

    -- 파일명과 줄 번호만 짧게 추출해 채팅창 출력
    local shortErr = msgStr:match("([^\\/]+%.lua:%d+:[^\n]+)") or msgStr:sub(1, 80)
    ns.ActivePrint(string.format("|cffff3333[Lua 오류]|r %s |cff00ccff|Hzzzerr:open|h[상세보기]|h|r", shortErr))
end

-- 전용 오류 기록 뷰어 UI 생성
local errViewerFrame
local currentErrIdx = 1

local function CreateErrorViewerFrame()
    if errViewerFrame then return errViewerFrame end

    local f = CreateFrame("Frame", "zzzErrorLogViewerFrame", UIParent, "BasicFrameTemplateWithInset")
    f:SetSize(560, 380)
    f:SetPoint("CENTER")
    f:SetFrameStrata("DIALOG")
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:Hide()

    -- ESC 키로 닫기 등록
    tinsert(UISpecialFrames, "zzzErrorLogViewerFrame")

    f.title = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    f.title:SetPoint("LEFT", f.TitleBg, "LEFT", 8, 0)
    f.title:SetText("저장된 Lua 오류 기록")

    -- 스크롤 프레임 및 복사 가능한 텍스트 영역
    local scroll = CreateFrame("ScrollFrame", nil, f, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", f.InsetBg, "TOPLEFT", 8, -8)
    scroll:SetPoint("BOTTOMRIGHT", f.InsetBg, "BOTTOMRIGHT", -28, 8)

    local editBox = CreateFrame("EditBox", nil, scroll)
    editBox:SetMultiLine(true)
    editBox:SetFontObject("ChatFontNormal")
    editBox:SetWidth(500)
    editBox:SetAutoFocus(false)
    editBox:SetScript("OnEscapePressed", function() f:Hide() end)
    editBox:SetScript("OnTextChanged", function(self)
        scroll:UpdateScrollChildRect()
    end)
    scroll:SetScrollChild(editBox)
    f.editBox = editBox

    -- 하단 버튼 및 페이지 표시
    local prevBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    prevBtn:SetSize(70, 22)
    prevBtn:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 12, 8)
    prevBtn:SetText("< 이전")
    f.prevBtn = prevBtn

    local nextBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    nextBtn:SetSize(70, 22)
    nextBtn:SetPoint("LEFT", prevBtn, "RIGHT", 4, 0)
    nextBtn:SetText("다음 >")
    f.nextBtn = nextBtn

    local pageText = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    pageText:SetPoint("LEFT", nextBtn, "RIGHT", 12, 0)
    f.pageText = pageText

    local clearBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    clearBtn:SetSize(80, 22)
    clearBtn:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -12, 8)
    clearBtn:SetText("기록 비우기")
    clearBtn:SetScript("OnClick", function()
        zzzSavedErrors = {}
        PrintLocal("저장된 오류 기록을 모두 비웠습니다.")
        f:Hide()
    end)

    -- 창 위치 조정 (하단 버튼 공간 확보)
    f.InsetBg:ClearAllPoints()
    f.InsetBg:SetPoint("TOPLEFT", f, "TOPLEFT", 6, -26)
    f.InsetBg:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -6, 36)

    function f:Refresh(idx)
        if not zzzSavedErrors or #zzzSavedErrors == 0 then
            PrintLocal("저장된 오류 기록이 없습니다.")
            self:Hide()
            return
        end

        currentErrIdx = math.max(1, math.min(idx or 1, #zzzSavedErrors))
        local target = zzzSavedErrors[currentErrIdx]

        self.pageText:SetText(string.format("%d / %d  (%s)", currentErrIdx, #zzzSavedErrors, target.time or ""))
        self.prevBtn:SetEnabled(currentErrIdx > 1)
        self.nextBtn:SetEnabled(currentErrIdx < #zzzSavedErrors)

        local content = string.format(
            "|cffffcc00[발생 시각]|r %s\n\n|cffff5555[오류 메시지]|r\n%s\n\n|cffaaaaaa[상세 스택]|r\n%s",
            target.time or "알 수 없음",
            target.msg or "",
            target.stack or ""
        )
        self.editBox:SetText(content)
        self.editBox:SetCursorPosition(0)
        scroll:SetVerticalScroll(0)
        self:Show()
    end

    prevBtn:SetScript("OnClick", function() f:Refresh(currentErrIdx - 1) end)
    nextBtn:SetScript("OnClick", function() f:Refresh(currentErrIdx + 1) end)

    errViewerFrame = f
    return f
end

-- 1. SetItemRef 후킹에 비밀 문자열 방어 추가
hooksecurefunc("SetItemRef", function(link)
    if type(link) ~= "string" then return end
    if issecretvalue and issecretvalue(link) then return end
    if canaccessvalue and not canaccessvalue(link) then return end

    if link == "zzzerr:open" then
        CreateErrorViewerFrame():Refresh(1)
    end
end)

-- 2. 오류 핸들러 내부의 채팅 출력은 C_Timer.After(0)으로 한 프레임 분리하여 Taint 연쇄 차단
local origErrorHandler = geterrorhandler()
seterrorhandler(function(errMsg)
    C_Timer.After(0, function()
        SaveAndNotifyLuaError(errMsg)
    end)
    if origErrorHandler then
        origErrorHandler(errMsg)
    end
    if GetCVar("scriptErrors") ~= "1" then
        if not InCombatLockdown() and ScriptErrorsFrame and ScriptErrorsFrame:IsShown() then
            ScriptErrorsFrame:Hide()
        end
    end
end)

-- 리로드 후 꺼내보는 슬래시 명령어 (/오류기록)
SLASH_ZZZERRORLOG1 = "/오류기록"
SlashCmdList["ZZZERRORLOG"] = function(msg)
    if msg == "초기화" or msg == "clear" then
        zzzSavedErrors = {}
        PrintLocal("저장된 오류 기록을 모두 비웠습니다.")
        if errViewerFrame and errViewerFrame:IsShown() then
            errViewerFrame:Hide()
        end
        return
    end

    local idx = tonumber(msg) or 1
    CreateErrorViewerFrame():Refresh(idx)
end

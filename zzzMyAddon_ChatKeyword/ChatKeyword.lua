local addonName = ...
local ns = zzzMyAddonNS

local function PrintLocal(msg)
    if ns then
        ns.Print("|cffffd100[키워드]|r " .. msg)
    else
        DEFAULT_CHAT_FRAME:AddMessage("|cffffd100[키워드]|r " .. msg)
    end
end

-- =========================================================================
-- 채팅 키워드 감지 (제외 키워드 + 도배 방지 가변 쿨타임 + 인던 시 이벤트 완전 해제)
-- =========================================================================
local chatAlertFrame = CreateFrame("Frame")
chatAlertFrame:RegisterEvent("ADDON_LOADED")
chatAlertFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
chatAlertFrame:RegisterEvent("ZONE_CHANGED_NEW_AREA")

local CHAT_WATCH_EVENTS = {
    "CHAT_MSG_CHANNEL", -- 공개 / 거래 / 파티찾기(사설채널)
    "CHAT_MSG_SAY",     -- 일반 대화
    "CHAT_MSG_YELL",    -- 외치기
    "CHAT_MSG_GUILD",   -- 길드 대화
    "CHAT_MSG_PARTY",   -- 파티 대화
}

local isWatchingChat = false

local function UpdateChatEventRegistration()
    local inInstance, instanceType = IsInInstance()
    local shouldWatch = not (inInstance and (instanceType == "party" or instanceType == "raid"))

    if shouldWatch and not isWatchingChat then
        for _, ev in ipairs(CHAT_WATCH_EVENTS) do
            chatAlertFrame:RegisterEvent(ev)
        end
        isWatchingChat = true
    elseif not shouldWatch and isWatchingChat then
        for _, ev in ipairs(CHAT_WATCH_EVENTS) do
            chatAlertFrame:UnregisterEvent(ev)
        end
        isWatchingChat = false
    end
end

local recentAlertHistory = {}
local DEFAULT_COOLDOWN = 60
local CLEANUP_INTERVAL = 120 -- 히스토리 정리 주기 (120초마다 1회)
local lastCleanupTime = 0
local USER_IGNORE_DURATION = 3600 -- 1시간(초)

local function IsSafeString(val)
    if type(val) ~= "string" then return false end
    if issecretvalue and issecretvalue(val) then return false end
    if canaccessvalue and not canaccessvalue(val) then return false end
    return true
end

local function NormalizeUserName(raw)
    if not IsSafeString(raw) then return nil end
    return strtrim(raw):gsub("%s+", " ")
end

-- 반드시 IsSafeString 선언보다 아래에 위치해야 합니다
local function IsChannelBlockedUser(raw)
    if not IsSafeString(raw) then return false end
    local clean = raw:gsub("%-.*$", ""):match("^%s*(.-)%s*$")
    local memos = zzzMyAddonDB and zzzMyAddonDB.PlayerMemos
    return (clean and memos and memos[clean] and memos[clean].chanBlocked) and true or false
end

chatAlertFrame:SetScript("OnEvent", function(self, event, arg1, arg2, _, _, _, _, _, arg8, arg9)
    if event == "ADDON_LOADED" and arg1 == addonName then
        zzzMyAddonCharDB = zzzMyAddonCharDB or {}

        -- 기존 전역 데이터가 있으면 첫 1회 자동 이관 후 캐릭터별 DB로 연결
        if type(zzzMyAddonCharDB.ChatKeywords) ~= "table" then
            zzzMyAddonCharDB.ChatKeywords = (type(zzzMyAddon_ChatKeywords) == "table") and CopyTable(zzzMyAddon_ChatKeywords) or {}
        end
        if type(zzzMyAddonCharDB.IgnoreKeywords) ~= "table" then
            zzzMyAddonCharDB.IgnoreKeywords = (type(zzzMyAddon_IgnoreKeywords) == "table") and CopyTable(zzzMyAddon_IgnoreKeywords) or {}
        end
        if type(zzzMyAddonCharDB.ChatCooldown) ~= "number" then
            zzzMyAddonCharDB.ChatCooldown = (type(zzzMyAddon_ChatCooldown) == "number") and zzzMyAddon_ChatCooldown or DEFAULT_COOLDOWN
        end

        -- 파일 하단의 기존 코드가 그대로 작동하도록 참조 연결
        zzzMyAddon_ChatKeywords = zzzMyAddonCharDB.ChatKeywords
        zzzMyAddon_IgnoreKeywords = zzzMyAddonCharDB.IgnoreKeywords
        zzzMyAddon_ChatCooldown = zzzMyAddonCharDB.ChatCooldown
        zzzMyAddonCharDB.IgnoredUsers = zzzMyAddonCharDB.IgnoredUsers or {}
        zzzMyAddon_IgnoredUsers = zzzMyAddonCharDB.IgnoredUsers

        UpdateChatEventRegistration()
        return
    end

    if event == "PLAYER_ENTERING_WORLD" or event == "ZONE_CHANGED_NEW_AREA" then
        UpdateChatEventRegistration()
        return
    end

    -- 인스턴스 던전("party") 또는 공격대("raid") 내부일 때는 알람 기능 자동 비활성화
    local inInstance, instanceType = IsInInstance()
    if inInstance and (instanceType == "party" or instanceType == "raid") then
        return
    end

    local msg, sender = arg1, arg2
    if not IsSafeString(msg) or not IsSafeString(sender) then return end
    if type(zzzMyAddon_ChatKeywords) ~= "table" then return end

    -- 본인이 보낸 채팅 무시
    local myName = UnitName("player")
    if sender and myName and sender:find("^" .. myName) then return end
    local cleanSender = NormalizeUserName(sender)
    local exp = cleanSender and zzzMyAddon_IgnoredUsers and zzzMyAddon_IgnoredUsers[cleanSender]
    if exp then
        if GetServerTime() < exp then return end
        zzzMyAddon_IgnoredUsers[cleanSender] = nil
    end

    -- [추가] 메모 UI에서 '채널차단' 설정된 유저의 키워드 알람 자동 무시
    if IsChannelBlockedUser(sender) then
        return
    end

    -- 1. 등록된 키워드와 대조 (영문 대소문자 무시)
    local lowerMsg = msg:lower()
    local matchedKeyword = nil
    for _, keyword in ipairs(zzzMyAddon_ChatKeywords) do
        if lowerMsg:find(keyword:lower(), 1, true) then
            matchedKeyword = keyword
            break
        end
    end

    if not matchedKeyword then return end

    -- 2. 제외 키워드가 포함되어 있는지 검사 (하나라도 있으면 무시)
    if type(zzzMyAddon_IgnoreKeywords) == "table" then
        for _, ignoreWord in ipairs(zzzMyAddon_IgnoreKeywords) do
            if lowerMsg:find(ignoreWord:lower(), 1, true) then
                return
            end
        end
    end

    -- 3. 도배 방지 체크
    local cd = tonumber(zzzMyAddon_ChatCooldown) or DEFAULT_COOLDOWN
    local who = (sender and sender:gsub("%-.*$", "")) or "알수없음"
    local t = GetTime()
    if cd > 0 and recentAlertHistory[who] and (t - recentAlertHistory[who]) < cd then
        recentAlertHistory[who] = t
        return
    end
    recentAlertHistory[who] = t

    -- 주기적 청소
    if (t - lastCleanupTime) >= CLEANUP_INTERVAL then
        lastCleanupTime = t
        local limit = cd + 300
        for k, stamp in pairs(recentAlertHistory) do
            if (t - stamp) > limit then recentAlertHistory[k] = nil end
        end
    end

    -- 4. 채널 출처 태그 생성
    local channelTag = ""
    if event == "CHAT_MSG_CHANNEL" and IsSafeString(arg9) and arg9 ~= "" then
        channelTag = "[" .. arg9 .. "] "
    elseif event == "CHAT_MSG_GUILD" then
        channelTag = "[길드] "
    elseif event == "CHAT_MSG_YELL" then
        channelTag = "[외치기] "
    end

    -- 5. 알림 실행 (1프레임 분리로 채팅 이벤트 컨텍스트 오염 차단)
    C_Timer.After(0, function()
        PlaySound(8959, "Master")

        local warningText = "|cff00ff00[키워드: " .. matchedKeyword .. "]|r " .. channelTag .. "[" .. who .. "] " .. msg
        local warningColor = ChatTypeInfo["RAID_WARNING"] or { r = 1.0, g = 0.28, b = 0.04 }

        if not InCombatLockdown() and RaidWarningFrame then
            RaidNotice_AddMessage(RaidWarningFrame, warningText, warningColor)
        end

        PrintLocal("|cffffcc00[키워드: " .. matchedKeyword .. "]|r " .. channelTag .. "[" .. who .. "]: " .. msg)
    end)
end)

-- =========================================================================
-- 슬래시 명령어 (/키워드 또는 /kw)
-- =========================================================================
SLASH_ZZZKEYWORD1 = "/키워드"
SLASH_ZZZKEYWORD2 = "/kw"

SlashCmdList["ZZZKEYWORD"] = function(input)
    if ns.IsCombatBlocked and ns.IsCombatBlocked() then return end
    if type(zzzMyAddon_IgnoredUsers) ~= "table" then zzzMyAddon_IgnoredUsers = {} end
    -- 전투 중 명령어 실행 차단 (패드 입력 먹통 및 보안 오류 방지)
    if InCombatLockdown() then
        PrintLocal("|cffff5555전투 중에는 키워드 설정 명령어를 사용할 수 없습니다.|r")
        return
    end

    if type(zzzMyAddon_ChatKeywords) ~= "table" then zzzMyAddon_ChatKeywords = {} end
    if type(zzzMyAddon_IgnoreKeywords) ~= "table" then zzzMyAddon_IgnoreKeywords = {} end
    if type(zzzMyAddon_ChatCooldown) ~= "number" then zzzMyAddon_ChatCooldown = DEFAULT_COOLDOWN end

    input = strtrim(input or "")
    local cmd, arg = input:match("^(%S+)%s*(.-)$")
    cmd = cmd and cmd:lower() or ""

    if cmd == "추가" or cmd == "등록" or cmd == "add" then
        if arg == "" then
            PrintLocal("|cffff5555[zzzMyAddon]|r 추가할 키워드를 입력해 주세요. (예: /키워드 추가 폐광)")
            return
        end
        for _, v in ipairs(zzzMyAddon_ChatKeywords) do
            if v:lower() == arg:lower() then
                PrintLocal("|cffffcc00[zzzMyAddon]|r 이미 등록된 키워드입니다: |cff00ff00" .. v .. "|r")
                return
            end
        end
        table.insert(zzzMyAddon_ChatKeywords, arg)
        PrintLocal("키워드 등록 완료: |cffffcc00" .. arg .. "|r")

    elseif cmd == "삭제" or cmd == "제거" or cmd == "del" or cmd == "remove" then
        if arg == "" then
            PrintLocal("|cffff5555[zzzMyAddon]|r 삭제할 키워드 또는 번호를 입력해 주세요. (예: /키워드 삭제 폐광)")
            return
        end
        local indexToRemove = tonumber(arg)
        if indexToRemove and zzzMyAddon_ChatKeywords[indexToRemove] then
            local removed = table.remove(zzzMyAddon_ChatKeywords, indexToRemove)
            PrintLocal("|cffff8800[zzzMyAddon]|r 키워드 삭제 완료: |cffffcc00" .. removed .. "|r")
            return
        end
        for i, v in ipairs(zzzMyAddon_ChatKeywords) do
            if v:lower() == arg:lower() then
                table.remove(zzzMyAddon_ChatKeywords, i)
                PrintLocal("|cffff8800[zzzMyAddon]|r 키워드 삭제 완료: |cffffcc00" .. v .. "|r")
                return
            end
        end
        PrintLocal("|cffff5555[zzzMyAddon]|r 목록에서 해당 키워드를 찾을 수 없습니다: " .. arg)

    elseif cmd == "제외" or cmd == "제외추가" or cmd == "ignore" then
        if arg == "" then
            PrintLocal("|cffff5555[zzzMyAddon]|r 제외할 키워드를 입력해 주세요. (예: /키워드 제외 버스)")
            return
        end
        for _, v in ipairs(zzzMyAddon_IgnoreKeywords) do
            if v:lower() == arg:lower() then
                PrintLocal("|cffffcc00[zzzMyAddon]|r 이미 등록된 제외 키워드입니다: |cffff5555" .. v .. "|r")
                return
            end
        end
        table.insert(zzzMyAddon_IgnoreKeywords, arg)
        PrintLocal("제외 키워드 등록 완료: |cffff5555" .. arg .. "|r")

    elseif cmd == "무시" or cmd == "ignoreuser" then
        local target = NormalizeUserName(arg)
        if not target or target == "" then PrintLocal("사용법: /키워드 무시 [아이디]"); return end
        zzzMyAddon_IgnoredUsers[target] = GetServerTime() + USER_IGNORE_DURATION
        PrintLocal("1시간 동안 알림에서 제외됨: |cffff5555" .. target .. "|r")

    elseif cmd == "무시삭제" or cmd == "unignoreuser" then
        local target = NormalizeUserName(arg)
        if not target or target == "" then PrintLocal("아이디를 입력해 주세요."); return end
        if zzzMyAddon_IgnoredUsers[target] then
            zzzMyAddon_IgnoredUsers[target] = nil
            PrintLocal("차단 해제: |cff00ff00" .. target .. "|r")
        else
            PrintLocal("|cffff5555무시 목록에서 해당 아이디를 찾을 수 없습니다: " .. target .. "|r")
        end

    elseif cmd == "제외삭제" or cmd == "제외제거" or cmd == "unignore" then
        if arg == "" then
            PrintLocal("|cffff5555[zzzMyAddon]|r 삭제할 제외 키워드 또는 번호를 입력해 주세요. (예: /키워드 제외삭제 버스)")
            return
        end
        local indexToRemove = tonumber(arg)
        if indexToRemove and zzzMyAddon_IgnoreKeywords[indexToRemove] then
            local removed = table.remove(zzzMyAddon_IgnoreKeywords, indexToRemove)
            PrintLocal("|cffff8800[zzzMyAddon]|r 제외 키워드 삭제 완료: |cffff5555" .. removed .. "|r")
            return
        end
        for i, v in ipairs(zzzMyAddon_IgnoreKeywords) do
            if v:lower() == arg:lower() then
                table.remove(zzzMyAddon_IgnoreKeywords, i)
                PrintLocal("|cffff8800[zzzMyAddon]|r 제외 키워드 삭제 완료: |cffff5555" .. v .. "|r")
                return
            end
        end
        PrintLocal("|cffff5555[zzzMyAddon]|r 제외 목록에서 해당 키워드를 찾을 수 없습니다: " .. arg)

    elseif cmd == "시간" or cmd == "쿨타임" or cmd == "time" or cmd == "cd" then
        local sec = tonumber(arg)
        if not sec or sec < 0 then
            PrintLocal("|cffffcc00[zzzMyAddon]|r 현재 도배 무시 시간은 |cff00ff00" .. zzzMyAddon_ChatCooldown .. "초|r 입니다.")
            PrintLocal("  변경 방법: /키워드 시간 [초] (예: /키워드 시간 180, 0 입력 시 중복 무시 끔)")
            return
        end
        zzzMyAddon_ChatCooldown = math.floor(sec)
        if type(zzzMyAddonCharDB) == "table" then
            zzzMyAddonCharDB.ChatCooldown = zzzMyAddon_ChatCooldown
        end
        if zzzMyAddon_ChatCooldown == 0 then
            PrintLocal("|cffff8800[zzzMyAddon]|r 중복 메시지 무시 기능이 |cffff5555해제(0초)|r 되었습니다.")
        else
            PrintLocal("중복 메시지 무시 시간이 |cffffcc00" .. zzzMyAddon_ChatCooldown .. "초|r로 변경되었습니다.")
        end

    elseif cmd == "초기화" or cmd == "clear" then
        wipe(zzzMyAddon_ChatKeywords)
        wipe(zzzMyAddon_IgnoreKeywords)
        wipe(zzzMyAddon_IgnoredUsers)
        PrintLocal("감시·제외 키워드와 무시 유저 목록이 모두 초기화되었습니다.")

    elseif cmd == "목록" or cmd == "list" or cmd == "" then
        PrintLocal("키워드 설정 (도배 무시 시간: |cffffcc00" .. zzzMyAddon_ChatCooldown .. "초|r)")
        PrintLocal(" |cff00ff00[감시 키워드]|r")
        if #zzzMyAddon_ChatKeywords == 0 then
            PrintLocal("   등록된 키워드가 없습니다. (/키워드 추가 단어)")
        else
            for i, v in ipairs(zzzMyAddon_ChatKeywords) do
                PrintLocal("   " .. i .. ". |cffffcc00" .. v .. "|r")
            end
        end

        PrintLocal(" |cffff5555[제외 키워드]|r")
        if #zzzMyAddon_IgnoreKeywords == 0 then
            PrintLocal("   등록된 제외 키워드가 없습니다. (/키워드 제외 단어)")
        else
            for i, v in ipairs(zzzMyAddon_IgnoreKeywords) do
                PrintLocal("   " .. i .. ". |cffff5555" .. v .. "|r")
            end
        end
        PrintLocal(" |cffff8800[무시 유저 (1시간)]|r")
        local nowSec, hasUser = GetServerTime(), false
        for user, exp in pairs(zzzMyAddon_IgnoredUsers) do
            if exp > nowSec then
                hasUser = true
                PrintLocal(string.format("  - %s (남은 시간: %d분)", user, math.ceil((exp - nowSec) / 60)))
            else zzzMyAddon_IgnoredUsers[user] = nil end
        end
        if not hasUser then PrintLocal("  등록된 무시 유저가 없습니다.") end

    else
        PrintLocal("키워드 알람 사용법")
        PrintLocal("  /키워드 추가 [단어] - 감시할 키워드 등록")
        PrintLocal("  /키워드 삭제 [단어/번호] - 감시 키워드 제거")
        PrintLocal("  /키워드 제외 [단어] - 무시할 제외 키워드 등록 (예: 버스, 판매)")
        PrintLocal("  /키워드 제외삭제 [단어/번호] - 제외 키워드 제거")
        PrintLocal("  /키워드 무시 [아이디] - 해당 유저의 키워드 알림 1시간 제외")
        PrintLocal("  /키워드 무시삭제 [아이디] - 제외한 유저 알림 다시 허용")
        PrintLocal("  /키워드 시간 [초] - 중복 메시지 무시 시간 설정 (기본 60초)")
        PrintLocal("  /키워드 목록 - 등록된 감시/제외 키워드 및 설정 확인")
        PrintLocal("  /키워드 초기화 - 모든 감시/제외 키워드 삭제")
    end
end

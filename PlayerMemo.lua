local ADDON_NAME, ns = ...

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

-- 채팅창 출력 후킹 (아이콘 하이퍼링크 표시 - 조기 리턴 최적화)
local function HookChatFrame(frame)
    if not frame or frame.zzzMemoHooked then return end
    local origAddMessage = frame.AddMessage
    frame.AddMessage = function(self, text, ...)
        if not InCombatLockdown() and type(text) == "string" then
            local db = GetMemoDB()
            -- DB가 비어 있거나 플레이어 링크(|Hplayer:)가 없는 메시지는 즉시 리턴
            if next(db) ~= nil and text:find("|Hplayer:", 1, true) then
                if not text:find("|Haddon:zzzMyAddonMemo:", 1, true) and not text:find("^|cffffd100%[메모%]|r") then
                    text = text:gsub("(|Hplayer:([^|]+)|h.-|h)", function(fullLink, linkPayload)
                        local exactAuthor = CleanAuthorName(linkPayload)
                        local data = exactAuthor and db[exactAuthor]
                        if data then
                            local icon = GetTypeIcon(data.type)
                            local memoLink = "|Haddon:zzzMyAddonMemo:" .. exactAuthor .. "|h" .. icon .. "|h"
                            return fullLink .. memoLink
                        end
                        return fullLink
                    end, 1)
                end
            end
        end
        return origAddMessage(self, text, ...)
    end
    frame.zzzMemoHooked = true
end

for i = 1, NUM_CHAT_WINDOWS do
    HookChatFrame(_G["ChatFrame" .. i])
end

-- 아이콘 클릭(내용 조회) 및 [삭제] 클릭 처리
EventRegistry:RegisterCallback("SetItemRef", function(_, link)
    local prefix, addonName, actionOrPlayer, targetPlayer = strsplit(":", link, 4)
    if prefix ~= "addon" and addonName == "zzzMyAddonMemo" then return end

    local db = GetMemoDB()

    if actionOrPlayer == "delete" and targetPlayer then
        if db[targetPlayer] then
            db[targetPlayer] = nil
            PrintLocal("|cffff8888" .. targetPlayer .. "|r 메모가 삭제되었습니다.")
        end
        return
    end

    local player = actionOrPlayer
    local data = player and db[player]
    if data then
        local color, label
        if data.type == "good" then
            color = "|cff00ff00"
            label = "[긍정]"
        elseif data.type == "bad" then
            color = "|cffff4444"
            label = "[부정]"
        else
            color = "|cffffd100"
            label = "[일반]"
        end
        PrintLocal(color .. label .. " " .. player .. "|r : " .. data.text)
    end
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

-- 통합 슬래시 명령어 (/메모)
SLASH_ZZZMYADDONMEMO1 = "/메모"
SLASH_ZZZMYADDONMEMO2 = "/memo"
SlashCmdList["ZZZMYADDONMEMO"] = function(input)
    if ns.IsCombatBlocked and ns.IsCombatBlocked() then return end
    local db = GetMemoDB()
    input = input:match("^%s*(.-)%s*$")

    if input == "" then
        PrintLocal("등록: /메모 이름 성 [+ / - / :] 내용")
        PrintLocal("목록: /메모 목록 (또는 /메모 목록 1-10)")
        PrintLocal("검색: /메모 검색 | /메모 이름검색 | /메모 내용검색")
        PrintLocal("삭제: /메모 이름 성 삭제")
        return
    end

    -- 1) '/메모 목록 ...' 분기
    if input == "목록" or input:match("^목록%s+") then
        local listArg = input:match("^목록%s*(.-)$")
        HandleListCommand(listArg)
        return
    end

    -- 2) '/메모 이름검색 ...' 분기
    if input == "이름검색" or input:match("^이름검색%s+") then
        local searchArg = input:match("^이름검색%s*(.-)$")
        HandleSearchCommand("name", searchArg)
        return
    end

    -- 3) '/메모 내용검색 ...' 분기
    if input == "내용검색" or input:match("^내용검색%s+") then
        local searchArg = input:match("^내용검색%s*(.-)$")
        HandleSearchCommand("text", searchArg)
        return
    end

    -- 4) '/메모 검색 ...' 분기
    if input == "검색" or input:match("^검색%s+") then
        local searchArg = input:match("^검색%s*(.-)$")
        HandleSearchCommand("all", searchArg)
        return
    end

    -- 5) '/메모 이름 성 삭제' 분기
    local delName = input:match("^(.-)%s+삭제$")
    if delName then
        local name = CleanAuthorName(delName)
        if name then
            db[name] = nil
            PrintLocal(name .. " 메모가 삭제되었습니다.")
        end
        return
    end

    -- 6) 등록/수정 처리
    local rawName, sign, text = input:match("^(.-)%s*([%+%-:])%s*(.-)$")
    local name = CleanAuthorName(rawName)

    if not name or name == "" or not text or text == "" then
        PrintLocal("형식 오류! 이름 뒤에 +, -, : 중 하나를 붙여주세요.")
        return
    end

    if sign == "+" then
        db[name] = { type = "good", text = text }
        PrintLocal("|cff00ff00[긍정 등록]|r " .. name .. " : " .. text)
    elseif sign == "-" then
        db[name] = { type = "bad", text = text }
        PrintLocal("|cffff4444[부정 등록]|r " .. name .. " : " .. text)
    else
        db[name] = { type = "normal", text = text }
        PrintLocal("|cffffd100[일반 등록]|r " .. name .. " : " .. text)
    end
end

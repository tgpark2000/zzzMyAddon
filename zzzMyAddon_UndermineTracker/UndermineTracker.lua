local ADDON_NAME = ...
local COIN_CURRENCY_ID = 3469

-- 완료 알림용 던전 전체 이름 매핑
local DUNGEON_LABELS = {
    ST       = "가라앉은 사원",
    BRD      = "검은바위 나락",
    UBRS     = "검은바위 첨탑 상층",
    LBRS     = "검은바위 첨탑 하층",
    DM_E     = "혈투의 전장 (동)",
    DM_N     = "혈투의 전장 (북)",
    DM_W     = "혈투의 전장 (서)",
    STRAT_L  = "스트라솔름 (정문)",
    STRAT_U  = "스트라솔름 (후문)",
    SCHOLO   = "스칼로맨스",
    BLACKMAW = "검은아귀 요새",
    SHAPERS  = "구체자의 정원",
}

-- 출력용 그룹 서식 정의 (한 줄 단위)
local DISPLAY_GROUPS = {
    {
        items = {
            { key = "ST", name = "가라앉은 사원" },
        },
    },
    {
        items = {
            { key = "BRD",  name = "검은바위 나락" },
            { key = "UBRS", name = "첨탑 상층" },
            { key = "LBRS", name = "첨탑 하층" },
        },
    },
    {
        prefix = "혈투의 전장 - ",
        items = {
            { key = "DM_E", name = "동" },
            { key = "DM_N", name = "북" },
            { key = "DM_W", name = "서" },
        },
    },
    {
        prefix = "스트라솔름 - ",
        items = {
            { key = "STRAT_L", name = "정문" },
            { key = "STRAT_U", name = "후문" },
        },
    },
    {
        items = {
            { key = "SCHOLO", name = "스칼로맨스" },
        },
    },
    {
        items = {
            { key = "BLACKMAW", name = "검은아귀 요새" },
        },
    },
    {
        items = {
            { key = "SHAPERS", name = "구체자의 정원" },
        },
    },
}

-- 던전별 최종 보스 방(세부 지역명) 매핑
local BOSS_SUBZONES = {
    ["꿈꾸는 자의 방"]   = "ST",
    ["제왕의 옥좌"]     = "BRD",
    ["호드마르 도시"]   = "LBRS",
    ["드라키사스의 둥지"] = "UBRS",
    ["용의 둥지"]       = "UBRS",
    ["칼날의 제단"]     = "DM_E",
    ["명가의 정원"]     = "DM_W",
    ["고르독의 옥좌"]   = "DM_N",
    ["십자군 광장"]     = "STRAT_L",
    ["도살장"]         = "STRAT_U",
    ["간틀링의 연구실"]  = "SCHOLO",
    ["소환의 방"]       = "SCHOLO",
}


-- 최종 보스 처치 시 출력되는 대사/감정표현 키워드
local BOSS_DEATH_YELLS = {
    { key = "ST",       speaker = "에라니쿠스",        text = "자유" },
    { key = "BRD",      speaker = "모이라 브론즈비어드", text = "아니 돼" },
    { key = "UBRS",     speaker = "사령관 드라키사스", text = "네프" },
    { key = "LBRS",     speaker = "대군주 웜타라크",   text = "" },
    { key = "DM_E",     speaker = "칼날의 알진",       text = "정화" },
    { key = "DM_N",     speaker = "왕 고르독",         text = "왕" },
    { key = "STRAT_L",  speaker = "발나자르",          text = "나스레짐" },
    { key = "STRAT_U",  speaker = "남작 리븐데어",     text = "리치" },
    { key = "SCHOLO",   speaker = "간틀링",           text = "어둠" },
    { key = "SCHOLO",   speaker = "간들링",           text = "어둠" },
    { key = "BLACKMAW", speaker = "바록스",           text = "" },
    { key = "SHAPERS",  speaker = "나나야",            text = "" },
}

-- 가장 최근 지난 오전 10시(로컬 시간) 타임스탬프 계산
local function GetLastResetTimestamp()
    local now = time()
    local t = date("*t", now)
    t.hour, t.min, t.sec = 10, 0, 0
    local today10am = time(t)
    if now < today10am then
        return today10am - 86400
    end
    return today10am
end

-- DB 초기화 및 오전 10시 리셋 체크
local function CheckAndResetDB()
    if type(UndermineDailyDB) ~= "table" then
        UndermineDailyDB = {}
    end
    local lastReset = GetLastResetTimestamp()
    if (UndermineDailyDB.resetTime or 0) < lastReset then
        UndermineDailyDB = {
            resetTime = lastReset,
            completed = {},
        }
    end
    UndermineDailyDB.completed = UndermineDailyDB.completed or {}
end

-- 완료 처리 및 알림 함수
local function MarkDungeonComplete(dKey)
    if not dKey then return end
    CheckAndResetDB()
    if not UndermineDailyDB.completed[dKey] then
        UndermineDailyDB.completed[dKey] = time()
        local label = DUNGEON_LABELS[dKey] or dKey
        print(string.format("|cff00ff96[언더마인]|r |cff00ff00%s|r 최종 보스 처치 완료 기록됨!", label))
    end
end

-- 현황 출력 함수
local function PrintUndermineStatus()
    CheckAndResetDB()
    local info = C_CurrencyInfo and C_CurrencyInfo.GetCurrencyInfo(COIN_CURRENCY_ID)
    local curText = info and string.format(" (보유: %d/%d)", info.quantity, info.maxQuantity) or ""
    print("|cff00ff96[언더마인 일일 현황]|r" .. curText)

    for _, group in ipairs(DISPLAY_GROUPS) do
        local parts = {}
        for _, item in ipairs(group.items) do
            local statusText = UndermineDailyDB.completed[item.key]
                and "|cff00ff00완료|r"
                or "|cff888888미완료|r"
            table.insert(parts, string.format("%s(%s)", item.name, statusText))
        end
        local line = (group.prefix or "") .. table.concat(parts, ", ")
        print(" - " .. line)
    end
end

-- 현재 인스턴스 및 세부 구역명 출력 함수
local function PrintCurrentLocationInfo()
    local instName, instanceType, _, _, _, _, _, instanceID = GetInstanceInfo()
    local subZone = GetSubZoneText() or ""
    print(string.format("|cff00ff96[언더마인 위치]|r %s (ID:%s, 타입:%s) | 세부구역: '%s'",
        tostring(instName), tostring(instanceID), tostring(instanceType), subZone))
end

-- 상층 경유 여부 임시 기록 변수 (인던 나가면 자동 무효화)
local isUBRSRun = false

-- 이벤트 프레임 등록 (보안 차단 없는 안전한 이벤트만 사용)
local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:RegisterEvent("CHAT_MSG_CURRENCY")
frame:RegisterEvent("CHAT_MSG_MONSTER_YELL")
frame:RegisterEvent("CHAT_MSG_MONSTER_SAY")
frame:RegisterEvent("CHAT_MSG_MONSTER_EMOTE")

frame:SetScript("OnEvent", function(self, event, ...)
    if event == "ADDON_LOADED" then
        local addon = ...
        if addon == ADDON_NAME then
            CheckAndResetDB()
        end

    elseif event == "CHAT_MSG_CURRENCY" then
        local msg = ...
        if msg and (msg:find("currency:3469") or msg:find("빛바랜 언더마인화")) then
            local instName, instanceType = GetInstanceInfo()
            if instanceType == "party" or instanceType == "raid" then
                local subZone = GetSubZoneText() or ""
                local dKey = BOSS_SUBZONES[subZone]
                local amount = tonumber(msg:match("x(%d+)")) or 1

                if dKey then
                    MarkDungeonComplete(dKey)
                elseif amount >= 2 and instName then
                    if instName:find("검은바위 첨탑") then
                        if subZone == "드라키사스의 둥지" or subZone == "용의 둥지" or instanceType == "raid" or isUBRSRun then
                            MarkDungeonComplete("UBRS")
                            isUBRSRun = false
                        else
                            MarkDungeonComplete("LBRS")
                        end
                    elseif instName:find("검은아귀") then
                        MarkDungeonComplete("BLACKMAW")
                    elseif instName:find("구체자") then
                        MarkDungeonComplete("SHAPERS")
                    elseif instName:find("가라앉은 사원") or instName:find("아탈학카르") then
                        MarkDungeonComplete("ST")
                    elseif instName:find("검은바위 나락") then
                        MarkDungeonComplete("BRD")
                    end
                end
            end
        end

    elseif event == "CHAT_MSG_MONSTER_YELL" or event == "CHAT_MSG_MONSTER_SAY" or event == "CHAT_MSG_MONSTER_EMOTE" then
        local msg, sender = ...
        local _, instanceType = GetInstanceInfo()
        if (instanceType == "party" or instanceType == "raid") and msg and sender then
            -- 렌드 블랙핸드 이벤트 중 네파리우스/렌드 대사가 뜨면 상층 진행으로 기록
            if sender:find("네파리우스") or sender:find("렌드") then
                isUBRSRun = true
            end

            for _, rule in ipairs(BOSS_DEATH_YELLS) do
                if sender:find(rule.speaker) and (rule.text == "" or msg:find(rule.text)) then
                    MarkDungeonComplete(rule.key)
                    break
                end
            end
        end
    end
end)

-- 슬래시 명령어 (/주화, /주화 위치, /umc, /umc 위치)
SLASH_UNDERMINECHECK1 = "/주화"
SLASH_UNDERMINECHECK2 = "/umc"
SlashCmdList["UNDERMINECHECK"] = function(msg)
    local cmd = strtrim(msg or ""):lower()
    if cmd == "위치" or cmd == "loc" then
        PrintCurrentLocationInfo()
    else
        PrintUndermineStatus()
    end
end


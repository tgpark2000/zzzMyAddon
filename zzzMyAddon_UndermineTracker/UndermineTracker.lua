local addonName = ...
local ns = zzzMyAddonNS or {}

local function PrintLocal(msg)
    if ns and ns.Print then
        ns.Print("|cffffd100[언더마인]|r " .. msg)
    else
        DEFAULT_CHAT_FRAME:AddMessage("|cffffd100[언더마인]|r " .. msg)
    end
end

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
    { items = { { key = "ST", name = "가라앉은 사원" } } },
    { items = {
        { key = "BRD",  name = "검은바위 나락" },
        { key = "UBRS", name = "첨탑 상층" },
        { key = "LBRS", name = "첨탑 하층" },
    }},
    { prefix = "혈투의 전장 - ", items = {
        { key = "DM_E", name = "동" },
        { key = "DM_N", name = "북" },
        { key = "DM_W", name = "서" },
    }},
    { prefix = "스트라솔름 - ", items = {
        { key = "STRAT_L", name = "정문" },
        { key = "STRAT_U", name = "후문" },
    }},
    { items = { { key = "SCHOLO", name = "스칼로맨스" } } },
    { items = { { key = "BLACKMAW", name = "검은아귀 요새" } } },
    { items = { { key = "SHAPERS", name = "구체자의 정원" } } },
}

-- 던전별 최종 보스 방(세부 지역명) 매핑
local BOSS_SUBZONES = {
    ["꿈꾸는 자의 방"]    = "ST",
    ["옥좌"]              = "BRD",
    ["드라키사스의 둥지"] = "UBRS",
    ["용의 둥지"]         = "UBRS",
    ["전투의 방"]         = "LBRS",
    ["칼날의 제단"]       = "DM_E",
    ["명가의 정원"]       = "DM_W",
    ["고르독의 옥좌"]     = "DM_N",
    ["진홍십자군 사령실"] = "STRAT_L",
    ["도살장"]            = "STRAT_U",
    ["간틀링의 연구실"]   = "SCHOLO",
    ["소환의 방"]         = "SCHOLO",
    ["용화의 기둥"]       = "SHAPERS",
}

-- BOSS_KILL 이벤트용 보스 이름/인카운터 매핑 (비밀 문자열 오류 없음)
local BOSS_ENCOUNTERS = {
    ["에라니쿠스의 사령"]    = "ST",
    ["제왕 다그란 타우릿산"] = "BRD",
    ["대군주 웜타라크"]      = "LBRS",
    ["사령관 드라키사스"]    = "UBRS",
    ["칼날바람 알진"]        = "DM_E",
    ["왕 고르독"]            = "DM_N",
    ["왕자 토르텔드린"]      = "DM_W",
    ["발나자르"]             = "STRAT_L",
    ["남작 리븐데어"]        = "STRAT_U",
    ["암흑스승 간들링"]      = "SCHOLO",
    ["바록스 블릭후프"]      = "BLACKMAW",
    ["나나야"]               = "SHAPERS",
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
        PrintLocal(string.format("|cff00ff96[언더마인]|r |cff00ff00%s|r 최종 보스 처치 완료 기록됨!", label))
    end
end

-- 현황 출력 함수
local function PrintUndermineStatus()
    CheckAndResetDB()
    local info = C_CurrencyInfo and C_CurrencyInfo.GetCurrencyInfo(COIN_CURRENCY_ID)
    local curText = info and string.format(" (보유: %d/%d)", info.quantity, info.maxQuantity) or ""
    PrintLocal("|cff00ff96[언더마인 일일 현황]|r" .. curText)

    for _, group in ipairs(DISPLAY_GROUPS) do
        local parts = {}
        for _, item in ipairs(group.items) do
            local statusText = UndermineDailyDB.completed[item.key]
                and "|cff00ff00완료|r"
                or "|cff888888미완료|r"
            table.insert(parts, string.format("%s(%s)", item.name, statusText))
        end
        local line = (group.prefix or "") .. table.concat(parts, ", ")
        PrintLocal(" - " .. line)
    end
end

-- 현재 인스턴스 및 세부 구역명 출력 함수
local function PrintCurrentLocationInfo()
    local instName, instanceType, _, _, _, _, _, instanceID = GetInstanceInfo()
    local subZone = GetSubZoneText() or ""
    PrintLocal(string.format("|cff00ff96[위치]|r %s (ID:%s, 타입:%s) | 세부구역: '%s'",
        tostring(instName), tostring(instanceID), tostring(instanceType), subZone))
end

-- 이벤트 프레임 등록 (비밀 문자열 오류가 없는 안전한 이벤트만 사용)
local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:RegisterEvent("CHAT_MSG_CURRENCY")
frame:RegisterEvent("BOSS_KILL")

frame:SetScript("OnEvent", function(self, event, ...)
    if event == "ADDON_LOADED" then
        local addon = ...
        if addon == addonName then
            CheckAndResetDB()
        end

    elseif event == "BOSS_KILL" then
        local encounterID, encounterName = ...
        if encounterName and BOSS_ENCOUNTERS[encounterName] then
            MarkDungeonComplete(BOSS_ENCOUNTERS[encounterName])
        end

    elseif event == "CHAT_MSG_CURRENCY" then
        local msg = ...
        if msg and (msg:find("currency:3469") or msg:find("빛바랜 언더마인화")) then
            -- 주화 획득 시 현재 위치(인스턴스 및 세부구역) 로그 출력
            PrintCurrentLocationInfo()

            local _, instanceType = GetInstanceInfo()
            if instanceType == "party" or instanceType == "raid" then
                local subZone = GetSubZoneText() or ""
                local dKey = BOSS_SUBZONES[subZone]
                if dKey then
                    MarkDungeonComplete(dKey)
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

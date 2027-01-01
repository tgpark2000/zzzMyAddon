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

-- 단일 인스턴스 ID 직접 매핑 (SubZone이 비어있는 커스텀 던전 등 완벽 대응)
local INSTANCE_ID_TO_KEY = {
    [109]  = "ST",       -- 가라앉은 사원
    [289]  = "SCHOLO",   -- 스칼로맨스
    [2974] = "BLACKMAW", -- 검은아귀 요새 (SubZone 없음)
    [3001] = "SHAPERS",  -- 구체자의 정원
}

-- ForeverDungeonJournal 영문 던전명 <-> 내부 키 매핑
local FDJ_TO_KEY = {
    ["Sunken Temple"]         = "ST",
    ["Blackrock Depths"]      = "BRD",
    ["Upper Blackrock Spire"] = "UBRS",
    ["Lower Blackrock Spire"] = "LBRS",
    ["Dire Maul: East"]       = "DM_E",
    ["Dire Maul: North"]      = "DM_N",
    ["Dire Maul: West"]       = "DM_W",
    ["Stratholme: Living"]    = "STRAT_L",
    ["Stratholme: Undead"]    = "STRAT_U",
    ["Scholomance"]           = "SCHOLO",
    ["Blackmaw Hold"]         = "BLACKMAW",
    ["Shaper's Terrace"]      = "SHAPERS",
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

-- 백업용: 던전별 최종 보스 방(세부 지역명) 매핑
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

-- 백업용: BOSS_KILL 이벤트용 보스 이름 매핑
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
local function MarkDungeonComplete(dKey, killTime)
    if not dKey then return end
    CheckAndResetDB()
    if not UndermineDailyDB.completed[dKey] then
        UndermineDailyDB.completed[dKey] = killTime or time()
        local label = DUNGEON_LABELS[dKey] or dKey
        PrintLocal(string.format("|cff00ff96[언더마인]|r |cff00ff00%s|r 최종 보스 처치 완료 기록됨!", label))
    end
end

-- ForeverDungeonJournal RunLog 데이터와 동기화 (오늘 오전 10시 이후 막보스/완료 기록 조회)
local function SyncWithFDJ()
    local FDJ = _G.ForeverDungeonJournal_NS
    if not (FDJ and FDJ.RunLog and type(FDJ.RunLog.Runs) == "function") then
        return
    end

    CheckAndResetDB()
    local lastReset = GetLastResetTimestamp()
    local ok, runs = pcall(FDJ.RunLog.Runs)
    if not ok or type(runs) ~= "table" then return end

    for _, run in ipairs(runs) do
        if type(run) == "table" and not run.test and run.dungeon then
            local dKey = FDJ_TO_KEY[run.dungeon]
            if dKey and not UndermineDailyDB.completed[dKey] then
                -- 1) 런 전체가 완료 처리되었고, 마지막 처치 시각이 오늘 리셋 이후인 경우
                if run.completed and (run.finalKill or run.lastBoss or 0) >= lastReset then
                    MarkDungeonComplete(dKey, run.finalKill or run.lastBoss)
                else
                    -- 2) 스킵 루트 등으로 일부 보스만 잡았더라도 최종 보스(k.f)를 처치한 경우
                    for _, k in ipairs(run.kills or {}) do
                        if type(k) == "table" and k.f and (k.t or 0) >= lastReset then
                            MarkDungeonComplete(dKey, k.t)
                            break
                        end
                    end
                end
            end
        end
    end
end

-- FDJ 실시간 변경 감지 훅 설치
local fdjHooked = false
local function HookFDJ()
    if fdjHooked then return end
    local FDJ = _G.ForeverDungeonJournal_NS
    if FDJ and type(hooksecurefunc) == "function" then
        -- RunLog.lua의 Changed()에서 호출하는 FDJ.RunLogChanged 후킹
        if type(FDJ.RunLogChanged) == "function" then
            hooksecurefunc(FDJ, "RunLogChanged", SyncWithFDJ)
        else
            -- 아직 FDJ.RunLogChanged가 정의되지 않은 경우를 대비한 래퍼 할당
            FDJ.RunLogChanged = function()
                SyncWithFDJ()
            end
        end
        fdjHooked = true
    end
end

-- 현황 출력 함수
local function PrintUndermineStatus()
    SyncWithFDJ() -- 출력 직전 최신 FDJ 기록 한 번 더 동기화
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

-- 이벤트 프레임 등록
local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:RegisterEvent("PLAYER_LOGIN")
frame:RegisterEvent("CHAT_MSG_CURRENCY")
frame:RegisterEvent("BOSS_KILL")

frame:SetScript("OnEvent", function(self, event, ...)
    if event == "ADDON_LOADED" then
        local addon = ...
        if addon == addonName then
            CheckAndResetDB()
            HookFDJ()
            SyncWithFDJ()
        elseif addon == "ForeverDungeonJournal" then
            HookFDJ()
            SyncWithFDJ()
        end

    elseif event == "PLAYER_LOGIN" then
        HookFDJ()
        SyncWithFDJ()

    elseif event == "BOSS_KILL" then
        local encounterID, encounterName = ...
        if encounterName and BOSS_ENCOUNTERS[encounterName] then
            MarkDungeonComplete(BOSS_ENCOUNTERS[encounterName])
        end

    elseif event == "CHAT_MSG_CURRENCY" then
        local msg = ...
        if msg and (msg:find("currency:3469") or msg:find("빛바랜 언더마인화")) then
            local _, instanceType, _, _, _, _, _, instanceID = GetInstanceInfo()
            if instanceType == "party" or instanceType == "raid" then
                local subZone = GetSubZoneText() or ""
                -- 1) 세부 구역명 매칭 -> 2) 단일 인스턴스 ID 매칭 순으로 백업 처리
                local dKey = BOSS_SUBZONES[subZone] or INSTANCE_ID_TO_KEY[instanceID]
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

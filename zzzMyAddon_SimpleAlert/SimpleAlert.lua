local ADDON_NAME = ...
local ns = zzzMyAddonNS

local function PrintLocal(msg)
    if ns then
        ns.Print("|cffffd100[SimpleAlert]|r " .. msg)
    else
        DEFAULT_CHAT_FRAME:AddMessage("|cffffd100[SimpleAlert]|r " .. msg)
    end
end

local ALERT_COOLDOWN = 8 -- 연속 외침 도배 방지 쿨타임 (초)
local isWatching = false
local lastAlertTime = 0

-- =========================================================================
-- [핵심] 던전 ID별 경보 규칙 및 세부구역(/주화 위치) 테이블
-- 나중에 '/주화 위치'로 확인한 세부구역명을 subZones에 추가하면 해당 구역에서만 경보가 울립니다.
-- =========================================================================
local ALERT_RULES = {
    [329] = { -- 스트라솔름
        title = "낙스라마스의 눈 주의!",
        message = "몬스터 외침 감지 (주변 확인)",
        -- subZones가 비어 있으면 스트라솔름 전체에서 작동하고, 세부구역명을 넣으면 해당 구역에 있을 때만 경보가 울립니다.
        -- 예시: subZones = { "공포의 거리", "왕자의 길", "축제의 거리", "시장 광장", "십자군 광장" },
        subZones = { "왕의 광장", "상가", '투쟁의 거리' },
    },
}

-- 경보 실행 함수 (소리 + 화면 중앙 원문 경보 + 채팅창 알림)
local function TriggerSimpleAlert(title, fallbackText, rawSecretMsg)
    local now = GetTime()
    if (now - lastAlertTime) < ALERT_COOLDOWN then return end
    lastAlertTime = now

    PlaySound(8959, "Master") -- 공격대 경보 효과음

    -- 1. 채팅창에는 안전한 안내 문구 출력
    local chatAlert = string.format("|cffff3333[간단경보] %s|r %s",
        title or "주의!",
        fallbackText or "몬스터 외침 감지 (주변 확인)"
    )
    PrintLocal("|cff00ff96[zzzMyAddon]|r " .. chatAlert)

    -- 2. 화면 중앙 경보창(RaidWarningFrame)에는 몬스터 외침 원문(rawSecretMsg)을 가공 없이 그대로 전달
    if RaidWarningFrame then
        local color = ChatTypeInfo["RAID_WARNING"] or { r = 1.0, g = 0.28, b = 0.04 }
        if rawSecretMsg then
            pcall(RaidNotice_AddMessage, RaidWarningFrame, rawSecretMsg, color)
        else
            RaidNotice_AddMessage(RaidWarningFrame, chatAlert, color)
        end
    end
end


-- 현재 위치가 ALERT_RULES 조건에 맞는지 확인
local function GetMatchingAlertRule()
    local _, instanceType, _, _, _, _, _, instanceID = GetInstanceInfo()
    if instanceType ~= "party" and instanceType ~= "raid" then return nil end

    local rule = instanceID and ALERT_RULES[instanceID]
    if not rule then return nil end

    -- subZones에 항목이 등록되어 있으면 현재 세부구역과 일치할 때만 반환
    if rule.subZones and #rule.subZones > 0 then
        local currentSubZone = GetSubZoneText() or ""
        for _, zName in ipairs(rule.subZones) do
            if zName ~= "" and currentSubZone == zName then
                return rule
            end
        end
        return nil
    end

    -- subZones가 비어 있으면 해당 인스턴스 전체에서 허용
    return rule
end

-- 규칙이 등록된 던전 입장 여부에 따라 이벤트 자동 등록/해제
local frame = CreateFrame("Frame")
frame:RegisterEvent("PLAYER_ENTERING_WORLD")
frame:RegisterEvent("ZONE_CHANGED_NEW_AREA")

local function UpdateWatcher()
    local _, instanceType, _, _, _, _, _, instanceID = GetInstanceInfo()
    local inTargetInstance = (instanceType == "party" or instanceType == "raid")
        and instanceID and (ALERT_RULES[instanceID] ~= nil)

    if inTargetInstance and not isWatching then
        frame:RegisterEvent("CHAT_MSG_MONSTER_YELL")
        isWatching = true
    elseif not inTargetInstance and isWatching then
        frame:UnregisterEvent("CHAT_MSG_MONSTER_YELL")
        isWatching = false
    end
end

frame:SetScript("OnEvent", function(self, event, msg)
    if event == "PLAYER_ENTERING_WORLD" or event == "ZONE_CHANGED_NEW_AREA" then
        UpdateWatcher()
        return
    end

    if event == "CHAT_MSG_MONSTER_YELL" then
        local rule = GetMatchingAlertRule()
        if rule then
            TriggerSimpleAlert(rule.title, rule.message, msg)
        end
    end
end)


-- 테스트 명령어 (/간단경보, /눈테스트)
SLASH_ZZZSIMPLEALERT1 = "/간단경보"
SLASH_ZZZSIMPLEALERT2 = "/눈테스트"
SlashCmdList["ZZZSIMPLEALERT"] = function()
    lastAlertTime = 0
    local rule = ALERT_RULES[329]
    TriggerSimpleAlert(rule.title, "살아있는 자들이 왔다! (테스트)")
end

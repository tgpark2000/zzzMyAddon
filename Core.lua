local addonName, ns = ...

-- 공통 메시지 출력 함수
function ns.Print(msg)
    print("|cff00ff00[zzzMyAddon]|r " .. tostring(msg))
end

-- [추가] 전투 중 슬래시 명령어 실행 차단 (패드 모드 포커스 꼬임 및 Taint 방지)
function ns.IsCombatBlocked()
    if InCombatLockdown() then
        if UIErrorsFrame then
            UIErrorsFrame:AddMessage("전투 중에는 명령어를 사용할 수 없습니다.", 1.0, 0.2, 0.2, 1.0)
        end
        return true
    end
    return false
end


-- 애드온 차단/비활성화 경고 발생 시 채팅창에 실제 범인 애드온과 원인 추적 출력 (동일 오류 60초 쿨타임 적용)
local taintThrottle = {}
local TAINT_COOLDOWN = 60 -- 동일 오류 재출력 대기 시간(초)

local taintEvt = CreateFrame("Frame")
taintEvt:RegisterEvent("ADDON_ACTION_FORBIDDEN")
taintEvt:RegisterEvent("ADDON_ACTION_BLOCKED")
taintEvt:SetScript("OnEvent", function(_, ev, addon, func)
    print(string.format("|cffff3333[오류]|r %s: %s (%s)", ev, tostring(addon), tostring(func)))
end)


-- =========================================================================
-- 가방 정리 (/sortbags, /가방정리)
-- 조건: 비전투 + 가방 내용물 변화 있음 + 일반 가방 빈 칸 비율 설정값(%) 이하
-- =========================================================================
local DEFAULT_BAG_SORT_THRESHOLD = 10 -- 기본 자동 정리 기준 빈 칸 비율 (10%)
local isAutoSorting = false
local needsBagSort = true -- 접속 후 첫 오픈 시 조건 확인을 위해 true로 시작

-- 저장된 비율 불러오기 (없으면 기본값 10 반환)
local function GetSortThreshold()
    if type(zzzMyAddonDB) == "table" and type(zzzMyAddonDB.bagSortThreshold) == "number" then
        return zzzMyAddonDB.bagSortThreshold
    end
    return DEFAULT_BAG_SORT_THRESHOLD
end

-- 가방 내용물 변화 감지 (정렬 직후에는 false를 유지하다가 루팅/이동/사용 시에만 true로 전환)
local bagWatchFrame = CreateFrame("Frame")
bagWatchFrame:RegisterEvent("BAG_UPDATE_DELAYED")
bagWatchFrame:SetScript("OnEvent", function()
    if not isAutoSorting then
        needsBagSort = true
    end
end)

-- 재료 가방 및 특수 가방(약초/영혼/화살 등)을 제외한 순수 일반 가방의 (빈 칸 비율%, 빈 칸 수, 전체 칸 수) 반환
local function GetNormalBagStats()
    local totalSlots = 0
    local freeSlots = 0
    local maxNormalBag = NUM_BAG_SLOTS or 4 -- 0(기본 배낭) ~ 4번 가방까지 (5번 전용 재료가방 제외)

    for bagID = 0, maxNormalBag do
        local numSlots = C_Container.GetContainerNumSlots(bagID)
        if numSlots and numSlots > 0 then
            local numFree, bagFamily = C_Container.GetContainerNumFreeSlots(bagID)
            -- bagFamily == 0 인 순수 일반 가방만 합산
            if bagFamily == 0 then
                totalSlots = totalSlots + numSlots
                freeSlots = freeSlots + (numFree or 0)
            end
        end
    end

    if totalSlots == 0 then
        return 100, 0, 0
    end
    return (freeSlots / totalSlots) * 100, freeSlots, totalSlots
end

-- 설정 비율(%)에 해당하는 기준 칸 수 계산 (소수점 버림)
local function GetThresholdSlots(thresholdPercent, totalSlots)
    return math.floor((totalSlots * thresholdPercent) / 100)
end

local function DoSortBags()
    if InCombatLockdown() or isAutoSorting then return false end

    isAutoSorting = true
    needsBagSort = false -- 정렬 실행 시 변화 감지 플래그 초기화

    if C_Container and C_Container.SortBags then
        C_Container.SortBags()
    elseif SortBags then
        SortBags()
    else
        print("|cffff0000[zzzMyAddon]|r 가방 정리 함수를 찾을 수 없습니다.")
        isAutoSorting = false
        return false
    end

    -- 정렬 패킷 및 BAG_UPDATE_DELAYED 이벤트가 지나갈 때까지 0.6초간 보호
    C_Timer.After(0.6, function()
        isAutoSorting = false
    end)
    return true
end
ns.DoSortBags = DoSortBags

-- /가방정리 또는 /sortbags 명령어 처리
SLASH_MYSORTBAGS1 = "/sortbags"
SLASH_MYSORTBAGS2 = "/가방정리"
SlashCmdList["MYSORTBAGS"] = function(input)
    zzzMyAddonDB = zzzMyAddonDB or {}
    input = strtrim(input or "")
    local lowerInput = input:lower()

    local curRatio, curFree, totalSlots = GetNormalBagStats()

    -- 1. 인자 없이 /가방정리 만 입력 시: 즉시 수동 가방 정리 실행 + 완료 및 커맨드 안내 출력
    if input == "" then
        if InCombatLockdown() then
            print("|cffff5555[zzzMyAddon]|r 전투 중에는 가방을 정리할 수 없습니다.")
            return
        end

        if DoSortBags() then
            local threshold = GetSortThreshold()
            local statusText
            if threshold < 0 then
                statusText = "|cffff5555꺼짐|r"
            else
                local targetSlots = GetThresholdSlots(threshold, totalSlots)
                statusText = string.format("|cffffcc00%d%%, %d칸 이하|r", threshold, targetSlots)
            end
            ns.Print("가방을 정리했습니다. (현재 자동 정리 기준: " .. statusText .. ")")
            print("  |cffaaaaaa옵션: /가방정리 [0~100] (기준 비율%) | /가방정리 켜기 | /가방정리 끄기 | /가방정리 상태|r")
        end
        return
    end

    -- 2. 상태 확인 (/가방정리 상태 또는 /가방정리 확인)
    if lowerInput == "상태" or lowerInput == "확인" or lowerInput == "info" or lowerInput == "status" then
        local threshold = GetSortThreshold()
        if threshold < 0 then
            ns.Print(string.format("자동 가방 정리: |cffff5555꺼짐|r (현재 빈 칸: %d/%d칸, %.1f%%)", curFree, totalSlots, curRatio))
        else
            local targetSlots = GetThresholdSlots(threshold, totalSlots)
            ns.Print(string.format("자동 가방 정리 기준: 빈 칸 |cffffcc00%d%%, %d칸 이하|r (현재 빈 칸: %d/%d칸, %.1f%%)", threshold, targetSlots, curFree, totalSlots, curRatio))
        end
        return
    end

    -- 3. 자동 정리 끄기 (/가방정리 끄기 또는 /가방정리 off)
    if lowerInput == "끄기" or lowerInput == "off" then
        local current = GetSortThreshold()
        if current >= 0 then
            zzzMyAddonDB.lastBagSortThreshold = current
        end
        zzzMyAddonDB.bagSortThreshold = -1
        ns.Print("가방 열 때 자동 정리가 |cffff5555비활성화|r되었습니다. (수동 /가방정리 는 계속 가능)")
        return
    end

    -- 4. 자동 정리 켜기 (/가방정리 켜기 또는 /가방정리 on)
    if lowerInput == "켜기" or lowerInput == "on" then
        local restore = (type(zzzMyAddonDB.lastBagSortThreshold) == "number" and zzzMyAddonDB.lastBagSortThreshold >= 0)
            and zzzMyAddonDB.lastBagSortThreshold
            or DEFAULT_BAG_SORT_THRESHOLD
        zzzMyAddonDB.bagSortThreshold = restore
        needsBagSort = true
        local targetSlots = GetThresholdSlots(restore, totalSlots)
        ns.Print(string.format("가방 열 때 자동 정리가 |cff00ff00활성화|r되었습니다. (기준: 빈 칸 |cffffcc00%d%%, %d칸 이하|r)", restore, targetSlots))
        return
    end

    -- 5. 숫자 입력 시 비율 변경 (/가방정리 20 -> 빈 칸 20% 이하일 때 자동 정리)
    local cleanInput = input:gsub("%%", ""):match("^%s*(.-)%s*$")
    local num = tonumber(cleanInput)
    if num and num >= 0 and num <= 100 then
        local val = math.floor(num)
        zzzMyAddonDB.bagSortThreshold = val
        zzzMyAddonDB.lastBagSortThreshold = val
        needsBagSort = true
        local targetSlots = GetThresholdSlots(val, totalSlots)
        ns.Print(string.format("자동 가방 정리 기준이 빈 칸 |cffffcc00%d%%, %d칸 이하|r로 설정되었습니다.", val, targetSlots))
        return
    end

    -- 6. 잘못된 입력 시 사용법 안내
    ns.Print("가방 정리 사용법")
    print("  /가방정리 - 즉시 수동 가방 정리")
    print("  /가방정리 [0~100] - 빈 칸 비율(%) 이하일 때 자동 정리 (예: /가방정리 15)")
    print("  /가방정리 켜기 / 끄기 - 열 때 자동 정리 기능 켜기 또는 끄기")
    print("  /가방정리 상태 - 현재 설정 비율 및 남은 빈 칸 수 확인")
end

-- 비전투 중 가방을 열 때 자동 정리 트리거
local function TriggerAutoSortOnOpen(forceCheck)
    if InCombatLockdown() or isAutoSorting then return end
    if not forceCheck and not needsBagSort then return end

    local threshold = GetSortThreshold()
    if threshold < 0 then return end

    -- 재료 가방 및 특수 가방을 제외한 순수 일반 가방(0~4번) 기준으로만 계산
    local freePercent, _, totalSlots = GetNormalBagStats()
    if totalSlots > 0 and freePercent <= threshold then
        DoSortBags()
    end
end

ns.TriggerAutoSortOnOpen = TriggerAutoSortOnOpen

if ToggleAllBags then
    hooksecurefunc("ToggleAllBags", TriggerAutoSortOnOpen)
end
if OpenAllBags then
    hooksecurefunc("OpenAllBags", TriggerAutoSortOnOpen)
end
if ToggleBag then
    hooksecurefunc("ToggleBag", function(bagID)
        if bagID and bagID >= 0 and bagID <= 4 then
            TriggerAutoSortOnOpen()
        end
    end)
end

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

-- 빠른 리로드 명령어 (/리로드, /ㄹㄹㄷ)
SLASH_MYRELOADUI1 = "/리로드"
SLASH_MYRELOADUI2 = "/ㄹㄹㄷ"
SlashCmdList["MYRELOADUI"] = function()
    if ns.IsCombatBlocked() then return end
    ReloadUI()
end


-- =========================================================================
-- 스킬 ID 및 이름 확인 (/스킬확인, /스킬id)
-- =========================================================================
local function ShowSpellHelp(err)
    if err then ns.Print("|cffff5555" .. err .. "|r") end
    ns.Print("사용법: /스킬확인 [이름] | 마우스오버 후 /스킬확인 | /스킬확인 슬롯")
end

local function DumpPadSlots()
    local db = zzzMyAddonExtraDB
    local pages = ns.GetActiveExtraPages and ns.GetActiveExtraPages()
    if type(pages) ~= "table" then ns.Print("슬롯 데이터 없음"); return end
    local defaultKeys = ns.DEFAULT_KEYS or {}
    local spec = (GetActiveTalentGroup and GetActiveTalentGroup() == 2) and 2 or 1
    local LABELS = { "기본", "LT", "RT", "LT+RT", "LB", "RB", "LB+RB" }
    ns.Print(string.format("[%d번 특성] 등록된 백버튼 슬롯 목록", spec))
    for _, p in ipairs(ns.VALID_PAGES or {}) do
        local out = {}
        for s = 1, 4 do
            local d = pages[p] and pages[p][s]
            if d and d.type and d.id then
                local keyName = (db.keys and db.keys[s]) or defaultKeys[s] or tostring(s)
                out[#out + 1] = keyName .. ":" .. (d.name or d.id) .. "(" .. d.id .. ")"
            end
        end
        if #out > 0 then
            local bar, combo = math.floor(p / 100), p % 100
            print(string.format("%d번 바 - %d페이지(%s) -> %s", bar, p, LABELS[combo] or "", table.concat(out, ", ")))
        end
    end
end


SLASH_ZZZSPELLCHECK1 = "/스킬확인"
SlashCmdList["ZZZSPELLCHECK"] = function(arg)
    arg = strtrim(arg or "")
    if arg == "슬롯" then DumpPadSlots(); return end
    if arg ~= "" then
        local info = C_Spell and C_Spell.GetSpellInfo and C_Spell.GetSpellInfo(arg)
        if info and info.spellID then ns.Print(info.name .. " ID: " .. info.spellID); return end
        ShowSpellHelp("스킬을 찾을 수 없습니다: " .. arg); return
    end
    local cType, id1, _, id3, id4 = GetCursorInfo()
    if cType == "spell" then ns.Print("집은 스킬 ID: " .. (id3 or id4 or id1)); return end
    local name, id = GameTooltip and GameTooltip:IsShown() and GameTooltip.GetSpell and GameTooltip:GetSpell()
    if id then ns.Print(tostring(name) .. " ID: " .. id); return end
    ShowSpellHelp("감지된 스킬이 없습니다.")
end


-- =========================================================================
-- Lua 오류창 표시/숨김 (/오류창 on / off)
-- =========================================================================
SLASH_ZZZLUAERROR1 = "/오류창"
SLASH_ZZZLUAERROR2 = "/luaerror"
SlashCmdList["ZZZLUAERROR"] = function(msg)
    if ns.IsCombatBlocked and ns.IsCombatBlocked() then return end
    msg = strtrim(string.lower(msg or ""))

    local nextVal
    if msg == "on" or msg == "true" or msg == "1" or msg == "켜기" then
        nextVal = "1"
    elseif msg == "off" or msg == "false" or msg == "0" or msg == "끄기" then
        nextVal = "0"
    elseif msg == "" then
        local cur = GetCVar("scriptErrors")
        nextVal = (cur == "1") and "0" or "1"
    else
        ns.Print("사용법: |cffffff00/오류창|r (전환) 또는 |cffffff00/오류창 on(켜기)|r / |cffffff00/오류창 off(끄기)|r")
        return
    end

    SetCVar("scriptErrors", nextVal)
    if nextVal == "1" then
        ns.Print("Lua 오류창 표시가 |cff00ff00활성화(ON)|r되었습니다.")
    else
        ns.Print("Lua 오류창 표시가 |cffff5555비활성화(OFF)|r되었습니다.")
    end
end

-- 한영 오타 UI 열기 단축 명령어 (/ㅡ, /ㄹ, /ㅂ)
SLASH_ZZZMACROOPEN1 = "/ㅡ"
SlashCmdList["ZZZMACROOPEN"] = function()
    if ns.IsCombatBlocked and ns.IsCombatBlocked() then return end
    ShowMacroFrame()
end

SLASH_ZZZFRIENDOPEN1 = "/ㄹ"
SlashCmdList["ZZZFRIENDOPEN"] = function()
    if ns.IsCombatBlocked and ns.IsCombatBlocked() then return end
    ToggleFriendsFrame(1)
end

SLASH_ZZZQUESTOPEN1 = "/ㅂ"
SlashCmdList["ZZZQUESTOPEN"] = function()
    if ns.IsCombatBlocked and ns.IsCombatBlocked() then return end
    ToggleQuestLog()
end

-- =========================================================================
-- 빠른 파티 탈퇴 및 솔로 인던 탈출 (/파탈)
-- =========================================================================
local isSoloLeaving = false

SLASH_ZZZLEAVEPARTY1 = "/파탈"
SlashCmdList["ZZZLEAVEPARTY"] = function()
    if ns.IsCombatBlocked and ns.IsCombatBlocked() then return end

    local P = C_PartyInfo
    local n = GetNumGroupMembers()

    -- 1. 이미 파티 상태라면 즉시 탈퇴
    if n > 0 then
        if P and P.LeaveParty then
            P.LeaveParty()
        elseif LeaveParty then
            LeaveParty()
        end
        ns.Print("파티에서 탈퇴했습니다.")
        return
    end

    -- 2. 솔로 상태라면 부캐("우편 창고지기") 초대 후 파티 성립 즉시 자동 탈퇴
    if isSoloLeaving then
        ns.Print("|cffffcc00이미 인던 탈출 시퀀스가 진행 중입니다.|r")
        return
    end

    isSoloLeaving = true
    ns.Print("솔로 인던 탈출을 위해 임시 파티를 생성합니다...")

    if P and P.InviteUnit then
        P.InviteUnit("우편 창고지기")
    elseif InviteUnit then
        InviteUnit("우편 창고지기")
    end

    local attempts = 0
    C_Timer.NewTicker(0.2, function(t)
        attempts = attempts + 1
        if GetNumGroupMembers() > 0 then
            t:Cancel()
            C_Timer.After(0.3, function()
                if P and P.LeaveParty then
                    P.LeaveParty()
                elseif LeaveParty then
                    LeaveParty()
                end
                isSoloLeaving = false
                ns.Print("임시 파티 탈퇴 완료 (인던 밖으로 이동됩니다).")
            end)
        elseif attempts >= 50 then
            t:Cancel()
            isSoloLeaving = false
            ns.Print("|cffff5555임시 파티 생성 시간이 초과되었습니다.|r")
        end
    end, 50)
end

-- 전투 중 애드온 슬래시 명령어 입력 시 블리자드 보안 파서(Taint) 경고 방지
local BLOCKED_PREFIXES = {
    "/키워드", "/kw", "/가방정리", "/sortbags", "/리로드", "/ㄹㄹㄷ",
    "/오류창", "/luaerror", "/pad", "/패드", "/좌표", "/pin",
    "/메모", "/memo", "/우편", "/패드가방", "/기본가방", "/파탈",
    "/ㅡ", "/ㄹ", "/ㅂ", "/스킬확인"
}

for i = 1, NUM_CHAT_WINDOWS do
    local editBox = _G["ChatFrame" .. i .. "EditBox"]
    if editBox then
        editBox:HookScript("OnKeyDown", function(self, key)
            if not InCombatLockdown() then return end
            if key ~= "ENTER" and key ~= "NUMPADENTER" then return end

            local text = strtrim(self:GetText() or "")
            local cmd = text:match("^(%S+)")
            if not cmd then return end
            cmd = cmd:lower()

            for _, prefix in ipairs(BLOCKED_PREFIXES) do
                if cmd == prefix then
                    self:SetText("")
                    if UIErrorsFrame then
                        UIErrorsFrame:AddMessage("전투 중에는 해당 명령어를 사용할 수 없습니다.", 1.0, 0.2, 0.2, 1.0)
                    end
                    PlaySound(847, "SFX") -- 거슬리지 않는 짧은 UI 경고음 (igQuestFailed)
                    return
                end
            end
        end)
    end
end

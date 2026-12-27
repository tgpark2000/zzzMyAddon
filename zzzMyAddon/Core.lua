local addonName, ns = ...
zzzMyAddonNS = ns

zzzSavedErrors = zzzSavedErrors or {}

-- 공통 메시지 출력 함수
function ns.Print(msg)
    print("|cff00ff00[zzzMyAddon]|r " .. tostring(msg))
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

    print(string.format("|cffff3333[오류]|r %s: %s (%s)", eventName, tostring(targetAddon), tostring(targetFunc)))
    local trace = debugstack(2, 15, 0)
    if trace and trace ~= "" then
        print("|cffffaa00[추적]|r " .. trace:gsub("\n", " -> "))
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
    print(string.format("|cffff3333[Lua 오류]|r %s |cff00ccff|Hzzzerr:open|h[상세보기]|h|r", shortErr))
end

-- 채팅창 [상세보기] 클릭 시 기본 오류창 열기
hooksecurefunc("SetItemRef", function(link)
    if link == "zzzerr:open" and ScriptErrorsFrame then
        ScriptErrorsFrame:Show()
    end
end)

-- 블리자드 오류 핸들러 통합 연결
local origErrorHandler = geterrorhandler()
seterrorhandler(function(errMsg)
    SaveAndNotifyLuaError(errMsg)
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
        ns.Print("저장된 오류 기록을 모두 비웠습니다.")
        return
    end

    if not zzzSavedErrors or #zzzSavedErrors == 0 then
        ns.Print("저장된 오류 기록이 없습니다.")
        return
    end

    local idx = tonumber(msg) or 1
    local target = zzzSavedErrors[idx]
    if not target then
        ns.Print("|cffff5555해당 번호의 기록이 없습니다. (현재 " .. #zzzSavedErrors .. "개 저장됨)|r")
        return
    end

    print(string.format("|cffff5555=== [저장된 오류 #%d / 총 %d개] (%s) ===|r", idx, #zzzSavedErrors, target.time))
    print("|cffffcc00메시지:|r " .. target.msg)
    print("|cffaaaaaa상세 스택:\n" .. target.stack .. "|r")
end

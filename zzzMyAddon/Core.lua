local addonName, ns = ...
zzzMyAddonNS = ns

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

-- Lua 오류 발생 시 팝업 숨김 및 채팅창 알림 출력 (클릭 시 오류창 오픈)
local lastErrorMsg = ""
local lastErrorTime = 0

local function NotifyLuaErrorToChat(errMsg)
    local now = GetTime()
    local msgStr = tostring(errMsg or "알 수 없는 오류")

    -- 동일한 오류가 연속으로 발생해도 5초 동안 채팅창 도배 방지
    if msgStr == lastErrorMsg and (now - lastErrorTime) < 5 then
        return
    end
    lastErrorMsg = msgStr
    lastErrorTime = now

    -- 파일명과 줄 번호만 짧게 추출
    local shortErr = msgStr:match("([^\\/]+%.lua:%d+:[^\n]+)") or msgStr:sub(1, 80)
    print(string.format("|cffff3333[Lua 오류]|r %s |cff00ccff|Hzzzerr:open|h[상세보기]|h|r", shortErr))
end

-- 채팅창 [상세보기] 클릭 시 기본 오류창 열기
hooksecurefunc("SetItemRef", function(link)
    if link == "zzzerr:open" and ScriptErrorsFrame then
        ScriptErrorsFrame:Show()
    end
end)

-- 블리자드 오류 핸들러에 알림 연결 (scriptErrors가 꺼져 있을 때만 팝업 숨김)
local origErrorHandler = geterrorhandler()
seterrorhandler(function(errMsg)
    NotifyLuaErrorToChat(errMsg)
    if origErrorHandler then
        origErrorHandler(errMsg)
    end
    if GetCVar("scriptErrors") ~= "1" then
        if not InCombatLockdown() and ScriptErrorsFrame and ScriptErrorsFrame:IsShown() then
            ScriptErrorsFrame:Hide()
        end
    end
end)

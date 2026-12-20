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
taintFrame:SetScript("OnEvent", function(_, eventName, targetAddon, targetFunc)
    print(string.format("|cffff3333[오류]|r %s: %s (%s)", eventName, tostring(targetAddon), tostring(targetFunc)))
    local trace = debugstack(2, 6, 0)
    if trace and trace ~= "" then
        print("|cffffaa00[추적]|r " .. trace:gsub("\n", " -> "))
    end
end)


local BLOCKED_PREFIXES = {
    "/키워드", "/kw", "/가방정리", "/sortbags", "/리로드", "/ㄹㄹㄷ",
    "/오류창", "/luaerror", "/pad", "/패드", "/좌표", "/pin", "/way",
    "/메모", "/memo", "/우편", "/파탈", "/ㅡ", "/ㄹ", "/ㅂ", "/스킬확인",
    "/도움말", "/명령어", "/zzzhelp",
    "/당근", "/carrot", "/장비세트"
}

for i = 1, NUM_CHAT_WINDOWS do
    local editBox = _G["ChatFrame" .. i .. "EditBox"]
    if editBox then
        editBox:HookScript("OnKeyDown", function(self, key)
            if not InCombatLockdown() or (key ~= "ENTER" and key ~= "NUMPADENTER") then return end
            local cmd = (strtrim(self:GetText() or ""):match("^(%S+)") or ""):lower()
            for _, prefix in ipairs(BLOCKED_PREFIXES) do
                if cmd == prefix then
                    self:SetText("")
                    if UIErrorsFrame then UIErrorsFrame:AddMessage("전투 중에는 해당 명령어를 사용할 수 없습니다.", 1.0, 0.85, 0.1, 1.0) end
                    PlaySound(847, "SFX")
                    return
                end
            end
        end)
    end
end

local addonName = ...
local ns = zzzMyAddonNS

SLASH_MYRELOADUI1 = "/리로드"
SLASH_MYRELOADUI2 = "/ㄹㄹㄷ"
SlashCmdList["MYRELOADUI"] = function()
    if ns.IsCombatBlocked() then return end
    ReloadUI()
end

SLASH_ZZZLUAERROR1 = "/오류창"
SLASH_ZZZLUAERROR2 = "/luaerror"
SlashCmdList["ZZZLUAERROR"] = function(msg)
    if ns.IsCombatBlocked() then return end
    msg = strtrim(string.lower(msg or ""))
    local nextVal = (msg == "on" or msg == "1" or msg == "켜기") and "1"
        or (msg == "off" or msg == "0" or msg == "끄기") and "0"
        or (msg == "" and (GetCVar("scriptErrors") == "1" and "0" or "1"))
    if not nextVal then ns.Print("사용법: /오류창 [켜기|끄기]"); return end
    SetCVar("scriptErrors", nextVal)
    ns.Print("Lua 오류창: " .. (nextVal == "1" and "|cff00ff00켜짐|r" or "|cffff5555꺼짐|r"))
end

local function DumpPadSlots()
    local db, pages = zzzMyAddonExtraDB, ns.GetActiveExtraPages and ns.GetActiveExtraPages()
    if type(pages) ~= "table" then ns.Print("슬롯 데이터 없음"); return end
    local spec = (GetActiveTalentGroup and GetActiveTalentGroup() == 2) and 2 or 1
    local LABELS = { "기본", "LT", "RT", "LT+RT", "LB", "RB", "LB+RB" }
    ns.Print(string.format("[%d번 특성] 등록된 백버튼 슬롯 목록", spec))
    for _, p in ipairs(ns.VALID_PAGES or {}) do
        local out = {}
        for s = 1, 4 do
            local d = pages[p] and pages[p][s]
            if d and d.type and d.id then
                local k = (db.keys and db.keys[s]) or (ns.DEFAULT_KEYS and ns.DEFAULT_KEYS[s]) or tostring(s)
                out[#out + 1] = k .. ":" .. (d.name or d.id) .. "(" .. d.id .. ")"
            end
        end
        if #out > 0 then
            print(string.format("%d번 바 - %d페이지(%s) -> %s", math.floor(p / 100), p, LABELS[p % 100] or "", table.concat(out, ", ")))
        end
    end
end

SLASH_ZZZSPELLCHECK1 = "/스킬확인"
SlashCmdList["ZZZSPELLCHECK"] = function(arg)
    if ns.IsCombatBlocked() then return end
    arg = strtrim(arg or "")
    if arg == "슬롯" then DumpPadSlots(); return end
    if arg ~= "" then
        local info = C_Spell and C_Spell.GetSpellInfo and C_Spell.GetSpellInfo(arg)
        if info and info.spellID then ns.Print(info.name .. " ID: " .. info.spellID); return end
        ns.Print("|cffff5555스킬을 찾을 수 없습니다: " .. arg .. "|r"); return
    end
    local cType, id1, _, id3, id4 = GetCursorInfo()
    if cType == "spell" then ns.Print("집은 스킬 ID: " .. (id3 or id4 or id1)); return end
    local name, id = GameTooltip and GameTooltip:IsShown() and GameTooltip.GetSpell and GameTooltip:GetSpell()
    if id then ns.Print(tostring(name) .. " ID: " .. id); return end
    ns.Print("사용법: /스킬확인 [이름] | 마우스오버 후 /스킬확인 | /스킬확인 슬롯")
end

SLASH_ZZZMACROOPEN1 = "/ㅡ"
SlashCmdList["ZZZMACROOPEN"] = function() if not ns.IsCombatBlocked() then ShowMacroFrame() end end
SLASH_ZZZFRIENDOPEN1 = "/ㄹ"
SlashCmdList["ZZZFRIENDOPEN"] = function() if not ns.IsCombatBlocked() then ToggleFriendsFrame(1) end end
SLASH_ZZZQUESTOPEN1 = "/ㅂ"
SlashCmdList["ZZZQUESTOPEN"] = function() if not ns.IsCombatBlocked() then ToggleQuestLog() end end

local isSoloLeaving = false
SLASH_ZZZLEAVEPARTY1 = "/파탈"
SlashCmdList["ZZZLEAVEPARTY"] = function()
    if ns.IsCombatBlocked() then return end
    local P = C_PartyInfo
    if GetNumGroupMembers() > 0 then
        if P and P.LeaveParty then P.LeaveParty() elseif LeaveParty then LeaveParty() end
        ns.Print("파티에서 탈퇴했습니다.")
        return
    end
    if isSoloLeaving then ns.Print("|cffffcc00이미 인던 탈출 시퀀스가 진행 중입니다.|r"); return end
    isSoloLeaving = true
    ns.Print("솔로 인던 탈출을 위해 임시 파티를 생성합니다...")
    if P and P.InviteUnit then P.InviteUnit("우편 창고지기") elseif InviteUnit then InviteUnit("우편 창고지기") end
    local tries = 0
    C_Timer.NewTicker(0.2, function(t)
        tries = tries + 1
        if GetNumGroupMembers() > 0 then
            t:Cancel()
            C_Timer.After(0.3, function()
                if P and P.LeaveParty then P.LeaveParty() elseif LeaveParty then LeaveParty() end
                isSoloLeaving = false
                ns.Print("임시 파티 탈퇴 완료 (인던 밖으로 이동됩니다).")
            end)
        elseif tries >= 50 then t:Cancel(); isSoloLeaving = false; ns.Print("|cffff5555임시 파티 생성 시간이 초과되었습니다.|r") end
    end, 50)
end

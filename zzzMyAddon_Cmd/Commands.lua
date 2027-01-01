local addonName = ...
local ns = zzzMyAddonNS

local function PrintLocal(msg)
    if ns then
        ns.Print("|cffffd100[커맨드]|r " .. msg)
    else
        DEFAULT_CHAT_FRAME:AddMessage("|cffffd100[커맨드]|r " .. msg)
    end
end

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

    if msg == "on" or msg == "1" or msg == "켜기" then
        SetCVar("scriptErrors", "1")
        PrintLocal("Lua 오류 자동 팝업: |cff00ff00켜짐|r")
        return
    elseif msg == "off" or msg == "0" or msg == "끄기" then
        SetCVar("scriptErrors", "0")
        if ScriptErrorsFrame then ScriptErrorsFrame:Hide() end
        PrintLocal("Lua 오류 자동 팝업: |cffff5555꺼짐|r")
        return
    end

    if BugSack and BugSack.OpenSack then
        BugSack:OpenSack()
    elseif ScriptErrorsFrame then
        ScriptErrorsFrame:Show()
    else
        PrintLocal("표시할 수 있는 오류창 프레임이 없습니다.")
    end
end


local function DumpPadSlots()
    local db, pages = zzzMyAddonExtraDB, ns.GetActiveExtraPages and ns.GetActiveExtraPages()
    if type(pages) ~= "table" then PrintLocal("슬롯 데이터 없음"); return end
    local spec = (GetActiveTalentGroup and GetActiveTalentGroup() == 2) and 2 or 1
    local LABELS = { "기본", "LT", "RT", "LT+RT", "LB", "RB", "LB+RB" }
    PrintLocal(string.format("[%d번 특성] 등록된 백버튼 슬롯 목록", spec))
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
            PrintLocal(string.format("%d번 바 - %d페이지(%s) -> %s", math.floor(p / 100), p, LABELS[p % 100] or "", table.concat(out, ", ")))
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
        if info and info.spellID then PrintLocal(info.name .. " ID: " .. info.spellID); return end
        PrintLocal("|cffff5555스킬을 찾을 수 없습니다: " .. arg .. "|r"); return
    end
    local cType, id1, _, id3, id4 = GetCursorInfo()
    if cType == "spell" then PrintLocal("집은 스킬 ID: " .. (id3 or id4 or id1)); return end
    local name, id = GameTooltip and GameTooltip:IsShown() and GameTooltip.GetSpell and GameTooltip:GetSpell()
    if id then PrintLocal(tostring(name) .. " ID: " .. id); return end
    PrintLocal("사용법: /스킬확인 [이름] | 마우스오버 후 /스킬확인 | /스킬확인 슬롯")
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
        PrintLocal("파티에서 탈퇴했습니다.")
        return
    end
    if isSoloLeaving then PrintLocal("|cffffcc00이미 인던 탈출 시퀀스가 진행 중입니다.|r"); return end
    isSoloLeaving = true
    PrintLocal("솔로 인던 탈출을 위해 임시 파티를 생성합니다...")
    if P and P.InviteUnit then P.InviteUnit("우편 창고지기") elseif InviteUnit then InviteUnit("우편 창고지기") end
    local tries = 0
    C_Timer.NewTicker(0.2, function(t)
        tries = tries + 1
        if GetNumGroupMembers() > 0 then
            t:Cancel()
            C_Timer.After(0.3, function()
                if P and P.LeaveParty then P.LeaveParty() elseif LeaveParty then LeaveParty() end
                isSoloLeaving = false
                PrintLocal("임시 파티 탈퇴 완료 (인던 밖으로 이동됩니다).")
            end)
        elseif tries >= 50 then t:Cancel(); isSoloLeaving = false; PrintLocal("|cffff5555임시 파티 생성 시간이 초과되었습니다.|r") end
    end, 50)
end

local LOCKED_SETS = { ["zzz_평상시"] = true, ["zzz_사막탑승"] = true }
local function ResolveSet(key)
    local ids = C_EquipmentSet.GetEquipmentSetIDs() or {}
    local idx = tonumber(key)
    if idx and ids[idx] then
        local name = C_EquipmentSet.GetEquipmentSetInfo(ids[idx])
        return ids[idx], name
    end
    for _, id in ipairs(ids) do
        local name = C_EquipmentSet.GetEquipmentSetInfo(id)
        if name and name:lower() == key:lower() then return id, name end
    end
end

SLASH_ZZZEQSET1 = "/장비세트"
SlashCmdList["ZZZEQSET"] = function(raw)
    if ns.IsCombatBlocked() then return end
    local arg = strtrim(raw or "")
    local cmd, val = arg:match("^(%S+)%s*(.-)$")
    cmd = cmd and cmd:lower() or ""

    -- 1. 목록 출력 (/장비세트 또는 /장비세트 목록)
    if cmd == "" or cmd == "목록" or cmd == "list" then
        local ids = C_EquipmentSet.GetEquipmentSetIDs() or {}
        if #ids == 0 then PrintLocal("저장된 장비 세트가 없습니다."); return end
        PrintLocal("장비 세트 목록 (" .. #ids .. "개):")
        for idx, id in ipairs(ids) do
            local name, _, _, isEquipped, total, equipped, _, missing = C_EquipmentSet.GetEquipmentSetInfo(id)
            local tag = isEquipped and " |cff00ff00[장착 중]|r" or (missing > 0 and (" |cffff5555(누락 " .. missing .. "개)|r") or "")
            local color = LOCKED_SETS[name] and "|cffff4444" or "|cffffcc00"
            PrintLocal(string.format("  %d. %s%s|r (%d/%d부위)%s", idx, color, name, equipped, total, tag))
        end
        return
    end

    -- 2. 등록/갱신 (/장비세트 등록 [이름])
    if cmd == "등록" or cmd == "저장" or cmd == "add" or cmd == "save" then
        if val == "" then PrintLocal("사용법: /장비세트 등록 [세트이름]"); return end
        if LOCKED_SETS[val] then PrintLocal("|cffff5555[" .. val .. "] 세트는 자동 관리용이라 수동 등록할 수 없습니다.|r"); return end
        local id = C_EquipmentSet.GetEquipmentSetID(val)
        if not id then
            C_EquipmentSet.CreateEquipmentSet(val, 134400)
            id = C_EquipmentSet.GetEquipmentSetID(val)
        end
        if id then
            if C_EquipmentSet.ClearIgnoredSlotsForSave then C_EquipmentSet.ClearIgnoredSlotsForSave() end
            C_EquipmentSet.SaveEquipmentSet(id, 134400)
            PrintLocal("장비 세트 저장 완료: |cffffcc00" .. val .. "|r")
        end
        return
    end

    -- 3. 삭제 (/장비세트 삭제 [이름 또는 번호])
    if cmd == "삭제" or cmd == "제거" or cmd == "del" or cmd == "remove" then
        if val == "" then PrintLocal("사용법: /장비세트 삭제 [이름 또는 번호]"); return end
        local id, name = ResolveSet(val)
        if not id then PrintLocal("|cffff5555해당 장비 세트를 찾을 수 없습니다: " .. val .. "|r"); return end
        if LOCKED_SETS[name] then PrintLocal("|cffff5555[" .. name .. "] 세트는 자동 관리용이라 삭제할 수 없습니다.|r"); return end
        C_EquipmentSet.DeleteEquipmentSet(id)
        PrintLocal("장비 세트 삭제 완료: |cffff8800" .. name .. "|r")
        return
    end

    -- 4. 착용/교체 (/장비세트 [이름 또는 번호])
    local id, name = ResolveSet(arg)
    if id then
        C_EquipmentSet.UseEquipmentSet(id)
        PrintLocal("장비 세트 착용: |cff00ff00" .. name .. "|r")
    else
        PrintLocal("사용법: /장비세트 [이름/번호 | 등록 이름 | 삭제 이름(번호)]")
    end
end

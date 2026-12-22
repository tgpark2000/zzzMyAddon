local addonName = ...
local ns = zzzMyAddonNS or {}

local KEYS = {
	UP = { "NUMPAD8", "UP" },
	DOWN = { "NUMPAD2", "DOWN" },
	LEFT = { "NUMPAD4", "LEFT" },
	RIGHT = { "NUMPAD6", "RIGHT" },
}
local BORDER_SIZE = 3
local BORDER_COLOR = { 1.0, 0.85, 0.1, 1.0 }

-- 패드 모드 활성화 여부 판별 (zzzMyAddon 자체 함수 + 와우 기본 게임패드 활성 상태 동시 체크)
local function IsPadModeOn()
	if ns.IsGamepadActive and ns.IsGamepadActive() then
		return true
	end
	if C_GamePad and C_GamePad.IsEnabled and C_GamePad.IsEnabled() then
		return true
	end
	return false
end

local targetBtn = CreateFrame("Button", "zzzRaidCursorSetTarget", UIParent, "SecureActionButtonTemplate")
targetBtn:SetAttribute("type", "target")
targetBtn:RegisterForClicks("AnyDown", "AnyUp")

local header = CreateFrame("Frame", "zzzRaidCursorHeader", UIParent, "SecureHandlerBaseTemplate")
header:SetFrameRef("targetBtn", targetBtn)
header:SetAttribute("cursorIdx", 0)
header:SetAttribute("numUnits", 0)

-- 1. 초기화 부분: TOOLTIP 고정 제거 및 마우스 클릭 통과 설정
local cursorBox = CreateFrame("Frame", "zzzRaidCursorBox", UIParent)
cursorBox:EnableMouse(false)
cursorBox:Hide()

local edges = {}
for i = 1, 4 do
	edges[i] = cursorBox:CreateTexture(nil, "OVERLAY")
	edges[i]:SetColorTexture(unpack(BORDER_COLOR))
end

edges[1]:SetPoint("TOPLEFT", cursorBox, "TOPLEFT", 0, 0)
edges[1]:SetPoint("TOPRIGHT", cursorBox, "TOPRIGHT", 0, 0)
edges[1]:SetHeight(BORDER_SIZE)

edges[2]:SetPoint("BOTTOMLEFT", cursorBox, "BOTTOMLEFT", 0, 0)
edges[2]:SetPoint("BOTTOMRIGHT", cursorBox, "BOTTOMRIGHT", 0, 0)
edges[2]:SetHeight(BORDER_SIZE)

edges[3]:SetPoint("TOPLEFT", cursorBox, "TOPLEFT", 0, 0)
edges[3]:SetPoint("BOTTOMLEFT", cursorBox, "BOTTOMLEFT", 0, 0)
edges[3]:SetWidth(BORDER_SIZE)

edges[4]:SetPoint("TOPRIGHT", cursorBox, "TOPRIGHT", 0, 0)
edges[4]:SetPoint("BOTTOMRIGHT", cursorBox, "BOTTOMRIGHT", 0, 0)
edges[4]:SetWidth(BORDER_SIZE)

local activeFrames = {}
local seenFrames = {}

local function TryAddFrame(f)
	if f and not seenFrames[f] and f:IsShown() and f.unit and UnitExists(f.unit) then
		local l, b, w, h = f:GetRect()
		if l and b and w and h and w > 0 and h > 0 then
			seenFrames[f] = true
			activeFrames[#activeFrames + 1] = {
				frame = f,
				unit = f.unit,
				cx = l + (w * 0.5),
				cy = b + (h * 0.5),
			}
		end
	end
end

-- 1. 프레임 수집 보완 (그룹별 정렬 모드 대응)
local function CollectVisibleRaidFrames()
	wipe(activeFrames)
	wipe(seenFrames)

	for i = 1, 40 do
		TryAddFrame(_G["CompactRaidFrame" .. i])
	end
	for g = 1, 8 do
		for m = 1, 5 do
			TryAddFrame(_G["CompactRaidGroup" .. g .. "Member" .. m])
		end
	end
	for i = 1, 5 do
		TryAddFrame(_G["CompactPartyFrameMember" .. i])
	end

	table.sort(activeFrames, function(a, b)
		if math.abs(a.cy - b.cy) > 5 then
			return a.cy > b.cy
		end
		return a.cx < b.cx
	end)
end

local function FindBestNeighbor(cur, dir)
	local bestIdx, bestScore = nil, 999999999
	for idx, cand in ipairs(activeFrames) do
		if cand ~= cur then
			local dx = cand.cx - cur.cx
			local dy = cand.cy - cur.cy
			local valid, primary, cross = false, 0, 0
			if dir == "UP" and dy > 5 then
				valid, primary, cross = true, dy, math.abs(dx)
			elseif dir == "DOWN" and dy < -5 then
				valid, primary, cross = true, -dy, math.abs(dx)
			elseif dir == "LEFT" and dx < -5 then
				valid, primary, cross = true, -dx, math.abs(dy)
			elseif dir == "RIGHT" and dx > 5 then
				valid, primary, cross = true, dx, math.abs(dy)
			end
			if valid then
				local score = primary + (cross * 2.5)
				if score < bestScore then
					bestScore = score
					bestIdx = idx
				end
			end
		end
	end
	return bestIdx
end

-- 2. 커서 위치 업데이트 함수 수정: 대상 프레임의 계층(Strata)을 따라가도록 변경
local function UpdateCursorVisual(idx)
	local entry = activeFrames[idx]
	if entry and entry.frame and entry.frame:IsShown() then
		local f = entry.frame
		cursorBox:SetParent(f)
		cursorBox:SetFrameStrata(f:GetFrameStrata())
		cursorBox:SetFrameLevel(f:GetFrameLevel() + 5)
		cursorBox:ClearAllPoints()
		cursorBox:SetAllPoints(f)
		cursorBox:Show()
	else
		cursorBox:SetParent(UIParent)
		cursorBox:Hide()
	end
end

function header:OnCursorMoved(newIdx)
	UpdateCursorVisual(tonumber(newIdx) or 0)
end

local moveSnippet = [[
	local useDown = control:GetAttribute("useKeyDown")
	if useDown and not down then return end
	if not useDown and down then return end

	local num = control:GetAttribute("numUnits") or 0
	if num <= 0 then return end
	local cur = control:GetAttribute("cursorIdx") or 0
	local dir = self:GetAttribute("moveDir")
	local nextIdx = cur
	if cur < 1 or cur > num then
		nextIdx = 1
	else
		local mapped = control:GetAttribute("nav_" .. cur .. "_" .. dir)
		if mapped and mapped >= 1 and mapped <= num then
			nextIdx = mapped
		end
	end
	control:SetAttribute("cursorIdx", nextIdx)
	local u = control:GetAttribute("unit_" .. nextIdx)
	local btn = control:GetFrameRef("targetBtn")
	if btn and u then btn:SetAttribute("unit", u) end
	control:CallMethod("OnCursorMoved", nextIdx)
]]

for dir, _ in pairs(KEYS) do
	local b = CreateFrame("Button", "zzzRaidCursorMove_" .. dir, UIParent, "SecureActionButtonTemplate")
	b:RegisterForClicks("AnyDown", "AnyUp")
	b:SetAttribute("moveDir", dir)
	header:WrapScript(b, "OnClick", moveSnippet)
end

local keyOwner = CreateFrame("Frame", "zzzRaidCursorKeyOwner", UIParent)

local function RebuildRaidCursor()
	if InCombatLockdown() then return end
	ClearOverrideBindings(keyOwner)

	header:SetAttribute("useKeyDown", GetCVarBool("ActionButtonUseKeyDown"))

	-- 패드 모드가 켜져 있고 파티/공격대 중일 때만 활성화
	if not (IsPadModeOn() and IsInGroup()) then
		header:SetAttribute("numUnits", 0)
		header:SetAttribute("cursorIdx", 0)
		cursorBox:Hide()
		return
	end

	CollectVisibleRaidFrames()
	local count = #activeFrames
	header:SetAttribute("numUnits", count)
	if count == 0 then
		cursorBox:Hide()
		return
	end

	for idx, entry in ipairs(activeFrames) do
		header:SetAttribute("unit_" .. idx, entry.unit)
		for _, dir in ipairs({ "UP", "DOWN", "LEFT", "RIGHT" }) do
			local nb = FindBestNeighbor(entry, dir)
			header:SetAttribute("nav_" .. idx .. "_" .. dir, nb or 0)
		end
	end

	local curIdx = header:GetAttribute("cursorIdx") or 0
	if curIdx < 1 or curIdx > count then curIdx = 1 end
	header:SetAttribute("cursorIdx", curIdx)
	targetBtn:SetAttribute("unit", activeFrames[curIdx].unit)
	UpdateCursorVisual(curIdx)

	for dir, keyList in pairs(KEYS) do
		for _, key in ipairs(keyList) do
			SetOverrideBindingClick(keyOwner, true, key, "zzzRaidCursorMove_" .. dir, "LeftButton")
		end
	end
end

-- 외부(Core 등)에서 패드 모드 토글 시 즉시 호출할 수 있도록 노출
ns.RebuildRaidCursor = RebuildRaidCursor

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_ENTERING_WORLD")
ev:RegisterEvent("GROUP_ROSTER_UPDATE")
ev:RegisterEvent("PLAYER_REGEN_ENABLED")
ev:RegisterEvent("GAME_PAD_ACTIVE_CHANGED")
ev:RegisterEvent("CVAR_UPDATE")
ev:SetScript("OnEvent", function(_, event, arg1)
	if event == "CVAR_UPDATE" and arg1 ~= "ActionButtonUseKeyDown" and arg1 ~= "GamePadEnable" then
		return
	end
	C_Timer.After(0.3, RebuildRaidCursor)
end)

SLASH_ZZZRAIDCURSOR1 = "/rcupdate"
SlashCmdList["ZZZRAIDCURSOR"] = function()
	RebuildRaidCursor()
	print("|cffffd700[zzzRaidCursor]|r 패드모드: " .. tostring(IsPadModeOn()) .. " / 파티여부: " .. tostring(IsInGroup()) .. " / 프레임: " .. #activeFrames .. "개")
end


--[[
** 스킬 매크로 활용 예시 **

1. [기본형] 해제 / 보호막 / 단일 버프 (아군 타겟 우선 -> 커서 대상(적 타겟 복귀) -> 솔로 시 본인)
#showtooltip 하급 저주 해제
/cast [@target,help,nodead] 하급 저주 해제
/stopmacro [@target,help,nodead]
/click zzzRaidCursorSetTarget
/cast [@target,help,nodead] 하급 저주 해제
/targetlasttarget [help]
/stopmacro [group]
/cast [@player] 하급 저주 해제

2. [장거리 버프형] 신비한 지능 등 (커서 대상에게 버프만 걸고 적 타겟 유지)
#showtooltip 신비한 지능
/cast [@target,help,nodead] 신비한 지능
/stopmacro [@target,help,nodead]
/click zzzRaidCursorSetTarget
/cast [@target,help,nodead] 신비한 지능
/targetlasttarget [help]
/stopmacro [group]
/cast [@player] 신비한 지능

3. [마법사 전용: 마법 감지 / 마법 훔치기 겸용] 적이 있으면 적에게 쓰고, 아군 커서 상황이면 아군에게 시전
#showtooltip 마법 감지
/cast [@target,harm,nodead] 마법 감지
/stopmacro [@target,harm,nodead]
/click zzzRaidCursorSetTarget
/cast [@target,help,nodead] 하급 저주 해제
/targetlasttarget [help]

4. [마법사 파티 유틸: 주시 대상 양변 + 해제 통합형]
   (일반 누르기 = 커서 대상 저주 해제 / Shift(또는 설정한 조합키) = 주시 대상 변이)
#showtooltip [mod:shift] 변이; 하급 저주 해제
/cast [mod:shift,@focus,harm,nodead] 변이
/stopmacro [mod:shift]
/cast [@target,help,nodead] 하급 저주 해제
/stopmacro [@target,help,nodead]
/click zzzRaidCursorSetTarget
/cast [@target,help,nodead] 하급 저주 해제
/targetlasttarget [help]
/stopmacro [group]
/cast [@player] 하급 저주 해제

5. [추후 힐러 부캐용: 시전 취소 포함 긴급 치유] (시전 중인 스킬을 끊고 커서 대상에게 즉시 힐)
#showtooltip 신속한 치유
/stopcasting
/cast [@target,help,nodead] 신속한 치유
/stopmacro [@target,help,nodead]
/click zzzRaidCursorSetTarget
/cast [@target,help,nodead] 신속한 치유
/targetlasttarget [help]
/stopmacro [group]
/cast [@player] 신속한 치유
--]]
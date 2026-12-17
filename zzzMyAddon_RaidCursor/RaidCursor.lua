local addonName = ...
local ns = zzzMyAddonNS

local KEYS = { UP = "NUMPAD8", DOWN = "NUMPAD2", LEFT = "NUMPAD4", RIGHT = "NUMPAD6" }
local BORDER_SIZE = 3
local BORDER_COLOR = { 1.0, 0.85, 0.1, 1.0 }

local targetBtn = CreateFrame("Button", "zzzRaidCursorSetTarget", UIParent, "SecureActionButtonTemplate")
targetBtn:SetAttribute("type", "target")
targetBtn:RegisterForClicks("AnyDown", "AnyUp")

local header = CreateFrame("Frame", "zzzRaidCursorHeader", UIParent, "SecureHandlerBaseTemplate")
header:SetFrameRef("targetBtn", targetBtn)
header:SetAttribute("cursorIdx", 0)
header:SetAttribute("numUnits", 0)

local cursorBox = CreateFrame("Frame", "zzzRaidCursorBox", UIParent)
cursorBox:SetFrameStrata("HIGH")
cursorBox:SetFrameLevel(50)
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

local function CollectVisibleRaidFrames()
	wipe(activeFrames)
	for i = 1, 40 do
		local f = _G["CompactRaidFrame" .. i]
		if f and f:IsShown() and f.unit and UnitExists(f.unit) then
			local l, b, w, h = f:GetRect()
			if l and b and w and h and w > 0 and h > 0 then
				activeFrames[#activeFrames + 1] = {
					frame = f,
					unit = f.unit,
					cx = l + (w * 0.5),
					cy = b + (h * 0.5),
				}
			end
		end
	end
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

local function UpdateCursorVisual(idx)
	local entry = activeFrames[idx]
	if entry and entry.frame and entry.frame:IsShown() then
		cursorBox:ClearAllPoints()
		cursorBox:SetAllPoints(entry.frame)
		cursorBox:Show()
	else
		cursorBox:Hide()
	end
end

header:SetAttribute("OnCursorMoved", function(self, newIdx)
    UpdateCursorVisual(tonumber(newIdx) or 0)
end)

local moveSnippet = [[
	if not down then return end
	local num = self:GetAttribute("numUnits") or 0
	if num <= 0 then return end
	local cur = self:GetAttribute("cursorIdx") or 0
	local dir = self:GetAttribute("moveDir")
	local nextIdx = cur
	if cur < 1 or cur > num then
		nextIdx = 1
	else
		local mapped = self:GetAttribute("nav_" .. cur .. "_" .. dir)
		if mapped and mapped >= 1 and mapped <= num then
			nextIdx = mapped
		end
	end
	self:SetAttribute("cursorIdx", nextIdx)
	local u = self:GetAttribute("unit_" .. nextIdx)
	local btn = self:GetFrameRef("targetBtn")
	if btn and u then btn:SetAttribute("unit", u) end
	self:CallMethod("OnCursorMoved", nextIdx)
]]

for dir, key in pairs(KEYS) do
	local b = CreateFrame("Button", "zzzRaidCursorMove_" .. dir, UIParent, "SecureActionButtonTemplate")
	b:RegisterForClicks("AnyDown")
	b:SetAttribute("moveDir", dir)
	header:WrapScript(b, "OnClick", moveSnippet)
end

local keyOwner = CreateFrame("Frame", "zzzRaidCursorKeyOwner", UIParent)

local function RebuildRaidCursor()
	if InCombatLockdown() then return end
	ClearOverrideBindings(keyOwner)
	local padOn = ns.IsGamepadActive and ns.IsGamepadActive()
	if not (padOn and IsInGroup()) then
		header:SetAttribute("numUnits", 0)
		header:SetAttribute("cursorIdx", 0)
		cursorBox:Hide()
		return
	end
	CollectVisibleRaidFrames()
	local count = #activeFrames
	header:SetAttribute("numUnits", count)
	if count == 0 then cursorBox:Hide(); return end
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

	for dir, key in pairs(KEYS) do
		SetOverrideBindingClick(keyOwner, true, key, "zzzRaidCursorMove_" .. dir, "LeftButton")
	end
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_ENTERING_WORLD")
ev:RegisterEvent("GROUP_ROSTER_UPDATE")
ev:RegisterEvent("PLAYER_REGEN_ENABLED")
ev:SetScript("OnEvent", function()
	C_Timer.After(0.2, RebuildRaidCursor)
end)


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

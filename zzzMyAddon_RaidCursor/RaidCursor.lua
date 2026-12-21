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

local cursorBox = CreateFrame("Frame", "zzzRaidCursorBox", UIParent)
cursorBox:SetFrameStrata("TOOLTIP")
cursorBox:SetFrameLevel(100)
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

local function CollectVisibleRaidFrames()
	wipe(activeFrames)
	wipe(seenFrames)

	for i = 1, 40 do
		TryAddFrame(_G["CompactRaidFrame" .. i])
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
ev:RegisterEvent("RAID_ROSTER_UPDATE")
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

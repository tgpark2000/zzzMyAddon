local addonName = ...
local ns = zzzMyAddonNS or {}

local function PrintLocal(msg)
    if ns then
        ns.Print("|cffffd100[줌락]|r " .. msg)
    else
        DEFAULT_CHAT_FRAME:AddMessage("|cffffd100[줌락]|r " .. msg)
    end
end


-- 패드(LB+RB) 시야 확대·축소만 차단하고 키보드 줌은 허용
local zoomLocked = true

local origZoomIn = CameraZoomIn
local origZoomOut = CameraZoomOut

-- 현재 게임패드 어깨 버튼(LB: PADLSHOULDER, RB: PADRSHOULDER)이 눌려 있는지 확인
local function IsPadZoomModifierDown()
    if not IsKeyDown then return false end
    return IsKeyDown("PADLSHOULDER") and IsKeyDown("PADRSHOULDER")
end

CameraZoomIn = function(increment)
    if zoomLocked and IsPadZoomModifierDown() then
        return
    end
    origZoomIn(increment)
end

CameraZoomOut = function(increment)
    if zoomLocked and IsPadZoomModifierDown() then
        return
    end
    origZoomOut(increment)
end

-- 슬래시 명령어 (/줌락, /줌락 on, /줌락 off)
SLASH_ZOOMLOCK1 = "/줌락"
SlashCmdList["ZOOMLOCK"] = function(msg)
    local cmd = strtrim(msg or ""):lower()

    if cmd == "on" then
        zoomLocked = true
        PrintLocal("|cff00ff96[패드 줌락]|r 활성화됨 (LB+RB 줌 차단)")
    elseif cmd == "off" then
        zoomLocked = false
        PrintLocal("|cff00ff96[패드 줌락]|r 비활성화됨 (패드 줌 허용)")
    else
        local stateText = zoomLocked and "|cff00ff00활성화 (ON)|r" or "|cffff5555비활성화 (OFF)|r"
        PrintLocal("|cff00ff96[패드 줌락]|r 현재 상태:" .. stateText .. "- 변경: /줌락 on 또는 /줌락 off")
    end
end

local urlBox = CreateFrame("EditBox", "MyChatUrlCopyBox", UIParent, "InputBoxTemplate")
urlBox:SetSize(320, 28)
urlBox:SetPoint("CENTER")
urlBox:SetAutoFocus(true)
urlBox:Hide()
urlBox:SetScript("OnEscapePressed", function(self) self:Hide() end)
urlBox:SetScript("OnEnterPressed", function(self) self:Hide() end)

local function IsSafeString(val)
    if type(val) ~= "string" then return false end
    if issecretvalue and issecretvalue(val) then return false end
    if canaccessvalue and not canaccessvalue(val) then return false end
    return true
end

hooksecurefunc("SetItemRef", function(link)
    if not IsSafeString(link) then return end

    local url = link:match("^url:(.+)")
    if url then
        urlBox:SetText(url)
        urlBox:Show()
        urlBox:HighlightText()
    end
end)

-- 1. 기본 채널 표시 형식 축약
CHAT_GUILD_GET = "|Hchannel:GUILD|h[G]|h %s: "
CHAT_OFFICER_GET = "|Hchannel:OFFICER|h[O]|h %s: "
CHAT_PARTY_GET = "|Hchannel:PARTY|h[P]|h %s: "
CHAT_PARTY_LEADER_GET = "|Hchannel:PARTY|h[P]|h %s: "
CHAT_PARTY_GUIDE_GET = "|Hchannel:PARTY|h[P]|h %s: "
CHAT_RAID_GET = "|Hchannel:RAID|h[R]|h %s: "
CHAT_RAID_LEADER_GET = "|Hchannel:RAID|h[RL]|h %s: "
CHAT_RAID_WARNING_GET = "[RW] %s: "
CHAT_INSTANCE_CHAT_GET = "|Hchannel:INSTANCE_CHAT|h[I]|h %s: "
CHAT_INSTANCE_CHAT_LEADER_GET = "|Hchannel:INSTANCE_CHAT|h[IL]|h %s: "

-- ✅ 지운 자리에 아래 코드를 그대로 붙여넣으세요
local function AttachSafeHook(frame)
    if not frame or frame._scHooked then return end
    frame._scHooked = true

    local prevAdd = frame.AddMessage
    frame.AddMessage = function(self, rawText, ...)
        if IsSafeString(rawText) then
            rawText = rawText:gsub("|Hchannel:CHANNEL:(%d+)|h%[[^%]]+%]|h", "|Hchannel:CHANNEL:%1|h[%1]|h")
            rawText = rawText:gsub("(%f[%S]https?://[^%s|]+)", "|cff00ccff|Hurl:%1|h[%1]|h|r")
        end
        return prevAdd(self, rawText, ...)
    end
end

for idx = 1, (NUM_CHAT_WINDOWS or 10) do
    AttachSafeHook(_G["ChatFrame" .. idx])
end

hooksecurefunc("FCF_OpenTemporaryWindow", function()
    for idx = 1, (NUM_CHAT_WINDOWS or 10) do
        AttachSafeHook(_G["ChatFrame" .. idx])
    end
end)

-- 3. 채팅창 최대 줄 수, 마우스 휠 스크롤 및 사설채널명([7. 파티찾기 1] ->) 안전 치환
local function SetupChatFrame(cf, index)
    if not cf or index == 2 or cf.zzzChatConfigured then return end
    cf.zzzChatConfigured = true

    local maxLines = (index == 1) and 1000 or 2500
    cf:SetMaxLines(maxLines)

    cf:EnableMouseWheel(true)
    cf:SetScript("OnMouseWheel", function(self, delta)
        for _ = 1, 5 do
            if delta > 0 then
                self:ScrollUp()
            else
                self:ScrollDown()
            end
        end
    end)

    local origAddMessage = cf.AddMessage
    cf.AddMessage = function(self, text, r, g, b, id, addToStart, accessID, extraData)
        -- secret string일 때는 절대 손대지 않고 블리자드 원본 그대로 통과 (Taint/오류 원천 차단)
        if IsSafeString(text) then
            text = text:gsub("|Hchannel:([^|]+)|h%[(%d+)%.%s*[^%]]+%]|h", "|Hchannel:%1|h[%2]|h")
            text = text:gsub("^%[(%d+)%.%s*[^%]]+%]", "[%1]")
        end
        return origAddMessage(self, text, r, g, b, id, addToStart, accessID, extraData)
    end
end

for i = 1, NUM_CHAT_WINDOWS do
    SetupChatFrame(_G["ChatFrame" .. i], i)
end

-- 귓속말 전용 새 창(임시 탭)이 열릴 때도 2500줄 및 동일 기능 자동 적용
if FCF_OpenTemporaryWindow then
    hooksecurefunc("FCF_OpenTemporaryWindow", function()
        for i = 1, NUM_CHAT_WINDOWS do
            SetupChatFrame(_G["ChatFrame" .. i], i)
        end
    end)
end

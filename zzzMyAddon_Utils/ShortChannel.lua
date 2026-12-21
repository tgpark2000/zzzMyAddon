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

-- 2. URL 링크 변환 필터 (channelName은 원본 그대로 유지해 블리자드 채널 매칭 보호)
local function ChatUrlFilter(self, event, msg, author, languageName, channelName, target, flags, zoneChannelID, channelIndex, channelBaseName, unused, lineID, guid, bnSenderID, isMobile, isSubtitle, hideSenderInLetterbox, supressRaidIcons)
    if IsSafeString(msg) then
        msg = msg:gsub("(%f[%S]https?://[^%s|]+)", "|cff00ccff|Hurl:%1|h[%1]|h|r")
        msg = msg:gsub("(%f[%S]discord%.gg/[^%s|]+)", "|cff00ccff|Hurl:https://%1|h[%1]|h|r")
        msg = msg:gsub("(%f[%S]www%.[^%s|]+)", "|cff00ccff|Hurl:http://%1|h[%1]|h|r")
    end
    return false, msg, author, languageName, channelName, target, flags, zoneChannelID, channelIndex, channelBaseName, unused, lineID, guid, bnSenderID, isMobile, isSubtitle, hideSenderInLetterbox, supressRaidIcons
end

local CHAT_EVENTS = {
    "CHAT_MSG_SAY",
    "CHAT_MSG_YELL",
    "CHAT_MSG_GUILD",
    "CHAT_MSG_OFFICER",
    "CHAT_MSG_PARTY",
    "CHAT_MSG_PARTY_LEADER",
    "CHAT_MSG_RAID",
    "CHAT_MSG_RAID_LEADER",
    "CHAT_MSG_RAID_WARNING",
    "CHAT_MSG_INSTANCE_CHAT",
    "CHAT_MSG_INSTANCE_CHAT_LEADER",
    "CHAT_MSG_WHISPER",
    "CHAT_MSG_WHISPER_INFORM",
    "CHAT_MSG_BN_WHISPER",
    "CHAT_MSG_BN_WHISPER_INFORM",
    "CHAT_MSG_CHANNEL",
}

for _, event in ipairs(CHAT_EVENTS) do
    ChatFrame_AddMessageEventFilter(event, ChatUrlFilter)
end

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

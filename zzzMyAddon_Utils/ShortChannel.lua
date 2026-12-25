local hookedFrames = setmetatable({}, { __mode = "k" })
local urlBox = nil

local function IsSafeString(val)
    if type(val) ~= "string" then return false end
    if issecretvalue and issecretvalue(val) then return false end
    if canaccessvalue and not canaccessvalue(val) then return false end
    return true
end

-- URL 복사창은 실제로 URL을 클릭했을 때만 지연 생성 (평소 게임패드 바인딩 스택 간섭 차단)
local function ShowUrlCopyBox(url)
    if not urlBox then
        urlBox = CreateFrame("EditBox", "MyChatUrlCopyBox", UIParent, "InputBoxTemplate")
        urlBox:SetSize(320, 28)
        urlBox:SetPoint("CENTER")
        urlBox:SetFrameStrata("DIALOG")
        urlBox:SetAutoFocus(false)
        urlBox:SetScript("OnEscapePressed", function(self)
            self:ClearFocus()
            self:Hide()
        end)
        urlBox:SetScript("OnEnterPressed", function(self)
            self:ClearFocus()
            self:Hide()
        end)
    end
    urlBox:SetText(url)
    urlBox:Show()
    urlBox:SetFocus()
    urlBox:HighlightText()
end

hooksecurefunc("SetItemRef", function(link)
    if not IsSafeString(link) then return end
    local url = link:match("^url:(.+)")
    if url then
        ShowUrlCopyBox(url)
    end
end)

-- URL 링크 변환 (공식 필터 방식)
local chatEvents = {
    "CHAT_MSG_SAY", "CHAT_MSG_YELL", "CHAT_MSG_CHANNEL",
    "CHAT_MSG_GUILD", "CHAT_MSG_OFFICER",
    "CHAT_MSG_PARTY", "CHAT_MSG_PARTY_LEADER",
    "CHAT_MSG_RAID", "CHAT_MSG_RAID_LEADER", "CHAT_MSG_RAID_WARNING",
    "CHAT_MSG_INSTANCE_CHAT", "CHAT_MSG_INSTANCE_CHAT_LEADER",
    "CHAT_MSG_WHISPER", "CHAT_MSG_WHISPER_INFORM",
    "CHAT_MSG_BN_WHISPER", "CHAT_MSG_BN_WHISPER_INFORM",
}

local function UrlChatFilter(self, event, msg, ...)
    if IsSafeString(msg) and msg:find("https?://") then
        msg = msg:gsub("(%f[%S]https?://[^%s|]+)", "|cff00ccff|Hurl:%1|h[%1]|h|r")
        return false, msg, ...
    end
    return false
end

for _, ev in ipairs(chatEvents) do
    ChatFrame_AddMessageEventFilter(ev, UrlChatFilter)
end

-- 사설 채널 번호만 남기기 ([7. 파티찾기] ->)
if ChatFrame_ResolvePrefixedChannelName then
    local origResolve = ChatFrame_ResolvePrefixedChannelName
    ChatFrame_ResolvePrefixedChannelName = function(communityChannel)
        local name = origResolve(communityChannel)
        if IsSafeString(name) then
            local num = name:match("^(%d+)%.")
            if num then return num end
        end
        return name
    end
end

-- 채팅창 최대 줄 수 및 마우스 휠 스크롤
local function SetupChatFrame(cf, index)
    if not cf or index == 2 or hookedFrames[cf] then return end
    hookedFrames[cf] = true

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
end

for i = 1, (NUM_CHAT_WINDOWS or 10) do
    SetupChatFrame(_G["ChatFrame" .. i], i)
end

if FCF_OpenTemporaryWindow then
    hooksecurefunc("FCF_OpenTemporaryWindow", function()
        C_Timer.After(0, function()
            for i = 1, (NUM_CHAT_WINDOWS or 10) do
                SetupChatFrame(_G["ChatFrame" .. i], i)
            end
        end)
    end)
end

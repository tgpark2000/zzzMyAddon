local urlBox = CreateFrame("EditBox", "MyChatUrlCopyBox", UIParent, "InputBoxTemplate")
urlBox:SetSize(320, 28)
urlBox:SetPoint("CENTER")
urlBox:SetAutoFocus(true)
urlBox:Hide()
urlBox:SetScript("OnEscapePressed", function(self) self:Hide() end)
urlBox:SetScript("OnEnterPressed", function(self) self:Hide() end)

hooksecurefunc("SetItemRef", function(link)
    local url = link:match("^url:(.+)")
    if url then
        urlBox:SetText(url)
        urlBox:Show()
        urlBox:HighlightText()
    end
end)


local CHANNEL_MAP = {
    ["길드"] = "G",
    ["파티"] = "P",
    ["파티장"] = "P",
    ["공격대"] = "R",
    ["공격대장"] = "RL",
    ["공격대 경보"] = "RW",
}

local function ShortenChannelMessage(self, text, ...)
    if type(text) == "string" then
        -- 1. 숫자 채널 ([7. 파티찾기 1] ->)
        text = text:gsub("(|Hchannel:[^|]+|h)%[(%d+)%.%s*[^%]]+%](|h)", "%1[%2]%3")
        text = text:gsub("^%[(%d+)%.%s*[^%]]+%]", "[%1]")

        -- 2. 길드/파티/공격대 채널 ([길드] -> [G], [파티] -> [P], [공격대] -> [R])
        text = text:gsub("(|Hchannel:[^|]+|h)%[([^%]]+)%](|h)", function(prefix, name, suffix)
            return prefix .. "[" .. (CHANNEL_MAP[name] or name) .. "]" .. suffix
        end)
        text = text:gsub("^%[([^%]]+)%]", function(name)
            return "[" .. (CHANNEL_MAP[name] or name) .. "]"
        end)

        -- 3. URL 감지 후 클릭 가능한 링크로 변환 (discord.gg, http/https, www)
        text = text:gsub("(%f[%S]https?://[^%s|]+)", "|cff00ccff|Hurl:%1|h[%1]|h|r")
        text = text:gsub("(%f[%S]discord%.gg/[^%s|]+)", "|cff00ccff|Hurl:https://%1|h[%1]|h|r")
        text = text:gsub("(%f[%S]www%.[^%s|]+)", "|cff00ccff|Hurl:http://%1|h[%1]|h|r")
    end
    return self.OrigAddMessage(self, text, ...)
end

local function SetupChatFrame(cf, index)
    if not cf or index == 2 or cf.OrigAddMessage then return end

    -- 1번 탭(일반)은 1000줄, 나머지 탭(파티/귓속말 등)은 2500줄 적용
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

    cf.OrigAddMessage = cf.AddMessage
    cf.AddMessage = ShortenChannelMessage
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

local addonName, ns = ...

-- 블리자드 패드 SoftCursor:SetBounds 호출 시 inX/inY nil 오류 우회 패치
local function PatchGamepadSoftCursor()
    if not SoftCursorMixin or SoftCursorMixin._zzzPatched then return end
    SoftCursorMixin._zzzPatched = true

    local origSetBounds = SoftCursorMixin.SetBounds
    if origSetBounds then
        SoftCursorMixin.SetBounds = function(self, inX, inY, inWidth, inHeight, ...)
            if not inX or not inY then
                return
            end
            return origSetBounds(self, inX, inY, inWidth, inHeight, ...)
        end
    end
end

local patchFrame = CreateFrame("Frame")
patchFrame:RegisterEvent("ADDON_LOADED")
patchFrame:SetScript("OnEvent", function(self, _, loadedAddon)
    if loadedAddon == "Blizzard_GamepadSoftCursor" or SoftCursorMixin then
        PatchGamepadSoftCursor()
        if SoftCursorMixin and SoftCursorMixin._zzzPatched then
            self:UnregisterEvent("ADDON_LOADED")
        end
    end
end)

-- 이미 로드된 상태라면 즉시 적용
PatchGamepadSoftCursor()

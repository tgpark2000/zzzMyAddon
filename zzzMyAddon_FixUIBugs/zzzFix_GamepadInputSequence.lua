local addonName, ns = ...

-- 블리자드 패드 InputSequence 인덱스 초과(6번째 nil) 버그 우회 패치 (비전투 전용)
local function PatchGamepadInputSequence()
    if not InputSequenceMixin or InputSequenceMixin._zzzPatched then return end
    InputSequenceMixin._zzzPatched = true

    hooksecurefunc(InputSequenceMixin, "ProcessButton", function(self)
        -- 전투 중에는 기본 UI 오염(Taint) 방지를 위해 개입하지 않음
        if InCombatLockdown() then return end

        if self.sequenceButtons and self.currentSequenceIndex and self.currentSequenceIndex > #self.sequenceButtons then
            self.currentSequenceIndex = #self.sequenceButtons
            if self.onSequenceCompleted then
                self:onSequenceCompleted()
            end
        end
    end)
end

local patchFrame = CreateFrame("Frame")
patchFrame:RegisterEvent("ADDON_LOADED")
patchFrame:SetScript("OnEvent", function(self, _, loadedAddon)
    if loadedAddon == "Blizzard_GamepadSharedUtility" or InputSequenceMixin then
        PatchGamepadInputSequence()
        if InputSequenceMixin and InputSequenceMixin._zzzPatched then
            self:UnregisterEvent("ADDON_LOADED")
        end
    end
end)

-- 이미 로드된 상태라면 즉시 적용
PatchGamepadInputSequence()

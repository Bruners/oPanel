--[[-------------------------------------------------------------------------
  Copyright (c) 2006-2010, Trond A Ekseth, 2026 Lasse Brun
  All rights reserved.

  Redistribution and use in source and binary forms, with or without
  modification, are permitted provided that the following conditions are
  met:

      * Redistributions of source code must retain the above copyright
        notice, this list of conditions and the following disclaimer.
      * Redistributions in binary form must reproduce the above
        copyright notice, this list of conditions and the following
        disclaimer in the documentation and/or other materials provided
        with the distribution.
      * Neither the name of oPanel nor the names of its contributors
        may be used to endorse or promote products derived from this
        software without specific prior written permission.

  THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS
  "AS IS" AND ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT
  LIMITED TO, THE IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR
  A PARTICULAR PURPOSE ARE DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT
  OWNER OR CONTRIBUTORS BE LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL,
  SPECIAL, EXEMPLARY, OR CONSEQUENTIAL DAMAGES (INCLUDING, BUT NOT
  LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS OR SERVICES; LOSS OF USE,
  DATA, OR PROFITS; OR BUSINESS INTERRUPTION) HOWEVER CAUSED AND ON ANY
  THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY, OR TORT
  (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE
  OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.
---------------------------------------------------------------------------]]
local addonName, ns = ...

local cos = math.cos
local pi = math.pi
local min = math.min
local max = math.max

local function cosineInterpolation(y1, y2, mu)
	return y1 + (y2 - y1) * (1 - cos(pi * mu)) / 2
end

local function getDB()
	return ns.db or ns.DEFAULTS
end

local function getStyleVal(key)
	if ns.GetStyleValue then
		return ns.GetStyleValue(key)
	end
	return getDB()[key]
end

local isExpanded = false
local animElapsed = 0
local animStartHeight = ns.DEFAULTS.collapsedHeight
local animTargetHeight = ns.DEFAULTS.collapsedHeight
local animDuration = 0.35

local uiVisible = true
local pendingLayout = false
local pendingViewport = false
local pendingSecureSync = false
local worldFrameRefSet = false
local isApplyingLayout = false
local hooksInstalled = false
local smartNavMarked = false
local wasEditBoxOnTop = false
local forcedUndockedCombatLog = false
local forcedUndockedChatFrame4 = false
local hookedCombatLogQuickButtons = false
local hookedQuickButtonsUpdate = false
local wasHideBlizzardArtBar = false
local hookedBlizzardArtBar = false

local WEAK_KEYS = { __mode = "k" }
local function newWeakKeyTable()
	return setmetatable({}, WEAK_KEYS)
end

local wipeTable = wipe or function(t)
	for k in pairs(t) do
		t[k] = nil
	end
	return t
end

local hookedChromeRegions = newWeakKeyTable()
local hookedScrollWidgets = newWeakKeyTable()
local origEditBoxPoints = newWeakKeyTable()
local hookedEditBoxes = newWeakKeyTable()
local hookedArtRegions = newWeakKeyTable()

local redirectingCombatLogEditBox = false
local hookedCombatLogEditBox = false
local sharedSlotSelected = nil
local sharedSlotHidden = newWeakKeyTable()
local hookedSharedSlotFrames = newWeakKeyTable()
local isUpdatingSharedSlot = false
local oPanelLoaded = false
local combatLogLoaded = false

local applyViewport
local applyEditBoxPosition
local applyChatPositions
local applyCombatLogQuickButtons
local applyBlizzardArtBar
local syncSecureAttributes
local refreshSharedSlotTabAppearance

local function targetHeightForState(expanded)
	local db = getDB()
	if expanded then
		return max(db.collapsedHeight, db.expandedHeight)
	end
	return min(db.collapsedHeight, db.expandedHeight)
end

local function onAnimationUpdate(self, elapsed)
	if InCombatLockdown() then
		self:SetScript("OnUpdate", nil)
		pendingViewport = true
		return
	end
	animElapsed = animElapsed + (elapsed or 0)
	local mu = animDuration > 0 and min(1, animElapsed / animDuration) or 1
	self:SetHeight(cosineInterpolation(animStartHeight, animTargetHeight, mu))
	if getDB().resizeViewport and uiVisible and applyViewport then
		applyViewport()
	end
	if mu >= 1 then
		self:SetScript("OnUpdate", nil)
	end
end

local addon = CreateFrame("Button", "oPanel", UIParent, "BackdropTemplate, SecureHandlerDoubleClickTemplate")
addon:SetHeight(ns.DEFAULTS.collapsedHeight)
addon:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, -5)
addon:SetPoint("LEFT", UIParent, "LEFT", -25, 0)
addon:SetPoint("RIGHT", UIParent, "RIGHT", 25, 0)

addon:SetBackdrop({
	edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
	edgeSize = 16,
	tileEdge = true,
})
addon:SetBackdropBorderColor(0, 0, 0, 1)
addon:SetFrameStrata("BACKGROUND")

addon:RegisterForClicks("LeftButtonUp")

syncSecureAttributes = function()
	if InCombatLockdown() then
		pendingSecureSync = true
		return
	end

	if not worldFrameRefSet and WorldFrame and addon.SetFrameRef then
		local isForbidden = WorldFrame.IsForbidden and WorldFrame:IsForbidden()
		local hasForbiddenAspects = WorldFrame.HasAnyForbiddenAspects and WorldFrame:HasAnyForbiddenAspects()
		local hasAccessConstraints = WorldFrame.HasAccessConstraints and WorldFrame:HasAccessConstraints()
		if not isForbidden and not hasForbiddenAspects and not hasAccessConstraints then
			addon:SetFrameRef("world", WorldFrame)
			worldFrameRefSet = true
		end
	end

	local collapsedH = targetHeightForState(false)
	local expandedH = targetHeightForState(true)
	local uiScale = addon:GetEffectiveScale() or UIParent:GetEffectiveScale() or 1
	local wfScale = (WorldFrame and WorldFrame:GetEffectiveScale()) or 1
	local scaleRatio = uiScale / wfScale
	local collapsedWorld = max(0, collapsedH - 8) * scaleRatio
	local expandedWorld = max(0, expandedH - 8) * scaleRatio

	addon:SetAttribute("opanel-expanded", isExpanded and true or false)
	addon:SetAttribute("opanel-collapsed-h", collapsedH)
	addon:SetAttribute("opanel-expanded-h", expandedH)
	addon:SetAttribute("opanel-collapsed-world", collapsedWorld)
	addon:SetAttribute("opanel-expanded-world", expandedWorld)
	addon:SetAttribute("opanel-resize", (getDB().resizeViewport and uiVisible) and true or false)
end

function addon:SyncAfterSecureToggle(expanded)
	isExpanded = expanded and true or false
	if applyCombatLogQuickButtons then
		applyCombatLogQuickButtons()
	end
	if applyChatPositions then
		applyChatPositions()
	end
end

function addon:OnCombatToggleBlocked()
	if ns.L and ns.L.COMBAT_DEFERRED then
		print(ns.L.COMBAT_DEFERRED)
	end
end

addon:SetAttribute("_ondoubleclick", [[
	if button ~= "LeftButton" then
		return
	end
	if PlayerInCombat() or SecureCmdOptionParse("[combat] 1; 0") == "1" then
		local resize = self:GetAttribute("opanel-resize")
		local wf = self:GetFrameRef("world")
		if resize and not wf then
			self:CallMethod("OnCombatToggleBlocked")
			return
		end
		local expanded = not self:GetAttribute("opanel-expanded")
		self:SetAttribute("opanel-expanded", expanded)
		local targetH = expanded and self:GetAttribute("opanel-expanded-h") or self:GetAttribute("opanel-collapsed-h")
		if targetH then
			self:SetHeight(targetH)
		end
		if resize and wf then
			local bottomWorld = expanded and self:GetAttribute("opanel-expanded-world") or self:GetAttribute("opanel-collapsed-world")
			if bottomWorld then
				wf:ClearAllPoints()
				wf:SetPoint("TOPLEFT", nil, "TOPLEFT", 0, 0)
				wf:SetPoint("BOTTOMRIGHT", nil, "BOTTOMRIGHT", 0, bottomWorld)
			end
		end
		self:CallMethod("SyncAfterSecureToggle", expanded)
	else
		self:CallMethod("Toggle")
	end
]])

function addon:Toggle()
	if InCombatLockdown() then
		if ns.L and ns.L.COMBAT_DEFERRED then
			print(ns.L.COMBAT_DEFERRED)
		end
		return
	end

	local db = getDB()
	isExpanded = not isExpanded
	if syncSecureAttributes then
		syncSecureAttributes()
	end
	animTargetHeight = targetHeightForState(isExpanded)
	animDuration = db.animationDuration or 0

	if applyCombatLogQuickButtons then
		applyCombatLogQuickButtons()
	end
	if applyChatPositions then
		applyChatPositions()
	end

	if animDuration <= 0 then
		self:SetScript("OnUpdate", nil)
		self:SetHeight(animTargetHeight)
		if db.resizeViewport and uiVisible and applyViewport then
			applyViewport()
		end
		return
	end

	animStartHeight = self:GetHeight() or targetHeightForState(not isExpanded)
	animElapsed = 0
	self:SetScript("OnUpdate", onAnimationUpdate)
end

-- Legacy entry point preserved for compatibility with older bindings/macros.
addon.OnUpdate = function(self)
	self:Toggle()
end

local bg = addon:CreateTexture(nil, "BACKGROUND", nil, -1)
bg:SetColorTexture(1, 1, 1, 1)
bg:SetVertexColor(0, 0, 0, 1)
bg:SetPoint("TOPLEFT", addon, "TOPLEFT", 4, -4)
bg:SetPoint("BOTTOMRIGHT", addon, "BOTTOMRIGHT", -4, 4)
addon.bg = bg

local fade = addon:CreateTexture(nil, "BACKGROUND", nil, 1)
fade:SetColorTexture(1, 1, 1, 1)
fade:SetPoint("TOP", addon, "TOP", 0, -4)
fade:SetPoint("LEFT", addon, "LEFT", 4, 0)
fade:SetPoint("RIGHT", addon, "RIGHT", -4, 0)
fade:SetPoint("BOTTOM", addon, "BOTTOM", 0, -25)
fade:SetBlendMode("ADD")
local gradMinColor = CreateColor(0.1, 0.1, 0.1, 0)
local gradMaxColor = CreateColor(0.25, 0.25, 0.35, 1)
fade:SetGradient("VERTICAL", gradMinColor, gradMaxColor)
addon.fade = fade

local chatFramesScratch = {}
local chatFramesSeen = {}

local function getChatFrames()
	wipeTable(chatFramesScratch)
	wipeTable(chatFramesSeen)

	if type(CHAT_FRAMES) == "table" then
		for _, frameName in ipairs(CHAT_FRAMES) do
			local cf = _G[frameName]
			if cf and not chatFramesSeen[cf] then
				chatFramesSeen[cf] = true
				chatFramesScratch[#chatFramesScratch + 1] = cf
			end
		end
	end

	local count = NUM_CHAT_WINDOWS or 10
	for i = 1, count do
		local cf = _G["ChatFrame" .. i]
		if cf and not chatFramesSeen[cf] then
			chatFramesSeen[cf] = true
			chatFramesScratch[#chatFramesScratch + 1] = cf
		end
	end

	return chatFramesScratch
end

local function onChromeShow(self)
	if getDB().hideChatChrome then
		self:Hide()
	end
end

local function onChromeSetShown(self, shown)
	if shown and getDB().hideChatChrome then
		self:Hide()
	end
end

local function ensureChromeHook(region)
	if not region or hookedChromeRegions[region] then
		return
	end
	hookedChromeRegions[region] = true

	if region.Show then
		hooksecurefunc(region, "Show", onChromeShow)
	end
	if region.SetShown then
		hooksecurefunc(region, "SetShown", onChromeSetShown)
	end
end

local function applyChatChrome()
	if type(CHAT_FRAME_TEXTURES) ~= "table" then
		return
	end

	local hideChrome = getDB().hideChatChrome
	for _, cf in ipairs(getChatFrames()) do
		local name = cf:GetName()
		if name then
			for _, suffix in pairs(CHAT_FRAME_TEXTURES) do
				local region = _G[name .. suffix]
				if region and region.Hide and region.Show then
					ensureChromeHook(region)
					if hideChrome then
						region:Hide()
						if region.SetAlpha then
							region:SetAlpha(0)
						end
					else
						region:Show()
						if region.SetAlpha then
							region:SetAlpha(cf.oldAlpha or DEFAULT_CHATFRAME_ALPHA or 0.25)
						end
					end
				end
			end
		end
	end
end

local function onScrollWidgetShow(self)
	if getDB().hideChatScrollbars then
		self:Hide()
	end
end

local function onScrollWidgetSetShown(self, shown)
	if shown and getDB().hideChatScrollbars then
		self:Hide()
	end
end

local function ensureScrollWidgetHook(widget)
	if not widget or hookedScrollWidgets[widget] then
		return
	end
	hookedScrollWidgets[widget] = true

	if widget.Show then
		hooksecurefunc(widget, "Show", onScrollWidgetShow)
	end
	if widget.SetShown then
		hooksecurefunc(widget, "SetShown", onScrollWidgetSetShown)
	end
end

local function applyChatScrollbars()
	local hideScrollbars = getDB().hideChatScrollbars
	for _, cf in ipairs(getChatFrames()) do
		local sbb = cf.ScrollToBottomButton
		if sbb then
			ensureScrollWidgetHook(sbb)
			if hideScrollbars then
				sbb:Hide()
			end
		end

		local sb = cf.ScrollBar
		if sb then
			ensureScrollWidgetHook(sb)
			if hideScrollbars then
				sb:Hide()
			elseif FloatingChatFrame_UpdateScroll then
				FloatingChatFrame_UpdateScroll(cf)
			else
				sb:Show()
			end
		end
	end
end

local function isChatFrameActive(cf)
	if not cf then
		return false
	end
	if sharedSlotHidden[cf] or cf.isDocked or cf:IsShown() then
		return true
	end
	if GetChatWindowInfo and cf.GetID then
		local _, _, _, _, _, _, shown = GetChatWindowInfo(cf:GetID())
		if shown then
			return true
		end
	end
	return false
end

local function isCombatLogManagedByPanel()
	local anchor = getDB().combatLogAnchor
	return ChatFrame2 ~= nil and not ChatFrame2.isDocked and (anchor == "center" or anchor == "right")
end

local function isSharedSlotActive()
	if not isCombatLogManagedByPanel() or not ChatFrame4 or ChatFrame4.isDocked then
		return false
	end
	local db = getDB()
	local cf4Slot = db.chatFrame4Anchor
	if cf4Slot ~= "center" and cf4Slot ~= "right" then
		return false
	end
	return db.combatLogAnchor == cf4Slot and isChatFrameActive(ChatFrame4)
end

local function positionSharedSlotTabs()
	if not isSharedSlotActive() or not ChatFrame2Tab or not ChatFrame4Tab or not ChatFrame4 then
		return
	end
	ChatFrame2Tab:ClearAllPoints()
	ChatFrame2Tab:SetPoint("BOTTOMLEFT", ChatFrame4, "TOPLEFT", 0, 3)
	ChatFrame4Tab:ClearAllPoints()
	ChatFrame4Tab:SetPoint("BOTTOMLEFT", ChatFrame2Tab, "BOTTOMRIGHT", 0, 0)
end

local function shouldHideCombatLogQuickButtons()
	if isSharedSlotActive() and sharedSlotSelected == ChatFrame4 then
		return true
	end
	return isCombatLogManagedByPanel() and not isExpanded
end

local function getCombatLogQuickButtonFrame()
	return CombatLogQuickButtonFrame_Custom or (ChatFrame2 and ChatFrame2.CombatLogQuickButtonFrame)
end

local function ensureCombatLogQuickButtonsHook()
	if not hookedQuickButtonsUpdate and type(Blizzard_CombatLog_Update_QuickButtons) == "function" then
		hookedQuickButtonsUpdate = true
		hooksecurefunc("Blizzard_CombatLog_Update_QuickButtons", function()
			if isCombatLogManagedByPanel() and applyCombatLogQuickButtons then
				applyCombatLogQuickButtons()
			end
		end)
	end

	if hookedCombatLogQuickButtons then
		return
	end
	local qbf = getCombatLogQuickButtonFrame()
	if not qbf then
		return
	end
	hookedCombatLogQuickButtons = true

	if qbf.Show then
		hooksecurefunc(qbf, "Show", function(self)
			if shouldHideCombatLogQuickButtons() then
				self:Hide()
			end
		end)
	end
	if qbf.SetShown then
		hooksecurefunc(qbf, "SetShown", function(self, shown)
			if shown and shouldHideCombatLogQuickButtons() then
				self:Hide()
			end
		end)
	end
end

applyCombatLogQuickButtons = function()
	ensureCombatLogQuickButtonsHook()
	if not isCombatLogManagedByPanel() then
		return
	end

	local qbf = getCombatLogQuickButtonFrame()
	if shouldHideCombatLogQuickButtons() then
		if qbf then
			qbf:Hide()
		end
		if isSharedSlotActive() then
			positionSharedSlotTabs()
		elseif ChatFrame2Tab and ChatFrame2 then
			ChatFrame2Tab:ClearAllPoints()
			ChatFrame2Tab:SetPoint("BOTTOMLEFT", ChatFrame2, "TOPLEFT", 0, 3)
		end
	else
		if qbf and ChatFrame2 and ChatFrame2:IsShown() then
			qbf:Show()
		end
		if ChatFrame2 and FloatingChatFrame_UpdateBackgroundAnchors then
			FloatingChatFrame_UpdateBackgroundAnchors(ChatFrame2)
		end
		if isSharedSlotActive() then
			positionSharedSlotTabs()
		elseif ChatFrame2 and FCF_SetTabPosition then
			FCF_SetTabPosition(ChatFrame2, 0)
		end
	end
end

local function onSharedSlotFrameShow(self)
	if not isUpdatingSharedSlot and isSharedSlotActive() and self ~= sharedSlotSelected then
		self:Hide()
	end
end

local function onSharedSlotFrameSetShown(self, shown)
	if shown and not isUpdatingSharedSlot and isSharedSlotActive() and self ~= sharedSlotSelected then
		self:Hide()
	end
end

local function ensureSharedSlotShowHook(cf)
	if not cf or hookedSharedSlotFrames[cf] then
		return
	end
	hookedSharedSlotFrames[cf] = true

	if cf.Show then
		hooksecurefunc(cf, "Show", onSharedSlotFrameShow)
	end
	if cf.SetShown then
		hooksecurefunc(cf, "SetShown", onSharedSlotFrameSetShown)
	end
end

local function restoreSharedSlotFrame(cf)
	if cf and sharedSlotHidden[cf] then
		sharedSlotHidden[cf] = nil
		if not cf.isDocked then
			cf:Show()
		end
	end
end

local function applySharedSlotState()
	if not isSharedSlotActive() then
		sharedSlotSelected = nil
		restoreSharedSlotFrame(ChatFrame2)
		restoreSharedSlotFrame(ChatFrame4)
		return
	end

	ensureSharedSlotShowHook(ChatFrame2)
	ensureSharedSlotShowHook(ChatFrame4)

	if sharedSlotSelected ~= ChatFrame2 and sharedSlotSelected ~= ChatFrame4 then
		sharedSlotSelected = ChatFrame2
	end

	local active = sharedSlotSelected
	local inactive = (active == ChatFrame2) and ChatFrame4 or ChatFrame2

	isUpdatingSharedSlot = true
	local ok, err = pcall(function()
		sharedSlotHidden[active] = nil
		sharedSlotHidden[inactive] = true
		inactive:Hide()
		active:Show()
		if ChatFrame2Tab then
			ChatFrame2Tab:Show()
		end
		if ChatFrame4Tab then
			ChatFrame4Tab:Show()
		end
		if not InCombatLockdown() then
			positionSharedSlotTabs()
		end
		applyCombatLogQuickButtons()
		if refreshSharedSlotTabAppearance then
			refreshSharedSlotTabAppearance(active)
		end
	end)
	isUpdatingSharedSlot = false
	if not ok then
		error(err)
	end
end

local function anchorChatFrame(cf, point, offsetX, width, topOffset)
	if not cf then
		return
	end
	cf:SetClampedToScreen(false)
	cf:SetWidth(width)
	cf:ClearAllPoints()
	cf:SetPoint("BOTTOM", addon, "BOTTOM", 0, 8)
	cf:SetPoint("TOP", addon, "TOP", 0, topOffset or -6)
	cf:SetPoint(point, addon, point, offsetX, 0)
	if FCF_SetLocked then
		FCF_SetLocked(cf, true)
	end
end

local ANCHOR_SLOTS = {
	left = { point = "LEFT", offset = 28 },
	center = { point = "CENTER", offset = 0 },
	right = { point = "RIGHT", offset = -28 },
}

local function anchorChatFrameSlot(cf, slot, width, topOffset)
	local cfg = ANCHOR_SLOTS[slot]
	if not cfg then
		return false
	end
	anchorChatFrame(cf, cfg.point, cfg.offset, width, topOffset)
	return true
end

applyChatPositions = function()
	if EditModeManagerFrame and EditModeManagerFrame.IsEditModeActive and EditModeManagerFrame:IsEditModeActive() then
		return
	end
	if InCombatLockdown() then
		pendingLayout = true
		return
	end
	if isApplyingLayout then
		return
	end

	isApplyingLayout = true
	local db = getDB()
	local didChangeDock = false
	local ok, err = pcall(function()
		if db.combatLogAnchor == "left" then
			if ChatFrame2 and not ChatFrame2.isDocked and FCF_DockFrame then
				forcedUndockedCombatLog = false
				sharedSlotHidden[ChatFrame2] = nil
				didChangeDock = true
				FCF_DockFrame(ChatFrame2, 2, false)
			end
		elseif db.undockCombatLog then
			if ChatFrame2 and ChatFrame2.isDocked and FCF_UnDockFrame then
				FCF_UnDockFrame(ChatFrame2)
				forcedUndockedCombatLog = true
				didChangeDock = true
				if FCF_CheckShowChatFrame then
					FCF_CheckShowChatFrame(ChatFrame2)
				else
					ChatFrame2:Show()
				end
				if Blizzard_CombatLog_Update_QuickButtons then
					Blizzard_CombatLog_Update_QuickButtons()
				end
				if FCF_DockUpdate then
					FCF_DockUpdate()
				end
			end
		elseif forcedUndockedCombatLog and ChatFrame2 and not ChatFrame2.isDocked and FCF_DockFrame then
			forcedUndockedCombatLog = false
			sharedSlotHidden[ChatFrame2] = nil
			didChangeDock = true
			FCF_DockFrame(ChatFrame2, 2, false)
		end

		if ChatFrame1 then
			anchorChatFrame(ChatFrame1, "LEFT", 28, db.chatWidth)
		end
		if isCombatLogManagedByPanel() then
			ensureCombatLogQuickButtonsHook()
			local topOffset = -6
			if isExpanded then
				local qbf = getCombatLogQuickButtonFrame()
				local qh = qbf and qbf.GetHeight and qbf:GetHeight()
				if qh and qh > 0 then
					topOffset = -6 - qh
				end
			end
			if anchorChatFrameSlot(ChatFrame2, db.combatLogAnchor, db.chatWidth, topOffset) then
				applyCombatLogQuickButtons()
			end
		end

		if ChatFrame4 and (db.chatFrame4Anchor == "center" or db.chatFrame4Anchor == "right") then
			if ChatFrame4.isDocked and FCF_UnDockFrame then
				FCF_UnDockFrame(ChatFrame4)
				forcedUndockedChatFrame4 = true
				didChangeDock = true
				if FCF_CheckShowChatFrame then
					FCF_CheckShowChatFrame(ChatFrame4)
				else
					ChatFrame4:Show()
				end
				if ChatFrame4Tab then
					if FCF_CheckShowChatFrame then
						FCF_CheckShowChatFrame(ChatFrame4Tab)
					else
						ChatFrame4Tab:Show()
					end
				end
				if FCF_DockUpdate then
					FCF_DockUpdate()
				end
			end
			if not ChatFrame4.isDocked and isChatFrameActive(ChatFrame4) then
				if anchorChatFrameSlot(ChatFrame4, db.chatFrame4Anchor, db.chatWidth) then
					if FloatingChatFrame_UpdateBackgroundAnchors then
						FloatingChatFrame_UpdateBackgroundAnchors(ChatFrame4)
					end
					if FCF_SetTabPosition then
						FCF_SetTabPosition(ChatFrame4, 0)
					end
				end
			end
		elseif ChatFrame4 and db.chatFrame4Anchor == "left" then
			if not ChatFrame4.isDocked and isChatFrameActive(ChatFrame4) and FCF_DockFrame then
				forcedUndockedChatFrame4 = false
				sharedSlotHidden[ChatFrame4] = nil
				didChangeDock = true
				local dockFrames = GENERAL_CHAT_DOCK and FCFDock_GetChatFrames and FCFDock_GetChatFrames(GENERAL_CHAT_DOCK)
				local dockIdx = (dockFrames and (#dockFrames + 1)) or 3
				FCF_DockFrame(ChatFrame4, dockIdx, false)
			end
		elseif forcedUndockedChatFrame4 and ChatFrame4 and not ChatFrame4.isDocked and isChatFrameActive(ChatFrame4) and FCF_DockFrame then
			forcedUndockedChatFrame4 = false
			sharedSlotHidden[ChatFrame4] = nil
			didChangeDock = true
			local dockFrames = GENERAL_CHAT_DOCK and FCFDock_GetChatFrames and FCFDock_GetChatFrames(GENERAL_CHAT_DOCK)
			local dockIdx = (dockFrames and (#dockFrames + 1)) or 3
			FCF_DockFrame(ChatFrame4, dockIdx, false)
		end

		applySharedSlotState()
	end)
	isApplyingLayout = false
	if not ok then
		error(err)
	end

	if didChangeDock then
		applyChatChrome()
		applyChatScrollbars()
		if applyEditBoxPosition then
			applyEditBoxPosition()
		end
		if ns.ApplyTabStyle then
			ns.ApplyTabStyle()
		end
	end
end

applyViewport = function()
	if not WorldFrame then
		return
	end
	if InCombatLockdown() and WorldFrame.IsProtected and WorldFrame:IsProtected() then
		pendingViewport = true
		return
	end

	local db = getDB()
	if WorldFrame.IsUserPlaced and WorldFrame:IsUserPlaced() then
		WorldFrame:SetUserPlaced(false)
	end
	WorldFrame:ClearAllPoints()

	if db.resizeViewport and uiVisible then
		local panelHeight = addon:GetHeight() or targetHeightForState(isExpanded)
		local bottomUI = max(0, panelHeight - 8)
		local uiScale = addon:GetEffectiveScale() or UIParent:GetEffectiveScale() or 1
		local wfScale = WorldFrame:GetEffectiveScale() or 1
		local bottomWorld = bottomUI * (uiScale / wfScale)

		WorldFrame:SetPoint("TOPLEFT", 0, 0)
		WorldFrame:SetPoint("BOTTOMRIGHT", 0, bottomWorld)
	else
		WorldFrame:SetAllPoints()
	end
end

local function markSmartNavigationIgnored()
	if smartNavMarked or InCombatLockdown() then
		return
	end
	if type(SmartNavigation_MarkFrameIgnored) == "function" then
		SmartNavigation_MarkFrameIgnored(addon, true)
		smartNavMarked = true
	end
end

local function getCombatLogEditBox()
	return (ChatFrame2 and ChatFrame2.editBox) or _G.ChatFrame2EditBox
end

local function getPrimaryChatFrame()
	if GENERAL_CHAT_DOCK and FCFDock_GetSelectedWindow then
		local selected = FCFDock_GetSelectedWindow(GENERAL_CHAT_DOCK)
		if selected and selected ~= ChatFrame2 then
			return selected
		end
	end
	if DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME ~= ChatFrame2 then
		return DEFAULT_CHAT_FRAME
	end
	return ChatFrame1
end

local function getPrimaryEditBox()
	local cf = getPrimaryChatFrame()
	return cf and (cf.editBox or (cf.GetName and _G[cf:GetName() .. "EditBox"]))
end

local function redirectFromCombatLogEditBox(activate, text, desiredCursorPosition)
	if redirectingCombatLogEditBox then
		return
	end
	local clEditBox = getCombatLogEditBox()
	local targetBox = getPrimaryEditBox()
	if not clEditBox or not targetBox or clEditBox == targetBox then
		return
	end

	redirectingCombatLogEditBox = true
	if ACTIVE_CHAT_EDIT_BOX == clEditBox and ChatFrameUtil and ChatFrameUtil.DeactivateChat then
		ChatFrameUtil.DeactivateChat(clEditBox)
	end
	if clEditBox.ClearFocus and clEditBox:HasFocus() then
		clEditBox:ClearFocus()
	end
	clEditBox:Hide()

	if activate then
		if text ~= nil and ChatFrameUtil and ChatFrameUtil.OpenChat then
			ChatFrameUtil.OpenChat(text, getPrimaryChatFrame(), desiredCursorPosition)
		elseif ChatFrameUtil and ChatFrameUtil.ActivateChat then
			ChatFrameUtil.ActivateChat(targetBox)
		end
	else
		if LAST_ACTIVE_CHAT_EDIT_BOX == clEditBox and ChatFrameUtil and ChatFrameUtil.SetLastActiveWindow then
			ChatFrameUtil.SetLastActiveWindow(targetBox)
		end
	end
	redirectingCombatLogEditBox = false
end

local function ensureCombatLogEditBoxGuard()
	local clEditBox = getCombatLogEditBox()
	if not clEditBox then
		return
	end

	if not hookedCombatLogEditBox then
		hookedCombatLogEditBox = true
		clEditBox:HookScript("OnShow", function(self)
			if not redirectingCombatLogEditBox then
				local shouldActivate = (ACTIVE_CHAT_EDIT_BOX == self) or (self.HasFocus and self:HasFocus())
				redirectFromCombatLogEditBox(shouldActivate)
			end
		end)
		clEditBox:HookScript("OnEditFocusGained", function()
			if not redirectingCombatLogEditBox then
				redirectFromCombatLogEditBox(true)
			end
		end)
	end

	if ACTIVE_CHAT_EDIT_BOX == clEditBox then
		redirectFromCombatLogEditBox(true)
	elseif LAST_ACTIVE_CHAT_EDIT_BOX == clEditBox or clEditBox:IsShown() then
		redirectFromCombatLogEditBox(false)
	end
end

local function ensureEditBoxHook(editBox)
	if not editBox or hookedEditBoxes[editBox] then
		return
	end
	hookedEditBoxes[editBox] = true

	if editBox.Deactivate then
		hooksecurefunc(editBox, "Deactivate", function(self)
			if getDB().editBoxOnTop and self ~= ACTIVE_CHAT_EDIT_BOX and not self:HasFocus() then
				self:Hide()
			end
		end)
	end
end

applyEditBoxPosition = function()
	ensureCombatLogEditBoxGuard()
	local db = getDB()
	if not db.editBoxOnTop and not wasEditBoxOnTop then
		return
	end
	if InCombatLockdown() then
		pendingLayout = true
		return
	end

	if db.editBoxOnTop then
		wasEditBoxOnTop = true
		for _, cf in ipairs(getChatFrames()) do
			local name = cf:GetName()
			local editBox = cf.editBox or (name and _G[name .. "EditBox"])
			if editBox then
				ensureEditBoxHook(editBox)
				if not origEditBoxPoints[editBox] then
					local saved = {}
					local numPoints = editBox:GetNumPoints() or 0
					for i = 1, numPoints do
						saved[i] = { editBox:GetPoint(i) }
					end
					origEditBoxPoints[editBox] = saved
				end
				editBox:ClearAllPoints()
				editBox:SetPoint("BOTTOMLEFT", cf, "TOPLEFT", -5, 2)
				editBox:SetPoint("BOTTOMRIGHT", cf, "TOPRIGHT", 5, 2)
				if editBox ~= ACTIVE_CHAT_EDIT_BOX and not editBox:HasFocus() then
					editBox:Hide()
				end
			end
		end
	else
		wasEditBoxOnTop = false
		local isImStyle = C_CVar and C_CVar.GetCVar and C_CVar.GetCVar("chatStyle") == "im"
		for _, cf in ipairs(getChatFrames()) do
			local name = cf:GetName()
			local editBox = cf.editBox or (name and _G[name .. "EditBox"])
			local saved = editBox and origEditBoxPoints[editBox]
			if editBox and saved then
				editBox:ClearAllPoints()
				if #saved > 0 then
					for _, pt in ipairs(saved) do
						editBox:SetPoint(pt[1], pt[2], pt[3], pt[4], pt[5])
					end
				else
					editBox:SetPoint("TOPLEFT", cf, "BOTTOMLEFT", -5, -2)
					editBox:SetPoint("RIGHT", cf.ScrollBar or cf, "RIGHT", 8, 0)
				end
				if isImStyle and editBox == LAST_ACTIVE_CHAT_EDIT_BOX then
					editBox:Show()
					if editBox.Deactivate then
						editBox:Deactivate()
					end
				end
			end
		end
	end
end

-- Fane chat tab styling (adapted from https://github.com/haste/Fane)
local tabHooksInstalled = false
local wasFaneEnabled = false
local settingTabAlpha = false
local isUpdatingDockTabs = false
local isAligningDockTabs = false
local origDockScrollPoints = nil
local origDockScrollHeight = nil

local styledTabs = newWeakKeyTable()
local origTabFonts = newWeakKeyTable()
local origTabTextWidths = newWeakKeyTable()
local origTabJustifyH = newWeakKeyTable()
local origTabJustifyV = newWeakKeyTable()
local origTabTextPoints = newWeakKeyTable()
local hookedTabTextures = newWeakKeyTable()
local hookedTabs = newWeakKeyTable()
local tabCustomBgs = newWeakKeyTable()
local tabCustomBgMasks = newWeakKeyTable()
local tabBgMaskAttached = newWeakKeyTable()

local HIDEABLE_TAB_TEX_KEYS = {
	"Left", "Middle", "Right",
	"ActiveLeft", "ActiveMiddle", "ActiveRight",
	"leftTexture", "middleTexture", "rightTexture",
	"leftSelectedTexture", "middleSelectedTexture", "rightSelectedTexture",
}

local RESTORE_TAB_BG_KEYS = {
	"Left", "Middle", "Right",
	"leftTexture", "middleTexture", "rightTexture",
}

local HIGHLIGHT_TAB_TEX_KEYS = {
	"HighlightLeft", "HighlightMiddle", "HighlightRight",
	"leftHighlightTexture", "middleHighlightTexture", "rightHighlightTexture",
}

local function isFaneEnabled()
	return getDB().enableFaneTabs == true
end

local function getTabForFrame(cf)
	local name = cf and cf.GetName and cf:GetName()
	if not name then
		return nil
	end
	return _G[name .. "Tab"]
end

local chatTabsScratch = {}
local chatTabsSeen = {}

local function getAllChatTabs()
	wipeTable(chatTabsScratch)
	wipeTable(chatTabsSeen)
	for _, cf in ipairs(getChatFrames()) do
		local tab = getTabForFrame(cf)
		if tab and not chatTabsSeen[tab] then
			chatTabsSeen[tab] = true
			chatTabsScratch[#chatTabsScratch + 1] = tab
		end
	end
	return chatTabsScratch
end

local function isTabSelected(tab)
	local id = tab:GetID()
	local cf = _G["ChatFrame" .. id]
	if not cf then
		return false
	end
	if isSharedSlotActive() and (cf == ChatFrame2 or cf == ChatFrame4) then
		return cf == sharedSlotSelected
	end
	if SELECTED_CHAT_FRAME then
		return cf == SELECTED_CHAT_FRAME
	end
	return (GENERAL_CHAT_DOCK and FCFDock_GetSelectedWindow and cf == FCFDock_GetSelectedWindow(GENERAL_CHAT_DOCK)) or false
end

local function isTabAlerting(tab)
	if ChatFrameUtil and ChatFrameUtil.IsTabAlerting and ChatFrameUtil.IsTabAlerting(tab) then
		return true
	end
	local flash = _G["ChatFrame" .. tab:GetID() .. "TabFlash"]
	if flash and flash:IsShown() then
		return true
	end
	if tab.glow and tab.glow:IsShown() then
		return true
	end
	return false
end

local function getTabFontString(tab)
	return (tab.GetFontString and tab:GetFontString()) or tab.Text
end

local function applyTabTextLayout(tab, fstring)
	if not origTabTextWidths[tab] and fstring.GetWidth then
		origTabTextWidths[tab] = fstring:GetWidth()
	end
	if not origTabJustifyH[tab] and fstring.GetJustifyH then
		origTabJustifyH[tab] = fstring:GetJustifyH()
	end
	if not origTabJustifyV[tab] and fstring.GetJustifyV then
		origTabJustifyV[tab] = fstring:GetJustifyV()
	end
	if not origTabTextPoints[tab] and fstring.GetNumPoints and fstring.GetPoint then
		local pts = {}
		local numPoints = fstring:GetNumPoints() or 0
		for i = 1, numPoints do
			pts[i] = { fstring:GetPoint(i) }
		end
		origTabTextPoints[tab] = pts
	end

	local hasConvIcon = tab.conversationIcon and tab.conversationIcon:IsShown()
	if fstring.SetWidth then
		local tabWidth = tab.GetWidth and tab:GetWidth()
		if tabWidth and tabWidth > 0 then
			fstring:SetWidth(math.max(1, tabWidth - (hasConvIcon and 22 or 4)))
		else
			fstring:SetWidth(0)
		end
	end

	if fstring.ClearAllPoints and fstring.SetPoint then
		fstring:ClearAllPoints()
		fstring:SetPoint("TOPLEFT", tab, "TOPLEFT", hasConvIcon and 20 or 2, -6)
		fstring:SetPoint("BOTTOMRIGHT", tab, "BOTTOMRIGHT", -2, 2)
	end
	if fstring.SetJustifyH then
		fstring:SetJustifyH(hasConvIcon and "LEFT" or "CENTER")
	end
	if fstring.SetJustifyV then
		fstring:SetJustifyV("MIDDLE")
	end
	if fstring.SetWordWrap then
		fstring:SetWordWrap(false)
	end
end

local function updateTabFS(tab, inc, flags, r, g, b)
	local fstring = getTabFontString(tab)
	if not fstring then
		return
	end

	if not origTabFonts[tab] then
		local curFont, curSize, curFlags = fstring:GetFont()
		if curFont and curSize then
			origTabFonts[tab] = { curFont, curSize, curFlags }
		end
	end

	local inherit = GameFontNormalSmall
	local fallbackFont, fallbackSize
	if inherit and inherit.GetFont then
		fallbackFont, fallbackSize = inherit:GetFont()
	end

	local tabFont = getStyleVal("tabFont")
	local font = (type(tabFont) == "string" and tabFont ~= "" and tabFont ~= "default") and tabFont or fallbackFont
	local size = getStyleVal("tabFontSize") or fallbackSize or 10
	if font then
		local applied = fstring:SetFont(font, inc and (size + 1) or size, flags or "")
		if applied == false and fallbackFont and font ~= fallbackFont then
			fstring:SetFont(fallbackFont, inc and (size + 1) or size, flags or "")
		end
	end

	applyTabTextLayout(tab, fstring)

	if r then
		fstring:SetTextColor(r, g, b)
	end
end

local tabTexturesScratch = {}
local tabTexturesSeen = {}

local function getTabTextures(tab, keys)
	wipeTable(tabTexturesScratch)
	wipeTable(tabTexturesSeen)
	local tabName = tab.GetName and tab:GetName()
	for _, key in ipairs(keys) do
		local tex = tab[key]
		if tex and not tabTexturesSeen[tex] then
			tabTexturesSeen[tex] = true
			tabTexturesScratch[#tabTexturesScratch + 1] = tex
		end
		if tabName then
			local globalTex = _G[tabName .. key]
			if globalTex and not tabTexturesSeen[globalTex] then
				tabTexturesSeen[globalTex] = true
				tabTexturesScratch[#tabTexturesScratch + 1] = globalTex
			end
		end
	end
	return tabTexturesScratch
end

local function applyTabTextColor(tab)
	local alert = isTabAlerting(tab)
	local r, g, b
	if isTabSelected(tab) then
		r, g, b = ns.ParseHexRGB(getStyleVal("tabActiveColor"), ns.DEFAULTS.tabActiveColor)
		updateTabFS(tab, alert, nil, r, g, b)
	elseif alert then
		r, g, b = ns.ParseHexRGB(getStyleVal("tabAlertColor"), ns.DEFAULTS.tabAlertColor)
		updateTabFS(tab, true, nil, r, g, b)
	else
		r, g, b = ns.ParseHexRGB(getStyleVal("tabInactiveColor"), ns.DEFAULTS.tabInactiveColor)
		updateTabFS(tab, false, nil, r, g, b)
	end
end

local function onTabEnter(self)
	if not isFaneEnabled() then
		return
	end
	local r, g, b = ns.ParseHexRGB(getStyleVal("tabHoverColor"), ns.DEFAULTS.tabHoverColor)
	updateTabFS(self, isTabAlerting(self), "OUTLINE", r, g, b)
end

local function onTabLeave(self)
	if not isFaneEnabled() then
		return
	end
	applyTabTextColor(self)
end

local function onTabTexShow(self)
	if isFaneEnabled() then
		self:Hide()
		if self.SetAlpha then
			self:SetAlpha(0)
		end
	end
end

local function onTabTexSetShown(self, shown)
	if shown and isFaneEnabled() then
		self:Hide()
		if self.SetAlpha then
			self:SetAlpha(0)
		end
	end
end

local function ensureTabTexHideHook(tex)
	if not tex or hookedTabTextures[tex] then
		return
	end
	hookedTabTextures[tex] = true

	if tex.Show then
		hooksecurefunc(tex, "Show", onTabTexShow)
	end
	if tex.SetShown then
		hooksecurefunc(tex, "SetShown", onTabTexSetShown)
	end
end

local function keepTabVisible(tab)
	if not tab then
		return
	end
	if UIFrameFadeRemoveFrame then
		UIFrameFadeRemoveFrame(tab)
	end
	settingTabAlpha = true
	tab:SetAlpha(1)
	settingTabAlpha = false
end

local function onTabSetAlpha(self, alpha)
	if not isFaneEnabled() or settingTabAlpha then
		return
	end
	if alpha ~= 1 then
		keepTabVisible(self)
	end
end

local function ensureTabHooks(tab)
	if not tab or hookedTabs[tab] then
		return
	end
	hookedTabs[tab] = true

	tab:HookScript("OnEnter", onTabEnter)
	tab:HookScript("OnLeave", onTabLeave)

	if tab.SetAlpha then
		hooksecurefunc(tab, "SetAlpha", onTabSetAlpha)
	end
end

local function applyTabBackgroundMask(tab, tabBg, shape, effectiveW, effectiveH)
	if (shape == "rounded_top" or shape == "rounded") and tab.CreateMaskTexture and tabBg.AddMaskTexture then
		local mask = tabCustomBgMasks[tab]
		if not mask then
			mask = tab:CreateMaskTexture()
			mask:SetAtlas("UI-HUD-ActionBar-IconFrame-Mask", false)
			if mask.SetTextureSliceMargins and mask.SetTextureSliceMode and Enum and Enum.UITextureSliceMode then
				mask:SetTextureSliceMargins(8, 8, 8, 8)
				mask:SetTextureSliceMode(Enum.UITextureSliceMode.Stretched)
			end
			tabCustomBgMasks[tab] = mask
		end

		-- Compensate proportionally for UI-HUD-ActionBar-IconFrame-Mask's outer transparent padding.
		local w = effectiveW or 60
		local h = effectiveH or 20
		local padX = math.max(3, math.floor(w * 0.12 + 0.5))
		local padY = math.max(2, math.floor(h * 0.14 + 0.5))

		mask:ClearAllPoints()
		mask:SetPoint("TOPLEFT", tabBg, "TOPLEFT", -padX, padY)
		if shape == "rounded_top" then
			local bottomExtend = padY + math.max(8, math.floor(h * 0.5))
			mask:SetPoint("BOTTOMRIGHT", tabBg, "BOTTOMRIGHT", padX, -bottomExtend)
		else
			mask:SetPoint("BOTTOMRIGHT", tabBg, "BOTTOMRIGHT", padX, -padY)
		end

		if not tabBgMaskAttached[tab] then
			tabBg:AddMaskTexture(mask)
			tabBgMaskAttached[tab] = true
		end
	elseif tabBgMaskAttached[tab] and tabCustomBgMasks[tab] and tabBg.RemoveMaskTexture then
		tabBg:RemoveMaskTexture(tabCustomBgMasks[tab])
		tabBgMaskAttached[tab] = false
	end
end

local function applyTabBackground(tab)
	local bgTex = getStyleVal("tabBgTexture")
	if isFaneEnabled() and type(bgTex) == "string" and bgTex ~= "" and bgTex ~= "none" then
		local tabBg = tabCustomBgs[tab]
		if not tabBg then
			tabBg = tab:CreateTexture(nil, "BACKGROUND", nil, -1)
			tabCustomBgs[tab] = tabBg
		end
		local widthOffset = getStyleVal("tabBgWidth") or 0
		local half = widthOffset / 2
		tabBg:ClearAllPoints()
		tabBg:SetPoint("TOPLEFT", tab, "TOPLEFT", 2 - half, -6)
		tabBg:SetPoint("BOTTOMRIGHT", tab, "BOTTOMRIGHT", -2 + half, 2)

		local r, g, b = ns.ParseHexRGB(getStyleVal("tabBgColor"), ns.DEFAULTS.tabBgColor)
		if ns.IsSolidTexture and ns.IsSolidTexture(bgTex) then
			tabBg:SetColorTexture(1, 1, 1, 1)
		else
			tabBg:SetTexture(bgTex)
			tabBg:SetTexCoord(0, 1, 0, 1)
		end
		tabBg:SetAlpha(1)
		tabBg:SetVertexColor(r, g, b, getStyleVal("tabBgAlpha") or 0.5)
		local effectiveW = math.max(16, (tab:GetWidth() or 60) - 4 + widthOffset)
		local effectiveH = math.max(12, (tab:GetHeight() or 28) - 8)
		applyTabBackgroundMask(tab, tabBg, getStyleVal("tabBgShape") or "square", effectiveW, effectiveH)
		tabBg:Show()
	elseif tabCustomBgs[tab] then
		tabCustomBgs[tab]:Hide()
	end
end

local function faneifyTab(tab)
	if not tab then
		return
	end

	styledTabs[tab] = true
	ensureTabHooks(tab)

	for _, tex in ipairs(getTabTextures(tab, HIDEABLE_TAB_TEX_KEYS)) do
		ensureTabTexHideHook(tex)
		if tex.Hide then
			tex:Hide()
		end
		if tex.SetAlpha then
			tex:SetAlpha(0)
		end
	end

	for _, tex in ipairs(getTabTextures(tab, HIGHLIGHT_TAB_TEX_KEYS)) do
		if tex.SetAlpha then
			tex:SetAlpha(0)
		end
	end

	keepTabVisible(tab)
	if tab:GetID() == 2 and CombatLogQuickButtonFrame_Custom then
		CombatLogQuickButtonFrame_Custom:SetAlpha(0.4)
	end

	applyTabBackground(tab)
	applyTabTextColor(tab)
end

refreshSharedSlotTabAppearance = function(active)
	if isFaneEnabled() then
		if ChatFrame2Tab then
			applyTabBackground(ChatFrame2Tab)
			applyTabTextColor(ChatFrame2Tab)
		end
		if ChatFrame4Tab then
			applyTabBackground(ChatFrame4Tab)
			applyTabTextColor(ChatFrame4Tab)
		end
	elseif FCFTab_UpdateColors then
		if ChatFrame2Tab then
			FCFTab_UpdateColors(ChatFrame2Tab, active == ChatFrame2)
		end
		if ChatFrame4Tab then
			FCFTab_UpdateColors(ChatFrame4Tab, active == ChatFrame4)
		end
	end
end

local function restoreTab(tab)
	if tabCustomBgs[tab] then
		tabCustomBgs[tab]:Hide()
	end

	for _, tex in ipairs(getTabTextures(tab, HIDEABLE_TAB_TEX_KEYS)) do
		if tex.SetAlpha then
			tex:SetAlpha(1)
		end
	end

	for _, tex in ipairs(getTabTextures(tab, RESTORE_TAB_BG_KEYS)) do
		if tex.Show then
			tex:Show()
		end
	end

	for _, tex in ipairs(getTabTextures(tab, HIGHLIGHT_TAB_TEX_KEYS)) do
		if tex.SetAlpha then
			tex:SetAlpha(1)
		end
	end

	local fstring = getTabFontString(tab)
	local savedFont = origTabFonts[tab]
	if fstring and savedFont then
		fstring:SetFont(savedFont[1], savedFont[2], savedFont[3])
	end
	local savedPoints = origTabTextPoints[tab]
	if fstring and savedPoints and fstring.ClearAllPoints and fstring.SetPoint then
		fstring:ClearAllPoints()
		for _, pt in ipairs(savedPoints) do
			fstring:SetPoint(pt[1], pt[2], pt[3], pt[4], pt[5])
		end
	end
	if fstring and fstring.SetWidth then
		local savedWidth = origTabTextWidths[tab] or tab.textWidth
		if savedWidth and savedWidth > 0 then
			fstring:SetWidth(savedWidth)
		end
	end
	if fstring and origTabJustifyH[tab] and fstring.SetJustifyH then
		fstring:SetJustifyH(origTabJustifyH[tab])
	end
	if fstring and origTabJustifyV[tab] and fstring.SetJustifyV then
		fstring:SetJustifyV(origTabJustifyV[tab])
	end

	if FCFTab_UpdateColors then
		FCFTab_UpdateColors(tab, isTabSelected(tab))
	end

	local cf = _G["ChatFrame" .. tab:GetID()]
	if cf and FCFTab_UpdateAlpha then
		FCFTab_UpdateAlpha(cf)
	end
end

local function shiftFrameAnchorsY(frame, deltaY)
	if not frame or not deltaY or math.abs(deltaY) <= 0.25 or not frame.GetNumPoints or not frame.GetPoint then
		return
	end
	local pts = {}
	local numPoints = frame:GetNumPoints() or 0
	for i = 1, numPoints do
		pts[i] = { frame:GetPoint(i) }
	end
	if #pts == 0 then
		return
	end
	frame:ClearAllPoints()
	for _, pt in ipairs(pts) do
		frame:SetPoint(pt[1], pt[2], pt[3], pt[4] or 0, (pt[5] or 0) + deltaY)
	end
end

local function alignDockedTabs()
	if not isFaneEnabled() or not GENERAL_CHAT_DOCK or InCombatLockdown() or isAligningDockTabs then
		return
	end

	local primaryTab = (GENERAL_CHAT_DOCK.primary and getTabForFrame(GENERAL_CHAT_DOCK.primary)) or ChatFrame1Tab
	local primaryBottom = primaryTab and primaryTab.GetBottom and primaryTab:GetBottom()
	local primaryHeight = primaryTab and primaryTab.GetHeight and primaryTab:GetHeight()
	local primaryScale = (primaryTab and primaryTab.GetEffectiveScale and primaryTab:GetEffectiveScale()) or 1
	if not primaryBottom or not primaryHeight or primaryHeight <= 0 then
		return
	end

	isAligningDockTabs = true
	local ok, err = pcall(function()
		local scrollFrame = GENERAL_CHAT_DOCK.scrollFrame
		if scrollFrame then
			if not origDockScrollPoints and scrollFrame.GetNumPoints and scrollFrame.GetPoint then
				local pts = {}
				local numPoints = scrollFrame:GetNumPoints() or 0
				for i = 1, numPoints do
					pts[i] = { scrollFrame:GetPoint(i) }
				end
				origDockScrollPoints = pts
				origDockScrollHeight = scrollFrame.GetHeight and scrollFrame:GetHeight()
			end

			if scrollFrame.GetHeight and scrollFrame.SetHeight and math.abs((scrollFrame:GetHeight() or 0) - primaryHeight) > 0.25 then
				scrollFrame:SetHeight(primaryHeight)
			end
			if scrollFrame.child and scrollFrame.child.GetHeight and scrollFrame.child.SetHeight and math.abs((scrollFrame.child:GetHeight() or 0) - primaryHeight) > 0.25 then
				scrollFrame.child:SetHeight(primaryHeight)
			end

			local sfBottom = scrollFrame.GetBottom and scrollFrame:GetBottom()
			local sfScale = (scrollFrame.GetEffectiveScale and scrollFrame:GetEffectiveScale()) or primaryScale
			if sfBottom and sfScale and sfScale > 0 then
				local deltaY = (primaryBottom * primaryScale - sfBottom * sfScale) / sfScale
				if math.abs(deltaY) > 0.25 then
					shiftFrameAnchorsY(scrollFrame, deltaY)
				end
			end
			if scrollFrame.UpdateScrollChildRect then
				scrollFrame:UpdateScrollChildRect()
			end
		end

		local dockedFrames = (FCFDock_GetChatFrames and FCFDock_GetChatFrames(GENERAL_CHAT_DOCK)) or GENERAL_CHAT_DOCK.DOCKED_CHAT_FRAMES or {}
		for _, cf in ipairs(dockedFrames) do
			local t = getTabForFrame(cf)
			if t and t ~= primaryTab and t.IsShown and t:IsShown() then
				if t.GetHeight and t.SetHeight and math.abs((t:GetHeight() or 0) - primaryHeight) > 0.25 then
					t:SetHeight(primaryHeight)
				end
				local tBottom = t.GetBottom and t:GetBottom()
				local tScale = (t.GetEffectiveScale and t:GetEffectiveScale()) or primaryScale
				if tBottom and tScale and tScale > 0 then
					local deltaY = (primaryBottom * primaryScale - tBottom * tScale) / tScale
					if math.abs(deltaY) > 0.25 then
						shiftFrameAnchorsY(t, deltaY)
					end
				end
			end
		end
	end)
	isAligningDockTabs = false
	if not ok then
		error(err)
	end
end

local function restoreDockedTabs()
	if not GENERAL_CHAT_DOCK or not GENERAL_CHAT_DOCK.scrollFrame or InCombatLockdown() then
		return
	end
	local scrollFrame = GENERAL_CHAT_DOCK.scrollFrame
	if origDockScrollHeight and scrollFrame.SetHeight then
		scrollFrame:SetHeight(origDockScrollHeight)
		if scrollFrame.child and scrollFrame.child.SetHeight then
			scrollFrame.child:SetHeight(origDockScrollHeight)
		end
	end
	if origDockScrollPoints and scrollFrame.ClearAllPoints and scrollFrame.SetPoint then
		scrollFrame:ClearAllPoints()
		for _, pt in ipairs(origDockScrollPoints) do
			scrollFrame:SetPoint(pt[1], pt[2], pt[3], pt[4], pt[5])
		end
	end
	if scrollFrame.UpdateScrollChildRect then
		scrollFrame:UpdateScrollChildRect()
	end
	origDockScrollPoints = nil
	origDockScrollHeight = nil
end

local function installTabHooks()
	if tabHooksInstalled then
		return
	end
	tabHooksInstalled = true

	if type(FCFTab_UpdateColors) == "function" then
		hooksecurefunc("FCFTab_UpdateColors", function(tab)
			if isFaneEnabled() and tab then
				faneifyTab(tab)
			end
		end)
	end

	if type(FCFDock_UpdateTabs) == "function" then
		hooksecurefunc("FCFDock_UpdateTabs", function()
			if isFaneEnabled() then
				alignDockedTabs()
				for _, t in ipairs(getAllChatTabs()) do
					local fs = getTabFontString(t)
					if fs then
						applyTabTextLayout(t, fs)
					end
					applyTabBackground(t)
				end
			end
		end)
	end

	if type(FCF_StartAlertFlash) == "function" then
		hooksecurefunc("FCF_StartAlertFlash", function(frame)
			if isFaneEnabled() and frame then
				local tab = getTabForFrame(frame)
				if tab then
					faneifyTab(tab)
					local r, g, b = ns.ParseHexRGB(getStyleVal("tabAlertColor"), ns.DEFAULTS.tabAlertColor)
					updateTabFS(tab, true, nil, r, g, b)
				end
			end
		end)
	end

	if type(FCF_StopAlertFlash) == "function" then
		hooksecurefunc("FCF_StopAlertFlash", function(frame)
			if isFaneEnabled() and frame then
				local tab = getTabForFrame(frame)
				if tab then
					faneifyTab(tab)
				end
			end
		end)
	end

	if type(FCFTab_UpdateAlpha) == "function" then
		hooksecurefunc("FCFTab_UpdateAlpha", function(chatFrame)
			if isFaneEnabled() and chatFrame then
				keepTabVisible(getTabForFrame(chatFrame))
			end
		end)
	end

	if type(FCF_FadeInChatFrame) == "function" then
		hooksecurefunc("FCF_FadeInChatFrame", function(chatFrame)
			if isFaneEnabled() and chatFrame then
				keepTabVisible(getTabForFrame(chatFrame))
			end
		end)
	end

	if type(FCF_FadeOutChatFrame) == "function" then
		hooksecurefunc("FCF_FadeOutChatFrame", function(chatFrame)
			if isFaneEnabled() and chatFrame then
				keepTabVisible(getTabForFrame(chatFrame))
			end
		end)
	end
end

local function resizeChatTabs(applyLayoutAfter)
	local inCombat = InCombatLockdown()
	if GENERAL_CHAT_DOCK and FCFDock_UpdateTabs and not isUpdatingDockTabs and not inCombat then
		isUpdatingDockTabs = true
		FCFDock_UpdateTabs(GENERAL_CHAT_DOCK, true)
		isUpdatingDockTabs = false
	end

	if applyLayoutAfter then
		alignDockedTabs()
	end

	for _, tab in ipairs(getAllChatTabs()) do
		local cf = _G["ChatFrame" .. tab:GetID()]
		if PanelTemplates_TabResize and (not cf or not cf.isDocked or inCombat) then
			if not (cf and type(FCF_HasSecretName) == "function" and FCF_HasSecretName(cf)) then
				PanelTemplates_TabResize(tab, tab.sizePadding or 0)
			end
		end
		if applyLayoutAfter then
			local fs = getTabFontString(tab)
			if fs then
				applyTabTextLayout(tab, fs)
			end
			applyTabBackground(tab)
		end
	end
end

function ns.ApplyTabStyle()
	if isFaneEnabled() then
		wasFaneEnabled = true
		installTabHooks()
		for _, tab in ipairs(getAllChatTabs()) do
			faneifyTab(tab)
		end
		if CombatLogQuickButtonFrame_Custom then
			CombatLogQuickButtonFrame_Custom:SetAlpha(0.4)
		end
		resizeChatTabs(true)
	elseif wasFaneEnabled then
		wasFaneEnabled = false
		for tab in pairs(styledTabs) do
			restoreTab(tab)
			styledTabs[tab] = nil
		end
		if CombatLogQuickButtonFrame_Custom then
			CombatLogQuickButtonFrame_Custom:SetAlpha(1)
		end
		restoreDockedTabs()
		resizeChatTabs(false)
	end
end

local function onArtRegionShow(self)
	if getDB().hideBlizzardArtBar then
		if self.SetAlpha then
			self:SetAlpha(0)
		end
		if not InCombatLockdown() then
			self:Hide()
		end
	end
end

local function onArtRegionSetShown(self, shown)
	if shown and getDB().hideBlizzardArtBar then
		if self.SetAlpha then
			self:SetAlpha(0)
		end
		if not InCombatLockdown() then
			self:Hide()
		end
	end
end

local function ensureArtRegionHook(region)
	if not region or hookedArtRegions[region] then
		return
	end
	hookedArtRegions[region] = true

	if region.Show then
		hooksecurefunc(region, "Show", onArtRegionShow)
	end
	if region.SetShown then
		hooksecurefunc(region, "SetShown", onArtRegionSetShown)
	end
end

local function hidePoolDividers(pool, hide)
	if not pool or not pool.EnumerateActive then
		return
	end
	local inCombat = InCombatLockdown()
	for divider in pool:EnumerateActive() do
		if hide then
			if divider.SetAlpha then
				divider:SetAlpha(0)
			end
			if not inCombat and divider.Hide then
				divider:Hide()
			end
		else
			if divider.SetAlpha then
				divider:SetAlpha(1)
			end
			if not inCombat and divider.Show then
				divider:Show()
			end
		end
	end
end

local function ensureBlizzardArtBarHooks()
	if hookedBlizzardArtBar or not MainActionBar then
		return
	end
	hookedBlizzardArtBar = true

	if MainActionBar.UpdateEndCaps then
		hooksecurefunc(MainActionBar, "UpdateEndCaps", function()
			if getDB().hideBlizzardArtBar and applyBlizzardArtBar then
				applyBlizzardArtBar()
			end
		end)
	end

	if MainActionBar.UpdateDividers then
		hooksecurefunc(MainActionBar, "UpdateDividers", function(self)
			if getDB().hideBlizzardArtBar then
				hidePoolDividers(self.HorizontalDividersPool, true)
				hidePoolDividers(self.VerticalDividersPool, true)
			end
		end)
	end

	if MainActionBar.EndCaps then
		local leftCap = MainActionBar.EndCaps.LeftEndCap
		if leftCap and leftCap.UpdateVisibility then
			hooksecurefunc(leftCap, "UpdateVisibility", function()
				if getDB().hideBlizzardArtBar and applyBlizzardArtBar then
					applyBlizzardArtBar()
				end
			end)
		end
		local rightCap = MainActionBar.EndCaps.RightEndCap
		if rightCap and rightCap.UpdateVisibility then
			hooksecurefunc(rightCap, "UpdateVisibility", function()
				if getDB().hideBlizzardArtBar and applyBlizzardArtBar then
					applyBlizzardArtBar()
				end
			end)
		end
	end
end

applyBlizzardArtBar = function()
	local db = getDB()
	if not db.hideBlizzardArtBar and not wasHideBlizzardArtBar then
		return
	end
	if not MainActionBar then
		return
	end

	ensureBlizzardArtBarHooks()
	local inCombat = InCombatLockdown()

	if db.hideBlizzardArtBar then
		wasHideBlizzardArtBar = true
		if MainActionBar.BorderArt then
			ensureArtRegionHook(MainActionBar.BorderArt)
			MainActionBar.BorderArt:SetAlpha(0)
			MainActionBar.BorderArt:Hide()
		end
		if MainActionBar.EndCaps then
			ensureArtRegionHook(MainActionBar.EndCaps)
			MainActionBar.EndCaps:SetAlpha(0)
			if not inCombat then
				MainActionBar.EndCaps:Hide()
			else
				pendingLayout = true
			end
			if MainActionBar.EndCaps.LeftEndCap and MainActionBar.EndCaps.LeftEndCap.Texture then
				MainActionBar.EndCaps.LeftEndCap.Texture:SetAlpha(0)
			end
			if MainActionBar.EndCaps.RightEndCap and MainActionBar.EndCaps.RightEndCap.Texture then
				MainActionBar.EndCaps.RightEndCap.Texture:SetAlpha(0)
			end
		end
		hidePoolDividers(MainActionBar.HorizontalDividersPool, true)
		hidePoolDividers(MainActionBar.VerticalDividersPool, true)
	else
		wasHideBlizzardArtBar = false
		if MainActionBar.BorderArt then
			MainActionBar.BorderArt:SetAlpha(1)
			MainActionBar.BorderArt:SetShown(not MainActionBar.hideBarArt)
		end
		if MainActionBar.EndCaps then
			MainActionBar.EndCaps:SetAlpha(1)
			if MainActionBar.EndCaps.LeftEndCap and MainActionBar.EndCaps.LeftEndCap.Texture then
				MainActionBar.EndCaps.LeftEndCap.Texture:SetAlpha(1)
			end
			if MainActionBar.EndCaps.RightEndCap and MainActionBar.EndCaps.RightEndCap.Texture then
				MainActionBar.EndCaps.RightEndCap.Texture:SetAlpha(1)
			end
			if not inCombat then
				if MainActionBar.UpdateEndCaps then
					MainActionBar:UpdateEndCaps(MainActionBar.hideBarArt)
				end
				if MainActionBar.EndCaps.LeftEndCap and MainActionBar.EndCaps.LeftEndCap.UpdateVisibility then
					MainActionBar.EndCaps.LeftEndCap:UpdateVisibility()
				end
				if MainActionBar.EndCaps.RightEndCap and MainActionBar.EndCaps.RightEndCap.UpdateVisibility then
					MainActionBar.EndCaps.RightEndCap:UpdateVisibility()
				end
			else
				pendingLayout = true
			end
		end
		hidePoolDividers(MainActionBar.HorizontalDividersPool, false)
		hidePoolDividers(MainActionBar.VerticalDividersPool, false)
		if not inCombat and MainActionBar.UpdateDividers then
			MainActionBar:UpdateDividers()
		end
	end
end

local lastBorderTex, lastBorderSize

local function applyPanelStyle()
	local rawBgTex = getStyleVal("panelBgTexture")
	local bgFile = (type(rawBgTex) == "string" and rawBgTex ~= "") and rawBgTex or ns.DEFAULTS.panelBgTexture
	local borderTex = getStyleVal("panelBorderTexture")
	local borderSize = getStyleVal("panelBorderSize") or 16
	local hasBorder = (type(borderTex) == "string" and borderTex ~= "" and borderTex ~= "none")
	local effectiveBorderTex = hasBorder and borderTex or "none"
	local inset = hasBorder and max(1, math.floor(borderSize / 4)) or 0

	if lastBorderTex ~= effectiveBorderTex or lastBorderSize ~= borderSize then
		lastBorderTex = effectiveBorderTex
		lastBorderSize = borderSize

		if hasBorder then
			addon:SetBackdrop({
				edgeFile = borderTex,
				edgeSize = borderSize,
				tileEdge = true,
			})
		else
			addon:ClearBackdrop()
		end
	end

	bg:ClearAllPoints()
	bg:SetPoint("TOPLEFT", addon, "TOPLEFT", inset, -inset)
	bg:SetPoint("BOTTOMRIGHT", addon, "BOTTOMRIGHT", -inset, inset)
	if ns.IsSolidTexture and ns.IsSolidTexture(bgFile) then
		bg:SetColorTexture(1, 1, 1, 1)
	else
		bg:SetTexture(bgFile)
		bg:SetTexCoord(0, 1, 0, 1)
	end
	local bgR, bgG, bgB = ns.ParseHexRGB(getStyleVal("panelBgColor"), ns.DEFAULTS.panelBgColor)
	bg:SetAlpha(1)
	bg:SetVertexColor(bgR, bgG, bgB, getStyleVal("panelBgAlpha") or 1)

	if hasBorder then
		local brR, brG, brB = ns.ParseHexRGB(getStyleVal("panelBorderColor"), ns.DEFAULTS.panelBorderColor)
		addon:SetBackdropBorderColor(brR, brG, brB, getStyleVal("panelBorderAlpha") or 1)
	end

	fade:ClearAllPoints()
	fade:SetPoint("TOP", addon, "TOP", 0, -inset)
	fade:SetPoint("LEFT", addon, "LEFT", inset, 0)
	fade:SetPoint("RIGHT", addon, "RIGHT", -inset, 0)
	fade:SetPoint("BOTTOM", addon, "BOTTOM", 0, -25)

	if getStyleVal("panelGradientEnabled") then
		local rawGradTex = getStyleVal("panelGradientTexture")
		local gradTex = (type(rawGradTex) == "string" and rawGradTex ~= "") and rawGradTex or ns.DEFAULTS.panelGradientTexture
		local topR, topG, topB = ns.ParseHexRGB(getStyleVal("panelGradientTopColor"), ns.DEFAULTS.panelGradientTopColor)
		local botR, botG, botB = ns.ParseHexRGB(getStyleVal("panelGradientBottomColor"), ns.DEFAULTS.panelGradientBottomColor)
		if ns.IsSolidTexture and ns.IsSolidTexture(gradTex) then
			fade:SetColorTexture(1, 1, 1, 1)
		else
			fade:SetTexture(gradTex)
			fade:SetTexCoord(0, 1, 0, 1)
		end
		fade:SetAlpha(1)
		fade:SetVertexColor(1, 1, 1, 1)
		fade:SetBlendMode("ADD")
		gradMinColor:SetRGBA(botR, botG, botB, getStyleVal("panelGradientBottomAlpha") or 0)
		gradMaxColor:SetRGBA(topR, topG, topB, getStyleVal("panelGradientTopAlpha") or 1)
		fade:SetGradient("VERTICAL", gradMinColor, gradMaxColor)
		fade:Show()
	else
		fade:Hide()
	end
end

ns.ApplyPanelStyle = applyPanelStyle

function ns.ApplySettings()
	if not InCombatLockdown() and not addon:GetScript("OnUpdate") then
		addon:SetHeight(targetHeightForState(isExpanded))
	end
	applyPanelStyle()
	applyChatChrome()
	applyChatScrollbars()
	applyChatPositions()
	applyEditBoxPosition()
	ensureCombatLogEditBoxGuard()
	applyViewport()
	applyBlizzardArtBar()
	if ns.ApplyTabStyle then
		ns.ApplyTabStyle()
	end
	if syncSecureAttributes then
		syncSecureAttributes()
	end
end

local function installHooks()
	if hooksInstalled then
		return
	end
	hooksInstalled = true

	if type(SetUIVisibility) == "function" then
		hooksecurefunc("SetUIVisibility", function(visible)
			uiVisible = visible and true or false
			applyViewport()
			if syncSecureAttributes then
				syncSecureAttributes()
			end
		end)
	end

	if EditModeManagerFrame and EditModeManagerFrame.ExitEditMode then
		hooksecurefunc(EditModeManagerFrame, "ExitEditMode", function()
			applyChatPositions()
			applyBlizzardArtBar()
		end)
	end

	if type(FCF_UnDockFrame) == "function" then
		hooksecurefunc("FCF_UnDockFrame", function()
			applyChatPositions()
		end)
	end

	if type(FCF_DockFrame) == "function" then
		hooksecurefunc("FCF_DockFrame", function()
			applyChatPositions()
		end)
	end

	if type(FCF_RestorePositionAndDimensions) == "function" then
		hooksecurefunc("FCF_RestorePositionAndDimensions", function()
			if not isApplyingLayout then
				applyChatPositions()
			end
		end)
	end

	if type(FCF_OpenTemporaryWindow) == "function" then
		hooksecurefunc("FCF_OpenTemporaryWindow", function()
			if getDB().editBoxOnTop then
				applyEditBoxPosition()
			end
		end)
	end

	if type(FCF_OpenNewWindow) == "function" then
		hooksecurefunc("FCF_OpenNewWindow", function()
			applyChatChrome()
			applyChatScrollbars()
			applyChatPositions()
			applyEditBoxPosition()
			if ns.ApplyTabStyle then
				ns.ApplyTabStyle()
			end
		end)
	end

	if type(FCF_StopDragging) == "function" then
		hooksecurefunc("FCF_StopDragging", function()
			applyChatPositions()
		end)
	end

	if type(FCF_Close) == "function" then
		hooksecurefunc("FCF_Close", function(frame)
			if frame == ChatFrame4 then
				forcedUndockedChatFrame4 = false
			end
			if frame == ChatFrame4 or frame == ChatFrame2 then
				sharedSlotHidden[frame] = nil
				if sharedSlotSelected == frame then
					sharedSlotSelected = nil
				end
				applyChatPositions()
			end
		end)
	end

	if type(FCF_SetTabPosition) == "function" then
		hooksecurefunc("FCF_SetTabPosition", function(chatFrame)
			if isSharedSlotActive() and (chatFrame == ChatFrame2 or chatFrame == ChatFrame4) then
				positionSharedSlotTabs()
			elseif chatFrame == ChatFrame2 and shouldHideCombatLogQuickButtons() and ChatFrame2Tab then
				ChatFrame2Tab:ClearAllPoints()
				ChatFrame2Tab:SetPoint("BOTTOMLEFT", ChatFrame2, "TOPLEFT", 0, 3)
			end
		end)
	end

	if type(FCF_Tab_OnClick) == "function" then
		hooksecurefunc("FCF_Tab_OnClick", function(tab, button)
			if isSharedSlotActive() and (tab == ChatFrame2Tab or tab == ChatFrame4Tab) and (not button or button == "LeftButton") then
				sharedSlotSelected = (tab == ChatFrame2Tab) and ChatFrame2 or ChatFrame4
				applySharedSlotState()
			end
			if isFaneEnabled() then
				for _, t in ipairs(getAllChatTabs()) do
					applyTabTextColor(t)
				end
			end
		end)
	end

	ensureCombatLogQuickButtonsHook()
	ensureCombatLogEditBoxGuard()

	if ChatFrameUtil then
		if type(ChatFrameUtil.SetLastActiveWindow) == "function" then
			hooksecurefunc(ChatFrameUtil, "SetLastActiveWindow", function(editBox)
				if not redirectingCombatLogEditBox and editBox == getCombatLogEditBox() then
					redirectFromCombatLogEditBox(false)
				end
			end)
		end
		if type(ChatFrameUtil.ActivateChat) == "function" then
			hooksecurefunc(ChatFrameUtil, "ActivateChat", function(editBox)
				if not redirectingCombatLogEditBox and editBox == getCombatLogEditBox() then
					redirectFromCombatLogEditBox(true)
				end
			end)
		end
		if type(ChatFrameUtil.OpenChat) == "function" then
			hooksecurefunc(ChatFrameUtil, "OpenChat", function(text, chatFrame, desiredCursorPosition)
				if not redirectingCombatLogEditBox and (chatFrame == ChatFrame2 or ACTIVE_CHAT_EDIT_BOX == getCombatLogEditBox()) then
					redirectFromCombatLogEditBox(true, text, desiredCursorPosition)
				end
			end)
		end
	end
end

addon:RegisterEvent("ADDON_LOADED")
addon:RegisterEvent("PLAYER_LOGIN")
addon:RegisterEvent("EDIT_MODE_LAYOUTS_UPDATED")
addon:RegisterEvent("UPDATE_CHAT_WINDOWS")
addon:RegisterEvent("UPDATE_FLOATING_CHAT_WINDOWS")
addon:RegisterEvent("UI_SCALE_CHANGED")
addon:RegisterEvent("DISPLAY_SIZE_CHANGED")
addon:RegisterEvent("PLAYER_REGEN_DISABLED")
addon:RegisterEvent("PLAYER_REGEN_ENABLED")

addon:SetScript("OnEvent", function(self, event, arg1)
	if event == "ADDON_LOADED" then
		if arg1 == addonName then
			oPanelLoaded = true
			ns.InitDB()
			ns.RegisterSettings()
			isExpanded = ns.db.startExpanded
			self:SetHeight(targetHeightForState(isExpanded))
			applyPanelStyle()
			syncSecureAttributes()
			if C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded("Blizzard_CombatLog") then
				combatLogLoaded = true
			end
		elseif arg1 == "Blizzard_CombatLog" then
			combatLogLoaded = true
			if oPanelLoaded then
				ensureCombatLogQuickButtonsHook()
				applyChatPositions()
				applyCombatLogQuickButtons()
				if isFaneEnabled() and CombatLogQuickButtonFrame_Custom then
					CombatLogQuickButtonFrame_Custom:SetAlpha(0.4)
				end
			end
		end
		if oPanelLoaded and combatLogLoaded then
			self:UnregisterEvent("ADDON_LOADED")
		end
	elseif event == "PLAYER_LOGIN" then
		uiVisible = UIParent:IsShown()
		installHooks()
		markSmartNavigationIgnored()
		ns.ApplySettings()
		if C_Timer and C_Timer.After then
			C_Timer.After(0, ns.ApplySettings)
		end
	elseif event == "EDIT_MODE_LAYOUTS_UPDATED"
		or event == "UPDATE_CHAT_WINDOWS"
		or event == "UPDATE_FLOATING_CHAT_WINDOWS" then
		applyChatChrome()
		applyChatScrollbars()
		applyChatPositions()
		if event == "EDIT_MODE_LAYOUTS_UPDATED" then
			applyBlizzardArtBar()
		else
			applyEditBoxPosition()
			if ns.ApplyTabStyle then
				ns.ApplyTabStyle()
			end
		end
	elseif event == "UI_SCALE_CHANGED" or event == "DISPLAY_SIZE_CHANGED" then
		applyViewport()
		applyChatPositions()
		syncSecureAttributes()
	elseif event == "PLAYER_REGEN_DISABLED" then
		if self:GetScript("OnUpdate") then
			self:SetScript("OnUpdate", nil)
			self:SetHeight(animTargetHeight)
			if getDB().resizeViewport and uiVisible then
				applyViewport()
			end
		end
		syncSecureAttributes()
	elseif event == "PLAYER_REGEN_ENABLED" then
		markSmartNavigationIgnored()
		if pendingLayout then
			pendingLayout = false
			applyChatPositions()
			applyEditBoxPosition()
			applyBlizzardArtBar()
		end
		if pendingViewport then
			pendingViewport = false
			if not self:GetScript("OnUpdate") then
				self:SetHeight(targetHeightForState(isExpanded))
			end
			applyViewport()
		end
		if pendingSecureSync then
			pendingSecureSync = false
		end
		syncSecureAttributes()
	end
end)

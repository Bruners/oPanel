--[[-------------------------------------------------------------------------
  Copyright (c) 2006-2007, Trond A Ekseth.
  Copyright (c) 2026, Lasse Brun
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
local floor = math.floor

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
local animScaleRatio = 1
local animResizeViewport = false
local animTopMode = false
local animEdgeAdj = -8
local lastGradKey = nil
local origDockPoints = nil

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

local DM = ns.DM
local Tabs = ns.Tabs

local redirectingCombatLogEditBox = false
local hookedCombatLogEditBox = false
local slotSelected = { left2 = nil, center = nil, right2 = nil, right = nil }
local sharedSlotHidden = newWeakKeyTable()
local soloHiddenFrames = newWeakKeyTable()
local suppressedTabs = newWeakKeyTable()
local hookedSharedSlotFrames = newWeakKeyTable()
local isUpdatingSharedSlot = false
local oPanelLoaded = false
local combatLogLoaded = false
local damageMeterLoaded = false
local chatWindowUpdatePending = false

local SLOT_GAP = 8
local NON_LEFT_SLOTS = { "left2", "center", "right2", "right" }
local IS_NON_LEFT_SLOT = {
	left2 = true,
	center = true,
	right2 = true,
	right = true,
}

local leftActiveMeter = nil
local leftHiddenChatFrame = nil
local hookedChatMinimizeButtons = newWeakKeyTable()
local chatMinimizeButtonOwner = newWeakKeyTable()
local lockedChatFrames = newWeakKeyTable()
local hookedLockedChatFrames = newWeakKeyTable()

local applyViewport
local applyEditBoxPosition
local applyChatPositions
local applyChatButtons
local applyCombatLogQuickButtons
local applyBlizzardArtBar
local syncSecureAttributes

local refreshSlotTabsAppearance = Tabs.RefreshSlotTabsAppearance
local ensureDamageMeterTab = Tabs.EnsureDamageMeterTab
local styleDamageMeterTab = Tabs.StyleDamageMeterTab
local positionLeftDamageMeterTab = Tabs.PositionLeftDamageMeterTab
local isFaneEnabled = Tabs.IsFaneEnabled
local getAllChatTabs = Tabs.GetAllChatTabs
local applyTabTextColor = Tabs.ApplyTabTextColor
local positionAllSlotTabs
local getLDBPanelHeightBonus
local getFrameNonLeftSlot

local function targetHeightForState(expanded)
	local db = getDB()
	local bonus = getLDBPanelHeightBonus and getLDBPanelHeightBonus() or 0
	if expanded then
		return max(db.collapsedHeight, db.expandedHeight) + bonus
	end
	return min(db.collapsedHeight, db.expandedHeight) + bonus
end

local function onAnimationUpdate(self, elapsed)
	if InCombatLockdown() then
		animResizeViewport = false
		self:SetScript("OnUpdate", nil)
		pendingViewport = true
		return
	end
	animElapsed = animElapsed + (elapsed or 0)
	local mu = animDuration > 0 and min(1, animElapsed / animDuration) or 1
	local curH = cosineInterpolation(animStartHeight, animTargetHeight, mu)
	self:SetHeight(curH)
	if ns.Glass and ns.Glass.OnPanelHeightChanged then
		ns.Glass.OnPanelHeightChanged(curH, mu >= 1)
	end
	if animResizeViewport and uiVisible and WorldFrame then
		if animTopMode then
			WorldFrame:SetPoint("TOPLEFT", 0, -max(0, curH + animEdgeAdj) * animScaleRatio)
		else
			WorldFrame:SetPoint("BOTTOMRIGHT", 0, max(0, curH + animEdgeAdj) * animScaleRatio)
		end
	end
	if mu >= 1 then
		self:SetScript("OnUpdate", nil)
		animResizeViewport = false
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

local function getEdgeAdjustment(db)
	local edgeOff = db.panelEdgeOffset or 0
	return (edgeOff > 0) and (edgeOff - 3) or -8
end

--- Apply or update oPanel's root screen-edge anchor when position or offset changes.
--- @param db table Active SavedVariables or defaults table
function addon:ApplyRootAnchor(db)
	local pos = (db.panelPosition == "top") and "top" or "bottom"
	local edgeOff = db.panelEdgeOffset or 0
	if self._lastAnchorPos == pos and self._lastAnchorEdgeOff == edgeOff then
		return
	end
	self._lastAnchorPos = pos
	self._lastAnchorEdgeOff = edgeOff
	self:ClearAllPoints()
	self:SetPoint("LEFT", UIParent, "LEFT", -25, 0)
	self:SetPoint("RIGHT", UIParent, "RIGHT", 25, 0)
	if pos == "top" then
		self:SetPoint("TOP", UIParent, "TOP", 0, (edgeOff > 0) and -edgeOff or 5)
	else
		self:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, (edgeOff > 0) and edgeOff or -5)
	end
end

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

	local db = getDB()
	local edgeAdj = getEdgeAdjustment(db)
	local collapsedH = targetHeightForState(false)
	local expandedH = targetHeightForState(true)
	local uiScale = addon:GetEffectiveScale() or UIParent:GetEffectiveScale() or 1
	local wfScale = (WorldFrame and WorldFrame:GetEffectiveScale()) or 1
	local scaleRatio = uiScale / wfScale
	local collapsedWorld = max(0, collapsedH + edgeAdj) * scaleRatio
	local expandedWorld = max(0, expandedH + edgeAdj) * scaleRatio

	addon:SetAttribute("opanel-expanded", isExpanded and true or false)
	addon:SetAttribute("opanel-collapsed-h", collapsedH)
	addon:SetAttribute("opanel-expanded-h", expandedH)
	addon:SetAttribute("opanel-collapsed-world", collapsedWorld)
	addon:SetAttribute("opanel-expanded-world", expandedWorld)
	addon:SetAttribute("opanel-resize", (db.resizeViewport and uiVisible) and true or false)
	addon:SetAttribute("opanel-top", (db.panelPosition == "top") and true or false)
end

function addon:SyncAfterSecureToggle(expanded)
	isExpanded = expanded and true or false
	if applyCombatLogQuickButtons then
		applyCombatLogQuickButtons()
	end
	if DM then
		for idx = 1, 2 do
			if DM.GetManagedSlot(idx) then
				DM.ApplyCollapsedState(DM.GetWindow(idx), not isExpanded, nil, idx)
			end
		end
	end
	if applyChatPositions then
		applyChatPositions()
	end
	if ns.Glass and ns.Glass.OnPanelHeightChanged then
		ns.Glass.OnPanelHeightChanged(targetHeightForState(isExpanded), true)
	end
end

function addon:IsExpanded()
	return isExpanded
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
			local edgeWorld = expanded and self:GetAttribute("opanel-expanded-world") or self:GetAttribute("opanel-collapsed-world")
			if edgeWorld then
				wf:ClearAllPoints()
				if self:GetAttribute("opanel-top") then
					wf:SetPoint("TOPLEFT", nil, "TOPLEFT", 0, -edgeWorld)
					wf:SetPoint("BOTTOMRIGHT", nil, "BOTTOMRIGHT", 0, 0)
				else
					wf:SetPoint("TOPLEFT", nil, "TOPLEFT", 0, 0)
					wf:SetPoint("BOTTOMRIGHT", nil, "BOTTOMRIGHT", 0, edgeWorld)
				end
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
		if ns.Glass and ns.Glass.OnPanelHeightChanged then
			ns.Glass.OnPanelHeightChanged(animTargetHeight, true)
		end
		if db.resizeViewport and uiVisible and applyViewport then
			applyViewport()
		end
		return
	end

	animStartHeight = self:GetHeight() or targetHeightForState(not isExpanded)
	animElapsed = 0
	animTopMode = (db.panelPosition == "top")
	animEdgeAdj = getEdgeAdjustment(db)
	animResizeViewport = (db.resizeViewport and uiVisible and WorldFrame ~= nil and not (InCombatLockdown() and WorldFrame.IsProtected and WorldFrame:IsProtected())) and true or false
	if animResizeViewport then
		if WorldFrame.IsUserPlaced and WorldFrame:IsUserPlaced() then
			WorldFrame:SetUserPlaced(false)
		end
		local uiScale = self:GetEffectiveScale() or UIParent:GetEffectiveScale() or 1
		local wfScale = WorldFrame:GetEffectiveScale() or 1
		animScaleRatio = uiScale / wfScale
		WorldFrame:ClearAllPoints()
		if animTopMode then
			WorldFrame:SetPoint("TOPLEFT", 0, -max(0, animStartHeight + animEdgeAdj) * animScaleRatio)
			WorldFrame:SetPoint("BOTTOMRIGHT", 0, 0)
		else
			WorldFrame:SetPoint("TOPLEFT", 0, 0)
			WorldFrame:SetPoint("BOTTOMRIGHT", 0, max(0, animStartHeight + animEdgeAdj) * animScaleRatio)
		end
	end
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
if ns.XPBar and ns.XPBar.Init then
	ns.XPBar.Init(addon)
end
if ns.LDB and ns.LDB.Init then
	ns.LDB.Init(addon)
end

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
	local glassPresent = ns.Glass and ns.Glass.IsAddonPresent and ns.Glass.IsAddonPresent()
	for _, cf in ipairs(getChatFrames()) do
		if not (glassPresent and (cf == ChatFrame1 or cf.isDocked)) then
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
			if glassPresent and getFrameNonLeftSlot(cf) ~= nil then
				for _, bgKey in ipairs({ "leftBg", "centerBg", "rightBg" }) do
					local region = cf[bgKey]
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
								region:SetAlpha(1)
							end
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
	local glassPresent = ns.Glass and ns.Glass.IsAddonPresent and ns.Glass.IsAddonPresent()
	for _, cf in ipairs(getChatFrames()) do
		if not (glassPresent and (cf == ChatFrame1 or cf.isDocked)) then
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
	return ChatFrame2 ~= nil and not ChatFrame2.isDocked and IS_NON_LEFT_SLOT[anchor] == true
end

local getDamageMeterWindow = DM.GetWindow
local getDamageMeterManagedSlot = DM.GetManagedSlot
local canModifyFrameNow = DM.CanModifyNow

local slotFramesScratch = { left2 = {}, center = {}, right2 = {}, right = {} }

local function getSlotFrames(slot)
	local list = slotFramesScratch[slot]
	if not list then
		return nil
	end
	wipeTable(list)
	local db = getDB()
	if isCombatLogManagedByPanel() and db.combatLogAnchor == slot then
		list[#list + 1] = ChatFrame2
	end
	if ChatFrame4 and not ChatFrame4.isDocked and isChatFrameActive(ChatFrame4) and db.chatFrame4Anchor == slot then
		list[#list + 1] = ChatFrame4
	end
	for idx = 1, 2 do
		if getDamageMeterManagedSlot(idx) == slot then
			local dmWindow = getDamageMeterWindow(idx)
			if dmWindow then
				list[#list + 1] = dmWindow
			end
		end
	end
	return list
end

local function isSlotOccupiedForLDB(slot)
	if not IS_NON_LEFT_SLOT[slot] then
		return false
	end
	local db = getDB()
	if isCombatLogManagedByPanel() and db.combatLogAnchor == slot then
		return true
	end
	if ChatFrame4 and not ChatFrame4.isDocked and isChatFrameActive(ChatFrame4) and db.chatFrame4Anchor == slot then
		return true
	end
	for idx = 1, 2 do
		if getDamageMeterManagedSlot(idx) == slot and getDamageMeterWindow(idx) ~= nil then
			return true
		end
	end
	return false
end

local function getSlotWidth(slot)
	local db = getDB()
	if slot == "left" then
		return db.chatWidth or 460
	elseif slot == "left2" then
		return db.left2Width or 240
	elseif slot == "center" then
		return db.centerWidth or db.chatWidth or 460
	elseif slot == "right2" then
		return db.right2Width or 240
	elseif slot == "right" then
		return db.rightWidth or db.chatWidth or 460
	end
	return db.chatWidth or 460
end

--- Return combined left and right occupied side widths so overlays like the LDB bar stay clear.
--- @return number leftTotalWidth
--- @return number rightTotalWidth
function ns.GetPanelSideWidths()
	local leftW = getSlotWidth("left") + (isSlotOccupiedForLDB("left2") and (SLOT_GAP + getSlotWidth("left2")) or 0)
	local rightW = getSlotWidth("right") + (isSlotOccupiedForLDB("right2") and (SLOT_GAP + getSlotWidth("right2")) or 0)
	return leftW, rightW
end

local function getLDBBottomInset(slot)
	if ns.LDB and ns.LDB.GetSlotBottomInset then
		return ns.LDB.GetSlotBottomInset(slot)
	end
	return 0
end

getLDBPanelHeightBonus = function()
	if ns.LDB and ns.LDB.GetPanelHeightBonus then
		return ns.LDB.GetPanelHeightBonus(
			isSlotOccupiedForLDB("center"),
			isSlotOccupiedForLDB("right") or isSlotOccupiedForLDB("right2")
		)
	end
	return 0
end

getFrameNonLeftSlot = function(frame)
	if not frame then
		return nil
	end
	local db = getDB()
	if frame == ChatFrame2 and isCombatLogManagedByPanel() then
		return db.combatLogAnchor
	end
	if frame == ChatFrame4 and not ChatFrame4.isDocked and isChatFrameActive(ChatFrame4) and IS_NON_LEFT_SLOT[db.chatFrame4Anchor] then
		return db.chatFrame4Anchor
	end
	local dmCh = DM.GetChannelForWindow and DM.GetChannelForWindow(frame)
	if dmCh then
		local dmSlot = getDamageMeterManagedSlot(dmCh)
		if dmSlot and IS_NON_LEFT_SLOT[dmSlot] then
			return dmSlot
		end
	end
	return nil
end

local function getTabForSlotFrame(frame)
	if frame == ChatFrame2 then
		return ChatFrame2Tab
	end
	if frame == ChatFrame4 then
		return ChatFrame4Tab
	end
	local dmCh = DM.GetChannelForWindow and DM.GetChannelForWindow(frame)
	if dmCh and ensureDamageMeterTab then
		return ensureDamageMeterTab(dmCh)
	end
	return nil
end

local function isSlotTabbed(slot)
	local frames = getSlotFrames(slot)
	if not frames or #frames == 0 then
		return false
	end
	if #frames >= 2 then
		return true
	end
	return DM.GetChannelForWindow ~= nil and DM.GetChannelForWindow(frames[1]) ~= nil
end

local function isFrameInSharedSlot(frame)
	local slot = getFrameNonLeftSlot(frame)
	if not slot then
		return false, nil
	end
	local frames = getSlotFrames(slot)
	return (frames and #frames >= 2) or false, slot
end

local setTabSuppressed, shouldShowTabForFrame, isGroupedSoloSlot, clearSoloHiddenAndTab, positionSlotTabs
do
	local hookedSuppressedTabs = newWeakKeyTable()

	local function onSuppressedTabShow(self)
		if suppressedTabs[self] then
			if self.SetAlpha then
				self:SetAlpha(0)
			end
			if self.Hide and canModifyFrameNow(self) then
				self:Hide()
			end
		end
	end

	local function onSuppressedTabSetShown(self, shown)
		if shown and suppressedTabs[self] then
			if self.SetAlpha then
				self:SetAlpha(0)
			end
			if self.Hide and canModifyFrameNow(self) then
				self:Hide()
			end
		end
	end

	setTabSuppressed = function(tab, suppress)
		if not tab then
			return
		end
		if suppress then
			suppressedTabs[tab] = true
			if not hookedSuppressedTabs[tab] then
				hookedSuppressedTabs[tab] = true
				if tab.Show then
					hooksecurefunc(tab, "Show", onSuppressedTabShow)
				end
				if tab.SetShown then
					hooksecurefunc(tab, "SetShown", onSuppressedTabSetShown)
				end
			end
			if tab.SetAlpha then
				tab:SetAlpha(0)
			end
			if tab.Hide and canModifyFrameNow(tab) then
				tab:Hide()
			end
		elseif suppressedTabs[tab] then
			suppressedTabs[tab] = nil
			if tab.SetAlpha then
				tab:SetAlpha(1)
			end
			if tab.Show and canModifyFrameNow(tab) then
				tab:Show()
			end
		end
	end

	clearSoloHiddenAndTab = function(frame)
		if not frame then
			return
		end
		soloHiddenFrames[frame] = nil
		setTabSuppressed(getTabForSlotFrame(frame), false)
	end

	local function getTabVisOverrideForFrame(frame)
		local db = getDB()
		if frame == ChatFrame2 then
			return db.tabVisCombatLog or "auto"
		end
		if frame == ChatFrame4 then
			return db.tabVisChatFrame4 or "auto"
		end
		local dmCh = DM.GetChannelForWindow and DM.GetChannelForWindow(frame)
		if dmCh == 1 then
			return db.tabVisMeter1 or "auto"
		elseif dmCh == 2 then
			return db.tabVisMeter2 or "auto"
		end
		return "auto"
	end

	shouldShowTabForFrame = function(frame, slot, isShared)
		if isShared then
			return true
		end
		local vis = getTabVisOverrideForFrame(frame)
		if vis == "hide" then
			return false
		end
		if vis == "show" then
			return true
		end
		return (getDB().soloTabMode or "show") ~= "hide"
	end

	isGroupedSoloSlot = function(slot, frames)
		if (getDB().soloTabMode or "show") ~= "group" then
			return false
		end
		if slot ~= "left2" and slot ~= "right2" then
			return false
		end
		if not frames or #frames ~= 1 then
			return false
		end
		return shouldShowTabForFrame(frames[1], slot, false)
	end

	local function isUsableAnchorTab(tab)
		return tab ~= nil and not suppressedTabs[tab] and tab.IsShown and tab:IsShown() and tab.GetRight ~= nil
	end

	local function getRightmostLeftTab()
		local bestTab = nil
		local bestRight = -1
		if GENERAL_CHAT_DOCK then
			local docked = (FCFDock_GetChatFrames and FCFDock_GetChatFrames(GENERAL_CHAT_DOCK)) or GENERAL_CHAT_DOCK.DOCKED_CHAT_FRAMES or {}
			for _, cf in ipairs(docked) do
				local name = cf and cf.GetName and cf:GetName()
				local t = name and _G[name .. "Tab"]
				if isUsableAnchorTab(t) then
					local r = t:GetRight()
					if r and r > bestRight then
						bestRight = r
						bestTab = t
					end
				end
			end
		end
		for idx = 1, 2 do
			if getDamageMeterManagedSlot(idx) == "left" then
				local t = DM.GetTab and DM.GetTab(idx)
				if isUsableAnchorTab(t) then
					local r = t:GetRight()
					if r and r > bestRight then
						bestRight = r
						bestTab = t
					end
				end
			end
		end
		if bestTab then
			return bestTab
		end
		return isUsableAnchorTab(ChatFrame1Tab) and ChatFrame1Tab or nil
	end

	local function getRightmostSlotTab(outerSlot)
		local frames = getSlotFrames(outerSlot)
		if not frames then
			return nil
		end
		local bestTab = nil
		local bestRight = -1
		for i = 1, #frames do
			local t = getTabForSlotFrame(frames[i])
			if isUsableAnchorTab(t) then
				local r = t:GetRight()
				if r and r > bestRight then
					bestRight = r
					bestTab = t
				end
			end
		end
		return bestTab
	end

	positionSlotTabs = function(slot)
		local frames = getSlotFrames(slot)
		if not frames or #frames == 0 then
			return
		end
		local onTop = (getDB().panelPosition == "top")
		local isShared = (#frames >= 2)
		if isGroupedSoloSlot(slot, frames) then
			local tab = getTabForSlotFrame(frames[1])
			if tab and not suppressedTabs[tab] then
				local anchorTab = (slot == "left2") and getRightmostLeftTab() or getRightmostSlotTab("right")
				if anchorTab and anchorTab ~= tab then
					tab:ClearAllPoints()
					if onTop then
						tab:SetPoint("TOPLEFT", anchorTab, "TOPRIGHT", 0, 0)
					else
						tab:SetPoint("BOTTOMLEFT", anchorTab, "BOTTOMRIGHT", 0, 0)
					end
					return
				end
			end
		end

		local firstCh = DM.GetChannelForWindow and DM.GetChannelForWindow(frames[1])
		if not isShared and not firstCh then
			local solo = frames[1]
			if solo == ChatFrame2 and ChatFrame2Tab and not suppressedTabs[ChatFrame2Tab] then
				if ChatFrame2.isDocked == false and isCombatLogManagedByPanel() then
					if (getDB().combatLogAnchor == slot) then
						if onTop then
							ChatFrame2Tab:ClearAllPoints()
							ChatFrame2Tab:SetPoint("TOPLEFT", ChatFrame2, "BOTTOMLEFT", 0, -3)
						elseif not isExpanded or slotSelected[slot] then
							ChatFrame2Tab:ClearAllPoints()
							ChatFrame2Tab:SetPoint("BOTTOMLEFT", ChatFrame2, "TOPLEFT", 0, 3)
						elseif FCF_SetTabPosition then
							FCF_SetTabPosition(ChatFrame2, 0)
						end
					end
				end
			elseif solo == ChatFrame4 and ChatFrame4Tab and not suppressedTabs[ChatFrame4Tab] then
				if onTop then
					ChatFrame4Tab:ClearAllPoints()
					ChatFrame4Tab:SetPoint("TOPLEFT", ChatFrame4, "BOTTOMLEFT", 0, -3)
				elseif FCF_SetTabPosition then
					FCF_SetTabPosition(ChatFrame4, 0)
				end
			end
			return
		end

		local anchorRef = nil
		for i = 1, #frames do
			local f = frames[i]
			if f == ChatFrame4 or (DM.GetChannelForWindow and DM.GetChannelForWindow(f) ~= nil) then
				anchorRef = f
				break
			end
		end
		anchorRef = anchorRef or frames[1]
		if not anchorRef then
			return
		end

		local anchorCh = DM.GetChannelForWindow and DM.GetChannelForWindow(anchorRef)
		local dmTopInset = (not onTop and anchorCh and DM.GetTopInset) and DM.GetTopInset(anchorRef, not isExpanded, anchorCh) or 0
		local tabOffsetY
		if ns.Glass and ns.Glass.IsTabStyleActive and ns.Glass.IsTabStyleActive() then
			if onTop then
				tabOffsetY = isExpanded and 5 or 7
			else
				tabOffsetY = anchorCh and (dmTopInset + (isExpanded and -1 or 1)) or (isExpanded and 5 or 7)
			end
		else
			tabOffsetY = (not onTop and anchorCh) and (dmTopInset - 3) or 3
		end
		local prevTab = nil
		for i = 1, #frames do
			local t = getTabForSlotFrame(frames[i])
			if t and not suppressedTabs[t] then
				t:ClearAllPoints()
				if not prevTab then
					if onTop then
						t:SetPoint("TOPLEFT", anchorRef, "BOTTOMLEFT", 0, -tabOffsetY)
					else
						t:SetPoint("BOTTOMLEFT", anchorRef, "TOPLEFT", 0, tabOffsetY)
					end
				else
					if onTop then
						t:SetPoint("TOPLEFT", prevTab, "TOPRIGHT", 0, 0)
					else
						t:SetPoint("BOTTOMLEFT", prevTab, "BOTTOMRIGHT", 0, 0)
					end
				end
				prevTab = t
			end
		end
	end

	positionAllSlotTabs = function()
		if InCombatLockdown() then
			return
		end
		if positionLeftDamageMeterTab then
			for idx = 1, 2 do
				if getDamageMeterManagedSlot(idx) == "left" then
					positionLeftDamageMeterTab(idx)
				end
			end
		end
		positionSlotTabs("right")
		positionSlotTabs("right2")
		positionSlotTabs("center")
		positionSlotTabs("left2")
	end
end

local function isCombatLogHiddenBySlot()
	if ChatFrame2 and ChatFrame2.isDocked and (getDamageMeterManagedSlot(1) == "left" or getDamageMeterManagedSlot(2) == "left") and leftActiveMeter ~= nil then
		return true
	end
	if soloHiddenFrames[ChatFrame2] then
		return true
	end
	local shared, slot = isFrameInSharedSlot(ChatFrame2)
	if shared and slot and slotSelected[slot] and slotSelected[slot] ~= ChatFrame2 then
		return true
	end
	return false
end

local function shouldHideCombatLogQuickButtons()
	if isCombatLogHiddenBySlot() then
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
		if isCombatLogHiddenBySlot() then
			local qbf = getCombatLogQuickButtonFrame()
			if qbf then
				qbf:Hide()
			end
		end
		return
	end

	local clSlot = getDB().combatLogAnchor
	local clFrames = getSlotFrames(clSlot)
	local clGrouped = isGroupedSoloSlot(clSlot, clFrames)
	local qbf = getCombatLogQuickButtonFrame()
	local onTop = (getDB().panelPosition == "top")
	if shouldHideCombatLogQuickButtons() then
		if qbf then
			qbf:Hide()
		end
		if isSlotTabbed(clSlot) or clGrouped then
			positionSlotTabs(clSlot)
		elseif ChatFrame2Tab and ChatFrame2 and not suppressedTabs[ChatFrame2Tab] then
			ChatFrame2Tab:ClearAllPoints()
			if onTop then
				ChatFrame2Tab:SetPoint("TOPLEFT", ChatFrame2, "BOTTOMLEFT", 0, -3)
			else
				ChatFrame2Tab:SetPoint("BOTTOMLEFT", ChatFrame2, "TOPLEFT", 0, 3)
			end
		end
	else
		if qbf and ChatFrame2 and ChatFrame2:IsShown() then
			qbf:Show()
		end
		if ChatFrame2 and FloatingChatFrame_UpdateBackgroundAnchors then
			FloatingChatFrame_UpdateBackgroundAnchors(ChatFrame2)
		end
		if isSlotTabbed(clSlot) or clGrouped then
			positionSlotTabs(clSlot)
		elseif ChatFrame2 and not suppressedTabs[ChatFrame2Tab] then
			if onTop and ChatFrame2Tab then
				ChatFrame2Tab:ClearAllPoints()
				ChatFrame2Tab:SetPoint("TOPLEFT", ChatFrame2, "BOTTOMLEFT", 0, -3)
			elseif FCF_SetTabPosition then
				FCF_SetTabPosition(ChatFrame2, 0)
			end
		end
	end
end

local function shouldHideManagedFrame(frame)
	if not frame then
		return false
	end
	if soloHiddenFrames[frame] then
		return true
	end
	local dmCh = DM.GetChannelForWindow and DM.GetChannelForWindow(frame)
	if dmCh and getDamageMeterManagedSlot(dmCh) == "left" then
		return leftActiveMeter ~= dmCh
	end
	local shared, slot = isFrameInSharedSlot(frame)
	if shared and slot and slotSelected[slot] then
		return frame ~= slotSelected[slot]
	end
	return false
end

local function onSharedSlotFrameShow(self)
	if not isUpdatingSharedSlot and shouldHideManagedFrame(self) and canModifyFrameNow(self) then
		self:Hide()
	end
end

local function onSharedSlotFrameSetShown(self, shown)
	if shown and not isUpdatingSharedSlot and shouldHideManagedFrame(self) and canModifyFrameNow(self) then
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
		if not cf.isDocked and canModifyFrameNow(cf) then
			cf:Show()
		end
	end
end

local function applySlotTabStateSingle(only, slot, ch)
	local showTab = shouldShowTabForFrame(only, slot, false)
	local grouped = ((getDB().soloTabMode or "show") == "group") and (slot == "left2" or slot == "right2") and showTab
	if not grouped then
		soloHiddenFrames[only] = nil
	else
		ensureSharedSlotShowHook(only)
	end

	if soloHiddenFrames[only] then
		sharedSlotHidden[only] = true
		if canModifyFrameNow(only) then
			only:Hide()
		elseif InCombatLockdown() then
			pendingLayout = true
		end
	else
		sharedSlotHidden[only] = nil
		if canModifyFrameNow(only) then
			only:Show()
		elseif InCombatLockdown() then
			pendingLayout = true
		end
	end

	local tab = getTabForSlotFrame(only)
	if tab then
		if showTab then
			setTabSuppressed(tab, false)
			if canModifyFrameNow(tab) then
				tab:Show()
			end
			if ch then
				if styleDamageMeterTab then
					styleDamageMeterTab(ch)
				end
			elseif ns.Glass and ns.Glass.IsTabStyleActive and ns.Glass.IsTabStyleActive() then
				ns.Glass.SyncExternalChatTab(tab, not soloHiddenFrames[only], true)
			elseif isFaneEnabled and isFaneEnabled() then
				if applyTabTextColor then
					applyTabTextColor(tab)
				end
			elseif FCFTab_UpdateColors then
				FCFTab_UpdateColors(tab, not soloHiddenFrames[only])
			end
		else
			setTabSuppressed(tab, true)
		end
	end

	if only == ChatFrame2 then
		applyCombatLogQuickButtons()
	end
	if not InCombatLockdown() then
		positionSlotTabs(slot)
	end
end

local function applySlotTabStateShared(frames, active, slot)
	local hasCombatLog = false
	for i = 1, #frames do
		local f = frames[i]
		soloHiddenFrames[f] = nil
		if f == ChatFrame2 then
			hasCombatLog = true
		end
		if f == active then
			sharedSlotHidden[f] = nil
			if canModifyFrameNow(f) then
				f:Show()
			elseif InCombatLockdown() then
				pendingLayout = true
			end
		else
			sharedSlotHidden[f] = true
			if canModifyFrameNow(f) then
				f:Hide()
			elseif InCombatLockdown() then
				pendingLayout = true
			end
		end
		local t = getTabForSlotFrame(f)
		if t then
			setTabSuppressed(t, false)
			if canModifyFrameNow(t) then
				t:Show()
			end
		end
	end

	if not InCombatLockdown() then
		positionSlotTabs(slot)
	end
	if hasCombatLog then
		applyCombatLogQuickButtons()
	end
	if refreshSlotTabsAppearance then
		refreshSlotTabsAppearance(frames, active)
	end
end

local function applySlotTabState(slot)
	local frames = getSlotFrames(slot)

	if not frames or #frames < 2 then
		slotSelected[slot] = nil
		if frames and #frames == 1 then
			local only = frames[1]
			local ch = DM.GetChannelForWindow and DM.GetChannelForWindow(only)
			isUpdatingSharedSlot = true
			local ok, err = pcall(applySlotTabStateSingle, only, slot, ch)
			isUpdatingSharedSlot = false
			if not ok then
				error(err)
			end
		end
		return
	end

	local validSelected = false
	for i = 1, #frames do
		ensureSharedSlotShowHook(frames[i])
		if frames[i] == slotSelected[slot] then
			validSelected = true
		end
	end
	if not validSelected then
		slotSelected[slot] = frames[1]
	end

	local active = slotSelected[slot]

	isUpdatingSharedSlot = true
	local ok, err = pcall(applySlotTabStateShared, frames, active, slot)
	isUpdatingSharedSlot = false
	if not ok then
		error(err)
	end
end

local leftMetersScratch = { {}, {} }

local function applyLeftDamageMeterStateBody(leftMeters, count)
	local glassDocked = ns.Glass and ns.Glass.IsDocked and ns.Glass.IsDocked()
	if leftActiveMeter ~= nil then
		if glassDocked then
			ns.Glass.SetVisible(false)
		else
			local selectedLeft = (GENERAL_CHAT_DOCK and FCFDock_GetSelectedWindow and FCFDock_GetSelectedWindow(GENERAL_CHAT_DOCK)) or ChatFrame1
			if selectedLeft and selectedLeft ~= leftHiddenChatFrame then
				if leftHiddenChatFrame and canModifyFrameNow(leftHiddenChatFrame) then
					leftHiddenChatFrame:Show()
				end
				leftHiddenChatFrame = selectedLeft
			end
			if leftHiddenChatFrame and canModifyFrameNow(leftHiddenChatFrame) then
				leftHiddenChatFrame:Hide()
			end
		end
		local qbf = getCombatLogQuickButtonFrame()
		if qbf then
			qbf:Hide()
		end
		for i = 1, count do
			local m = leftMeters[i]
			if m.idx == leftActiveMeter then
				sharedSlotHidden[m.win] = nil
				if canModifyFrameNow(m.win) then
					m.win:Show()
				elseif InCombatLockdown() then
					pendingLayout = true
				end
			else
				sharedSlotHidden[m.win] = true
				if canModifyFrameNow(m.win) then
					m.win:Hide()
				elseif InCombatLockdown() then
					pendingLayout = true
				end
			end
		end
	else
		for i = 1, count do
			local m = leftMeters[i]
			sharedSlotHidden[m.win] = true
			if canModifyFrameNow(m.win) then
				m.win:Hide()
			elseif InCombatLockdown() then
				pendingLayout = true
			end
		end
		if glassDocked then
			ns.Glass.SetVisible(true)
		elseif leftHiddenChatFrame and canModifyFrameNow(leftHiddenChatFrame) then
			leftHiddenChatFrame:Show()
		end
		leftHiddenChatFrame = nil
	end
end

local function applyLeftDamageMeterState()
	local count = 0
	local activeValid = false
	for idx = 1, 2 do
		if getDamageMeterManagedSlot(idx) == "left" then
			local win = getDamageMeterWindow(idx)
			if win then
				count = count + 1
				local entry = leftMetersScratch[count]
				entry.idx = idx
				entry.win = win
				if idx == leftActiveMeter then
					activeValid = true
				end
			end
		end
	end
	if not activeValid then
		leftActiveMeter = nil
	end

	if count == 0 then
		if leftActiveMeter ~= nil or leftHiddenChatFrame then
			leftActiveMeter = nil
			if ns.Glass and ns.Glass.IsDocked and ns.Glass.IsDocked() then
				ns.Glass.SetVisible(true)
			elseif leftHiddenChatFrame and canModifyFrameNow(leftHiddenChatFrame) then
				leftHiddenChatFrame:Show()
			end
			leftHiddenChatFrame = nil
		end
		return
	end

	for i = 1, count do
		local m = leftMetersScratch[i]
		ensureSharedSlotShowHook(m.win)
		local dmTab = ensureDamageMeterTab and ensureDamageMeterTab(m.idx)
		if dmTab then
			dmTab:Show()
		end
	end

	isUpdatingSharedSlot = true
	local ok, err = pcall(applyLeftDamageMeterStateBody, leftMetersScratch, count)
	isUpdatingSharedSlot = false
	if not ok then
		error(err)
	end

	for i = 1, count do
		local m = leftMetersScratch[i]
		if not InCombatLockdown() and positionLeftDamageMeterTab then
			positionLeftDamageMeterTab(m.idx)
		end
		if styleDamageMeterTab then
			styleDamageMeterTab(m.idx)
		end
	end
	if refreshSlotTabsAppearance and GENERAL_CHAT_DOCK then
		local docked = (FCFDock_GetChatFrames and FCFDock_GetChatFrames(GENERAL_CHAT_DOCK)) or GENERAL_CHAT_DOCK.DOCKED_CHAT_FRAMES
		if docked then
			local selectedLeft = (leftActiveMeter == nil) and ((FCFDock_GetSelectedWindow and FCFDock_GetSelectedWindow(GENERAL_CHAT_DOCK)) or ChatFrame1) or nil
			refreshSlotTabsAppearance(docked, selectedLeft)
		end
	end
end

local applyChatMinimizeButton
do
local function isChatMinimizeButtonSuppressed(btn)
	local cf = chatMinimizeButtonOwner[btn]
	return cf ~= nil and getFrameNonLeftSlot(cf) ~= nil
end

local function onChatMinimizeButtonShow(self)
	if isChatMinimizeButtonSuppressed(self) then
		if self.SetAlpha then
			self:SetAlpha(0)
		end
		if self.Hide then
			self:Hide()
		end
	end
end

local function onChatMinimizeButtonSetShown(self, shown)
	if shown and isChatMinimizeButtonSuppressed(self) then
		if self.SetAlpha then
			self:SetAlpha(0)
		end
		if self.Hide then
			self:Hide()
		end
	end
end

local function toggleChatMinimizeButton(cf, btn, hide)
	if not btn then
		return
	end
	chatMinimizeButtonOwner[btn] = cf
	if hide then
		if not hookedChatMinimizeButtons[btn] then
			hookedChatMinimizeButtons[btn] = true
			if btn.Show then
				hooksecurefunc(btn, "Show", onChatMinimizeButtonShow)
			end
			if btn.SetShown then
				hooksecurefunc(btn, "SetShown", onChatMinimizeButtonSetShown)
			end
		end
		if btn.SetAlpha then
			btn:SetAlpha(0)
		end
		if btn.Hide then
			btn:Hide()
		end
	else
		if btn.SetAlpha then
			btn:SetAlpha(1)
		end
		if btn.Show and cf and not cf.isDocked and cf:IsShown() then
			btn:Show()
		end
	end
end

applyChatMinimizeButton = function(cf)
	if not cf then
		return
	end
	local name = cf.GetName and cf:GetName()
	local hide = getFrameNonLeftSlot(cf) ~= nil
	toggleChatMinimizeButton(cf, cf.minimizeButton, hide)
	if name then
		toggleChatMinimizeButton(cf, _G[name .. "ButtonFrameMinimizeButton"], hide)
		toggleChatMinimizeButton(cf, _G[name .. "MinimizeButton"], hide)
	end
end
end

local function restoreDamageMeter(channelIdx)
	if channelIdx == nil then
		for idx = 1, 2 do
			local win = getDamageMeterWindow(idx)
			if win then
				soloHiddenFrames[win] = nil
			end
			setTabSuppressed(DM.GetTab and DM.GetTab(idx), false)
		end
	else
		local win = getDamageMeterWindow(channelIdx)
		if win then
			soloHiddenFrames[win] = nil
		end
		setTabSuppressed(DM.GetTab and DM.GetTab(channelIdx), false)
	end
	if channelIdx == nil or leftActiveMeter == channelIdx then
		leftActiveMeter = nil
	end
	if (channelIdx == nil or (getDamageMeterManagedSlot(1) ~= "left" and getDamageMeterManagedSlot(2) ~= "left")) and leftHiddenChatFrame then
		if canModifyFrameNow(leftHiddenChatFrame) then
			leftHiddenChatFrame:Show()
		end
		leftHiddenChatFrame = nil
	end
	if (channelIdx == nil or (getDamageMeterManagedSlot(1) ~= "left" and getDamageMeterManagedSlot(2) ~= "left"))
		and ns.Glass and ns.Glass.IsDocked and ns.Glass.IsDocked() then
		ns.Glass.SetVisible(true)
	end
	if DM.Restore(sharedSlotHidden, channelIdx) then
		pendingLayout = true
	end
end

local function applySharedSlotState()
	local hideBg = getDB().hideDamageMeterBackground == true
	for idx = 1, 2 do
		if not getDamageMeterManagedSlot(idx) then
			restoreDamageMeter(idx)
		else
			local dmWindow = getDamageMeterWindow(idx)
			DM.ApplyBackground(dmWindow, hideBg, nil, idx)
			DM.ApplyControls(dmWindow, true, nil, idx)
			DM.ApplyHeaderStyle(dmWindow, true, idx)
			DM.ApplyCollapsedState(dmWindow, not isExpanded, nil, idx)
		end
	end
	applyChatMinimizeButton(ChatFrame2)
	applyChatMinimizeButton(ChatFrame4)

	if not getFrameNonLeftSlot(ChatFrame2) then
		clearSoloHiddenAndTab(ChatFrame2)
		restoreSharedSlotFrame(ChatFrame2)
	end
	if not getFrameNonLeftSlot(ChatFrame4) then
		clearSoloHiddenAndTab(ChatFrame4)
		restoreSharedSlotFrame(ChatFrame4)
	end

	applyLeftDamageMeterState()
	applySlotTabState("right")
	applySlotTabState("right2")
	applySlotTabState("center")
	applySlotTabState("left2")
	if not InCombatLockdown() and positionAllSlotTabs then
		positionAllSlotTabs()
	end
end

local function anchorChatFrame(cf, point, offsetX, width, topOffset, bottomOffset)
	if not cf then
		return
	end
	cf:SetClampedToScreen(false)
	cf:SetWidth(width)
	cf:ClearAllPoints()
	cf:SetPoint("BOTTOM", addon, "BOTTOM", 0, bottomOffset or 8)
	cf:SetPoint("TOP", addon, "TOP", 0, topOffset or -6)
	cf:SetPoint(point, addon, point, offsetX, 0)
	if FCF_SetLocked then
		FCF_SetLocked(cf, true)
	end
end

local ANCHOR_SLOTS = {
	left = { point = "LEFT", offset = 28 },
	left2 = { point = "LEFT", offset = 496 },
	center = { point = "CENTER", offset = 0 },
	right2 = { point = "RIGHT", offset = -496 },
	right = { point = "RIGHT", offset = -28 },
}

local function refreshAnchorSlots()
	ANCHOR_SLOTS.left.offset = 28
	ANCHOR_SLOTS.left2.offset = 28 + getSlotWidth("left") + SLOT_GAP
	ANCHOR_SLOTS.center.offset = 0
	ANCHOR_SLOTS.right.offset = -28
	ANCHOR_SLOTS.right2.offset = -(28 + getSlotWidth("right") + SLOT_GAP)
end

local function anchorChatFrameSlot(cf, slot, topOffset)
	local cfg = ANCHOR_SLOTS[slot]
	if not cfg then
		return false
	end
	local db = getDB()
	local ldbInset = getLDBBottomInset(slot)
	local pad = db.panelContentPadding or 0
	local onTop = (db.panelPosition == "top")
	local topBleedPad = (onTop and (db.panelEdgeOffset or 0) == 0) and 4 or 0
	if onTop then
		anchorChatFrame(cf, cfg.point, cfg.offset, getSlotWidth(slot), (topOffset or -6) - topBleedPad - pad - ldbInset, 8 + pad)
	else
		anchorChatFrame(cf, cfg.point, cfg.offset, getSlotWidth(slot), (topOffset or -6) - pad, ((ldbInset > 0) and (6 + ldbInset) or 8) + pad)
	end
	return true
end

local function anchorDamageMeterSlot(dmWindow, slot, width, channelIdx)
	local db = getDB()
	local ldbInset = getLDBBottomInset(slot)
	local pad = db.panelContentPadding or 0
	local onTop = (db.panelPosition == "top")
	local topBleedPad = (onTop and (db.panelEdgeOffset or 0) == 0) and 4 or 0
	local bottomOffset, extraTopOffset
	if onTop then
		bottomOffset = 4 + pad
		extraTopOffset = ((ldbInset > 0) and (5 + ldbInset) or 0) + topBleedPad + pad
	else
		bottomOffset = ((ldbInset > 0) and (5 + ldbInset) or 4) + pad
		extraTopOffset = pad
	end
	local anchored, deferred = DM.AnchorToSlot(addon, dmWindow, slot, width, ANCHOR_SLOTS, sharedSlotHidden, bottomOffset, channelIdx, extraTopOffset)
	if deferred then
		pendingLayout = true
	end
	return anchored
end

local function isChatFrameManagedByPanel(cf)
	if not cf then
		return false
	end
	if cf == ChatFrame1 then
		return true
	end
	local db = getDB()
	if cf == ChatFrame2 then
		return db.combatLogAnchor ~= "none"
	end
	if cf == ChatFrame4 then
		return db.chatFrame4Anchor ~= "none"
	end
	return false
end

local function onManagedChatStartMoving(self)
	if isChatFrameManagedByPanel(self) and not InCombatLockdown() then
		if self.StopMovingOrSizing then
			self:StopMovingOrSizing()
		end
		if applyChatPositions then
			applyChatPositions()
		end
	end
end

local function applyChatFrameLock(cf, lock)
	if not cf or InCombatLockdown() then
		return
	end
	local name = cf.GetName and cf:GetName()
	local tab = name and _G[name .. "Tab"]
	if lock then
		lockedChatFrames[cf] = true
		if FCF_SetLocked then
			FCF_SetLocked(cf, true)
		end
		if cf.SetMovable then
			cf:SetMovable(false)
		end
		if tab and tab.RegisterForDrag then
			tab:RegisterForDrag()
		end
		if not hookedLockedChatFrames[cf] and cf.StartMoving then
			hookedLockedChatFrames[cf] = true
			hooksecurefunc(cf, "StartMoving", onManagedChatStartMoving)
		end
	elseif lockedChatFrames[cf] then
		lockedChatFrames[cf] = nil
		if cf.SetMovable then
			cf:SetMovable(true)
		end
		if tab and tab.RegisterForDrag then
			tab:RegisterForDrag("LeftButton")
		end
	end
end

local function applyChatPositionsBody(db)
	refreshAnchorSlots()
	local didChangeDock = false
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

	local pad = db.panelContentPadding or 0
	local onTop = (db.panelPosition == "top")
	local topBleedPad = (onTop and (db.panelEdgeOffset or 0) == 0) and 4 or 0
	local glassPresent = ns.Glass and ns.Glass.IsAddonPresent and ns.Glass.IsAddonPresent()
	if glassPresent then
		if ns.Glass.IsDocked() then
			local leftLdbInset = getLDBBottomInset("left")
			local leftEdgeOffset = ((leftLdbInset > 0) and (6 + leftLdbInset) or 8) + topBleedPad + pad
			ns.Glass.Apply(addon, getSlotWidth("left"), addon:GetHeight() or targetHeightForState(isExpanded), leftEdgeOffset, isExpanded)
		else
			ns.Glass.Restore()
		end
	elseif ChatFrame1 then
		local leftLdbInset = getLDBBottomInset("left")
		local btnPos = db.chatButtonsPosition or "hide"
		local leftOffset = 28
		local chatW = getSlotWidth("left")
		if btnPos == "left" then
			leftOffset = 28 + 36
			chatW = max(120, chatW - 36)
		elseif btnPos == "right" then
			local rightInset = db.hideChatScrollbars and 40 or 52
			chatW = max(120, chatW - rightInset)
		end
		if onTop then
			local topOff = -((leftLdbInset > 0 and (6 + leftLdbInset) or 6) + topBleedPad + pad)
			anchorChatFrame(ChatFrame1, "LEFT", leftOffset, chatW, topOff, 8 + pad)
		else
			anchorChatFrame(ChatFrame1, "LEFT", leftOffset, chatW, -(6 + pad), ((leftLdbInset > 0) and (6 + leftLdbInset) or 8) + pad)
		end
		if GENERAL_CHAT_DOCK and not InCombatLockdown() then
			if onTop then
				if not origDockPoints and GENERAL_CHAT_DOCK.GetNumPoints and GENERAL_CHAT_DOCK.GetPoint then
					local pts = {}
					local numPts = GENERAL_CHAT_DOCK:GetNumPoints() or 0
					for i = 1, numPts do
						pts[i] = { GENERAL_CHAT_DOCK:GetPoint(i) }
					end
					origDockPoints = pts
				end
				local needDockAnchor = true
				if GENERAL_CHAT_DOCK.GetNumPoints and GENERAL_CHAT_DOCK.GetPoint and GENERAL_CHAT_DOCK:GetNumPoints() == 2 then
					local hasLeft, hasRight = false, false
					for i = 1, 2 do
						local pt, relTo, relPt, x, y = GENERAL_CHAT_DOCK:GetPoint(i)
						if not (issecretvalue and (issecretvalue(x) or issecretvalue(y)))
							and relTo == ChatFrame1
							and math.abs(x or 0) <= 0.25 and math.abs((y or 0) + 3) <= 0.25 then
							if pt == "TOPLEFT" and relPt == "BOTTOMLEFT" then
								hasLeft = true
							elseif pt == "TOPRIGHT" and relPt == "BOTTOMRIGHT" then
								hasRight = true
							end
						end
					end
					if hasLeft and hasRight then
						needDockAnchor = false
					end
				end
				if needDockAnchor then
					GENERAL_CHAT_DOCK:ClearAllPoints()
					GENERAL_CHAT_DOCK:SetPoint("TOPLEFT", ChatFrame1, "BOTTOMLEFT", 0, -3)
					GENERAL_CHAT_DOCK:SetPoint("TOPRIGHT", ChatFrame1, "BOTTOMRIGHT", 0, -3)
				end
			elseif origDockPoints then
				GENERAL_CHAT_DOCK:ClearAllPoints()
				for i = 1, #origDockPoints do
					local pt = origDockPoints[i]
					GENERAL_CHAT_DOCK:SetPoint(pt[1], pt[2], pt[3], pt[4], pt[5])
				end
				origDockPoints = nil
			end
		end
		if FloatingChatFrame_UpdateBackgroundAnchors then
			FloatingChatFrame_UpdateBackgroundAnchors(ChatFrame1)
		end
		if applyChatButtons then
			applyChatButtons()
		end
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
		if anchorChatFrameSlot(ChatFrame2, db.combatLogAnchor, topOffset) then
			applyCombatLogQuickButtons()
		end
	end

	if ChatFrame4 and IS_NON_LEFT_SLOT[db.chatFrame4Anchor] then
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
			if anchorChatFrameSlot(ChatFrame4, db.chatFrame4Anchor) then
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

	for idx = 1, 2 do
		local dmSlot = getDamageMeterManagedSlot(idx)
		if dmSlot then
			local dmWindow = getDamageMeterWindow(idx)
			if dmWindow then
				anchorDamageMeterSlot(dmWindow, dmSlot, getSlotWidth(dmSlot), idx)
			end
		end
	end

	applyChatFrameLock(ChatFrame1, not glassPresent)
	applyChatFrameLock(ChatFrame2, db.combatLogAnchor ~= "none")
	applyChatFrameLock(ChatFrame4, db.chatFrame4Anchor ~= "none")

	applySharedSlotState()
	return didChangeDock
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
	local ok, result = pcall(applyChatPositionsBody, db)
	isApplyingLayout = false
	if not ok then
		error(result)
	end

	if result then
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

if ns.Glass and ns.Glass.SetApplyCallback then
	ns.Glass.SetApplyCallback(applyChatPositions)
end
if ns.Glass and ns.Glass.SetTabStyleCallback then
	ns.Glass.SetTabStyleCallback(ns.ApplyTabStyle)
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
		local edgeUI = max(0, panelHeight + getEdgeAdjustment(db))
		local uiScale = addon:GetEffectiveScale() or UIParent:GetEffectiveScale() or 1
		local wfScale = WorldFrame:GetEffectiveScale() or 1
		local edgeWorld = edgeUI * (uiScale / wfScale)

		if db.panelPosition == "top" then
			WorldFrame:SetPoint("TOPLEFT", 0, -edgeWorld)
			WorldFrame:SetPoint("BOTTOMRIGHT", 0, 0)
		else
			WorldFrame:SetPoint("TOPLEFT", 0, 0)
			WorldFrame:SetPoint("BOTTOMRIGHT", 0, edgeWorld)
		end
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
	local glassDocked = ns.Glass and ns.Glass.IsDocked and ns.Glass.IsDocked()
	if not db.editBoxOnTop and not wasEditBoxOnTop then
		if glassDocked then
			ns.Glass.ApplyEditBoxPosition(false)
		end
		return
	end
	if InCombatLockdown() then
		pendingLayout = true
		return
	end

	if glassDocked then
		ns.Glass.ApplyEditBoxPosition(db.editBoxOnTop == true)
	end

	if db.editBoxOnTop then
		wasEditBoxOnTop = true
		for _, cf in ipairs(getChatFrames()) do
			local name = cf:GetName()
			local editBox = cf.editBox or (name and _G[name .. "EditBox"])
			if editBox and not (glassDocked and editBox == _G.ChatFrame1EditBox) then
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
				if db.panelPosition == "top" then
					editBox:SetPoint("TOPLEFT", cf, "BOTTOMLEFT", -5, -24)
					editBox:SetPoint("TOPRIGHT", cf, "BOTTOMRIGHT", 5, -24)
				else
					editBox:SetPoint("BOTTOMLEFT", cf, "TOPLEFT", -5, 2)
					editBox:SetPoint("BOTTOMRIGHT", cf, "TOPRIGHT", 5, 2)
				end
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
			if editBox and saved and not (glassDocked and editBox == _G.ChatFrame1EditBox) then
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

do
local tabFrameCache = newWeakKeyTable()

local function getChatFrameForTab(tab)
	if not tab then
		return nil
	end
	local direct = tab.chatFrame
	if direct then
		tabFrameCache[tab] = direct
		return direct
	end
	local cached = tabFrameCache[tab]
	if cached ~= nil then
		return cached or nil
	end
	local id = tab.GetID and tab:GetID()
	local cf = id and _G["ChatFrame" .. id]
	if cf then
		tabFrameCache[tab] = cf
		return cf
	end
	tabFrameCache[tab] = false
	return nil
end

ns.TabBridge = {
	getChatFrames = getChatFrames,
	isLeftDamageMeterActive = function()
		return leftActiveMeter ~= nil
	end,
	isTabSuppressed = function(tab)
		return suppressedTabs[tab] == true
	end,
	isFrameSoloHidden = function(frame)
		return soloHiddenFrames[frame] == true
	end,
	isDamageMeterSelected = function(channelIdx)
		local ch = channelIdx or 1
		local dmSlot = getDamageMeterManagedSlot(ch)
		if dmSlot == "left" then
			return leftActiveMeter == ch
		end
		if dmSlot and IS_NON_LEFT_SLOT[dmSlot] then
			local dmWindow = getDamageMeterWindow(ch)
			local frames = getSlotFrames(dmSlot)
			if not frames or #frames < 2 then
				return not (dmWindow and soloHiddenFrames[dmWindow])
			end
			return slotSelected[dmSlot] == dmWindow
		end
		return false
	end,
	isFrameInSharedSlot = isFrameInSharedSlot,
	getSlotSelected = function(slot)
		return slotSelected[slot]
	end,
	isChatTabManagedInSlot = function(tab)
		local cf = getChatFrameForTab(tab)
		return cf ~= nil and getFrameNonLeftSlot(cf) ~= nil
	end,
	isChatTabSelected = function(tab)
		local cf = getChatFrameForTab(tab)
		if not cf then
			return false
		end
		local shared, slot = isFrameInSharedSlot(cf)
		if shared and slot then
			return cf == slotSelected[slot]
		end
		if slot then
			return not soloHiddenFrames[cf]
		end
		return false
	end,
	onDamageMeterTabClick = function(channelIdx)
		local ch = channelIdx or 1
		local dmSlot = getDamageMeterManagedSlot(ch)
		if not dmSlot then
			return
		end
		if dmSlot == "left" then
			leftActiveMeter = ch
			applyLeftDamageMeterState()
		elseif IS_NON_LEFT_SLOT[dmSlot] then
			local dmWindow = getDamageMeterWindow(ch)
			local frames = getSlotFrames(dmSlot)
			if dmWindow and isGroupedSoloSlot(dmSlot, frames) then
				soloHiddenFrames[dmWindow] = (not soloHiddenFrames[dmWindow]) and true or nil
				applySlotTabState(dmSlot)
				if positionAllSlotTabs then
					positionAllSlotTabs()
				end
				return
			end
			slotSelected[dmSlot] = dmWindow
			applySlotTabState(dmSlot)
		end
	end,
	positionSlotTabs = positionSlotTabs,
	positionAllSlotTabs = function()
		if positionAllSlotTabs then
			positionAllSlotTabs()
		end
	end,
	getSlotFrames = getSlotFrames,
	getTabForSlotFrame = getTabForSlotFrame,
	isGroupedSoloSlot = function(slot)
		return isGroupedSoloSlot(slot, getSlotFrames(slot))
	end,
	getCombatLogQuickButtonFrame = getCombatLogQuickButtonFrame,
	getDamageMeterWindow = getDamageMeterWindow,
}
end

do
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
end

local lastBorderTex, lastBorderSize
local lastBgInset = nil
local lastBgIsSolid = nil
local lastBgFile, lastBgWrapH, lastBgWrapV
local lastGradIsSolid, lastGradTex
local currentBgInset = 0
local bgCustomTileSize = 0
local bgCustomTileX = false
local bgCustomTileY = false
local lastBgUMax, lastBgVMax = nil, nil

local function updateBgCustomTexCoords(panelW, panelH)
	if bgCustomTileSize <= 0 or (not bgCustomTileX and not bgCustomTileY) then
		return
	end
	local w = max(1, (panelW or addon:GetWidth() or 1) - (currentBgInset * 2))
	local h = max(1, (panelH or addon:GetHeight() or 1) - (currentBgInset * 2))
	local uMax = bgCustomTileX and (w / bgCustomTileSize) or 1
	local vMax = bgCustomTileY and (h / bgCustomTileSize) or 1
	if lastBgUMax == uMax and lastBgVMax == vMax then
		return
	end
	lastBgUMax = uMax
	lastBgVMax = vMax
	bg:SetTexCoord(0, uMax, 0, vMax)
end

local function applyPanelStyle()
	local rawBgTex = getStyleVal("panelBgTexture")
	local bgFile = (type(rawBgTex) == "string" and rawBgTex ~= "") and rawBgTex or ns.DEFAULTS.panelBgTexture
	local borderTex = getStyleVal("panelBorderTexture")
	local borderSize = getStyleVal("panelBorderSize") or 16
	local hasBorder = (type(borderTex) == "string" and borderTex ~= "" and borderTex ~= "none")
	local effectiveBorderTex = hasBorder and borderTex or "none"
	local inset = hasBorder and max(1, floor(borderSize / 4)) or 0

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

	currentBgInset = inset
	if lastBgInset ~= inset then
		lastBgInset = inset
		bg:ClearAllPoints()
		bg:SetPoint("TOPLEFT", addon, "TOPLEFT", inset, -inset)
		bg:SetPoint("BOTTOMRIGHT", addon, "BOTTOMRIGHT", -inset, inset)
	end

	if ns.IsSolidTexture and ns.IsSolidTexture(bgFile) then
		if lastBgIsSolid ~= true then
			lastBgIsSolid = true
			lastBgFile = nil
			lastBgWrapH = nil
			lastBgWrapV = nil
			bgCustomTileSize = 0
			bgCustomTileX = false
			bgCustomTileY = false
			lastBgUMax = 1
			lastBgVMax = 1
			bg:SetHorizTile(false)
			bg:SetVertTile(false)
			bg:SetColorTexture(1, 1, 1, 1)
			bg:SetTexCoord(0, 1, 0, 1)
		end
	else
		local bgMode = getStyleVal("panelBgMode") or "stretch"
		local tileSize = floor((getStyleVal("panelBgTileSize") or 0) + 0.5)
		local tileX, tileY, wrapH, wrapV = false, false, "CLAMP", "CLAMP"
		if bgMode == "tile" then
			tileX, tileY, wrapH, wrapV = true, true, "REPEAT", "REPEAT"
		elseif bgMode == "tile_mirror" then
			tileX, tileY, wrapH, wrapV = true, true, "MIRROR", "MIRROR"
		elseif bgMode == "tile_horiz" then
			tileX, tileY, wrapH, wrapV = true, false, "REPEAT", "CLAMP"
		elseif bgMode == "tile_vert" then
			tileX, tileY, wrapH, wrapV = false, true, "CLAMP", "REPEAT"
		end

		if lastBgIsSolid ~= false or lastBgFile ~= bgFile or lastBgWrapH ~= wrapH or lastBgWrapV ~= wrapV then
			if lastBgIsSolid == false and lastBgFile == bgFile and (lastBgWrapH ~= wrapH or lastBgWrapV ~= wrapV) then
				bg:SetTexture(nil)
			end
			bg:SetTexture(bgFile, wrapH, wrapV)
			lastBgIsSolid = false
			lastBgFile = bgFile
			lastBgWrapH = wrapH
			lastBgWrapV = wrapV
			lastBgUMax = nil
			lastBgVMax = nil
		end

		if (tileX or tileY) and tileSize > 0 then
			bg:SetHorizTile(false)
			bg:SetVertTile(false)
			bgCustomTileSize = tileSize
			bgCustomTileX = tileX
			bgCustomTileY = tileY
			updateBgCustomTexCoords()
		else
			bgCustomTileSize = 0
			bgCustomTileX = false
			bgCustomTileY = false
			bg:SetHorizTile(tileX)
			bg:SetVertTile(tileY)
			if lastBgUMax ~= 1 or lastBgVMax ~= 1 then
				lastBgUMax = 1
				lastBgVMax = 1
				bg:SetTexCoord(0, 1, 0, 1)
			end
		end
	end
	local bgR, bgG, bgB = ns.ParseHexRGB(getStyleVal("panelBgColor"), ns.DEFAULTS.panelBgColor)
	bg:SetAlpha(1)
	bg:SetVertexColor(bgR, bgG, bgB, getStyleVal("panelBgAlpha") or 1)

	if hasBorder then
		local brR, brG, brB = ns.ParseHexRGB(getStyleVal("panelBorderColor"), ns.DEFAULTS.panelBorderColor)
		addon:SetBackdropBorderColor(brR, brG, brB, getStyleVal("panelBorderAlpha") or 1)
	end

	if getStyleVal("panelGradientEnabled") then
		local db = getDB()
		local onTop = (db.panelPosition == "top")
		local hasEdgeOff = ((db.panelEdgeOffset or 0) > 0)
		local gradKey = (onTop and 1 or 0) + (hasEdgeOff and 2 or 0) + (inset * 4)
		if lastGradKey ~= gradKey then
			lastGradKey = gradKey
			fade:ClearAllPoints()
			fade:SetPoint("LEFT", addon, "LEFT", inset, 0)
			fade:SetPoint("RIGHT", addon, "RIGHT", -inset, 0)
			if onTop then
				fade:SetPoint("TOP", addon, "TOP", 0, hasEdgeOff and -inset or 25)
				fade:SetPoint("BOTTOM", addon, "BOTTOM", 0, inset)
			else
				fade:SetPoint("TOP", addon, "TOP", 0, -inset)
				fade:SetPoint("BOTTOM", addon, "BOTTOM", 0, hasEdgeOff and inset or -25)
			end
		end
		local rawGradTex = getStyleVal("panelGradientTexture")
		local gradTex = (type(rawGradTex) == "string" and rawGradTex ~= "") and rawGradTex or ns.DEFAULTS.panelGradientTexture
		local topR, topG, topB = ns.ParseHexRGB(getStyleVal("panelGradientTopColor"), ns.DEFAULTS.panelGradientTopColor)
		local botR, botG, botB = ns.ParseHexRGB(getStyleVal("panelGradientBottomColor"), ns.DEFAULTS.panelGradientBottomColor)
		if ns.IsSolidTexture and ns.IsSolidTexture(gradTex) then
			if lastGradIsSolid ~= true then
				lastGradIsSolid = true
				lastGradTex = nil
				fade:SetColorTexture(1, 1, 1, 1)
			end
		else
			if lastGradIsSolid ~= false or lastGradTex ~= gradTex then
				lastGradIsSolid = false
				lastGradTex = gradTex
				fade:SetTexture(gradTex)
				fade:SetTexCoord(0, 1, 0, 1)
			end
		end
		fade:SetAlpha(1)
		fade:SetVertexColor(1, 1, 1, 1)
		fade:SetBlendMode("ADD")
		gradMinColor:SetRGBA(botR, botG, botB, getStyleVal("panelGradientBottomAlpha") or 0)
		gradMaxColor:SetRGBA(topR, topG, topB, getStyleVal("panelGradientTopAlpha") or 1)
		if onTop then
			fade:SetGradient("VERTICAL", gradMaxColor, gradMinColor)
		else
			fade:SetGradient("VERTICAL", gradMinColor, gradMaxColor)
		end
		fade:Show()
	else
		fade:Hide()
	end
end

ns.ApplyPanelStyle = applyPanelStyle

local function onPanelSizeChanged(_, width, height)
	updateBgCustomTexCoords(width, height)
end
if addon:GetScript("OnSizeChanged") then
	addon:HookScript("OnSizeChanged", onPanelSizeChanged)
else
	addon:SetScript("OnSizeChanged", onPanelSizeChanged)
end

do
local hookedChatButtons = newWeakKeyTable()
local hiddenByChatButtons = newWeakKeyTable()
local chatSideButtonsScratch = {}
local hookedButtonSide = false
local enforcingButtonSide = false

local function isGlassActiveForButtons()
	return ns.Glass ~= nil and ns.Glass.IsAddonPresent ~= nil and ns.Glass.IsAddonPresent() == true
end

local function shouldHideChatButtons()
	return (not isGlassActiveForButtons()) and ((getDB().chatButtonsPosition or "hide") == "hide")
end

local CHAT_SIDE_BUTTON_NAMES = {
	"ChatFrame1ButtonFrame",
	"QuickJoinToastButton",
	"FriendsMicroButton",
	"ChatFrameToggleVoiceDeafenButton",
	"ChatFrameToggleVoiceMuteButton",
	"TextToSpeechButtonFrame",
}

local function collectChatSideButtons()
	wipeTable(chatSideButtonsScratch)
	local n = 0
	for i = 1, #CHAT_SIDE_BUTTON_NAMES do
		local btn = _G[CHAT_SIDE_BUTTON_NAMES[i]]
		if btn then
			n = n + 1
			chatSideButtonsScratch[n] = btn
		end
	end
	return chatSideButtonsScratch, n
end

local function onChatButtonShow(self)
	if shouldHideChatButtons() then
		hiddenByChatButtons[self] = true
		self:Hide()
	end
end

local function onChatButtonSetShown(self, shown)
	if shown and shouldHideChatButtons() then
		hiddenByChatButtons[self] = true
		self:Hide()
	end
end

local function ensureChatButtonHooks(btn)
	if not btn or hookedChatButtons[btn] then
		return
	end
	hookedChatButtons[btn] = true
	if btn.Show then
		hooksecurefunc(btn, "Show", onChatButtonShow)
	end
	if btn.SetShown then
		hooksecurefunc(btn, "SetShown", onChatButtonSetShown)
	end
end

local function onUpdateButtonSide(chatFrame)
	if enforcingButtonSide or chatFrame ~= ChatFrame1 or isGlassActiveForButtons() then
		return
	end
	local pos = getDB().chatButtonsPosition or "hide"
	if (pos == "left" or pos == "right") and chatFrame.buttonSide ~= pos and FCF_SetButtonSide then
		enforcingButtonSide = true
		FCF_SetButtonSide(chatFrame, pos, true)
		enforcingButtonSide = false
	end
end

applyChatButtons = function()
	if isGlassActiveForButtons() then
		return
	end
	if not hookedButtonSide and type(FCF_UpdateButtonSide) == "function" then
		hookedButtonSide = true
		hooksecurefunc("FCF_UpdateButtonSide", onUpdateButtonSide)
	end
	local pos = getDB().chatButtonsPosition or "hide"
	local buttons, count = collectChatSideButtons()
	if pos == "hide" then
		for i = 1, count do
			local btn = buttons[i]
			ensureChatButtonHooks(btn)
			if btn.IsShown and btn:IsShown() then
				hiddenByChatButtons[btn] = true
				btn:Hide()
			end
		end
		return
	end

	for i = 1, count do
		local btn = buttons[i]
		if hiddenByChatButtons[btn] then
			hiddenByChatButtons[btn] = nil
			if btn.Show then
				btn:Show()
			end
		end
	end
	if _G.ChatFrame1ButtonFrame and ChatFrame1 and ChatFrame1:IsShown() and _G.ChatFrame1ButtonFrame.Show then
		_G.ChatFrame1ButtonFrame:Show()
	end
	if ChatFrame1 and FCF_SetButtonSide then
		enforcingButtonSide = true
		FCF_SetButtonSide(ChatFrame1, pos, true)
		enforcingButtonSide = false
	end
	if ChatFrame1 and FloatingChatFrame_UpdateBackgroundAnchors then
		FloatingChatFrame_UpdateBackgroundAnchors(ChatFrame1)
	end
end
end

function ns.ApplySettings()
	if not InCombatLockdown() then
		addon:ApplyRootAnchor(getDB())
		if not addon:GetScript("OnUpdate") then
			addon:SetHeight(targetHeightForState(isExpanded))
		end
	end
	applyPanelStyle()
	if ns.XPBar and ns.XPBar.Apply then
		ns.XPBar.Apply()
	end
	if ns.LDB and ns.LDB.Apply then
		ns.LDB.Apply()
	end
	if ns.Launcher and ns.Launcher.Apply then
		ns.Launcher.Apply()
	end
	applyChatChrome()
	applyChatScrollbars()
	applyChatPositions()
	applyEditBoxPosition()
	if ns.ApplyChatFont then
		ns.ApplyChatFont()
	end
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
			applyChatChrome()
			applyChatScrollbars()
			if getDB().editBoxOnTop then
				applyEditBoxPosition()
			end
			if ns.ApplyChatFont then
				ns.ApplyChatFont()
			end
			if ns.ApplyTabStyle then
				if C_Timer and C_Timer.After then
					C_Timer.After(0, ns.ApplyTabStyle)
				else
					ns.ApplyTabStyle()
				end
			end
		end)
	end

	if type(FCF_OpenNewWindow) == "function" then
		hooksecurefunc("FCF_OpenNewWindow", function()
			applyChatChrome()
			applyChatScrollbars()
			applyChatPositions()
			applyEditBoxPosition()
			if ns.ApplyChatFont then
				ns.ApplyChatFont()
			end
			if ns.ApplyTabStyle then
				ns.ApplyTabStyle()
			end
		end)
	end

	if type(FCF_SetChatWindowFontSize) == "function" then
		hooksecurefunc("FCF_SetChatWindowFontSize", function()
			if ns.ApplyChatFont then
				ns.ApplyChatFont(true)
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
				for i = 1, #NON_LEFT_SLOTS do
					local s = NON_LEFT_SLOTS[i]
					if slotSelected[s] == frame then
						slotSelected[s] = nil
					end
				end
				applyChatPositions()
			end
		end)
	end

	if type(FCF_SetTabPosition) == "function" then
		hooksecurefunc("FCF_SetTabPosition", function(chatFrame)
			local slot = getFrameNonLeftSlot(chatFrame)
			if slot and (isSlotTabbed(slot) or isGroupedSoloSlot(slot, getSlotFrames(slot))) then
				positionSlotTabs(slot)
			elseif chatFrame == ChatFrame2 and ChatFrame2Tab and suppressedTabs[ChatFrame2Tab] then
				setTabSuppressed(ChatFrame2Tab, true)
			elseif chatFrame == ChatFrame2 and shouldHideCombatLogQuickButtons() and ChatFrame2Tab then
				ChatFrame2Tab:ClearAllPoints()
				if getDB().panelPosition == "top" then
					ChatFrame2Tab:SetPoint("TOPLEFT", ChatFrame2, "BOTTOMLEFT", 0, -3)
				else
					ChatFrame2Tab:SetPoint("BOTTOMLEFT", ChatFrame2, "TOPLEFT", 0, 3)
				end
			elseif getDB().panelPosition == "top" and slot and (chatFrame == ChatFrame2 or chatFrame == ChatFrame4) then
				local t = (chatFrame == ChatFrame2) and ChatFrame2Tab or ChatFrame4Tab
				if t and not suppressedTabs[t] then
					t:ClearAllPoints()
					t:SetPoint("TOPLEFT", chatFrame, "BOTTOMLEFT", 0, -3)
				end
			end
			if slot == "right" and (getDB().soloTabMode or "show") == "group" then
				positionSlotTabs("right2")
			elseif not slot and chatFrame and chatFrame.isDocked and (getDB().soloTabMode or "show") == "group" then
				positionSlotTabs("left2")
			end
		end)
	end

	if type(FCF_Tab_OnClick) == "function" then
		hooksecurefunc("FCF_Tab_OnClick", function(tab, button)
			if (not button or button == "LeftButton") and tab and tab.GetID then
				local cf = _G["ChatFrame" .. tab:GetID()]
				if cf then
					if cf.isDocked and leftActiveMeter ~= nil then
						leftActiveMeter = nil
						leftHiddenChatFrame = nil
						applyLeftDamageMeterState()
					else
						local shared, slot = isFrameInSharedSlot(cf)
						if shared and slot then
							slotSelected[slot] = cf
							applySlotTabState(slot)
						elseif slot then
							local frames = getSlotFrames(slot)
							if isGroupedSoloSlot(slot, frames) and frames[1] == cf then
								soloHiddenFrames[cf] = (not soloHiddenFrames[cf]) and true or nil
								applySlotTabState(slot)
								if positionAllSlotTabs then
									positionAllSlotTabs()
								end
							end
						end
					end
				end
			end
			if ns.Glass and ns.Glass.IsTabStyleActive and ns.Glass.IsTabStyleActive() then
				if ns.ApplyTabStyle then
					ns.ApplyTabStyle()
				end
			elseif isFaneEnabled() then
				for _, t in ipairs(getAllChatTabs()) do
					applyTabTextColor(t)
				end
			end
			styleDamageMeterTab()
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

do
local EXTERNAL_CHAT_FONT_ADDONS = {
	"Chatter",
	"BasicChatMods",
	"ls_Glass",
	"PhanxChat",
	"Chattynator",
}
local origFontState = newWeakKeyTable()
local appliedFontFrames = newWeakKeyTable()
local applyingChatFont = false

local function isAddonLoadedCompat(name)
	if C_AddOns and C_AddOns.IsAddOnLoaded then
		return C_AddOns.IsAddOnLoaded(name) == true
	end
	if IsAddOnLoaded then
		return IsAddOnLoaded(name) == true
	end
	return false
end

--- Detect whether another loaded addon currently owns chat frame font styling.
--- @return boolean hasExternal
--- @return string|nil addonName
function ns.HasExternalChatFontAddon()
	if ns.Glass and ns.Glass.IsAddonPresent and ns.Glass.IsAddonPresent() then
		return true, "Glass"
	end
	local prat = _G.Prat
	if type(prat) == "table" and prat.GetModule then
		local ok, mod = pcall(prat.GetModule, prat, "Font", true)
		if ok and mod and mod.IsEnabled and mod:IsEnabled() then
			return true, "Prat-3.0"
		end
	end
	for i = 1, #EXTERNAL_CHAT_FONT_ADDONS do
		local name = EXTERNAL_CHAT_FONT_ADDONS[i]
		if isAddonLoadedCompat(name) then
			return true, name
		end
	end
	local elv = _G.ElvUI
	if type(elv) == "table" and type(elv[1]) == "table" then
		local E = elv[1]
		if E.private and E.private.chat and E.private.chat.enable ~= false then
			return true, "ElvUI"
		end
	end
	return false, nil
end

local function snapshotFontObject(obj)
	local orig = origFontState[obj]
	if orig then
		return orig
	end
	local font, size, flags
	if obj.GetFont then
		font, size, flags = obj:GetFont()
	end
	local sx, sy, sr, sg, sb, sa
	if obj.GetShadowOffset then
		sx, sy = obj:GetShadowOffset()
	end
	if obj.GetShadowColor then
		sr, sg, sb, sa = obj:GetShadowColor()
	end
	orig = {
		font = font,
		size = size,
		flags = flags or "",
		sx = sx or 0,
		sy = sy or 0,
		sr = sr or 0,
		sg = sg or 0,
		sb = sb or 0,
		sa = sa or 1,
	}
	origFontState[obj] = orig
	return orig
end

local function applyFontToObject(obj, customFont, size, flags, shadow, fallbackFont, force)
	if not obj or not obj.SetFont then
		return
	end
	local orig = snapshotFontObject(obj)
	local targetFont = (type(customFont) == "string" and customFont ~= "" and customFont ~= "default")
		and customFont
		or orig.font
		or fallbackFont
	if targetFont then
		if force or obj._opanelChatFont ~= targetFont or obj._opanelChatSize ~= size or obj._opanelChatFlags ~= flags then
			local applied = obj:SetFont(targetFont, size, flags)
			local appliedFont = targetFont
			if applied == false and fallbackFont and targetFont ~= fallbackFont then
				obj:SetFont(fallbackFont, size, flags)
				appliedFont = fallbackFont
			end
			obj._opanelChatFont = appliedFont
			obj._opanelChatSize = size
			obj._opanelChatFlags = flags
		end
	end
	if force or obj._opanelChatShadow ~= shadow then
		if shadow then
			if obj.SetShadowOffset then
				obj:SetShadowOffset(1, -1)
			end
			if obj.SetShadowColor then
				obj:SetShadowColor(0, 0, 0, 1)
			end
		else
			if obj.SetShadowOffset then
				obj:SetShadowOffset(0, 0)
			end
		end
		obj._opanelChatShadow = shadow
	end
	appliedFontFrames[obj] = true
end

local function restoreFontObject(obj)
	local orig = origFontState[obj]
	if orig then
		if orig.font and orig.size and obj.SetFont then
			obj:SetFont(orig.font, orig.size, orig.flags or "")
		end
		if obj.SetShadowOffset then
			obj:SetShadowOffset(orig.sx or 0, orig.sy or 0)
		end
		if obj.SetShadowColor then
			obj:SetShadowColor(orig.sr or 0, orig.sg or 0, orig.sb or 0, orig.sa or 1)
		end
	end
	obj._opanelChatFont = nil
	obj._opanelChatSize = nil
	obj._opanelChatFlags = nil
	obj._opanelChatShadow = nil
	appliedFontFrames[obj] = nil
end

--- Apply oPanel's basic chat font settings when enabled and no external chat font addon is active.
--- @param fromBlizzHook boolean|nil True when triggered by FCF_SetChatWindowFontSize hook
function ns.ApplyChatFont(fromBlizzHook)
	if applyingChatFont then
		return
	end
	local enabled = getStyleVal("chatFontEnabled") == true
	local external = ns.HasExternalChatFontAddon()
	if not enabled or external then
		if fromBlizzHook then
			return
		end
		if next(appliedFontFrames) == nil then
			return
		end
		applyingChatFont = true
		for obj in pairs(appliedFontFrames) do
			restoreFontObject(obj)
		end
		applyingChatFont = false
		return
	end

	local customFont = getStyleVal("chatFont")
	local size = max(8, min(24, floor((getStyleVal("chatFontSize") or 12) + 0.5)))
	local outline = getStyleVal("chatFontOutline")
	local flags = (type(outline) == "string" and outline ~= "NONE") and outline or ""
	local shadow = getStyleVal("chatFontShadow") ~= false
	local fallbackFont = (GameFontNormal and GameFontNormal.GetFont and select(1, GameFontNormal:GetFont()))
		or STANDARD_TEXT_FONT
		or "Fonts\\FRIZQT__.TTF"

	local force = (fromBlizzHook == true)
	applyingChatFont = true
	for _, cf in ipairs(getChatFrames()) do
		applyFontToObject(cf, customFont, size, flags, shadow, fallbackFont, force)
		local name = cf.GetName and cf:GetName()
		local editBox = cf.editBox or (name and _G[name .. "EditBox"])
		if editBox then
			applyFontToObject(editBox, customFont, size, flags, shadow, fallbackFont, force)
			local header = editBox.header or (name and _G[name .. "EditBoxHeader"])
			if header then
				applyFontToObject(header, customFont, size, flags, shadow, fallbackFont, force)
			end
		end
	end
	applyingChatFont = false
end
end

addon:RegisterEvent("ADDON_LOADED")
addon:RegisterEvent("PLAYER_LOGIN")
addon:RegisterEvent("CVAR_UPDATE")
addon:RegisterEvent("EDIT_MODE_LAYOUTS_UPDATED")
addon:RegisterEvent("UPDATE_CHAT_WINDOWS")
addon:RegisterEvent("UPDATE_FLOATING_CHAT_WINDOWS")
addon:RegisterEvent("UI_SCALE_CHANGED")
addon:RegisterEvent("DISPLAY_SIZE_CHANGED")
addon:RegisterEvent("PLAYER_REGEN_DISABLED")
addon:RegisterEvent("PLAYER_REGEN_ENABLED")

local function flushChatWindowEvents()
	chatWindowUpdatePending = false
	applyChatChrome()
	applyChatScrollbars()
	applyChatPositions()
	applyEditBoxPosition()
	if ns.ApplyChatFont then
		ns.ApplyChatFont()
	end
	if ns.ApplyTabStyle then
		ns.ApplyTabStyle()
	end
end

addon:SetScript("OnEvent", function(self, event, arg1)
	if event == "ADDON_LOADED" then
		if arg1 == addonName then
			oPanelLoaded = true
			ns.InitDB()
			ns.RegisterSettings()
			isExpanded = ns.db.startExpanded
			if not InCombatLockdown() then
				self:ApplyRootAnchor(ns.db)
			end
			self:SetHeight(targetHeightForState(isExpanded))
			applyPanelStyle()
			if ns.XPBar and ns.XPBar.Apply then
				ns.XPBar.Apply()
			end
			if ns.LDB and ns.LDB.Apply then
				ns.LDB.Apply()
			end
			syncSecureAttributes()
			if C_AddOns and C_AddOns.IsAddOnLoaded then
				if C_AddOns.IsAddOnLoaded("Blizzard_CombatLog") then
					combatLogLoaded = true
				end
				if C_AddOns.IsAddOnLoaded("Blizzard_DamageMeter") then
					damageMeterLoaded = true
				end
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
		elseif DM.IsTrackedAddon(arg1) then
			if arg1 == "Blizzard_DamageMeter" then
				damageMeterLoaded = true
			end
			if oPanelLoaded then
				applyChatPositions()
				if ns.LDB and ns.LDB.Apply then
					ns.LDB.Apply()
				end
				if ns.ApplyTabStyle then
					ns.ApplyTabStyle()
				end
			end
		end
		if oPanelLoaded and combatLogLoaded and damageMeterLoaded then
			self:UnregisterEvent("ADDON_LOADED")
		end
	elseif event == "CVAR_UPDATE" then
		if arg1 == "damageMeterEnabled" and oPanelLoaded then
			if Settings and Settings.NotifyUpdate then
				Settings.NotifyUpdate("OPANEL_BLIZZARD_DAMAGE_METER_ENABLED")
			end
			applyChatPositions()
			if ns.ApplyTabStyle then
				ns.ApplyTabStyle()
			end
		end
	elseif event == "PLAYER_LOGIN" then
		uiVisible = UIParent:IsShown()
		installHooks()
		markSmartNavigationIgnored()
		ns.ApplySettings()
		if C_Timer and C_Timer.After then
			C_Timer.After(0, ns.ApplySettings)
		end
		if ns.Glass and ns.Glass.SchedulePostLoginSync then
			ns.Glass.SchedulePostLoginSync()
		end
	elseif event == "EDIT_MODE_LAYOUTS_UPDATED" then
		applyChatChrome()
		applyChatScrollbars()
		applyChatPositions()
		applyBlizzardArtBar()
	elseif event == "UPDATE_CHAT_WINDOWS" or event == "UPDATE_FLOATING_CHAT_WINDOWS" then
		if C_Timer and C_Timer.After then
			if not chatWindowUpdatePending then
				chatWindowUpdatePending = true
				C_Timer.After(0, flushChatWindowEvents)
			end
		else
			flushChatWindowEvents()
		end
	elseif event == "UI_SCALE_CHANGED" or event == "DISPLAY_SIZE_CHANGED" then
		applyViewport()
		applyChatPositions()
		syncSecureAttributes()
		updateBgCustomTexCoords()
		if ns.LDB and ns.LDB.Apply then
			ns.LDB.Apply()
		end
	elseif event == "PLAYER_REGEN_DISABLED" then
		if self:GetScript("OnUpdate") then
			animResizeViewport = false
			self:SetScript("OnUpdate", nil)
			self:SetHeight(animTargetHeight)
			if ns.Glass and ns.Glass.OnPanelHeightChanged then
				ns.Glass.OnPanelHeightChanged(animTargetHeight, true)
			end
			if getDB().resizeViewport and uiVisible then
				applyViewport()
			end
		end
		syncSecureAttributes()
	elseif event == "PLAYER_REGEN_ENABLED" then
		markSmartNavigationIgnored()
		if pendingLayout then
			pendingLayout = false
			applyChatChrome()
			applyChatScrollbars()
			applyChatPositions()
			applyEditBoxPosition()
			applyBlizzardArtBar()
			if ns.ApplyTabStyle then
				ns.ApplyTabStyle()
			end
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

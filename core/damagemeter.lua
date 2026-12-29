--[[-------------------------------------------------------------------------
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
local _, ns = ...

local min = math.min
local max = math.max
local floor = math.floor
local abs = math.abs

local WEAK_KEYS = { __mode = "k" }
local function newWeakKeyTable()
	return setmetatable({}, WEAK_KEYS)
end

local function getDB()
	return ns.db or ns.DEFAULTS
end

local DM = {}
ns.DM = DM

local providers = {}
local providersById = {}
local secondaryProviders = {}
local secondaryProvidersById = {}
local trackedAddons = {}

local VALID_SLOTS = {
	left = true,
	left2 = true,
	center = true,
	right2 = true,
	right = true,
}

local function newChannelState(idx)
	return {
		index = idx,
		tab = nil,
		activeManagedWindow = nil,
		activeManagedProvider = nil,
		activeAnchorParent = nil,
		activeAnchorCfg = nil,
		activeBottomOffset = 4,
		activeTopOffset = 0,
		activeWidth = nil,
		lastAppliedBgWindow = nil,
		lastAppliedBgHide = nil,
		lastAppliedBgProvider = nil,
		lastAppliedCtrlWindow = nil,
		lastAppliedCtrlHide = nil,
		lastAppliedCtrlProvider = nil,
		lastAppliedHeaderWindow = nil,
		lastAppliedHeaderApply = nil,
		lastAppliedHeaderHex = nil,
	}
end

local channels = { newChannelState(1), newChannelState(2) }

local function getChannel(channelIdx)
	return (channelIdx == 2) and channels[2] or channels[1]
end

local origPointsByWindow = newWeakKeyTable()
local origSizeByWindow = newWeakKeyTable()
local origMovableByWindow = newWeakKeyTable()
local hookedMoveWindows = newWeakKeyTable()
local origProviderLocked = newWeakKeyTable()
local detailsCollapsedExtrasByWin = newWeakKeyTable()

local hookedBgRegions = newWeakKeyTable()
local origBgAlphas = newWeakKeyTable()
local settingBgAlpha = false
local hookedBackdrops = newWeakKeyTable()
local origBackdropColors = newWeakKeyTable()
local origBackdropBorderColors = newWeakKeyTable()
local settingBackdropColor = false
local hookedControls = newWeakKeyTable()
local hiddenControls = newWeakKeyTable()
local hookedMinimizeWindows = newWeakKeyTable()
local forcingExpanded = false
local hookedCollapsedWidgets = newWeakKeyTable()
local hiddenCollapsedWidgets = newWeakKeyTable()
local origScrollBoxPoints = newWeakKeyTable()
local origScrollBoxScale = newWeakKeyTable()
local hookedScrollBoxAnchors = newWeakKeyTable()
local applyingScrollBoxLayout = false
local isCollapsedMode = false
local restoringWindow = false
local applyingWindowGeometry = false
local hookedHeaderFontStrings = newWeakKeyTable()
local origHeaderTextColors = newWeakKeyTable()
local origHeaderTexColors = newWeakKeyTable()
local settingHeaderColor = false

local function registerProviderInto(list, byId, provider)
	if type(provider) ~= "table" or type(provider.id) ~= "string" or provider.id == "" then
		return false
	end
	if not byId[provider.id] then
		list[#list + 1] = provider
	else
		for i = 1, #list do
			if list[i].id == provider.id then
				list[i] = provider
				break
			end
		end
	end
	byId[provider.id] = provider
	if type(provider.addonName) == "string" and provider.addonName ~= "" then
		trackedAddons[provider.addonName] = true
	end
	return true
end

--- Register a damage meter provider adapter for the primary slot.
--- @param provider table { id, addonName?, isEnabled, getWindow, applyBackground?, applyControls?, onRestore? }
function DM.RegisterProvider(provider)
	return registerProviderInto(providers, providersById, provider)
end

--- Register a secondary / threat meter provider adapter.
--- @param provider table { id, addonName?, isEnabled, getWindow, applyBackground?, applyControls?, onRestore? }
function DM.RegisterSecondaryProvider(provider)
	return registerProviderInto(secondaryProviders, secondaryProvidersById, provider)
end

function DM.GetProviders()
	return providers
end

function DM.GetSecondaryProviders()
	return secondaryProviders
end

function DM.IsTrackedAddon(addonName)
	return addonName ~= nil and trackedAddons[addonName] == true
end

function DM.GetActiveProvider(channelIdx)
	if channelIdx == 2 then
		local pref = getDB().secondaryMeterProvider or "auto"
		if pref ~= "auto" then
			local p = secondaryProvidersById[pref]
			if p and p.isEnabled and p.isEnabled() then
				return p
			end
			return nil
		end
		local primaryWin = DM.GetWindow(1)
		for i = 1, #secondaryProviders do
			local p = secondaryProviders[i]
			if p.isEnabled and p.isEnabled() then
				local w = p.getWindow and p.getWindow()
				if w and w ~= primaryWin then
					return p
				end
			end
		end
		return nil
	end
	local pref = getDB().damageMeterProvider or "auto"
	if pref ~= "auto" then
		local p = providersById[pref]
		if p and p.isEnabled and p.isEnabled() then
			return p
		end
		return nil
	end
	for i = 1, #providers do
		local p = providers[i]
		if p.isEnabled and p.isEnabled() then
			return p
		end
	end
	return nil
end

function DM.GetWindow(channelIdx)
	local p = DM.GetActiveProvider(channelIdx)
	if p and p.getWindow then
		return p.getWindow()
	end
	return nil
end

function DM.IsEnabled(channelIdx)
	return DM.GetActiveProvider(channelIdx) ~= nil
end

function DM.GetManagedSlot(channelIdx)
	local anchor = (channelIdx == 2) and getDB().secondaryMeterAnchor or getDB().damageMeterAnchor
	if not VALID_SLOTS[anchor] then
		return nil
	end
	if not DM.IsEnabled(channelIdx) then
		return nil
	end
	return anchor
end

function DM.GetChannelForWindow(win)
	if not win then
		return nil
	end
	for i = 1, 2 do
		if channels[i].activeManagedWindow == win then
			return i
		end
	end
	if win == DM.GetWindow(1) then
		return 1
	end
	if win == DM.GetWindow(2) then
		return 2
	end
	return nil
end

local function isAnySlotManaged()
	if restoringWindow then
		return false
	end
	local db = getDB()
	return (channels[1].activeManagedWindow ~= nil and VALID_SLOTS[db.damageMeterAnchor] == true)
		or (channels[2].activeManagedWindow ~= nil and VALID_SLOTS[db.secondaryMeterAnchor] == true)
end

function DM.CanModifyNow(frame)
	if not frame then
		return false
	end
	if InCombatLockdown() and frame.IsProtected and frame:IsProtected() then
		return false
	end
	return true
end

local function shouldHideBackground()
	return isAnySlotManaged() and getDB().hideDamageMeterBackground == true
end

local function onBgShow(self)
	if shouldHideBackground() then
		if self.SetAlpha then
			settingBgAlpha = true
			self:SetAlpha(0)
			settingBgAlpha = false
		end
		if self.Hide and DM.CanModifyNow(self) then
			self:Hide()
		end
	end
end

local function onBgSetShown(self, shown)
	if shown and shouldHideBackground() then
		if self.SetAlpha then
			settingBgAlpha = true
			self:SetAlpha(0)
			settingBgAlpha = false
		end
		if self.Hide and DM.CanModifyNow(self) then
			self:Hide()
		end
	end
end

local function onBgSetAlpha(self, alpha)
	if settingBgAlpha or not shouldHideBackground() then
		return
	end
	if alpha and alpha > 0 and self.SetAlpha then
		settingBgAlpha = true
		self:SetAlpha(0)
		settingBgAlpha = false
	end
end

local function ensureBgHook(region)
	if not region or hookedBgRegions[region] then
		return
	end
	hookedBgRegions[region] = true
	if region.Show then
		hooksecurefunc(region, "Show", onBgShow)
	end
	if region.SetShown then
		hooksecurefunc(region, "SetShown", onBgSetShown)
	end
	if region.SetAlpha then
		hooksecurefunc(region, "SetAlpha", onBgSetAlpha)
	end
end

local function toggleBgRegion(region, hide)
	if not region then
		return
	end
	if hide then
		if origBgAlphas[region] == nil and region.GetAlpha then
			origBgAlphas[region] = region:GetAlpha() or 1
		end
		ensureBgHook(region)
		if region.SetAlpha then
			settingBgAlpha = true
			region:SetAlpha(0)
			settingBgAlpha = false
		end
		if region.Hide and DM.CanModifyNow(region) then
			region:Hide()
		end
	elseif origBgAlphas[region] ~= nil then
		if region.SetAlpha then
			settingBgAlpha = true
			region:SetAlpha(origBgAlphas[region])
			settingBgAlpha = false
		end
		if region.Show and DM.CanModifyNow(region) then
			region:Show()
		end
	end
end

local BACKDROP_PIECES = {
	"Center",
	"TopEdge",
	"BottomEdge",
	"LeftEdge",
	"RightEdge",
	"TopLeftCorner",
	"TopRightCorner",
	"BottomLeftCorner",
	"BottomRightCorner",
}

local function onBackdropColorSet(self)
	if settingBackdropColor or not shouldHideBackground() then
		return
	end
	settingBackdropColor = true
	if self.SetBackdropColor then
		self:SetBackdropColor(0, 0, 0, 0)
	end
	if self.SetBackdropBorderColor then
		self:SetBackdropBorderColor(0, 0, 0, 0)
	end
	settingBackdropColor = false
end

local function onBackdropSet(self)
	if settingBackdropColor or not shouldHideBackground() then
		return
	end
	for i = 1, #BACKDROP_PIECES do
		toggleBgRegion(self[BACKDROP_PIECES[i]], true)
	end
	onBackdropColorSet(self)
end

local function toggleBackdrop(frame, hide)
	if not frame then
		return
	end
	for i = 1, #BACKDROP_PIECES do
		toggleBgRegion(frame[BACKDROP_PIECES[i]], hide)
	end
	if frame.SetBackdropColor or frame.SetBackdropBorderColor or frame.SetBackdrop then
		if hide then
			if not origBackdropColors[frame] and frame.GetBackdropColor then
				local r, g, b, a = frame:GetBackdropColor()
				if r then
					origBackdropColors[frame] = { r, g, b, a or 1 }
				end
			end
			if not origBackdropBorderColors[frame] and frame.GetBackdropBorderColor then
				local r, g, b, a = frame:GetBackdropBorderColor()
				if r then
					origBackdropBorderColors[frame] = { r, g, b, a or 1 }
				end
			end
			if not hookedBackdrops[frame] then
				hookedBackdrops[frame] = true
				if frame.SetBackdrop then
					hooksecurefunc(frame, "SetBackdrop", onBackdropSet)
				end
				if frame.SetBackdropColor then
					hooksecurefunc(frame, "SetBackdropColor", onBackdropColorSet)
				end
				if frame.SetBackdropBorderColor then
					hooksecurefunc(frame, "SetBackdropBorderColor", onBackdropColorSet)
				end
			end
			settingBackdropColor = true
			if frame.SetBackdropColor then
				frame:SetBackdropColor(0, 0, 0, 0)
			end
			if frame.SetBackdropBorderColor then
				frame:SetBackdropBorderColor(0, 0, 0, 0)
			end
			settingBackdropColor = false
		else
			settingBackdropColor = true
			local c = origBackdropColors[frame]
			if c and frame.SetBackdropColor then
				frame:SetBackdropColor(c[1], c[2], c[3], c[4])
			end
			local bc = origBackdropBorderColors[frame]
			if bc and frame.SetBackdropBorderColor then
				frame:SetBackdropBorderColor(bc[1], bc[2], bc[3], bc[4])
			end
			settingBackdropColor = false
		end
	end
end

local function findScrollWidgetsInList(sb, bar, ...)
	local count = select("#", ...)
	for i = 1, count do
		local child = select(i, ...)
		if child then
			if not sb then
				if child.ScrollBox then
					sb = child.ScrollBox
				elseif child.GetView and child.GetDataProvider then
					sb = child
				end
			end
			if not bar then
				if child.ScrollBar then
					bar = child.ScrollBar
				elseif child.SetScrollPercentage and child.GetScrollPercentage then
					bar = child
				end
			end
			if sb and bar then
				return sb, bar
			end
		end
	end
	return sb, bar
end

local function getDamageMeterScrollWidgets(dmWindow)
	if not dmWindow then
		return nil, nil
	end
	local sb = dmWindow.ScrollBox or (dmWindow.GetScrollBox and dmWindow:GetScrollBox())
	local bar = dmWindow.ScrollBar or (dmWindow.GetScrollBar and dmWindow:GetScrollBar())
	if (not sb or not bar) and dmWindow.GetChildren then
		sb, bar = findScrollWidgetsInList(sb, bar, dmWindow:GetChildren())
	end
	if not bar and sb and sb.ScrollBar then
		bar = sb.ScrollBar
	end
	return sb, bar
end

-- Single-pass varargs traversal so frame:GetRegions() is called once instead of O(n^2).
local function toggleBgRegionList(hide, includeArtwork, ...)
	local count = select("#", ...)
	for i = 1, count do
		local region = select(i, ...)
		if region and region.IsObjectType and region:IsObjectType("Texture") and region.GetDrawLayer then
			local layer = region:GetDrawLayer()
			if layer == "BACKGROUND" or layer == "BORDER" or (includeArtwork and layer == "ARTWORK") then
				toggleBgRegion(region, hide)
			end
		end
	end
end

function DM.ApplyGenericBackground(dmWindow, hide)
	if not dmWindow then
		return
	end
	toggleBgRegion(dmWindow.Background, hide)
	toggleBgRegion(dmWindow.BackgroundFrame, hide)
	toggleBgRegion(dmWindow.BgFrame, hide)
	toggleBgRegion(dmWindow.NineSlice, hide)
	toggleBgRegion(dmWindow.Bg, hide)
	toggleBgRegion(dmWindow.Backdrop, hide)
	toggleBgRegion(dmWindow.DialogBG, hide)
	toggleBgRegion(dmWindow.Border, hide)
	toggleBgRegion(dmWindow.bg, hide)
	toggleBgRegion(dmWindow.background, hide)
	toggleBgRegion(dmWindow.backdrop, hide)
	toggleBgRegion(dmWindow.bgFrame, hide)
	if dmWindow.GetRegions then
		toggleBgRegionList(hide, true, dmWindow:GetRegions())
	end

	if dmWindow.Header then
		toggleBgRegion(dmWindow.Header.Background, hide)
		toggleBgRegion(dmWindow.Header.Bg, hide)
		toggleBgRegion(dmWindow.Header.NineSlice, hide)
		if dmWindow.Header.GetRegions then
			toggleBgRegionList(hide, false, dmWindow.Header:GetRegions())
		end
	end

	local sb = getDamageMeterScrollWidgets(dmWindow)
	if sb then
		toggleBgRegion(sb.Background, hide)
		toggleBgRegion(sb.Bg, hide)
		toggleBgRegion(sb.NineSlice, hide)
		if sb.GetRegions then
			toggleBgRegionList(hide, true, sb:GetRegions())
		end
		local sbParent = sb.GetParent and sb:GetParent()
		if sbParent and sbParent ~= dmWindow then
			toggleBgRegion(sbParent.Background, hide)
			toggleBgRegion(sbParent.Bg, hide)
			toggleBgRegion(sbParent.NineSlice, hide)
			if sbParent.GetRegions then
				toggleBgRegionList(hide, true, sbParent:GetRegions())
			end
		end
	end
end

function DM.ApplyBackground(dmWindow, hide, provider, channelIdx)
	if not dmWindow then
		return
	end
	local ch = getChannel(channelIdx or DM.GetChannelForWindow(dmWindow) or 1)
	local hideFlag = hide and true or false
	local p = provider or DM.GetActiveProvider(ch.index)
	if dmWindow == ch.lastAppliedBgWindow and hideFlag == ch.lastAppliedBgHide and p == ch.lastAppliedBgProvider then
		return
	end
	ch.lastAppliedBgWindow = dmWindow
	ch.lastAppliedBgHide = hideFlag
	ch.lastAppliedBgProvider = p
	if p and p.applyBackground then
		p.applyBackground(dmWindow, hideFlag, toggleBgRegion, toggleBgRegionList)
	else
		DM.ApplyGenericBackground(dmWindow, hideFlag)
	end
end

local function onControlShow(self)
	if hiddenControls[self] and isAnySlotManaged() then
		if self.SetAlpha then
			self:SetAlpha(0)
		end
		if self.Hide and DM.CanModifyNow(self) then
			self:Hide()
		end
	end
end

local function onControlSetShown(self, shown)
	if shown and hiddenControls[self] and isAnySlotManaged() then
		if self.SetAlpha then
			self:SetAlpha(0)
		end
		if self.Hide and DM.CanModifyNow(self) then
			self:Hide()
		end
	end
end

local function toggleControl(ctrl, hide)
	if not ctrl then
		return
	end
	if hide then
		hiddenControls[ctrl] = true
		if not hookedControls[ctrl] then
			hookedControls[ctrl] = true
			if ctrl.Show then
				hooksecurefunc(ctrl, "Show", onControlShow)
			end
			if ctrl.SetShown then
				hooksecurefunc(ctrl, "SetShown", onControlSetShown)
			end
		end
		if ctrl.SetAlpha then
			ctrl:SetAlpha(0)
		end
		if ctrl.Hide and DM.CanModifyNow(ctrl) then
			ctrl:Hide()
		end
	elseif hiddenControls[ctrl] then
		hiddenControls[ctrl] = nil
		if ctrl.SetAlpha then
			ctrl:SetAlpha(1)
		end
		if ctrl.Show and DM.CanModifyNow(ctrl) then
			ctrl:Show()
		end
	end
end

function DM.ApplyGenericControls(dmWindow, hide)
	if not dmWindow then
		return
	end
	toggleControl(dmWindow.MinimizeButton, hide)
	toggleControl(dmWindow.CloseButton, hide)
	toggleControl(dmWindow.ResizeButton, hide)
	if dmWindow.Header then
		toggleControl(dmWindow.Header.MinimizeButton, hide)
		toggleControl(dmWindow.Header.CloseButton, hide)
	end
end

local function isWindowMinimized(dmWindow)
	if not dmWindow then
		return false
	end
	if dmWindow.IsMinimized and dmWindow:IsMinimized() then
		return true
	end
	local container = dmWindow.MinimizeContainer or (dmWindow.GetMinimizeContainer and dmWindow:GetMinimizeContainer())
	if container and container.IsShown and not container:IsShown() then
		return true
	end
	return false
end

local function hasCombatEntries(dmWindow)
	local sb = getDamageMeterScrollWidgets(dmWindow)
	if sb and sb.GetDataProviderSize then
		return (sb:GetDataProviderSize() or 0) > 0
	end
	return false
end

local function expandWindowBody(dmWindow, container)
	local owner = dmWindow.GetDamageMeterOwner and dmWindow:GetDamageMeterOwner()
	if owner and owner.SetSessionWindowMinimized and owner.GetSessionWindowData then
		local idx, data = owner:GetSessionWindowData(dmWindow)
		if idx and data then
			owner:SetSessionWindowMinimized(dmWindow, false)
			return
		end
	end
	if dmWindow.SetMinimized then
		dmWindow:SetMinimized(false)
	elseif container and container.Show then
		container:Show()
	end
end

local function expandWindow(dmWindow)
	if not dmWindow or forcingExpanded or not DM.CanModifyNow(dmWindow) then
		return false
	end
	local container = dmWindow.MinimizeContainer or (dmWindow.GetMinimizeContainer and dmWindow:GetMinimizeContainer())
	if container and not DM.CanModifyNow(container) then
		return false
	end
	if not isWindowMinimized(dmWindow) then
		return true
	end
	-- Avoid calling SetMinimized(false) from tainted addon code when ScrollBox already holds
	-- secret combat entries, as Blizzard's DamageMeterEntry.lua compares specIconID unsafely.
	if hasCombatEntries(dmWindow) then
		return false
	end

	forcingExpanded = true
	local ok, err = pcall(expandWindowBody, dmWindow, container)
	forcingExpanded = false
	if not ok then
		error(err)
	end
	return not isWindowMinimized(dmWindow)
end

local function onWindowSetMinimized(self, minimized)
	local idx = DM.GetChannelForWindow(self)
	if forcingExpanded or not idx or DM.GetManagedSlot(idx) == nil then
		return
	end
	if minimized then
		if not expandWindow(self) then
			toggleControl(self.MinimizeButton, false)
			if self.Header then
				toggleControl(self.Header.MinimizeButton, false)
			end
		end
	else
		toggleControl(self.MinimizeButton, true)
		if self.Header then
			toggleControl(self.Header.MinimizeButton, true)
		end
	end
end

--- Ensure a managed damage meter window is expanded when safe, or keep its expand button visible until clicked.
--- @param dmWindow Frame|nil
--- @return boolean expanded
function DM.EnsureExpanded(dmWindow)
	if not dmWindow then
		return true
	end
	if not hookedMinimizeWindows[dmWindow] and dmWindow.SetMinimized then
		hookedMinimizeWindows[dmWindow] = true
		hooksecurefunc(dmWindow, "SetMinimized", onWindowSetMinimized)
	end
	return expandWindow(dmWindow)
end

function DM.ApplyControls(dmWindow, hide, provider, channelIdx)
	if not dmWindow then
		return
	end
	local ch = getChannel(channelIdx or DM.GetChannelForWindow(dmWindow) or 1)
	local hideFlag = hide and true or false
	local p = provider or DM.GetActiveProvider(ch.index)
	if dmWindow == ch.lastAppliedCtrlWindow and hideFlag == ch.lastAppliedCtrlHide and p == ch.lastAppliedCtrlProvider and (not hideFlag or not isWindowMinimized(dmWindow)) then
		return
	end
	ch.lastAppliedCtrlWindow = dmWindow
	ch.lastAppliedCtrlHide = hideFlag
	ch.lastAppliedCtrlProvider = p
	local expanded = true
	if hideFlag then
		expanded = DM.EnsureExpanded(dmWindow)
	end
	if p and p.applyControls then
		p.applyControls(dmWindow, hideFlag, toggleControl)
	else
		DM.ApplyGenericControls(dmWindow, hideFlag)
	end
	if hideFlag and not expanded then
		toggleControl(dmWindow.MinimizeButton, false)
		if dmWindow.Header then
			toggleControl(dmWindow.Header.MinimizeButton, false)
		end
	end
end

local function shouldHideCollapsedWidgets()
	return isCollapsedMode and isAnySlotManaged()
end

local function onCollapsedWidgetShow(self)
	if shouldHideCollapsedWidgets() then
		if self.SetAlpha then
			self:SetAlpha(0)
		end
		if self.Hide and DM.CanModifyNow(self) then
			self:Hide()
		end
	end
end

local function onCollapsedWidgetSetShown(self, shown)
	if shown and shouldHideCollapsedWidgets() then
		if self.SetAlpha then
			self:SetAlpha(0)
		end
		if self.Hide and DM.CanModifyNow(self) then
			self:Hide()
		end
	end
end

local function toggleCollapsedWidget(widget, hide)
	if not widget then
		return
	end
	if hide then
		hiddenCollapsedWidgets[widget] = true
		if not hookedCollapsedWidgets[widget] then
			hookedCollapsedWidgets[widget] = true
			if widget.Show then
				hooksecurefunc(widget, "Show", onCollapsedWidgetShow)
			end
			if widget.SetShown then
				hooksecurefunc(widget, "SetShown", onCollapsedWidgetSetShown)
			end
		end
		if widget.SetAlpha then
			widget:SetAlpha(0)
		end
		if widget.Hide and DM.CanModifyNow(widget) then
			widget:Hide()
		end
	elseif hiddenCollapsedWidgets[widget] then
		hiddenCollapsedWidgets[widget] = nil
		if widget.SetAlpha then
			widget:SetAlpha(1)
		end
		if widget.Show and DM.CanModifyNow(widget) then
			widget:Show()
		end
	end
end

local COMPACT_COLLAPSED_LINES = 3

local function computeCompactScrollScale(dmWindow, baseScale)
	local barHeight = (dmWindow.GetBarHeight and dmWindow:GetBarHeight()) or DAMAGE_METER_DEFAULT_BAR_HEIGHT or 25
	local barSpacing = (dmWindow.GetBarSpacing and dmWindow:GetBarSpacing()) or DAMAGE_METER_DEFAULT_BAR_SPACING or 4
	local neededH = COMPACT_COLLAPSED_LINES * barHeight + (COMPACT_COLLAPSED_LINES - 1) * barSpacing
	if neededH <= 0 then
		return baseScale
	end
	local db = getDB()
	local collapsedH = min(db.collapsedHeight or 58, db.expandedHeight or 180)
	local availH = max(32, collapsedH - 10)
	return min(baseScale, max(0.45, (availH / neededH) * baseScale))
end

local function setScaleIfChanged(frame, targetScale)
	if not frame or not frame.SetScale or not targetScale then
		return
	end
	local cur = frame.GetScale and frame:GetScale()
	if not cur or abs(cur - targetScale) > 0.0005 then
		frame:SetScale(targetScale)
	end
end

local function pointMatches(frame, idx, expPoint, expRelTo, expRelPoint, expX, expY)
	local p, relTo, rp, x, y = frame:GetPoint(idx)
	if p ~= expPoint or relTo ~= expRelTo or rp ~= expRelPoint then
		return false
	end
	return abs((x or 0) - expX) <= 0.25 and abs((y or 0) - expY) <= 0.25
end

local function pointsMatch2(frame, p1, rel1, rp1, x1, y1, p2, rel2, rp2, x2, y2)
	if not frame.GetNumPoints or not frame.GetPoint or frame:GetNumPoints() ~= 2 then
		return false
	end
	return pointMatches(frame, 1, p1, rel1, rp1, x1, y1) and pointMatches(frame, 2, p2, rel2, rp2, x2, y2)
end

local function restoreScrollBoxScale(sb)
	if not sb or origScrollBoxScale[sb] == nil then
		return
	end
	local origScale = origScrollBoxScale[sb]
	origScrollBoxScale[sb] = nil
	setScaleIfChanged(sb, origScale)
end

local applyScrollBoxLayout

local function onScrollBoxSetPoint(self)
	if applyingScrollBoxLayout or not isAnySlotManaged() then
		return
	end
	local compact = getDB().damageMeterCompactCollapsed == true
	for i = 1, 2 do
		if DM.GetManagedSlot(i) ~= nil then
			local dmWindow = DM.GetWindow(i)
			if dmWindow then
				local sb, bar = getDamageMeterScrollWidgets(dmWindow)
				if self == sb and (isCollapsedMode or compact) then
					applyScrollBoxLayout(dmWindow, sb, bar, isCollapsedMode, compact)
					return
				end
			end
		end
	end
end

applyScrollBoxLayout = function(dmWindow, sb, bar, hide, compact)
	if not dmWindow or not sb or not DM.CanModifyNow(sb) then
		return
	end
	local localPlayerEntry = (dmWindow.GetLocalPlayerEntry and dmWindow:GetLocalPlayerEntry())
		or (dmWindow.MinimizeContainer and dmWindow.MinimizeContainer.LocalPlayerEntry)

	if not hookedScrollBoxAnchors[sb] and sb.SetPoint then
		hookedScrollBoxAnchors[sb] = true
		hooksecurefunc(sb, "SetPoint", onScrollBoxSetPoint)
	end

	if (hide or compact) and not origScrollBoxPoints[sb] and sb.GetNumPoints and sb.GetPoint then
		local pts = {}
		local numPoints = sb:GetNumPoints() or 0
		for i = 1, numPoints do
			pts[i] = { sb:GetPoint(i) }
		end
		origScrollBoxPoints[sb] = pts
	end

	local scale = (sb.GetScale and sb:GetScale()) or 1
	if compact and sb.SetScale then
		if origScrollBoxScale[sb] == nil then
			origScrollBoxScale[sb] = scale
		end
		scale = computeCompactScrollScale(dmWindow, origScrollBoxScale[sb])
		setScaleIfChanged(sb, scale)
		if localPlayerEntry and localPlayerEntry.SetScale then
			if origScrollBoxScale[localPlayerEntry] == nil then
				origScrollBoxScale[localPlayerEntry] = (localPlayerEntry.GetScale and localPlayerEntry:GetScale()) or 1
			end
			setScaleIfChanged(localPlayerEntry, scale)
		end
	else
		restoreScrollBoxScale(sb)
		restoreScrollBoxScale(localPlayerEntry)
		scale = (sb.GetScale and sb:GetScale()) or 1
	end

	if not (sb.ClearAllPoints and sb.SetPoint) then
		return
	end

	local invScale = (scale > 0) and (1 / scale) or 1
	applyingScrollBoxLayout = true
	if hide then
		local x1, y1 = 2 * invScale, -4 * invScale
		local x2, y2 = -2 * invScale, 2 * invScale
		if not pointsMatch2(sb, "TOPLEFT", dmWindow, "TOPLEFT", x1, y1, "BOTTOMRIGHT", dmWindow, "BOTTOMRIGHT", x2, y2) then
			sb:ClearAllPoints()
			sb:SetPoint("TOPLEFT", dmWindow, "TOPLEFT", x1, y1)
			sb:SetPoint("BOTTOMRIGHT", dmWindow, "BOTTOMRIGHT", x2, y2)
		end
	elseif compact and dmWindow.Header then
		local rightOffset = (bar and bar.IsShown and bar:IsShown()) and -16 or -1
		local x1, y1 = 5 * invScale, -2 * invScale
		local x2, y2 = rightOffset * invScale, 6 * invScale
		if not pointsMatch2(sb, "TOPLEFT", dmWindow.Header, "BOTTOMLEFT", x1, y1, "BOTTOMRIGHT", dmWindow, "BOTTOMRIGHT", x2, y2) then
			sb:ClearAllPoints()
			sb:SetPoint("TOPLEFT", dmWindow.Header, "BOTTOMLEFT", x1, y1)
			sb:SetPoint("BOTTOMRIGHT", dmWindow, "BOTTOMRIGHT", x2, y2)
		end
	elseif origScrollBoxPoints[sb] then
		sb:ClearAllPoints()
		for _, pt in ipairs(origScrollBoxPoints[sb]) do
			sb:SetPoint(pt[1], pt[2], pt[3], pt[4], pt[5])
		end
	end
	applyingScrollBoxLayout = false
end

function DM.GetTopInset(dmWindow, collapsed, channelIdx)
	if not dmWindow then
		return 0
	end
	local idx = channelIdx or DM.GetChannelForWindow(dmWindow) or 1
	local p = DM.GetActiveProvider(idx)
	if p and p.getTopInset then
		local isCol = collapsed
		if isCol == nil then
			isCol = isCollapsedMode
		end
		return p.getTopInset(dmWindow, isCol) or 0
	end
	return 0
end

function DM.ApplyCollapsedState(dmWindow, collapsed, forceRestore, channelIdx)
	isCollapsedMode = collapsed and true or false
	if not dmWindow then
		return
	end
	local ch = getChannel(channelIdx or DM.GetChannelForWindow(dmWindow) or 1)
	local hide = isCollapsedMode
	local sb, bar = getDamageMeterScrollWidgets(dmWindow)

	toggleCollapsedWidget(dmWindow.Header, hide)
	toggleCollapsedWidget(dmWindow.DamageMeterTypeDropdown, hide)
	toggleCollapsedWidget(dmWindow.SessionDropdown, hide)
	toggleCollapsedWidget(dmWindow.SettingsDropdown, hide)
	toggleCollapsedWidget(dmWindow.SessionTimer, hide)
	toggleCollapsedWidget(bar, hide)
	if dmWindow.Header then
		toggleCollapsedWidget(dmWindow.Header.DamageMeterTypeDropdown, hide)
		toggleCollapsedWidget(dmWindow.Header.SessionDropdown, hide)
		toggleCollapsedWidget(dmWindow.Header.SettingsDropdown, hide)
		toggleCollapsedWidget(dmWindow.Header.SessionTimer, hide)
	end

	local p = DM.GetActiveProvider(ch.index)
	if p and p.applyCollapsed then
		p.applyCollapsed(dmWindow, hide, toggleCollapsedWidget)
	end
	if not forceRestore and p and p.getTopInset and dmWindow == ch.activeManagedWindow and ch.activeAnchorParent and ch.activeAnchorCfg and DM.CanModifyNow(dmWindow) then
		local topInset = (p.getTopInset(dmWindow, hide) or 0) + (ch.activeTopOffset or 0)
		dmWindow:ClearAllPoints()
		dmWindow:SetPoint("BOTTOM", ch.activeAnchorParent, "BOTTOM", 0, ch.activeBottomOffset)
		dmWindow:SetPoint("TOP", ch.activeAnchorParent, "TOP", 0, -topInset)
		dmWindow:SetPoint(ch.activeAnchorCfg.point, ch.activeAnchorParent, ch.activeAnchorCfg.point, ch.activeAnchorCfg.offset, 0)
	end

	local compact = (not forceRestore) and DM.GetManagedSlot(ch.index) ~= nil and getDB().damageMeterCompactCollapsed == true
	if sb and DM.CanModifyNow(sb) then
		applyScrollBoxLayout(dmWindow, sb, bar, hide, compact)
	else
		local localPlayerEntry = (dmWindow.GetLocalPlayerEntry and dmWindow:GetLocalPlayerEntry())
			or (dmWindow.MinimizeContainer and dmWindow.MinimizeContainer.LocalPlayerEntry)
		restoreScrollBoxScale(sb)
		restoreScrollBoxScale(localPlayerEntry)
	end
end

local function getHeaderColorRGB()
	local db = getDB()
	local hex = db.damageMeterHeaderColor or (ns.DEFAULTS and ns.DEFAULTS.damageMeterHeaderColor) or "ffa335ee"
	if ns.ParseHexRGB then
		return ns.ParseHexRGB(hex, "ffa335ee")
	end
	return 0.64, 0.21, 0.93
end

local function onHeaderFontStringSetColor(self)
	if settingHeaderColor or not isAnySlotManaged() then
		return
	end
	local r, g, b = getHeaderColorRGB()
	settingHeaderColor = true
	self:SetTextColor(r, g, b)
	settingHeaderColor = false
end

local function styleHeaderFontString(fs, apply, r, g, b)
	if not fs or not fs.SetTextColor then
		return
	end
	if apply then
		if not origHeaderTextColors[fs] and fs.GetTextColor then
			origHeaderTextColors[fs] = { fs:GetTextColor() }
		end
		if not hookedHeaderFontStrings[fs] then
			hookedHeaderFontStrings[fs] = true
			hooksecurefunc(fs, "SetTextColor", onHeaderFontStringSetColor)
		end
		settingHeaderColor = true
		fs:SetTextColor(r, g, b)
		settingHeaderColor = false
	elseif origHeaderTextColors[fs] then
		local c = origHeaderTextColors[fs]
		settingHeaderColor = true
		fs:SetTextColor(c[1] or 1, c[2] or 0.82, c[3] or 0, c[4] or 1)
		settingHeaderColor = false
	end
end

local function styleHeaderTexture(tex, apply, r, g, b)
	if not tex or not tex.SetVertexColor then
		return
	end
	if apply then
		if not origHeaderTexColors[tex] and tex.GetVertexColor then
			origHeaderTexColors[tex] = { tex:GetVertexColor() }
		end
		if tex.SetDesaturated then
			tex:SetDesaturated(true)
		end
		tex:SetVertexColor(r, g, b)
	elseif origHeaderTexColors[tex] then
		local c = origHeaderTexColors[tex]
		if tex.SetDesaturated then
			tex:SetDesaturated(false)
		end
		tex:SetVertexColor(c[1] or 1, c[2] or 1, c[3] or 1, c[4] or 1)
	end
end

local function styleHeaderRegionList(apply, r, g, b, includeTextures, ...)
	local count = select("#", ...)
	for i = 1, count do
		local region = select(i, ...)
		if region and region.IsObjectType then
			if region:IsObjectType("FontString") then
				styleHeaderFontString(region, apply, r, g, b)
			elseif includeTextures and region:IsObjectType("Texture") then
				styleHeaderTexture(region, apply, r, g, b)
			end
		end
	end
end

local function styleHeaderButton(btn, apply, r, g, b)
	if not btn then
		return
	end
	styleHeaderFontString(btn.Text or btn.TypeName or (btn.GetFontString and btn:GetFontString()), apply, r, g, b)
	styleHeaderTexture(btn.Icon, apply, r, g, b)
	styleHeaderTexture(btn.Arrow, apply, r, g, b)
	if btn.GetNormalTexture then
		styleHeaderTexture(btn:GetNormalTexture(), apply, r, g, b)
	end
	if btn.GetPushedTexture then
		styleHeaderTexture(btn:GetPushedTexture(), apply, r, g, b)
	end
	if btn.GetHighlightTexture then
		styleHeaderTexture(btn:GetHighlightTexture(), apply, r, g, b)
	end
	if btn.GetRegions then
		styleHeaderRegionList(apply, r, g, b, true, btn:GetRegions())
	end
end

function DM.ApplyHeaderStyle(dmWindow, apply, channelIdx)
	if not dmWindow then
		return
	end
	local ch = getChannel(channelIdx or DM.GetChannelForWindow(dmWindow) or 1)
	local applyFlag = apply and true or false
	local db = getDB()
	local hex = db.damageMeterHeaderColor or (ns.DEFAULTS and ns.DEFAULTS.damageMeterHeaderColor) or "ffa335ee"
	if dmWindow == ch.lastAppliedHeaderWindow and applyFlag == ch.lastAppliedHeaderApply and (not applyFlag or hex == ch.lastAppliedHeaderHex) then
		return
	end
	ch.lastAppliedHeaderWindow = dmWindow
	ch.lastAppliedHeaderApply = applyFlag
	ch.lastAppliedHeaderHex = hex
	local r, g, b = getHeaderColorRGB()

	if dmWindow.GetRegions then
		styleHeaderRegionList(applyFlag, r, g, b, false, dmWindow:GetRegions())
	end
	if dmWindow.Header then
		styleHeaderFontString(dmWindow.Header.Text or dmWindow.Header.Title or dmWindow.Header.TypeName or dmWindow.Header.SessionName, applyFlag, r, g, b)
		if dmWindow.Header.GetRegions then
			styleHeaderRegionList(applyFlag, r, g, b, false, dmWindow.Header:GetRegions())
		end
		styleHeaderButton(dmWindow.Header.DamageMeterTypeDropdown, applyFlag, r, g, b)
		styleHeaderButton(dmWindow.Header.SessionDropdown, applyFlag, r, g, b)
		styleHeaderButton(dmWindow.Header.SettingsDropdown, applyFlag, r, g, b)
	end

	styleHeaderButton(dmWindow.DamageMeterTypeDropdown, applyFlag, r, g, b)
	styleHeaderButton(dmWindow.SessionDropdown, applyFlag, r, g, b)
	styleHeaderButton(dmWindow.SettingsDropdown, applyFlag, r, g, b)
	styleHeaderFontString(dmWindow.SessionTimer, applyFlag, r, g, b)
	local p = DM.GetActiveProvider(ch.index)
	if p and p.applyHeaderStyle then
		p.applyHeaderStyle(dmWindow, applyFlag, r, g, b, styleHeaderButton, styleHeaderFontString)
	end
end

local function reanchorActiveWindowBody(ch)
	if ch.activeWidth and ch.activeManagedWindow.SetWidth then
		ch.activeManagedWindow:SetWidth(ch.activeWidth)
	end
	local topInset = DM.GetTopInset(ch.activeManagedWindow, isCollapsedMode, ch.index) + (ch.activeTopOffset or 0)
	ch.activeManagedWindow:ClearAllPoints()
	ch.activeManagedWindow:SetPoint("BOTTOM", ch.activeAnchorParent, "BOTTOM", 0, ch.activeBottomOffset)
	ch.activeManagedWindow:SetPoint("TOP", ch.activeAnchorParent, "TOP", 0, -topInset)
	ch.activeManagedWindow:SetPoint(ch.activeAnchorCfg.point, ch.activeAnchorParent, ch.activeAnchorCfg.point, ch.activeAnchorCfg.offset, 0)
	if ch.activeWidth and ch.activeManagedProvider and ch.activeManagedProvider.onAnchor then
		ch.activeManagedProvider.onAnchor(ch.activeManagedWindow, ch.activeWidth)
	end
end

local function reanchorActiveWindow(ch)
	if applyingWindowGeometry or not ch or not ch.activeManagedWindow or not ch.activeAnchorParent or not ch.activeAnchorCfg or not DM.CanModifyNow(ch.activeManagedWindow) then
		return
	end
	applyingWindowGeometry = true
	local ok, err = pcall(reanchorActiveWindowBody, ch)
	applyingWindowGeometry = false
	if not ok then
		error(err)
	end
end

local function onManagedWindowStartMoving(self)
	if restoringWindow then
		return
	end
	local db = getDB()
	for i = 1, 2 do
		local ch = channels[i]
		local anchor = (i == 2) and db.secondaryMeterAnchor or db.damageMeterAnchor
		if VALID_SLOTS[anchor] and ch.activeManagedWindow and (self == ch.activeManagedWindow or (self.GetParent and self:GetParent() == ch.activeManagedWindow)) then
			if self.StopMovingOrSizing then
				self:StopMovingOrSizing()
			end
			reanchorActiveWindow(ch)
			return
		end
	end
end

local function lockFrameMovement(frame, lock, keepMovable)
	if not frame or not DM.CanModifyNow(frame) then
		return
	end
	if lock then
		if not keepMovable then
			if origMovableByWindow[frame] == nil and frame.IsMovable then
				origMovableByWindow[frame] = frame:IsMovable() and true or false
			end
			if frame.SetMovable then
				frame:SetMovable(false)
			end
		end
		if frame.RegisterForDrag then
			frame:RegisterForDrag()
		end
		if not hookedMoveWindows[frame] and frame.StartMoving then
			hookedMoveWindows[frame] = true
			hooksecurefunc(frame, "StartMoving", onManagedWindowStartMoving)
		end
	elseif origMovableByWindow[frame] ~= nil then
		local wasMovable = origMovableByWindow[frame]
		origMovableByWindow[frame] = nil
		if frame.SetMovable then
			frame:SetMovable(wasMovable)
		end
		if wasMovable and frame.RegisterForDrag then
			frame:RegisterForDrag("LeftButton")
		end
	end
end

local function restoreManagedWindowBody(dmWindow, provider, sharedSlotHidden, ch)
	if sharedSlotHidden then
		sharedSlotHidden[dmWindow] = nil
	end
	local idx = ch and ch.index or 1
	DM.ApplyCollapsedState(dmWindow, false, true, idx)
	DM.ApplyHeaderStyle(dmWindow, false, idx)
	DM.ApplyBackground(dmWindow, false, provider, idx)
	DM.ApplyControls(dmWindow, false, provider, idx)
	if provider and provider.applyLock then
		provider.applyLock(dmWindow, false, lockFrameMovement)
	end
	lockFrameMovement(dmWindow, false)
	if ch then
		ch.lastAppliedBgWindow, ch.lastAppliedBgHide, ch.lastAppliedBgProvider = nil, nil, nil
		ch.lastAppliedCtrlWindow, ch.lastAppliedCtrlHide, ch.lastAppliedCtrlProvider = nil, nil, nil
		ch.lastAppliedHeaderWindow, ch.lastAppliedHeaderApply, ch.lastAppliedHeaderHex = nil, nil, nil
	end
	local savedPoints = origPointsByWindow[dmWindow]
	if savedPoints and dmWindow.ClearAllPoints and dmWindow.SetPoint then
		dmWindow:ClearAllPoints()
		for _, pt in ipairs(savedPoints) do
			dmWindow:SetPoint(pt[1], pt[2], pt[3], pt[4], pt[5])
		end
	end
	local savedSize = origSizeByWindow[dmWindow]
	if savedSize and dmWindow.SetSize then
		dmWindow:SetSize(savedSize[1], savedSize[2])
	end
	if provider and provider.onRestore then
		provider.onRestore(dmWindow)
	elseif provider and provider.isEnabled and provider.isEnabled() then
		dmWindow:Show()
	end
end

local function restoreManagedWindow(dmWindow, provider, sharedSlotHidden, ch)
	if not dmWindow then
		return false
	end
	if not DM.CanModifyNow(dmWindow) then
		return true
	end
	restoringWindow = true
	local ok, err = pcall(restoreManagedWindowBody, dmWindow, provider, sharedSlotHidden, ch)
	restoringWindow = false
	if not ok then
		error(err)
	end
	return false
end

local function anchorToSlotBody(ch, addon, dmWindow, width, cfg)
	if dmWindow.SetClampedToScreen then
		dmWindow:SetClampedToScreen(false)
	end
	dmWindow:SetWidth(width)
	if dmWindow.SetLength then
		dmWindow:SetLength(width)
	end
	local topInset = DM.GetTopInset(dmWindow, isCollapsedMode, ch.index) + (ch.activeTopOffset or 0)
	dmWindow:ClearAllPoints()
	dmWindow:SetPoint("BOTTOM", addon, "BOTTOM", 0, ch.activeBottomOffset)
	dmWindow:SetPoint("TOP", addon, "TOP", 0, -topInset)
	dmWindow:SetPoint(cfg.point, addon, cfg.point, cfg.offset, 0)
	lockFrameMovement(dmWindow, true, ch.activeManagedProvider and ch.activeManagedProvider.keepWindowMovable)
	if ch.activeManagedProvider and ch.activeManagedProvider.applyLock then
		ch.activeManagedProvider.applyLock(dmWindow, true, lockFrameMovement)
	end
	if ch.activeManagedProvider and ch.activeManagedProvider.onAnchor then
		ch.activeManagedProvider.onAnchor(dmWindow, width)
	end
end

function DM.AnchorToSlot(addon, dmWindow, slot, width, anchorSlots, sharedSlotHidden, bottomOffset, channelIdx, extraTopOffset)
	local cfg = anchorSlots and anchorSlots[slot]
	if not dmWindow or not cfg then
		return false, false
	end
	local ch = getChannel(channelIdx or 1)
	if ch.activeManagedWindow and ch.activeManagedWindow ~= dmWindow then
		if restoreManagedWindow(ch.activeManagedWindow, ch.activeManagedProvider, sharedSlotHidden, ch) then
			return false, true
		end
		ch.activeManagedWindow = nil
		ch.activeManagedProvider = nil
	end
	if not DM.CanModifyNow(dmWindow) then
		return false, true
	end
	if not origPointsByWindow[dmWindow] and dmWindow.GetNumPoints and dmWindow.GetPoint then
		local pts = {}
		local numPoints = dmWindow:GetNumPoints() or 0
		for i = 1, numPoints do
			pts[i] = { dmWindow:GetPoint(i) }
		end
		origPointsByWindow[dmWindow] = pts
		if dmWindow.GetSize then
			local w, h = dmWindow:GetSize()
			if w and h and w > 0 and h > 0 then
				origSizeByWindow[dmWindow] = { w, h }
			end
		end
	end
	ch.activeManagedWindow = dmWindow
	ch.activeManagedProvider = DM.GetActiveProvider(ch.index)
	ch.activeAnchorParent = addon
	ch.activeAnchorCfg = cfg
	ch.activeBottomOffset = bottomOffset or 4
	ch.activeTopOffset = extraTopOffset or 0
	ch.activeWidth = width
	applyingWindowGeometry = true
	local ok, err = pcall(anchorToSlotBody, ch, addon, dmWindow, width, cfg)
	applyingWindowGeometry = false
	if not ok then
		error(err)
	end
	return true, false
end

local function restoreChannel(ch, sharedSlotHidden)
	if ch.tab then
		ch.tab:Hide()
	end
	if not ch.activeManagedWindow then
		return false
	end
	if restoreManagedWindow(ch.activeManagedWindow, ch.activeManagedProvider, sharedSlotHidden, ch) then
		return true
	end
	ch.activeManagedWindow = nil
	ch.activeManagedProvider = nil
	ch.activeAnchorParent = nil
	ch.activeAnchorCfg = nil
	ch.activeWidth = nil
	return false
end

function DM.Restore(sharedSlotHidden, channelIdx)
	if channelIdx == nil then
		local d1 = restoreChannel(channels[1], sharedSlotHidden)
		local d2 = restoreChannel(channels[2], sharedSlotHidden)
		return d1 or d2
	end
	return restoreChannel(getChannel(channelIdx), sharedSlotHidden)
end

function DM.GetTab(channelIdx)
	return getChannel(channelIdx).tab
end

local function getChannelTabLabel(channelIdx)
	local L = ns.L or {}
	local p = DM.GetActiveProvider(channelIdx)
	if p and p.tabLabelKey and L[p.tabLabelKey] then
		return L[p.tabLabelKey]
	end
	if channelIdx == 2 then
		return L.TAB_SECONDARY_METER or "Meter 2"
	end
	return L.TAB_DAMAGE_METER or "Damage Meter"
end

local setBlizzardTabArt
do
	local BLIZZ_TAB_BG_KEYS = { "Left", "Middle", "Right" }
	local BLIZZ_TAB_ACTIVE_KEYS = { "ActiveLeft", "ActiveMiddle", "ActiveRight" }
	local BLIZZ_TAB_HIGHLIGHT_KEYS = { "HighlightLeft", "HighlightMiddle", "HighlightRight" }

	setBlizzardTabArt = function(tab, show, selected)
		local tint = DEFAULT_TAB_SELECTED_COLOR_TABLE
		local r = (tint and tint.r) or 1
		local g = (tint and tint.g) or 0.5
		local b = (tint and tint.b) or 0.25

		for i = 1, #BLIZZ_TAB_BG_KEYS do
			local tex = tab[BLIZZ_TAB_BG_KEYS[i]]
			if tex then
				if show then
					tex:SetAlpha(1)
					tex:Show()
				else
					tex:Hide()
				end
			end
		end
		for i = 1, #BLIZZ_TAB_ACTIVE_KEYS do
			local tex = tab[BLIZZ_TAB_ACTIVE_KEYS[i]]
			if tex then
				if show and selected then
					tex:SetVertexColor(r, g, b)
					tex:SetAlpha(1)
					tex:Show()
				else
					tex:Hide()
				end
			end
		end
		for i = 1, #BLIZZ_TAB_HIGHLIGHT_KEYS do
			local tex = tab[BLIZZ_TAB_HIGHLIGHT_KEYS[i]]
			if tex then
				if show then
					tex:SetVertexColor(r, g, b)
					tex:SetAlpha(1)
				else
					tex:SetAlpha(0)
				end
			end
		end
	end
end

function DM.EnsureTab(onClick, onEnter, onLeave, channelIdx)
	local ch = getChannel(channelIdx)
	if ch.tab then
		return ch.tab
	end
	local isSecondary = (ch.index == 2)
	local frameName = isSecondary and "oPanelSecondaryMeterTab" or "oPanelDamageMeterTab"
	local ok, tab = pcall(CreateFrame, "Button", frameName, UIParent, "ChatTabArtTemplate")
	if not ok or not tab then
		tab = CreateFrame("Button", frameName, UIParent)
	end
	tab.dmChannel = ch.index
	tab:SetAlpha(1)
	tab:SetHeight((ChatFrame1Tab and ChatFrame1Tab:GetHeight()) or 32)
	tab:SetWidth(96)
	tab:RegisterForClicks("LeftButtonUp")

	local fs = tab:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	fs:SetText(getChannelTabLabel(ch.index))
	tab.Text = fs

	local fallbackBg = tab:CreateTexture(nil, "BACKGROUND", nil, -2)
	fallbackBg:SetColorTexture(0.08, 0.08, 0.1, 0.7)
	fallbackBg:SetPoint("TOPLEFT", tab, "TOPLEFT", 2, -6)
	fallbackBg:SetPoint("BOTTOMRIGHT", tab, "BOTTOMRIGHT", -2, 2)
	tab.fallbackBg = fallbackBg

	tab:SetScript("OnClick", onClick)
	tab:SetScript("OnEnter", onEnter)
	tab:SetScript("OnLeave", onLeave)

	ch.tab = tab
	return tab
end

function DM.PositionLeftTab(getTabForFrame, channelIdx)
	local ch = getChannel(channelIdx)
	local tab = ch.tab
	if not tab or DM.GetManagedSlot(ch.index) ~= "left" or InCombatLockdown() then
		return
	end
	local primaryTab = (GENERAL_CHAT_DOCK and GENERAL_CHAT_DOCK.primary and getTabForFrame(GENERAL_CHAT_DOCK.primary)) or ChatFrame1Tab
	local rightmostTab = primaryTab
	local rightmostEdge = (primaryTab and primaryTab.GetRight and primaryTab:GetRight()) or 0

	if GENERAL_CHAT_DOCK then
		local docked = (FCFDock_GetChatFrames and FCFDock_GetChatFrames(GENERAL_CHAT_DOCK)) or GENERAL_CHAT_DOCK.DOCKED_CHAT_FRAMES or {}
		for _, cf in ipairs(docked) do
			local t = getTabForFrame(cf)
			if t and t.IsShown and t:IsShown() and t.GetRight then
				local r = t:GetRight()
				if r and r > rightmostEdge then
					rightmostEdge = r
					rightmostTab = t
				end
			end
		end
	end

	if ch.index == 2 and channels[1].tab and channels[1].tab:IsShown() and DM.GetManagedSlot(1) == "left" and channels[1].tab.GetRight then
		local r = channels[1].tab:GetRight()
		if r and r > rightmostEdge then
			rightmostEdge = r
			rightmostTab = channels[1].tab
		end
	end

	local onTop = ns.IsPanelOnTop and ns.IsPanelOnTop() == true
	if rightmostTab then
		tab:ClearAllPoints()
		if onTop then
			tab:SetPoint("TOPLEFT", rightmostTab, "TOPRIGHT", 0, 0)
		else
			tab:SetPoint("BOTTOMLEFT", rightmostTab, "BOTTOMRIGHT", 0, 0)
		end
	elseif ChatFrame1 then
		tab:ClearAllPoints()
		if onTop then
			tab:SetPoint("TOPLEFT", ChatFrame1, "BOTTOMLEFT", 0, -3)
		else
			tab:SetPoint("BOTTOMLEFT", ChatFrame1, "TOPLEFT", 0, 3)
		end
	end
end

function DM.StyleTab(isFaneEnabledFn, isTabSelectedFn, applyTabTextColorFn, applyTabTextLayoutFn, applyTabBackgroundFn, hideCustomBgFn, channelIdx)
	local ch = getChannel(channelIdx)
	local tab = ch.tab
	if not tab or not tab:IsShown() then
		return
	end
	local tabHeight = (ChatFrame1Tab and ChatFrame1Tab.GetHeight and ChatFrame1Tab:GetHeight()) or 32
	if tabHeight > 0 then
		tab:SetHeight(tabHeight)
	end
	if tab.Text then
		tab.Text:SetText(getChannelTabLabel(ch.index))
	end

	if ns.Glass and ns.Glass.IsTabStyleActive and ns.Glass.IsTabStyleActive() then
		setBlizzardTabArt(tab, false, false)
		if hideCustomBgFn then
			hideCustomBgFn(tab)
		end
		if tab.fallbackBg then
			tab.fallbackBg:Hide()
		end
		local managedAlpha = ns.Tabs and ns.Tabs.GetManagedTabAlpha and ns.Tabs.GetManagedTabAlpha(tab)
		tab:SetAlpha(managedAlpha ~= nil and managedAlpha or 1)
		ns.Glass.StyleTab(tab, isTabSelectedFn(tab), tab._glassHover == true, DM.GetManagedSlot(ch.index) ~= "left")
		return
	elseif ns.Glass and ns.Glass.ClearTabStyle then
		ns.Glass.ClearTabStyle(tab)
	end

	if isFaneEnabledFn() then
		setBlizzardTabArt(tab, false, false)
		if tab.fallbackBg then
			tab.fallbackBg:Hide()
		end
		local managedAlpha = ns.Tabs and ns.Tabs.GetManagedTabAlpha and ns.Tabs.GetManagedTabAlpha(tab)
		tab:SetAlpha(managedAlpha ~= nil and managedAlpha or 1)
		applyTabTextColorFn(tab)
		local textW = tab.Text and tab.Text.GetStringWidth and tab.Text:GetStringWidth() or 64
		tab:SetWidth(max(64, floor(textW + 24)))
		applyTabTextLayoutFn(tab, tab.Text)
		applyTabBackgroundFn(tab)
	else
		if hideCustomBgFn then
			hideCustomBgFn(tab)
		end
		local hasBlizzArt = tab.Left ~= nil
		if tab.fallbackBg then
			tab.fallbackBg:SetShown(not hasBlizzArt)
		end
		local selected = isTabSelectedFn(tab)
		setBlizzardTabArt(tab, hasBlizzArt, selected)
		tab:SetAlpha((tab._glassHover or selected) and 1 or 0.65)
		local fs = tab.Text
		if fs then
			local inherit = GameFontNormalSmall
			if inherit and inherit.GetFont then
				local font, size, flags = inherit:GetFont()
				if font and size then
					fs:SetFont(font, size, flags or "")
				end
			end
			if fs.SetWidth then
				fs:SetWidth(0)
			end
			local textW = fs.GetStringWidth and fs:GetStringWidth() or 64
			tab:SetWidth(max(64, floor(textW + 24)))
			fs:ClearAllPoints()
			if hasBlizzArt then
				fs:SetPoint("CENTER", tab, "CENTER", 0, -5)
			else
				fs:SetPoint("TOPLEFT", tab, "TOPLEFT", 2, -6)
				fs:SetPoint("BOTTOMRIGHT", tab, "BOTTOMRIGHT", -2, 2)
			end
			if fs.SetJustifyH then
				fs:SetJustifyH("CENTER")
			end
			if fs.SetJustifyV then
				fs:SetJustifyV("MIDDLE")
			end
			if hasBlizzArt then
				local nr = (NORMAL_FONT_COLOR and NORMAL_FONT_COLOR.r) or 1
				local ng = (NORMAL_FONT_COLOR and NORMAL_FONT_COLOR.g) or 0.82
				local nb = (NORMAL_FONT_COLOR and NORMAL_FONT_COLOR.b) or 0
				fs:SetTextColor(nr, ng, nb)
			elseif selected then
				fs:SetTextColor(1, 0.82, 0)
			else
				fs:SetTextColor(0.75, 0.75, 0.75)
			end
		end
	end
end

-- Built-in providers (ordered by auto-detect priority)
local function isBlizzardDamageMeterAvailable()
	if C_DamageMeter and C_DamageMeter.IsDamageMeterAvailable then
		if not C_DamageMeter.IsDamageMeterAvailable() then
			return false
		end
	end
	if C_CVar and C_CVar.GetCVarBool then
		if not C_CVar.GetCVarBool("damageMeterEnabled") then
			return false
		end
	elseif GetCVarBool then
		if not GetCVarBool("damageMeterEnabled") then
			return false
		end
	end
	return true
end

local function getBlizzardWindow(idx)
	local globalName = "DamageMeterSessionWindow" .. tostring(idx)
	if _G[globalName] then
		return _G[globalName]
	end
	if _G.DamageMeter and _G.DamageMeter.sessionWindows and _G.DamageMeter.sessionWindows[idx] then
		return _G.DamageMeter.sessionWindows[idx]
	end
	if idx == 1 then
		return _G.DamageMeterFrame
	end
	return nil
end

DM.RegisterProvider({
	id = "blizzard",
	addonName = "Blizzard_DamageMeter",
	getWindow = function()
		return getBlizzardWindow(1)
	end,
	isEnabled = function()
		return isBlizzardDamageMeterAvailable() and getBlizzardWindow(1) ~= nil
	end,
	onRestore = function(win)
		if win.UpdateShownState then
			win:UpdateShownState()
		else
			win:Show()
		end
	end,
})

local DETAILS_HEADER_KEYS = {
	"top_bg",
	"top_bar",
	"ball",
	"ball_point",
	"emblem",
	"fechar",
	"report",
	"reset",
	"segment",
	"mode",
	"attribute",
	"plugin_icon",
	"button_stretch",
	"attribute_text",
	"options",
	"config",
	"segments",
	"bookmark",
	"instances",
	"menu_bg",
	"titlebar",
}

local function sweepAboveList(extras, winTop, excludeA, excludeB, toggleCollapsedWidgetFn, ...)
	local count = select("#", ...)
	for i = 1, count do
		local w = select(i, ...)
		if w and w ~= excludeA and w ~= excludeB and w.GetTop and w.GetBottom then
			local top, bottom = w:GetTop(), w:GetBottom()
			if top and bottom and top > winTop + 1 and bottom >= winTop - 6 then
				extras[w] = true
				toggleCollapsedWidgetFn(w, true)
			end
		end
	end
end

local function sweepAboveFrame(extras, container, winTop, excludeA, excludeB, toggleCollapsedWidgetFn)
	if not container or not winTop then
		return
	end
	if container.GetChildren then
		sweepAboveList(extras, winTop, excludeA, excludeB, toggleCollapsedWidgetFn, container:GetChildren())
	end
	if container.GetRegions then
		sweepAboveList(extras, winTop, excludeA, excludeB, toggleCollapsedWidgetFn, container:GetRegions())
	end
end

local function makeDetailsProvider(id, windowIdx, getInstOverride)
	local function getInst()
		if getInstOverride then
			return getInstOverride()
		end
		if windowIdx and _G.Details and _G.Details.GetWindow then
			return _G.Details:GetWindow(windowIdx)
		end
		return nil
	end

	local function getUpFrame(win, inst)
		local idx = (inst and inst.meu_id) or windowIdx
		return (win and win.up_frame) or (idx and _G["DetailsUpFrame" .. tostring(idx)]) or nil
	end

	local function getWin()
		if not getInstOverride and windowIdx then
			local bf = _G["DetailsBaseFrame" .. tostring(windowIdx)]
			if bf then
				return bf
			end
		end
		local inst = getInst()
		if inst and inst.baseframe then
			return inst.baseframe
		end
		return nil
	end

	return {
		id = id,
		addonName = "Details",
		getWindow = getWin,
		isEnabled = function()
			return getWin() ~= nil
		end,
		getTopInset = function(win, collapsed)
			if collapsed then
				return 4
			end
			local inst = getInst()
			local up = getUpFrame(win, inst)
			if up and up.GetHeight then
				local h = up:GetHeight() or 0
				if h > 0 then
					return h + 4
				end
			end
			if inst and inst.titlebar_height and inst.titlebar_height > 0 then
				return inst.titlebar_height + 4
			end
			return 24
		end,
		applyBackground = function(win, hide, toggleBgRegionFn, toggleBgRegionListFn)
			local inst = getInst()
			local idx = (inst and inst.meu_id) or windowIdx
			DM.ApplyGenericBackground(win, hide)
			toggleBackdrop(win, hide)
			toggleBgRegionFn(win.bg1, hide)
			toggleBgRegionFn(win.bg_frame, hide)
			toggleBackdrop(win.bg_frame, hide)
			toggleBgRegionFn(win.backdrop, hide)
			toggleBackdrop(win.backdrop, hide)
			toggleBgRegionFn(win.wallpaper, hide)
			toggleBgRegionFn(win.bgdisplay, hide)
			toggleBackdrop(win.bgdisplay, hide)
			if idx then
				toggleBgRegionFn(_G["DetailsBgDisplay" .. tostring(idx)], hide)
				toggleBgRegionFn(_G["DetailsWallpaper" .. tostring(idx)], hide)
			end
			if win.bg_frame and win.bg_frame.GetRegions then
				toggleBgRegionListFn(hide, true, win.bg_frame:GetRegions())
			end
			if inst then
				toggleBgRegionFn(inst.bgframe, hide)
				toggleBackdrop(inst.bgframe, hide)
				toggleBgRegionFn(inst.bgdisplay, hide)
				toggleBackdrop(inst.bgdisplay, hide)
				toggleBackdrop(inst.rowframe, hide)
			end
			local up = getUpFrame(win, inst)
			if up then
				toggleBackdrop(up, hide)
				toggleBgRegionFn(up.bg, hide)
				toggleBgRegionFn(up.NineSlice, hide)
				toggleBgRegionFn(up.Backdrop, hide)
				if up.GetRegions then
					toggleBgRegionListFn(hide, false, up:GetRegions())
				end
			end
			if type(win.cabecalho) == "table" then
				toggleBgRegionFn(win.cabecalho.top_bg, hide)
				toggleBgRegionFn(win.cabecalho.top_bar, hide)
			end
			if idx then
				toggleBgRegionFn(_G["DetailsTopBar" .. tostring(idx)], hide)
			end
		end,
		applyControls = function(win, hide, toggleControlFn)
			local inst = getInst()
			local idx = (inst and inst.meu_id) or windowIdx
			DM.ApplyGenericControls(win, hide)
			toggleControlFn(win.button_close, hide)
			toggleControlFn(win.resize_left, hide)
			toggleControlFn(win.resize_right, hide)
			toggleControlFn(win.resize_esquerda, hide)
			toggleControlFn(win.resize_direita, hide)
			toggleControlFn(win.stretch_button, hide)
			toggleControlFn(win.button_stretch, hide)
			toggleControlFn(win.lock_button, hide)
			if idx then
				toggleControlFn(_G["DetailsCloseButton" .. tostring(idx)], hide)
			end
			if type(win.cabecalho) == "table" then
				toggleControlFn(win.cabecalho.fechar, hide)
				toggleControlFn(win.cabecalho.button_stretch, hide)
			end
			local up = getUpFrame(win, inst)
			if up then
				toggleControlFn(up.fechar, hide)
				toggleControlFn(up.close, hide)
			end
		end,
		applyCollapsed = function(win, hide, toggleCollapsedWidgetFn)
			local inst = getInst()
			local extras = detailsCollapsedExtrasByWin[win]
			if not extras then
				extras = newWeakKeyTable()
				detailsCollapsedExtrasByWin[win] = extras
			end
			toggleCollapsedWidgetFn(getUpFrame(win, inst), hide)
			toggleCollapsedWidgetFn(win.titlebar, hide)
			if type(win.cabecalho) == "table" then
				for i = 1, #DETAILS_HEADER_KEYS do
					toggleCollapsedWidgetFn(win.cabecalho[DETAILS_HEADER_KEYS[i]], hide)
				end
			end
			if inst then
				toggleCollapsedWidgetFn(inst.menu_attribute_string, hide)
				toggleCollapsedWidgetFn(inst.atributo_nome, hide)
				toggleCollapsedWidgetFn(inst.titlebar, hide)
			end
			if hide then
				local winTop = win.GetTop and win:GetTop()
				if winTop then
					local rowFrame = inst and inst.rowframe
					sweepAboveFrame(extras, win, winTop, rowFrame, win.bg_frame, toggleCollapsedWidgetFn)
					if inst and inst.floatingframe and inst.floatingframe ~= win and inst.floatingframe ~= rowFrame then
						sweepAboveFrame(extras, inst.floatingframe, winTop, rowFrame, win.bg_frame, toggleCollapsedWidgetFn)
					end
				end
			else
				for w in pairs(extras) do
					extras[w] = nil
					toggleCollapsedWidgetFn(w, false)
				end
			end
		end,
		applyLock = function(win, locked, lockFrameFn)
			local inst = getInst()
			local up = getUpFrame(win, inst)
			lockFrameFn(up, locked)
			if inst and inst.floatingframe and inst.floatingframe ~= win then
				lockFrameFn(inst.floatingframe, locked)
			end
			if inst and inst.LockInstance then
				if locked then
					if origProviderLocked[win] == nil then
						origProviderLocked[win] = inst.is_locked and true or false
					end
					if not inst.is_locked then
						pcall(inst.LockInstance, inst, true)
					end
				elseif origProviderLocked[win] ~= nil then
					local wasLocked = origProviderLocked[win]
					origProviderLocked[win] = nil
					if not wasLocked then
						pcall(inst.LockInstance, inst, false)
					end
				end
			end
		end,
		applyHeaderStyle = function(win, apply, r, g, b, styleHeaderButtonFn, styleHeaderFontStringFn)
			local inst = getInst()
			local up = getUpFrame(win, inst)
			if up then
				styleHeaderButtonFn(up, apply, r, g, b)
			end
			if type(win.cabecalho) == "table" and win.cabecalho.attribute_text then
				styleHeaderFontStringFn(win.cabecalho.attribute_text, apply, r, g, b)
			end
			if inst and inst.menu_attribute_string then
				styleHeaderFontStringFn(inst.menu_attribute_string, apply, r, g, b)
			end
		end,
	}
end

DM.RegisterProvider(makeDetailsProvider("details", 1))

local function makeSkadaProvider(id, windowIdx)
	local function getWin()
		if windowIdx == 1 and _G.SkadaBarWindowSkada then
			return _G.SkadaBarWindowSkada
		end
		if _G.Skada and _G.Skada.GetWindows then
			local windows = _G.Skada:GetWindows()
			if windows and windows[windowIdx] and windows[windowIdx].bargroup then
				return windows[windowIdx].bargroup
			end
		end
		return nil
	end

	return {
		id = id,
		addonName = "Skada",
		getWindow = getWin,
		isEnabled = function()
			return getWin() ~= nil
		end,
		getTopInset = function(win, collapsed)
			if collapsed then
				return 4
			end
			local btn = win.button
			if btn and btn.GetHeight then
				local h = btn:GetHeight() or 0
				if h > 0 then
					return h + 4
				end
			end
			return 24
		end,
		applyBackground = function(win, hide, toggleBgRegionFn, toggleBgRegionListFn)
			DM.ApplyGenericBackground(win, hide)
			toggleBackdrop(win, hide)
			toggleBgRegionFn(win.bgframe, hide)
			toggleBackdrop(win.bgframe, hide)
			toggleBgRegionFn(win.borderFrame, hide)
			toggleBackdrop(win.borderFrame, hide)
			toggleBgRegionFn(win.bg, hide)
			toggleBackdrop(win.bg, hide)
			toggleBgRegionFn(win.backdrop, hide)
			toggleBackdrop(win.backdrop, hide)
			if win.bgframe and win.bgframe.GetRegions then
				toggleBgRegionListFn(hide, true, win.bgframe:GetRegions())
			end
			if win.borderFrame and win.borderFrame.GetRegions then
				toggleBgRegionListFn(hide, true, win.borderFrame:GetRegions())
			end
			local btn = win.button
			if btn then
				toggleBackdrop(btn, hide)
				toggleBgRegionFn(btn.bg, hide)
				toggleBgRegionFn(btn.NineSlice, hide)
				toggleBgRegionFn(btn.Backdrop, hide)
				if btn.GetRegions then
					toggleBgRegionListFn(hide, false, btn:GetRegions())
				end
			end
		end,
		applyControls = function(win, hide, toggleControlFn)
			DM.ApplyGenericControls(win, hide)
			toggleControlFn(win.resizer, hide)
			toggleControlFn(win.sizer_se, hide)
			toggleControlFn(win.sizer_s, hide)
			toggleControlFn(win.sizer_e, hide)
			toggleControlFn(win.resizebutton, hide)
		end,
		applyCollapsed = function(win, hide, toggleCollapsedWidgetFn)
			toggleCollapsedWidgetFn(win.button, hide)
		end,
		applyLock = function(win, locked, lockFrameFn)
			lockFrameFn(win.button, locked)
			if locked then
				if origProviderLocked[win] == nil then
					origProviderLocked[win] = (win.IsLocked and win:IsLocked()) or win.locked or false
				end
				if win.Lock then
					pcall(win.Lock, win)
				end
			elseif origProviderLocked[win] ~= nil then
				local wasLocked = origProviderLocked[win]
				origProviderLocked[win] = nil
				if not wasLocked and win.Unlock then
					pcall(win.Unlock, win)
				end
			end
		end,
		applyHeaderStyle = function(win, apply, r, g, b, styleHeaderButtonFn)
			if win.button then
				styleHeaderButtonFn(win.button, apply, r, g, b)
			end
		end,
		onRestore = function(win)
			if win.SetLength and origSizeByWindow[win] then
				win:SetLength(origSizeByWindow[win][1])
			end
			win:Show()
		end,
	}
end

DM.RegisterProvider(makeSkadaProvider("skada", 1))

local function getRecountWindow()
	return _G.Recount_MainWindow
end

DM.RegisterProvider({
	id = "recount",
	addonName = "Recount",
	getWindow = getRecountWindow,
	isEnabled = function()
		return getRecountWindow() ~= nil
	end,
	applyControls = function(win, hide, toggleControlFn)
		DM.ApplyGenericControls(win, hide)
		toggleControlFn(win.CloseButton, hide)
		toggleControlFn(win.DragBottomLeft, hide)
		toggleControlFn(win.DragBottomRight, hide)
	end,
	applyLock = function(win, locked)
		if locked then
			if origProviderLocked[win] == nil then
				origProviderLocked[win] = win.isLocked and true or false
			end
			win.isLocked = true
		elseif origProviderLocked[win] ~= nil then
			win.isLocked = origProviderLocked[win]
			origProviderLocked[win] = nil
		end
	end,
})

-- Secondary / Threat Meter providers (auto-detect priority)
DM.RegisterSecondaryProvider({
	id = "blizzard2",
	addonName = "Blizzard_DamageMeter",
	getWindow = function()
		return getBlizzardWindow(2)
	end,
	isEnabled = function()
		return isBlizzardDamageMeterAvailable() and getBlizzardWindow(2) ~= nil
	end,
	onRestore = function(win)
		if win.UpdateShownState then
			win:UpdateShownState()
		else
			win:Show()
		end
	end,
})

local function getTinyThreatInstance()
	if not (_G.Details and _G.Details.GetAllInstances) then
		return nil
	end
	local primaryWin = DM.GetWindow(1)
	local instances = _G.Details:GetAllInstances()
	if type(instances) ~= "table" then
		return nil
	end
	for _, inst in ipairs(instances) do
		if inst and inst.baseframe and inst.baseframe ~= primaryWin then
			local isThreatAttr = (inst.atributo == 5)
			local isThreatCustom = (type(inst.customName) == "string" and string.lower(inst.customName):find("threat", 1, true) ~= nil)
			if isThreatAttr or isThreatCustom then
				return inst
			end
		end
	end
	return nil
end

local tinyThreatProvider = makeDetailsProvider("tinythreat", nil, getTinyThreatInstance)
tinyThreatProvider.tabLabelKey = "TAB_THREAT_METER"
DM.RegisterSecondaryProvider(tinyThreatProvider)
DM.RegisterSecondaryProvider(makeDetailsProvider("details2", 2))
DM.RegisterSecondaryProvider(makeSkadaProvider("skada2", 2))

local function getThreatClassic2Window()
	return _G.ThreatClassic2BarFrame
end

do
	local tc2OrigBarWidths = newWeakKeyTable()
	local tc2HookedBars = newWeakKeyTable()
	local tc2HookedWins = newWeakKeyTable()
	local tc2OrigClips = newWeakKeyTable()
	local tc2OrigResizable = newWeakKeyTable()
	local tc2EnforcingSize = false
	local tc2LastChildCount = 0
	local tc2ActiveWin = nil
	local tc2EventFrame = nil

	local function isThreatHeaderAboveWindow(win)
		local header = win and win.header
		if not header or (header.IsShown and not header:IsShown()) then
			return false, 0
		end
		if header.GetTop and win.GetTop then
			local hTop = header:GetTop()
			local wTop = win:GetTop()
			if hTop and wTop and not (issecretvalue and (issecretvalue(hTop) or issecretvalue(wTop))) then
				if hTop > wTop + 1 then
					return true, (hTop - wTop)
				end
				return false, 0
			end
		end
		if header.GetPoint then
			local pt, _, relPt = header:GetPoint(1)
			if type(pt) == "string" and type(relPt) == "string" and pt:find("BOTTOM", 1, true) and relPt:find("TOP", 1, true) then
				local h = (header.GetHeight and header:GetHeight()) or 18
				return true, (h > 0 and h or 18)
			end
		end
		return false, 0
	end

	local function updateThreatClips(win, collapsed)
		if not win or not win.SetClipsChildren or not DM.CanModifyNow(win) then
			return
		end
		if tc2OrigClips[win] == nil and win.DoesClipChildren then
			tc2OrigClips[win] = win:DoesClipChildren() and true or false
		end
		local above = isThreatHeaderAboveWindow(win)
		if collapsed or not above then
			win:SetClipsChildren(true)
		elseif tc2OrigClips[win] ~= nil then
			win:SetClipsChildren(tc2OrigClips[win])
		else
			win:SetClipsChildren(false)
		end
	end

	local function applyThreatChildBg(child, hide, toggleBgRegionFn, toggleBgRegionListFn)
		if not child then
			return
		end
		toggleBgRegionFn(child, hide)
		toggleBackdrop(child, hide)
		if child.GetRegions then
			toggleBgRegionListFn(hide, true, child:GetRegions())
		end
	end

	local function isThreatResizeButton(child)
		if not child or not child.IsObjectType or not child:IsObjectType("Button") then
			return false
		end
		if child.GetSize then
			local w, h = child:GetSize()
			if w and h and not (issecretvalue and (issecretvalue(w) or issecretvalue(h))) and w <= 28 and h <= 28 then
				return true
			end
		end
		if child.GetPoint then
			local pt = child:GetPoint(1)
			if pt == "BOTTOMRIGHT" then
				return true
			end
		end
		return false
	end

	local function walkThreatChildrenBg(win, hide, toggleBgRegionFn, toggleBgRegionListFn, ...)
		local count = select("#", ...)
		for i = 1, count do
			local child = select(i, ...)
			if child and child ~= win.header and child ~= win.resize then
				local isStatusBar = child.IsObjectType and child:IsObjectType("StatusBar")
				if not isStatusBar and not isThreatResizeButton(child) then
					if child.GetBackdrop or child.SetBackdropColor or child.Center or child.GetRegions then
						toggleBackdrop(child, hide)
						toggleBgRegionFn(child.bg, hide)
						toggleBgRegionFn(child.background, hide)
						toggleBgRegionFn(child.backdrop, hide)
						if child.GetRegions then
							toggleBgRegionListFn(hide, true, child:GetRegions())
						end
					end
				end
			end
		end
	end

	local function walkThreatChildrenControls(hide, toggleControlFn, ...)
		local count = select("#", ...)
		for i = 1, count do
			local child = select(i, ...)
			if isThreatResizeButton(child) then
				toggleControlFn(child, hide)
			end
		end
	end

	local function isTc2Managed(win)
		return not restoringWindow and win ~= nil and win == tc2ActiveWin
			and channels[2].activeManagedWindow == win
			and VALID_SLOTS[getDB().secondaryMeterAnchor] == true
	end

	local function getTc2TargetWidth(win)
		if win and win == channels[2].activeManagedWindow then
			return channels[2].activeWidth
		end
		return nil
	end

	local function onThreatBarSetWidth(self, w)
		if tc2EnforcingSize or applyingWindowGeometry or not isTc2Managed(tc2ActiveWin) then
			return
		end
		local targetW = getTc2TargetWidth(tc2ActiveWin)
		if not targetW or not DM.CanModifyNow(self) then
			return
		end
		local desired = max(40, targetW - 2)
		if abs((w or 0) - desired) > 0.5 then
			tc2EnforcingSize = true
			self:SetWidth(desired)
			tc2EnforcingSize = false
		end
	end

	local function syncThreatBarWidth(bar, targetBarW)
		if not bar or not bar.SetWidth or not DM.CanModifyNow(bar) then
			return
		end
		local curW = bar.GetWidth and bar:GetWidth()
		local curValid = curW and not (issecretvalue and issecretvalue(curW))
		if tc2OrigBarWidths[bar] == nil and curValid and curW > 0 then
			tc2OrigBarWidths[bar] = curW
		end
		if not tc2HookedBars[bar] then
			tc2HookedBars[bar] = true
			hooksecurefunc(bar, "SetWidth", onThreatBarSetWidth)
		end
		if not curValid or abs(curW - targetBarW) > 0.5 then
			tc2EnforcingSize = true
			bar:SetWidth(targetBarW)
			tc2EnforcingSize = false
		end
	end

	local function walkThreatChildrenBarWidths(barW, ...)
		local count = select("#", ...)
		for i = 1, count do
			local child = select(i, ...)
			if child and child.IsObjectType and child:IsObjectType("StatusBar") then
				syncThreatBarWidth(child, barW)
			end
		end
	end

	local function syncThreatChildrenSizes(win)
		local width = getTc2TargetWidth(win)
		if not width then
			return
		end
		local barW = max(40, width - 2)
		if win.header then
			syncThreatBarWidth(win.header, barW)
		end
		if type(win.bars) == "table" then
			for _, bar in ipairs(win.bars) do
				if bar and (not bar.GetParent or bar:GetParent() ~= win) then
					syncThreatBarWidth(bar, barW)
				end
			end
		end
		if win.GetChildren then
			walkThreatChildrenBarWidths(barW, win:GetChildren())
		end
		if win.GetNumChildren then
			local n = win:GetNumChildren()
			if n and not (issecretvalue and issecretvalue(n)) then
				tc2LastChildCount = n
			end
		end
	end

	local function enforceThreatWinSize(win, targetW)
		win:SetWidth(targetW)
		reanchorActiveWindow(channels[2])
	end

	local function onThreatWinResizeAttempt(self)
		if tc2EnforcingSize or applyingWindowGeometry or not isTc2Managed(self) then
			return
		end
		local targetW = getTc2TargetWidth(self)
		if not targetW or not DM.CanModifyNow(self) then
			return
		end
		local curW = self.GetWidth and self:GetWidth()
		if curW and not (issecretvalue and issecretvalue(curW)) and abs(curW - targetW) > 0.5 then
			tc2EnforcingSize = true
			local ok, err = pcall(enforceThreatWinSize, self, targetW)
			tc2EnforcingSize = false
			if not ok then
				error(err)
			end
		end
	end

	local function onThreatWinStartSizing(self)
		if applyingWindowGeometry or not isTc2Managed(self) or not DM.CanModifyNow(self) then
			return
		end
		if self.StopMovingOrSizing then
			self:StopMovingOrSizing()
		end
		reanchorActiveWindow(channels[2])
	end

	local function onThreatEvent()
		local win = tc2ActiveWin
		if not isTc2Managed(win) then
			return
		end
		if win.GetNumChildren then
			local n = win:GetNumChildren()
			if n and not (issecretvalue and issecretvalue(n)) and n ~= tc2LastChildCount then
				syncThreatChildrenSizes(win)
				if shouldHideBackground() then
					local ch = channels[2]
					ch.lastAppliedBgWindow = nil
					DM.ApplyBackground(win, true, ch.activeManagedProvider, 2)
				end
			end
		end
	end

	local function restoreBarWidth(bar)
		local origW = bar and tc2OrigBarWidths[bar]
		if origW and bar.SetWidth and DM.CanModifyNow(bar) then
			tc2EnforcingSize = true
			bar:SetWidth(origW)
			tc2EnforcingSize = false
		end
	end

	local function walkThreatChildrenRestore(...)
		local count = select("#", ...)
		for i = 1, count do
			local child = select(i, ...)
			if child and child.IsObjectType and child:IsObjectType("StatusBar") then
				restoreBarWidth(child)
			end
		end
	end

	DM.RegisterSecondaryProvider({
		id = "threatclassic2",
		addonName = "ThreatClassic2",
		tabLabelKey = "TAB_THREAT_METER",
		getWindow = getThreatClassic2Window,
		isEnabled = function()
			return getThreatClassic2Window() ~= nil
		end,
		getTopInset = function(win, collapsed)
			if collapsed then
				return 4
			end
			local above, overhang = isThreatHeaderAboveWindow(win)
			if above then
				return overhang + 4
			end
			return 6
		end,
		applyBackground = function(win, hide, toggleBgRegionFn, toggleBgRegionListFn)
			DM.ApplyGenericBackground(win, hide)
			toggleBackdrop(win, hide)
			applyThreatChildBg(win.bg, hide, toggleBgRegionFn, toggleBgRegionListFn)
			applyThreatChildBg(win.background, hide, toggleBgRegionFn, toggleBgRegionListFn)
			applyThreatChildBg(win.backdrop, hide, toggleBgRegionFn, toggleBgRegionListFn)
			applyThreatChildBg(win.edgeBackdrop, hide, toggleBgRegionFn, toggleBgRegionListFn)
			applyThreatChildBg(win.bgFrame, hide, toggleBgRegionFn, toggleBgRegionListFn)
			applyThreatChildBg(win.frame, hide, toggleBgRegionFn, toggleBgRegionListFn)
			if win.GetChildren then
				walkThreatChildrenBg(win, hide, toggleBgRegionFn, toggleBgRegionListFn, win:GetChildren())
			end
			if win.header then
				toggleBgRegionFn(win.header.bg, hide)
				toggleBgRegionFn(win.header.background, hide)
				toggleBgRegionFn(win.header.backdrop, hide)
				applyThreatChildBg(win.header.edgeBackdrop, hide, toggleBgRegionFn, toggleBgRegionListFn)
				toggleBackdrop(win.header, hide)
				if win.header.GetStatusBarTexture then
					toggleBgRegionFn(win.header:GetStatusBarTexture(), hide)
				end
				if win.header.GetRegions then
					toggleBgRegionListFn(hide, true, win.header:GetRegions())
				end
			end
		end,
		applyControls = function(win, hide, toggleControlFn)
			DM.ApplyGenericControls(win, hide)
			toggleControlFn(win.resize, hide)
			toggleControlFn(win.resizeButton, hide)
			toggleControlFn(win.ResizeButton, hide)
			toggleControlFn(win.resizer, hide)
			toggleControlFn(win.sizer, hide)
			toggleControlFn(win.closeButton, hide)
			if win.GetChildren then
				walkThreatChildrenControls(hide, toggleControlFn, win:GetChildren())
			end
		end,
		applyCollapsed = function(win, hide, toggleCollapsedWidgetFn)
			toggleCollapsedWidgetFn(win.header, hide)
			updateThreatClips(win, hide)
		end,
		applyLock = function(win, locked, lockFrameFn)
			lockFrameFn(win.header, locked)
			lockFrameFn(win.resize, locked)
			if win.SetResizable and DM.CanModifyNow(win) then
				if locked then
					if tc2OrigResizable[win] == nil and win.IsResizable then
						tc2OrigResizable[win] = win:IsResizable() and true or false
					end
					win:SetResizable(false)
				elseif tc2OrigResizable[win] ~= nil then
					local wasResizable = tc2OrigResizable[win]
					tc2OrigResizable[win] = nil
					win:SetResizable(wasResizable)
				end
			end
		end,
		applyHeaderStyle = function(win, apply, r, g, b, _, styleHeaderFontStringFn)
			if not win.header then
				return
			end
			styleHeaderFontStringFn(win.header.text, apply, r, g, b)
			styleHeaderFontStringFn(win.header.title, apply, r, g, b)
			if win.header.GetRegions then
				styleHeaderRegionList(apply, r, g, b, false, win.header:GetRegions())
			end
		end,
		onAnchor = function(win, width)
			tc2ActiveWin = win
			if not tc2HookedWins[win] then
				tc2HookedWins[win] = true
				if win.SetWidth then
					hooksecurefunc(win, "SetWidth", onThreatWinResizeAttempt)
				end
				if win.SetSize then
					hooksecurefunc(win, "SetSize", onThreatWinResizeAttempt)
				end
				if win.StartSizing then
					hooksecurefunc(win, "StartSizing", onThreatWinStartSizing)
				end
			end
			syncThreatChildrenSizes(win)
			updateThreatClips(win, isCollapsedMode)
			if not tc2EventFrame then
				tc2EventFrame = CreateFrame("Frame")
				tc2EventFrame:SetScript("OnEvent", onThreatEvent)
			end
			tc2EventFrame:RegisterEvent("UNIT_THREAT_LIST_UPDATE")
			tc2EventFrame:RegisterEvent("PLAYER_TARGET_CHANGED")
			tc2EventFrame:RegisterEvent("GROUP_ROSTER_UPDATE")
		end,
		onRestore = function(win)
			if tc2ActiveWin == win then
				tc2ActiveWin = nil
				tc2LastChildCount = 0
				if tc2EventFrame then
					tc2EventFrame:UnregisterAllEvents()
				end
			end
			if tc2OrigClips[win] ~= nil and win.SetClipsChildren and DM.CanModifyNow(win) then
				win:SetClipsChildren(tc2OrigClips[win])
			end
			tc2OrigClips[win] = nil
			if tc2OrigResizable[win] ~= nil and win.SetResizable and DM.CanModifyNow(win) then
				win:SetResizable(tc2OrigResizable[win])
			end
			tc2OrigResizable[win] = nil
			restoreBarWidth(win.header)
			if type(win.bars) == "table" then
				for _, bar in ipairs(win.bars) do
					restoreBarWidth(bar)
				end
			end
			if win.GetChildren then
				walkThreatChildrenRestore(win:GetChildren())
			end
			win:Show()
		end,
	})
end

local function getOmenWindow()
	return _G.OmenAnchor or (_G.Omen and _G.Omen.Anchor) or nil
end

do
	local omenOrigClips = newWeakKeyTable()
	local omenOrigResizable = newWeakKeyTable()
	local omenOrigVGrips = newWeakKeyTable()
	local omenOrigTitleTextPoints = newWeakKeyTable()
	local omenOrigTitleTextWordWrap = newWeakKeyTable()
	local omenHookedWins = newWeakKeyTable()
	local omenHookedAddons = newWeakKeyTable()
	local omenEnforcingLayout = false
	local omenActiveWin = nil
	local omenLastSyncedWidth = nil
	local omenDeferredSyncPending = false
	local omenDeferredBarsPending = false

	local function getOmenTitle()
		local omen = _G.Omen
		return (omen and omen.Title) or _G.OmenTitle or nil
	end

	local function getOmenBarList()
		local omen = _G.Omen
		return (omen and omen.BarList) or _G.OmenBarList or nil
	end

	local function getOmenProfile()
		local omen = _G.Omen
		return (omen and omen.db and omen.db.profile) or nil
	end

	local function isOmenManaged(win)
		return not restoringWindow and win ~= nil and win == omenActiveWin
			and channels[2].activeManagedWindow == win
			and VALID_SLOTS[getDB().secondaryMeterAnchor] == true
	end

	local function getOmenTargetWidth(win)
		if win and win == channels[2].activeManagedWindow then
			return channels[2].activeWidth
		end
		return nil
	end

	local function isOmenTitleDisabledByProfile()
		local profile = getOmenProfile()
		return profile ~= nil and profile.TitleBar ~= nil and profile.TitleBar.ShowTitleBar == false
	end

	local function applyOmenBarListAnchors(win, collapsed)
		local barList = getOmenBarList()
		if not win or not barList or not barList.ClearAllPoints or not barList.SetPoint or not DM.CanModifyNow(barList) then
			return
		end
		local title = getOmenTitle()
		local useTopOfWin = collapsed or not title or isOmenTitleDisabledByProfile()
		omenEnforcingLayout = true
		if useTopOfWin then
			if not pointsMatch2(barList, "TOPLEFT", win, "TOPLEFT", 0, 0, "BOTTOMRIGHT", win, "BOTTOMRIGHT", 0, 0) then
				barList:ClearAllPoints()
				barList:SetPoint("TOPLEFT", win, "TOPLEFT", 0, 0)
				barList:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", 0, 0)
			end
		elseif not pointsMatch2(barList, "TOPLEFT", title, "BOTTOMLEFT", 0, 0, "BOTTOMRIGHT", win, "BOTTOMRIGHT", 0, 0) then
			barList:ClearAllPoints()
			barList:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, 0)
			barList:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", 0, 0)
		end
		omenEnforcingLayout = false
	end

	local function toggleOmenClip(frame, enable)
		if not frame or not frame.SetClipsChildren or not DM.CanModifyNow(frame) then
			return
		end
		if enable then
			if omenOrigClips[frame] == nil and frame.DoesClipChildren then
				omenOrigClips[frame] = frame:DoesClipChildren() and true or false
			end
			frame:SetClipsChildren(true)
		elseif omenOrigClips[frame] ~= nil then
			local wasClipping = omenOrigClips[frame]
			omenOrigClips[frame] = nil
			frame:SetClipsChildren(wasClipping)
		end
	end

	local function applyOmenClips(win, enable)
		toggleOmenClip(win, enable)
		toggleOmenClip(getOmenBarList(), enable)
	end

	local function toggleOmenResizable(frame, locked)
		if not frame or not frame.SetResizable or not DM.CanModifyNow(frame) then
			return
		end
		if locked then
			if omenOrigResizable[frame] == nil and frame.IsResizable then
				omenOrigResizable[frame] = frame:IsResizable() and true or false
			end
			frame:SetResizable(false)
		elseif omenOrigResizable[frame] ~= nil then
			local wasResizable = omenOrigResizable[frame]
			omenOrigResizable[frame] = nil
			frame:SetResizable(wasResizable)
		end
	end

	local function applyOmenTitleTextClamp(clamp)
		local omen = _G.Omen
		local title = getOmenTitle()
		local titleText = omen and omen.TitleText
		if not titleText then
			return
		end
		if clamp then
			if not title then
				return
			end
			if not omenOrigTitleTextPoints[titleText] and titleText.GetNumPoints and titleText.GetPoint then
				local pts = {}
				local numPoints = titleText:GetNumPoints() or 0
				for i = 1, numPoints do
					pts[i] = { titleText:GetPoint(i) }
				end
				omenOrigTitleTextPoints[titleText] = pts
			end
			if omenOrigTitleTextWordWrap[titleText] == nil and titleText.CanWordWrap then
				omenOrigTitleTextWordWrap[titleText] = titleText:CanWordWrap() and true or false
			end
			if titleText.ClearAllPoints and titleText.SetPoint then
				titleText:ClearAllPoints()
				titleText:SetPoint("LEFT", title, "LEFT", 8, 1)
				titleText:SetPoint("RIGHT", title, "RIGHT", -8, 1)
			end
			if titleText.SetWordWrap then
				titleText:SetWordWrap(false)
			end
		else
			local savedPoints = omenOrigTitleTextPoints[titleText]
			if savedPoints and titleText.ClearAllPoints and titleText.SetPoint then
				titleText:ClearAllPoints()
				for _, pt in ipairs(savedPoints) do
					titleText:SetPoint(pt[1], pt[2], pt[3], pt[4], pt[5])
				end
			end
			omenOrigTitleTextPoints[titleText] = nil
			if omenOrigTitleTextWordWrap[titleText] ~= nil and titleText.SetWordWrap then
				titleText:SetWordWrap(omenOrigTitleTextWordWrap[titleText])
			end
			omenOrigTitleTextWordWrap[titleText] = nil
		end
	end

	local syncOmenBarsAndLabels

	local function onDeferredOmenSync()
		omenDeferredSyncPending = false
		if isOmenManaged(omenActiveWin) then
			syncOmenBarsAndLabels(omenActiveWin, true)
		end
	end

	local function onDeferredOmenBarsRefresh()
		omenDeferredBarsPending = false
		if not isOmenManaged(omenActiveWin) then
			return
		end
		local omen = _G.Omen
		if omen and omen.UpdateBars then
			omenEnforcingLayout = true
			pcall(omen.UpdateBars, omen)
			omenEnforcingLayout = false
		end
	end

	local function syncOmenBarsBody(omen, barListReady)
		if omen.ResizeBars then
			pcall(omen.ResizeBars, omen)
		end
		if barListReady and omen.ReAnchorLabels then
			pcall(omen.ReAnchorLabels, omen)
		end
		if omen.UpdateBars then
			pcall(omen.UpdateBars, omen)
		end
	end

	syncOmenBarsAndLabels = function(win, force)
		if not isOmenManaged(win) then
			return
		end
		local targetW = getOmenTargetWidth(win)
		if not targetW or targetW <= 0 then
			return
		end

		local omen = _G.Omen
		local profile = getOmenProfile()
		local barList = getOmenBarList()
		local barListW = barList and barList.GetWidth and barList:GetWidth()
		local barListReady = barListW ~= nil and not (issecretvalue and issecretvalue(barListW)) and barListW > 20

		if not barListReady and C_Timer and C_Timer.After and not omenDeferredSyncPending then
			omenDeferredSyncPending = true
			C_Timer.After(0, onDeferredOmenSync)
		end

		if not force and omenLastSyncedWidth and abs(omenLastSyncedWidth - targetW) <= 0.5 and barListReady then
			return
		end

		if profile then
			if not omenOrigVGrips[win] then
				local origW = (origSizeByWindow[win] and origSizeByWindow[win][1]) or profile.PositionW or 200
				if (issecretvalue and issecretvalue(origW)) or type(origW) ~= "number" or origW < 40 then
					origW = 200
				end
				omenOrigVGrips[win] = {
					v1 = profile.VGrip1 or 85,
					v2 = profile.VGrip2 or 115,
					origW = origW,
				}
			end

			local orig = omenOrigVGrips[win]
			local ratio1 = (orig.v1 or 85) / orig.origW
			local ratio2 = (orig.v2 or 115) / orig.origW
			local showTPS = profile.Bar and profile.Bar.ShowTPS
			local v1 = floor(targetW * ratio1 + 0.5)
			local v2 = floor(targetW * ratio2 + 0.5)

			if v1 < 10 then
				v1 = 10
			end
			if v1 > targetW - 10 then
				v1 = targetW - 10
			end
			if showTPS then
				if v2 < v1 + 10 then
					v2 = v1 + 10
				end
				if v1 > targetW - 20 then
					v1 = targetW - 20
					v2 = targetW - 10
				end
			end

			profile.VGrip1 = v1
			profile.VGrip2 = v2
		end

		if omen then
			omenEnforcingLayout = true
			local ok, err = pcall(syncOmenBarsBody, omen, barListReady)
			omenEnforcingLayout = false
			if not ok then
				error(err)
			end
		end

		if barListReady then
			omenLastSyncedWidth = targetW
		end
	end

	local function enforceOmenWinSize(win, targetW)
		win:SetWidth(targetW)
		reanchorActiveWindow(channels[2])
	end

	local function onOmenWinResizeAttempt(self)
		if omenEnforcingLayout or applyingWindowGeometry or not isOmenManaged(self) then
			return
		end
		local targetW = getOmenTargetWidth(self)
		if not targetW or not DM.CanModifyNow(self) then
			return
		end
		local curW = self.GetWidth and self:GetWidth()
		if curW and not (issecretvalue and issecretvalue(curW)) and abs(curW - targetW) > 0.5 then
			omenEnforcingLayout = true
			local ok, err = pcall(enforceOmenWinSize, self, targetW)
			omenEnforcingLayout = false
			if not ok then
				error(err)
			end
		end
	end

	local function onOmenWinStartSizing(self)
		if omenEnforcingLayout or applyingWindowGeometry or not isOmenManaged(self) or not DM.CanModifyNow(self) then
			return
		end
		if self.StopMovingOrSizing then
			self:StopMovingOrSizing()
		end
		reanchorActiveWindow(channels[2])
	end

	local function onOmenSetAnchors()
		if omenEnforcingLayout or applyingWindowGeometry or not isOmenManaged(omenActiveWin) then
			return
		end
		reanchorActiveWindow(channels[2])
		applyOmenBarListAnchors(omenActiveWin, isCollapsedMode)
	end

	local function onOmenTitleOrBackdropUpdate()
		if omenEnforcingLayout or not isOmenManaged(omenActiveWin) then
			return
		end
		applyOmenBarListAnchors(omenActiveWin, isCollapsedMode)
		local ch = channels[2]
		if shouldHideBackground() then
			ch.lastAppliedBgWindow = nil
			DM.ApplyBackground(omenActiveWin, true, ch.activeManagedProvider, 2)
		end
		if isAnySlotManaged() then
			ch.lastAppliedHeaderWindow = nil
			DM.ApplyHeaderStyle(omenActiveWin, true, 2)
		end
	end

	local function onOmenProfileChanged()
		if omenEnforcingLayout or not isOmenManaged(omenActiveWin) then
			return
		end
		local win = omenActiveWin
		local profile = getOmenProfile()
		if profile then
			origProviderLocked[win] = profile.Locked and true or false
			profile.Locked = true
		end
		omenOrigVGrips[win] = nil
		omenLastSyncedWidth = nil
		reanchorActiveWindow(channels[2])
		local ch = channels[2]
		ch.lastAppliedBgWindow = nil
		ch.lastAppliedCtrlWindow = nil
		ch.lastAppliedHeaderWindow = nil
		DM.ApplyBackground(win, getDB().hideDamageMeterBackground == true, ch.activeManagedProvider, 2)
		DM.ApplyControls(win, true, ch.activeManagedProvider, 2)
		DM.ApplyHeaderStyle(win, true, 2)
		DM.ApplyCollapsedState(win, isCollapsedMode, nil, 2)
	end

	local function ensureOmenHooks(win)
		if win and not omenHookedWins[win] then
			omenHookedWins[win] = true
			if win.SetWidth then
				hooksecurefunc(win, "SetWidth", onOmenWinResizeAttempt)
			end
			if win.SetSize then
				hooksecurefunc(win, "SetSize", onOmenWinResizeAttempt)
			end
			if win.StartSizing then
				hooksecurefunc(win, "StartSizing", onOmenWinStartSizing)
			end
		end
		local omen = _G.Omen
		if omen and not omenHookedAddons[omen] then
			omenHookedAddons[omen] = true
			if omen.SetAnchors then
				hooksecurefunc(omen, "SetAnchors", onOmenSetAnchors)
			end
			if omen.UpdateTitleBar then
				hooksecurefunc(omen, "UpdateTitleBar", onOmenTitleOrBackdropUpdate)
			end
			if omen.UpdateBackdrop then
				hooksecurefunc(omen, "UpdateBackdrop", onOmenTitleOrBackdropUpdate)
			end
			if omen.OnProfileChanged then
				hooksecurefunc(omen, "OnProfileChanged", onOmenProfileChanged)
			end
		end
	end

	local function restoreOmenBody(omen)
		if omen.ResizeBars then
			pcall(omen.ResizeBars, omen)
		end
		if omen.ReAnchorLabels then
			pcall(omen.ReAnchorLabels, omen)
		end
		if omen.UpdateGrips then
			pcall(omen.UpdateGrips, omen)
		end
		if omen.UpdateBars then
			pcall(omen.UpdateBars, omen)
		end
	end

	DM.RegisterSecondaryProvider({
		id = "omen",
		addonName = "Omen",
		tabLabelKey = "TAB_THREAT_METER",
		-- Keep OmenAnchor movable/resizable so Omen:SetAnchors()'s SetUserPlaced(false) does not error.
		keepWindowMovable = true,
		getWindow = getOmenWindow,
		isEnabled = function()
			return getOmenWindow() ~= nil
		end,
		getTopInset = function(_, collapsed)
			return collapsed and 4 or 6
		end,
		applyBackground = function(win, hide, toggleBgRegionFn, toggleBgRegionListFn)
			DM.ApplyGenericBackground(win, hide)
			toggleBackdrop(win, hide)
			local barList = getOmenBarList()
			if barList then
				toggleBackdrop(barList, hide)
				toggleBgRegionFn(barList.Background, hide)
				toggleBgRegionFn(barList.Bg, hide)
				if barList.GetRegions then
					toggleBgRegionListFn(hide, true, barList:GetRegions())
				end
			end
			local title = getOmenTitle()
			if title then
				toggleBackdrop(title, hide)
				if title.GetRegions then
					toggleBgRegionListFn(hide, true, title:GetRegions())
				end
			end
		end,
		applyControls = function(win, hide, toggleControlFn)
			DM.ApplyGenericControls(win, hide)
			local omen = _G.Omen
			toggleControlFn((omen and omen.Grip) or _G.OmenResizeGrip, hide)
			toggleControlFn((omen and omen.VGrip1) or _G.OmenVResizeGrip1, hide)
			toggleControlFn((omen and omen.VGrip2) or _G.OmenVResizeGrip2, hide)
		end,
		applyCollapsed = function(win, hide, toggleCollapsedWidgetFn)
			local title = getOmenTitle()
			if title then
				if hide or isOmenTitleDisabledByProfile() then
					toggleCollapsedWidgetFn(title, true)
				else
					toggleCollapsedWidgetFn(title, false)
				end
			end
			applyOmenBarListAnchors(win, hide)
			local omen = _G.Omen
			if omen and omen.UpdateBars then
				omenEnforcingLayout = true
				pcall(omen.UpdateBars, omen)
				omenEnforcingLayout = false
			end
			if C_Timer and C_Timer.After and not omenDeferredBarsPending then
				omenDeferredBarsPending = true
				local delay = (getDB().animationDuration or 0) + 0.05
				C_Timer.After(delay, onDeferredOmenBarsRefresh)
			end
		end,
		applyLock = function(win, locked, lockFrameFn)
			local title = getOmenTitle()
			local barList = getOmenBarList()
			lockFrameFn(title, locked)
			lockFrameFn(barList, locked)
			toggleOmenResizable(barList, locked)
			local profile = getOmenProfile()
			if profile then
				if locked then
					if origProviderLocked[win] == nil then
						origProviderLocked[win] = profile.Locked and true or false
					end
					profile.Locked = true
				elseif origProviderLocked[win] ~= nil then
					profile.Locked = origProviderLocked[win]
					origProviderLocked[win] = nil
				end
			end
			local omen = _G.Omen
			if omen and omen.UpdateGrips then
				omenEnforcingLayout = true
				pcall(omen.UpdateGrips, omen)
				omenEnforcingLayout = false
			end
		end,
		applyHeaderStyle = function(_, apply, r, g, b, _, styleHeaderFontStringFn)
			local omen = _G.Omen
			if omen and omen.TitleText then
				styleHeaderFontStringFn(omen.TitleText, apply, r, g, b)
			end
			local title = getOmenTitle()
			if title and title.GetRegions then
				styleHeaderRegionList(apply, r, g, b, false, title:GetRegions())
			end
		end,
		onAnchor = function(win)
			omenActiveWin = win
			if win.SetClampedToScreen then
				win:SetClampedToScreen(false)
			end
			ensureOmenHooks(win)
			applyOmenClips(win, true)
			applyOmenTitleTextClamp(true)
			applyOmenBarListAnchors(win, isCollapsedMode)
			syncOmenBarsAndLabels(win, false)
		end,
		onRestore = function(win)
			if omenActiveWin == win then
				omenActiveWin = nil
			end
			omenLastSyncedWidth = nil
			applyOmenTitleTextClamp(false)
			applyOmenBarListAnchors(win, false)
			applyOmenClips(win, false)
			toggleOmenResizable(getOmenBarList(), false)

			local profile = getOmenProfile()
			local orig = omenOrigVGrips[win]
			omenOrigVGrips[win] = nil
			if profile and orig then
				profile.VGrip1 = orig.v1
				profile.VGrip2 = orig.v2
			end

			local omen = _G.Omen
			if omen then
				omenEnforcingLayout = true
				local ok, err = pcall(restoreOmenBody, omen)
				omenEnforcingLayout = false
				if not ok then
					error(err)
				end
			end
			win:Show()
		end,
	})
end

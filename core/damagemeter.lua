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
local trackedAddons = {}

local damageMeterTab = nil
local activeManagedWindow = nil
local activeManagedProvider = nil
local activeAnchorParent = nil
local activeAnchorCfg = nil
local origPointsByWindow = newWeakKeyTable()
local origSizeByWindow = newWeakKeyTable()
local origMovableByWindow = newWeakKeyTable()
local hookedMoveWindows = newWeakKeyTable()
local origProviderLocked = newWeakKeyTable()
local detailsCollapsedExtras = newWeakKeyTable()

local hookedBgRegions = newWeakKeyTable()
local origBgAlphas = newWeakKeyTable()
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
local lastAppliedBgWindow, lastAppliedBgHide, lastAppliedBgProvider = nil, nil, nil
local lastAppliedCtrlWindow, lastAppliedCtrlHide, lastAppliedCtrlProvider = nil, nil, nil
local lastAppliedHeaderWindow, lastAppliedHeaderApply, lastAppliedHeaderHex = nil, nil, nil
local hookedHeaderFontStrings = newWeakKeyTable()
local origHeaderTextColors = newWeakKeyTable()
local origHeaderTexColors = newWeakKeyTable()
local settingHeaderColor = false

--- Register a damage meter provider adapter.
--- @param provider table { id, addonName?, isEnabled, getWindow, applyBackground?, applyControls?, onRestore? }
function DM.RegisterProvider(provider)
	if type(provider) ~= "table" or type(provider.id) ~= "string" or provider.id == "" then
		return false
	end
	if not providersById[provider.id] then
		providers[#providers + 1] = provider
	else
		for i = 1, #providers do
			if providers[i].id == provider.id then
				providers[i] = provider
				break
			end
		end
	end
	providersById[provider.id] = provider
	if type(provider.addonName) == "string" and provider.addonName ~= "" then
		trackedAddons[provider.addonName] = true
	end
	return true
end

function DM.GetProviders()
	return providers
end

function DM.IsTrackedAddon(addonName)
	return addonName ~= nil and trackedAddons[addonName] == true
end

function DM.GetActiveProvider()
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

function DM.GetWindow()
	local p = DM.GetActiveProvider()
	if p and p.getWindow then
		return p.getWindow()
	end
	return nil
end

function DM.IsEnabled()
	return DM.GetActiveProvider() ~= nil
end

function DM.GetManagedSlot()
	local anchor = getDB().damageMeterAnchor
	if anchor ~= "left" and anchor ~= "center" and anchor ~= "right" then
		return nil
	end
	if not DM.IsEnabled() then
		return nil
	end
	return anchor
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
	return DM.GetManagedSlot() ~= nil and getDB().hideDamageMeterBackground == true
end

local function onBgShow(self)
	if shouldHideBackground() then
		if self.SetAlpha then
			self:SetAlpha(0)
		end
		if self.Hide and DM.CanModifyNow(self) then
			self:Hide()
		end
	end
end

local function onBgSetShown(self, shown)
	if shown and shouldHideBackground() then
		if self.SetAlpha then
			self:SetAlpha(0)
		end
		if self.Hide and DM.CanModifyNow(self) then
			self:Hide()
		end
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
			region:SetAlpha(0)
		end
		if region.Hide and DM.CanModifyNow(region) then
			region:Hide()
		end
	elseif origBgAlphas[region] ~= nil then
		if region.SetAlpha then
			region:SetAlpha(origBgAlphas[region])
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

local function toggleBackdrop(frame, hide)
	if not frame then
		return
	end
	for i = 1, #BACKDROP_PIECES do
		toggleBgRegion(frame[BACKDROP_PIECES[i]], hide)
	end
	if frame.SetBackdropColor or frame.SetBackdropBorderColor then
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

function DM.ApplyBackground(dmWindow, hide, provider)
	if not dmWindow then
		return
	end
	local hideFlag = hide and true or false
	local p = provider or DM.GetActiveProvider()
	if dmWindow == lastAppliedBgWindow and hideFlag == lastAppliedBgHide and p == lastAppliedBgProvider then
		return
	end
	lastAppliedBgWindow = dmWindow
	lastAppliedBgHide = hideFlag
	lastAppliedBgProvider = p
	if p and p.applyBackground then
		p.applyBackground(dmWindow, hideFlag, toggleBgRegion, toggleBgRegionList)
	else
		DM.ApplyGenericBackground(dmWindow, hideFlag)
	end
end

local function onControlShow(self)
	if hiddenControls[self] and DM.GetManagedSlot() ~= nil then
		if self.SetAlpha then
			self:SetAlpha(0)
		end
		if self.Hide and DM.CanModifyNow(self) then
			self:Hide()
		end
	end
end

local function onControlSetShown(self, shown)
	if shown and hiddenControls[self] and DM.GetManagedSlot() ~= nil then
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
	if forcingExpanded or DM.GetManagedSlot() == nil or self ~= DM.GetWindow() then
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

function DM.ApplyControls(dmWindow, hide, provider)
	if not dmWindow then
		return
	end
	local hideFlag = hide and true or false
	local p = provider or DM.GetActiveProvider()
	if dmWindow == lastAppliedCtrlWindow and hideFlag == lastAppliedCtrlHide and p == lastAppliedCtrlProvider and (not hideFlag or not isWindowMinimized(dmWindow)) then
		return
	end
	lastAppliedCtrlWindow = dmWindow
	lastAppliedCtrlHide = hideFlag
	lastAppliedCtrlProvider = p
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
	return isCollapsedMode and DM.GetManagedSlot() ~= nil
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
	if applyingScrollBoxLayout or DM.GetManagedSlot() == nil then
		return
	end
	local dmWindow = DM.GetWindow()
	if not dmWindow then
		return
	end
	local sb, bar = getDamageMeterScrollWidgets(dmWindow)
	if self ~= sb then
		return
	end
	local compact = getDB().damageMeterCompactCollapsed == true
	if isCollapsedMode or compact then
		applyScrollBoxLayout(dmWindow, sb, bar, isCollapsedMode, compact)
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

function DM.GetTopInset(dmWindow, collapsed)
	if not dmWindow then
		return 0
	end
	local p = DM.GetActiveProvider()
	if p and p.getTopInset then
		local isCol = collapsed
		if isCol == nil then
			isCol = isCollapsedMode
		end
		return p.getTopInset(dmWindow, isCol) or 0
	end
	return 0
end

function DM.ApplyCollapsedState(dmWindow, collapsed, forceRestore)
	isCollapsedMode = collapsed and true or false
	if not dmWindow then
		return
	end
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

	local p = DM.GetActiveProvider()
	if p and p.applyCollapsed then
		p.applyCollapsed(dmWindow, hide, toggleCollapsedWidget)
	end
	if not forceRestore and p and p.getTopInset and dmWindow == activeManagedWindow and activeAnchorParent and activeAnchorCfg and DM.CanModifyNow(dmWindow) then
		local topInset = p.getTopInset(dmWindow, hide) or 0
		dmWindow:ClearAllPoints()
		dmWindow:SetPoint("BOTTOM", activeAnchorParent, "BOTTOM", 0, 4)
		dmWindow:SetPoint("TOP", activeAnchorParent, "TOP", 0, -topInset)
		dmWindow:SetPoint(activeAnchorCfg.point, activeAnchorParent, activeAnchorCfg.point, activeAnchorCfg.offset, 0)
	end

	local compact = (not forceRestore) and DM.GetManagedSlot() ~= nil and getDB().damageMeterCompactCollapsed == true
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
	if settingHeaderColor or DM.GetManagedSlot() == nil then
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

function DM.ApplyHeaderStyle(dmWindow, apply)
	if not dmWindow then
		return
	end
	local applyFlag = apply and true or false
	local db = getDB()
	local hex = db.damageMeterHeaderColor or (ns.DEFAULTS and ns.DEFAULTS.damageMeterHeaderColor) or "ffa335ee"
	if dmWindow == lastAppliedHeaderWindow and applyFlag == lastAppliedHeaderApply and (not applyFlag or hex == lastAppliedHeaderHex) then
		return
	end
	lastAppliedHeaderWindow = dmWindow
	lastAppliedHeaderApply = applyFlag
	lastAppliedHeaderHex = hex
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
	local p = DM.GetActiveProvider()
	if p and p.applyHeaderStyle then
		p.applyHeaderStyle(dmWindow, applyFlag, r, g, b, styleHeaderButton, styleHeaderFontString)
	end
end

local function reanchorActiveWindow()
	if not activeManagedWindow or not activeAnchorParent or not activeAnchorCfg or not DM.CanModifyNow(activeManagedWindow) then
		return
	end
	local topInset = DM.GetTopInset(activeManagedWindow, isCollapsedMode)
	activeManagedWindow:ClearAllPoints()
	activeManagedWindow:SetPoint("BOTTOM", activeAnchorParent, "BOTTOM", 0, 4)
	activeManagedWindow:SetPoint("TOP", activeAnchorParent, "TOP", 0, -topInset)
	activeManagedWindow:SetPoint(activeAnchorCfg.point, activeAnchorParent, activeAnchorCfg.point, activeAnchorCfg.offset, 0)
end

local function onManagedWindowStartMoving(self)
	if DM.GetManagedSlot() ~= nil and (self == activeManagedWindow or (activeManagedWindow and self.GetParent and self:GetParent() == activeManagedWindow)) then
		if self.StopMovingOrSizing then
			self:StopMovingOrSizing()
		end
		reanchorActiveWindow()
	end
end

local function lockFrameMovement(frame, lock)
	if not frame or not DM.CanModifyNow(frame) then
		return
	end
	if lock then
		if origMovableByWindow[frame] == nil and frame.IsMovable then
			origMovableByWindow[frame] = frame:IsMovable() and true or false
		end
		if frame.SetMovable then
			frame:SetMovable(false)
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

local function restoreManagedWindow(dmWindow, provider, sharedSlotHidden)
	if not dmWindow then
		return false
	end
	if not DM.CanModifyNow(dmWindow) then
		return true
	end
	if sharedSlotHidden then
		sharedSlotHidden[dmWindow] = nil
	end
	DM.ApplyCollapsedState(dmWindow, false, true)
	DM.ApplyHeaderStyle(dmWindow, false)
	DM.ApplyBackground(dmWindow, false, provider)
	DM.ApplyControls(dmWindow, false, provider)
	if provider and provider.applyLock then
		provider.applyLock(dmWindow, false, lockFrameMovement)
	end
	lockFrameMovement(dmWindow, false)
	lastAppliedBgWindow, lastAppliedBgHide, lastAppliedBgProvider = nil, nil, nil
	lastAppliedCtrlWindow, lastAppliedCtrlHide, lastAppliedCtrlProvider = nil, nil, nil
	lastAppliedHeaderWindow, lastAppliedHeaderApply, lastAppliedHeaderHex = nil, nil, nil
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
	return false
end

function DM.AnchorToSlot(addon, dmWindow, slot, width, anchorSlots, sharedSlotHidden)
	local cfg = anchorSlots and anchorSlots[slot]
	if not dmWindow or not cfg then
		return false, false
	end
	if activeManagedWindow and activeManagedWindow ~= dmWindow then
		if restoreManagedWindow(activeManagedWindow, activeManagedProvider, sharedSlotHidden) then
			return false, true
		end
		activeManagedWindow = nil
		activeManagedProvider = nil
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
	activeManagedWindow = dmWindow
	activeManagedProvider = DM.GetActiveProvider()
	activeAnchorParent = addon
	activeAnchorCfg = cfg
	if dmWindow.SetClampedToScreen then
		dmWindow:SetClampedToScreen(false)
	end
	dmWindow:SetWidth(width)
	if dmWindow.SetLength then
		dmWindow:SetLength(width)
	end
	local topInset = DM.GetTopInset(dmWindow, isCollapsedMode)
	dmWindow:ClearAllPoints()
	dmWindow:SetPoint("BOTTOM", addon, "BOTTOM", 0, 4)
	dmWindow:SetPoint("TOP", addon, "TOP", 0, -topInset)
	dmWindow:SetPoint(cfg.point, addon, cfg.point, cfg.offset, 0)
	lockFrameMovement(dmWindow, true)
	if activeManagedProvider and activeManagedProvider.applyLock then
		activeManagedProvider.applyLock(dmWindow, true, lockFrameMovement)
	end
	return true, false
end

function DM.Restore(sharedSlotHidden)
	if damageMeterTab then
		damageMeterTab:Hide()
	end
	if not activeManagedWindow then
		return false
	end
	if restoreManagedWindow(activeManagedWindow, activeManagedProvider, sharedSlotHidden) then
		return true
	end
	activeManagedWindow = nil
	activeManagedProvider = nil
	activeAnchorParent = nil
	activeAnchorCfg = nil
	return false
end

function DM.GetTab()
	return damageMeterTab
end

function DM.EnsureTab(onClick, onEnter, onLeave)
	if damageMeterTab then
		return damageMeterTab
	end
	local tab = CreateFrame("Button", "oPanelDamageMeterTab", UIParent)
	tab:SetHeight((ChatFrame1Tab and ChatFrame1Tab:GetHeight()) or 32)
	tab:SetWidth(96)
	tab:RegisterForClicks("LeftButtonUp")

	local fs = tab:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	fs:SetText((ns.L and ns.L.TAB_DAMAGE_METER) or "Damage Meter")
	tab.Text = fs

	local fallbackBg = tab:CreateTexture(nil, "BACKGROUND", nil, -2)
	fallbackBg:SetColorTexture(0.08, 0.08, 0.1, 0.7)
	fallbackBg:SetPoint("TOPLEFT", tab, "TOPLEFT", 2, -6)
	fallbackBg:SetPoint("BOTTOMRIGHT", tab, "BOTTOMRIGHT", -2, 2)
	tab.fallbackBg = fallbackBg

	tab:SetScript("OnClick", onClick)
	tab:SetScript("OnEnter", onEnter)
	tab:SetScript("OnLeave", onLeave)

	damageMeterTab = tab
	return tab
end

function DM.PositionLeftTab(getTabForFrame)
	if not damageMeterTab or DM.GetManagedSlot() ~= "left" or InCombatLockdown() then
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

	if rightmostTab then
		damageMeterTab:ClearAllPoints()
		damageMeterTab:SetPoint("BOTTOMLEFT", rightmostTab, "BOTTOMRIGHT", 0, 0)
	elseif ChatFrame1 then
		damageMeterTab:ClearAllPoints()
		damageMeterTab:SetPoint("BOTTOMLEFT", ChatFrame1, "TOPLEFT", 0, 3)
	end
end

function DM.StyleTab(isFaneEnabledFn, isTabSelectedFn, applyTabTextColorFn, applyTabTextLayoutFn, applyTabBackgroundFn, hideCustomBgFn)
	if not damageMeterTab or not damageMeterTab:IsShown() then
		return
	end
	local tabHeight = (ChatFrame1Tab and ChatFrame1Tab.GetHeight and ChatFrame1Tab:GetHeight()) or 32
	if tabHeight > 0 then
		damageMeterTab:SetHeight(tabHeight)
	end

	if isFaneEnabledFn() then
		if damageMeterTab.fallbackBg then
			damageMeterTab.fallbackBg:Hide()
		end
		applyTabTextColorFn(damageMeterTab)
		local textW = damageMeterTab.Text and damageMeterTab.Text.GetStringWidth and damageMeterTab.Text:GetStringWidth() or 64
		damageMeterTab:SetWidth(max(64, floor(textW + 24)))
		applyTabTextLayoutFn(damageMeterTab, damageMeterTab.Text)
		applyTabBackgroundFn(damageMeterTab)
	else
		if hideCustomBgFn then
			hideCustomBgFn(damageMeterTab)
		end
		if damageMeterTab.fallbackBg then
			damageMeterTab.fallbackBg:Show()
		end
		local fs = damageMeterTab.Text
		if fs then
			local inherit = GameFontNormalSmall
			if inherit and inherit.GetFont then
				local font, size, flags = inherit:GetFont()
				if font and size then
					fs:SetFont(font, size, flags or "")
				end
			end
			local textW = fs.GetStringWidth and fs:GetStringWidth() or 64
			damageMeterTab:SetWidth(max(64, floor(textW + 24)))
			fs:ClearAllPoints()
			fs:SetPoint("TOPLEFT", damageMeterTab, "TOPLEFT", 2, -6)
			fs:SetPoint("BOTTOMRIGHT", damageMeterTab, "BOTTOMRIGHT", -2, 2)
			if fs.SetJustifyH then
				fs:SetJustifyH("CENTER")
			end
			if fs.SetJustifyV then
				fs:SetJustifyV("MIDDLE")
			end
			if isTabSelectedFn(damageMeterTab) then
				fs:SetTextColor(1, 0.82, 0)
			else
				fs:SetTextColor(0.75, 0.75, 0.75)
			end
		end
	end
end

-- Built-in providers (ordered by auto-detect priority)
local function getBlizzardWindow()
	if _G.DamageMeterSessionWindow1 then
		return _G.DamageMeterSessionWindow1
	end
	if _G.DamageMeter and _G.DamageMeter.sessionWindows and _G.DamageMeter.sessionWindows[1] then
		return _G.DamageMeter.sessionWindows[1]
	end
	return _G.DamageMeterFrame
end

DM.RegisterProvider({
	id = "blizzard",
	addonName = "Blizzard_DamageMeter",
	getWindow = getBlizzardWindow,
	isEnabled = function()
		if C_DamageMeter and C_DamageMeter.IsDamageMeterAvailable then
			local available = C_DamageMeter.IsDamageMeterAvailable()
			if not available then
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
		return getBlizzardWindow() ~= nil
	end,
	onRestore = function(win)
		if win.UpdateShownState then
			win:UpdateShownState()
		else
			win:Show()
		end
	end,
})

local function getDetailsInstance()
	if _G.Details and _G.Details.GetWindow then
		return _G.Details:GetWindow(1)
	end
	return nil
end

local function getDetailsUpFrame(win)
	return (win and win.up_frame) or _G.DetailsUpFrame1
end

local function getDetailsWindow()
	if _G.DetailsBaseFrame1 then
		return _G.DetailsBaseFrame1
	end
	local inst = getDetailsInstance()
	if inst and inst.baseframe then
		return inst.baseframe
	end
	return nil
end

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

local function sweepAboveList(winTop, excludeA, excludeB, toggleCollapsedWidgetFn, ...)
	local count = select("#", ...)
	for i = 1, count do
		local w = select(i, ...)
		if w and w ~= excludeA and w ~= excludeB and w.GetTop and w.GetBottom then
			local top, bottom = w:GetTop(), w:GetBottom()
			if top and bottom and top > winTop + 1 and bottom >= winTop - 6 then
				detailsCollapsedExtras[w] = true
				toggleCollapsedWidgetFn(w, true)
			end
		end
	end
end

local function sweepAboveFrame(container, winTop, excludeA, excludeB, toggleCollapsedWidgetFn)
	if not container or not winTop then
		return
	end
	if container.GetChildren then
		sweepAboveList(winTop, excludeA, excludeB, toggleCollapsedWidgetFn, container:GetChildren())
	end
	if container.GetRegions then
		sweepAboveList(winTop, excludeA, excludeB, toggleCollapsedWidgetFn, container:GetRegions())
	end
end

DM.RegisterProvider({
	id = "details",
	addonName = "Details",
	getWindow = getDetailsWindow,
	isEnabled = function()
		return getDetailsWindow() ~= nil
	end,
	getTopInset = function(win, collapsed)
		if collapsed then
			return 4
		end
		local up = getDetailsUpFrame(win)
		if up and up.GetHeight then
			local h = up:GetHeight() or 0
			if h > 0 then
				return h + 4
			end
		end
		local inst = getDetailsInstance()
		if inst and inst.titlebar_height and inst.titlebar_height > 0 then
			return inst.titlebar_height + 4
		end
		return 24
	end,
	applyBackground = function(win, hide, toggleBgRegionFn, toggleBgRegionListFn)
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
		toggleBgRegionFn(_G.DetailsBgDisplay1, hide)
		toggleBgRegionFn(_G.DetailsWallpaper1, hide)
		if win.bg_frame and win.bg_frame.GetRegions then
			toggleBgRegionListFn(hide, true, win.bg_frame:GetRegions())
		end
		local inst = getDetailsInstance()
		if inst then
			toggleBgRegionFn(inst.bgframe, hide)
			toggleBackdrop(inst.bgframe, hide)
			toggleBgRegionFn(inst.bgdisplay, hide)
			toggleBackdrop(inst.bgdisplay, hide)
			toggleBackdrop(inst.rowframe, hide)
		end
		local up = getDetailsUpFrame(win)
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
		toggleBgRegionFn(_G.DetailsTopBar1, hide)
	end,
	applyControls = function(win, hide, toggleControlFn)
		DM.ApplyGenericControls(win, hide)
		toggleControlFn(win.button_close, hide)
		toggleControlFn(win.resize_left, hide)
		toggleControlFn(win.resize_right, hide)
		toggleControlFn(win.resize_esquerda, hide)
		toggleControlFn(win.resize_direita, hide)
		toggleControlFn(win.stretch_button, hide)
		toggleControlFn(win.button_stretch, hide)
		toggleControlFn(win.lock_button, hide)
		toggleControlFn(_G.DetailsCloseButton1, hide)
		if type(win.cabecalho) == "table" then
			toggleControlFn(win.cabecalho.fechar, hide)
			toggleControlFn(win.cabecalho.button_stretch, hide)
		end
		local up = getDetailsUpFrame(win)
		if up then
			toggleControlFn(up.fechar, hide)
			toggleControlFn(up.close, hide)
		end
	end,
	applyCollapsed = function(win, hide, toggleCollapsedWidgetFn)
		toggleCollapsedWidgetFn(getDetailsUpFrame(win), hide)
		toggleCollapsedWidgetFn(win.titlebar, hide)
		if type(win.cabecalho) == "table" then
			for i = 1, #DETAILS_HEADER_KEYS do
				toggleCollapsedWidgetFn(win.cabecalho[DETAILS_HEADER_KEYS[i]], hide)
			end
		end
		local inst = getDetailsInstance()
		if inst then
			toggleCollapsedWidgetFn(inst.menu_attribute_string, hide)
			toggleCollapsedWidgetFn(inst.atributo_nome, hide)
			toggleCollapsedWidgetFn(inst.titlebar, hide)
		end
		if hide then
			local winTop = win.GetTop and win:GetTop()
			if winTop then
				local rowFrame = inst and inst.rowframe
				sweepAboveFrame(win, winTop, rowFrame, win.bg_frame, toggleCollapsedWidgetFn)
				if inst and inst.floatingframe and inst.floatingframe ~= win and inst.floatingframe ~= rowFrame then
					sweepAboveFrame(inst.floatingframe, winTop, rowFrame, win.bg_frame, toggleCollapsedWidgetFn)
				end
			end
		else
			for w in pairs(detailsCollapsedExtras) do
				detailsCollapsedExtras[w] = nil
				toggleCollapsedWidgetFn(w, false)
			end
		end
	end,
	applyLock = function(win, locked, lockFrameFn)
		local inst = getDetailsInstance()
		local up = getDetailsUpFrame(win)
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
		local up = getDetailsUpFrame(win)
		if up then
			styleHeaderButtonFn(up, apply, r, g, b)
		end
		if type(win.cabecalho) == "table" and win.cabecalho.attribute_text then
			styleHeaderFontStringFn(win.cabecalho.attribute_text, apply, r, g, b)
		end
		local inst = getDetailsInstance()
		if inst and inst.menu_attribute_string then
			styleHeaderFontStringFn(inst.menu_attribute_string, apply, r, g, b)
		end
	end,
})

local function getSkadaWindow()
	if _G.SkadaBarWindowSkada then
		return _G.SkadaBarWindowSkada
	end
	if _G.Skada and _G.Skada.GetWindows then
		local windows = _G.Skada:GetWindows()
		if windows and windows[1] and windows[1].bargroup then
			return windows[1].bargroup
		end
	end
	return nil
end

DM.RegisterProvider({
	id = "skada",
	addonName = "Skada",
	getWindow = getSkadaWindow,
	isEnabled = function()
		return getSkadaWindow() ~= nil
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
})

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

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

local abs = math.abs
local ceil = math.ceil
local floor = math.floor
local max = math.max
local min = math.min

local LEFT_OFFSET_X = 28

local GLASS_TAB_ASSETS = "Interface\\AddOns\\Glass\\Glass\\Assets\\Tabs\\"
local GLASS_APACHE = { 223 / 255, 186 / 255, 105 / 255 }
local GLASS_ACCENTS = {
	bronze = { 0.88, 0.62, 0.36 },
	gold = { 1.00, 0.82, 0.30 },
	cyan = { 0.30, 0.80, 0.95 },
	silver = { 0.82, 0.84, 0.88 },
	green = { 0.40, 0.90, 0.45 },
	purple = { 0.72, 0.50, 0.95 },
	red = { 0.95, 0.38, 0.32 },
}
local GLASS_TEXT_COLORS = {
	gold = GLASS_APACHE,
	white = { 1, 1, 1 },
	silver = { 0.75, 0.75, 0.78 },
	dark = { 0.10, 0.07, 0.04 },
}
local function glassAccentSpec(alpha, height)
	return { accent = true, a = alpha, h = height }
end
local GLASS_STYLES = {
	minimal = { line = true, accentDefault = GLASS_APACHE },
	framed = {
		shape = "tabBackground", border = "tabBorder", margin = 8,
		accentDefault = GLASS_ACCENTS.bronze,
		bg = { normal = { 0, 0, 0, 0.5 }, hover = { 0.08, 0.08, 0.08, 0.65 }, selected = { 0.05, 0.05, 0.05, 0.75 } },
		borderColor = { normal = { 0.45, 0.33, 0.20, 0.7 }, hover = { 0.72, 0.49, 0.30, 0.9 }, selected = glassAccentSpec(1) },
	},
	solid = {
		shape = "tabBackground", margin = 8, darkTextSelected = true,
		accentDefault = GLASS_ACCENTS.bronze,
		bg = { normal = { 0.10, 0.10, 0.10, 0.7 }, hover = { 0.18, 0.18, 0.18, 0.8 }, selected = glassAccentSpec(0.95) },
	},
	underline = {
		accentDefault = GLASS_ACCENTS.bronze,
		bar = { hover = { 1, 1, 1, 0.35, h = 1 }, selected = glassAccentSpec(1, 3) },
	},
	pill = {
		shape = "tabPill", border = "tabPillBorder", margin = 15,
		accentDefault = GLASS_ACCENTS.bronze,
		bg = { normal = { 0, 0, 0, 0.45 }, hover = { 0.10, 0.10, 0.10, 0.6 }, selected = glassAccentSpec(0.35) },
		borderColor = { normal = { 1, 1, 1, 0.12 }, hover = { 1, 1, 1, 0.3 }, selected = glassAccentSpec(1) },
	},
	glossy = {
		shape = "tabBevel", border = "tabBorder", shine = "tabShine", margin = 8,
		accentDefault = { 1.00, 0.55, 0.20 },
		bg = { normal = { 0.32, 0.24, 0.18, 0.9 }, hover = { 0.42, 0.32, 0.24, 0.92 }, selected = { 0.45, 0.22, 0.12, 0.95 } },
		borderColor = { normal = { 0, 0, 0, 0.85 }, hover = { 0.25, 0.18, 0.12, 0.9 }, selected = glassAccentSpec(1) },
		shineColor = { normal = { 1, 1, 1, 0.6 }, hover = { 1, 1, 1, 0.7 }, selected = { 1, 1, 1, 0.8 } },
	},
	classic = { classic = true },
}
local GLASS_TAB_KEYS = {
	tabStyle = true,
	tabAccent = true,
	tabTextColor = true,
	tabFont = true,
	tabFontSize = true,
	tabBarHeight = true,
	tabPadding = true,
	tabBarPosition = true,
	tabBarOpacity = true,
	tabBarFade = true,
	chatHoldTime = true,
	chatFadeOutDuration = true,
	chatFadeInDuration = true,
	chatShowOnMouseOver = true,
	font = true,
	fontFlags = true,
}

local WEAK_KEYS = { __mode = "k" }
local tabVisuals = setmetatable({}, WEAK_KEYS)
local hookedExternalTabs = setmetatable({}, WEAK_KEYS)
local origTabFonts = setmetatable({}, WEAK_KEYS)
local classAccentCache = nil
local tabStyleCallback = nil
local tabRefreshPending = false
local styleVersion = 1
local settingTabAlpha = false
local stylingExternalTab = false

local Glass = {}
ns.Glass = Glass

local panelRef = nil
local applyCallback = nil
local origState = nil
local isCurrentlyDocked = false
local isSyncing = false
local restoring = false
local hiddenByLeftMeter = false
local appliedEditBoxOnTop = false
local lastWidth = nil
local lastBottomOffset = 8
local lastExpanded = false
local lastAppliedW = nil
local lastAppliedH = nil
local hookedContainer = nil
local hookedMoverFrame = nil
local hookedMoverDialog = nil
local subscribedGlass = nil
local logoutFrame = nil
local separateWindowsPending = false
local postLoginScheduled = false

local function getDB()
	return ns.db or ns.DEFAULTS
end

local function getGlassAddon()
	local g = _G.Glass
	return (type(g) == "table") and g or nil
end

local function getGlassUI()
	local g = getGlassAddon()
	if g and g.GetModule then
		local ok, ui = pcall(g.GetModule, g, "UIManager", true)
		if ok and ui then
			return ui
		end
	end
	return nil
end

local function getGlassProfile()
	local g = getGlassAddon()
	return (g and g.db and g.db.profile) or nil
end

local function getGlassMover()
	local mover = _G.GlassMoverFrame
	if mover then
		return mover
	end
	local ui = getGlassUI()
	return (ui and ui.moverFrame) or nil
end

local function getGlassMoverDialog()
	local dialog = _G.GlassMoverDialog
	if dialog then
		return dialog
	end
	local ui = getGlassUI()
	return (ui and ui.moverDialog) or nil
end

local function isEditModeActive()
	return EditModeManagerFrame ~= nil
		and EditModeManagerFrame.IsEditModeActive ~= nil
		and EditModeManagerFrame:IsEditModeActive() == true
end

local function canModifyFrame(frame)
	if not frame then
		return false
	end
	if InCombatLockdown() and frame.IsProtected and frame:IsProtected() then
		return false
	end
	return true
end

local function shouldSuppressGlassMover()
	return isCurrentlyDocked and Glass.IsDocked()
end

local function suppressGlassMoverFrame(frame)
	if not frame or not canModifyFrame(frame) then
		return
	end
	frame:Hide()
	if frame == getGlassMover() then
		if frame.EnableMouse then
			frame:EnableMouse(false)
		end
		if frame.SetMovable then
			frame:SetMovable(false)
		end
	end
end

local function onGlassMoverShow(self)
	if shouldSuppressGlassMover() then
		suppressGlassMoverFrame(self)
	end
end

local function onGlassMoverSetShown(self, shown)
	if shown and shouldSuppressGlassMover() then
		suppressGlassMoverFrame(self)
	end
end

local function onGlassUnlockMover()
	if not shouldSuppressGlassMover() then
		return
	end
	suppressGlassMoverFrame(getGlassMover())
	suppressGlassMoverFrame(getGlassMoverDialog())
end

local function pointsMatch1(frame, expPoint, expRelTo, expRelPoint, expX, expY)
	if not frame or not frame.GetNumPoints or not frame.GetPoint then
		return false
	end
	if frame:GetNumPoints() ~= 1 then
		return false
	end
	local p, relTo, rp, x, y = frame:GetPoint(1)
	if p ~= expPoint or relTo ~= expRelTo or rp ~= expRelPoint then
		return false
	end
	if issecretvalue and (issecretvalue(x) or issecretvalue(y)) then
		return false
	end
	return abs((x or 0) - expX) <= 0.25 and abs((y or 0) - expY) <= 0.25
end

local function computeGlassHeight(panelHeight, edgeOffset, expanded)
	local profile = getGlassProfile()
	local tabBarH = (profile and profile.tabBarHeight) or 20
	local tabAtBottom = (profile and profile.tabBarPosition == "bottom")
	local onTop = ns.IsPanelOnTop and ns.IsPanelOnTop() == true
	local pad = (ns.GetPanelContentPadding and ns.GetPanelContentPadding()) or 0
	local innerPad = (expanded and 6 or 4) + pad
	local eOffset = edgeOffset or 8
	if onTop then
		if tabAtBottom then
			local availH = max(24, floor(panelHeight - eOffset - innerPad + 0.5))
			return availH + tabBarH + 5
		end
		return max(tabBarH + 20, floor(panelHeight - eOffset - innerPad + 0.5))
	end
	if tabAtBottom then
		return max(tabBarH + 20, floor(panelHeight - innerPad - eOffset + 0.5))
	end
	local availH = max(24, floor(panelHeight - innerPad - eOffset + 0.5))
	return availH + tabBarH + 5
end

local function computeGlassButtonInsets()
	local profile = getGlassProfile()
	if not (profile and profile.chatButtons) then
		return 0, 0
	end
	local side = profile.chatButtonsSide or "left"
	local offX = tonumber(profile.chatButtonsOffsetX) or 0
	if side == "left" then
		return min(64, max(0, ceil(18 - offX))), 0
	elseif side == "right" then
		return 0, min(64, max(0, ceil(18 + offX)))
	end
	return 0, 0
end

local function anchorContainer(container)
	if not container or not panelRef or not canModifyFrame(container) then
		return
	end
	local leftInset = computeGlassButtonInsets()
	local offsetX = LEFT_OFFSET_X + leftInset
	local eOffset = lastBottomOffset or 8
	local onTop = ns.IsPanelOnTop and ns.IsPanelOnTop() == true
	local point = onTop and "TOPLEFT" or "BOTTOMLEFT"
	local offsetY = onTop and -eOffset or eOffset
	if pointsMatch1(container, point, panelRef, point, offsetX, offsetY) then
		return
	end
	isSyncing = true
	container:ClearAllPoints()
	container:SetPoint(point, panelRef, point, offsetX, offsetY)
	isSyncing = false
end

local function dispatchGlassConfig(glass, key)
	if glass and glass.Dispatch then
		pcall(glass.Dispatch, glass, "Glass/UPDATE_CONFIG", key)
	end
end

local function syncGlassWidth(targetW)
	local glass = getGlassAddon()
	local profile = getGlassProfile()
	if not glass or not profile or not targetW then
		return
	end
	local curW = profile.frameWidth
	if curW and abs(curW - targetW) <= 0.5 then
		lastAppliedW = targetW
		return
	end
	isSyncing = true
	profile.frameWidth = targetW
	local ok, err = pcall(dispatchGlassConfig, glass, "frameWidth")
	isSyncing = false
	lastAppliedW = targetW
	if not ok then
		error(err)
	end
end

local function syncGlassHeight(targetH)
	local glass = getGlassAddon()
	local profile = getGlassProfile()
	if not glass or not profile or not targetH then
		return
	end
	local curH = profile.frameHeight
	if curH and abs(curH - targetH) <= 0.5 then
		lastAppliedH = targetH
		return
	end
	isSyncing = true
	profile.frameHeight = targetH
	local ok, err = pcall(dispatchGlassConfig, glass, "frameHeight")
	isSyncing = false
	lastAppliedH = targetH
	if not ok then
		error(err)
	end
end

local function flushSeparateWindows()
	separateWindowsPending = false
	if applyCallback then
		applyCallback()
	end
end

local function onGlassSeparateWindows()
	if not applyCallback then
		return
	end
	if C_Timer and C_Timer.After then
		if not separateWindowsPending then
			separateWindowsPending = true
			C_Timer.After(0, flushSeparateWindows)
		end
	else
		applyCallback()
	end
end

local function onContainerSetPoint(self)
	if isSyncing or restoring or not isCurrentlyDocked or not Glass.IsDocked() or isEditModeActive() then
		return
	end
	if not panelRef or not canModifyFrame(self) then
		return
	end
	anchorContainer(self)
end

local function flushTabStyleRefresh()
	tabRefreshPending = false
	if tabStyleCallback then
		tabStyleCallback()
	end
end

local function scheduleTabStyleRefresh()
	if not tabStyleCallback then
		return
	end
	if C_Timer and C_Timer.After then
		if not tabRefreshPending then
			tabRefreshPending = true
			C_Timer.After(0, flushTabStyleRefresh)
		end
	else
		tabStyleCallback()
	end
end

local function onGlassConfigUpdate(key)
	if isSyncing or restoring then
		return
	end
	if GLASS_TAB_KEYS[key] then
		styleVersion = styleVersion + 1
		scheduleTabStyleRefresh()
	end
	if not isCurrentlyDocked or not Glass.IsDocked() or isEditModeActive() then
		return
	end
	local container = Glass.GetContainer()
	if key == "framePosition" then
		anchorContainer(container)
	elseif key == "tabBarHeight" or key == "tabBarPosition" or key == "frameHeight" then
		anchorContainer(container)
		local pH = panelRef and panelRef.GetHeight and panelRef:GetHeight()
		if pH and not (issecretvalue and issecretvalue(pH)) then
			syncGlassHeight(computeGlassHeight(pH, lastBottomOffset, lastExpanded))
		end
	elseif key == "chatButtons" or key == "chatButtonsSide" or key == "chatButtonsOffsetX" then
		local leftInset, rightInset = computeGlassButtonInsets()
		anchorContainer(container)
		local targetW = max(140, floor((lastWidth or 460) - leftInset - rightInset + 0.5))
		syncGlassWidth(targetW)
		if getDB().editBoxOnTop then
			Glass.ApplyEditBoxPosition(true)
		end
	elseif key == "frameWidth" then
		local targetW
		if lastWidth then
			local leftInset, rightInset = computeGlassButtonInsets()
			targetW = max(140, floor(lastWidth - leftInset - rightInset + 0.5))
		else
			targetW = lastAppliedW
		end
		if targetW then
			syncGlassWidth(targetW)
		end
	elseif key == "editBoxAnchor" and getDB().editBoxOnTop then
		Glass.ApplyEditBoxPosition(true)
	end
end

local function onPlayerLogout()
	if not origState then
		return
	end
	local profile = getGlassProfile()
	if profile then
		-- Restore GlassDB dimensions before SavedVariables flush so undocking or disabling oPanel leaves Glass untouched.
		if origState.frameWidth ~= nil then
			profile.frameWidth = origState.frameWidth
		end
		if origState.frameHeight ~= nil then
			profile.frameHeight = origState.frameHeight
		end
	end
end

local function ensureHooks(container)
	if container and hookedContainer ~= container and container.SetPoint then
		hookedContainer = container
		hooksecurefunc(container, "SetPoint", onContainerSetPoint)
	end
	local mover = getGlassMover()
	if mover and hookedMoverFrame ~= mover then
		hookedMoverFrame = mover
		if mover.Show then
			hooksecurefunc(mover, "Show", onGlassMoverShow)
		end
		if mover.SetShown then
			hooksecurefunc(mover, "SetShown", onGlassMoverSetShown)
		end
	end
	local dialog = getGlassMoverDialog()
	if dialog and hookedMoverDialog ~= dialog then
		hookedMoverDialog = dialog
		if dialog.Show then
			hooksecurefunc(dialog, "Show", onGlassMoverShow)
		end
		if dialog.SetShown then
			hooksecurefunc(dialog, "SetShown", onGlassMoverSetShown)
		end
	end
	local glass = getGlassAddon()
	if glass and subscribedGlass ~= glass and glass.Subscribe then
		subscribedGlass = glass
		glass:Subscribe("Glass/UPDATE_CONFIG", onGlassConfigUpdate)
		glass:Subscribe("Glass/SEPARATE_WINDOWS", onGlassSeparateWindows)
		glass:Subscribe("Glass/UNLOCK_MOVER", onGlassUnlockMover)
	end
	if not logoutFrame then
		logoutFrame = CreateFrame("Frame")
		logoutFrame:RegisterEvent("PLAYER_LOGOUT")
		logoutFrame:SetScript("OnEvent", onPlayerLogout)
	end
end

--- Return true when the Glass Forever addon table is loaded (safe before Glass:OnEnable finishes).
--- @return boolean present
function Glass.IsAddonPresent()
	return getGlassAddon() ~= nil
end

--- Return Glass Forever's main container frame (GlassFrame), or nil if not created yet.
--- @return Frame|nil container
function Glass.GetContainer()
	local frame = _G.GlassFrame
	if frame then
		return frame
	end
	local ui = getGlassUI()
	return (ui and ui.container) or nil
end

--- Return true when Glass Forever is loaded and GlassFrame exists.
--- @return boolean ready
function Glass.IsReady()
	return Glass.IsAddonPresent() and Glass.GetContainer() ~= nil
end

--- Return true when Glass Forever is ready and oPanel's dockGlass setting is enabled.
--- @return boolean docked
function Glass.IsDocked()
	return Glass.IsReady() and getDB().dockGlass ~= false
end

--- Return true when oPanel's non-Glass tabs should mirror Glass Forever's tab style.
--- @return boolean active
function Glass.IsTabStyleActive()
	return Glass.IsDocked()
end

--- Return true when Glass Forever's tab bar fade-out setting is active while Glass is docked.
--- @return boolean enabled
function Glass.IsTabBarFadeEnabled()
	if not Glass.IsTabStyleActive() then
		return false
	end
	local profile = getGlassProfile()
	return profile == nil or profile.tabBarFade ~= false
end

--- Return Glass Forever's fade timing settings for synchronizing non-Glass tabs.
--- @return number holdTime Seconds to wait after mouse leave before fading out
--- @return number fadeInDur Fade-in duration in seconds
--- @return number fadeOutDur Fade-out duration in seconds
--- @return boolean showOnMouseOver Whether Glass synchronizes tab bar fade with chatHoldTime
function Glass.GetTabFadeSettings()
	local profile = getGlassProfile()
	if not profile then
		return 0, 0.25, 0.6, true
	end
	return tonumber(profile.chatHoldTime) or 0,
		tonumber(profile.chatFadeInDuration) or 0.25,
		tonumber(profile.chatFadeOutDuration) or 0.6,
		profile.chatShowOnMouseOver ~= false
end

--- Register oPanel's layout callback for post-login and separate-window resyncs.
--- @param fn function|nil Callback invoked when Glass finishes restoring windows
function Glass.SetApplyCallback(fn)
	applyCallback = fn
end

--- Register oPanel's tab styling callback for live Glass tab config updates.
--- @param fn function|nil Callback invoked when Glass tab settings change
function Glass.SetTabStyleCallback(fn)
	tabStyleCallback = fn
end

local function unsnapTexture(tex)
	if tex and tex.SetSnapToPixelGrid then
		tex:SetSnapToPixelGrid(false)
		tex:SetTexelSnappingBias(0)
	end
	return tex
end

local function setGlassShape(tex, file, margin)
	tex:SetTexture(GLASS_TAB_ASSETS .. file)
	if tex.SetTextureSliceMargins then
		tex:SetTextureSliceMargins(margin, margin, margin, margin)
		if tex.SetTextureSliceMode and Enum and Enum.UITextureSliceMode then
			tex:SetTextureSliceMode(Enum.UITextureSliceMode.Stretched)
		end
	end
end

local function getGlassAccentColor()
	local profile = getGlassProfile()
	local choice = profile and profile.tabAccent
	if choice == "class" then
		if not classAccentCache and UnitClass and RAID_CLASS_COLORS then
			local _, class = UnitClass("player")
			local color = class and RAID_CLASS_COLORS[class]
			if color then
				classAccentCache = { color.r, color.g, color.b }
			end
		end
		return classAccentCache
	end
	return choice and GLASS_ACCENTS[choice] or nil
end

local function resolveGlassSpec(spec, style)
	if spec.accent then
		local c = getGlassAccentColor() or style.accentDefault or GLASS_ACCENTS.bronze
		return c[1], c[2], c[3], spec.a
	end
	return spec[1], spec[2], spec[3], spec[4]
end

local function resolveGlassTextColor(style, isSelected, profile)
	local choice = profile and profile.tabTextColor
	local fixed = choice and GLASS_TEXT_COLORS[choice]
	if fixed then
		return fixed[1], fixed[2], fixed[3]
	end
	if style.darkTextSelected and isSelected then
		if profile and type(profile.fontFlags) == "string" and profile.fontFlags:find("OUTLINE", 1, true) then
			return 1, 1, 1
		end
		return GLASS_TEXT_COLORS.dark[1], GLASS_TEXT_COLORS.dark[2], GLASS_TEXT_COLORS.dark[3]
	end
	return GLASS_APACHE[1], GLASS_APACHE[2], GLASS_APACHE[3]
end

local function hideNativeGlassLayers(tab)
	if tab.styleLayers then
		for i = 1, #tab.styleLayers do
			local tex = tab.styleLayers[i]
			if tex and tex.Hide and (not tex.IsShown or tex:IsShown()) then
				tex:Hide()
			end
		end
	end
	if tab.styleBar and tab.styleBar.Hide and (not tab.styleBar.IsShown or tab.styleBar:IsShown()) then
		tab.styleBar:Hide()
	end
end

local function ensureTabVisuals(tab)
	local vis = tabVisuals[tab]
	if vis then
		return vis
	end
	local barBg = tab:CreateTexture(nil, "BACKGROUND", nil, -8)
	barBg:SetColorTexture(0, 0, 0, 0.4)
	barBg:SetAllPoints(tab)
	barBg:Hide()

	local bg = tab:CreateTexture(nil, "BACKGROUND", nil, -7)
	bg:SetPoint("TOPLEFT", tab, "TOPLEFT", 2, -1)
	bg:SetPoint("BOTTOMRIGHT", tab, "BOTTOMRIGHT", -2, 1)
	bg:Hide()

	local shine = tab:CreateTexture(nil, "BACKGROUND", nil, -6)
	shine:SetPoint("TOPLEFT", tab, "TOPLEFT", 2, -1)
	shine:SetPoint("BOTTOMRIGHT", tab, "BOTTOMRIGHT", -2, 1)
	shine:Hide()

	local border = tab:CreateTexture(nil, "BACKGROUND", nil, -5)
	border:SetPoint("TOPLEFT", tab, "TOPLEFT", 2, -1)
	border:SetPoint("BOTTOMRIGHT", tab, "BOTTOMRIGHT", -2, 1)
	border:Hide()

	local bar = tab:CreateTexture(nil, "OVERLAY")
	bar:SetColorTexture(1, 1, 1, 1)
	bar:Hide()

	local lineLeft = unsnapTexture(tab:CreateTexture(nil, "OVERLAY"))
	lineLeft:SetColorTexture(1, 1, 1, 1)
	lineLeft:Hide()

	local lineRight = unsnapTexture(tab:CreateTexture(nil, "OVERLAY"))
	lineRight:SetColorTexture(1, 1, 1, 1)
	lineRight:Hide()

	local lineGlow = unsnapTexture(tab:CreateTexture(nil, "ARTWORK"))
	lineGlow:SetTexture(GLASS_TAB_ASSETS .. "tabGlow")
	lineGlow:SetBlendMode("ADD")
	lineGlow:SetHeight(12)
	lineGlow:Hide()

	vis = {
		barBg = barBg,
		bg = bg,
		shine = shine,
		border = border,
		bar = bar,
		lineLeft = lineLeft,
		lineRight = lineRight,
		lineGlow = lineGlow,
		clearColor = CreateColor(0, 0, 0, 0),
		strongColor = CreateColor(1, 1, 1, 1),
	}
	tabVisuals[tab] = vis
	return vis
end

--- Apply Glass Forever's active tab styling to a non-Glass tab (meter or undocked chat tab).
--- @param tab Button The tab frame to style
--- @param isSelected boolean Whether the tab is currently selected
--- @param isHovered boolean Whether the cursor is currently over the tab
--- @param showBarBg boolean Whether to draw the tab bar backdrop behind minimal/underline styles
function Glass.StyleTab(tab, isSelected, isHovered, showBarBg)
	if not tab then
		return
	end
	local profile = getGlassProfile()
	local styleName = (profile and profile.tabStyle) or "minimal"
	local style = GLASS_STYLES[styleName] or GLASS_STYLES.minimal
	local tabBarH = (profile and profile.tabBarHeight) or 20
	local padding = (profile and profile.tabPadding) or 15
	local tabAtBottom = (profile and profile.tabBarPosition == "bottom")
	local state = isSelected and "selected" or (isHovered and "hover" or "normal")
	local fs = (tab.GetFontString and tab:GetFontString()) or tab.Text
	local textStr = fs and fs.GetText and fs:GetText()
	local isSecretText = (textStr ~= nil and issecretvalue and issecretvalue(textStr))

	local vis = ensureTabVisuals(tab)
	hideNativeGlassLayers(tab)

	if fs and not origTabFonts[tab] and fs.GetFont then
		local f, s, fl = fs:GetFont()
		if f and s then
			origTabFonts[tab] = { f, s, fl }
		end
	end

	local glassFont = _G.GlassChatDockFont
	local fontPath, fontSize, fontFlags
	if glassFont and glassFont.GetFont then
		fontPath, fontSize, fontFlags = glassFont:GetFont()
	end
	if (not fontPath or not fontSize) and GameFontNormalSmall and GameFontNormalSmall.GetFont then
		fontPath, fontSize, fontFlags = GameFontNormalSmall:GetFont()
	end
	if fs and fontPath and fontSize then
		if vis.fontPath ~= fontPath or vis.fontSize ~= fontSize or vis.fontFlags ~= (fontFlags or "") then
			fs:SetFont(fontPath, fontSize, fontFlags or "")
			vis.fontPath = fontPath
			vis.fontSize = fontSize
			vis.fontFlags = fontFlags or ""
		end
	end

	local isBlizzChatTab = (tab.chatFrame ~= nil and tab.styleLayers ~= nil)
	if fs and not isBlizzChatTab and vis.textAnchored ~= true then
		fs:ClearAllPoints()
		fs:SetPoint("CENTER", tab, "CENTER", 0, 0)
		if fs.SetJustifyH then
			fs:SetJustifyH("CENTER")
		end
		if fs.SetJustifyV then
			fs:SetJustifyV("MIDDLE")
		end
		if fs.SetWordWrap then
			fs:SetWordWrap(false)
		end
		vis.textAnchored = true
	end

	local curH = tab.GetHeight and tab:GetHeight()
	if curH and not (issecretvalue and issecretvalue(curH)) and abs(curH - tabBarH) > 0.5 then
		tab:SetHeight(tabBarH)
	elseif not curH then
		tab:SetHeight(tabBarH)
	end

	local targetW = tab.GetWidth and tab:GetWidth() or 64
	if fs and not isSecretText then
		local textW = (fs.GetUnboundedStringWidth and fs:GetUnboundedStringWidth()) or (fs.GetStringWidth and fs:GetStringWidth()) or 40
		if not (issecretvalue and issecretvalue(textW)) then
			if not isBlizzChatTab and fs.SetWidth then
				fs:SetWidth(ceil(textW) + 2)
			end
			targetW = max(44, ceil(textW) + 1 + padding * 2)
			local curW = tab.GetWidth and tab:GetWidth()
			if not curW or (issecretvalue and issecretvalue(curW)) or abs(curW - targetW) > 0.5 then
				tab:SetWidth(targetW)
			end
		end
	end

	local showBackdrop = (showBarBg == true) and (style.line or style.bar or style.classic)
	if showBackdrop then
		local opacity = (profile and profile.tabBarOpacity) or 0.4
		vis.barBg:SetColorTexture(0, 0, 0, opacity)
		vis.barBg:Show()
	else
		vis.barBg:Hide()
	end

	if style.classic then
		vis.bg:SetColorTexture(0, 0, 0, isSelected and 0.55 or (isHovered and 0.4 or 0.25))
		vis.bg:Show()
		vis.shine:Hide()
		vis.border:Hide()
		vis.bar:Hide()
		vis.lineLeft:Hide()
		vis.lineRight:Hide()
		vis.lineGlow:Hide()
	else
		local bgSpec = style.bg and style.bg[state]
		if style.shape and bgSpec then
			setGlassShape(vis.bg, style.shape, style.margin)
			vis.bg:SetVertexColor(resolveGlassSpec(bgSpec, style))
			vis.bg:Show()
		else
			vis.bg:Hide()
		end

		local shineSpec = style.shineColor and style.shineColor[state]
		if style.shine and shineSpec then
			setGlassShape(vis.shine, style.shine, style.margin)
			vis.shine:SetVertexColor(resolveGlassSpec(shineSpec, style))
			vis.shine:Show()
		else
			vis.shine:Hide()
		end

		local borderSpec = style.borderColor and style.borderColor[state]
		if style.border and borderSpec then
			setGlassShape(vis.border, style.border, style.margin)
			vis.border:SetVertexColor(resolveGlassSpec(borderSpec, style))
			vis.border:Show()
		else
			vis.border:Hide()
		end

		local barSpec = style.bar and style.bar[state]
		if barSpec and not (state == "selected" and style.bar) then
			local inset = max(padding - 3, 0)
			vis.bar:ClearAllPoints()
			vis.bar:SetPoint("BOTTOMLEFT", tab, "BOTTOMLEFT", inset, 1)
			vis.bar:SetPoint("BOTTOMRIGHT", tab, "BOTTOMRIGHT", -inset, 1)
			vis.bar:SetHeight(barSpec.h or 2)
			vis.bar:SetColorTexture(resolveGlassSpec(barSpec, style))
			vis.bar:Show()
		elseif barSpec and state == "hover" then
			local inset = max(padding - 3, 0)
			vis.bar:ClearAllPoints()
			vis.bar:SetPoint("BOTTOMLEFT", tab, "BOTTOMLEFT", inset, 1)
			vis.bar:SetPoint("BOTTOMRIGHT", tab, "BOTTOMRIGHT", -inset, 1)
			vis.bar:SetHeight(barSpec.h or 1)
			vis.bar:SetColorTexture(resolveGlassSpec(barSpec, style))
			vis.bar:Show()
		else
			vis.bar:Hide()
		end

		local lineMode = isSelected and (style.line and "line" or (style.bar and "bar")) or nil
		if lineMode then
			local r, g, b = resolveGlassSpec(glassAccentSpec(1), style)
			local isBar = (lineMode == "bar")
			local lineW
			local lineH
			if isBar then
				lineW = max(8, targetW - 2 * max(padding - 3, 0))
				lineH = 3
			else
				lineW = max(8, targetW * 0.75)
				local _, screenH = GetPhysicalScreenSize and GetPhysicalScreenSize()
				local scale = (tab.GetEffectiveScale and tab:GetEffectiveScale()) or 1
				if screenH and screenH > 0 and scale > 0 then
					lineH = 2 * (768 / screenH) / scale
				else
					lineH = 2
				end
			end

			local halfW = lineW * 0.5
			vis.lineLeft:ClearAllPoints()
			vis.lineRight:ClearAllPoints()
			if isBar then
				vis.lineLeft:SetPoint("BOTTOMRIGHT", tab, "BOTTOM", 0, 1)
				vis.lineRight:SetPoint("BOTTOMLEFT", tab, "BOTTOM", 0, 1)
			elseif tabAtBottom then
				vis.lineLeft:SetPoint("BOTTOMRIGHT", tab, "BOTTOM", 0, 0)
				vis.lineRight:SetPoint("BOTTOMLEFT", tab, "BOTTOM", 0, 0)
			else
				vis.lineLeft:SetPoint("TOPRIGHT", tab, "TOP", 0, 0)
				vis.lineRight:SetPoint("TOPLEFT", tab, "TOP", 0, 0)
			end
			vis.lineLeft:SetSize(halfW, lineH)
			vis.lineRight:SetSize(halfW, lineH)

			vis.clearColor:SetRGBA(r, g, b, isBar and 0.25 or 0)
			vis.strongColor:SetRGBA(r, g, b, 1)
			vis.lineLeft:SetGradient("HORIZONTAL", vis.clearColor, vis.strongColor)
			vis.lineRight:SetGradient("HORIZONTAL", vis.strongColor, vis.clearColor)
			vis.lineLeft:Show()
			vis.lineRight:Show()

			local glowUp = isBar or tabAtBottom
			vis.lineGlow:ClearAllPoints()
			if glowUp then
				vis.lineGlow:SetPoint("BOTTOMLEFT", vis.lineLeft, "TOPLEFT", -6, 0)
				vis.lineGlow:SetPoint("BOTTOMRIGHT", vis.lineRight, "TOPRIGHT", 6, 0)
				vis.lineGlow:SetTexCoord(0, 1, 1, 0)
			else
				vis.lineGlow:SetPoint("TOPLEFT", vis.lineLeft, "BOTTOMLEFT", -6, 0)
				vis.lineGlow:SetPoint("TOPRIGHT", vis.lineRight, "BOTTOMRIGHT", 6, 0)
				vis.lineGlow:SetTexCoord(0, 1, 0, 1)
			end
			vis.lineGlow:SetVertexColor(r, g, b, isBar and 0.45 or 0.35)
			vis.lineGlow:Show()
		else
			vis.lineLeft:Hide()
			vis.lineRight:Hide()
			vis.lineGlow:Hide()
		end
	end

	if fs then
		local tr, tg, tb = resolveGlassTextColor(style, isSelected, profile)
		fs:SetTextColor(tr, tg, tb)
		if fs.SetAlpha then
			fs:SetAlpha((isSelected or isHovered) and 1 or 0.72)
		end
	end

	vis.cachedVersion = styleVersion
	vis.cachedState = state
	vis.cachedBarBg = showBackdrop
	vis.cachedText = isSecretText and nil or textStr
end

--- Remove Glass tab overlay textures and restore original font on a tab.
--- @param tab Button The tab frame to clear
function Glass.ClearTabStyle(tab)
	local vis = tab and tabVisuals[tab]
	if not vis then
		return
	end
	vis.barBg:Hide()
	vis.bg:Hide()
	vis.shine:Hide()
	vis.border:Hide()
	vis.bar:Hide()
	vis.lineLeft:Hide()
	vis.lineRight:Hide()
	vis.lineGlow:Hide()
	vis.cachedVersion = nil
	vis.cachedState = nil
	vis.cachedBarBg = nil
	vis.cachedText = nil
	vis.fontPath = nil
	vis.fontSize = nil
	vis.fontFlags = nil
	vis.textAnchored = nil
	local savedFont = origTabFonts[tab]
	if savedFont then
		origTabFonts[tab] = nil
		local fs = (tab.GetFontString and tab:GetFontString()) or tab.Text
		if fs and fs.SetFont then
			fs:SetFont(savedFont[1], savedFont[2], savedFont[3])
		end
		if fs and fs.SetAlpha then
			fs:SetAlpha(1)
		end
	end
end

local function onExternalChatTabUpdate(self)
	if stylingExternalTab or not Glass.IsTabStyleActive() then
		return
	end
	local bridge = ns.TabBridge
	if not (bridge and bridge.isChatTabManagedInSlot and bridge.isChatTabManagedInSlot(self)) then
		return
	end
	local isSelected = bridge.isChatTabSelected and bridge.isChatTabSelected(self) == true
	local isHovered = self._glassHover == true
	local vis = tabVisuals[self]
	local desiredState = isSelected and "selected" or (isHovered and "hover" or "normal")
	if vis and vis.cachedVersion == styleVersion and vis.cachedState == desiredState then
		hideNativeGlassLayers(self)
		return
	end
	stylingExternalTab = true
	Glass.StyleTab(self, isSelected, isHovered, true)
	stylingExternalTab = false
end

local function onExternalChatTabEnter(self)
	self._glassHover = true
	if not Glass.IsTabStyleActive() then
		return
	end
	local bridge = ns.TabBridge
	if bridge and bridge.isChatTabManagedInSlot and bridge.isChatTabManagedInSlot(self) then
		stylingExternalTab = true
		Glass.StyleTab(self, bridge.isChatTabSelected and bridge.isChatTabSelected(self) == true, true, true)
		stylingExternalTab = false
	end
end

local function onExternalChatTabLeave(self)
	self._glassHover = false
	if not Glass.IsTabStyleActive() then
		return
	end
	local bridge = ns.TabBridge
	if bridge and bridge.isChatTabManagedInSlot and bridge.isChatTabManagedInSlot(self) then
		stylingExternalTab = true
		Glass.StyleTab(self, bridge.isChatTabSelected and bridge.isChatTabSelected(self) == true, false, true)
		stylingExternalTab = false
	end
end

local function onExternalChatTabSeparateFade(self)
	if settingTabAlpha or not Glass.IsTabStyleActive() then
		return
	end
	local bridge = ns.TabBridge
	if not (bridge and bridge.isChatTabManagedInSlot and bridge.isChatTabManagedInSlot(self)) then
		return
	end
	if bridge.isTabSuppressed and bridge.isTabSuppressed(self) then
		return
	end
	local targetAlpha = ns.Tabs and ns.Tabs.GetManagedTabAlpha and ns.Tabs.GetManagedTabAlpha(self)
	if targetAlpha == nil then
		return
	end
	self.glassAlpha = targetAlpha
	local curAlpha = self.GetAlpha and self:GetAlpha()
	if not curAlpha or (issecretvalue and issecretvalue(curAlpha)) or abs(curAlpha - targetAlpha) > 0.002 then
		settingTabAlpha = true
		self:SetAlpha(targetAlpha)
		settingTabAlpha = false
	end
end

local function ensureExternalChatTabHooks(tab)
	if not tab or hookedExternalTabs[tab] then
		return
	end
	hookedExternalTabs[tab] = true
	if tab.UpdateSelected then
		hooksecurefunc(tab, "UpdateSelected", onExternalChatTabUpdate)
	end
	if tab.UpdateStyle then
		hooksecurefunc(tab, "UpdateStyle", onExternalChatTabUpdate)
	end
	if tab.SeparateFade then
		hooksecurefunc(tab, "SeparateFade", onExternalChatTabSeparateFade)
	end
	local mt = getmetatable(tab)
	local hookFn = (mt and mt.__index and mt.__index.HookScript) or tab.HookScript
	if hookFn then
		pcall(hookFn, tab, "OnEnter", onExternalChatTabEnter)
		pcall(hookFn, tab, "OnLeave", onExternalChatTabLeave)
	end
end

--- Sync Glass tab styling onto an undocked oPanel-managed Blizzard chat tab (Combat Log / ChatFrame4).
--- @param tab Button The chat frame tab
--- @param isSelected boolean Whether the tab is active in its oPanel slot
--- @param isManagedSlot boolean Whether the frame is currently docked in a non-left oPanel slot
function Glass.SyncExternalChatTab(tab, isSelected, isManagedSlot)
	if not tab then
		return
	end
	if not isManagedSlot or not Glass.IsTabStyleActive() then
		Glass.ClearTabStyle(tab)
		return
	end
	ensureExternalChatTabHooks(tab)
	local bridge = ns.TabBridge
	if not (bridge and bridge.isTabSuppressed and bridge.isTabSuppressed(tab)) then
		local managedAlpha = ns.Tabs and ns.Tabs.GetManagedTabAlpha and ns.Tabs.GetManagedTabAlpha(tab)
		if managedAlpha ~= nil then
			tab.glassAlpha = managedAlpha
			settingTabAlpha = true
			tab:SetAlpha(managedAlpha)
			settingTabAlpha = false
		elseif not Glass.IsTabBarFadeEnabled() then
			tab.glassAlpha = 1
			settingTabAlpha = true
			tab:SetAlpha(1)
			settingTabAlpha = false
		end
	end
	stylingExternalTab = true
	Glass.StyleTab(tab, isSelected == true, tab._glassHover == true, true)
	stylingExternalTab = false
end

--- Dock and size Glass Forever inside oPanel's Left 1 slot.
--- @param panelFrame Frame The root oPanel frame
--- @param width number Target slot width in pixels
--- @param panelHeight number Current oPanel height in pixels
--- @param bottomOffset number Bottom inset above oPanel's bottom edge
--- @param expanded boolean Whether oPanel is currently expanded
function Glass.Apply(panelFrame, width, panelHeight, bottomOffset, expanded)
	if not Glass.IsDocked() or isEditModeActive() then
		return
	end
	local container = Glass.GetContainer()
	if not container or not panelFrame then
		return
	end

	panelRef = panelFrame
	lastWidth = width or 460
	lastBottomOffset = bottomOffset or 8
	lastExpanded = expanded and true or false

	local profile = getGlassProfile()
	if not origState and profile then
		origState = {
			frameWidth = profile.frameWidth,
			frameHeight = profile.frameHeight,
		}
	end

	ensureHooks(container)

	if hiddenByLeftMeter and canModifyFrame(container) and container:IsShown() then
		container:Hide()
	end

	anchorContainer(container)

	local leftInset, rightInset = computeGlassButtonInsets()
	local targetW = max(140, floor(lastWidth - leftInset - rightInset + 0.5))
	local safePanelH = panelHeight
	if not safePanelH or (issecretvalue and issecretvalue(safePanelH)) then
		safePanelH = (panelFrame.GetHeight and panelFrame:GetHeight()) or 180
	end
	local targetH = computeGlassHeight(safePanelH, lastBottomOffset, lastExpanded)

	syncGlassWidth(targetW)
	syncGlassHeight(targetH)
	Glass.ApplyEditBoxPosition(getDB().editBoxOnTop == true)

	isCurrentlyDocked = true
	suppressGlassMoverFrame(getGlassMover())
	suppressGlassMoverFrame(getGlassMoverDialog())
end

--- Fast-path height update called during oPanel expand/collapse slide animations and toggles.
--- @param panelHeight number Current interpolated or final oPanel height in pixels
--- @param isFinal boolean|nil True when animation finished or height changed instantaneously
function Glass.OnPanelHeightChanged(panelHeight, isFinal)
	if not isCurrentlyDocked or not Glass.IsDocked() or not panelHeight or isEditModeActive() then
		return
	end
	if issecretvalue and issecretvalue(panelHeight) then
		return
	end
	local targetH = computeGlassHeight(panelHeight, lastBottomOffset, lastExpanded)
	if not isFinal and lastAppliedH and abs(targetH - lastAppliedH) < 2 then
		return
	end
	syncGlassHeight(targetH)
end

--- Anchor ChatFrame1EditBox above GlassFrame when editBoxOnTop is enabled, or restore Glass's anchor.
--- @param onTop boolean True to place the edit box above GlassFrame
function Glass.ApplyEditBoxPosition(onTop)
	local editBox = _G.ChatFrame1EditBox
	local container = Glass.GetContainer()
	if not editBox or not container or not canModifyFrame(editBox) then
		return
	end

	local profile = getGlassProfile()
	if onTop then
		if not Glass.IsDocked() then
			return
		end
		editBox:ClearAllPoints()
		if ns.IsPanelOnTop and ns.IsPanelOnTop() then
			editBox:SetPoint("TOPLEFT", container, "BOTTOMLEFT", 8, -5)
		else
			editBox:SetPoint("BOTTOMLEFT", container, "TOPLEFT", 8, 5)
		end
		local targetW = max(100, floor((lastAppliedW or (profile and profile.frameWidth) or 450) - 16 + 0.5))
		editBox:SetWidth(targetW)
		appliedEditBoxOnTop = true
	elseif appliedEditBoxOnTop then
		appliedEditBoxOnTop = false
		local anchor = profile and profile.editBoxAnchor
		local yOfs = (anchor and anchor.yOfs) or -5
		editBox:ClearAllPoints()
		if anchor and anchor.position == "ABOVE" then
			editBox:SetPoint("BOTTOMLEFT", container, "TOPLEFT", 8, yOfs)
		else
			editBox:SetPoint("TOPLEFT", container, "BOTTOMLEFT", 8, yOfs)
		end
		local restoreW = max(100, floor(((profile and profile.frameWidth) or 450) - 16 + 0.5))
		editBox:SetWidth(restoreW)
	end
end

--- Show or hide GlassFrame when a Damage Meter is selected in the Left 1 slot.
--- @param visible boolean True to show GlassFrame, false to hide it
function Glass.SetVisible(visible)
	hiddenByLeftMeter = (visible == false)
	local container = Glass.GetContainer()
	if not container or not canModifyFrame(container) then
		return
	end
	if visible then
		container:Show()
	else
		container:Hide()
	end
end

local function onPostLoginSync()
	if applyCallback then
		applyCallback()
	end
end

--- Schedule a one-shot resync after Glass Forever's 1-second post-login window restore timers.
function Glass.SchedulePostLoginSync()
	if postLoginScheduled or not Glass.IsAddonPresent() then
		return
	end
	postLoginScheduled = true
	if C_Timer and C_Timer.After then
		C_Timer.After(1.15, onPostLoginSync)
	end
end

--- Restore Glass Forever to its own mover frame and original saved dimensions.
function Glass.Restore()
	if not isCurrentlyDocked then
		return
	end
	isCurrentlyDocked = false
	hiddenByLeftMeter = false
	restoring = true

	local container = Glass.GetContainer()
	if container and canModifyFrame(container) then
		container:Show()
		local mover = getGlassMover()
		if mover then
			container:ClearAllPoints()
			container:SetPoint("TOPLEFT", mover)
		end
	end

	local glass = getGlassAddon()
	local profile = getGlassProfile()
	if origState and profile then
		if origState.frameWidth ~= nil then
			profile.frameWidth = origState.frameWidth
			dispatchGlassConfig(glass, "frameWidth")
		end
		if origState.frameHeight ~= nil then
			profile.frameHeight = origState.frameHeight
			dispatchGlassConfig(glass, "frameHeight")
		end
	end

	Glass.ApplyEditBoxPosition(false)

	for tab in pairs(tabVisuals) do
		Glass.ClearTabStyle(tab)
	end

	origState = nil
	lastAppliedW = nil
	lastAppliedH = nil
	restoring = false
	if tabStyleCallback then
		tabStyleCallback()
	end
end

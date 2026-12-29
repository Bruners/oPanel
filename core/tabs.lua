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
-- Fane chat tab styling (adapted from https://github.com/haste/Fane)
local _, ns = ...
local DM = ns.DM

local max = math.max
local min = math.min
local floor = math.floor
local abs = math.abs
local GetTime = GetTime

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

local function getDB()
	return ns.db or ns.DEFAULTS
end

local function getStyleVal(key)
	if ns.GetStyleValue then
		return ns.GetStyleValue(key)
	end
	return getDB()[key]
end

local Tabs = {}
ns.Tabs = Tabs

local tabHooksInstalled = false
local wasFaneEnabled = false
local settingTabAlpha = false
local isUpdatingDockTabs = false
local isAligningDockTabs = false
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
local tabFadeTargetAlpha = newWeakKeyTable()
local freeTabFadeStates = newWeakKeyTable()
local frameToTab = newWeakKeyTable()
local tabToFrame = newWeakKeyTable()
local tabFlashFrames = newWeakKeyTable()

local NON_LEFT_FADE_SLOTS = { "left2", "center", "right2", "right" }
local slotFadeStates = {
	left = { alpha = 1, wasOver = false, leftAt = nil, initialized = false },
	left2 = { alpha = 1, wasOver = false, leftAt = nil, initialized = false },
	center = { alpha = 1, wasOver = false, leftAt = nil, initialized = false },
	right2 = { alpha = 1, wasOver = false, leftAt = nil, initialized = false },
	right = { alpha = 1, wasOver = false, leftAt = nil, initialized = false },
}
local fadeTabsScratch = {}
local fadeSeenScratch = {}
local fadeDriver = nil
local activeFadeMode = nil
local fadePollElapsed = 0
local fadeIdleInterval = 0.08
local fadeAnimating = false
local leftDockWasShown = false
local dockUpdatePending = false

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

local RESTORE_TAB_ACTIVE_KEYS = {
	"ActiveLeft", "ActiveMiddle", "ActiveRight",
	"leftSelectedTexture", "middleSelectedTexture", "rightSelectedTexture",
}

local HIGHLIGHT_TAB_TEX_KEYS = {
	"HighlightLeft", "HighlightMiddle", "HighlightRight",
	"leftHighlightTexture", "middleHighlightTexture", "rightHighlightTexture",
}

local function isFaneEnabled()
	return getDB().enableFaneTabs == true
end
Tabs.IsFaneEnabled = isFaneEnabled

local function getTabForFrame(cf)
	if not cf then
		return nil
	end
	local cached = frameToTab[cf]
	if cached ~= nil then
		return cached or nil
	end
	local name = cf.GetName and cf:GetName()
	if not name then
		return nil
	end
	local tab = _G[name .. "Tab"]
	if tab then
		frameToTab[cf] = tab
		tabToFrame[tab] = cf
	end
	return tab
end

local function getFrameForTab(tab)
	if not tab then
		return nil
	end
	local direct = tab.chatFrame
	if direct then
		tabToFrame[tab] = direct
		frameToTab[direct] = tab
		return direct
	end
	local cached = tabToFrame[tab]
	if cached ~= nil then
		return cached or nil
	end
	local id = tab.GetID and tab:GetID()
	local cf = id and _G["ChatFrame" .. id]
	if cf then
		tabToFrame[tab] = cf
		frameToTab[cf] = tab
		return cf
	end
	return nil
end

local chatTabsScratch = {}
local chatTabsSeen = {}

local function getAllChatTabs()
	wipeTable(chatTabsScratch)
	wipeTable(chatTabsSeen)
	local bridge = ns.TabBridge
	local frames = bridge and bridge.getChatFrames and bridge.getChatFrames()
	if not frames then
		return chatTabsScratch
	end
	for _, cf in ipairs(frames) do
		local tab = getTabForFrame(cf)
		if tab and not chatTabsSeen[tab] then
			chatTabsSeen[tab] = true
			chatTabsScratch[#chatTabsScratch + 1] = tab
		end
	end
	return chatTabsScratch
end
Tabs.GetAllChatTabs = getAllChatTabs

local function isMeterTab(tab)
	if not (tab and DM) then
		return nil
	end
	if tab == DM.GetTab(1) then
		return 1
	end
	if tab == DM.GetTab(2) then
		return 2
	end
	return nil
end

local function isTabSuppressedByBridge(tab)
	local bridge = ns.TabBridge
	return bridge ~= nil and bridge.isTabSuppressed ~= nil and bridge.isTabSuppressed(tab) == true
end

local function isGlassAddonPresent()
	return ns.Glass ~= nil and ns.Glass.IsAddonPresent ~= nil and ns.Glass.IsAddonPresent() == true
end

local function isGlassManagedTab(tab)
	if not tab or not isGlassAddonPresent() or isMeterTab(tab) then
		return false
	end
	return getFrameForTab(tab) ~= nil
end

local function isTabSelected(tab)
	local bridge = ns.TabBridge
	local meterCh = isMeterTab(tab)
	if meterCh then
		if bridge and bridge.isDamageMeterSelected then
			return bridge.isDamageMeterSelected(meterCh)
		end
		return false
	end

	local cf = getFrameForTab(tab)
	if not cf then
		return false
	end
	if cf.isDocked and bridge and bridge.isLeftDamageMeterActive and bridge.isLeftDamageMeterActive() then
		return false
	end
	if bridge and bridge.isFrameInSharedSlot and bridge.getSlotSelected then
		local shared, slot = bridge.isFrameInSharedSlot(cf)
		if shared and slot then
			return cf == bridge.getSlotSelected(slot)
		end
		if not shared and slot then
			if bridge.isFrameSoloHidden and bridge.isFrameSoloHidden(cf) then
				return false
			end
			return true
		end
	end
	if cf.isDocked and GENERAL_CHAT_DOCK and FCFDock_GetSelectedWindow then
		return cf == FCFDock_GetSelectedWindow(GENERAL_CHAT_DOCK)
	end
	if SELECTED_CHAT_FRAME then
		return cf == SELECTED_CHAT_FRAME
	end
	return false
end

local function isTabAlerting(tab)
	if isMeterTab(tab) then
		return false
	end
	if ChatFrameUtil and ChatFrameUtil.IsTabAlerting and ChatFrameUtil.IsTabAlerting(tab) then
		return true
	end
	local flash = tab.flash
	if flash == nil then
		flash = tabFlashFrames[tab]
		if flash == nil then
			local id = tab.GetID and tab:GetID()
			flash = (id and _G["ChatFrame" .. id .. "TabFlash"]) or false
			tabFlashFrames[tab] = flash
		end
	end
	if flash and (flash:IsShown() or (flash.FlashAnim and flash.FlashAnim.IsPlaying and flash.FlashAnim:IsPlaying())) then
		return true
	end
	if tab.alerting == true then
		return true
	end
	if tab.glow and (tab.glow:IsShown() or (tab.glow.FlashAnim and tab.glow.FlashAnim.IsPlaying and tab.glow.FlashAnim:IsPlaying())) then
		return true
	end
	return false
end

local function safeIsMouseOver(region, top, bottom, left, right)
	if not (region and region.IsMouseOver) then
		return false
	end
	local over = region:IsMouseOver(top or 0, bottom or 0, left or 0, right or 0)
	if issecretvalue and issecretvalue(over) then
		return false
	end
	return over == true
end

local function isGlassFadeActive()
	return ns.Glass ~= nil and ns.Glass.IsTabBarFadeEnabled ~= nil and ns.Glass.IsTabBarFadeEnabled() == true
end

local function isFaneFadeActive()
	local glassActive = ns.Glass ~= nil and ns.Glass.IsTabStyleActive ~= nil and ns.Glass.IsTabStyleActive() == true
	return (not glassActive) and isFaneEnabled() and getDB().tabFadeEnabled == true
end

local function getActiveFadeMode()
	if isGlassFadeActive() then
		return "glass"
	end
	if isFaneFadeActive() then
		return "fane"
	end
	return nil
end

--- Return the fade controller's current target alpha for a tab, or nil when tab fading is inactive.
--- @param tab Button The tab frame to query
--- @return number|nil alpha Target alpha in [0, 1], or nil if unmanaged
function Tabs.GetManagedTabAlpha(tab)
	if not tab or not getActiveFadeMode() then
		return nil
	end
	return tabFadeTargetAlpha[tab]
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
			fstring:SetWidth(max(1, tabWidth - (hasConvIcon and 22 or 4)))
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

local function updateTabFS(tab, inc, flags, r, g, b, skipLayout)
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
	local targetSize = inc and (size + 1) or size
	local targetFlags = flags or ""
	if font then
		local appliedFont = font
		if fstring._opanelFontPath ~= font or fstring._opanelFontSize ~= targetSize or fstring._opanelFontFlags ~= targetFlags then
			local applied = fstring:SetFont(font, targetSize, targetFlags)
			if applied == false and fallbackFont and font ~= fallbackFont then
				fstring:SetFont(fallbackFont, targetSize, targetFlags)
				appliedFont = fallbackFont
			end
			fstring._opanelFontPath = appliedFont
			fstring._opanelFontSize = targetSize
			fstring._opanelFontFlags = targetFlags
		end
	end

	if not skipLayout then
		applyTabTextLayout(tab, fstring)
	end

	if r then
		fstring:SetTextColor(r, g, b)
	end
end

local tabTextureCache = newWeakKeyTable()
local tabTexturesSeen = {}

local function getTabTextures(tab, keys)
	local byKey = tabTextureCache[tab]
	if byKey then
		local cached = byKey[keys]
		if cached then
			return cached
		end
	else
		byKey = {}
		tabTextureCache[tab] = byKey
	end

	local list = {}
	wipeTable(tabTexturesSeen)
	local tabName = tab.GetName and tab:GetName()
	for _, key in ipairs(keys) do
		local tex = tab[key]
		if tex and not tabTexturesSeen[tex] then
			tabTexturesSeen[tex] = true
			list[#list + 1] = tex
		end
		if tabName then
			local globalTex = _G[tabName .. key]
			if globalTex and not tabTexturesSeen[globalTex] then
				tabTexturesSeen[globalTex] = true
				list[#list + 1] = globalTex
			end
		end
	end
	byKey[keys] = list
	return list
end

local function applyTabTextColor(tab, skipLayout)
	if isGlassManagedTab(tab) then
		return
	end
	local alert = isTabAlerting(tab)
	local r, g, b
	if isTabSelected(tab) then
		r, g, b = ns.ParseHexRGB(getStyleVal("tabActiveColor"), ns.DEFAULTS.tabActiveColor)
		updateTabFS(tab, alert, nil, r, g, b, skipLayout)
	elseif alert then
		r, g, b = ns.ParseHexRGB(getStyleVal("tabAlertColor"), ns.DEFAULTS.tabAlertColor)
		updateTabFS(tab, true, nil, r, g, b, skipLayout)
	else
		r, g, b = ns.ParseHexRGB(getStyleVal("tabInactiveColor"), ns.DEFAULTS.tabInactiveColor)
		updateTabFS(tab, false, nil, r, g, b, skipLayout)
	end
end
Tabs.ApplyTabTextColor = applyTabTextColor

local function onTabEnter(self)
	if not isFaneEnabled() or isGlassManagedTab(self) then
		return
	end
	local r, g, b = ns.ParseHexRGB(getStyleVal("tabHoverColor"), ns.DEFAULTS.tabHoverColor)
	updateTabFS(self, isTabAlerting(self), "OUTLINE", r, g, b, true)
end

local function onTabLeave(self)
	if not isFaneEnabled() or isGlassManagedTab(self) then
		return
	end
	applyTabTextColor(self, true)
end

local function onTabTexShow(self)
	if isFaneEnabled() and not isGlassManagedTab(self.GetParent and self:GetParent()) then
		self:Hide()
		if self.SetAlpha then
			self:SetAlpha(0)
		end
	end
end

local function onTabTexSetShown(self, shown)
	if shown and isFaneEnabled() and not isGlassManagedTab(self.GetParent and self:GetParent()) then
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
	if not tab or isTabSuppressedByBridge(tab) or isGlassManagedTab(tab) then
		return
	end
	if UIFrameFadeRemoveFrame then
		UIFrameFadeRemoveFrame(tab)
	end
	local desired = 1
	if isFaneFadeActive() then
		if isTabAlerting(tab) then
			desired = 1
			tabFadeTargetAlpha[tab] = 1
		else
			desired = tabFadeTargetAlpha[tab]
			if desired == nil then
				desired = 1
			end
		end
	end
	settingTabAlpha = true
	tab:SetAlpha(desired)
	settingTabAlpha = false
end

local function onTabSetAlpha(self, alpha)
	if not isFaneEnabled() or settingTabAlpha or isTabSuppressedByBridge(self) or isGlassManagedTab(self) then
		return
	end
	if isFaneFadeActive() then
		local desired = isTabAlerting(self) and 1 or tabFadeTargetAlpha[self]
		if desired == nil then
			desired = 1
		end
		if alpha == nil or (issecretvalue and issecretvalue(alpha)) or abs(alpha - desired) > 0.005 then
			keepTabVisible(self)
		end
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
		local onTop = ns.IsPanelOnTop and ns.IsPanelOnTop() == true
		if mask._opShape ~= shape or mask._opW ~= w or mask._opH ~= h or mask._opOnTop ~= onTop then
			mask._opShape = shape
			mask._opW = w
			mask._opH = h
			mask._opOnTop = onTop
			local padX = max(3, floor(w * 0.12 + 0.5))
			local padY = max(2, floor(h * 0.14 + 0.5))

			mask:ClearAllPoints()
			if shape == "rounded_top" then
				local extend = padY + max(8, floor(h * 0.5))
				if onTop then
					mask:SetPoint("TOPLEFT", tabBg, "TOPLEFT", -padX, extend)
					mask:SetPoint("BOTTOMRIGHT", tabBg, "BOTTOMRIGHT", padX, -padY)
				else
					mask:SetPoint("TOPLEFT", tabBg, "TOPLEFT", -padX, padY)
					mask:SetPoint("BOTTOMRIGHT", tabBg, "BOTTOMRIGHT", padX, -extend)
				end
			else
				mask:SetPoint("TOPLEFT", tabBg, "TOPLEFT", -padX, padY)
				mask:SetPoint("BOTTOMRIGHT", tabBg, "BOTTOMRIGHT", padX, -padY)
			end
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
	if isGlassManagedTab(tab) then
		if tabCustomBgs[tab] then
			tabCustomBgs[tab]:Hide()
		end
		return
	end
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
		local effectiveW = max(16, (tab:GetWidth() or 60) - 4 + widthOffset)
		local effectiveH = max(12, (tab:GetHeight() or 28) - 8)
		applyTabBackgroundMask(tab, tabBg, getStyleVal("tabBgShape") or "square", effectiveW, effectiveH)
		tabBg:Show()
	elseif tabCustomBgs[tab] then
		tabCustomBgs[tab]:Hide()
	end
end

local function faneifyTab(tab, forceFull)
	if not tab or isGlassManagedTab(tab) then
		return
	end

	if not forceFull and styledTabs[tab] then
		applyTabTextColor(tab, true)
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

	if not isTabSuppressedByBridge(tab) then
		keepTabVisible(tab)
	end
	if tab:GetID() == 2 and CombatLogQuickButtonFrame_Custom then
		CombatLogQuickButtonFrame_Custom:SetAlpha(0.4)
	end

	applyTabBackground(tab)
	applyTabTextColor(tab)
end

local function onDamageMeterTabClick(self)
	local bridge = ns.TabBridge
	if bridge and bridge.onDamageMeterTabClick then
		local ch = (self and self.dmChannel) or isMeterTab(self) or 1
		bridge.onDamageMeterTabClick(ch)
	end
end

local function onDamageMeterTabEnter(self)
	self._glassHover = true
	if ns.Glass and ns.Glass.IsTabStyleActive and ns.Glass.IsTabStyleActive() then
		local ch = (self and self.dmChannel) or isMeterTab(self) or 1
		Tabs.StyleDamageMeterTab(ch)
	elseif isFaneEnabled() then
		onTabEnter(self)
	else
		self:SetAlpha(1)
		if self.Left == nil and self.Text then
			self.Text:SetTextColor(1, 1, 1)
		end
	end
end

local function onDamageMeterTabLeave(self)
	self._glassHover = false
	if ns.Glass and ns.Glass.IsTabStyleActive and ns.Glass.IsTabStyleActive() then
		local ch = (self and self.dmChannel) or isMeterTab(self) or 1
		Tabs.StyleDamageMeterTab(ch)
	elseif isFaneEnabled() then
		onTabLeave(self)
	else
		local ch = (self and self.dmChannel) or isMeterTab(self) or 1
		Tabs.StyleDamageMeterTab(ch)
	end
end

local function hideDamageMeterCustomBg(tab)
	if tabCustomBgs[tab] then
		tabCustomBgs[tab]:Hide()
	end
end

function Tabs.EnsureDamageMeterTab(channelIdx)
	return DM and DM.EnsureTab(onDamageMeterTabClick, onDamageMeterTabEnter, onDamageMeterTabLeave, channelIdx)
end

function Tabs.PositionLeftDamageMeterTab(channelIdx)
	if not DM then
		return
	end
	if channelIdx == nil then
		DM.PositionLeftTab(getTabForFrame, 1)
		DM.PositionLeftTab(getTabForFrame, 2)
		return
	end
	DM.PositionLeftTab(getTabForFrame, channelIdx)
end

function Tabs.StyleDamageMeterTab(channelIdx)
	if not DM then
		return
	end
	if channelIdx == nil then
		DM.StyleTab(isFaneEnabled, isTabSelected, applyTabTextColor, applyTabTextLayout, applyTabBackground, hideDamageMeterCustomBg, 1)
		DM.StyleTab(isFaneEnabled, isTabSelected, applyTabTextColor, applyTabTextLayout, applyTabBackground, hideDamageMeterCustomBg, 2)
		return
	end
	DM.StyleTab(isFaneEnabled, isTabSelected, applyTabTextColor, applyTabTextLayout, applyTabBackground, hideDamageMeterCustomBg, channelIdx)
end

function Tabs.RefreshSlotTabsAppearance(frames, active)
	for i = 1, #frames do
		local f = frames[i]
		local ch = DM and DM.GetChannelForWindow and DM.GetChannelForWindow(f)
		if ch then
			Tabs.StyleDamageMeterTab(ch)
		else
			local t = getTabForFrame(f)
			if t then
				if ns.Glass and ns.Glass.IsTabStyleActive and ns.Glass.IsTabStyleActive() then
					ns.Glass.SyncExternalChatTab(t, f == active, true)
				elseif isFaneEnabled() then
					applyTabBackground(t)
					applyTabTextColor(t)
				elseif FCFTab_UpdateColors then
					FCFTab_UpdateColors(t, f == active)
				end
			end
		end
	end
end

local function restoreTab(tab)
	if tabCustomBgs[tab] then
		tabCustomBgs[tab]:Hide()
	end

	local selected = isTabSelected(tab)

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

	for _, tex in ipairs(getTabTextures(tab, RESTORE_TAB_ACTIVE_KEYS)) do
		if tex.SetShown then
			tex:SetShown(selected)
		elseif selected and tex.Show then
			tex:Show()
		elseif not selected and tex.Hide then
			tex:Hide()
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
	if fstring then
		fstring._opanelFontPath = nil
		fstring._opanelFontSize = nil
		fstring._opanelFontFlags = nil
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
		FCFTab_UpdateColors(tab, selected)
	end

	local cf = getFrameForTab(tab)
	if cf and FCFTab_UpdateAlpha then
		FCFTab_UpdateAlpha(cf)
	end
end

local function alignDockedTabsBody(primaryTab, primaryHeight)
	local dockedFrames = (FCFDock_GetChatFrames and FCFDock_GetChatFrames(GENERAL_CHAT_DOCK)) or GENERAL_CHAT_DOCK.DOCKED_CHAT_FRAMES or {}
	local scrollFrame = GENERAL_CHAT_DOCK.scrollFrame
	local scrollChild = nil
	if scrollFrame then
		if not origDockScrollHeight and scrollFrame.GetHeight then
			origDockScrollHeight = scrollFrame:GetHeight()
		end

		if scrollFrame.GetHeight and scrollFrame.SetHeight and abs((scrollFrame:GetHeight() or 0) - primaryHeight) > 0.25 then
			scrollFrame:SetHeight(primaryHeight)
		end

		-- Update BOTTOMRIGHT Y in-place without ClearAllPoints so Blizzard's LEFT anchor stays intact.
		if scrollFrame.GetNumPoints and scrollFrame.GetPoint and scrollFrame.SetPoint then
			local numPoints = scrollFrame:GetNumPoints() or 0
			for i = 1, numPoints do
				local p, relTo, rp, x, y = scrollFrame:GetPoint(i)
				if p == "BOTTOMRIGHT" then
					if not (issecretvalue and (issecretvalue(x) or issecretvalue(y))) and abs(y or 0) > 0.25 then
						scrollFrame:SetPoint("BOTTOMRIGHT", relTo or GENERAL_CHAT_DOCK, rp or "BOTTOMRIGHT", x or 0, 0)
					end
					break
				end
			end
		end

		scrollChild = (scrollFrame.GetScrollChild and scrollFrame:GetScrollChild()) or scrollFrame.child
		if scrollChild and scrollChild.GetHeight and scrollChild.SetHeight and abs((scrollChild:GetHeight() or 0) - primaryHeight) > 0.25 then
			scrollChild:SetHeight(primaryHeight)
		end
		if scrollFrame.UpdateScrollChildRect then
			scrollFrame:UpdateScrollChildRect()
		end
	end

	local firstDynDone = false
	for _, cf in ipairs(dockedFrames) do
		local t = getTabForFrame(cf)
		if t and t.IsShown and t:IsShown() then
			if t ~= primaryTab and t.GetHeight and t.SetHeight and abs((t:GetHeight() or 0) - primaryHeight) > 0.25 then
				t:SetHeight(primaryHeight)
			end
			if not cf.isStaticDocked and not firstDynDone and scrollChild then
				firstDynDone = true
				t:SetPoint("LEFT", scrollChild, "LEFT", 0, 0)
			end
		end
	end
end

local function alignDockedTabs()
	if not isFaneEnabled() or not GENERAL_CHAT_DOCK or InCombatLockdown() or isAligningDockTabs or isGlassAddonPresent() then
		return
	end

	local primaryTab = (GENERAL_CHAT_DOCK.primary and getTabForFrame(GENERAL_CHAT_DOCK.primary)) or ChatFrame1Tab
	local primaryHeight = primaryTab and primaryTab.GetHeight and primaryTab:GetHeight()
	if not primaryHeight or primaryHeight <= 0 then
		return
	end

	isAligningDockTabs = true
	local ok, err = pcall(alignDockedTabsBody, primaryTab, primaryHeight)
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
		local scrollChild = (scrollFrame.GetScrollChild and scrollFrame:GetScrollChild()) or scrollFrame.child
		if scrollChild and scrollChild.SetHeight then
			scrollChild:SetHeight(26)
		end
	end
	if scrollFrame.UpdateScrollChildRect then
		scrollFrame:UpdateScrollChildRect()
	end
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

	if type(FCF_SelectDockFrame) == "function" then
		hooksecurefunc("FCF_SelectDockFrame", function()
			if isFaneEnabled() and not (ns.Glass and ns.Glass.IsTabStyleActive and ns.Glass.IsTabStyleActive()) then
				for _, t in ipairs(getAllChatTabs()) do
					if not isGlassManagedTab(t) then
						applyTabTextColor(t, true)
					end
				end
			end
			Tabs.StyleDamageMeterTab()
		end)
	end

	if type(FCFDock_UpdateTabs) == "function" then
		local function flushDockTabsUpdate()
			dockUpdatePending = false
			if isUpdatingDockTabs then
				return
			end
			if isFaneEnabled() then
				alignDockedTabs()
				for _, t in ipairs(getAllChatTabs()) do
					if not isGlassManagedTab(t) then
						local fs = getTabFontString(t)
						if fs then
							applyTabTextLayout(t, fs)
						end
						applyTabBackground(t)
					end
				end
			end
			if DM then
				for idx = 1, 2 do
					if DM.GetManagedSlot(idx) == "left" then
						Tabs.PositionLeftDamageMeterTab(idx)
						Tabs.StyleDamageMeterTab(idx)
					end
				end
			end
		end

		hooksecurefunc("FCFDock_UpdateTabs", function()
			if isUpdatingDockTabs then
				return
			end
			if C_Timer and C_Timer.After then
				if not dockUpdatePending then
					dockUpdatePending = true
					C_Timer.After(0, flushDockTabsUpdate)
				end
			else
				flushDockTabsUpdate()
			end
		end)
	end

	if type(FCF_StartAlertFlash) == "function" then
		hooksecurefunc("FCF_StartAlertFlash", function(frame)
			if isFaneEnabled() and frame then
				local tab = getTabForFrame(frame)
				if tab and not isGlassManagedTab(tab) then
					faneifyTab(tab)
					local r, g, b = ns.ParseHexRGB(getStyleVal("tabAlertColor"), ns.DEFAULTS.tabAlertColor)
					updateTabFS(tab, true, nil, r, g, b)
					if isFaneFadeActive() then
						tabFadeTargetAlpha[tab] = 1
					end
					keepTabVisible(tab)
				end
			end
		end)
	end

	if type(FCF_FlashTab) == "function" then
		hooksecurefunc("FCF_FlashTab", function(frame)
			if isFaneEnabled() and frame then
				local tab = getTabForFrame(frame)
				if tab and not isGlassManagedTab(tab) then
					faneifyTab(tab)
					local r, g, b = ns.ParseHexRGB(getStyleVal("tabAlertColor"), ns.DEFAULTS.tabAlertColor)
					updateTabFS(tab, true, nil, r, g, b)
					if isFaneFadeActive() then
						tabFadeTargetAlpha[tab] = 1
					end
					keepTabVisible(tab)
				end
			end
		end)
	end

	if type(FCF_StopAlertFlash) == "function" then
		hooksecurefunc("FCF_StopAlertFlash", function(frame)
			if isFaneEnabled() and frame then
				local tab = getTabForFrame(frame)
				if tab and not isGlassManagedTab(tab) then
					faneifyTab(tab)
					applyTabTextColor(tab)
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
	local glassPresent = isGlassAddonPresent()
	if GENERAL_CHAT_DOCK and FCFDock_UpdateTabs and not isUpdatingDockTabs and not inCombat and not glassPresent then
		isUpdatingDockTabs = true
		FCFDock_UpdateTabs(GENERAL_CHAT_DOCK, true)
		isUpdatingDockTabs = false
	end

	if applyLayoutAfter then
		alignDockedTabs()
	end

	for _, tab in ipairs(getAllChatTabs()) do
		if not isGlassManagedTab(tab) then
			local cf = getFrameForTab(tab)
			if PanelTemplates_TabResize and (not cf or not cf.isDocked or inCombat) then
				local hasSecretName = cf and cf.chatTarget and (cf.chatType == "WHISPER" or cf.chatType == "BN_WHISPER")
				if not hasSecretName and not (cf and type(FCF_HasSecretName) == "function" and FCF_HasSecretName(cf)) then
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

	Tabs.StyleDamageMeterTab()
	if not inCombat then
		local bridge = ns.TabBridge
		if bridge and bridge.positionAllSlotTabs then
			bridge.positionAllSlotTabs()
		elseif DM then
			for idx = 1, 2 do
				local dmSlot = DM.GetManagedSlot(idx)
				if dmSlot == "left" then
					Tabs.PositionLeftDamageMeterTab(idx)
				elseif dmSlot and bridge and bridge.positionSlotTabs then
					bridge.positionSlotTabs(dmSlot)
				end
			end
		end
	end
end

local function resetFadeStates()
	for _, state in pairs(slotFadeStates) do
		state.alpha = 1
		state.wasOver = false
		state.leftAt = nil
		state.initialized = false
	end
	wipeTable(freeTabFadeStates)
	wipeTable(tabFadeTargetAlpha)
	fadePollElapsed = 0
	fadeAnimating = false
	leftDockWasShown = false
end

local function stepFadeState(state, over, now, elapsed, minAlpha, holdTime, fadeInDur, fadeOutDur, initHidden)
	if not state.initialized then
		state.initialized = true
		if over then
			state.alpha = 1
			state.wasOver = true
			state.leftAt = nil
		elseif initHidden then
			state.alpha = minAlpha
			state.wasOver = false
			state.leftAt = nil
		else
			state.alpha = 1
			state.wasOver = false
			state.leftAt = now
		end
		return false
	end

	local animating = false
	if over then
		state.leftAt = nil
		state.wasOver = true
		if state.alpha < 1 then
			if fadeInDur > 0 then
				state.alpha = state.alpha + elapsed / fadeInDur
				if state.alpha >= 1 then
					state.alpha = 1
				else
					animating = true
				end
			else
				state.alpha = 1
			end
		end
	else
		if state.wasOver then
			state.wasOver = false
			state.leftAt = now
		end
		if state.alpha < minAlpha then
			state.alpha = minAlpha
		elseif state.alpha > minAlpha then
			state.leftAt = state.leftAt or now
			local waited = now - state.leftAt - holdTime
			if waited >= 0 then
				if fadeOutDur > 0 then
					local fadeStep = waited < elapsed and waited or elapsed
					if fadeStep <= 0 then
						fadeStep = elapsed
					end
					state.alpha = state.alpha - fadeStep / fadeOutDur
					if state.alpha <= minAlpha then
						state.alpha = minAlpha
					else
						animating = true
					end
				else
					state.alpha = minAlpha
				end
			end
		end
	end
	return animating
end

local function applyAlphaToTab(tab, alpha, isGlassMode)
	if not tab or isTabSuppressedByBridge(tab) then
		return
	end
	local target = isTabAlerting(tab) and 1 or alpha
	tabFadeTargetAlpha[tab] = target
	local curAlpha = tab.GetAlpha and tab:GetAlpha()
	local needsSet = (not curAlpha or (issecretvalue and issecretvalue(curAlpha))) or abs(curAlpha - target) > 0.002
	if isGlassMode and isGlassManagedTab(tab) then
		tab.glassAlpha = target
		if needsSet then
			tab:SetAlpha(target)
		end
		return
	end
	if (needsSet or tab.fadeInfo ~= nil) and UIFrameFadeRemoveFrame and not isMeterTab(tab) then
		UIFrameFadeRemoveFrame(tab)
	end
	if needsSet then
		settingTabAlpha = true
		tab:SetAlpha(target)
		settingTabAlpha = false
	end
end

local function isTabHovered(tab)
	return tab ~= nil and tab.IsVisible and tab:IsVisible() and safeIsMouseOver(tab, 2, -2, 0, 0)
end

local function runFadeTick(elapsed)
	local mode = getActiveFadeMode()
	if not mode then
		if fadeDriver then
			fadeDriver:SetScript("OnUpdate", nil)
		end
		activeFadeMode = nil
		resetFadeStates()
		return
	end

	local bridge = ns.TabBridge
	if not bridge then
		return
	end

	local isGlassMode = (mode == "glass")
	local now = GetTime()
	local db = getDB()
	local glassHoldTime, glassFadeInDur, glassFadeOutDur, showOnMouseOver = 0, 0.25, 0.6, true
	if isGlassMode and ns.Glass and ns.Glass.GetTabFadeSettings then
		glassHoldTime, glassFadeInDur, glassFadeOutDur, showOnMouseOver = ns.Glass.GetTabFadeSettings()
	end

	local anyAnimating = false
	local totalManagedTabs = 0
	local onTop = ns.IsPanelOnTop and ns.IsPanelOnTop() == true
	local hoverTop = onTop and 0 or 12
	local hoverBottom = onTop and 12 or 0
	local left2Grouped = bridge.isGroupedSoloSlot ~= nil and bridge.isGroupedSoloSlot("left2") == true
	local right2Grouped = bridge.isGroupedSoloSlot ~= nil and bridge.isGroupedSoloSlot("right2") == true
	local dock = _G.GeneralDockManager

	-- Left slot group
	wipeTable(fadeTabsScratch)
	wipeTable(fadeSeenScratch)
	local leftCount = 0
	local leftTabHovered = false
	local leftFrameHovered = false

	if not isGlassMode and dock then
		local docked = (FCFDock_GetChatFrames and FCFDock_GetChatFrames(dock)) or dock.DOCKED_CHAT_FRAMES or {}
		for i = 1, #docked do
			local t = getTabForFrame(docked[i])
			if t and not fadeSeenScratch[t] and not isTabSuppressedByBridge(t) then
				fadeSeenScratch[t] = true
				leftCount = leftCount + 1
				fadeTabsScratch[leftCount] = t
				if isTabHovered(t) then
					leftTabHovered = true
				end
			end
		end
	end

	if DM then
		for idx = 1, 2 do
			if DM.GetManagedSlot(idx) == "left" then
				local mt = DM.GetTab and DM.GetTab(idx)
				if mt and not fadeSeenScratch[mt] and not isTabSuppressedByBridge(mt) then
					fadeSeenScratch[mt] = true
					leftCount = leftCount + 1
					fadeTabsScratch[leftCount] = mt
					if isTabHovered(mt) then
						leftTabHovered = true
					end
				end
			end
		end
	end

	if left2Grouped and bridge.getSlotFrames and bridge.getTabForSlotFrame then
		local l2Frames = bridge.getSlotFrames("left2")
		if l2Frames then
			for i = 1, #l2Frames do
				local f = l2Frames[i]
				if f and f.IsVisible and f:IsVisible() and safeIsMouseOver(f, hoverTop, hoverBottom, 0, 0) then
					leftFrameHovered = true
				end
				local t = bridge.getTabForSlotFrame(f)
				if t and not fadeSeenScratch[t] and not isTabSuppressedByBridge(t) then
					fadeSeenScratch[t] = true
					leftCount = leftCount + 1
					fadeTabsScratch[leftCount] = t
					if isTabHovered(t) then
						leftTabHovered = true
					end
				end
			end
		end
	end

	if leftCount > 0 then
		totalManagedTabs = totalManagedTabs + leftCount
		local leftActive = bridge.isLeftDamageMeterActive and bridge.isLeftDamageMeterActive() == true
		local dockHovered = (dock ~= nil and dock.IsVisible and dock:IsVisible() and safeIsMouseOver(dock, 0, 0, 0, 0))
		local leftOver = leftTabHovered or leftFrameHovered or dockHovered

		if isGlassMode then
			local leftHold = showOnMouseOver and glassHoldTime or 0
			if not leftActive then
				local container = ns.Glass and ns.Glass.GetContainer and ns.Glass.GetContainer()
				local containerOver = container ~= nil and (
					(container.state and container.state.mouseOver == true)
					or (container.IsVisible and container:IsVisible() and safeIsMouseOver(container, hoverTop, hoverBottom, 0, 0))
				)
				local dockShown = dock ~= nil and dock.IsShown and dock:IsShown() == true
				local dockFadingOut = dock ~= nil and dock.hideAg ~= nil and dock.hideAg.IsPlaying and dock.hideAg:IsPlaying() == true
				if leftOver and dock and (not dockShown or dockFadingOut) then
					pcall(dock.Show, dock)
					dockShown = true
					dockFadingOut = false
				end
				leftOver = leftOver or containerOver or (dockShown and not dockFadingOut)
				leftDockWasShown = false
			else
				if bridge.getDamageMeterWindow then
					for idx = 1, 2 do
						if DM and DM.GetManagedSlot(idx) == "left" and bridge.isDamageMeterSelected and bridge.isDamageMeterSelected(idx) then
							local win = bridge.getDamageMeterWindow(idx)
							if win and win.IsVisible and win:IsVisible() and safeIsMouseOver(win, hoverTop, hoverBottom, 0, 0) then
								leftOver = true
							end
						end
					end
				end
				if not leftOver and dock then
					local docked = (FCFDock_GetChatFrames and FCFDock_GetChatFrames(dock)) or dock.DOCKED_CHAT_FRAMES or {}
					for i = 1, #docked do
						local dt = getTabForFrame(docked[i])
						if dt and isTabAlerting(dt) then
							leftOver = true
							break
						end
					end
				end
				if dock then
					if leftOver then
						local dockShown = dock.IsShown and dock:IsShown() == true
						local dockFadingOut = dock.hideAg ~= nil and dock.hideAg.IsPlaying and dock.hideAg:IsPlaying() == true
						if not dockShown or dockFadingOut then
							pcall(dock.Show, dock)
						end
						leftDockWasShown = true
					elseif leftDockWasShown then
						leftDockWasShown = false
						if leftHold > 0 and dock.HideDelay then
							pcall(dock.HideDelay, dock, leftHold)
						elseif dock.Hide then
							pcall(dock.Hide, dock)
						end
					end
				end
			end

			if stepFadeState(slotFadeStates.left, leftOver, now, elapsed, 0, leftHold, 0.6, 0.6, true) then
				anyAnimating = true
			end
		else
			local selectedChat = (dock and FCFDock_GetSelectedWindow and FCFDock_GetSelectedWindow(dock)) or ChatFrame1
			if selectedChat and not leftActive and selectedChat.IsVisible and selectedChat:IsVisible() and safeIsMouseOver(selectedChat, hoverTop, hoverBottom, 0, 0) then
				leftOver = true
			elseif leftActive and bridge.getDamageMeterWindow then
				for idx = 1, 2 do
					if DM and DM.GetManagedSlot(idx) == "left" and bridge.isDamageMeterSelected and bridge.isDamageMeterSelected(idx) then
						local win = bridge.getDamageMeterWindow(idx)
						if win and win.IsVisible and win:IsVisible() and safeIsMouseOver(win, hoverTop, hoverBottom, 0, 0) then
							leftOver = true
						end
					end
				end
			end
			local faneMin = db.tabFadeAlpha or 0
			local faneDelay = db.tabFadeDelay or 1.5
			local faneOut = db.tabFadeDuration or 0.4
			local faneIn = min(0.25, faneOut)
			if stepFadeState(slotFadeStates.left, leftOver, now, elapsed, faneMin, faneDelay, faneIn, faneOut, false) then
				anyAnimating = true
			end
		end

		local leftAlpha = slotFadeStates.left.alpha
		for i = 1, leftCount do
			applyAlphaToTab(fadeTabsScratch[i], leftAlpha, isGlassMode)
		end
	else
		leftDockWasShown = false
	end

	-- Non-left slots
	local slotMin = isGlassMode and 0 or (db.tabFadeAlpha or 0)
	local slotHold = isGlassMode and glassHoldTime or (db.tabFadeDelay or 1.5)
	local slotOut = isGlassMode and ((glassFadeOutDur > 0) and glassFadeOutDur or 0.6) or (db.tabFadeDuration or 0.4)
	local slotIn = isGlassMode and min(0.6, max(0.15, glassFadeInDur)) or min(0.25, slotOut)
	local qbf = bridge.getCombatLogQuickButtonFrame and bridge.getCombatLogQuickButtonFrame()

	for sIdx = 1, #NON_LEFT_FADE_SLOTS do
		local slot = NON_LEFT_FADE_SLOTS[sIdx]
		if not ((slot == "left2" and left2Grouped) or (slot == "right2" and right2Grouped)) then
			wipeTable(fadeTabsScratch)
			wipeTable(fadeSeenScratch)
			local tabCount = 0
			local over = false

			local frames = bridge.getSlotFrames and bridge.getSlotFrames(slot)
			if frames then
				for i = 1, #frames do
					local f = frames[i]
					if f and f.IsVisible and f:IsVisible() then
						if safeIsMouseOver(f, hoverTop, hoverBottom, 0, 0) then
							over = true
						end
						if f == ChatFrame2 and qbf and qbf.IsVisible and qbf:IsVisible() and safeIsMouseOver(qbf, hoverTop, hoverBottom, 0, 0) then
							over = true
						end
					end
					local t = bridge.getTabForSlotFrame and bridge.getTabForSlotFrame(f)
					if t and not fadeSeenScratch[t] and not isTabSuppressedByBridge(t) then
						fadeSeenScratch[t] = true
						tabCount = tabCount + 1
						fadeTabsScratch[tabCount] = t
						if isTabHovered(t) then
							over = true
						end
					end
				end
			end

			if slot == "right" and right2Grouped and bridge.getSlotFrames then
				local r2Frames = bridge.getSlotFrames("right2")
				if r2Frames then
					for i = 1, #r2Frames do
						local f = r2Frames[i]
						if f and f.IsVisible and f:IsVisible() and safeIsMouseOver(f, hoverTop, hoverBottom, 0, 0) then
							over = true
						end
						local t = bridge.getTabForSlotFrame and bridge.getTabForSlotFrame(f)
						if t and not fadeSeenScratch[t] and not isTabSuppressedByBridge(t) then
							fadeSeenScratch[t] = true
							tabCount = tabCount + 1
							fadeTabsScratch[tabCount] = t
							if isTabHovered(t) then
								over = true
							end
						end
					end
				end
			end

			if tabCount > 0 then
				totalManagedTabs = totalManagedTabs + tabCount
				local state = slotFadeStates[slot]
				if stepFadeState(state, over, now, elapsed, slotMin, slotHold, slotIn, slotOut, isGlassMode) then
					anyAnimating = true
				end
				local slotAlpha = state.alpha
				for i = 1, tabCount do
					applyAlphaToTab(fadeTabsScratch[i], slotAlpha, isGlassMode)
				end
			end
		end
	end

	-- Unmanaged floating chat tabs (Fane mode only)
	if not isGlassMode and bridge.getChatFrames then
		local faneMin = db.tabFadeAlpha or 0
		local faneDelay = db.tabFadeDelay or 1.5
		local faneOut = db.tabFadeDuration or 0.4
		local faneIn = min(0.25, faneOut)
		local frames = bridge.getChatFrames()
		if frames then
			for i = 1, #frames do
				local cf = frames[i]
				if cf and not cf.isDocked then
					local tab = getTabForFrame(cf)
					if tab and not (bridge.isChatTabManagedInSlot and bridge.isChatTabManagedInSlot(tab)) and not isTabSuppressedByBridge(tab) then
						totalManagedTabs = totalManagedTabs + 1
						local state = freeTabFadeStates[tab]
						if not state then
							state = { alpha = 1, wasOver = false, leftAt = nil, initialized = false }
							freeTabFadeStates[tab] = state
						end
						local over = (cf.IsVisible and cf:IsVisible() and safeIsMouseOver(cf, hoverTop, hoverBottom, 0, 0)) or isTabHovered(tab)
						if stepFadeState(state, over, now, elapsed, faneMin, faneDelay, faneIn, faneOut, false) then
							anyAnimating = true
						end
						applyAlphaToTab(tab, state.alpha, false)
					end
				end
			end
		end
	end

	fadeIdleInterval = (totalManagedTabs > 0) and 0.08 or 0.25
	fadeAnimating = anyAnimating
end

local function onFadeDriverUpdate(_, elapsed)
	if fadeAnimating then
		fadePollElapsed = 0
		runFadeTick(elapsed)
		return
	end
	fadePollElapsed = fadePollElapsed + elapsed
	if fadePollElapsed < fadeIdleInterval then
		return
	end
	local dt = fadePollElapsed
	fadePollElapsed = 0
	runFadeTick(dt)
end

local function restoreManagedTabsAlpha()
	local restoreGlass = ns.Glass ~= nil and ns.Glass.IsTabStyleActive ~= nil and ns.Glass.IsTabStyleActive() == true
	local restoreFane = (not restoreGlass) and isFaneEnabled()
	if not restoreGlass and not restoreFane then
		return
	end
	local bridge = ns.TabBridge
	for _, tab in ipairs(getAllChatTabs()) do
		local managedChatInGlass = restoreGlass and bridge and bridge.isChatTabManagedInSlot and bridge.isChatTabManagedInSlot(tab)
		if not isTabSuppressedByBridge(tab) and (not restoreGlass or not isGlassManagedTab(tab) or managedChatInGlass) then
			if restoreGlass then
				tab.glassAlpha = 1
			end
			settingTabAlpha = true
			tab:SetAlpha(1)
			settingTabAlpha = false
		end
	end
	if DM then
		for idx = 1, 2 do
			local mt = DM.GetTab and DM.GetTab(idx)
			if mt and not isTabSuppressedByBridge(mt) then
				settingTabAlpha = true
				mt:SetAlpha(1)
				settingTabAlpha = false
			end
		end
	end
end

--- Synchronize the tab fade controller with the active Glass or Fane tab fading settings.
function Tabs.SyncTabFade()
	local mode = getActiveFadeMode()
	if not mode then
		if fadeDriver then
			fadeDriver:SetScript("OnUpdate", nil)
		end
		if activeFadeMode ~= nil then
			activeFadeMode = nil
			resetFadeStates()
			restoreManagedTabsAlpha()
		end
		return
	end
	if not fadeDriver then
		fadeDriver = CreateFrame("Frame")
	end
	if activeFadeMode ~= mode then
		resetFadeStates()
		activeFadeMode = mode
	end
	fadeDriver:SetScript("OnUpdate", onFadeDriverUpdate)
	runFadeTick(0)
end

function ns.ApplyTabStyle()
	if ns.Glass and ns.Glass.IsTabStyleActive and ns.Glass.IsTabStyleActive() then
		local bridge = ns.TabBridge
		if bridge and bridge.isChatTabManagedInSlot and bridge.isChatTabSelected then
			for _, tab in ipairs(getAllChatTabs()) do
				if bridge.isChatTabManagedInSlot(tab) then
					ns.Glass.SyncExternalChatTab(tab, bridge.isChatTabSelected(tab) == true, true)
				else
					ns.Glass.ClearTabStyle(tab)
				end
			end
		end
		Tabs.StyleDamageMeterTab()
		if not InCombatLockdown() and bridge and bridge.positionAllSlotTabs then
			bridge.positionAllSlotTabs()
		end
		Tabs.SyncTabFade()
		return
	end
	if isFaneEnabled() then
		wasFaneEnabled = true
		installTabHooks()
		for _, tab in ipairs(getAllChatTabs()) do
			faneifyTab(tab, true)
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
	else
		Tabs.StyleDamageMeterTab()
		if not InCombatLockdown() and ns.TabBridge and ns.TabBridge.positionAllSlotTabs then
			ns.TabBridge.positionAllSlotTabs()
		end
	end
	Tabs.SyncTabFade()
end

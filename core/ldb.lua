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
local ceil = math.ceil
local abs = math.abs
local unpack = unpack

local SLOT_COUNT = 6
local SLOT_KEYS = { "ldbSlot1", "ldbSlot2", "ldbSlot3", "ldbSlot4", "ldbSlot5", "ldbSlot6" }
local SLOT_DISPLAY_KEYS = {
	"ldbSlot1Display",
	"ldbSlot2Display",
	"ldbSlot3Display",
	"ldbSlot4Display",
	"ldbSlot5Display",
	"ldbSlot6Display",
}
local EDGE_MARGIN = 28
local SLOT_GAP = 8
local ITEM_SPACING = 12
local BAR_BOTTOM_Y = 5

local WATCHED_ATTRS = {
	text = true,
	value = true,
	suffix = true,
	label = true,
	icon = true,
	iconCoords = true,
	iconR = true,
	iconG = true,
	iconB = true,
}

local SPAN_COVERS = {
	full = { left = true, left2 = true, center = true, right2 = true, right = true },
	center = { center = true },
	left_center = { left = true, left2 = true, center = true },
	center_right = { center = true, right2 = true, right = true },
	left = { left = true, left2 = true },
	right = { right2 = true, right = true },
}

local LDB = {}
ns.LDB = LDB

local callbackTarget = {}
local callbacksRegistered = false
local registeredLDB = nil
local parentRef = nil
local container = nil
local bgTex = nil
local topDivider = nil
local emptyBtn = nil
local slotButtons = {}
local slotAssignedNames = {}
local activeButtonsScratch = {}
local watchedCurrenciesScratch = {}
local currencyPartsScratch = {}
local goldCoinIconCache = {}
local sessionStartMoney = nil
local builtinEventsRegistered = false
local backpackHooksInstalled = false
local builtinRefreshPending = false
local lastGeomSpan, lastGeomH, lastGeomLeftW, lastGeomRightW, lastGeomPanelW, lastGeomCenterW, lastGeomOnTop, lastGeomPad, lastGeomEdgeOff

local function getDB()
	return ns.db or ns.DEFAULTS
end

local function getStyleVal(key)
	if ns.GetStyleValue then
		return ns.GetStyleValue(key)
	end
	return getDB()[key]
end

local function getLDB()
	local libStub = _G.LibStub
	if type(libStub) == "function" or (type(libStub) == "table" and getmetatable(libStub)) then
		return libStub("LibDataBroker-1.1", true)
	end
	return nil
end

local function spanCoversSlot(span, slot)
	local map = SPAN_COVERS[span] or SPAN_COVERS.center
	return map[slot] == true
end

local function getConfiguredHeight()
	return max(6, min(32, floor((getStyleVal("ldbHeight") or 14) + 0.5)))
end

local function getConfiguredFontSize()
	return max(6, min(16, floor((getStyleVal("ldbFontSize") or 9) + 0.5)))
end

local function getConfiguredSpan()
	local span = getStyleVal("ldbSpan") or "center"
	if not SPAN_COVERS[span] then
		return "center"
	end
	return span
end

local function getSlotKey(index)
	return SLOT_KEYS[index]
end

local function getSlotDisplayKey(index)
	return SLOT_DISPLAY_KEYS[index]
end

local function formatNumber(n)
	if BreakUpLargeNumbers then
		return BreakUpLargeNumbers(n)
	end
	return tostring(n)
end

local function formatCoinString(copper, iconSize)
	local amount = max(0, floor((copper or 0) + 0.5))
	if C_CurrencyInfo and C_CurrencyInfo.GetCoinTextureString then
		return C_CurrencyInfo.GetCoinTextureString(amount, iconSize)
	end
	if GetCoinTextureString then
		return GetCoinTextureString(amount, iconSize)
	end
	local g = floor(amount / 10000)
	local s = floor((amount % 10000) / 100)
	local c = amount % 100
	return string.format("%dg %ds %dc", g, s, c)
end

local function getWatchedCurrencies()
	for i = 1, #watchedCurrenciesScratch do
		watchedCurrenciesScratch[i] = nil
	end
	if not (C_CurrencyInfo and C_CurrencyInfo.GetBackpackCurrencyInfo) then
		return watchedCurrenciesScratch
	end
	for i = 1, 12 do
		local info = C_CurrencyInfo.GetBackpackCurrencyInfo(i)
		if not info then
			break
		end
		watchedCurrenciesScratch[#watchedCurrenciesScratch + 1] = info
	end
	return watchedCurrenciesScratch
end

local function formatCurrenciesText(fontSize, allowNilWhenEmpty)
	local L = ns.L or {}
	local watched = getWatchedCurrencies()
	if #watched == 0 then
		if allowNilWhenEmpty then
			return nil
		end
		return "|cff999999" .. (L.LDB_CURRENCIES_NONE or "No Tracked Currencies") .. "|r"
	end
	local iconSize = max(6, min(16, fontSize + 1))
	local count = #watched
	for i = 1, count do
		local info = watched[i]
		local icon = info.iconFileID
		local qty = formatNumber(info.quantity or 0)
		if icon then
			currencyPartsScratch[i] = string.format("|T%s:%d:%d:0:0:64:64:4:60:4:60|t %s", tostring(icon), iconSize, iconSize, qty)
		else
			currencyPartsScratch[i] = qty
		end
	end
	return table.concat(currencyPartsScratch, "   ", 1, count)
end

local function getGoldCoinIcon(iconSize)
	local cached = goldCoinIconCache[iconSize]
	if cached then
		return cached
	end
	local sample = formatCoinString(10000, iconSize)
	local result
	if type(sample) == "string" then
		result = sample:match("(|[TA][^|]+|[ta])")
	end
	if not result then
		result = string.format("|TInterface\\MoneyFrame\\UI-GoldIcon:%d:%d:2:0|t", iconSize, iconSize)
	end
	goldCoinIconCache[iconSize] = result
	return result
end

local function formatGoldText(fontSize)
	local money = (GetMoney and GetMoney()) or 0
	local iconSize = max(6, min(16, fontSize))
	local fmt = getStyleVal("ldbGoldFormat") or "coins"
	if fmt == "decimal_gold" then
		return string.format("%.1f%s", money / 10000, getGoldCoinIcon(iconSize))
	elseif fmt == "decimal_g" then
		return string.format("%.1f|cffffd100g|r", money / 10000)
	end
	return formatCoinString(money, iconSize)
end

local function addCurrenciesToTooltip(tooltip)
	local L = ns.L or {}
	local watched = getWatchedCurrencies()
	tooltip:AddLine(L.LDB_CURRENCIES_TOOLTIP_TITLE or "Tracked Currencies", 1, 0.82, 0)
	if #watched == 0 then
		tooltip:AddLine(L.LDB_CURRENCIES_TOOLTIP_EMPTY or "Check 'Show on Backpack' in your Currency tab to display currencies here.", 0.75, 0.75, 0.75, true)
		return
	end
	for i = 1, #watched do
		local c = watched[i]
		local nameStr = c.name or tostring(c.currencyTypesID or "")
		if c.iconFileID then
			nameStr = string.format("|T%s:14:14:0:0:64:64:4:60:4:60|t %s", tostring(c.iconFileID), nameStr)
		end
		local cInfo = (C_CurrencyInfo and C_CurrencyInfo.GetCurrencyInfo and c.currencyTypesID)
			and C_CurrencyInfo.GetCurrencyInfo(c.currencyTypesID)
			or nil
		local qtyText
		if cInfo and cInfo.maxQuantity and cInfo.maxQuantity > 0 then
			qtyText = string.format("%s / %s", formatNumber(c.quantity or 0), formatNumber(cInfo.maxQuantity))
		else
			qtyText = formatNumber(c.quantity or 0)
		end
		tooltip:AddDoubleLine(nameStr, qtyText, 0.9, 0.9, 0.9, 1, 1, 1)
		if cInfo and cInfo.canEarnPerWeek and cInfo.maxWeeklyQuantity and cInfo.maxWeeklyQuantity > 0 then
			tooltip:AddDoubleLine(
				L.LDB_CURRENCIES_WEEKLY or "  Weekly",
				string.format("%s / %s", formatNumber(cInfo.quantityEarnedThisWeek or 0), formatNumber(cInfo.maxWeeklyQuantity)),
				0.65, 0.65, 0.65, 0.85, 0.85, 0.85
			)
		end
	end
end

local function addGoldToTooltip(tooltip)
	local L = ns.L or {}
	local money = (GetMoney and GetMoney()) or 0
	tooltip:AddLine(L.LDB_GOLD_TOOLTIP_TITLE or "Money", 1, 0.82, 0)
	tooltip:AddDoubleLine(L.LDB_GOLD_CURRENT or "Current", formatCoinString(money, 12), 0.9, 0.9, 0.9, 1, 1, 1)
	if sessionStartMoney ~= nil then
		local delta = money - sessionStartMoney
		local deltaStr = formatCoinString(abs(delta), 12)
		if delta > 0 then
			tooltip:AddDoubleLine(L.LDB_GOLD_SESSION or "Session", "+" .. deltaStr, 0.9, 0.9, 0.9, 0.2, 1, 0.2)
		elseif delta < 0 then
			tooltip:AddDoubleLine(L.LDB_GOLD_SESSION or "Session", "-" .. deltaStr, 0.9, 0.9, 0.9, 1, 0.25, 0.25)
		else
			tooltip:AddDoubleLine(L.LDB_GOLD_SESSION or "Session", deltaStr, 0.9, 0.9, 0.9, 0.75, 0.75, 0.75)
		end
	end
end

local function openCurrenciesTab()
	if InCombatLockdown and InCombatLockdown() then
		local L = ns.L or {}
		if L.COMBAT_DEFERRED then
			print(L.COMBAT_DEFERRED)
		end
		return
	end
	if ToggleCharacter then
		pcall(ToggleCharacter, "TokenFrame")
	end
end

local function openBagsFrame()
	if ToggleAllBags then
		pcall(ToggleAllBags)
	end
end

local BUILTIN_FEED_ORDER = {
	"__opanel_currencies",
	"__opanel_gold",
	"__opanel_currencies_gold",
}

local BUILTIN_FEEDS = {
	__opanel_currencies = {
		labelKey = "LDB_BUILTIN_CURRENCIES",
		getText = function(fontSize)
			return formatCurrenciesText(fontSize, false)
		end,
		OnTooltipShow = function(tooltip)
			local L = ns.L or {}
			addCurrenciesToTooltip(tooltip)
			tooltip:AddLine(" ")
			tooltip:AddLine(L.LDB_CURRENCIES_CLICK_HINT or "Click: Currency Tab | Shift-Right-Click: Change Slot", 0.65, 0.65, 0.65)
		end,
		OnClick = function(_, button)
			if button == "LeftButton" then
				openCurrenciesTab()
			end
		end,
	},
	__opanel_gold = {
		labelKey = "LDB_BUILTIN_GOLD",
		getText = function(fontSize)
			return formatGoldText(fontSize)
		end,
		OnTooltipShow = function(tooltip)
			local L = ns.L or {}
			addGoldToTooltip(tooltip)
			tooltip:AddLine(" ")
			tooltip:AddLine(L.LDB_GOLD_CLICK_HINT or "Click: Bags | Shift-Right-Click: Change Slot", 0.65, 0.65, 0.65)
		end,
		OnClick = function(_, button)
			if button == "LeftButton" then
				openBagsFrame()
			end
		end,
	},
	__opanel_currencies_gold = {
		labelKey = "LDB_BUILTIN_CURRENCIES_GOLD",
		getText = function(fontSize)
			local currenciesText = formatCurrenciesText(fontSize, true)
			local goldText = formatGoldText(fontSize)
			if currenciesText then
				return currenciesText .. "    " .. goldText
			end
			return goldText
		end,
		OnTooltipShow = function(tooltip)
			local L = ns.L or {}
			addCurrenciesToTooltip(tooltip)
			tooltip:AddLine(" ")
			addGoldToTooltip(tooltip)
			tooltip:AddLine(" ")
			tooltip:AddLine(L.LDB_CURRENCIES_GOLD_CLICK_HINT or "Left-Click: Currency Tab | Middle-Click: Bags | Shift-Right-Click: Slot", 0.65, 0.65, 0.65)
		end,
		OnClick = function(_, button)
			if button == "LeftButton" then
				openCurrenciesTab()
			elseif button == "MiddleButton" then
				openBagsFrame()
			end
		end,
	},
}

local function resolveSlotPresentation(slotIndex, objName, obj, globalShowIcons, globalShowLabels, fontSize)
	if not obj then
		return false, tostring(objName or "")
	end
	if type(obj.getText) == "function" then
		return false, obj.getText(fontSize)
	end

	local mode = getStyleVal(getSlotDisplayKey(slotIndex)) or "default"
	local wantIcon, wantText, wantLabel
	if mode == "icon_only" then
		wantIcon, wantText, wantLabel = true, false, false
	elseif mode == "icon_text" then
		wantIcon, wantText, wantLabel = true, true, false
	elseif mode == "icon_label" then
		wantIcon, wantText, wantLabel = true, true, true
	elseif mode == "text_only" then
		wantIcon, wantText, wantLabel = false, true, globalShowLabels
	else
		wantIcon, wantText, wantLabel = globalShowIcons, true, globalShowLabels
	end

	local hasIcon = (obj and obj.icon ~= nil)
	local showIcon = wantIcon and hasIcon

	local isLauncher = (obj.type == "launcher")
	local label = (type(obj.label) == "string" and obj.label ~= "") and obj.label
		or ((isLauncher and type(obj.text) == "string" and obj.text ~= "") and obj.text or tostring(objName))

	local dataText = nil
	if not isLauncher then
		if obj.text ~= nil and obj.text ~= "" then
			dataText = tostring(obj.text)
		elseif obj.value ~= nil then
			dataText = tostring(obj.value)
			if obj.suffix ~= nil and obj.suffix ~= "" then
				dataText = dataText .. " " .. tostring(obj.suffix)
			end
		end
	end

	if dataText ~= nil then
		if wantText then
			if wantLabel and label ~= "" and dataText ~= label then
				return showIcon, label .. ": " .. dataText
			end
			return showIcon, dataText
		end
		return showIcon, showIcon and "" or dataText
	end

	if wantLabel then
		return showIcon, label
	elseif showIcon then
		return showIcon, ""
	end
	return false, label
end

local function applyFontToFS(fs, fontSize)
	if not fs then
		return
	end
	local fallbackFont = (GameFontNormalSmall and GameFontNormalSmall.GetFont and select(1, GameFontNormalSmall:GetFont()))
		or STANDARD_TEXT_FONT
		or "Fonts\\FRIZQT__.TTF"
	local customFont = getStyleVal("ldbFont")
	local fontPath = (type(customFont) == "string" and customFont ~= "" and customFont ~= "default") and customFont or fallbackFont
	if fs._opanelFontPath ~= fontPath or fs._opanelFontSize ~= fontSize then
		local applied = fs:SetFont(fontPath, fontSize, "OUTLINE")
		if applied == false and fallbackFont and fontPath ~= fallbackFont then
			fs:SetFont(fallbackFont, fontSize, "OUTLINE")
		end
		fs._opanelFontPath = fontPath
		fs._opanelFontSize = fontSize
	end
	local colorHex = getStyleVal("ldbTextColor") or (ns.DEFAULTS and ns.DEFAULTS.ldbTextColor) or "ffe6e6e6"
	if fs._opanelColorHex ~= colorHex then
		fs._opanelColorHex = colorHex
		local r, g, b = ns.ParseHexRGB(colorHex, "ffe6e6e6")
		fs:SetTextColor(r, g, b, 0.95)
	end
end

local function layoutSlotButtons()
	if not container then
		return
	end
	local count = #activeButtonsScratch
	if count == 0 then
		return
	end

	local availW = max(60, (container:GetWidth() or 200) - 8)
	local totalNaturalW = ITEM_SPACING * (count - 1)
	for i = 1, count do
		totalNaturalW = totalNaturalW + (activeButtonsScratch[i].naturalWidth or 24)
	end

	local maxSlotW = nil
	if totalNaturalW > availW then
		maxSlotW = max(24, floor((availW - ITEM_SPACING * (count - 1)) / count))
	end

	local totalUsedW = ITEM_SPACING * (count - 1)
	for i = 1, count do
		local btn = activeButtonsScratch[i]
		local natW = btn.naturalWidth or 24
		local w = maxSlotW and min(natW, maxSlotW) or natW
		if btn.text:IsShown() then
			if maxSlotW and natW > maxSlotW then
				btn.text:SetWidth(max(8, w - (btn.iconSpan or 0)))
			else
				btn.text:SetWidth(0)
			end
		end
		btn:SetWidth(w)
		btn.renderedWidth = w
		totalUsedW = totalUsedW + w
	end

	local cursorX = -(totalUsedW * 0.5)
	for i = 1, count do
		local btn = activeButtonsScratch[i]
		btn:ClearAllPoints()
		btn:SetPoint("LEFT", container, "CENTER", cursorX, 0)
		cursorX = cursorX + (btn.renderedWidth or 24) + ITEM_SPACING
	end
end

local function updateSlotButton(btn, objName, obj, barHeight, fontSize, showIcons, showLabels, changedAttr)
	btn.objName = objName
	btn.obj = obj

	local useIcon, displayText = resolveSlotPresentation(btn.slotIndex, objName, obj, showIcons, showLabels, fontSize)
	local hasText = (type(displayText) == "string" and displayText ~= "")
	local iconSize = max(6, min(max(6, barHeight - 2), fontSize + 1))

	local layoutDirty = (changedAttr == nil)
		or (btn.cachedUseIcon ~= useIcon)
		or (btn.cachedHasText ~= hasText)
		or (btn.cachedIconSize ~= iconSize)
	local iconDirty = layoutDirty
		or (changedAttr == "icon")
		or (changedAttr == "iconCoords")
		or (changedAttr == "iconR")
		or (changedAttr == "iconG")
		or (changedAttr == "iconB")

	if useIcon then
		if iconDirty then
			btn.icon:SetSize(iconSize, iconSize)
			btn.icon:SetTexture(obj.icon)
			if type(obj.iconCoords) == "table" then
				local nCoords = #obj.iconCoords
				if nCoords >= 8 then
					btn.icon:SetTexCoord(unpack(obj.iconCoords, 1, 8))
				elseif nCoords >= 4 then
					btn.icon:SetTexCoord(unpack(obj.iconCoords, 1, 4))
				else
					btn.icon:SetTexCoord(0, 1, 0, 1)
				end
			else
				btn.icon:SetTexCoord(0, 1, 0, 1)
			end
			btn.icon:SetVertexColor(obj.iconR or 1, obj.iconG or 1, obj.iconB or 1, 1)
		end
		if layoutDirty then
			btn.icon:ClearAllPoints()
			if hasText then
				btn.icon:SetPoint("LEFT", btn, "LEFT", 0, 0)
			else
				btn.icon:SetPoint("CENTER", btn, "CENTER", 0, 0)
			end
			btn.icon:Show()
		end
	elseif layoutDirty then
		btn.icon:Hide()
	end

	local iconSpan, natW
	local textUpdated = false
	if hasText then
		iconSpan = useIcon and (iconSize + 4) or 0
		if layoutDirty then
			btn.text:ClearAllPoints()
			if useIcon then
				btn.text:SetPoint("LEFT", btn.icon, "RIGHT", 4, 0)
			else
				btn.text:SetPoint("LEFT", btn, "LEFT", 0, 0)
			end
			btn.text:Show()
		end
		applyFontToFS(btn.text, fontSize)
		if layoutDirty or displayText ~= btn.lastDisplayText or btn.cachedFontSize ~= fontSize then
			btn.text:SetWidth(0)
			btn.text:SetText(displayText)
			btn.lastDisplayText = displayText
			natW = max(12, ceil(btn.text:GetStringWidth() or 0) + iconSpan)
			textUpdated = true
		else
			natW = btn.naturalWidth or max(12, iconSpan)
		end
	else
		if layoutDirty or btn.lastDisplayText ~= "" then
			btn.text:SetText("")
			btn.text:Hide()
			btn.lastDisplayText = ""
			textUpdated = true
		end
		iconSpan = useIcon and iconSize or 0
		natW = max(10, iconSpan)
	end

	btn.cachedUseIcon = useIcon
	btn.cachedHasText = hasText
	btn.cachedIconSize = iconSize
	btn.cachedFontSize = fontSize

	if layoutDirty or textUpdated or natW ~= btn.naturalWidth then
		btn:SetWidth(natW)
	end
	if btn.cachedBarHeight ~= barHeight then
		btn:SetHeight(barHeight)
		btn.cachedBarHeight = barHeight
	end
	btn.iconSpan = iconSpan
	btn.naturalWidth = natW
end

local function openSlotMenu(owner, slotIndex)
	if not (MenuUtil and MenuUtil.CreateContextMenu and owner) then
		return
	end
	local L = ns.L or {}
	local slotKey = getSlotKey(slotIndex)

	MenuUtil.CreateContextMenu(owner, function(_, rootDescription)
		rootDescription:CreateTitle(string.format(L.LDB_MENU_TITLE or "LDB Feed — Slot %d", slotIndex))

		local displayKey = getSlotDisplayKey(slotIndex)
		local function isDisplaySelected(val)
			return (getDB()[displayKey] or "default") == val
		end
		local function setDisplaySelected(val)
			if type(oPanelDB) == "table" then
				oPanelDB[displayKey] = val
			end
			if ns.ClearStylePreview then
				ns.ClearStylePreview(displayKey, true)
			end
			if Settings and Settings.NotifyUpdate then
				Settings.NotifyUpdate("OPANEL_" .. displayKey)
				Settings.NotifyUpdate("OPANEL_LDB_EDIT_SLOT_DISPLAY")
			end
			LDB.Apply()
		end
		local displaySub = rootDescription:CreateButton(L.LDB_MENU_DISPLAY_MODE or "Display Mode")
		displaySub:CreateRadio(L.LDB_DISPLAY_DEFAULT or "Use Bar Defaults", isDisplaySelected, setDisplaySelected, "default")
		displaySub:CreateRadio(L.LDB_DISPLAY_ICON_ONLY or "Icon Only", isDisplaySelected, setDisplaySelected, "icon_only")
		displaySub:CreateRadio(L.LDB_DISPLAY_ICON_TEXT or "Icon + Value (No Label)", isDisplaySelected, setDisplaySelected, "icon_text")
		displaySub:CreateRadio(L.LDB_DISPLAY_ICON_LABEL or "Icon + Label (Both)", isDisplaySelected, setDisplaySelected, "icon_label")
		displaySub:CreateRadio(L.LDB_DISPLAY_TEXT_ONLY or "Label / Text Only (No Icon)", isDisplaySelected, setDisplaySelected, "text_only")
		rootDescription:CreateDivider()

		local function isSelected(val)
			return (getDB()[slotKey] or "") == val
		end
		local function setSelected(val)
			if type(oPanelDB) == "table" then
				oPanelDB[slotKey] = val
			end
			if ns.ClearStylePreview then
				ns.ClearStylePreview(slotKey, true)
			end
			if Settings and Settings.NotifyUpdate then
				Settings.NotifyUpdate("OPANEL_" .. slotKey)
			end
			LDB.Apply()
		end

		rootDescription:CreateRadio(L.MEDIA_NONE or "None", isSelected, setSelected, "")
		local objects = LDB.GetAvailableObjects()
		for i = 1, #objects do
			local item = objects[i]
			rootDescription:CreateRadio(item.display, isSelected, setSelected, item.name)
		end

		if ns.ldbCategory and Settings and Settings.OpenToCategory then
			rootDescription:CreateDivider()
			rootDescription:CreateButton(L.LDB_MENU_OPEN_SETTINGS or "Open LDB Feed Settings...", function()
				if InCombatLockdown and InCombatLockdown() then
					if L.CANNOT_OPEN_IN_COMBAT then
						print(L.CANNOT_OPEN_IN_COMBAT)
					end
					return
				end
				Settings.OpenToCategory(ns.ldbCategory:GetID())
			end)
		end
	end)
end

local function anchorCustomTooltip(tooltip, owner, onTop)
	tooltip:ClearAllPoints()
	if onTop then
		tooltip:SetPoint("TOP", owner, "BOTTOM", 0, -4)
	else
		tooltip:SetPoint("BOTTOM", owner, "TOP", 0, 4)
	end
end

local function onSlotEnter(self)
	local obj = self.obj
	if not obj then
		return
	end
	if type(obj.OnEnter) == "function" then
		pcall(obj.OnEnter, self)
		return
	end
	if type(obj.OnTooltipShow) == "function" and GameTooltip then
		local onTop = ns.IsPanelOnTop and ns.IsPanelOnTop() == true
		GameTooltip:SetOwner(self, onTop and "ANCHOR_BOTTOM" or "ANCHOR_TOP")
		GameTooltip:ClearLines()
		pcall(obj.OnTooltipShow, GameTooltip)
		GameTooltip:Show()
		return
	end
	if type(obj.tooltip) == "table" and obj.tooltip.Show then
		if obj.tooltip.ClearAllPoints and obj.tooltip.SetPoint then
			local onTop = ns.IsPanelOnTop and ns.IsPanelOnTop() == true
			pcall(anchorCustomTooltip, obj.tooltip, self, onTop)
		end
		pcall(obj.tooltip.Show, obj.tooltip)
		return
	end
	if GameTooltip then
		local L = ns.L or {}
		local onTop = ns.IsPanelOnTop and ns.IsPanelOnTop() == true
		GameTooltip:SetOwner(self, onTop and "ANCHOR_BOTTOM" or "ANCHOR_TOP")
		GameTooltip:ClearLines()
		GameTooltip:AddLine(obj.label or self.objName or "LDB", 1, 0.82, 0)
		GameTooltip:AddLine(L.LDB_TOOLTIP_HINT or "Shift-Right-Click to change feed slot", 0.75, 0.75, 0.75, true)
		GameTooltip:Show()
	end
end

local function onSlotLeave(self)
	local obj = self.obj
	if obj then
		if type(obj.OnLeave) == "function" then
			pcall(obj.OnLeave, self)
		elseif type(obj.tooltip) == "table" and obj.tooltip.Hide then
			pcall(obj.tooltip.Hide, obj.tooltip)
		end
	end
	if GameTooltip and GameTooltip:IsOwned(self) then
		GameTooltip:Hide()
	end
end

local function onSlotClick(self, button)
	if button == "RightButton" and IsShiftKeyDown and IsShiftKeyDown() then
		openSlotMenu(self, self.slotIndex)
		return
	end
	local obj = self.obj
	if obj and type(obj.OnClick) == "function" then
		pcall(obj.OnClick, self, button)
		return
	end
	if button == "RightButton" then
		openSlotMenu(self, self.slotIndex)
	end
end

local function onEmptyClick(self)
	openSlotMenu(self, 1)
end

local function onDataObjectCreated(_, name, obj)
	if not container or not container:IsShown() then
		return
	end
	for i = 1, SLOT_COUNT do
		if slotAssignedNames[i] == name then
			-- A newly created data object could be saved in SavedVariables before its plugin finished loading.
			LDB.Apply()
			return
		end
	end
end

local function onAttributeChanged(_, name, attr, _, obj)
	if not WATCHED_ATTRS[attr] then
		return
	end
	if not container or not container:IsShown() then
		return
	end
	local barHeight, fontSize, showIcons, showLabels
	local widthChanged = false

	for i = 1, SLOT_COUNT do
		if slotAssignedNames[i] == name then
			local btn = slotButtons[i]
			if btn and btn:IsShown() then
				if not barHeight then
					barHeight = getConfiguredHeight()
					fontSize = getConfiguredFontSize()
					showIcons = getStyleVal("ldbShowIcons") ~= false
					showLabels = getStyleVal("ldbShowLabels") == true
				end
				local prevW = btn:GetWidth() or 0
				updateSlotButton(btn, name, obj, barHeight, fontSize, showIcons, showLabels, attr)
				if abs((btn:GetWidth() or 0) - prevW) > 1 then
					widthChanged = true
				end
			end
		end
	end

	if widthChanged then
		layoutSlotButtons()
	end
end

local function refreshBuiltinButtons()
	if not container or not container:IsShown() then
		return
	end
	local barHeight = getConfiguredHeight()
	local fontSize = getConfiguredFontSize()
	local showIcons = getStyleVal("ldbShowIcons") ~= false
	local showLabels = getStyleVal("ldbShowLabels") == true
	local widthChanged = false

	for i = 1, SLOT_COUNT do
		local btn = slotButtons[i]
		if btn and btn:IsShown() and btn.obj and BUILTIN_FEEDS[btn.objName] then
			local prevW = btn:GetWidth() or 0
			updateSlotButton(btn, btn.objName, btn.obj, barHeight, fontSize, showIcons, showLabels)
			if abs((btn:GetWidth() or 0) - prevW) > 1 then
				widthChanged = true
			end
		end
	end

	if widthChanged then
		layoutSlotButtons()
	end
end

local function flushBuiltinRefresh()
	builtinRefreshPending = false
	if builtinEventsRegistered and container and container:IsShown() then
		refreshBuiltinButtons()
	end
end

local function scheduleBuiltinRefresh()
	if not (builtinEventsRegistered and container and container:IsShown()) then
		return
	end
	if C_Timer and C_Timer.After then
		if not builtinRefreshPending then
			builtinRefreshPending = true
			C_Timer.After(0, flushBuiltinRefresh)
		end
	else
		refreshBuiltinButtons()
	end
end

local function onContainerEvent(_, event)
	if event == "PLAYER_ENTERING_WORLD" and sessionStartMoney == nil and GetMoney then
		sessionStartMoney = GetMoney() or 0
	end
	scheduleBuiltinRefresh()
end

local function ensureBuiltinTracking(enable)
	if enable then
		if sessionStartMoney == nil and GetMoney then
			sessionStartMoney = GetMoney() or 0
		end
		if not builtinEventsRegistered and container then
			container:SetScript("OnEvent", onContainerEvent)
			pcall(container.RegisterEvent, container, "CURRENCY_DISPLAY_UPDATE")
			pcall(container.RegisterEvent, container, "PLAYER_MONEY")
			pcall(container.RegisterEvent, container, "PLAYER_ENTERING_WORLD")
			builtinEventsRegistered = true
		end
		if not backpackHooksInstalled and C_CurrencyInfo then
			backpackHooksInstalled = true
			if type(C_CurrencyInfo.SetCurrencyBackpack) == "function" then
				hooksecurefunc(C_CurrencyInfo, "SetCurrencyBackpack", function()
					scheduleBuiltinRefresh()
				end)
			end
			if type(C_CurrencyInfo.SetCurrencyBackpackByID) == "function" then
				hooksecurefunc(C_CurrencyInfo, "SetCurrencyBackpackByID", function()
					scheduleBuiltinRefresh()
				end)
			end
		end
	elseif builtinEventsRegistered then
		builtinEventsRegistered = false
		if container then
			container:UnregisterAllEvents()
			container:SetScript("OnEvent", nil)
		end
	end
end

local function ensureLDBCallbacks(enable)
	local ldb = getLDB()
	if enable then
		if callbacksRegistered or not ldb or not ldb.RegisterCallback then
			return
		end
		ldb.RegisterCallback(callbackTarget, "LibDataBroker_DataObjectCreated", onDataObjectCreated)
		ldb.RegisterCallback(callbackTarget, "LibDataBroker_AttributeChanged", onAttributeChanged)
		callbacksRegistered = true
		registeredLDB = ldb
	elseif callbacksRegistered then
		callbacksRegistered = false
		if registeredLDB then
			if registeredLDB.UnregisterAllCallbacks then
				registeredLDB.UnregisterAllCallbacks(callbackTarget)
			elseif registeredLDB.UnregisterCallback then
				registeredLDB.UnregisterCallback(callbackTarget, "LibDataBroker_DataObjectCreated")
				registeredLDB.UnregisterCallback(callbackTarget, "LibDataBroker_AttributeChanged")
			end
		end
		registeredLDB = nil
	end
end

local function applyContainerGeometry()
	if not container or not parentRef then
		return
	end
	local span = getConfiguredSpan()
	local height = getConfiguredHeight()
	local db = getDB()
	local chatW = db.chatWidth or 460
	local leftW, rightW
	if ns.GetPanelSideWidths then
		leftW, rightW = ns.GetPanelSideWidths()
	else
		leftW = chatW
		rightW = db.rightWidth or chatW
	end
	local panelW = (parentRef.GetWidth and parentRef:GetWidth()) or (UIParent and UIParent:GetWidth()) or 1280

	local onTop = ns.IsPanelOnTop and ns.IsPanelOnTop() == true
	local pad = (ns.GetPanelContentPadding and ns.GetPanelContentPadding()) or 0
	local edgeOff = db.panelEdgeOffset or 0
	local centerW = db.centerWidth or chatW
	if lastGeomSpan == span
		and lastGeomH == height
		and lastGeomLeftW == leftW
		and lastGeomRightW == rightW
		and lastGeomPanelW == panelW
		and lastGeomCenterW == centerW
		and lastGeomOnTop == onTop
		and lastGeomPad == pad
		and lastGeomEdgeOff == edgeOff then
		return
	end
	lastGeomSpan = span
	lastGeomH = height
	lastGeomLeftW = leftW
	lastGeomRightW = rightW
	lastGeomPanelW = panelW
	lastGeomCenterW = centerW
	lastGeomOnTop = onTop
	lastGeomPad = pad
	lastGeomEdgeOff = edgeOff

	local edge = onTop and "TOP" or "BOTTOM"
	local edgeLeft = onTop and "TOPLEFT" or "BOTTOMLEFT"
	local edgeRight = onTop and "TOPRIGHT" or "BOTTOMRIGHT"
	local baseEdgeY = (onTop and edgeOff == 0) and 8 or BAR_BOTTOM_Y
	local edgeY = onTop and -(baseEdgeY + pad) or (baseEdgeY + pad)

	container:ClearAllPoints()
	container:SetHeight(height)

	if span == "full" then
		container:SetPoint(edgeLeft, parentRef, edgeLeft, EDGE_MARGIN, edgeY)
		container:SetPoint(edgeRight, parentRef, edgeRight, -EDGE_MARGIN, edgeY)
	elseif span == "left_center" then
		local rightInset = EDGE_MARGIN + rightW + SLOT_GAP
		if panelW - EDGE_MARGIN - rightInset >= 120 then
			container:SetPoint(edgeLeft, parentRef, edgeLeft, EDGE_MARGIN, edgeY)
			container:SetPoint(edgeRight, parentRef, edgeRight, -rightInset, edgeY)
		else
			container:SetPoint(edgeLeft, parentRef, edgeLeft, EDGE_MARGIN, edgeY)
			container:SetPoint(edgeRight, parentRef, edgeRight, -EDGE_MARGIN, edgeY)
		end
	elseif span == "center_right" then
		local leftInset = EDGE_MARGIN + leftW + SLOT_GAP
		if panelW - leftInset - EDGE_MARGIN >= 120 then
			container:SetPoint(edgeLeft, parentRef, edgeLeft, leftInset, edgeY)
			container:SetPoint(edgeRight, parentRef, edgeRight, -EDGE_MARGIN, edgeY)
		else
			container:SetPoint(edgeLeft, parentRef, edgeLeft, EDGE_MARGIN, edgeY)
			container:SetPoint(edgeRight, parentRef, edgeRight, -EDGE_MARGIN, edgeY)
		end
	elseif span == "left" then
		container:SetPoint(edgeLeft, parentRef, edgeLeft, EDGE_MARGIN, edgeY)
		container:SetWidth(leftW)
	elseif span == "right" then
		container:SetPoint(edgeRight, parentRef, edgeRight, -EDGE_MARGIN, edgeY)
		container:SetWidth(rightW)
	else
		local leftInset = EDGE_MARGIN + leftW + SLOT_GAP
		local rightInset = EDGE_MARGIN + rightW + SLOT_GAP
		local symmetricW = panelW - (max(leftInset, rightInset) * 2)
		container:SetPoint(edge, parentRef, edge, 0, edgeY)
		if symmetricW >= 120 then
			container:SetWidth(symmetricW)
		else
			container:SetWidth(max(120, min(db.centerWidth or chatW, panelW - (EDGE_MARGIN * 2))))
		end
	end

	if topDivider then
		topDivider:ClearAllPoints()
		if onTop then
			topDivider:SetPoint("BOTTOMLEFT", container, "BOTTOMLEFT", 0, 0)
			topDivider:SetPoint("BOTTOMRIGHT", container, "BOTTOMRIGHT", 0, 0)
		else
			topDivider:SetPoint("TOPLEFT", container, "TOPLEFT", 0, 0)
			topDivider:SetPoint("TOPRIGHT", container, "TOPRIGHT", 0, 0)
		end
	end
end

local function ensureFrames()
	if container or not parentRef then
		return
	end

	container = CreateFrame("Frame", "oPanelLDBBar", parentRef)
	container:SetFrameStrata("LOW")
	container:SetFrameLevel(max(1, (parentRef:GetFrameLevel() or 1) + 4))
	-- Leave empty space click-through so double-clicking oPanel still toggles normally.
	container:EnableMouse(false)

	bgTex = container:CreateTexture(nil, "BACKGROUND")
	bgTex:SetAllPoints(container)
	bgTex:SetColorTexture(0, 0, 0, 0.35)
	bgTex:Hide()

	topDivider = container:CreateTexture(nil, "BORDER")
	topDivider:SetHeight(1)
	topDivider:SetPoint("TOPLEFT", container, "TOPLEFT", 0, 0)
	topDivider:SetPoint("TOPRIGHT", container, "TOPRIGHT", 0, 0)
	topDivider:SetColorTexture(1, 1, 1, 0.08)
	topDivider:Hide()

	emptyBtn = CreateFrame("Button", nil, container)
	emptyBtn:SetAllPoints(container)
	emptyBtn:EnableMouse(true)
	emptyBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	emptyBtn:SetScript("OnClick", onEmptyClick)
	emptyBtn.text = emptyBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	emptyBtn.text:SetPoint("CENTER", emptyBtn, "CENTER", 0, 0)
	emptyBtn.text:SetJustifyH("CENTER")
	emptyBtn.text:SetWordWrap(false)
	emptyBtn:Hide()

	for i = 1, SLOT_COUNT do
		local btn = CreateFrame("Button", nil, container)
		btn.slotIndex = i
		btn:EnableMouse(true)
		btn:RegisterForClicks("AnyUp")
		btn:SetScript("OnEnter", onSlotEnter)
		btn:SetScript("OnLeave", onSlotLeave)
		btn:SetScript("OnClick", onSlotClick)

		local icon = btn:CreateTexture(nil, "ARTWORK")
		icon:SetPoint("LEFT", btn, "LEFT", 0, 0)
		icon:Hide()
		btn.icon = icon

		local text = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		text:SetPoint("LEFT", btn, "LEFT", 0, 0)
		text:SetJustifyH("LEFT")
		text:SetWordWrap(false)
		btn.text = text

		btn:Hide()
		slotButtons[i] = btn
	end

	container:SetScript("OnSizeChanged", layoutSlotButtons)
end

--- Return extra bottom inset in pixels required by the LDB bar for a given panel slot.
--- @param slot string Panel slot name ("left", "center", or "right")
--- @return number inset Bottom padding offset in pixels (0 if disabled or slot uncovered)
function LDB.GetSlotBottomInset(slot)
	if getStyleVal("ldbEnabled") ~= true then
		return 0
	end
	if spanCoversSlot(getConfiguredSpan(), slot) then
		return getConfiguredHeight()
	end
	return 0
end

--- Return the height compensation added to oPanel so covered slots keep their configured height.
--- @param hasCenterDocked boolean Whether the center slot hosts an anchored window
--- @param hasRightDocked boolean Whether the right slot hosts an anchored window
--- @return number bonus Extra height in pixels to add to collapsed and expanded panel height
function LDB.GetPanelHeightBonus(hasCenterDocked, hasRightDocked)
	if getStyleVal("ldbEnabled") ~= true or getStyleVal("ldbRaisePanel") == false then
		return 0
	end
	local span = getConfiguredSpan()
	if spanCoversSlot(span, "left") or (hasCenterDocked and spanCoversSlot(span, "center")) or (hasRightDocked and spanCoversSlot(span, "right")) then
		return getConfiguredHeight()
	end
	return 0
end

--- Collect all registered LibDataBroker-1.1 data objects sorted alphabetically by display label.
--- @return table objects Array of { name = string, obj = table, display = string }
function LDB.GetAvailableObjects()
	local L = ns.L or {}
	local list = {}
	for i = 1, #BUILTIN_FEED_ORDER do
		local id = BUILTIN_FEED_ORDER[i]
		local builtin = BUILTIN_FEEDS[id]
		if builtin then
			list[#list + 1] = {
				name = id,
				obj = builtin,
				display = L[builtin.labelKey] or id,
			}
		end
	end

	local ldb = getLDB()
	if not ldb or not ldb.DataObjectIterator then
		return list
	end

	local externalList = {}
	for name, obj in ldb:DataObjectIterator() do
		if type(name) == "string" and type(obj) == "table" then
			local base = (type(obj.label) == "string" and obj.label ~= "") and obj.label or name
			local display = (obj.type == "launcher") and (base .. " [Launcher]") or base
			externalList[#externalList + 1] = {
				name = name,
				obj = obj,
				display = display,
			}
		end
	end
	table.sort(externalList, function(a, b)
		local al = string.lower(a.display)
		local bl = string.lower(b.display)
		if al == bl then
			return a.name < b.name
		end
		return al < bl
	end)
	for i = 1, #externalList do
		list[#list + 1] = externalList[i]
	end
	return list
end

--- Apply LDB bar visibility, layout, styling, and slot assignments.
function LDB.Apply()
	if not parentRef then
		return
	end
	if getStyleVal("ldbEnabled") ~= true then
		ensureLDBCallbacks(false)
		ensureBuiltinTracking(false)
		if container then
			container:Hide()
		end
		return
	end

	ensureFrames()
	if not container then
		return
	end
	ensureLDBCallbacks(true)
	applyContainerGeometry()

	local showBg = getStyleVal("ldbShowBg") == true
	if bgTex then
		if showBg then
			local bgR, bgG, bgB = ns.ParseHexRGB(getStyleVal("ldbBgColor"), ns.DEFAULTS and ns.DEFAULTS.ldbBgColor or "ff000000")
			local bgA = max(0, min(1, getStyleVal("ldbBgAlpha") or 0.35))
			bgTex:SetColorTexture(bgR, bgG, bgB, bgA)
			bgTex:Show()
			if topDivider then
				topDivider:Show()
			end
		else
			bgTex:Hide()
			if topDivider then
				topDivider:Hide()
			end
		end
	end

	for i = 1, #activeButtonsScratch do
		activeButtonsScratch[i] = nil
	end

	local ldb = getLDB()
	local barHeight = getConfiguredHeight()
	local fontSize = getConfiguredFontSize()
	local showIcons = getStyleVal("ldbShowIcons") ~= false
	local showLabels = getStyleVal("ldbShowLabels") == true
	local activeCount = 0
	local hasActiveBuiltin = false

	for i = 1, SLOT_COUNT do
		local btn = slotButtons[i]
		local objName = getStyleVal(getSlotKey(i))
		if type(objName) == "string" and objName ~= "" then
			slotAssignedNames[i] = objName

			local builtinObj = BUILTIN_FEEDS[objName]
			local obj = builtinObj or ((ldb and ldb.GetDataObjectByName) and ldb:GetDataObjectByName(objName) or nil)
			if obj then
				if builtinObj then
					hasActiveBuiltin = true
				end
				updateSlotButton(btn, objName, obj, barHeight, fontSize, showIcons, showLabels, nil)
				btn:Show()
				activeCount = activeCount + 1
				activeButtonsScratch[activeCount] = btn
			else
				btn.objName = objName
				btn.obj = nil
				btn:Hide()
			end
		else
			slotAssignedNames[i] = nil
			btn.objName = nil
			btn.obj = nil
			btn:Hide()
		end
	end

	ensureBuiltinTracking(hasActiveBuiltin)

	if activeCount > 0 then
		if emptyBtn then
			emptyBtn:Hide()
		end
		layoutSlotButtons()
	elseif emptyBtn then
		local L = ns.L or {}
		applyFontToFS(emptyBtn.text, max(6, min(14, fontSize)))
		emptyBtn.text:SetAlpha(0.65)
		emptyBtn.text:SetText(L.LDB_EMPTY_HINT or "LDB Feed enabled — click here to assign plugins")
		emptyBtn:Show()
	end

	container:Show()
end

--- Attach the LDB feed bar controller to the oPanel root frame.
--- @param parentFrame Frame The oPanel main frame
function LDB.Init(parentFrame)
	parentRef = parentFrame
end

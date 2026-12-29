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

local function getDB()
	return ns.db or ns.DEFAULTS
end

local function getStyleVal(key)
	if ns.GetStyleValue then
		return ns.GetStyleValue(key)
	end
	return getDB()[key]
end

local XPBar = {}
ns.XPBar = XPBar

local container = nil
local parentRef = nil
local restedBar = nil
local questBar = nil
local xpBar = nil
local bgTex = nil
local borderOverlay = nil
local borderEdges = nil
local tickFrame = nil
local ticks = {}
local textFrame = nil
local textFS = nil
local eventsRegistered = false
local questEventsRegistered = false
local questXPDirty = true
local questUpdatePending = false
local cachedQuestXP = 0
local cachedQuestCount = 0
local lastCurXP, lastMaxXP, lastRested, lastQuestXP, lastShowText, lastShown = nil, nil, nil, nil, nil, nil
local lastGeomFull, lastGeomW, lastGeomH, lastGeomX, lastGeomY, lastGeomOnTop
local textPartsScratch = {}
local restedTextColorCode = "|cff2e7dff"
local questTextColorCode = "|cffffd100"

local function rgbToColorPrefix(r, g, b)
	return string.format(
		"|cff%02x%02x%02x",
		floor((r or 1) * 255 + 0.5),
		floor((g or 1) * 255 + 0.5),
		floor((b or 1) * 255 + 0.5)
	)
end

local NUM_TICKS = 9

local XP_EVENTS = {
	"PLAYER_XP_UPDATE",
	"PLAYER_LEVEL_UP",
	"UPDATE_EXHAUSTION",
	"PLAYER_ENTERING_WORLD",
	"ENABLE_XP_GAIN",
	"DISABLE_XP_GAIN",
}

local QUEST_EVENTS = {
	"QUEST_LOG_UPDATE",
	"UNIT_QUEST_LOG_CHANGED",
	"QUEST_ACCEPTED",
	"QUEST_TURNED_IN",
	"QUEST_REMOVED",
}

local QUEST_DIRTY_EVENTS = {
	QUEST_LOG_UPDATE = true,
	UNIT_QUEST_LOG_CHANGED = true,
	QUEST_ACCEPTED = true,
	QUEST_TURNED_IN = true,
	QUEST_REMOVED = true,
	PLAYER_ENTERING_WORLD = true,
	PLAYER_LEVEL_UP = true,
}

local QUEST_COALESCE_EVENTS = {
	QUEST_LOG_UPDATE = true,
	UNIT_QUEST_LOG_CHANGED = true,
	QUEST_ACCEPTED = true,
	QUEST_TURNED_IN = true,
	QUEST_REMOVED = true,
}

local function flushQuestXPUpdate()
	questUpdatePending = false
	if questXPDirty then
		XPBar.Update()
	end
end

local function formatNumber(n)
	if BreakUpLargeNumbers then
		return BreakUpLargeNumbers(n)
	end
	return tostring(n)
end

local function isAtMaxOrDisabled(overrideLevel)
	local maxLevel = (GetMaxPlayerLevel and GetMaxPlayerLevel()) or 60
	local level = overrideLevel or (UnitLevel and UnitLevel("player")) or 1
	if level >= maxLevel then
		return true
	end
	if IsXPUserDisabled and IsXPUserDisabled() then
		return true
	end
	local maxXP = (UnitXPMax and UnitXPMax("player")) or 0
	return maxXP <= 0
end

local function setEventsEnabled(enabled)
	if not container then
		return
	end
	if enabled and not eventsRegistered then
		eventsRegistered = true
		for i = 1, #XP_EVENTS do
			pcall(container.RegisterEvent, container, XP_EVENTS[i])
		end
	elseif not enabled and (eventsRegistered or questEventsRegistered) then
		eventsRegistered = false
		questEventsRegistered = false
		container:UnregisterAllEvents()
	end
end

local function setQuestEventsEnabled(enabled)
	if not container then
		return
	end
	if enabled and not questEventsRegistered then
		questEventsRegistered = true
		for i = 1, #QUEST_EVENTS do
			pcall(container.RegisterEvent, container, QUEST_EVENTS[i])
		end
	elseif not enabled and questEventsRegistered then
		questEventsRegistered = false
		for i = 1, #QUEST_EVENTS do
			pcall(container.UnregisterEvent, container, QUEST_EVENTS[i])
		end
	end
end

local function getCompletedQuestXP()
	if not questXPDirty then
		return cachedQuestXP, cachedQuestCount
	end
	local totalXP, count = 0, 0
	if C_QuestLog and C_QuestLog.GetNumQuestLogEntries and C_QuestLog.GetInfo and GetQuestLogRewardXP then
		local numEntries = C_QuestLog.GetNumQuestLogEntries() or 0
		for i = 1, numEntries do
			local info = C_QuestLog.GetInfo(i)
			if info and not info.isHeader and not info.isHidden and not info.isTask and not info.isBounty and info.questID and info.questID > 0 then
				local questID = info.questID
				local isFailed = C_QuestLog.IsFailed and C_QuestLog.IsFailed(questID)
				if not isFailed then
					local ready = (C_QuestLog.ReadyForTurnIn and C_QuestLog.ReadyForTurnIn(questID))
						or (C_QuestLog.IsComplete and C_QuestLog.IsComplete(questID))
					if ready then
						local xp = GetQuestLogRewardXP(questID) or 0
						if xp > 0 then
							totalXP = totalXP + xp
							count = count + 1
						end
					end
				end
			end
		end
	end
	cachedQuestXP = totalXP
	cachedQuestCount = count
	questXPDirty = false
	return totalXP, count
end

local function onBarEnter(self)
	if not GameTooltip then
		return
	end
	local curXP = (UnitXP and UnitXP("player")) or 0
	local maxXP = (UnitXPMax and UnitXPMax("player")) or 0
	if maxXP <= 0 then
		return
	end
	local level = (UnitLevel and UnitLevel("player")) or 1
	local rested = (GetXPExhaustion and GetXPExhaustion()) or 0
	if not questEventsRegistered then
		questXPDirty = true
	end
	local questXP, questCount = getCompletedQuestXP()
	local pct = (curXP / maxXP) * 100
	local remaining = max(0, maxXP - curXP)
	local L = ns.L or {}

	local onTop = ns.IsPanelOnTop and ns.IsPanelOnTop() == true
	GameTooltip:SetOwner(self, onTop and "ANCHOR_BOTTOM" or "ANCHOR_TOP")
	GameTooltip:ClearLines()
	GameTooltip:AddLine(string.format(L.XP_TOOLTIP_TITLE or "Experience (Level %d)", level), 1, 0.82, 0)
	GameTooltip:AddDoubleLine(
		L.XP_TOOLTIP_CURRENT or "Current XP",
		string.format("%s / %s (%.1f%%)", formatNumber(curXP), formatNumber(maxXP), pct),
		0.85, 0.85, 0.85, 1, 1, 1
	)
	GameTooltip:AddDoubleLine(
		L.XP_TOOLTIP_REMAINING or "Remaining",
		string.format("%s (%.1f%%)", formatNumber(remaining), max(0, 100 - pct)),
		0.85, 0.85, 0.85, 1, 1, 1
	)
	if rested and rested > 0 then
		local restedPct = (rested / maxXP) * 100
		GameTooltip:AddDoubleLine(
			L.XP_TOOLTIP_RESTED or "Rested",
			string.format("+%s (%.0f%%)", formatNumber(rested), restedPct),
			0.85, 0.85, 0.85, 0.35, 0.65, 1
		)
	end
	if questXP and questXP > 0 then
		local questPct = (questXP / maxXP) * 100
		local questText
		if questCount == 1 then
			questText = string.format(L.XP_TOOLTIP_QUEST_SINGLE or "+%s (%.1f%%, 1 quest)", formatNumber(questXP), questPct)
		else
			questText = string.format(L.XP_TOOLTIP_QUEST_PLURAL or "+%s (%.1f%%, %d quests)", formatNumber(questXP), questPct, questCount)
		end
		GameTooltip:AddDoubleLine(
			L.XP_TOOLTIP_QUEST or "Completed Quests",
			questText,
			0.85, 0.85, 0.85, 1, 0.82, 0
		)
	end
	GameTooltip:Show()
end

local function onBarLeave()
	if GameTooltip then
		GameTooltip:Hide()
	end
end

local function getAlphaVal(key, fallback)
	local val = getStyleVal(key)
	if val == nil then
		val = fallback
	end
	return max(0, min(1, val))
end

local function getBorderRGBA()
	local brR, brG, brB = ns.ParseHexRGB(getStyleVal("xpBarBorderColor"), ns.DEFAULTS and ns.DEFAULTS.xpBarBorderColor or "ff000000")
	local brA = getAlphaVal("xpBarBorderAlpha", 0.95)
	return brR, brG, brB, brA
end

local function getTickRGBA()
	local tR, tG, tB = ns.ParseHexRGB(getStyleVal("xpBarTickColor"), ns.DEFAULTS and ns.DEFAULTS.xpBarTickColor or "ff000000")
	local tA = getAlphaVal("xpBarTickAlpha", 0.65)
	return tR, tG, tB, tA
end

local function getBorderSize()
	return max(1, min(6, floor((getStyleVal("xpBarBorderSize") or 1) + 0.5)))
end

local function applyBarStyleVisuals(width)
	local showBorder = (getStyleVal("xpBarBorderEnabled") == true)
	local brR, brG, brB, brA = getBorderRGBA()
	local size = getBorderSize()
	if borderOverlay and borderEdges then
		borderOverlay:ClearAllPoints()
		borderOverlay:SetPoint("TOPLEFT", container, "TOPLEFT", -size, size)
		borderOverlay:SetPoint("BOTTOMRIGHT", container, "BOTTOMRIGHT", size, -size)
		borderEdges[1]:SetHeight(size)
		borderEdges[2]:SetHeight(size)
		borderEdges[3]:SetWidth(size)
		borderEdges[4]:SetWidth(size)
		for i = 1, #borderEdges do
			borderEdges[i]:SetColorTexture(brR, brG, brB, brA)
			borderEdges[i]:SetShown(showBorder)
		end
	end

	restedBar:ClearAllPoints()
	restedBar:SetAllPoints(container)

	if questBar then
		questBar:ClearAllPoints()
		questBar:SetAllPoints(container)
	end

	xpBar:ClearAllPoints()
	xpBar:SetAllPoints(container)

	local showTicks = (getStyleVal("xpBarShowTicks") ~= false)
	if tickFrame then
		tickFrame:SetShown(showTicks)
		if showTicks then
			local tR, tG, tB, tA = getTickRGBA()
			local actualW = width or (container and container:GetWidth()) or 800
			local innerW = max(10, actualW)
			local step = innerW / (NUM_TICKS + 1)
			for i = 1, NUM_TICKS do
				local t = ticks[i]
				if t then
					t:SetColorTexture(tR, tG, tB, tA)
					t:ClearAllPoints()
					t:SetPoint("TOP", tickFrame, "TOPLEFT", floor(step * i + 0.5), 0)
					t:SetPoint("BOTTOM", tickFrame, "BOTTOMLEFT", floor(step * i + 0.5), 0)
				end
			end
		end
	end
end

local function buildXPText(level, curXP, maxXP, rested, questXP)
	for i = #textPartsScratch, 1, -1 do
		textPartsScratch[i] = nil
	end
	local L = ns.L or {}
	local n = 0

	if getStyleVal("xpBarTextLevel") == true then
		n = n + 1
		textPartsScratch[n] = string.format(L.XP_TEXT_LEVEL_FMT or "Lv %d", level)
	end

	local showCurMax = (getStyleVal("xpBarTextCurrentMax") ~= false)
	local showPct = (getStyleVal("xpBarTextPercent") ~= false)
	local pct = (curXP / maxXP) * 100
	if showCurMax and showPct then
		n = n + 1
		textPartsScratch[n] = string.format("%s / %s (%.1f%%)", formatNumber(curXP), formatNumber(maxXP), pct)
	elseif showCurMax then
		n = n + 1
		textPartsScratch[n] = string.format("%s / %s", formatNumber(curXP), formatNumber(maxXP))
	elseif showPct then
		n = n + 1
		textPartsScratch[n] = string.format("%.1f%%", pct)
	end

	if getStyleVal("xpBarTextRemaining") == true then
		n = n + 1
		textPartsScratch[n] = string.format(L.XP_TEXT_REMAINING_FMT or "%s left", formatNumber(max(0, maxXP - curXP)))
	end

	if getStyleVal("xpBarTextRested") ~= false and rested and rested > 0 then
		n = n + 1
		textPartsScratch[n] = restedTextColorCode
			.. string.format(L.XP_TEXT_RESTED_FMT or "R: +%s", formatNumber(rested))
			.. "|r"
	end

	if getStyleVal("xpBarTextQuest") ~= false and questXP and questXP > 0 then
		n = n + 1
		textPartsScratch[n] = questTextColorCode
			.. string.format(L.XP_TEXT_QUEST_FMT or "Q: +%s", formatNumber(questXP))
			.. "|r"
	end

	if n == 0 then
		return nil
	end
	return table.concat(textPartsScratch, " | ")
end

--- Update XP bar values and visibility from current player state.
--- @param overrideLevel number|nil Optional level from PLAYER_LEVEL_UP
function XPBar.Update(overrideLevel)
	local enabled = getStyleVal("xpBarEnabled") == true
	if not enabled then
		if container then
			setEventsEnabled(false)
			container:Hide()
		end
		lastShown = false
		return
	end
	if not container or not xpBar or not restedBar then
		return
	end
	setEventsEnabled(true)

	local showQuestBar = (getStyleVal("xpBarShowQuestXP") ~= false)
	local showText = (getStyleVal("xpBarShowText") ~= false)
	local showTextQuest = (getStyleVal("xpBarTextQuest") ~= false)
	local needQuestXP = showQuestBar or (showText and showTextQuest)
	setQuestEventsEnabled(needQuestXP)

	local hideAtMax = getStyleVal("xpBarHideAtMaxLevel") ~= false
	if hideAtMax and isAtMaxOrDisabled(overrideLevel) then
		container:Hide()
		lastShown = false
		return
	end

	local curXP = (UnitXP and UnitXP("player")) or 0
	local maxXP = (UnitXPMax and UnitXPMax("player")) or 1
	if maxXP <= 0 then
		maxXP = 1
		curXP = 0
	end
	local rested = (GetXPExhaustion and GetXPExhaustion()) or 0
	local questXP = needQuestXP and getCompletedQuestXP() or 0

	if lastShown == true and curXP == lastCurXP and maxXP == lastMaxXP and rested == lastRested and questXP == lastQuestXP and showText == lastShowText then
		return
	end
	lastCurXP = curXP
	lastMaxXP = maxXP
	lastRested = rested
	lastQuestXP = questXP
	lastShowText = showText
	lastShown = true

	xpBar:SetMinMaxValues(0, maxXP)
	xpBar:SetValue(min(curXP, maxXP))

	if questBar then
		questBar:SetMinMaxValues(0, maxXP)
		if showQuestBar and questXP > 0 then
			questBar:SetValue(min(curXP + questXP, maxXP))
			questBar:Show()
		else
			questBar:SetValue(0)
			questBar:Hide()
		end
	end

	restedBar:SetMinMaxValues(0, maxXP)
	if rested and rested > 0 then
		restedBar:SetValue(min(curXP + rested, maxXP))
		restedBar:Show()
	else
		restedBar:SetValue(0)
		restedBar:Hide()
	end

	if textFS then
		if showText then
			local level = overrideLevel or (UnitLevel and UnitLevel("player")) or 1
			local text = buildXPText(level, curXP, maxXP, rested, questXP)
			if text then
				textFS:SetText(text)
				textFS:Show()
			else
				textFS:Hide()
			end
		else
			textFS:Hide()
		end
	end

	container:Show()
end

local function ensureFrames()
	if container or not parentRef then
		return
	end

	container = CreateFrame("Frame", "oPanelXPBar", parentRef)
	container:SetFrameStrata("LOW")
	container:SetFrameLevel(max(1, (parentRef:GetFrameLevel() or 1) + 5))
	container:SetSize(800, 2)
	container:SetPoint("TOP", parentRef, "TOP", 0, -1)
	container:EnableMouse(true)

	bgTex = container:CreateTexture(nil, "BACKGROUND")
	bgTex:SetAllPoints(container)
	bgTex:SetColorTexture(0.04, 0.04, 0.06, 0.85)

	restedBar = CreateFrame("StatusBar", nil, container)
	restedBar:SetFrameLevel(container:GetFrameLevel() + 1)

	questBar = CreateFrame("StatusBar", nil, container)
	questBar:SetFrameLevel(container:GetFrameLevel() + 2)

	xpBar = CreateFrame("StatusBar", nil, container)
	xpBar:SetFrameLevel(container:GetFrameLevel() + 3)

	-- Crisp outward border overlay for bordered/segmented styles.
	borderOverlay = CreateFrame("Frame", nil, container)
	borderOverlay:SetPoint("TOPLEFT", container, "TOPLEFT", -1, 1)
	borderOverlay:SetPoint("BOTTOMRIGHT", container, "BOTTOMRIGHT", 1, -1)
	borderOverlay:SetFrameLevel(container:GetFrameLevel() + 4)

	local topEdge = borderOverlay:CreateTexture(nil, "OVERLAY")
	topEdge:SetColorTexture(0, 0, 0, 0.95)
	topEdge:SetHeight(1)
	topEdge:SetPoint("TOPLEFT", borderOverlay, "TOPLEFT", 0, 0)
	topEdge:SetPoint("TOPRIGHT", borderOverlay, "TOPRIGHT", 0, 0)

	local botEdge = borderOverlay:CreateTexture(nil, "OVERLAY")
	botEdge:SetColorTexture(0, 0, 0, 0.95)
	botEdge:SetHeight(1)
	botEdge:SetPoint("BOTTOMLEFT", borderOverlay, "BOTTOMLEFT", 0, 0)
	botEdge:SetPoint("BOTTOMRIGHT", borderOverlay, "BOTTOMRIGHT", 0, 0)

	local leftEdge = borderOverlay:CreateTexture(nil, "OVERLAY")
	leftEdge:SetColorTexture(0, 0, 0, 0.95)
	leftEdge:SetWidth(1)
	leftEdge:SetPoint("TOPLEFT", borderOverlay, "TOPLEFT", 0, 0)
	leftEdge:SetPoint("BOTTOMLEFT", borderOverlay, "BOTTOMLEFT", 0, 0)

	local rightEdge = borderOverlay:CreateTexture(nil, "OVERLAY")
	rightEdge:SetColorTexture(0, 0, 0, 0.95)
	rightEdge:SetWidth(1)
	rightEdge:SetPoint("TOPRIGHT", borderOverlay, "TOPRIGHT", 0, 0)
	rightEdge:SetPoint("BOTTOMRIGHT", borderOverlay, "BOTTOMRIGHT", 0, 0)

	borderEdges = { topEdge, botEdge, leftEdge, rightEdge }

	tickFrame = CreateFrame("Frame", nil, container)
	tickFrame:SetAllPoints(container)
	tickFrame:SetFrameLevel(container:GetFrameLevel() + 5)
	for i = 1, NUM_TICKS do
		local t = tickFrame:CreateTexture(nil, "OVERLAY")
		t:SetColorTexture(0, 0, 0, 0.65)
		t:SetWidth(1)
		ticks[i] = t
	end

	textFrame = CreateFrame("Frame", nil, container)
	textFrame:SetAllPoints(container)
	textFrame:SetFrameLevel(container:GetFrameLevel() + 6)

	textFS = textFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	textFS:SetPoint("CENTER", textFrame, "CENTER", 0, 0)
	textFS:SetJustifyH("CENTER")
	textFS:SetJustifyV("MIDDLE")
	textFS:SetTextColor(1, 1, 1, 0.95)
	textFS:Hide()

	container:SetScript("OnEvent", function(_, event, arg1)
		if (event == "PLAYER_XP_UPDATE" or event == "UNIT_QUEST_LOG_CHANGED") and arg1 and arg1 ~= "player" then
			return
		end
		if QUEST_DIRTY_EVENTS[event] then
			questXPDirty = true
		end
		if QUEST_COALESCE_EVENTS[event] and C_Timer and C_Timer.After then
			if not questUpdatePending then
				questUpdatePending = true
				C_Timer.After(0, flushQuestXPUpdate)
			end
			return
		end
		XPBar.Update(event == "PLAYER_LEVEL_UP" and arg1 or nil)
	end)
	container:SetScript("OnEnter", onBarEnter)
	container:SetScript("OnLeave", onBarLeave)
	container:SetScript("OnSizeChanged", function(_, w)
		if w and w > 0 and getStyleVal("xpBarShowTicks") ~= false then
			applyBarStyleVisuals(w)
		end
	end)
end

--- Apply XP bar size, position, texture, style, and colors on oPanel's top border.
function XPBar.Apply()
	if not parentRef then
		return
	end
	if getStyleVal("xpBarEnabled") ~= true then
		if container then
			setEventsEnabled(false)
			container:Hide()
		end
		lastShown = false
		return
	end
	ensureFrames()
	if not container or not xpBar or not restedBar then
		return
	end
	lastCurXP, lastMaxXP, lastRested, lastQuestXP, lastShowText, lastShown = nil, nil, nil, nil, nil, nil
	questXPDirty = true
	local fullWidth = getStyleVal("xpBarFullWidth") == true
	local width = max(120, min(1200, floor((getStyleVal("xpBarWidth") or 800) + 0.5)))
	local height = max(1, min(16, floor((getStyleVal("xpBarHeight") or 2) + 0.5)))
	local offsetX = floor((getStyleVal("xpBarOffsetX") or 0) + 0.5)
	local offsetY = floor((getStyleVal("xpBarOffsetY") or -1) + 0.5)

	local onTop = ns.IsPanelOnTop and ns.IsPanelOnTop() == true
	if lastGeomFull ~= fullWidth
		or lastGeomW ~= width
		or lastGeomH ~= height
		or lastGeomX ~= offsetX
		or lastGeomY ~= offsetY
		or lastGeomOnTop ~= onTop then
		lastGeomFull = fullWidth
		lastGeomW = width
		lastGeomH = height
		lastGeomX = offsetX
		lastGeomY = offsetY
		lastGeomOnTop = onTop
		local anchorEdge = onTop and "BOTTOM" or "TOP"
		local anchorY = onTop and -offsetY or offsetY
		container:ClearAllPoints()
		container:SetHeight(height)
		if fullWidth then
			container:SetPoint("LEFT", UIParent, "LEFT", 0, 0)
			container:SetPoint("RIGHT", UIParent, "RIGHT", 0, 0)
			container:SetPoint(anchorEdge, parentRef, anchorEdge, 0, anchorY)
		else
			container:SetWidth(width)
			container:SetPoint(anchorEdge, parentRef, anchorEdge, offsetX, anchorY)
		end
	end

	local rawTex = getStyleVal("xpBarTexture")
	local tex = (type(rawTex) == "string" and rawTex ~= "") and rawTex or (ns.DEFAULTS and ns.DEFAULTS.xpBarTexture) or "Interface\\TargetingFrame\\UI-StatusBar"
	xpBar:SetStatusBarTexture(tex)
	restedBar:SetStatusBarTexture(tex)
	if questBar then
		questBar:SetStatusBarTexture(tex)
	end

	local xpR, xpG, xpB = ns.ParseHexRGB(getStyleVal("xpBarColor"), ns.DEFAULTS and ns.DEFAULTS.xpBarColor or "ffa335ee")
	local xpA = max(0.1, getAlphaVal("xpBarAlpha", 0.95))
	xpBar:SetStatusBarColor(xpR, xpG, xpB, xpA)

	local restR, restG, restB = ns.ParseHexRGB(getStyleVal("xpBarRestedColor"), ns.DEFAULTS and ns.DEFAULTS.xpBarRestedColor or "ff2e7dff")
	local restA = max(0.1, getAlphaVal("xpBarRestedAlpha", 0.55))
	restedBar:SetStatusBarColor(restR, restG, restB, restA)

	local qR, qG, qB = ns.ParseHexRGB(getStyleVal("xpBarQuestColor"), ns.DEFAULTS and ns.DEFAULTS.xpBarQuestColor or "ffffd100")
	if questBar then
		local qA = max(0.1, getAlphaVal("xpBarQuestAlpha", 0.85))
		questBar:SetStatusBarColor(qR, qG, qB, qA)
	end

	if getStyleVal("xpBarTextUseBarColors") ~= false then
		restedTextColorCode = rgbToColorPrefix(restR, restG, restB)
		questTextColorCode = rgbToColorPrefix(qR, qG, qB)
	else
		local rtR, rtG, rtB = ns.ParseHexRGB(
			getStyleVal("xpBarRestedTextColor"),
			ns.DEFAULTS and ns.DEFAULTS.xpBarRestedTextColor or "ff2e7dff"
		)
		local qtR, qtG, qtB = ns.ParseHexRGB(
			getStyleVal("xpBarQuestTextColor"),
			ns.DEFAULTS and ns.DEFAULTS.xpBarQuestTextColor or "ffffd100"
		)
		restedTextColorCode = rgbToColorPrefix(rtR, rtG, rtB)
		questTextColorCode = rgbToColorPrefix(qtR, qtG, qtB)
	end

	if bgTex then
		local bgR, bgG, bgB = ns.ParseHexRGB(getStyleVal("xpBarBgColor"), ns.DEFAULTS and ns.DEFAULTS.xpBarBgColor or "ff0a0a0f")
		local bgA = getAlphaVal("xpBarBgAlpha", 0.85)
		bgTex:SetColorTexture(bgR, bgG, bgB, bgA)
	end

	local effectiveW = fullWidth and ((UIParent and UIParent:GetWidth()) or container:GetWidth() or width) or width
	applyBarStyleVisuals(effectiveW)

	if textFS then
		local fontSize = max(7, min(14, floor((getStyleVal("xpBarFontSize") or 8) + 0.5)))
		local fallbackFont = (GameFontNormalSmall and GameFontNormalSmall.GetFont and select(1, GameFontNormalSmall:GetFont())) or STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
		local customFont = getStyleVal("xpBarFont")
		local fontPath = (type(customFont) == "string" and customFont ~= "" and customFont ~= "default") and customFont or fallbackFont
		local applied = textFS:SetFont(fontPath, fontSize, "OUTLINE")
		if applied == false and fallbackFont and fontPath ~= fallbackFont then
			textFS:SetFont(fallbackFont, fontSize, "OUTLINE")
		end
		local txtR, txtG, txtB = ns.ParseHexRGB(getStyleVal("xpBarTextColor"), ns.DEFAULTS and ns.DEFAULTS.xpBarTextColor or "ffffffff")
		textFS:SetTextColor(txtR, txtG, txtB, 0.95)
	end

	XPBar.Update()
end

--- Create and attach the centered experience bar to the top border of oPanel.
--- @param parentFrame Frame The oPanel main frame
function XPBar.Init(parentFrame)
	if parentRef or not parentFrame then
		return
	end
	parentRef = parentFrame
	XPBar.Apply()
end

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
local L = ns.L

local DEFAULTS = {
	collapsedHeight = 58,
	expandedHeight = 180,
	animationDuration = 0.35,
	chatWidth = 460,
	resizeViewport = true,
	hideChatChrome = true,
	hideChatScrollbars = true,
	combatLogAnchor = "left",
	undockCombatLog = false,
	chatFrame4Anchor = "left",
	damageMeterProvider = "auto",
	damageMeterAnchor = "none",
	hideDamageMeterBackground = true,
	damageMeterCompactCollapsed = false,
	damageMeterHeaderColor = "ffa335ee",
	startExpanded = true,
	editBoxOnTop = true,
	hideBlizzardArtBar = true,

	panelBgTexture = "Interface\\ChatFrame\\ChatFrameBackground",
	panelBgColor = "ff000000",
	panelBgAlpha = 1.0,
	panelBorderTexture = "Interface\\Tooltips\\UI-Tooltip-Border",
	panelBorderSize = 10,
	panelBorderColor = "ff000000",
	panelBorderAlpha = 1.0,
	panelGradientEnabled = true,
	panelGradientTexture = "Interface\\ChatFrame\\ChatFrameBackground",
	panelGradientTopColor = "ff404059",
	panelGradientTopAlpha = 1.0,
	panelGradientBottomColor = "ff1a1a1a",
	panelGradientBottomAlpha = 0.0,

	enableFaneTabs = true,
	tabFont = "default",
	tabFontSize = 10,
	tabActiveColor = "ffa335ee",
	tabHoverColor = "ffa335ee",
	tabInactiveColor = "ffffffff",
	tabAlertColor = "ffff0000",
	tabBgTexture = "Interface\\ChatFrame\\ChatFrameBackground",
	tabBgColor = "ff000000",
	tabBgAlpha = 0.5,
	tabBgShape = "rounded_top",
	tabBgWidth = 6,

	xpBarEnabled = true,
	xpBarFullWidth = false,
	xpBarWidth = 800,
	xpBarHeight = 2,
	xpBarOffsetX = 0,
	xpBarOffsetY = -1,
	xpBarTexture = "Interface\\TargetingFrame\\UI-StatusBar",
	xpBarColor = "ffa335ee",
	xpBarAlpha = 0.95,
	xpBarRestedColor = "ff2e7dff",
	xpBarRestedAlpha = 0.55,
	xpBarShowQuestXP = true,
	xpBarQuestColor = "ffffd100",
	xpBarQuestAlpha = 0.85,
	xpBarBgColor = "ff0a0a0f",
	xpBarBgAlpha = 0.85,
	xpBarBorderEnabled = false,
	xpBarBorderColor = "ff000000",
	xpBarBorderAlpha = 0.95,
	xpBarBorderSize = 1,
	xpBarShowTicks = true,
	xpBarTickColor = "ff000000",
	xpBarTickAlpha = 0.65,
	xpBarShowText = true,
	xpBarTextLevel = false,
	xpBarTextCurrentMax = true,
	xpBarTextPercent = true,
	xpBarTextRemaining = false,
	xpBarTextRested = true,
	xpBarTextQuest = true,
	xpBarFont = "default",
	xpBarFontSize = 8,
	xpBarTextColor = "ffffffff",
	xpBarTextUseBarColors = true,
	xpBarRestedTextColor = "ff2e7dff",
	xpBarQuestTextColor = "ffffd100",
	xpBarHideAtMaxLevel = true,
}

local ANCHOR_OPTIONS = {
	{ value = "none", label = "ANCHOR_NONE" },
	{ value = "left", label = "ANCHOR_LEFT" },
	{ value = "center", label = "ANCHOR_CENTER" },
	{ value = "right", label = "ANCHOR_RIGHT" },
}

local TAB_BG_SHAPE_OPTIONS = {
	{ value = "square", label = "TAB_SHAPE_SQUARE" },
	{ value = "rounded_top", label = "TAB_SHAPE_ROUNDED_TOP" },
	{ value = "rounded", label = "TAB_SHAPE_ROUNDED" },
}

local BUILTIN_STATUSBARS = {
	{ value = "Interface\\TargetingFrame\\UI-StatusBar", label = "MEDIA_BAR_BLIZZARD" },
	{ value = "Interface\\Buttons\\WHITE8x8", label = "MEDIA_BG_WHITE8X8" },
	{ value = "Interface\\PaperDollInfoFrame\\UI-Character-Skills-Bar", label = "MEDIA_BAR_SKILLS" },
	{ value = "Interface\\RaidFrame\\Raid-Bar-Hp-Fill", label = "MEDIA_BAR_RAID" },
}

local BUILTIN_BACKGROUNDS = {
	{ value = "Interface\\ChatFrame\\ChatFrameBackground", label = "MEDIA_BG_SOLID" },
	{ value = "Interface\\Buttons\\WHITE8x8", label = "MEDIA_BG_WHITE8X8" },
	{ value = "Interface\\DialogFrame\\UI-DialogBox-Background", label = "MEDIA_BG_DIALOG" },
	{ value = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark", label = "MEDIA_BG_DIALOG_DARK" },
	{ value = "Interface\\CharacterFrame\\UI-Party-Background", label = "MEDIA_BG_PARTY" },
	{ value = "Interface\\Buttons\\UI-SliderBar-Background", label = "MEDIA_BG_SLIDER" },
}

local BUILTIN_BORDERS = {
	{ value = "none", label = "MEDIA_NONE" },
	{ value = "Interface\\Tooltips\\UI-Tooltip-Border", label = "MEDIA_BORDER_TOOLTIP" },
	{ value = "Interface\\DialogFrame\\UI-DialogBox-Border", label = "MEDIA_BORDER_DIALOG" },
	{ value = "Interface\\DialogFrame\\UI-DialogBox-Gold-Border", label = "MEDIA_BORDER_DIALOG_GOLD" },
	{ value = "Interface\\AchievementFrame\\UI-Achievement-WoodBorder", label = "MEDIA_BORDER_WOOD" },
	{ value = "Interface\\Buttons\\WHITE8x8", label = "MEDIA_BORDER_SOLID" },
}

local BUILTIN_TAB_BACKGROUNDS = {
	{ value = "none", label = "MEDIA_NONE" },
	{ value = "Interface\\ChatFrame\\ChatFrameBackground", label = "MEDIA_BG_SOLID" },
	{ value = "Interface\\Buttons\\WHITE8x8", label = "MEDIA_BG_WHITE8X8" },
	{ value = "Interface\\DialogFrame\\UI-DialogBox-Background", label = "MEDIA_BG_DIALOG" },
	{ value = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark", label = "MEDIA_BG_DIALOG_DARK" },
	{ value = "Interface\\CharacterFrame\\UI-Party-Background", label = "MEDIA_BG_PARTY" },
	{ value = "Interface\\Buttons\\UI-SliderBar-Background", label = "MEDIA_BG_SLIDER" },
}

local BUILTIN_FONTS = {
	{ value = "default", label = "MEDIA_DEFAULT" },
	{ value = "Fonts\\FRIZQT__.TTF", label = "MEDIA_FONT_FRIZQT" },
	{ value = "Fonts\\ARIALN.TTF", label = "MEDIA_FONT_ARIALN" },
	{ value = "Fonts\\MORPHEUS.TTF", label = "MEDIA_FONT_MORPHEUS" },
	{ value = "Fonts\\skurri.TTF", label = "MEDIA_FONT_SKURRI" },
}

local function formatPixels(value)
	return string.format("%d px", math.floor(value + 0.5))
end

local function formatSeconds(value)
	return string.format("%.2fs", value)
end

local function formatPercent(value)
	return string.format("%d%%", math.floor(value * 100 + 0.5))
end

local function formatPoints(value)
	return string.format("%d", math.floor(value + 0.5))
end

local function formatSignedPixels(value)
	local rounded = math.floor(value + 0.5)
	if rounded > 0 then
		return string.format("+%d px", rounded)
	end
	return string.format("%d px", rounded)
end

local OPTION_SCHEMA = {
	{ kind = "header", label = "SEC_GENERAL" },
	{
		key = "collapsedHeight",
		kind = "slider",
		min = 24,
		max = 300,
		step = 1,
		label = "OPT_COLLAPSED_HEIGHT",
		tooltip = "OPT_COLLAPSED_HEIGHT_TOOLTIP",
		formatter = formatPixels,
	},
	{
		key = "expandedHeight",
		kind = "slider",
		min = 60,
		max = 500,
		step = 1,
		label = "OPT_EXPANDED_HEIGHT",
		tooltip = "OPT_EXPANDED_HEIGHT_TOOLTIP",
		formatter = formatPixels,
	},
	{
		key = "animationDuration",
		kind = "slider",
		min = 0,
		max = 1.0,
		step = 0.05,
		label = "OPT_ANIMATION_DURATION",
		tooltip = "OPT_ANIMATION_DURATION_TOOLTIP",
		formatter = formatSeconds,
	},
	{
		key = "startExpanded",
		kind = "checkbox",
		label = "OPT_START_EXPANDED",
		tooltip = "OPT_START_EXPANDED_TOOLTIP",
	},
	{
		key = "resizeViewport",
		kind = "checkbox",
		label = "OPT_RESIZE_VIEWPORT",
		tooltip = "OPT_RESIZE_VIEWPORT_TOOLTIP",
	},
	{
		key = "hideBlizzardArtBar",
		kind = "checkbox",
		label = "OPT_HIDE_BLIZZARD_ART_BAR",
		tooltip = "OPT_HIDE_BLIZZARD_ART_BAR_TOOLTIP",
	},

	{ kind = "header", label = "SEC_CHAT" },
	{
		key = "enableFaneTabs",
		kind = "checkbox",
		apply = "tab",
		label = "OPT_FANE_TABS",
		tooltip = "OPT_FANE_TABS_TOOLTIP",
	},
	{
		key = "chatWidth",
		kind = "slider",
		min = 250,
		max = 900,
		step = 10,
		label = "OPT_CHAT_WIDTH",
		tooltip = "OPT_CHAT_WIDTH_TOOLTIP",
		formatter = formatPixels,
	},
	{
		key = "editBoxOnTop",
		kind = "checkbox",
		label = "OPT_EDITBOX_ON_TOP",
		tooltip = "OPT_EDITBOX_ON_TOP_TOOLTIP",
	},
	{
		key = "hideChatChrome",
		kind = "checkbox",
		label = "OPT_HIDE_CHAT_CHROME",
		tooltip = "OPT_HIDE_CHAT_CHROME_TOOLTIP",
	},
	{
		key = "hideChatScrollbars",
		kind = "checkbox",
		label = "OPT_HIDE_CHAT_SCROLLBARS",
		tooltip = "OPT_HIDE_CHAT_SCROLLBARS_TOOLTIP",
	},
	{
		key = "undockCombatLog",
		kind = "checkbox",
		label = "OPT_UNDOCK_COMBAT_LOG",
		tooltip = "OPT_UNDOCK_COMBAT_LOG_TOOLTIP",
	},
	{
		key = "combatLogAnchor",
		kind = "dropdown",
		options = ANCHOR_OPTIONS,
		label = "OPT_COMBAT_LOG_ANCHOR",
		tooltip = "OPT_COMBAT_LOG_ANCHOR_TOOLTIP",
	},
	{
		key = "chatFrame4Anchor",
		kind = "dropdown",
		options = ANCHOR_OPTIONS,
		label = "OPT_CHATFRAME4_ANCHOR",
		tooltip = "OPT_CHATFRAME4_ANCHOR_TOOLTIP",
	},
}

local STYLING_SCHEMA = {
	{ kind = "header", label = "SEC_PANEL_STYLE" },
	{
		key = "panelBgTexture",
		kind = "media",
		apply = "panel",
		builtins = BUILTIN_BACKGROUNDS,
		lsmTypes = { "background", "statusbar" },
		label = "OPT_PANEL_BG_TEXTURE",
		tooltip = "OPT_PANEL_BG_TEXTURE_TOOLTIP",
	},
	{
		key = "panelBgColor",
		kind = "color",
		apply = "panel",
		label = "OPT_PANEL_BG_COLOR",
		tooltip = "OPT_PANEL_BG_COLOR_TOOLTIP",
	},
	{
		key = "panelBgAlpha",
		kind = "slider",
		apply = "panel",
		min = 0,
		max = 1.0,
		step = 0.05,
		label = "OPT_PANEL_BG_ALPHA",
		tooltip = "OPT_PANEL_BG_ALPHA_TOOLTIP",
		formatter = formatPercent,
	},
	{
		key = "panelBorderTexture",
		kind = "media",
		apply = "panel",
		builtins = BUILTIN_BORDERS,
		lsmTypes = { "border" },
		label = "OPT_PANEL_BORDER_TEXTURE",
		tooltip = "OPT_PANEL_BORDER_TEXTURE_TOOLTIP",
	},
	{
		key = "panelBorderSize",
		kind = "slider",
		apply = "panel",
		min = 1,
		max = 32,
		step = 1,
		label = "OPT_PANEL_BORDER_SIZE",
		tooltip = "OPT_PANEL_BORDER_SIZE_TOOLTIP",
		formatter = formatPixels,
	},
	{
		key = "panelBorderColor",
		kind = "color",
		apply = "panel",
		label = "OPT_PANEL_BORDER_COLOR",
		tooltip = "OPT_PANEL_BORDER_COLOR_TOOLTIP",
	},
	{
		key = "panelBorderAlpha",
		kind = "slider",
		apply = "panel",
		min = 0,
		max = 1.0,
		step = 0.05,
		label = "OPT_PANEL_BORDER_ALPHA",
		tooltip = "OPT_PANEL_BORDER_ALPHA_TOOLTIP",
		formatter = formatPercent,
	},
	{
		key = "panelGradientEnabled",
		kind = "checkbox",
		apply = "panel",
		label = "OPT_PANEL_GRADIENT_ENABLED",
		tooltip = "OPT_PANEL_GRADIENT_ENABLED_TOOLTIP",
	},
	{
		key = "panelGradientTexture",
		kind = "media",
		apply = "panel",
		builtins = BUILTIN_BACKGROUNDS,
		lsmTypes = { "background", "statusbar" },
		label = "OPT_PANEL_GRADIENT_TEXTURE",
		tooltip = "OPT_PANEL_GRADIENT_TEXTURE_TOOLTIP",
	},
	{
		key = "panelGradientTopColor",
		kind = "color",
		apply = "panel",
		label = "OPT_PANEL_GRADIENT_TOP_COLOR",
		tooltip = "OPT_PANEL_GRADIENT_TOP_COLOR_TOOLTIP",
	},
	{
		key = "panelGradientTopAlpha",
		kind = "slider",
		apply = "panel",
		min = 0,
		max = 1.0,
		step = 0.05,
		label = "OPT_PANEL_GRADIENT_TOP_ALPHA",
		tooltip = "OPT_PANEL_GRADIENT_TOP_ALPHA_TOOLTIP",
		formatter = formatPercent,
	},
	{
		key = "panelGradientBottomColor",
		kind = "color",
		apply = "panel",
		label = "OPT_PANEL_GRADIENT_BOTTOM_COLOR",
		tooltip = "OPT_PANEL_GRADIENT_BOTTOM_COLOR_TOOLTIP",
	},
	{
		key = "panelGradientBottomAlpha",
		kind = "slider",
		apply = "panel",
		min = 0,
		max = 1.0,
		step = 0.05,
		label = "OPT_PANEL_GRADIENT_BOTTOM_ALPHA",
		tooltip = "OPT_PANEL_GRADIENT_BOTTOM_ALPHA_TOOLTIP",
		formatter = formatPercent,
	},

	{ kind = "header", label = "SEC_TAB_STYLE" },
	{
		key = "tabFont",
		kind = "media",
		apply = "tab",
		builtins = BUILTIN_FONTS,
		lsmTypes = { "font" },
		label = "OPT_TAB_FONT",
		tooltip = "OPT_TAB_FONT_TOOLTIP",
	},
	{
		key = "tabFontSize",
		kind = "slider",
		apply = "tab",
		min = 8,
		max = 20,
		step = 1,
		label = "OPT_TAB_FONT_SIZE",
		tooltip = "OPT_TAB_FONT_SIZE_TOOLTIP",
		formatter = formatPoints,
	},
	{
		key = "tabActiveColor",
		kind = "color",
		apply = "tab",
		label = "OPT_TAB_ACTIVE_COLOR",
		tooltip = "OPT_TAB_ACTIVE_COLOR_TOOLTIP",
	},
	{
		key = "tabHoverColor",
		kind = "color",
		apply = "tab",
		label = "OPT_TAB_HOVER_COLOR",
		tooltip = "OPT_TAB_HOVER_COLOR_TOOLTIP",
	},
	{
		key = "tabInactiveColor",
		kind = "color",
		apply = "tab",
		label = "OPT_TAB_INACTIVE_COLOR",
		tooltip = "OPT_TAB_INACTIVE_COLOR_TOOLTIP",
	},
	{
		key = "tabAlertColor",
		kind = "color",
		apply = "tab",
		label = "OPT_TAB_ALERT_COLOR",
		tooltip = "OPT_TAB_ALERT_COLOR_TOOLTIP",
	},
	{
		key = "tabBgTexture",
		kind = "media",
		apply = "tab",
		builtins = BUILTIN_TAB_BACKGROUNDS,
		lsmTypes = { "background", "statusbar" },
		label = "OPT_TAB_BG_TEXTURE",
		tooltip = "OPT_TAB_BG_TEXTURE_TOOLTIP",
	},
	{
		key = "tabBgShape",
		kind = "dropdown",
		apply = "tab",
		preview = true,
		options = TAB_BG_SHAPE_OPTIONS,
		label = "OPT_TAB_BG_SHAPE",
		tooltip = "OPT_TAB_BG_SHAPE_TOOLTIP",
	},
	{
		key = "tabBgWidth",
		kind = "slider",
		apply = "tab",
		min = -20,
		max = 40,
		step = 2,
		label = "OPT_TAB_BG_WIDTH",
		tooltip = "OPT_TAB_BG_WIDTH_TOOLTIP",
		formatter = formatSignedPixels,
	},
	{
		key = "tabBgColor",
		kind = "color",
		apply = "tab",
		label = "OPT_TAB_BG_COLOR",
		tooltip = "OPT_TAB_BG_COLOR_TOOLTIP",
	},
	{
		key = "tabBgAlpha",
		kind = "slider",
		apply = "tab",
		min = 0,
		max = 1.0,
		step = 0.05,
		label = "OPT_TAB_BG_ALPHA",
		tooltip = "OPT_TAB_BG_ALPHA_TOOLTIP",
		formatter = formatPercent,
	},
}

local XP_BAR_SCHEMA = {
	{ kind = "header", label = "SEC_XP_BAR" },
	{
		key = "xpBarEnabled",
		kind = "checkbox",
		apply = "xpbar",
		label = "OPT_XP_BAR_ENABLED",
		tooltip = "OPT_XP_BAR_ENABLED_TOOLTIP",
	},
	{
		key = "xpBarHideAtMaxLevel",
		kind = "checkbox",
		apply = "xpbar",
		label = "OPT_XP_BAR_HIDE_MAX",
		tooltip = "OPT_XP_BAR_HIDE_MAX_TOOLTIP",
	},
	{
		key = "xpBarFullWidth",
		kind = "checkbox",
		apply = "xpbar",
		label = "OPT_XP_BAR_FULL_WIDTH",
		tooltip = "OPT_XP_BAR_FULL_WIDTH_TOOLTIP",
	},
	{
		key = "xpBarWidth",
		kind = "slider",
		apply = "xpbar",
		min = 120,
		max = 1200,
		step = 10,
		label = "OPT_XP_BAR_WIDTH",
		tooltip = "OPT_XP_BAR_WIDTH_TOOLTIP",
		formatter = formatPixels,
	},
	{
		key = "xpBarHeight",
		kind = "slider",
		apply = "xpbar",
		min = 1,
		max = 16,
		step = 1,
		label = "OPT_XP_BAR_HEIGHT",
		tooltip = "OPT_XP_BAR_HEIGHT_TOOLTIP",
		formatter = formatPixels,
	},
	{
		key = "xpBarOffsetX",
		kind = "slider",
		apply = "xpbar",
		min = -400,
		max = 400,
		step = 2,
		label = "OPT_XP_BAR_OFFSET_X",
		tooltip = "OPT_XP_BAR_OFFSET_X_TOOLTIP",
		formatter = formatSignedPixels,
	},
	{
		key = "xpBarOffsetY",
		kind = "slider",
		apply = "xpbar",
		min = -30,
		max = 30,
		step = 1,
		label = "OPT_XP_BAR_OFFSET_Y",
		tooltip = "OPT_XP_BAR_OFFSET_Y_TOOLTIP",
		formatter = formatSignedPixels,
	},
	{ kind = "header", label = "SEC_XP_BAR_STYLE" },
	{
		key = "xpBarTexture",
		kind = "media",
		apply = "xpbar",
		builtins = BUILTIN_STATUSBARS,
		lsmTypes = { "statusbar", "background" },
		label = "OPT_XP_BAR_TEXTURE",
		tooltip = "OPT_XP_BAR_TEXTURE_TOOLTIP",
	},
	{
		key = "xpBarColor",
		kind = "color",
		apply = "xpbar",
		label = "OPT_XP_BAR_COLOR",
		tooltip = "OPT_XP_BAR_COLOR_TOOLTIP",
	},
	{
		key = "xpBarAlpha",
		kind = "slider",
		apply = "xpbar",
		min = 0.1,
		max = 1.0,
		step = 0.05,
		label = "OPT_XP_BAR_ALPHA",
		tooltip = "OPT_XP_BAR_ALPHA_TOOLTIP",
		formatter = formatPercent,
	},
	{
		key = "xpBarRestedColor",
		kind = "color",
		apply = "xpbar",
		label = "OPT_XP_BAR_RESTED_COLOR",
		tooltip = "OPT_XP_BAR_RESTED_COLOR_TOOLTIP",
	},
	{
		key = "xpBarRestedAlpha",
		kind = "slider",
		apply = "xpbar",
		min = 0.1,
		max = 1.0,
		step = 0.05,
		label = "OPT_XP_BAR_RESTED_ALPHA",
		tooltip = "OPT_XP_BAR_RESTED_ALPHA_TOOLTIP",
		formatter = formatPercent,
	},
	{
		key = "xpBarShowQuestXP",
		kind = "checkbox",
		apply = "xpbar",
		label = "OPT_XP_BAR_SHOW_QUEST",
		tooltip = "OPT_XP_BAR_SHOW_QUEST_TOOLTIP",
	},
	{
		key = "xpBarQuestColor",
		kind = "color",
		apply = "xpbar",
		label = "OPT_XP_BAR_QUEST_COLOR",
		tooltip = "OPT_XP_BAR_QUEST_COLOR_TOOLTIP",
	},
	{
		key = "xpBarQuestAlpha",
		kind = "slider",
		apply = "xpbar",
		min = 0.1,
		max = 1.0,
		step = 0.05,
		label = "OPT_XP_BAR_QUEST_ALPHA",
		tooltip = "OPT_XP_BAR_QUEST_ALPHA_TOOLTIP",
		formatter = formatPercent,
	},
	{
		key = "xpBarBgColor",
		kind = "color",
		apply = "xpbar",
		label = "OPT_XP_BAR_BG_COLOR",
		tooltip = "OPT_XP_BAR_BG_COLOR_TOOLTIP",
	},
	{
		key = "xpBarBgAlpha",
		kind = "slider",
		apply = "xpbar",
		min = 0,
		max = 1.0,
		step = 0.05,
		label = "OPT_XP_BAR_BG_ALPHA",
		tooltip = "OPT_XP_BAR_BG_ALPHA_TOOLTIP",
		formatter = formatPercent,
	},
	{
		key = "xpBarBorderEnabled",
		kind = "checkbox",
		apply = "xpbar",
		label = "OPT_XP_BAR_BORDER_ENABLED",
		tooltip = "OPT_XP_BAR_BORDER_ENABLED_TOOLTIP",
	},
	{
		key = "xpBarBorderColor",
		kind = "color",
		apply = "xpbar",
		label = "OPT_XP_BAR_BORDER_COLOR",
		tooltip = "OPT_XP_BAR_BORDER_COLOR_TOOLTIP",
	},
	{
		key = "xpBarBorderAlpha",
		kind = "slider",
		apply = "xpbar",
		min = 0,
		max = 1.0,
		step = 0.05,
		label = "OPT_XP_BAR_BORDER_ALPHA",
		tooltip = "OPT_XP_BAR_BORDER_ALPHA_TOOLTIP",
		formatter = formatPercent,
	},
	{
		key = "xpBarBorderSize",
		kind = "slider",
		apply = "xpbar",
		min = 1,
		max = 6,
		step = 1,
		label = "OPT_XP_BAR_BORDER_SIZE",
		tooltip = "OPT_XP_BAR_BORDER_SIZE_TOOLTIP",
		formatter = formatPixels,
	},
	{
		key = "xpBarShowTicks",
		kind = "checkbox",
		apply = "xpbar",
		label = "OPT_XP_BAR_SHOW_TICKS",
		tooltip = "OPT_XP_BAR_SHOW_TICKS_TOOLTIP",
	},
	{
		key = "xpBarTickColor",
		kind = "color",
		apply = "xpbar",
		label = "OPT_XP_BAR_TICK_COLOR",
		tooltip = "OPT_XP_BAR_TICK_COLOR_TOOLTIP",
	},
	{
		key = "xpBarTickAlpha",
		kind = "slider",
		apply = "xpbar",
		min = 0,
		max = 1.0,
		step = 0.05,
		label = "OPT_XP_BAR_TICK_ALPHA",
		tooltip = "OPT_XP_BAR_TICK_ALPHA_TOOLTIP",
		formatter = formatPercent,
	},
	{ kind = "header", label = "SEC_XP_BAR_TEXT" },
	{
		key = "xpBarShowText",
		kind = "checkbox",
		apply = "xpbar",
		label = "OPT_XP_BAR_SHOW_TEXT",
		tooltip = "OPT_XP_BAR_SHOW_TEXT_TOOLTIP",
	},
	{
		key = "xpBarTextLevel",
		kind = "checkbox",
		apply = "xpbar",
		label = "OPT_XP_BAR_TEXT_LEVEL",
		tooltip = "OPT_XP_BAR_TEXT_LEVEL_TOOLTIP",
	},
	{
		key = "xpBarTextCurrentMax",
		kind = "checkbox",
		apply = "xpbar",
		label = "OPT_XP_BAR_TEXT_CURRENT_MAX",
		tooltip = "OPT_XP_BAR_TEXT_CURRENT_MAX_TOOLTIP",
	},
	{
		key = "xpBarTextPercent",
		kind = "checkbox",
		apply = "xpbar",
		label = "OPT_XP_BAR_TEXT_PERCENT",
		tooltip = "OPT_XP_BAR_TEXT_PERCENT_TOOLTIP",
	},
	{
		key = "xpBarTextRemaining",
		kind = "checkbox",
		apply = "xpbar",
		label = "OPT_XP_BAR_TEXT_REMAINING",
		tooltip = "OPT_XP_BAR_TEXT_REMAINING_TOOLTIP",
	},
	{
		key = "xpBarTextRested",
		kind = "checkbox",
		apply = "xpbar",
		label = "OPT_XP_BAR_TEXT_RESTED",
		tooltip = "OPT_XP_BAR_TEXT_RESTED_TOOLTIP",
	},
	{
		key = "xpBarTextQuest",
		kind = "checkbox",
		apply = "xpbar",
		label = "OPT_XP_BAR_TEXT_QUEST",
		tooltip = "OPT_XP_BAR_TEXT_QUEST_TOOLTIP",
	},
	{
		key = "xpBarFont",
		kind = "media",
		apply = "xpbar",
		builtins = BUILTIN_FONTS,
		lsmTypes = { "font" },
		label = "OPT_XP_BAR_FONT",
		tooltip = "OPT_XP_BAR_FONT_TOOLTIP",
	},
	{
		key = "xpBarFontSize",
		kind = "slider",
		apply = "xpbar",
		min = 7,
		max = 14,
		step = 1,
		label = "OPT_XP_BAR_FONT_SIZE",
		tooltip = "OPT_XP_BAR_FONT_SIZE_TOOLTIP",
		formatter = formatPixels,
	},
	{
		key = "xpBarTextColor",
		kind = "color",
		apply = "xpbar",
		label = "OPT_XP_BAR_TEXT_COLOR",
		tooltip = "OPT_XP_BAR_TEXT_COLOR_TOOLTIP",
	},
	{
		key = "xpBarTextUseBarColors",
		kind = "checkbox",
		apply = "xpbar",
		label = "OPT_XP_BAR_TEXT_USE_BAR_COLORS",
		tooltip = "OPT_XP_BAR_TEXT_USE_BAR_COLORS_TOOLTIP",
	},
	{
		key = "xpBarRestedTextColor",
		kind = "color",
		apply = "xpbar",
		label = "OPT_XP_BAR_RESTED_TEXT_COLOR",
		tooltip = "OPT_XP_BAR_RESTED_TEXT_COLOR_TOOLTIP",
	},
	{
		key = "xpBarQuestTextColor",
		kind = "color",
		apply = "xpbar",
		label = "OPT_XP_BAR_QUEST_TEXT_COLOR",
		tooltip = "OPT_XP_BAR_QUEST_TEXT_COLOR_TOOLTIP",
	},
}

local DAMAGE_METER_PROVIDER_OPTIONS = {
	{ value = "auto", label = "DM_PROVIDER_AUTO" },
	{ value = "blizzard", label = "DM_PROVIDER_BLIZZARD" },
	{ value = "details", label = "DM_PROVIDER_DETAILS" },
	{ value = "skada", label = "DM_PROVIDER_SKADA" },
	{ value = "recount", label = "DM_PROVIDER_RECOUNT" },
}

local DAMAGE_METER_SCHEMA = {
	{
		key = "damageMeterProvider",
		kind = "dropdown",
		options = DAMAGE_METER_PROVIDER_OPTIONS,
		label = "OPT_DAMAGE_METER_PROVIDER",
		tooltip = "OPT_DAMAGE_METER_PROVIDER_TOOLTIP",
	},
	{
		key = "damageMeterAnchor",
		kind = "dropdown",
		options = ANCHOR_OPTIONS,
		label = "OPT_DAMAGE_METER_ANCHOR",
		tooltip = "OPT_DAMAGE_METER_ANCHOR_TOOLTIP",
	},
	{
		key = "hideDamageMeterBackground",
		kind = "checkbox",
		label = "OPT_HIDE_DAMAGE_METER_BG",
		tooltip = "OPT_HIDE_DAMAGE_METER_BG_TOOLTIP",
	},
	{
		key = "damageMeterCompactCollapsed",
		kind = "checkbox",
		label = "OPT_DAMAGE_METER_COMPACT_COLLAPSED",
		tooltip = "OPT_DAMAGE_METER_COMPACT_COLLAPSED_TOOLTIP",
	},
	{
		key = "damageMeterHeaderColor",
		kind = "color",
		label = "OPT_DAMAGE_METER_HEADER_COLOR",
		tooltip = "OPT_DAMAGE_METER_HEADER_COLOR_TOOLTIP",
	},
}

local ALL_SCHEMAS = { OPTION_SCHEMA, STYLING_SCHEMA, XP_BAR_SCHEMA, DAMAGE_METER_SCHEMA }

local KEY_APPLY_TARGET = {}
for _, schema in ipairs(ALL_SCHEMAS) do
	for _, entry in ipairs(schema) do
		if entry.key and entry.apply then
			KEY_APPLY_TARGET[entry.key] = entry.apply
		end
	end
end

ns.DEFAULTS = DEFAULTS

local previewOverrides = {}

local TEXTURE_COLOR_PAIR = {
	panelBgTexture = "panelBgColor",
	panelBorderTexture = "panelBorderColor",
	tabBgTexture = "tabBgColor",
}

local hexParseCache = {}
local hexParseCacheCount = 0

local function parseHexString(hex)
	if type(hex) ~= "string" then
		return nil
	end
	local cached = hexParseCache[hex]
	if cached then
		return cached[1], cached[2], cached[3], cached[4]
	end
	local clean = hex:gsub("^|c", ""):gsub("^#", "")
	if #clean == 6 and clean:match("^%x+$") then
		clean = "ff" .. clean
	end
	if #clean ~= 8 or not clean:match("^%x+$") then
		return nil
	end
	local r = tonumber(clean:sub(3, 4), 16) / 255
	local g = tonumber(clean:sub(5, 6), 16) / 255
	local b = tonumber(clean:sub(7, 8), 16) / 255
	local normalized = clean:lower()
	if hexParseCacheCount >= 64 then
		if wipe then
			wipe(hexParseCache)
		else
			hexParseCache = {}
		end
		hexParseCacheCount = 0
	end
	hexParseCache[hex] = { r, g, b, normalized }
	hexParseCacheCount = hexParseCacheCount + 1
	return r, g, b, normalized
end

local function isPureBlackHex(hex)
	local r, g, b = parseHexString(hex)
	return r == 0 and g == 0 and b == 0
end

function ns.IsSolidTexture(path)
	if type(path) ~= "string" or path == "" then
		return true
	end
	local lower = string.lower(path)
	return lower == "none"
		or lower == "interface\\chatframe\\chatframebackground"
		or lower == "interface\\buttons\\white8x8"
end

-- Pure black tint makes most image textures invisible, so swapping to one auto-lifts the tint to white.
-- The shipped default texture/color pairing is intentional (e.g. black tooltip border), so never override it;
-- otherwise "Defaults" would restore the texture and immediately whiten the restored black color.
local function shouldLiftBlackTint(textureKey, textureValue, colorValue)
	if textureValue == DEFAULTS[textureKey] then
		return false
	end
	return not ns.IsSolidTexture(textureValue) and isPureBlackHex(colorValue)
end

local function applyTarget(target)
	if target == "panel" and ns.ApplyPanelStyle then
		ns.ApplyPanelStyle()
	elseif target == "xpbar" and ns.XPBar and ns.XPBar.Apply then
		ns.XPBar.Apply()
	elseif target == "tab" and ns.ApplyTabStyle then
		ns.ApplyTabStyle()
	elseif ns.ApplySettings then
		ns.ApplySettings()
	end
end

function ns.GetStyleValue(key)
	local preview = previewOverrides[key]
	if preview ~= nil then
		return preview
	end
	return (ns.db or DEFAULTS)[key]
end

function ns.SetStylePreview(key, value)
	local colorKey = TEXTURE_COLOR_PAIR[key]
	local colorPreview = nil
	if colorKey and shouldLiftBlackTint(key, value, (ns.db or DEFAULTS)[colorKey]) then
		colorPreview = "ffffffff"
	end
	if previewOverrides[key] == value and (not colorKey or previewOverrides[colorKey] == colorPreview) then
		return
	end
	previewOverrides[key] = value
	if colorKey then
		previewOverrides[colorKey] = colorPreview
	end
	applyTarget(KEY_APPLY_TARGET[key])
end

function ns.ClearStylePreview(key, silent)
	local colorKey = TEXTURE_COLOR_PAIR[key]
	local hadColor = colorKey and previewOverrides[colorKey] ~= nil
	if previewOverrides[key] == nil and not hadColor then
		return
	end
	previewOverrides[key] = nil
	if colorKey then
		previewOverrides[colorKey] = nil
	end
	if not silent then
		applyTarget(KEY_APPLY_TARGET[key])
	end
end

function ns.ClearAllStylePreviews(silent)
	if next(previewOverrides) == nil then
		return
	end
	for key in pairs(previewOverrides) do
		previewOverrides[key] = nil
	end
	if not silent then
		if ns.ApplyPanelStyle then
			ns.ApplyPanelStyle()
		end
		if ns.XPBar and ns.XPBar.Apply then
			ns.XPBar.Apply()
		end
		if ns.ApplyTabStyle then
			ns.ApplyTabStyle()
		elseif ns.ApplySettings then
			ns.ApplySettings()
		end
	end
end

function ns.ParseHexRGB(hex, fallbackHex)
	local r, g, b = parseHexString(hex)
	if r then
		return r, g, b
	end
	if fallbackHex then
		local fr, fg, fb = parseHexString(fallbackHex)
		if fr then
			return fr, fg, fb
		end
	end
	return 1, 1, 1
end

local function normalizeHexColor(value, fallback)
	local _, _, _, normalized = parseHexString(value)
	return normalized or fallback
end

local function clamp(value, minVal, maxVal)
	if value < minVal then
		return minVal
	end
	if value > maxVal then
		return maxVal
	end
	return value
end

local function isFiniteNumber(value)
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

local function isValidOption(options, value)
	if type(value) ~= "string" then
		return false
	end
	for _, opt in ipairs(options) do
		if opt.value == value then
			return true
		end
	end
	return false
end

local function buildMediaOptions(builtins, lsmTypes, settingKey)
	local container = Settings.CreateControlTextContainer()
	local seen = {}
	local onEnter = settingKey and function(optionData)
		if optionData and optionData.value ~= nil then
			ns.SetStylePreview(settingKey, optionData.value)
		end
	end or nil

	if builtins then
		for _, item in ipairs(builtins) do
			local key = string.lower(item.value)
			if not seen[key] then
				seen[key] = true
				local opt = container:Add(item.value, L[item.label])
				if onEnter and opt then
					opt.onEnter = onEnter
				end
			end
		end
	end

	local libStub = _G.LibStub
	local lsm = libStub and libStub("LibSharedMedia-3.0", true)
	if lsm and lsm.HashTable and lsmTypes then
		for _, mediaType in ipairs(lsmTypes) do
			local hash = lsm:HashTable(mediaType)
			if type(hash) == "table" then
				local names = {}
				for name in pairs(hash) do
					names[#names + 1] = name
				end
				table.sort(names)
				for _, name in ipairs(names) do
					local path = hash[name]
					if type(path) == "string" and path ~= "" then
						local key = string.lower(path)
						if not seen[key] then
							seen[key] = true
							local opt = container:Add(path, name)
							if onEnter and opt then
								opt.onEnter = onEnter
							end
						end
					end
				end
			end
		end
	end

	return container:GetData()
end

function ns.InitDB()
	if type(oPanelDB) ~= "table" then
		oPanelDB = {}
	end

	if type(oPanelDB.anchorSecondaryChats) == "boolean" then
		if oPanelDB.combatLogAnchor == nil then
			oPanelDB.combatLogAnchor = oPanelDB.anchorSecondaryChats and "right" or "none"
		end
		if oPanelDB.chatFrame4Anchor == nil then
			oPanelDB.chatFrame4Anchor = oPanelDB.anchorSecondaryChats and "center" or "none"
		end
		oPanelDB.anchorSecondaryChats = nil
	end

	if type(oPanelDB.xpBarStyle) == "string" then
		if oPanelDB.xpBarBorderEnabled == nil then
			oPanelDB.xpBarBorderEnabled = (oPanelDB.xpBarStyle == "bordered" or oPanelDB.xpBarStyle == "segmented")
		end
		if oPanelDB.xpBarShowTicks == nil then
			oPanelDB.xpBarShowTicks = (oPanelDB.xpBarStyle == "segmented")
		end
		oPanelDB.xpBarStyle = nil
	end

	for _, schema in ipairs(ALL_SCHEMAS) do
		for _, entry in ipairs(schema) do
			if entry.key then
				local key = entry.key
				local defaultVal = DEFAULTS[key]
				local currentVal = oPanelDB[key]

				if entry.kind == "slider" then
					if not isFiniteNumber(currentVal) then
						oPanelDB[key] = defaultVal
					else
						oPanelDB[key] = clamp(currentVal, entry.min, entry.max)
					end
				elseif entry.kind == "dropdown" then
					if not isValidOption(entry.options, currentVal) then
						oPanelDB[key] = defaultVal
					end
				elseif entry.kind == "media" then
					if type(currentVal) ~= "string" or currentVal == "" then
						oPanelDB[key] = defaultVal
					end
				elseif entry.kind == "color" then
					oPanelDB[key] = normalizeHexColor(currentVal, defaultVal)
				elseif entry.kind == "checkbox" then
					if type(currentVal) ~= "boolean" then
						oPanelDB[key] = defaultVal
					end
				end
			end
		end
	end

	ns.db = oPanelDB
end

function ns.ResetDB()
	ns.ClearAllStylePreviews(true)

	if type(oPanelDB) ~= "table" then
		oPanelDB = {}
		ns.db = oPanelDB
	end

	for key, defaultVal in pairs(DEFAULTS) do
		oPanelDB[key] = defaultVal
		if Settings and Settings.NotifyUpdate then
			Settings.NotifyUpdate("OPANEL_" .. key)
		end
	end

	if ns.ApplySettings then
		ns.ApplySettings()
	end
end

local settingsRegistered = false

function ns.RegisterSettings()
	if settingsRegistered then
		return
	end

	if not (Settings
		and Settings.RegisterVerticalLayoutCategory
		and Settings.RegisterAddOnSetting
		and Settings.RegisterAddOnCategory) then
		return
	end

	local category, layout = Settings.RegisterVerticalLayoutCategory(L.ADDON_NAME)
	if not category then
		return
	end

	ns.settingsCategory = category
	settingsRegistered = true

	local function makeOnSettingChanged(settingKey, target)
		return function()
			previewOverrides[settingKey] = nil
			local colorKey = TEXTURE_COLOR_PAIR[settingKey]
			if colorKey then
				previewOverrides[colorKey] = nil
				if oPanelDB and shouldLiftBlackTint(settingKey, oPanelDB[settingKey], oPanelDB[colorKey]) then
					oPanelDB[colorKey] = "ffffffff"
					if Settings and Settings.NotifyUpdate then
						Settings.NotifyUpdate("OPANEL_" .. colorKey)
					end
				end
			end
			applyTarget(target)
		end
	end

	local function registerSchemaEntries(targetCategory, targetLayout, schema)
		for _, entry in ipairs(schema) do
			if entry.kind == "header" then
				if targetLayout and targetLayout.AddInitializer and CreateSettingsListSectionHeaderInitializer then
					targetLayout:AddInitializer(CreateSettingsListSectionHeaderInitializer(L[entry.label]))
				end
			else
				local key = entry.key
				local variable = "OPANEL_" .. key
				local defaultVal = DEFAULTS[key]
				local label = L[entry.label]
				local tooltip = L[entry.tooltip]
				local onSettingChanged = makeOnSettingChanged(key, entry.apply)

				if entry.kind == "slider" and Settings.CreateSlider and Settings.CreateSliderOptions then
					local setting = Settings.RegisterAddOnSetting(
						targetCategory,
						variable,
						key,
						oPanelDB,
						Settings.VarType.Number,
						label,
						defaultVal
					)
					if setting then
						local options = Settings.CreateSliderOptions(entry.min, entry.max, entry.step)
						if MinimalSliderWithSteppersMixin and MinimalSliderWithSteppersMixin.Label and options.SetLabelFormatter then
							options:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right, entry.formatter)
						end
						Settings.CreateSlider(targetCategory, setting, options, tooltip)
						if setting.SetValueChangedCallback then
							setting:SetValueChangedCallback(onSettingChanged)
						end
					end
				elseif entry.kind == "dropdown" and Settings.CreateDropdown and Settings.CreateControlTextContainer then
					local setting = Settings.RegisterAddOnSetting(
						targetCategory,
						variable,
						key,
						oPanelDB,
						Settings.VarType.String,
						label,
						defaultVal
					)
					if setting then
						local onEnter = entry.preview and function(optionData)
							if optionData and optionData.value ~= nil then
								ns.SetStylePreview(key, optionData.value)
							end
						end or nil
						local function getOptions()
							local container = Settings.CreateControlTextContainer()
							for _, opt in ipairs(entry.options) do
								local item = container:Add(opt.value, L[opt.label])
								if onEnter and item then
									item.onEnter = onEnter
								end
							end
							return container:GetData()
						end
						local initializer = Settings.CreateDropdown(targetCategory, setting, getOptions, tooltip)
						if entry.preview and initializer then
							initializer.OnHide = function()
								ns.ClearStylePreview(key)
							end
						end
						if setting.SetValueChangedCallback then
							setting:SetValueChangedCallback(onSettingChanged)
						end
					end
				elseif entry.kind == "media" and Settings.CreateDropdown and Settings.CreateControlTextContainer then
					local setting = Settings.RegisterAddOnSetting(
						targetCategory,
						variable,
						key,
						oPanelDB,
						Settings.VarType.String,
						label,
						defaultVal
					)
					if setting then
						local function getOptions()
							return buildMediaOptions(entry.builtins, entry.lsmTypes, key)
						end
						local initializer = Settings.CreateDropdown(targetCategory, setting, getOptions, tooltip)
						if initializer then
							initializer.OnHide = function()
								ns.ClearStylePreview(key)
							end
						end
						if setting.SetValueChangedCallback then
							setting:SetValueChangedCallback(onSettingChanged)
						end
					end
				elseif entry.kind == "color" and Settings.CreateColorSwatch then
					local setting = Settings.RegisterAddOnSetting(
						targetCategory,
						variable,
						key,
						oPanelDB,
						Settings.VarType.String,
						label,
						defaultVal
					)
					if setting then
						Settings.CreateColorSwatch(targetCategory, setting, tooltip)
						if setting.SetValueChangedCallback then
							setting:SetValueChangedCallback(onSettingChanged)
						end
					end
				elseif entry.kind == "checkbox" and Settings.CreateCheckbox then
					local setting = Settings.RegisterAddOnSetting(
						targetCategory,
						variable,
						key,
						oPanelDB,
						Settings.VarType.Boolean,
						label,
						defaultVal
					)
					if setting then
						Settings.CreateCheckbox(targetCategory, setting, tooltip)
						if setting.SetValueChangedCallback then
							setting:SetValueChangedCallback(onSettingChanged)
						end
					end
				end
			end
		end
	end

	registerSchemaEntries(category, layout, OPTION_SCHEMA)

	local styleCategory, styleLayout = category, layout
	if Settings.RegisterVerticalLayoutSubcategory then
		local subCat, subLayout = Settings.RegisterVerticalLayoutSubcategory(category, L.SEC_STYLING)
		if subCat then
			styleCategory = subCat
			styleLayout = subLayout
			ns.stylingCategory = subCat
		end
	end
	registerSchemaEntries(styleCategory, styleLayout, STYLING_SCHEMA)

	local dmCategory, dmLayout = category, layout
	if Settings.RegisterVerticalLayoutSubcategory then
		local subCat, subLayout = Settings.RegisterVerticalLayoutSubcategory(category, L.SEC_DAMAGE_METER)
		if subCat then
			dmCategory = subCat
			dmLayout = subLayout
			ns.damageMeterCategory = subCat
		end
	end

	if dmLayout and dmLayout.AddInitializer and CreateSettingsListSectionHeaderInitializer then
		dmLayout:AddInitializer(CreateSettingsListSectionHeaderInitializer(L.SEC_DAMAGE_METER))
	end

	if Settings.RegisterProxySetting and Settings.CreateCheckbox then
		local function getDamageMeterEnabled()
			if C_CVar and C_CVar.GetCVarBool then
				return C_CVar.GetCVarBool("damageMeterEnabled") == true
			end
			if GetCVarBool then
				return GetCVarBool("damageMeterEnabled") == true
			end
			return false
		end

		local function setDamageMeterEnabled(value)
			if InCombatLockdown() then
				print(L.COMBAT_DEFERRED)
				return
			end
			local cvarVal = value and "1" or "0"
			if C_CVar and C_CVar.SetCVar then
				C_CVar.SetCVar("damageMeterEnabled", cvarVal)
			elseif SetCVar then
				SetCVar("damageMeterEnabled", cvarVal)
			end
			if ns.ApplySettings then
				ns.ApplySettings()
			end
		end

		local dmEnableSetting = Settings.RegisterProxySetting(
			dmCategory,
			"OPANEL_BLIZZARD_DAMAGE_METER_ENABLED",
			Settings.VarType.Boolean,
			L.OPT_DAMAGE_METER_ENABLE,
			false,
			getDamageMeterEnabled,
			setDamageMeterEnabled
		)
		if dmEnableSetting then
			Settings.CreateCheckbox(dmCategory, dmEnableSetting, L.OPT_DAMAGE_METER_ENABLE_TOOLTIP)
		end
	end

	registerSchemaEntries(dmCategory, dmLayout, DAMAGE_METER_SCHEMA)

	local xpCategory, xpLayout = category, layout
	if Settings.RegisterVerticalLayoutSubcategory then
		local subCat, subLayout = Settings.RegisterVerticalLayoutSubcategory(category, L.SEC_XP_BAR)
		if subCat then
			xpCategory = subCat
			xpLayout = subLayout
			ns.xpBarCategory = subCat
		end
	end
	registerSchemaEntries(xpCategory, xpLayout, XP_BAR_SCHEMA)

	if category.SetExpanded then
		category:SetExpanded(true)
	end

	Settings.RegisterAddOnCategory(category)

	if EventRegistry and EventRegistry.RegisterCallback then
		EventRegistry:RegisterCallback("SettingsPanel.OnHide", function()
			ns.ClearAllStylePreviews()
		end, ns)
	end
end

SLASH_OPANEL1 = "/opanel"
SlashCmdList.OPANEL = function(msg)
	local command = strtrim(string.lower(msg or ""))

	if command == "" or command == "options" or command == "config" then
		if InCombatLockdown() then
			print(L.CANNOT_OPEN_IN_COMBAT)
			return
		end
		if ns.settingsCategory and Settings and Settings.OpenToCategory then
			Settings.OpenToCategory(ns.settingsCategory:GetID())
		else
			print(L.OPTIONS_UNAVAILABLE)
		end
	elseif command == "toggle" then
		if oPanel and oPanel.Toggle then
			oPanel:Toggle()
		end
	elseif command == "reset" then
		ns.ResetDB()
		print(L.RESET_DONE)
	else
		print(L.SLASH_HELP)
	end
end

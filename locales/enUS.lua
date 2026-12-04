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

local L = {
	ADDON_NAME = "oPanel",
	BINDING_HEADER = "oPanel",
	BINDING_TOGGLE = "Toggle Panel",

	SEC_GENERAL = "Panel & Layout",
	SEC_CHAT = "Chat & Tabs",
	SEC_STYLING = "Styling",
	SEC_DAMAGE_METER = "Damage Meter",
	SEC_PANEL_STYLE = "Panel Styling",
	SEC_TAB_STYLE = "Chat Tab Styling",

	OPT_COLLAPSED_HEIGHT = "Collapsed Height",
	OPT_COLLAPSED_HEIGHT_TOOLTIP = "Height of the bottom panel in pixels when collapsed.",
	OPT_EXPANDED_HEIGHT = "Expanded Height",
	OPT_EXPANDED_HEIGHT_TOOLTIP = "Height of the bottom panel in pixels when expanded.",
	OPT_ANIMATION_DURATION = "Animation Duration (s)",
	OPT_ANIMATION_DURATION_TOOLTIP = "Duration of the slide animation in seconds. Set to 0 for instant toggling.",
	OPT_CHAT_WIDTH = "Chat Frame Width",
	OPT_CHAT_WIDTH_TOOLTIP = "Width in pixels applied to anchored chat frames.",
	OPT_RESIZE_VIEWPORT = "Resize World Viewport",
	OPT_RESIZE_VIEWPORT_TOOLTIP = "Anchor the bottom of WorldFrame above oPanel while the UI is visible.",
	OPT_HIDE_CHAT_CHROME = "Hide Chat Frame Textures",
	OPT_HIDE_CHAT_CHROME_TOOLTIP = "Hide Blizzard chat frame background and border textures.",
	OPT_HIDE_CHAT_SCROLLBARS = "Hide Chat Scrollbars",
	OPT_HIDE_CHAT_SCROLLBARS_TOOLTIP = "Hide chat scrollbars and scroll-to-bottom buttons.",
	OPT_COMBAT_LOG_ANCHOR = "Combat Log Position",
	OPT_COMBAT_LOG_ANCHOR_TOOLTIP = "Choose where to place ChatFrame2 (Combat Log): Left docks it as a tab with General, Center or Right anchors an undocked Combat Log inside oPanel, and Off leaves it unmanaged.",
	OPT_UNDOCK_COMBAT_LOG = "Force Undock Combat Log",
	OPT_UNDOCK_COMBAT_LOG_TOOLTIP = "Automatically undock ChatFrame2 (Combat Log) so oPanel can anchor it using Combat Log Position.",
	OPT_CHATFRAME4_ANCHOR = "ChatFrame4 Position",
	OPT_CHATFRAME4_ANCHOR_TOOLTIP = "Choose where to place ChatFrame4 (the first extra chat tab): Left docks it as a tab with General, Center or Right automatically undocks and anchors it inside oPanel, and Off leaves it unmanaged.",
	OPT_DAMAGE_METER_ENABLE = "Enable Blizzard Damage Meter",
	OPT_DAMAGE_METER_ENABLE_TOOLTIP = "Blizzard's built-in Damage Meter must be enabled when using the Blizzard source. Toggle this switch to turn the game's built-in Damage Meter on or off.",
	OPT_DAMAGE_METER_PROVIDER = "Damage Meter Source",
	OPT_DAMAGE_METER_PROVIDER_TOOLTIP = "Choose which damage meter addon oPanel docks and tabs. Auto uses the first enabled meter (Blizzard, Details!, Skada, or Recount).",
	DM_PROVIDER_AUTO = "Auto-Detect",
	DM_PROVIDER_BLIZZARD = "Blizzard (Built-in)",
	DM_PROVIDER_DETAILS = "Details!",
	DM_PROVIDER_SKADA = "Skada",
	DM_PROVIDER_RECOUNT = "Recount",
	OPT_DAMAGE_METER_ANCHOR = "Damage Meter Position",
	OPT_DAMAGE_METER_ANCHOR_TOOLTIP = "Dock the selected Damage Meter (when enabled) into an oPanel slot, automatically tabbed with Combat Log or other frames in the same slot.",
	OPT_HIDE_DAMAGE_METER_BG = "Hide Damage Meter Background",
	OPT_HIDE_DAMAGE_METER_BG_TOOLTIP = "Hide the docked Damage Meter's background frame while anchored inside oPanel so it blends seamlessly with the panel.",
	OPT_DAMAGE_METER_COMPACT_COLLAPSED = "Compact Bars (Fit 3 Lines)",
	OPT_DAMAGE_METER_COMPACT_COLLAPSED_TOOLTIP = "Scale the attached Blizzard Damage Meter so 3 lines fit cleanly when oPanel is collapsed, keeping the same compact bar styling when expanded. Only applies while the Damage Meter is attached to oPanel.",
	OPT_DAMAGE_METER_HEADER_COLOR = "Header Text & Button Color",
	OPT_DAMAGE_METER_HEADER_COLOR_TOOLTIP = "Tint color for the docked Damage Meter header title (e.g. Damage Done) and header buttons.",
	TAB_DAMAGE_METER = "Damage Meter",
	ANCHOR_NONE = "Off (Don't Anchor)",
	ANCHOR_LEFT = "Left (Tabbed with General)",
	ANCHOR_CENTER = "Center",
	ANCHOR_RIGHT = "Right",
	OPT_START_EXPANDED = "Start Expanded",
	OPT_START_EXPANDED_TOOLTIP = "Start with oPanel expanded when logging in or reloading.",
	OPT_EDITBOX_ON_TOP = "Chat EditBox on Top",
	OPT_EDITBOX_ON_TOP_TOOLTIP = "Move the chat input box above each chat frame instead of below. Leave disabled if another chat addon manages edit box position.",
	OPT_HIDE_BLIZZARD_ART_BAR = "Hide Blizzard Art Bar",
	OPT_HIDE_BLIZZARD_ART_BAR_TOOLTIP = "Hide the Blizzard main action bar border art, gryphon/wyvern end caps, and button dividers.",

	OPT_PANEL_BG_TEXTURE = "Background Texture",
	OPT_PANEL_BG_TEXTURE_TOOLTIP = "Texture used for the main panel background. Hover options to preview live (use a lighter Background Color than black to see patterned textures).",
	OPT_PANEL_BG_COLOR = "Background Color",
	OPT_PANEL_BG_COLOR_TOOLTIP = "Tint color applied to the panel background.",
	OPT_PANEL_BG_ALPHA = "Background Opacity",
	OPT_PANEL_BG_ALPHA_TOOLTIP = "Opacity of the panel background texture.",
	OPT_PANEL_BORDER_TEXTURE = "Border Texture",
	OPT_PANEL_BORDER_TEXTURE_TOOLTIP = "Texture used for the panel border, or None to hide the border. Hover options to preview live (use a lighter Border Color than black to see border artwork).",
	OPT_PANEL_BORDER_SIZE = "Border Size",
	OPT_PANEL_BORDER_SIZE_TOOLTIP = "Edge thickness in pixels for the panel border.",
	OPT_PANEL_BORDER_COLOR = "Border Color",
	OPT_PANEL_BORDER_COLOR_TOOLTIP = "Tint color applied to the panel border.",
	OPT_PANEL_BORDER_ALPHA = "Border Opacity",
	OPT_PANEL_BORDER_ALPHA_TOOLTIP = "Opacity of the panel border.",
	OPT_PANEL_GRADIENT_ENABLED = "Show Gradient Overlay",
	OPT_PANEL_GRADIENT_ENABLED_TOOLTIP = "Display the additive vertical gradient overlay inside the panel.",
	OPT_PANEL_GRADIENT_TEXTURE = "Gradient Texture",
	OPT_PANEL_GRADIENT_TEXTURE_TOOLTIP = "Texture used for the panel gradient overlay. Hover options to preview live.",
	OPT_PANEL_GRADIENT_TOP_COLOR = "Gradient Top Color",
	OPT_PANEL_GRADIENT_TOP_COLOR_TOOLTIP = "Color at the top edge of the panel gradient overlay.",
	OPT_PANEL_GRADIENT_TOP_ALPHA = "Gradient Top Opacity",
	OPT_PANEL_GRADIENT_TOP_ALPHA_TOOLTIP = "Opacity at the top edge of the panel gradient overlay.",
	OPT_PANEL_GRADIENT_BOTTOM_COLOR = "Gradient Bottom Color",
	OPT_PANEL_GRADIENT_BOTTOM_COLOR_TOOLTIP = "Color at the bottom edge of the panel gradient overlay.",
	OPT_PANEL_GRADIENT_BOTTOM_ALPHA = "Gradient Bottom Opacity",
	OPT_PANEL_GRADIENT_BOTTOM_ALPHA_TOOLTIP = "Opacity at the bottom edge of the panel gradient overlay.",

	OPT_FANE_TABS = "Minimal Chat Tabs (Fane)",
	OPT_FANE_TABS_TOOLTIP = "Style chat tabs with Haste's minimal Fane appearance (removes Blizzard tab textures and keeps tabs visible).",
	OPT_TAB_FONT = "Tab Font",
	OPT_TAB_FONT_TOOLTIP = "Font used for styled chat tab labels. Hover options to preview live.",
	OPT_TAB_FONT_SIZE = "Tab Font Size",
	OPT_TAB_FONT_SIZE_TOOLTIP = "Base font size for styled chat tab labels.",
	OPT_TAB_ACTIVE_COLOR = "Active Tab Color",
	OPT_TAB_ACTIVE_COLOR_TOOLTIP = "Text color for the currently selected chat tab.",
	OPT_TAB_HOVER_COLOR = "Hover Tab Color",
	OPT_TAB_HOVER_COLOR_TOOLTIP = "Text color when hovering over a chat tab.",
	OPT_TAB_INACTIVE_COLOR = "Inactive Tab Color",
	OPT_TAB_INACTIVE_COLOR_TOOLTIP = "Text color for unselected chat tabs.",
	OPT_TAB_ALERT_COLOR = "Alert Tab Color",
	OPT_TAB_ALERT_COLOR_TOOLTIP = "Text color when a chat tab has a new message alert.",
	OPT_TAB_BG_TEXTURE = "Tab Background Texture",
	OPT_TAB_BG_TEXTURE_TOOLTIP = "Optional flat or SharedMedia background texture behind styled chat tabs. Hover options to preview live.",
	OPT_TAB_BG_COLOR = "Tab Background Color",
	OPT_TAB_BG_COLOR_TOOLTIP = "Tint color applied to the custom tab background.",
	OPT_TAB_BG_ALPHA = "Tab Background Opacity",
	OPT_TAB_BG_ALPHA_TOOLTIP = "Opacity of the custom tab background.",
	OPT_TAB_BG_SHAPE = "Tab Background Shape",
	OPT_TAB_BG_SHAPE_TOOLTIP = "Corner style for the custom tab background (requires a Tab Background Texture). Hover options to preview live.",
	TAB_SHAPE_SQUARE = "Square",
	TAB_SHAPE_ROUNDED_TOP = "Rounded Top",
	TAB_SHAPE_ROUNDED = "Rounded All Corners",
	OPT_TAB_BG_WIDTH = "Tab Background Width",
	OPT_TAB_BG_WIDTH_TOOLTIP = "Adjust the horizontal width of the custom tab background in pixels.",

	MEDIA_NONE = "None",
	MEDIA_DEFAULT = "Default (GameFontNormalSmall)",
	MEDIA_BG_SOLID = "Solid (ChatFrameBackground)",
	MEDIA_BG_WHITE8X8 = "Flat (WHITE8x8)",
	MEDIA_BG_DIALOG = "Blizzard Dialog",
	MEDIA_BG_DIALOG_DARK = "Blizzard Dialog Dark",
	MEDIA_BG_PARTY = "Blizzard Party",
	MEDIA_BG_SLIDER = "Blizzard Slider",
	MEDIA_BORDER_TOOLTIP = "Blizzard Tooltip",
	MEDIA_BORDER_DIALOG = "Blizzard Dialog",
	MEDIA_BORDER_DIALOG_GOLD = "Blizzard Dialog Gold",
	MEDIA_BORDER_WOOD = "Achievement Wood",
	MEDIA_BORDER_SOLID = "Solid Edge (WHITE8x8)",
	MEDIA_FONT_FRIZQT = "Friz Quadrata",
	MEDIA_FONT_ARIALN = "Arial Narrow",
	MEDIA_FONT_MORPHEUS = "Morpheus",
	MEDIA_FONT_SKURRI = "Skurri",

	OPTIONS_UNAVAILABLE = "oPanel: Settings UI is unavailable in this client state.",
	CANNOT_OPEN_IN_COMBAT = "oPanel: Cannot open settings during combat.",
	RESET_DONE = "oPanel: Settings reset to defaults.",
	SLASH_HELP = "oPanel commands: /opanel (open settings), /opanel toggle, /opanel reset, /opanel help",
	COMBAT_DEFERRED = "oPanel: Layout update deferred until combat ends.",
}

ns.L = setmetatable(L, {
	__index = function(_, key)
		return key
	end,
})

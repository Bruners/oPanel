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
local atan2 = math.atan2
local cos = math.cos
local deg = math.deg
local max = math.max
local min = math.min
local rad = math.rad
local sin = math.sin
local sqrt = math.sqrt
local tRemove = table.remove

local ICON_PATH = "Interface\\AddOns\\oPanel\\media\\icon.tga"
local DEFAULT_MINIMAP_POS = 220

local Launcher = {}
ns.Launcher = Launcher

local ldbDataObj = nil
local libDBIconRegistered = false
local standaloneBtn = nil
local activeTooltipOwner = nil
local lastMinimapShown = nil
local lastMinimapPos = nil
local lastCompartmentShown = nil

local function getDB()
	return ns.db or ns.DEFAULTS
end

local function getLib(name)
	local libStub = _G.LibStub
	if type(libStub) == "function" or (type(libStub) == "table" and getmetatable(libStub)) then
		return libStub(name, true)
	end
	return nil
end

local function ensureMinimapDB(db)
	if type(db.minimap) ~= "table" then
		db.minimap = {}
	end
	local pos = db.minimap.minimapPos
	if type(pos) ~= "number" or pos ~= pos or pos == math.huge or pos == -math.huge then
		db.minimap.minimapPos = DEFAULT_MINIMAP_POS
	end
	db.minimap.hide = not (db.showMinimapButton ~= false)
	return db.minimap
end

local function onLauncherClick(button)
	if button == "RightButton" or button == "MiddleButton" then
		local panel = _G.oPanel
		if panel and panel.Toggle then
			panel:Toggle()
		end
		if activeTooltipOwner and GameTooltip and GameTooltip:IsOwned(activeTooltipOwner) then
			Launcher.RefreshTooltip()
		end
		return
	end
	if ns.OpenSettings then
		ns.OpenSettings()
	end
end

local function populateTooltip(tooltip, showDragHint)
	if not tooltip then
		return
	end
	local L = ns.L or {}
	tooltip:ClearLines()
	tooltip:AddLine(L.ADDON_NAME or "oPanel", 1, 1, 1)

	local panel = _G.oPanel
	if panel and panel.IsExpanded then
		local expanded = panel:IsExpanded()
		if expanded then
			tooltip:AddLine(L.LAUNCHER_STATE_EXPANDED or "Panel: Expanded", 0.64, 0.21, 0.93)
		else
			tooltip:AddLine(L.LAUNCHER_STATE_COLLAPSED or "Panel: Collapsed", 0.7, 0.7, 0.75)
		end
	end

	tooltip:AddLine(" ")
	tooltip:AddLine(L.LAUNCHER_LEFT_CLICK or "Left-Click: Open Settings", 0.9, 0.9, 0.9)
	tooltip:AddLine(L.LAUNCHER_RIGHT_CLICK or "Right-Click: Toggle Panel", 0.9, 0.9, 0.9)
	if showDragHint then
		tooltip:AddLine(L.LAUNCHER_DRAG or "Drag: Move Minimap Button", 0.65, 0.65, 0.7)
	end
end

local launcherObj = {
	type = "launcher",
	label = "oPanel",
	text = "oPanel",
	icon = ICON_PATH,
	OnClick = function(_, button)
		onLauncherClick(button)
	end,
	OnTooltipShow = function(tooltip)
		populateTooltip(tooltip, false)
	end,
}

local compartmentEntry = {
	text = "oPanel",
	icon = ICON_PATH,
	notCheckable = true,
	func = function(_, menuInputData)
		onLauncherClick(menuInputData and menuInputData.buttonName)
	end,
	funcOnEnter = function(btn)
		if not GameTooltip or not btn then
			return
		end
		activeTooltipOwner = btn
		GameTooltip:SetOwner(btn, "ANCHOR_LEFT")
		populateTooltip(GameTooltip, false)
		GameTooltip:Show()
	end,
	funcOnLeave = function()
		activeTooltipOwner = nil
		if GameTooltip then
			GameTooltip:Hide()
		end
	end,
}

local function syncLDBLauncher(db)
	if db.showLDBLauncher == false then
		return
	end
	if ldbDataObj then
		return
	end
	local ldb = getLib("LibDataBroker-1.1")
	if not ldb then
		return
	end
	local existing = ldb.GetDataObjectByName and ldb:GetDataObjectByName("oPanel")
	if existing then
		ldbDataObj = existing
		return
	end
	if ldb.NewDataObject then
		ldbDataObj = ldb:NewDataObject("oPanel", launcherObj)
	end
end

local function isSquareMinimap()
	local fn = _G.GetMinimapShape
	if type(fn) ~= "function" then
		return false
	end
	local shape = fn()
	return shape == "SQUARE"
end

local function updateStandalonePosition(angleDeg)
	if not standaloneBtn or not Minimap then
		return
	end
	local angle = rad(angleDeg or DEFAULT_MINIMAP_POS)
	local dx = cos(angle)
	local dy = sin(angle)
	local halfW = ((Minimap.GetWidth and Minimap:GetWidth()) or 140) * 0.5 + 5
	local halfH = ((Minimap.GetHeight and Minimap:GetHeight()) or 140) * 0.5 + 5
	local x, y
	if isSquareMinimap() then
		local diag = sqrt(halfW * halfW + halfH * halfH)
		x = max(-halfW, min(halfW, dx * diag))
		y = max(-halfH, min(halfH, dy * diag))
	else
		x = dx * halfW
		y = dy * halfH
	end
	standaloneBtn:ClearAllPoints()
	standaloneBtn:SetPoint("CENTER", Minimap, "CENTER", x, y)
end

local function onStandaloneDragUpdate(self)
	if not Minimap or not GetCursorPosition then
		return
	end
	local mx, my = Minimap:GetCenter()
	if not mx or not my then
		return
	end
	local scale = (Minimap.GetEffectiveScale and Minimap:GetEffectiveScale()) or 1
	local cx, cy = GetCursorPosition()
	cx = cx / scale
	cy = cy / scale
	local dx = cx - mx
	local dy = cy - my
	if abs(dx) < 0.01 and abs(dy) < 0.01 then
		return
	end
	local angleDeg = deg(atan2(dy, dx))
	if angleDeg < 0 then
		angleDeg = angleDeg + 360
	end
	local minimapDB = ensureMinimapDB(getDB())
	minimapDB.minimapPos = angleDeg
	lastMinimapPos = angleDeg
	updateStandalonePosition(angleDeg)
end

local function ensureStandaloneButton()
	if standaloneBtn or not Minimap then
		return standaloneBtn
	end
	local btn = CreateFrame("Button", "oPanelMinimapButton", Minimap)
	btn:SetSize(31, 31)
	btn:SetFrameStrata("MEDIUM")
	btn:SetFrameLevel(8)
	btn:RegisterForClicks("LeftButtonUp", "RightButtonUp", "MiddleButtonUp")
	btn:RegisterForDrag("LeftButton")
	btn:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight", "ADD")

	local bg = btn:CreateTexture(nil, "BACKGROUND")
	bg:SetSize(20, 20)
	bg:SetPoint("CENTER", btn, "CENTER", 0, 1)
	bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")

	local icon = btn:CreateTexture(nil, "ARTWORK")
	icon:SetSize(18, 18)
	icon:SetPoint("CENTER", btn, "CENTER", 0, 1)
	icon:SetTexture(ICON_PATH)
	icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

	local border = btn:CreateTexture(nil, "OVERLAY")
	border:SetSize(53, 53)
	border:SetPoint("TOPLEFT", btn, "TOPLEFT", 0, 0)
	border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")

	btn:SetScript("OnClick", function(_, button)
		onLauncherClick(button)
	end)
	btn:SetScript("OnEnter", function(self)
		if not GameTooltip then
			return
		end
		activeTooltipOwner = self
		GameTooltip:SetOwner(self, "ANCHOR_LEFT")
		populateTooltip(GameTooltip, true)
		GameTooltip:Show()
	end)
	btn:SetScript("OnLeave", function()
		activeTooltipOwner = nil
		if GameTooltip then
			GameTooltip:Hide()
		end
	end)
	btn:SetScript("OnDragStart", function(self)
		self:SetScript("OnUpdate", onStandaloneDragUpdate)
	end)
	btn:SetScript("OnDragStop", function(self)
		self:SetScript("OnUpdate", nil)
	end)

	standaloneBtn = btn
	return btn
end

local function syncMinimapButton(db)
	local minimapDB = ensureMinimapDB(db)
	local show = (db.showMinimapButton ~= false)
	local iconLib = getLib("LibDBIcon-1.0")
	if iconLib and iconLib.Register then
		if not libDBIconRegistered then
			local ok = pcall(iconLib.Register, iconLib, "oPanel", ldbDataObj or launcherObj, minimapDB)
			if ok then
				libDBIconRegistered = true
				lastMinimapShown = nil
			end
		end
		if libDBIconRegistered then
			if standaloneBtn and standaloneBtn:IsShown() then
				standaloneBtn:Hide()
			end
			if lastMinimapShown ~= show then
				lastMinimapShown = show
				if show then
					if iconLib.Show then
						pcall(iconLib.Show, iconLib, "oPanel")
					end
				else
					if iconLib.Hide then
						pcall(iconLib.Hide, iconLib, "oPanel")
					end
				end
			end
			return
		end
	end

	local btn = ensureStandaloneButton()
	if not btn then
		return
	end
	if lastMinimapPos ~= minimapDB.minimapPos then
		lastMinimapPos = minimapDB.minimapPos
		updateStandalonePosition(minimapDB.minimapPos)
	end
	if lastMinimapShown ~= show then
		lastMinimapShown = show
		btn:SetShown(show)
	end
end

local function syncAddonCompartment(db)
	local frame = _G.AddonCompartmentFrame
	if not frame or type(frame.registeredAddons) ~= "table" then
		return
	end
	local show = (db.showAddonCompartment ~= false)
	if lastCompartmentShown == show then
		return
	end
	local L = ns.L or {}
	compartmentEntry.text = L.ADDON_NAME or "oPanel"

	local foundIndex = nil
	for i = 1, #frame.registeredAddons do
		local entry = frame.registeredAddons[i]
		if entry == compartmentEntry or (entry and entry.text == compartmentEntry.text and entry.icon == compartmentEntry.icon) then
			foundIndex = i
			break
		end
	end

	if show then
		if not foundIndex and frame.RegisterAddon then
			frame:RegisterAddon(compartmentEntry)
		end
	else
		if foundIndex then
			tRemove(frame.registeredAddons, foundIndex)
			if frame.UpdateDisplay then
				frame:UpdateDisplay()
			end
		end
	end
	lastCompartmentShown = show
end

--- Apply visibility and registration for the Minimap button, LDB launcher, and Addon Compartment entry.
function Launcher.Apply()
	local db = getDB()
	if not db then
		return
	end
	local L = ns.L or {}
	launcherObj.label = L.ADDON_NAME or "oPanel"
	launcherObj.text = L.ADDON_NAME or "oPanel"
	syncLDBLauncher(db)
	syncMinimapButton(db)
	syncAddonCompartment(db)
end

--- Refresh the active launcher tooltip if the cursor is currently over a launcher surface.
function Launcher.RefreshTooltip()
	if not activeTooltipOwner or not GameTooltip or not GameTooltip:IsOwned(activeTooltipOwner) then
		return
	end
	populateTooltip(GameTooltip, activeTooltipOwner == standaloneBtn)
	GameTooltip:Show()
end

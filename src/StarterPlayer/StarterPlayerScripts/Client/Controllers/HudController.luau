--!strict
-- HudController: Kapital, Einnahmen/s, Wind (am eigenen Park) mit Balken, Uhrzeit/Strompreis, Wetterereignis,
-- Schiffe, Turbinenzahl; Kaufleiste unten (Touch-Ziele ≥ 56 px): Buy, Buy ×10, Repair, Upgrades (Panel mit
-- Rotor/Generator/Turm/Netz, Schiff, Wartungsvertrag; scrollt, wenn der Platz fehlt). Erste-Minute-Hinweis in 3 Schritten.
-- Zeigt nur Server-Attribute an; Preise rechnet es mit denselben Shared-Formeln nach. Safe Insets: CoreUISafeInsets.
-- M3: Zeile Tagesserie/Erfolge und Panel „Daily tasks“ (Attribut Quests als JSON, Collect → ClaimQuest).
-- M4: Panel „Managers“ (MgrBuild/MgrRepair 0/1/2, Kosten, Saving/SavingTarget, MgrGoal/MgrLog) → ToggleManager/ToggleSaving.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local WindConfig = require(Shared.Config.WindConfig)
local Remotes = require(Shared.Remotes)
local TurbineEconomy = require(Shared.TurbineEconomy)

local HudController = {}

local PANEL = Color3.fromRGB(13, 17, 36)
local BUTTON = Color3.fromRGB(240, 140, 40)
local BUTTON_OFF = Color3.fromRGB(70, 76, 100)
local TEXT = Color3.fromRGB(238, 244, 255)
local DARK_TEXT = Color3.fromRGB(20, 20, 30)
local TOUCH = 64 -- Höhe der Knöpfe (≥ 56 px)
local TOUCH_COMPACT = 58 -- 2×2-Kaufleiste auf Touch/schmalen Bildschirmen (≥ 56 px)
local JUMP_CLEARANCE = 130 -- px über dem unteren Rand: Platz für den Sprungknopf rechts unten

local HINTS = {
	[0] = "1/3  Tap Buy to build another wind turbine.",
	[1] = "2/3  Turbines wear down. When one needs it, tap Repair.",
	[2] = "3/3  Open Upgrades: a bigger rotor, generator or tower earns more.",
}

local UPGRADES: { { kind: TurbineEconomy.UpgradeKind, name: string } } = {
	{ kind = "rotor", name = "Rotor" },
	{ kind = "gen", name = "Generator" },
	{ kind = "tower", name = "Tower" },
	{ kind = "cable", name = "Grid" },
}

local player = Players.LocalPlayer

local function num(name: string): number
	local value = player:GetAttribute(name)
	return if type(value) == "number" then value else 0
end

-- Strompreis-Tageskurve, linear interpoliert (wie der Server), nur für den Trendpfeil
local function priceAt(hour: number): number
	local h = math.floor(hour)
	local a = WindConfig.PRICE_CURVE[h % 24 + 1]
	local b = WindConfig.PRICE_CURVE[(h + 1) % 24 + 1]
	return a + (b - a) * (hour - h)
end

local function fmt(n: number): string
	if n >= 1e9 then
		return ("%.2fB"):format(n / 1e9)
	elseif n >= 1e6 then
		return ("%.2fM"):format(n / 1e6)
	elseif n >= 1e4 then
		return ("%.1fk"):format(n / 1e3)
	end
	return tostring(math.floor(n))
end

-- Kürzt auf höchstens n Zeichen, ohne ein UTF-8-Zeichen zu zerschneiden
local function clip(s: string, n: number): string
	local len = utf8.len(s)
	if not len or len <= n then
		return if len then s else string.sub(s, 1, n)
	end
	return string.sub(s, 1, (utf8.offset(s, n) or n + 1) - 1) .. "…"
end

local function corner(parent: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = parent
end

local function label(parent: Instance, size: UDim2, textSize: number): TextLabel
	local l = Instance.new("TextLabel")
	l.Size = size
	l.BackgroundTransparency = 1
	l.Font = Enum.Font.BuilderSansBold
	l.TextSize = textSize
	l.TextColor3 = TEXT
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.Parent = parent
	return l
end

local function button(parent: Instance, width: number, onClick: () -> ()): TextButton
	local b = Instance.new("TextButton")
	b.Size = UDim2.fromOffset(width, TOUCH)
	b.BackgroundColor3 = BUTTON
	b.Font = Enum.Font.BuilderSansBold
	b.TextSize = 18
	b.TextColor3 = DARK_TEXT
	b.Parent = parent
	corner(b, 12)
	b.Activated:Connect(function()
		if player:GetAttribute("DataLoaded") == true then
			onClick()
		end
	end)
	return b
end

local function panel(parent: Instance): Frame
	local f = Instance.new("Frame")
	f.BackgroundColor3 = PANEL
	f.BackgroundTransparency = 0.1
	f.Parent = parent
	corner(f, 12)
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft, pad.PaddingRight = UDim.new(0, 10), UDim.new(0, 10)
	pad.PaddingTop, pad.PaddingBottom = UDim.new(0, 8), UDim.new(0, 8)
	pad.Parent = f
	return f
end

local function list(parent: Instance, horizontal: boolean)
	local l = Instance.new("UIListLayout")
	l.FillDirection = if horizontal then Enum.FillDirection.Horizontal else Enum.FillDirection.Vertical
	l.HorizontalAlignment = Enum.HorizontalAlignment.Center
	l.VerticalAlignment = Enum.VerticalAlignment.Center
	l.SortOrder = Enum.SortOrder.LayoutOrder
	l.Padding = UDim.new(0, 8)
	l.Parent = parent
end

local function setEnabled(b: TextButton, enabled: boolean)
	b.BackgroundColor3 = if enabled then BUTTON else BUTTON_OFF
	b.TextColor3 = if enabled then DARK_TEXT else TEXT
end

-- Senkrechte Liste, die scrollt, wenn das Panel zu niedrig ist
local function scrollList(parent: Instance): ScrollingFrame
	local s = Instance.new("ScrollingFrame")
	s.Size = UDim2.fromScale(1, 1)
	s.BackgroundTransparency = 1
	s.BorderSizePixel = 0
	s.ScrollBarThickness = 6
	s.ScrollingDirection = Enum.ScrollingDirection.Y
	s.CanvasSize = UDim2.new()
	s.AutomaticCanvasSize = Enum.AutomaticSize.Y
	s.Parent = parent
	list(s, false)
	return s
end

type Quest = { kind: string, prog: number, need: number, reward: number, claimed: boolean }

-- Attribut Quests (JSON vom Server); leer oder kaputt → keine Zeilen
local function readQuests(): { Quest }
	local out: { Quest } = {}
	local raw = player:GetAttribute("Quests")
	if type(raw) ~= "string" or raw == "" then
		return out
	end
	local ok, data = pcall(HttpService.JSONDecode, HttpService, raw)
	if not ok or type(data) ~= "table" then
		return out
	end
	for i = 1, 3 do
		local q = data[i]
		if type(q) ~= "table" or type(q.kind) ~= "string" then
			break
		end
		table.insert(out, {
			kind = q.kind,
			prog = tonumber(q.prog) or 0,
			need = tonumber(q.need) or 0,
			reward = tonumber(q.reward) or 0,
			claimed = q.claimed == true,
		})
	end
	return out
end

local function questText(q: Quest): string
	local need = math.floor(q.need)
	if q.kind == "build" then
		return ("Build %d turbines"):format(need)
	elseif q.kind == "earn" then
		return ("Earn %s cr from power"):format(fmt(q.need))
	elseif q.kind == "maint" then
		return ("Complete %d maintenance jobs"):format(need)
	elseif q.kind == "gull" then
		return "Catch a golden gull"
	end
	return q.kind
end

function HudController.start()
	local gui = Instance.new("ScreenGui")
	gui.Name = "Hud"
	gui.ResetOnSpawn = false
	gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	gui.Parent = player:WaitForChild("PlayerGui")

	-- Kennzahlen oben links
	local stats = panel(gui)
	stats.Position = UDim2.fromOffset(12, 12)
	stats.Size = UDim2.fromOffset(240, 0)
	stats.AutomaticSize = Enum.AutomaticSize.Y
	list(stats, false)
	local money = label(stats, UDim2.new(1, 0, 0, 30), 28)
	money.TextColor3 = Color3.fromRGB(255, 215, 90)
	local income = label(stats, UDim2.new(1, 0, 0, 20), 18)
	income.LayoutOrder = 1
	local wind = label(stats, UDim2.new(1, 0, 0, 20), 18)
	wind.LayoutOrder = 2
	local barBack = Instance.new("Frame")
	barBack.Size = UDim2.new(1, 0, 0, 8)
	barBack.BackgroundColor3 = Color3.fromRGB(50, 58, 90)
	barBack.LayoutOrder = 3
	barBack.Parent = stats
	corner(barBack, 4)
	local bar = Instance.new("Frame")
	bar.BackgroundColor3 = Color3.fromRGB(110, 200, 255)
	bar.Parent = barBack
	corner(bar, 4)
	local clock = label(stats, UDim2.new(1, 0, 0, 20), 18)
	clock.LayoutOrder = 4
	-- Wetter- und Schiffszeile: unsichtbar, wenn leer (UIListLayout lässt sie dann aus)
	local weather = label(stats, UDim2.new(1, 0, 0, 0), 16)
	weather.LayoutOrder = 5
	weather.AutomaticSize = Enum.AutomaticSize.Y
	weather.TextWrapped = true
	local ships = label(stats, UDim2.new(1, 0, 0, 20), 16)
	ships.LayoutOrder = 6
	local count = label(stats, UDim2.new(1, 0, 0, 20), 18)
	count.LayoutOrder = 7
	-- Dauerhaft sichtbar, solange nicht gespeichert wird (der Toast allein ist nach 3 s weg)
	local guest = label(stats, UDim2.new(1, 0, 0, 20), 18)
	guest.TextColor3 = Color3.fromRGB(255, 120, 110)
	guest.Text = "Not saving (guest mode)"
	guest.LayoutOrder = 8
	local streak = label(stats, UDim2.new(1, 0, 0, 0), 16)
	streak.LayoutOrder = 9
	streak.AutomaticSize = Enum.AutomaticSize.Y
	streak.TextWrapped = true
	streak.TextColor3 = Color3.fromRGB(255, 215, 90)

	-- Hinweis und Meldungen oben Mitte
	local hint = label(gui, UDim2.fromOffset(460, 40), 20)
	hint.AnchorPoint = Vector2.new(0.5, 0)
	hint.Position = UDim2.new(0.5, 0, 0, 12)
	hint.TextXAlignment = Enum.TextXAlignment.Center
	hint.TextWrapped = true
	hint.BackgroundColor3 = PANEL
	hint.BackgroundTransparency = 0.2
	corner(hint, 10)
	local toast = label(gui, UDim2.fromOffset(360, 32), 18)
	toast.AnchorPoint = Vector2.new(0.5, 0)
	toast.Position = UDim2.new(0.5, 0, 0, 60)
	toast.TextXAlignment = Enum.TextXAlignment.Center
	toast.BackgroundColor3 = Color3.fromRGB(150, 40, 40)
	toast.Visible = false
	corner(toast, 10)
	-- Hinweis und Meldung liegen über dem Aufgaben-Panel, falls es sie auf schmalen Bildschirmen überdeckt
	hint.ZIndex, toast.ZIndex = 3, 3

	-- Upgrades-Panel (Lage, Breite und Höhe setzt layout()); die Zeilen scrollen, wenn der Bildschirm zu niedrig ist
	local upgradesPanel = panel(gui)
	upgradesPanel.Visible = false
	local scroller = scrollList(upgradesPanel)
	local rowCount = 0
	local function addRow(onClick: () -> ()): (TextLabel, TextButton)
		rowCount += 1
		local row = Instance.new("Frame")
		row.LayoutOrder = rowCount
		row.Size = UDim2.new(1, -10, 0, TOUCH) -- Platz für den Scrollbalken
		row.BackgroundTransparency = 1
		row.Parent = scroller
		local info = label(row, UDim2.new(1, -150, 1, 0), 18)
		info.TextWrapped = true
		local buy = button(row, 140, onClick)
		buy.AnchorPoint = Vector2.new(1, 0)
		buy.Position = UDim2.fromScale(1, 0)
		return info, buy
	end
	local upgradeRows: { [string]: { info: TextLabel, buy: TextButton } } = {}
	for _, entry in UPGRADES do
		local info, buy = addRow(function()
			Remotes.event("BuyUpgrade"):FireServer(entry.kind)
		end)
		upgradeRows[entry.kind] = { info = info, buy = buy }
	end
	local shipInfo, shipBuy = addRow(function()
		Remotes.event("BuyShip"):FireServer()
	end)
	local contractInfo, contractBuy = addRow(function()
		Remotes.event("ToggleContract"):FireServer()
	end)

	-- Aufgaben-Panel (Lage setzt layout()); höchstens 3 Zeilen, scrollt bei wenig Platz
	local questPanel = panel(gui)
	questPanel.Visible = false
	local questScroller = scrollList(questPanel)
	local noQuests = label(questScroller, UDim2.new(1, -10, 0, 30), 18)
	noQuests.Text = "No daily tasks right now"
	local claimable = { false, false, false }
	local questRows: { { row: Frame, info: TextLabel, claim: TextButton } } = {}
	for i = 1, 3 do
		local row = Instance.new("Frame")
		row.LayoutOrder = i
		row.Size = UDim2.new(1, -10, 0, TOUCH) -- Platz für den Scrollbalken
		row.BackgroundTransparency = 1
		row.Parent = questScroller
		local info = label(row, UDim2.new(1, -130, 1, 0), 16)
		info.TextWrapped = true
		local claim = button(row, 120, function()
			if claimable[i] then
				Remotes.event("ClaimQuest"):FireServer(i)
			end
		end)
		claim.AnchorPoint = Vector2.new(1, 0)
		claim.Position = UDim2.fromScale(1, 0)
		questRows[i] = { row = row, info = info, claim = claim }
	end

	-- M4: Manager-Panel (gleiche Lage wie das Aufgaben-Panel, setzt layout()); Zeilen Bauleiter, Werkstatt, Sparmodus, Status
	local managerPanel = panel(gui)
	managerPanel.Visible = false
	local managerScroller = scrollList(managerPanel)
	local function managerRow(order: number, onClick: () -> ()): (TextLabel, TextButton)
		local row = Instance.new("Frame")
		row.LayoutOrder = order
		row.Size = UDim2.new(1, -10, 0, TOUCH) -- Platz für den Scrollbalken
		row.BackgroundTransparency = 1
		row.Parent = managerScroller
		local info = label(row, UDim2.new(1, -130, 1, 0), 16)
		info.TextWrapped = true
		local b = button(row, 120, onClick)
		b.AnchorPoint = Vector2.new(1, 0)
		b.Position = UDim2.fromScale(1, 0)
		return info, b
	end
	local buildInfo, buildBtn = managerRow(1, function()
		Remotes.event("ToggleManager"):FireServer("build")
	end)
	local repairMgrInfo, repairMgrBtn = managerRow(2, function()
		Remotes.event("ToggleManager"):FireServer("repair")
	end)
	local savingInfo, savingBtn = managerRow(3, function()
		Remotes.event("ToggleSaving"):FireServer()
	end)
	local managerStatus = label(managerScroller, UDim2.new(1, -10, 0, 0), 15)
	managerStatus.LayoutOrder = 4
	managerStatus.AutomaticSize = Enum.AutomaticSize.Y
	managerStatus.TextWrapped = true
	managerStatus.TextColor3 = Color3.fromRGB(190, 200, 225)

	-- Umschalter unten im Kennzahlen-Panel nebeneinander: Aufgaben (mit Zähler für abholbare) und Manager
	local toggleRow = Instance.new("Frame")
	toggleRow.Size = UDim2.new(1, 0, 0, TOUCH_COMPACT)
	toggleRow.BackgroundTransparency = 1
	toggleRow.LayoutOrder = 10
	toggleRow.Parent = stats
	local questToggle = button(toggleRow, 0, function()
		questPanel.Visible = not questPanel.Visible
		upgradesPanel.Visible = false
		managerPanel.Visible = false
	end)
	questToggle.Size = UDim2.new(0.5, -4, 1, 0)
	questToggle.Text = "Daily tasks"
	local managerToggle = button(toggleRow, 0, function()
		managerPanel.Visible = not managerPanel.Visible
		upgradesPanel.Visible = false
		questPanel.Visible = false
	end)
	managerToggle.Size = UDim2.new(0.5, -4, 1, 0)
	managerToggle.AnchorPoint = Vector2.new(1, 0)
	managerToggle.Position = UDim2.fromScale(1, 0)
	managerToggle.Text = "Managers"
	local badge = label(questToggle, UDim2.fromOffset(26, 26), 16)
	badge.AnchorPoint = Vector2.new(1, 0)
	badge.Position = UDim2.new(1, -6, 0, 6)
	badge.TextXAlignment = Enum.TextXAlignment.Center
	badge.BackgroundColor3 = Color3.fromRGB(220, 50, 60)
	badge.BackgroundTransparency = 0
	badge.Visible = false
	corner(badge, 13)

	-- Kaufleiste: breit = eine Reihe unten Mitte; Touch oder schmal = 2×2 rechts über dem Sprungknopf,
	-- damit links unten der Daumenstick frei bleibt.
	local barFrame = Instance.new("Frame")
	barFrame.BackgroundTransparency = 1
	barFrame.Parent = gui
	local grid = Instance.new("UIGridLayout")
	grid.CellPadding = UDim2.fromOffset(8, 8)
	grid.SortOrder = Enum.SortOrder.LayoutOrder
	grid.HorizontalAlignment = Enum.HorizontalAlignment.Center
	grid.Parent = barFrame
	local buyOne = button(barFrame, 120, function()
		Remotes.event("BuyTurbines"):FireServer(1)
	end)
	local buyTen = button(barFrame, 120, function()
		Remotes.event("BuyTurbines"):FireServer(10)
	end)
	local repair = button(barFrame, 120, function()
		Remotes.event("Repair"):FireServer()
	end)
	local upgrades = button(barFrame, 120, function()
		upgradesPanel.Visible = not upgradesPanel.Visible
		questPanel.Visible = false
		managerPanel.Visible = false
	end)
	upgrades.Text = "Upgrades"
	for i, b in { buyOne, buyTen, repair, upgrades } do
		b.LayoutOrder = i
	end

	local function layout()
		local width, height = gui.AbsoluteSize.X, gui.AbsoluteSize.Y
		local compact = UserInputService.TouchEnabled or width < 600
		local cell = if compact then Vector2.new(100, TOUCH_COMPACT) else Vector2.new(120, TOUCH)
		local cols = if compact then 2 else 4
		local rows = 4 / cols
		grid.CellSize = UDim2.fromOffset(cell.X, cell.Y)
		local barW, barH = cols * cell.X + (cols - 1) * 8, rows * cell.Y + (rows - 1) * 8
		barFrame.Size = UDim2.fromOffset(barW, barH)
		-- Das Panel liegt nie über der Kaufleiste: breit darüber, hochkant über der 2×2-Leiste, quer links daneben
		local panelW, room
		if compact then
			barFrame.AnchorPoint = Vector2.new(1, 1)
			barFrame.Position = UDim2.new(1, -8, 1, -JUMP_CLEARANCE)
			if height > width then
				upgradesPanel.AnchorPoint = Vector2.new(0.5, 1)
				upgradesPanel.Position = UDim2.new(0.5, 0, 1, -(JUMP_CLEARANCE + barH + 8))
				panelW, room = math.min(420, width - 16), height - JUMP_CLEARANCE - barH - 20
			else
				upgradesPanel.AnchorPoint = Vector2.new(1, 0.5)
				upgradesPanel.Position = UDim2.new(1, -(barW + 16), 0.5, 0)
				panelW, room = math.min(420, width - barW - 32), height - 24
			end
		else
			barFrame.AnchorPoint = Vector2.new(0.5, 1)
			barFrame.Position = UDim2.new(0.5, 0, 1, -12)
			upgradesPanel.AnchorPoint = Vector2.new(0.5, 1)
			upgradesPanel.Position = UDim2.new(0.5, 0, 1, -(TOUCH + 28))
			panelW, room = math.min(420, width - 16), height - TOUCH - 40
		end
		upgradesPanel.Size = UDim2.fromOffset(panelW, math.max(TOUCH + 16, math.min(rowCount * (TOUCH + 8) + 8, room)))
		-- Unter 600 px würde der Hinweis oben Mitte das Kennzahlen-Panel verdecken: darunter setzen
		local hintTop = if width < 600 then 12 + stats.AbsoluteSize.Y + 8 else 12
		hint.Size = UDim2.fromOffset(math.min(460, width - 16), 40)
		hint.Position = UDim2.new(0.5, 0, 0, hintTop)
		toast.Size = UDim2.fromOffset(math.min(360, width - 16), 32)
		toast.Position = UDim2.new(0.5, 0, 0, hintTop + 48)

		-- Aufgaben-Panel: rechts neben den Kennzahlen, wenn Platz ist (nie über der Kaufleiste),
		-- sonst darunter in voller Breite bis knapp über die 2×2-Leiste (hochkant)
		local statsRight = 12 + stats.AbsoluteSize.X + 8
		local besideW = width - statsRight - (if compact then barW + 16 else 8)
		-- Das Manager-Panel nutzt denselben Platz (3 Zeilen + Statuszeile)
		local questH = 3 * (TOUCH + 8) + 8
		local managerH = questH + 70
		local x, top, bottom, panelW2
		if besideW >= 300 then
			x, top, panelW2 = statsRight, hintTop + 48, math.min(420, besideW)
			bottom = if compact then height - 12 else height - TOUCH - 40
		else
			x, top, panelW2 = 8, 12 + stats.AbsoluteSize.Y + 8, math.min(420, width - 16)
			bottom = if compact then height - JUMP_CLEARANCE - barH - 8 else height - TOUCH - 40
		end
		for p, h in { [questPanel] = questH, [managerPanel] = managerH } do
			p.AnchorPoint = Vector2.new(0, 0)
			p.Position = UDim2.fromOffset(x, top)
			p.Size = UDim2.fromOffset(panelW2, math.max(TOUCH + 16, math.min(h, bottom - top)))
		end
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout)
	stats:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout) -- Wetter-/Schiffszeile ändern die Höhe
	layout()

	local function render()
		local loaded = player:GetAttribute("DataLoaded") == true
		local cash = num("Money")
		local turbines = num("Turbines")
		local parkWind, globalWind = player:GetAttribute("ParkWind"), Workspace:GetAttribute("Wind")
		local w = if type(parkWind) == "number" then parkWind elseif type(globalWind) == "number" then globalWind else 0
		money.Text = fmt(cash) .. " cr"
		local perSecond = num("Income")
		local gridCap = TurbineEconomy.gridMw(num("Cable")) * WindConfig.EUR_PER_MWS
		income.Text = ("+%s cr/s"):format(if perSecond < 100 then ("%.1f"):format(perSecond) else fmt(perSecond))
			.. (if perSecond > 0 and perSecond >= gridCap - 0.05 then "  Grid limit" else "")
		guest.Visible = player:GetAttribute("GuestMode") == true
		wind.Text = ("Wind %.1f m/s"):format(w)
		bar.Size = UDim2.fromScale(math.clamp(w / WindConfig.WIND_MAX, 0, 1), 1)
		local broken = num("Broken")
		count.Text = ("Turbines %d/%d"):format(turbines, WindConfig.MAX_TURBINES)
			.. (if broken > 0 then ("  ·  %d broken"):format(broken) else "")

		local hourAttr, priceAttr = Workspace:GetAttribute("Hour"), Workspace:GetAttribute("Price")
		local hour = if type(hourAttr) == "number" then hourAttr % 24 else 0
		local price = if type(priceAttr) == "number" then priceAttr else priceAt(hour)
		local trend = priceAt(hour + 1) - priceAt(hour)
		local minute = math.floor(hour % 1 * 60 + 0.5)
		clock.Text = ("%02d:%02d · Price ×%.2f %s"):format(math.floor(hour) + minute // 60, minute % 60, price,
			if trend > 0.02 then "↑" elseif trend < -0.02 then "↓" else "→")

		local event, forecast = Workspace:GetAttribute("Event"), Workspace:GetAttribute("Forecast")
		local eventLeft = math.ceil(tonumber(Workspace:GetAttribute("EventLeft")) or 0)
		local forecastIn = math.ceil(tonumber(Workspace:GetAttribute("ForecastIn")) or 0)
		weather.TextColor3 = TEXT
		if player:GetAttribute("Sheltered") == true then
			weather.Text = ("Weather events start at %d turbines"):format(WindConfig.EVENTS_MIN_TURBINES)
			weather.TextColor3 = Color3.fromRGB(150, 160, 190)
		elseif event == "storm" then
			weather.Text = ("Storm! %d s – turbines stop above %d m/s, ships stay in port"):format(eventLeft,
				WindConfig.CUT_OUT)
			weather.TextColor3 = Color3.fromRGB(255, 120, 110)
		elseif event == "calm" then
			weather.Text = ("Calm – %d s"):format(eventLeft)
			weather.TextColor3 = Color3.fromRGB(150, 210, 255)
		elseif forecast == "storm" or forecast == "calm" then
			weather.Text = ("Forecast: %s in %d s"):format(if forecast == "storm" then "Storm" else "Calm", forecastIn)
			weather.TextColor3 = Color3.fromRGB(255, 215, 90)
		else
			weather.Text = ""
		end
		weather.Visible = weather.Text ~= ""

		local shipCount, jobs, queued, left = num("Ships"), num("Jobs"), num("Queued"), num("RepairLeft")
		if player:GetAttribute("Stalled") == true then
			ships.Text = "Ships in port (storm)"
		elseif jobs + queued > 0 then
			ships.Text = ("Ships %d/%d busy"):format(jobs, shipCount)
				.. (if queued > 0 then (" · %d waiting"):format(queued) else "")
				.. (if left > 0 then (" · next %d s"):format(math.ceil(left)) else "")
		else
			ships.Text = ""
		end
		ships.Visible = ships.Text ~= ""

		local step = num("Tutorial")
		hint.Text = if not loaded then "Loading your wind park..." else HINTS[step] or ""
		hint.Visible = hint.Text ~= ""

		local room = WindConfig.MAX_TURBINES - turbines
		local cost1 = if room > 0 then TurbineEconomy.costForCount(turbines, 1) else 0
		buyOne.Text = if room > 0 then "Buy\n" .. fmt(cost1) else "Park full"
		setEnabled(buyOne, loaded and room > 0 and cash >= cost1)
		local n = math.min(10, room)
		local cost10 = if n > 0 then TurbineEconomy.costForCount(turbines, n) else 0
		buyTen.Text = if n > 0 then ("Buy x%d\n%s"):format(n, fmt(cost10)) else "Park full"
		setEnabled(buyTen, loaded and n > 0 and cash >= cost10)

		-- Reparieren geht auch bei belegten Schiffen (Auftrag wartet); den Fortschritt zeigt die Schiffszeile
		local repairCost = num("RepairCost")
		repair.Text = if repairCost < 0 then "Repair\nAll good" else "Repair\n" .. fmt(repairCost)
		setEnabled(repair, loaded and repairCost >= 0 and cash >= repairCost)

		local gen = num("Gen")
		local levels: { [string]: number } = { rotor = num("Rotor"), gen = gen, tower = num("Tower"), cable = num("Cable") }
		local effect: { [string]: string } = {
			rotor = ("full power at %g m/s"):format(WindConfig.ROTOR_RATED[levels.rotor + 1] or 0),
			gen = ("%d MW per turbine"):format(TurbineEconomy.ratedMw(gen)),
			tower = ("+%d%% wind at the hub"):format(levels.tower * WindConfig.TOWER_WIND_PER_LVL * 100),
			cable = ("park sells up to %d MW"):format(TurbineEconomy.gridMw(levels.cable)),
		}
		for _, entry in UPGRADES do
			local row = upgradeRows[entry.kind]
			local cost = TurbineEconomy.upgradeCost(entry.kind, levels[entry.kind])
			row.info.Text = ("%s  Lv %d\n%s"):format(entry.name, levels[entry.kind], effect[entry.kind])
			row.buy.Text = if cost then fmt(cost) else "MAX"
			setEnabled(row.buy, loaded and cost ~= nil and cash >= cost)
		end

		-- Fehlt ShipCost (noch nicht gesetzt), gilt es als Maximum statt als Gratis-Kauf
		local shipCostAttr = player:GetAttribute("ShipCost")
		local shipCost = if type(shipCostAttr) == "number" then shipCostAttr else -1
		shipInfo.Text = ("Ships  %d/%d\nrepair turbines in parallel"):format(shipCount, WindConfig.MAX_SHIPS)
		shipBuy.Text = if shipCost < 0 then "MAX" else "Buy ship\n" .. fmt(shipCost)
		setEnabled(shipBuy, loaded and shipCost >= 0 and cash >= shipCost)

		local contract = player:GetAttribute("Contract")
		local active = contract == "on" or contract == "paused"
		contractInfo.Text = (if contract == "on" then "Contract: ON"
			elseif contract == "paused" then "Contract: PAUSED"
			else "Service contract")
			.. ("\nauto-repairs below %d%%, +%d%% cost"):format(WindConfig.CONTRACT_AT,
				math.floor((WindConfig.CONTRACT_FEE - 1) * 100 + 0.5))
		contractBuy.Text = if contract == "on" then "Pause"
			elseif contract == "paused" then "Resume"
			else "Contract\n" .. fmt(WindConfig.CONTRACT_COST)
		setEnabled(contractBuy, loaded and (active or cash >= WindConfig.CONTRACT_COST))

		streak.Text = ("Day streak: %d · Achievements %d/%d (+%d %% income)"):format(math.floor(num("Streak")),
			math.floor(num("Achievements")), math.floor(num("AchTotal")), math.floor(num("Bonus")))

		local quests = readQuests()
		local ready = 0
		for i, row in questRows do
			local q = quests[i]
			row.row.Visible = q ~= nil
			claimable[i] = false
			if q then
				local done = q.prog >= q.need
				local progress = if q.kind == "earn" then ("%s/%s cr"):format(fmt(q.prog), fmt(q.need))
					else ("%d/%d"):format(math.floor(q.prog), math.floor(q.need))
				row.info.Text = ("%s\n%s · reward %s cr"):format(questText(q), progress, fmt(q.reward))
				claimable[i] = loaded and done and not q.claimed
				row.claim.Text = if q.claimed then "Done ✓" else "Collect"
				setEnabled(row.claim, claimable[i])
				if claimable[i] then
					ready += 1
				end
			end
		end
		noQuests.Visible = #quests == 0
		badge.Text = tostring(ready)
		badge.Visible = ready > 0

		-- Manager: 0 = nicht eingestellt, 1 = aktiv, 2 = pausiert; fehlende Kosten → Einstellen gesperrt
		local function managerButton(btn: TextButton, state: number, costName: string)
			local costAttr = player:GetAttribute(costName)
			local cost = if type(costAttr) == "number" then costAttr else nil
			if state == 1 then
				btn.Text = "Pause"
			elseif state == 2 then
				btn.Text = "Resume"
			else
				btn.Text = if cost then "Hire\n" .. fmt(cost) .. " cr" else "Hire"
			end
			setEnabled(btn, loaded and (state ~= 0 or (cost ~= nil and cash >= cost)))
		end
		local function stateText(state: number): string
			return if state == 1 then "  ON" elseif state == 2 then "  PAUSED" else ""
		end
		local buildState, repairState = math.floor(num("MgrBuild")), math.floor(num("MgrRepair"))
		buildInfo.Text = "Site manager" .. stateText(buildState) .. "\nauto-buys turbines, upgrades, grid, ships"
		managerButton(buildBtn, buildState, "MgrBuildCost")
		repairMgrInfo.Text = "Workshop manager" .. stateText(repairState) .. "\nauto-repairs at good moments"
		managerButton(repairMgrBtn, repairState, "MgrRepairCost")
		local saving = player:GetAttribute("Saving") == true
		savingInfo.Text = if saving then ("Savings mode: on — keeps %s cr"):format(fmt(num("SavingTarget")))
			else "Savings mode: off — managers may spend everything"
		savingBtn.Text = if saving then "Turn off" else "Turn on"
		setEnabled(savingBtn, loaded)
		local goal, log = player:GetAttribute("MgrGoal"), player:GetAttribute("MgrLog")
		local lines = {}
		if type(goal) == "string" and goal ~= "" then
			table.insert(lines, "Saving up for: " .. clip(goal, 80))
		end
		if type(log) == "string" and log ~= "" then
			table.insert(lines, "Last: " .. clip(log, 120))
		end
		managerStatus.Text = table.concat(lines, "\n")
		managerStatus.Visible = #lines > 0
	end

	player.AttributeChanged:Connect(render)
	Workspace.AttributeChanged:Connect(render) -- Wind, Hour, Price, Event, Forecast …
	render()

	local toastId = 0
	Remotes.event("Notify").OnClientEvent:Connect(function(message: unknown)
		if type(message) ~= "string" then
			return
		end
		toastId += 1
		local id = toastId
		toast.Text = string.sub(message, 1, 120)
		toast.Visible = true
		task.delay(3, function()
			if toastId == id then
				toast.Visible = false
			end
		end)
	end)
end

return HudController

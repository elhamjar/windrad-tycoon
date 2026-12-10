--!strict
-- HudController: Kapital, Einnahmen/s, Wind (am eigenen Park) mit Balken, Uhrzeit/Strompreis, Wetterereignis,
-- Schiffe, Turbinenzahl; Kaufleiste unten (Touch-Ziele ≥ 56 px): Buy, Buy ×10, Repair, Upgrades (Panel mit
-- Rotor/Generator/Turm/Netz, Schiff, Wartungsvertrag; scrollt, wenn der Platz fehlt). Erste-Minute-Hinweis in 3 Schritten.
-- Zeigt nur Server-Attribute an; Preise rechnet es mit denselben Shared-Formeln nach. Safe Insets: CoreUISafeInsets.
-- M3: Zeile Tagesserie/Erfolge und Panel „Daily tasks“ (Attribut Quests als JSON, Collect → ClaimQuest).
-- M4: Panel „Managers“ (MgrBuild/MgrRepair 0/1/2, Kosten, Saving/SavingTarget, MgrGoal/MgrLog) → ToggleManager/ToggleSaving.
-- M5: Kaufpreise aus BuyCost1/BuyCost10/BuyCount10, MwPer/GridMw vom Server; Panel „Company“ (Repowering, Autopilot,
-- Forschung, Konzernzentrale; Attribut Tech als JSON). Gamepad: Panel öffnen wählt den ersten aktiven Knopf, B schließt, Y = Company.
-- M6: im Upgrades-Panel Versicherung (Insurance/InsPremium → ToggleInsurance), Lieferverträge (Ppa als JSON → SignPpa),
-- weitere Ausbauten (Levels als JSON, SolarMw, BatSoc/BatMax → BuyUpgrade); Spieler-Attribut Forecast (LiDAR) vor Workspace.
-- M7: Preise aller Ausbauten vom Server (Prices als JSON, −2 = an diesem Standort nicht angeboten → Zeile aus),
-- Wetter des eigenen Standorts als Spieler-Attribute (Event, Forecast …), Wasserstoff (H2 → SellH2), im Company-Panel
-- Standorte (Site, Sites als JSON → Travel), Spezialisierung (BuyUpgrade "spec") und Wahl der Reihe fürs Repowering.

local AvatarEditorService = game:GetService("AvatarEditorService")
local GuiService = game:GetService("GuiService")
local HttpService = game:GetService("HttpService")
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local WindConfig = require(Shared.Config.WindConfig)
local Remotes = require(Shared.Remotes)
local TurbineEconomy = require(Shared.TurbineEconomy)

local HudController = {}

-- M13: Upgrades-Panel auf einem Tab öffnen (Markt-Prompts, NPC-Dialoge); start() setzt die echte Funktion.
HudController.openUpgrades = function(_tab: string?) end

-- Design-Tokens im Simulator-Stil: satte Flächen mit Verlauf (oben heller), dicker dunkler Rand,
-- Knöpfe nach Rolle gefärbt (Kaufen grün, Umschalter himmelblau, Ausbau orange), weiße Schrift mit dunkler Kontur.
local PANEL = Color3.fromRGB(52, 72, 196) -- Indigo: Panels, Hinweis
local PANEL_ALPHA = 0.04
local RAISED = Color3.fromRGB(22, 28, 86) -- Balkenspur
local OUTLINE = Color3.fromRGB(16, 20, 54) -- dicker Rand und Textkontur überall
local OUTLINE_W = 3
local BUTTON = Color3.fromRGB(64, 206, 76) -- Hauptknöpfe (Kaufen), aktiver Tab
local SECONDARY = Color3.fromRGB(48, 160, 245) -- Panel-Umschalter
local ORANGE = Color3.fromRGB(255, 150, 28) -- Ausbauten, Reparatur
local BUTTON_OFF = Color3.fromRGB(128, 134, 150) -- gesperrt: grau
local TEXT = Color3.fromRGB(255, 255, 255)
local MUTED = Color3.fromRGB(205, 215, 255) -- Beschriftungen (mit Kontur lesbar auf Indigo)
local GOLD = Color3.fromRGB(255, 210, 70) -- Vorhersage/Warnung
local SUCCESS = Color3.fromRGB(46, 190, 90)
local INFO = Color3.fromRGB(40, 140, 240)
local DANGER = Color3.fromRGB(240, 70, 80) -- Fehler (Text und Meldung)
local BADGE = Color3.fromRGB(230, 36, 56) -- Zählerpunkt
local FONT = Enum.Font.BuilderSansBold
local FONT_BOLD = Enum.Font.FredokaOne -- Überschriften, Knöpfe, Zahlen
local RADIUS = 16 -- Panels, Knöpfe
local RADIUS_SM = 14 -- Hinweis
-- Verlauf multipliziert die Grundfarbe: oben volle Farbe, unten dunkler; färbt so jede Rolle ohne eigene Sequenz
local SHADE = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(196, 196, 210))
local PAD = 12 -- Innenabstand waagerecht; senkrecht 8 (Höhenrechnung in layout())
local GAP = 8 -- Abstand in Listen und Rastern
local TOUCH = 64 -- Höhe der Knöpfe (≥ 56 px)
local TOUCH_COMPACT = 58 -- 2×2-Kaufleiste auf Touch/schmalen Bildschirmen (≥ 56 px)
local JUMP_CLEARANCE = 130 -- px über dem unteren Rand: Platz für den Sprungknopf rechts unten

local HINTS = {
	[0] = "1/3 Press Buy to build another wind turbine.",
	[1] = "2/3 Turbines wear down. When one breaks, press Repair.",
	[2] = "3/3 Open Upgrades: a bigger rotor, generator or tower earns more.",
}

local UPGRADES: { { kind: TurbineEconomy.UpgradeKind, name: string } } = {
	{ kind = "rotor", name = "Rotor" },
	{ kind = "gen", name = "Generator" },
	{ kind = "tower", name = "Tower" },
	{ kind = "cable", name = "Grid" },
}

-- M10: Tabs im Upgrades-Panel. Extras nach WindConfig.EXTRAS.kind; unbekannt -> Build.
local TABS = { { id = "build", name = "Build" }, { id = "upkeep", name = "Upkeep" }, { id = "market", name = "Market" } }
local EXTRA_TAB: { [string]: string } = {
	lep = "upkeep", kolk = "upkeep", cms = "upkeep", port = "upkeep", heli = "upkeep", wake = "upkeep", lidar = "upkeep",
	soft = "market", pv = "market", bat = "market", ely = "market",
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

-- Höchstens eine Nachkommastelle, ganze Zahlen ohne
local function dec1(n: number): string
	local r = math.floor(n * 10 + 0.5) / 10
	return if r % 1 == 0 then ("%d"):format(r) else ("%.1f"):format(r)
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

-- Feiner Rand; Border-Modus, sonst umrandet UIStroke bei Text-Objekten die Schrift
local function stroke(parent: Instance, color: Color3, transparency: number): UIStroke
	local s = Instance.new("UIStroke")
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Color = color
	s.Transparency = transparency
	s.Thickness = OUTLINE_W
	s.Parent = parent
	return s
end

local function shade(parent: Instance)
	local g = Instance.new("UIGradient")
	g.Color = SHADE
	g.Rotation = 90 -- oben nach unten
	g.Parent = parent
end

local function padding(parent: Instance, x: number, y: number)
	local p = Instance.new("UIPadding")
	p.PaddingLeft, p.PaddingRight = UDim.new(0, x), UDim.new(0, x)
	p.PaddingTop, p.PaddingBottom = UDim.new(0, y), UDim.new(0, y)
	p.Parent = parent
end

local function label(parent: Instance, size: UDim2, textSize: number): TextLabel
	local l = Instance.new("TextLabel")
	l.Size = size
	l.BackgroundTransparency = 1
	l.Font = FONT
	l.TextSize = textSize
	l.TextColor3 = TEXT
	l.TextStrokeColor3 = OUTLINE -- weiße Schrift mit dunkler Kontur liest sich auf jeder Fläche
	l.TextStrokeTransparency = 0
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.Parent = parent
	return l
end

-- Gamepad-Auswahlring für alle HUD-Knöpfe (Vorlage, wird nicht selbst eingehängt)
local selectionRing = Instance.new("Frame")
selectionRing.BackgroundTransparency = 1
selectionRing.Size = UDim2.new(1, 12, 1, 12)
selectionRing.Position = UDim2.fromOffset(-6, -6)
corner(selectionRing, RADIUS + 6)
stroke(selectionRing, TEXT, 0)

local PRESS = TweenInfo.new(0.08, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local BOUNCE = TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out)

-- Attribut Active: Knopf ist aktiv und farbig (showPanel wählt damit per Gamepad den ersten aktiven Knopf)
local function button(parent: Instance, width: number, onClick: () -> ()): TextButton
	local b = Instance.new("TextButton")
	b.Size = UDim2.fromOffset(width, TOUCH)
	b.BackgroundColor3 = BUTTON
	b.AutoButtonColor = false -- Hover/Druck übernehmen Overlay und UIScale unten
	b.Font = FONT_BOLD
	b.TextSize = 18
	b.TextColor3 = TEXT
	b.TextStrokeColor3 = OUTLINE
	b.TextStrokeTransparency = 0
	b.SelectionImageObject = selectionRing
	b:SetAttribute("Active", true)
	b.Parent = parent
	corner(b, RADIUS)
	stroke(b, OUTLINE, 0)
	shade(b)
	-- Hover: heller Schleier und 105 %; Druck: Quetschen auf 92 %, beim Loslassen federnd zurück.
	-- Nur bei Eingabe, keine Tweens pro Frame.
	local hover = Instance.new("Frame")
	hover.Size = UDim2.fromScale(1, 1)
	hover.BackgroundColor3 = Color3.new(1, 1, 1)
	hover.BackgroundTransparency = 1
	hover.Parent = b
	corner(hover, RADIUS)
	local scale = Instance.new("UIScale")
	scale.Parent = b
	local hovered = false
	b.InputBegan:Connect(function(input: InputObject)
		local t = input.UserInputType
		if t == Enum.UserInputType.MouseMovement and b.BackgroundColor3 ~= BUTTON_OFF then
			hovered = true
			TweenService:Create(hover, PRESS, { BackgroundTransparency = 0.85 }):Play()
			TweenService:Create(scale, PRESS, { Scale = 1.05 }):Play()
		elseif t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.Touch then
			TweenService:Create(scale, PRESS, { Scale = 0.92 }):Play()
		end
	end)
	b.InputEnded:Connect(function(input: InputObject)
		local t = input.UserInputType
		if t == Enum.UserInputType.MouseMovement then
			hovered = false
			TweenService:Create(hover, PRESS, { BackgroundTransparency = 1 }):Play()
			TweenService:Create(scale, PRESS, { Scale = 1 }):Play()
		elseif t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.Touch then
			TweenService:Create(scale, BOUNCE, { Scale = if hovered and b.BackgroundColor3 ~= BUTTON_OFF then 1.05 else 1 }):Play()
		end
	end)
	b.Activated:Connect(function()
		if player:GetAttribute("DataLoaded") == true then
			onClick()
		end
	end)
	return b
end

-- Zweitknopf (Panel-Umschalter): himmelblau, bleibt immer aktiv
local function secondary(b: TextButton)
	b.BackgroundColor3 = SECONDARY
	b.TextColor3 = TEXT
	b:SetAttribute("Active", false)
end

-- Ausbau-Rolle: orange statt grün, wenn aktiv (setEnabled liest OnColor)
local function upgradeRole(b: TextButton)
	b:SetAttribute("OnColor", ORANGE)
	b.BackgroundColor3 = ORANGE
end

local function panel(parent: Instance): Frame
	local f = Instance.new("Frame")
	f.BackgroundColor3 = PANEL
	f.BackgroundTransparency = PANEL_ALPHA
	f.Parent = parent
	corner(f, RADIUS)
	stroke(f, OUTLINE, 0)
	shade(f)
	padding(f, PAD, GAP)
	return f
end

-- Zähler hängt über der Ecke, damit er den schmalen Knopftext nicht verdeckt
local function newBadge(parent: GuiObject): TextLabel
	-- Runder roter Punkt mit Zahl; weißer Ring trennt ihn von jeder Knopffarbe
	local b = label(parent, UDim2.fromOffset(24, 24), 14)
	b.AnchorPoint = Vector2.new(1, 0)
	b.Position = UDim2.new(1, 8, 0, -8)
	b.ZIndex = 2
	b.Font = FONT_BOLD
	b.TextXAlignment = Enum.TextXAlignment.Center
	b.BackgroundColor3 = BADGE
	b.BackgroundTransparency = 0
	b.Visible = false
	corner(b, 12)
	stroke(b, TEXT, 0).Thickness = 2
	return b
end

local function list(parent: Instance, horizontal: boolean)
	local l = Instance.new("UIListLayout")
	l.FillDirection = if horizontal then Enum.FillDirection.Horizontal else Enum.FillDirection.Vertical
	l.HorizontalAlignment = Enum.HorizontalAlignment.Center
	l.VerticalAlignment = Enum.VerticalAlignment.Center
	l.SortOrder = Enum.SortOrder.LayoutOrder
	l.Padding = UDim.new(0, GAP)
	l.Parent = parent
end

local function setEnabled(b: TextButton, enabled: boolean)
	if not enabled and b.BackgroundColor3 ~= BUTTON_OFF then
		local hover = b:FindFirstChildOfClass("Frame")
		if hover then
			hover.BackgroundTransparency = 1 -- Schleier weg, falls der Knopf unter der Maus gesperrt wird
		end
		local scale = b:FindFirstChildOfClass("UIScale")
		if scale then
			scale.Scale = 1 -- kein Hover-Wachstum auf gesperrten Knöpfen
		end
	end
	local on = b:GetAttribute("OnColor")
	b.BackgroundColor3 = if not enabled then BUTTON_OFF elseif typeof(on) == "Color3" then on else BUTTON
	b.TextColor3 = TEXT
	b:SetAttribute("Active", enabled)
end

-- Senkrechte Liste, die scrollt, wenn das Panel zu niedrig ist
local function scrollList(parent: Instance): ScrollingFrame
	local s = Instance.new("ScrollingFrame")
	s.Size = UDim2.fromScale(1, 1)
	s.BackgroundTransparency = 1
	s.BorderSizePixel = 0
	s.ScrollBarThickness = 4
	s.ScrollBarImageColor3 = MUTED
	s.ScrollBarImageTransparency = 0.4
	s.ScrollingDirection = Enum.ScrollingDirection.Y
	s.CanvasSize = UDim2.new()
	s.AutomaticCanvasSize = Enum.AutomaticSize.Y
	s.Selectable = false -- Gamepad wählt die Knöpfe darin, nicht die Liste selbst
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

-- JSON-Attribut als Tabelle; leer oder kaputt → {}
local function readJson(name: string): { [string]: any }
	local raw = player:GetAttribute(name)
	if type(raw) ~= "string" or raw == "" then
		return {}
	end
	local ok, data = pcall(HttpService.JSONDecode, HttpService, raw)
	return if ok and type(data) == "table" then data else {}
end

type TechState ={ done: { [string]: boolean }, cur: string, left: number, perks: { [string]: number } }

-- Attribut Tech (JSON vom Server); leer oder kaputt → nichts erforscht, keine Perks
local function readTech(): TechState
	local out: TechState = { done = {}, cur = "", left = 0, perks = {} }
	local raw = player:GetAttribute("Tech")
	if type(raw) ~= "string" or raw == "" then
		return out
	end
	local ok, data = pcall(HttpService.JSONDecode, HttpService, raw)
	if not ok or type(data) ~= "table" then
		return out
	end
	if type(data.done) == "table" then
		for _, id in data.done do
			if type(id) == "string" then
				out.done[id] = true
			end
		end
	end
	out.cur = if type(data.cur) == "string" then data.cur else ""
	out.left = math.max(0, tonumber(data.left) or 0)
	if type(data.perks) == "table" then
		for _, p in data.perks do
			if type(p) == "table" and type(p.id) == "string" then
				out.perks[p.id] = math.floor(tonumber(p.lvl) or 0)
			end
		end
	end
	return out
end

local researchNames: { [string]: string } = {}
for _, r in WindConfig.RESEARCH do
	researchNames[r.id] = r.name
end
local perkNames: { [string]: string } = {}
local labValue = 0
for _, p in WindConfig.PERKS do
	perkNames[p.id] = p.name
	if p.id == "lab" then
		labValue = p.value
	end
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
	-- Kompakte Karte: Geld groß, Ertrag klein im Akzent, Rest als gedämpfte Beschriftung
	local statsPad = stats:FindFirstChildOfClass("UIPadding") :: UIPadding
	statsPad.PaddingTop, statsPad.PaddingBottom = UDim.new(0, PAD), UDim.new(0, PAD)
	local captionSize = 15
	local function caption(order: number): TextLabel
		local l = label(stats, UDim2.new(1, 0, 0, 18), captionSize)
		l.LayoutOrder = order
		l.TextColor3 = MUTED
		return l
	end
	local money = label(stats, UDim2.new(1, 0, 0, 38), 36)
	money.Font = FONT_BOLD
	money.TextColor3 = GOLD
	-- Kurzer „Pop“, wenn das Geld steigt; höchstens 2/s, ein Tween auf einem UIScale
	local moneyScale = Instance.new("UIScale")
	moneyScale.Parent = money
	local POP = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, 0, true)
	local lastMoney, lastPop = num("Money"), 0
	player:GetAttributeChangedSignal("Money"):Connect(function()
		local now = num("Money")
		if now > lastMoney and os.clock() - lastPop >= 0.5 then
			lastPop = os.clock()
			TweenService:Create(moneyScale, POP, { Scale = 1.12 }):Play()
		end
		lastMoney = now
	end)
	local income = label(stats, UDim2.new(1, 0, 0, 18), 16)
	income.Font = FONT_BOLD
	income.TextColor3 = BUTTON
	income.LayoutOrder = 1
	local wind = caption(2)
	local barBack = Instance.new("Frame")
	barBack.Size = UDim2.new(1, 0, 0, 10)
	barBack.BackgroundColor3 = RAISED
	barBack.BorderSizePixel = 0
	barBack.LayoutOrder = 3
	barBack.Parent = stats
	corner(barBack, 5)
	stroke(barBack, OUTLINE, 0).Thickness = 2
	local bar = Instance.new("Frame")
	bar.BackgroundColor3 = BUTTON
	bar.BorderSizePixel = 0
	bar.Parent = barBack
	corner(bar, 5)
	shade(bar)
	local clock = caption(4)
	-- Wetter- und Schiffszeile: unsichtbar, wenn leer (UIListLayout lässt sie dann aus)
	local weather = label(stats, UDim2.new(1, 0, 0, 0), captionSize)
	weather.LayoutOrder = 5
	weather.AutomaticSize = Enum.AutomaticSize.Y
	weather.TextWrapped = true
	weather.Font = FONT_BOLD
	local ships = caption(6)
	local count = caption(7)
	-- Dauerhaft sichtbar, solange nicht gespeichert wird (der Toast allein ist nach 3 s weg)
	local guest = caption(8)
	guest.Font = FONT_BOLD
	guest.TextColor3 = DANGER
	guest.Text = "Not saving (guest mode)"
	local streak = label(stats, UDim2.new(1, 0, 0, 0), 14)
	streak.LayoutOrder = 9
	streak.AutomaticSize = Enum.AutomaticSize.Y
	streak.TextWrapped = true
	streak.TextColor3 = MUTED
	-- Spielzeit-Geschenk: Countdown bis zur nächsten Stufe (Attribute GiftAt/GiftReward, ParkService), immer sichtbar
	local gift = label(stats, UDim2.new(1, 0, 0, 18), captionSize)
	gift.LayoutOrder = 10
	gift.Font = FONT_BOLD
	gift.TextColor3 = Color3.fromRGB(250, 204, 60)
	task.spawn(function()
		while gift.Parent do
			local at = num("GiftAt")
			local left = math.max(0, math.ceil(at - Workspace:GetServerTimeNow()))
			gift.Visible = at > 0
			gift.Text = ("🎁 Gift in %d:%02d · +%s cr"):format(left // 60, left % 60, fmt(num("GiftReward")))
			task.wait(1)
		end
	end)
	-- Feinschliff: auf schmalen Bildschirmen (< 600 px) startet die Karte eingeklappt: Geld, Ertrag, Wind,
	-- Wetter und Gastmodus bleiben, Uhrzeit/Schiffe/Turbinen/Serie per Pfeil oben rechts.
	local statsOpen = true
	local statsAuto = false -- Startzustand je nach Breite nur einmal setzen
	local statsToggle = Instance.new("TextButton")
	statsToggle.Size = UDim2.fromOffset(36, 36)
	statsToggle.Position = UDim2.fromOffset(12 + 240 - 40, 16)
	statsToggle.BackgroundTransparency = 1
	statsToggle.Font = FONT -- FredokaOne hat keine Pfeile ▴▾
	statsToggle.TextSize = 20
	statsToggle.TextColor3 = MUTED
	statsToggle.TextStrokeColor3, statsToggle.TextStrokeTransparency = OUTLINE, 0
	statsToggle.ZIndex = 5
	statsToggle.Visible = false
	statsToggle.Parent = gui
	local function applyDetails()
		clock.Visible, count.Visible, streak.Visible = statsOpen, statsOpen, statsOpen
		wind.Visible, barBack.Visible = statsOpen, statsOpen -- Handy quer: eingeklappt bleibt Platz für den Park
		ships.Visible = statsOpen and ships.Text ~= ""
		statsToggle.Text = if statsOpen then "▴" else "▾"
	end
	statsToggle.Activated:Connect(function()
		statsOpen = not statsOpen
		statsAuto = true -- Wahl des Spielers gilt, layout() stellt nicht mehr um
		applyDetails()
	end)

	-- Hinweis und Meldungen oben Mitte (gleiche Fläche und Linie wie die Panels)
	local function banner(textSize: number): TextLabel
		local l = label(gui, UDim2.fromOffset(460, 40), textSize)
		l.AnchorPoint = Vector2.new(0.5, 0)
		l.TextXAlignment = Enum.TextXAlignment.Center
		l.TextWrapped = true
		l.BackgroundColor3 = PANEL
		l.BackgroundTransparency = PANEL_ALPHA
		corner(l, RADIUS_SM)
		padding(l, PAD, 0)
		return l
	end
	local hint = banner(18)
	hint.Position = UDim2.new(0.5, 0, 0, 12)
	hint.TextScaled = true -- auf dem Handy ist der Hinweis schmaler: Schrift schrumpft statt überzulaufen
	local hintMax = Instance.new("UITextSizeConstraint")
	hintMax.MaxTextSize = 18
	hintMax.Parent = hint
	stroke(hint, OUTLINE, 0)
	shade(hint)
	local toast = banner(17)
	toast.Position = UDim2.new(0.5, 0, 0, 60)
	toast.Font = FONT_BOLD
	toast.AutomaticSize = Enum.AutomaticSize.Y -- lange Meldungen (Willkommen zurück) brechen um statt abgeschnitten zu werden
	toast.Visible = false
	toast.BackgroundTransparency = 0
	-- Dicke Pille, Fläche in der Farbe der Art (setzt nextToast), springt beim Erscheinen auf
	(toast:FindFirstChildOfClass("UICorner") :: UICorner).CornerRadius = UDim.new(1, 0)
	stroke(toast, OUTLINE, 0)
	shade(toast)
	local toastScale = Instance.new("UIScale")
	toastScale.Parent = toast
	-- Hinweis und Meldung liegen über dem Aufgaben-Panel, falls es sie auf schmalen Bildschirmen überdeckt
	hint.ZIndex, toast.ZIndex = 3, 3

	-- Upgrades-Panel (Lage, Breite und Höhe setzt layout()); die Zeilen scrollen, wenn der Bildschirm zu niedrig ist
	local upgradesPanel = panel(gui)
	upgradesPanel.Visible = false
	local scroller = scrollList(upgradesPanel)
	scroller.Size = UDim2.new(1, 0, 1, -44)
	scroller.Position = UDim2.fromOffset(0, 44)
	local rowCount = 0
	local rowTab: { [GuiObject]: string } = {} -- Zeilen-Frame -> Tab
	local currentTab = "build"
	local render: () -> () -- unten definiert
	local tabButtons: { [string]: TextButton } = {}
	local tabBadges: { [string]: TextLabel } = {}
	local tabBar = Instance.new("Frame")
	tabBar.Size = UDim2.new(1, 0, 0, 36)
	tabBar.Name = "TabBar"
	tabBar.BackgroundTransparency = 1
	tabBar.Parent = upgradesPanel
	for i, t in TABS do
		local b = button(tabBar, 0, function()
			currentTab = t.id
			render()
		end)
		b.Size = UDim2.new(1 / 3, -6, 1, 0)
		b.Position = UDim2.new((i - 1) / 3, if i == 1 then 0 else 6, 0, 0)
		b.TextSize = 15
		b.Text = t.name
		tabButtons[t.id] = b
		tabBadges[t.id] = newBadge(b)
	end
	local function addRow(onClick: () -> (), tab: string): (TextLabel, TextButton)
		rowCount += 1
		local row = Instance.new("Frame")
		row.LayoutOrder = rowCount
		row.Size = UDim2.new(1, -10, 0, TOUCH) -- Platz für den Scrollbalken
		row.BackgroundTransparency = 1
		row.Parent = scroller
		local info = label(row, UDim2.new(1, -150, 1, 0), 16)
		info.TextWrapped = true
		local buy = button(row, 140, onClick)
		upgradeRole(buy)
		buy.AnchorPoint = Vector2.new(1, 0)
		buy.Position = UDim2.fromScale(1, 0)
		rowTab[row] = tab
		return info, buy
	end
	local upgradeRows: { [string]: { info: TextLabel, buy: TextButton } } = {}
	for _, entry in UPGRADES do
		local info, buy = addRow(function()
			Remotes.event("BuyUpgrade"):FireServer(entry.kind)
		end, "build")
		upgradeRows[entry.kind] = { info = info, buy = buy }
	end
	local shipInfo, shipBuy = addRow(function()
		Remotes.event("BuyShip"):FireServer()
	end, "build")
	local contractInfo, contractBuy = addRow(function()
		Remotes.event("ToggleContract"):FireServer()
	end, "upkeep")
	-- M6: Versicherung, Stromlieferverträge (Statuszeile + ein Knopf je Angebot), weitere Ausbauten
	local insInfo, insBtn = addRow(function()
		Remotes.event("ToggleInsurance"):FireServer()
	end, "upkeep")
	rowCount += 1
	local ppaStatus = label(scroller, UDim2.new(1, -10, 0, 44), 14)
	ppaStatus.LayoutOrder = rowCount
	ppaStatus.TextWrapped = true
	ppaStatus.TextColor3 = MUTED
	local ppaRows: { { info: TextLabel, buy: TextButton } } = {}
	local ppaSeen: { [number]: number? } = {} -- angezeigter Preis je Angebot (Server prüft ihn beim Unterschreiben)
	for i in WindConfig.PPA_KINDS do
		local info, buy = addRow(function()
			if ppaSeen[i] then
				Remotes.event("SignPpa"):FireServer(i, ppaSeen[i])
			end
		end, "market")
		ppaRows[i] = { info = info, buy = buy }
	end
	local extraRows: { [string]: { info: TextLabel, buy: TextButton } } = {}
	for _, x in WindConfig.EXTRAS do
		local info, buy = addRow(function()
			Remotes.event("BuyUpgrade"):FireServer(x.kind)
		end, EXTRA_TAB[x.kind] or "build")
		extraRows[x.kind] = { info = info, buy = buy }
	end
	-- M7: Wasserstofflager
	local h2Info, h2Btn = addRow(function()
		Remotes.event("SellH2"):FireServer()
	end, "market")

	-- Aufgaben-Panel (Lage setzt layout()); höchstens 3 Zeilen, scrollt bei wenig Platz
	local questPanel = panel(gui)
	questPanel.Visible = false
	local questScroller = scrollList(questPanel)
	local noQuests = label(questScroller, UDim2.new(1, -10, 0, 30), 16)
	noQuests.TextColor3 = MUTED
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
	-- M8: Adventskalender (nur im Dezember sichtbar)
	local adventRow = Instance.new("Frame")
	adventRow.LayoutOrder = 4
	adventRow.Size = UDim2.new(1, -10, 0, TOUCH)
	adventRow.BackgroundTransparency = 1
	adventRow.Parent = questScroller
	local adventInfo = label(adventRow, UDim2.new(1, -130, 1, 0), 16)
	adventInfo.TextWrapped = true
	local adventBtn = button(adventRow, 120, function()
		Remotes.event("OpenDoor"):FireServer()
	end)
	adventBtn.AnchorPoint = Vector2.new(1, 0)
	adventBtn.Position = UDim2.fromScale(1, 0)
	-- M10: Rückkehr-Zeile ganz oben (Serie, Reset der Aufgaben, Offline-Deckel)
	local dailyInfo = label(questScroller, UDim2.new(1, -10, 0, 44), 14)
	dailyInfo.LayoutOrder = 0
	dailyInfo.TextWrapped = true
	dailyInfo.TextColor3 = MUTED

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
	managerStatus.TextColor3 = MUTED

	-- M5: Company-Panel (gleiche Lage wie das Manager-Panel): Repowering, Autopilot, Forschung, Konzernzentrale.
	-- Zeilen wachsen mit dem Text (lange Beschreibungen auf schmalen Bildschirmen), mindestens TOUCH hoch.
	local companyPanel = panel(gui)
	companyPanel.Visible = false
	-- Audit 2026-12-11: vier Tabs statt einer langen Liste (Kinder fanden „Repower“ nicht); je Tab eine eigene Liste
	local COMPANY_TABS = { { id = "repower", name = "Repower" }, { id = "sites", name = "Sites" },
		{ id = "paint", name = "Paint" }, { id = "hq", name = "Research" } }
	local companyLists: { [string]: ScrollingFrame } = {}
	local companyTabButtons: { [string]: TextButton } = {}
	local companyTab = "repower"
	local companyTabBar = Instance.new("Frame")
	companyTabBar.Name = "TabBar"
	companyTabBar.Size = UDim2.new(1, 0, 0, 36)
	companyTabBar.BackgroundTransparency = 1
	companyTabBar.Parent = companyPanel
	for i, t in COMPANY_TABS do
		local s = scrollList(companyPanel)
		s.Size = UDim2.new(1, 0, 1, -44)
		s.Position = UDim2.fromOffset(0, 44)
		s.Visible = t.id == companyTab
		companyLists[t.id] = s
		local b = button(companyTabBar, 0, function()
			companyTab = t.id
			render()
		end)
		b.Size = UDim2.new(1 / #COMPANY_TABS, -6, 1, 0)
		b.Position = UDim2.new((i - 1) / #COMPANY_TABS, if i == 1 then 0 else 6, 0, 0)
		b.TextSize = 15
		b.Text = t.name
		companyTabButtons[t.id] = b
	end
	local companyScroller = companyLists.repower -- companyLabel/companyRow hängen an die Liste des aktuellen Abschnitts
	local companyOrder = 0
	local function companyLabel(textSize: number): TextLabel
		companyOrder += 1
		local l = label(companyScroller, UDim2.new(1, -10, 0, 0), textSize)
		l.LayoutOrder = companyOrder
		l.AutomaticSize = Enum.AutomaticSize.Y
		l.TextWrapped = true
		if textSize >= 18 then
			l.Font = FONT_BOLD -- Abschnittstitel
		else
			l.TextColor3 = MUTED
		end
		return l
	end
	local function companyRow(onClick: () -> ()): (Frame, TextLabel, TextButton)
		companyOrder += 1
		local row = Instance.new("Frame")
		row.LayoutOrder = companyOrder
		row.Size = UDim2.new(1, -10, 0, TOUCH) -- Platz für den Scrollbalken
		row.AutomaticSize = Enum.AutomaticSize.Y
		row.BackgroundTransparency = 1
		row.Parent = companyScroller
		local info = label(row, UDim2.new(1, -130, 0, TOUCH), 15)
		info.AutomaticSize = Enum.AutomaticSize.Y
		info.TextWrapped = true
		local b = button(row, 120, onClick)
		b.AnchorPoint = Vector2.new(1, 0)
		b.Position = UDim2.fromScale(1, 0)
		return row, info, b
	end

	-- Repowering mit Bestätigung: erstes Tippen schärft den Knopf 6 s lang, zweites feuert
	local repowerArmedUntil = 0
	local repowerLand = false -- M7: Reihe für den nächsten Standort (Knopf darunter)
	local _, repowerInfo, repowerBtn = companyRow(function()
		if num("RepowerGain") <= 0 then
			return
		end
		if os.clock() < repowerArmedUntil then
			repowerArmedUntil = 0
			Remotes.event("Repower"):FireServer(repowerLand)
		else
			repowerArmedUntil = os.clock() + 6
		end
		render()
	end)
	local lineRow, lineInfo, lineBtn = companyRow(function()
		repowerLand = not repowerLand
		render()
	end)
	local autoRow, autoInfo, autoBtn = companyRow(function()
		Remotes.event("ToggleAutopilot"):FireServer()
	end)

	-- M7: Standorte (aktueller Standort, Spezialisierung, Liste mit Reisen)
	companyScroller = companyLists.sites
	companyLabel(18).Text = "Sites"
	local siteInfo = companyLabel(15)
	local _, specInfo, specBtn = companyRow(function()
		Remotes.event("BuyUpgrade"):FireServer("spec")
	end)
	local siteRows: { { info: TextLabel, btn: TextButton } } = {}
	for _, s in WindConfig.SITES do
		local _, info, btn = companyRow(function()
			Remotes.event("Travel"):FireServer(s.id)
		end)
		table.insert(siteRows, { info = info, btn = btn })
	end
	local siteById: { [string]: WindConfig.Site } = {}
	for _, s in WindConfig.SITES do
		siteById[s.id] = s
	end
	-- M8: Lackierungen; Pass-Kauf zeigt Roblox selbst an (PromptGamePassPurchase), der Server prüft den Besitz
	companyScroller = companyLists.paint
	companyLabel(18).Text = "Paint"
	local passRow, passInfo, passBtn = companyRow(function()
		local id = num("PassId")
		if id > 0 then
			MarketplaceService:PromptGamePassPurchase(player, id)
		end
	end)
	passInfo.Text = "Paint Shop pass: four extra paint jobs for all your turbines. Looks only, no advantage."
	local skinRows: { { row: Frame, info: TextLabel, btn: TextButton } } = {}
	for _, skin in WindConfig.SKINS do
		local skinRow, info, btn = companyRow(function()
			Remotes.event("SetSkin"):FireServer(skin.id)
		end)
		table.insert(skinRows, { row = skinRow, info = info, btn = btn })
	end
	companyScroller = companyLists.hq
	companyLabel(18).Text = "Research"
	local researchRows: { { info: TextLabel, btn: TextButton } } = {}
	for _, r in WindConfig.RESEARCH do
		local _, info, btn = companyRow(function()
			Remotes.event("StartResearch"):FireServer(r.id)
		end)
		table.insert(researchRows, { info = info, btn = btn })
	end
	local hqHeader = companyLabel(18)
	local perkRows: { { info: TextLabel, btn: TextButton } } = {}
	for _, p in WindConfig.PERKS do
		local _, info, btn = companyRow(function()
			Remotes.event("BuyPerk"):FireServer(p.id)
		end)
		table.insert(perkRows, { info = info, btn = btn })
	end

	-- Park-Übersicht: jede Turbine als Kachel (Attribut TurbineStates, ein Zeichen je Turbine). Ab RENDER_CAP
	-- stehen weitere Turbinen nur hier, nicht als Modell in der Welt.
	local parkPanel = panel(gui)
	parkPanel.Visible = false
	local parkScroller = scrollList(parkPanel);
	(parkScroller:FindFirstChildOfClass("UIListLayout") :: UIListLayout).VerticalAlignment = Enum.VerticalAlignment.Top
	local parkSummary = label(parkScroller, UDim2.new(1, -10, 0, 0), 16)
	parkSummary.LayoutOrder = 0
	parkSummary.AutomaticSize = Enum.AutomaticSize.Y
	parkSummary.TextWrapped = true
	local parkLegend = label(parkScroller, UDim2.new(1, -10, 0, 0), 14)
	parkLegend.LayoutOrder = 1
	parkLegend.AutomaticSize = Enum.AutomaticSize.Y
	parkLegend.TextWrapped = true
	parkLegend.TextColor3 = MUTED
	parkLegend.RichText = true
	local tileBox = Instance.new("Frame")
	tileBox.LayoutOrder = 2
	tileBox.Size = UDim2.new(1, -10, 0, 0)
	tileBox.AutomaticSize = Enum.AutomaticSize.Y
	tileBox.BackgroundTransparency = 1
	tileBox.Parent = parkScroller
	local tileGrid = Instance.new("UIGridLayout")
	tileGrid.CellSize = UDim2.fromOffset(22, 22)
	tileGrid.CellPadding = UDim2.fromOffset(5, 5)
	tileGrid.SortOrder = Enum.SortOrder.LayoutOrder
	tileGrid.Parent = tileBox
	local tiles: { Frame } = {}
	local STATE_COLORS: { [string]: Color3 } = {
		o = Color3.fromRGB(80, 200, 120), w = Color3.fromRGB(255, 180, 60), d = Color3.fromRGB(230, 60, 60),
		r = Color3.fromRGB(80, 160, 255), q = Color3.fromRGB(150, 170, 200),
	}
	local function hex(c: Color3): string
		return c:ToHex()
	end
	parkLegend.Text = ("<font color='#%s'>■</font> OK   <font color='#%s'>■</font> Worn   <font color='#%s'>■</font> Broken   "
		.. "<font color='#%s'>■</font> Repairing   <font color='#%s'>■</font> Waiting   faded = only here, not on site"):format(
		hex(STATE_COLORS.o), hex(STATE_COLORS.w), hex(STATE_COLORS.d), hex(STATE_COLORS.r), hex(STATE_COLORS.q))
	-- M12: Server-Ziel, Reisen (Heim, Lounge) und fremde Parks mit Visit/Like (SocialService).
	local goalLabel = label(parkScroller, UDim2.new(1, -10, 0, 0), 15)
	goalLabel.LayoutOrder = 3
	goalLabel.AutomaticSize = Enum.AutomaticSize.Y
	goalLabel.TextWrapped = true
	local function socialRow(order: number): Frame
		local r = Instance.new("Frame")
		r.LayoutOrder = order
		r.Size = UDim2.new(1, -10, 0, TOUCH)
		r.BackgroundTransparency = 1
		r.Parent = parkScroller
		local l = Instance.new("UIListLayout")
		l.FillDirection = Enum.FillDirection.Horizontal
		l.VerticalAlignment = Enum.VerticalAlignment.Center
		l.Padding = UDim.new(0, 6)
		l.SortOrder = Enum.SortOrder.LayoutOrder
		l.Parent = r
		return r
	end
	local travel = socialRow(4)
	button(travel, 110, function() Remotes.event("Visit"):FireServer(0) end).Text = "My park"
	button(travel, 110, function() Remotes.event("Visit"):FireServer(-1) end).Text = "AFK lounge"
	local visitRows: { [Player]: { frame: Frame, info: TextLabel } } = {}
	local function renderSocial()
		local progress, target = tonumber(workspace:GetAttribute("GoalProgress")) or 0, tonumber(workspace:GetAttribute("GoalTarget")) or 0
		local left = tonumber(workspace:GetAttribute("GoalLeft")) or 0
		local clock = ("%d:%02d"):format(left // 60, left % 60)
		goalLabel.Text = if target <= 0 then "Server goal starts soon."
			elseif workspace:GetAttribute("GoalDone") == true then ("Server goal reached! New goal in %s."):format(clock)
			else ("Server goal: earn %s / %s cr together · %s left · everyone gets a bonus"):format(fmt(progress), fmt(target), clock)
		local order = 10
		for _, other in Players:GetPlayers() do
			local plotIndex = tonumber(other:GetAttribute("PlotIndex")) or -1
			local entry = visitRows[other]
			if other == player or plotIndex < 1 then
				if entry then
					entry.frame:Destroy()
					visitRows[other] = nil
				end
				continue
			end
			if not entry then
				local r = socialRow(order)
				local info = label(r, UDim2.new(1, -232, 1, 0), 14)
				info.LayoutOrder = 0
				info.TextTruncate = Enum.TextTruncate.AtEnd
				local userId = other.UserId
				local visit = button(r, 108, function() Remotes.event("Visit"):FireServer(userId) end)
				visit.Text, visit.LayoutOrder = "Visit", 1
				local like = button(r, 108, function() Remotes.event("Like"):FireServer(userId) end)
				like.Text, like.LayoutOrder = "♥ Like", 2
				entry = { frame = r, info = info }
				visitRows[other] = entry
			end
			local e = entry :: { frame: Frame, info: TextLabel }
			e.frame.LayoutOrder = order
			order += 1
			e.info.Text = ("%s · %d turbines · ♥ %d"):format(other.DisplayName, tonumber(other:GetAttribute("Turbines")) or 0,
				tonumber(other:GetAttribute("Likes")) or 0)
		end
		for other, entry in visitRows do
			if other.Parent == nil then
				entry.frame:Destroy()
				visitRows[other] = nil
			end
		end
	end
	local function renderPark()
		local raw = player:GetAttribute("TurbineStates")
		local codes = if type(raw) == "string" then raw else ""
		local n = #codes
		local counts: { [string]: number } = { o = 0, w = 0, d = 0, r = 0, q = 0 }
		for i = 1, n do
			local c = string.sub(codes, i, i)
			counts[c] = (counts[c] or 0) + 1
			local tile = tiles[i]
			if not tile then
				local f = Instance.new("Frame")
				f.LayoutOrder = i
				f.BorderSizePixel = 0
				f.Parent = tileBox
				corner(f, 5)
				tiles[i] = f
				tile = f
			end
			tile.Visible = true
			tile.BackgroundColor3 = STATE_COLORS[c] or MUTED
			-- Turbinen über der Render-Grenze: nur hier, als Rahmen statt Fläche
			tile.BackgroundTransparency = if i > WindConfig.RENDER_CAP then 0.55 else 0
		end
		for i = n + 1, #tiles do
			tiles[i].Visible = false
		end
		parkSummary.Text = ("%d turbines · %d OK · %d worn · %d broken · %d in repair"):format(n, counts.o, counts.w, counts.d,
			counts.r + counts.q)
			.. (if n > WindConfig.RENDER_CAP then ("\n%d shown on site, %d more run here (faded)."):format(WindConfig.RENDER_CAP,
				n - WindConfig.RENDER_CAP) else "")
		renderSocial()
	end

	local panels = { upgradesPanel, questPanel, managerPanel, companyPanel, parkPanel }
	-- Panel umschalten, die anderen schließen. Mit Gamepad den ersten aktiven Knopf im Panel wählen.
	local function showPanel(p: Frame?)
		local open = p ~= nil and not p.Visible
		for _, q in panels do
			q.Visible = open and q == p
		end
		local sel = GuiService.SelectedObject
		if p and open then
			render() -- M10: Panel einmal beim Öffnen rendern (geschlossene Panels werden nicht gerendert)
		end
		if p and open and string.match(UserInputService:GetLastInputType().Name, "^Gamepad%d") then
			local best: GuiObject?, fallback: GuiObject? = nil, nil
			for _, d in p:GetDescendants() do
				local parent = d.Parent
				local scr = d:FindFirstAncestorOfClass("ScrollingFrame") -- Company: Listen versteckter Tabs überspringen
				if d:IsA("TextButton") and parent and parent:IsA("GuiObject") and parent.Visible and parent.Name ~= "TabBar"
					and (scr == nil or scr.Visible) then
					local y = d.AbsolutePosition.Y
					if fallback == nil or y < fallback.AbsolutePosition.Y then
						fallback = d
					end
					if d:GetAttribute("Active") == true and (best == nil or y < best.AbsolutePosition.Y) then
						best = d
					end
				end
			end
			GuiService.SelectedObject = best or fallback
		elseif sel then
			-- Auswahl lag in einem jetzt geschlossenen Panel (Umschalter/Kaufleiste bleiben gewählt)
			for _, q in panels do
				if not q.Visible and sel:IsDescendantOf(q) then
					GuiService.SelectedObject = nil
				end
			end
		end
	end

	-- Umschalter unten im Kennzahlen-Panel als 2×2: Aufgaben (mit Zähler), Manager, Company, Park-Übersicht
	local TOGGLE_H = 46
	local toggleRow = Instance.new("Frame")
	toggleRow.Size = UDim2.new(1, 0, 0, 2 * TOGGLE_H + GAP)
	toggleRow.BackgroundTransparency = 1
	toggleRow.LayoutOrder = 10
	toggleRow.Parent = stats
	local toggles: { TextButton } = {}
	local toggleTargets: { { text: string, target: Frame } } = {
		{ text = "Tasks", target = questPanel },
		{ text = "Managers", target = managerPanel },
		{ text = "Company", target = companyPanel },
		{ text = "Park", target = parkPanel },
	}
	for i, entry in toggleTargets do
		local t = button(toggleRow, 0, function()
			showPanel(entry.target)
		end)
		local col, row = (i - 1) % 2, (i - 1) // 2
		t.Size = UDim2.new(0.5, -GAP / 2, 0, TOGGLE_H)
		t.AnchorPoint = Vector2.new(col, 0)
		t.Position = UDim2.new(col, 0, 0, row * (TOGGLE_H + GAP))
		t.Text = entry.text
		secondary(t)
		-- Ein Drittel von 220 px: Schrift schrumpft bei Bedarf, bleibt aber lesbar
		t.TextScaled = true
		local limit = Instance.new("UITextSizeConstraint")
		limit.MaxTextSize = 18
		limit.MinTextSize = 12
		limit.Parent = t
		local pad = Instance.new("UIPadding")
		pad.PaddingLeft, pad.PaddingRight = UDim.new(0, 4), UDim.new(0, 4)
		pad.Parent = t
		local hover = t:FindFirstChildOfClass("Frame") :: Frame -- Hover-Schleier trotz Innenabstand über die ganze Fläche
		hover.Size, hover.Position = UDim2.new(1, 8, 1, 0), UDim2.fromOffset(-4, 0)
		toggles[i] = t
	end
	local questToggle = toggles[1]
	local badge = newBadge(questToggle)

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
		showPanel(upgradesPanel)
	end)
	-- Upgrade-Markt in der Stadt (TownBuilder): Prompts mit OpenPanel = "upgrades" öffnen das Panel auf dem Tab OpenTab.
	HudController.openUpgrades = function(tab: string?)
		if tab and tabButtons[tab] then
			currentTab = tab
		end
		if upgradesPanel.Visible then
			render()
		else
			showPanel(upgradesPanel)
		end
	end
	ProximityPromptService.PromptTriggered:Connect(function(prompt: ProximityPrompt, who: Player)
		local tab = prompt:GetAttribute("OpenTab")
		if who == player and prompt:GetAttribute("OpenPanel") == "upgrades" then
			HudController.openUpgrades(if type(tab) == "string" then tab else nil)
		end
	end)
	upgrades.Text = "Upgrades"
	secondary(upgrades)
	-- Audit 2026-12-11: pulsierender Goldrahmen um den Knopf, den Tutorial/nächstes Ziel nennt (Trend: Spieler zeigen, nicht erklären)
	local guide = Instance.new("Frame")
	guide.Name = "Guide"
	guide.BackgroundTransparency = 1
	guide.AnchorPoint = Vector2.new(0.5, 0.5)
	guide.Position = UDim2.fromScale(0.5, 0.5)
	guide.Size = UDim2.new(1, 10, 1, 10)
	guide.ZIndex = 10
	guide.Active = false
	local guideCorner = Instance.new("UICorner")
	guideCorner.CornerRadius = UDim.new(0, 14)
	guideCorner.Parent = guide
	local guideStroke = Instance.new("UIStroke")
	guideStroke.Color = Color3.fromRGB(255, 215, 60)
	guideStroke.Thickness = 4
	guideStroke.Parent = guide
	task.spawn(function()
		while true do
			if guide.Parent then
				guideStroke.Transparency = 0.5 - 0.5 * math.sin(os.clock() * 6)
			end
			task.wait(1 / 30)
		end
	end)
	upgradeRole(repair)
	local upBadge = newBadge(upgrades)
	for i, b in { buyOne, buyTen, repair, upgrades } do
		b.LayoutOrder = i
	end

	local function layout()
		local width, height = gui.AbsoluteSize.X, gui.AbsoluteSize.Y
		local compact = UserInputService.TouchEnabled or width < 600
		statsToggle.Visible = compact
		-- bis der Spieler selbst umschaltet, folgt die Karte der Bildschirmgröße (sie steht beim Start oft noch nicht fest)
		if not statsAuto and width > 0 then
			local open = width >= 600 and height >= 480 -- Handy quer (≈ 340 px hoch): Karte eingeklappt
			if open ~= statsOpen then
				statsOpen = open
				applyDetails()
			end
		end
		local cell = if compact then Vector2.new(100, TOUCH_COMPACT) else Vector2.new(120, TOUCH)
		local cols = if compact then 2 else 4
		local rows = 4 / cols
		grid.CellSize = UDim2.fromOffset(cell.X, cell.Y)
		local barW, barH = cols * cell.X + (cols - 1) * 8, rows * cell.Y + (rows - 1) * 8
		barFrame.Size = UDim2.fromOffset(barW, barH)
		-- Unter 600 px würde der Hinweis oben Mitte das Kennzahlen-Panel verdecken: darunter setzen
		local hintTop = if width < 600 then 12 + stats.AbsoluteSize.Y + 8 else 12
		local toastBottom = hintTop + 48 + 56 + 8 -- unter Hinweis und (zweizeiliger) Meldung bleibt das Panel
		-- Das Panel liegt nie über der Kaufleiste: breit darüber, hochkant über der 2×2-Leiste, quer links daneben
		local panelW, room
		if compact then
			barFrame.AnchorPoint = Vector2.new(1, 1)
			barFrame.Position = UDim2.new(1, -8, 1, -JUMP_CLEARANCE)
			if height > width then
				upgradesPanel.AnchorPoint = Vector2.new(0.5, 1)
				upgradesPanel.Position = UDim2.new(0.5, 0, 1, -(JUMP_CLEARANCE + barH + 8))
				-- hochkant höchstens gut die halbe Höhe, damit der Park sichtbar bleibt
				local bottomY = height - JUMP_CLEARANCE - barH - 8
				panelW, room = math.min(420, width - 16), math.min(bottomY - toastBottom, height * 0.5)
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
			panelW, room = math.min(420, width - 16), height - TOUCH - 28 - toastBottom
		end
		upgradesPanel.Size = UDim2.fromOffset(panelW, math.max(TOUCH + 16, math.min(rowCount * (TOUCH + 8) + 52, room)))
		-- Hinweis und Meldung: kompakt (Handy quer) zwischen Kennzahlen-Karte und Kaufleiste, sonst Mitte.
		-- Ist die Lücke zu schmal, unter die Karte und links der Kaufleiste.
		local hintX, hintW = width / 2, math.min(460, width - 16)
		if compact and height <= width then
			local gapL, gapR = 12 + stats.AbsoluteSize.X + 8, width - barW - 16
			if gapR - gapL >= 200 then
				hintX, hintW = (gapL + gapR) / 2, math.min(460, gapR - gapL - 8)
			else
				hintTop = 12 + stats.AbsoluteSize.Y + 8
				hintX, hintW = (8 + gapR) / 2, math.min(460, gapR - 16)
			end
		end
		hint.Size = UDim2.fromOffset(hintW, 40)
		hint.Position = UDim2.new(0, hintX, 0, hintTop)
		toast.Size = UDim2.fromOffset(math.min(360, hintW), 32)
		toast.Position = UDim2.new(0, hintX, 0, hintTop + 48)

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
		-- Company füllt die ganze verfügbare Höhe und scrollt
		-- M8: im Dezember eine Zeile mehr für den Adventskalender
		local adventH = if player:GetAttribute("AdventOn") == true then TOUCH + 8 else 0
		for p, h in { [questPanel] = questH + adventH + 52,[managerPanel] = managerH, [companyPanel] = math.huge, [parkPanel] = math.huge } do
			p.AnchorPoint = Vector2.new(0, 0)
			p.Position = UDim2.fromOffset(x, top)
			p.Size = UDim2.fromOffset(panelW2, math.max(TOUCH + 16, math.min(h, bottom - top)))
		end
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout)
	player:GetAttributeChangedSignal("AdventOn"):Connect(layout)
	stats:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout) -- Wetter-/Schiffszeile ändern die Höhe
	layout()

	-- Forschungs-Restzeit: Server-Wert gewinnt, dazwischen zählt der Client herunter
	local lastTechRaw: unknown, techAt = nil, os.clock()
	local function showRow(b: TextButton, visible: boolean)
		(b.Parent :: Frame).Visible = visible
	end
	local loadedAt: number? = nil -- M10: Grace-Phase gegen das Laden bestehender Erfolge (Favorit-Aufforderung)
	local achBase = 0
	local favAsked = false

	function render()
		local loaded = player:GetAttribute("DataLoaded") == true
		local cash = num("Money")
		local turbines = num("Turbines")
		local parkWind, globalWind = player:GetAttribute("ParkWind"), Workspace:GetAttribute("Wind")
		local w = if type(parkWind) == "number" then parkWind elseif type(globalWind) == "number" then globalWind else 0
		money.Text = fmt(cash) .. " cr"
		local perSecond = num("Income")
		local gridMw = num("GridMw")
		local away = num("AwayIncome")
		local function rate(n: number): string
			return if n < 100 then ("%.1f"):format(n) else fmt(n)
		end
		income.Text = ("+%s cr/s"):format(rate(perSecond))
			.. (if away > 0 then (" · other sites +%s"):format(rate(away)) else "")
			.. (if player:GetAttribute("GridFull") == true then "  Grid limit" else "") -- Server vergleicht MW, nicht cr
		guest.Visible = player:GetAttribute("GuestMode") == true
		wind.Text = ("Wind %.1f m/s"):format(w)
		bar.Size = UDim2.fromScale(math.clamp(w / WindConfig.WIND_MAX, 0, 1), 1)
		local broken = num("Broken")
		local maxTurbines = player:GetAttribute("MaxTurbines")
		count.Text = ("Turbines %d/%d"):format(turbines, if type(maxTurbines) == "number" then maxTurbines else WindConfig.MAX_TURBINES)
			.. (if broken > 0 then ("  ·  %d broken"):format(broken) else "")

		local hourAttr, priceAttr = Workspace:GetAttribute("Hour"), Workspace:GetAttribute("Price")
		local hour = if type(hourAttr) == "number" then hourAttr % 24 else 0
		local sitePrice = player:GetAttribute("SitePrice") -- M7: Strompreis-Faktor des Standorts
		local siteMul = if type(sitePrice) == "number" then sitePrice else 1
		local price = (if type(priceAttr) == "number" then priceAttr else priceAt(hour)) * siteMul
		local trend = priceAt(hour + 1) - priceAt(hour)
		local minute = math.floor(hour % 1 * 60 + 0.5)
		clock.Text = ("%02d:%02d · Price ×%.2f %s"):format(math.floor(hour) + minute // 60, minute % 60, price,
			if trend > 0.02 then "↑" elseif trend < -0.02 then "↓" else "→")

		-- M7: Wetter des eigenen Standorts (Spieler-Attribute), bis zum ersten Takt das des Servers
		local function weatherAttr(name: string): any
			local own = player:GetAttribute(name)
			return if own ~= nil then own else Workspace:GetAttribute(name)
		end
		local event, forecast = weatherAttr("Event"), weatherAttr("Forecast")
		local eventLeft = math.ceil(tonumber(weatherAttr("EventLeft")) or 0)
		local forecastIn = math.ceil(tonumber(weatherAttr("ForecastIn")) or 0)
		weather.TextColor3 = TEXT
		if player:GetAttribute("Sheltered") == true then
			weather.Text = ("Weather events start at %d turbines"):format(WindConfig.EVENTS_MIN_TURBINES)
			weather.TextColor3 = MUTED
		elseif event == "storm" then
			weather.Text = ("Storm! %d s – turbines stop above %d m/s"):format(eventLeft,
				math.floor(tonumber(player:GetAttribute("CutOut")) or WindConfig.CUT_OUT)) -- Taiwan: 30,01 → 30
			weather.TextColor3 = DANGER
		elseif event == "calm" then
			weather.Text = ("Calm – %d s"):format(eventLeft)
			weather.TextColor3 = INFO
		elseif forecast == "storm" or forecast == "calm" then
			weather.Text = ("Forecast: %s in %d s"):format(if forecast == "storm" then "Storm" else "Calm", forecastIn)
			weather.TextColor3 = GOLD
		else
			weather.Text = ""
		end
		weather.Visible = weather.Text ~= ""

		local shipCount, jobs, queued, left = num("Ships"), num("Jobs"), num("Queued"), num("RepairLeft")
		local land = player:GetAttribute("Land") == true -- M7: an Land Servicewagen statt Schiffen
		local shipWord = if land then "Crews" else "Ships"
		if player:GetAttribute("Stalled") == true then
			ships.Text = if land then "Crews wait out the storm" else "Ships in port (storm)"
		elseif jobs + queued > 0 then
			ships.Text = ("%s %d/%d busy"):format(shipWord, jobs, shipCount)
				.. (if queued > 0 then (" · %d waiting"):format(queued) else "")
				.. (if left > 0 then (" · next %d s"):format(math.ceil(left)) else "")
		else
			ships.Text = ""
		end
		applyDetails()

		local upOpen, questOpen, mgrOpen = upgradesPanel.Visible, questPanel.Visible, managerPanel.Visible

		-- Preise rechnet der Server (Forschung/Perks); fehlt ein Attribut, gilt es als nicht kaufbar statt gratis
		local function attrCost(name: string): number
			local v = player:GetAttribute(name)
			return if type(v) == "number" then v else -1
		end
		local cost1, cost10 = attrCost("BuyCost1"), attrCost("BuyCost10")
		buyOne.Text = if cost1 >= 0 then "Buy\n" .. fmt(cost1) else "Park full"
		setEnabled(buyOne, loaded and cost1 >= 0 and cash >= cost1)
		buyTen.Text = if cost10 >= 0 then ("Buy x%d\n%s"):format(math.floor(num("BuyCount10")), fmt(cost10)) else "Park full"
		setEnabled(buyTen, loaded and cost10 >= 0 and cash >= cost10)

		-- Reparieren geht auch bei belegten Schiffen (Auftrag wartet); den Fortschritt zeigt die Schiffszeile
		local repairCost = num("RepairCost")
		repair.Text = if repairCost < 0 then "Repair\nAll good" else "Repair\n" .. fmt(repairCost)
		setEnabled(repair, loaded and repairCost >= 0 and cash >= repairCost)

		local gen = num("Gen")
		local levels: { [string]: number } = { rotor = num("Rotor"), gen = gen, tower = num("Tower"), cable = num("Cable") }
		local effect: { [string]: string } = {
			rotor = ("full power at %g m/s"):format(WindConfig.ROTOR_RATED[levels.rotor + 1] or 0),
			gen = ("%s MW per turbine"):format(dec1(num("MwPer"))),
			tower = ("+%d%% wind at the hub"):format(levels.tower * WindConfig.TOWER_WIND_PER_LVL * 100),
			cable = ("park sells up to %s MW"):format(dec1(gridMw)),
		}
		-- M7: Preise vom Server (Standort-Baukosten); fehlt einer, gilt er als nicht kaufbar statt gratis
		local prices = readJson("Prices")
		local function priceOf(kind: string): number?
			local p = tonumber(prices[kind])
			return if p and p >= 0 then p else nil
		end
		-- Audit 2026-12-11: Upkeep/Market (Fachbegriffe) erst ab EVENTS_MIN_TURBINES, wie Stürme; Anfänger sehen nur Build
		local early = turbines < WindConfig.EVENTS_MIN_TURBINES and num("Prestige") == 0
		if early then
			currentTab = "build"
		end
		local affordable = 0 -- Zähler am Upgrades-Knopf: was man sich jetzt leisten kann
		local tabAfford: { [string]: number } = { build = 0, upkeep = 0, market = 0 }
		for _, entry in UPGRADES do
			local row = upgradeRows[entry.kind]
			local cost = priceOf(entry.kind)
			local ok = loaded and cost ~= nil and cash >= cost
			affordable += if ok then 1 else 0
			tabAfford.build += if ok then 1 else 0
			if upOpen then
				row.info.Text = ("%s  Lv %d\n%s"):format(entry.name, levels[entry.kind], effect[entry.kind])
				row.buy.Text = if cost then fmt(cost) else "MAX"
				setEnabled(row.buy, ok)
				showRow(row.buy, currentTab == "build")
			end
		end

		-- M6: weitere Ausbauten (Stufen im Attribut Levels als JSON)
		local extraLevels = readJson("Levels")
		for _, x in WindConfig.EXTRAS do
			local row = extraRows[x.kind]
			local cost = priceOf(x.kind)
			local ok = loaded and cost ~= nil and cash >= cost
			local frame = row.buy.Parent :: Frame
			local offered = tonumber(prices[x.kind]) ~= -2 -- an diesem Standort nicht angeboten
			local tab = rowTab[frame]
			if ok and offered and not (early and tab ~= "build") then
				affordable += 1
				tabAfford[tab] += 1
			end
			if upOpen then
				local lvl = math.floor(tonumber(extraLevels[x.kind]) or 0)
				local extraText = if x.kind == "pv"
					then ("%s MW at noon · now %s MW"):format(dec1(WindConfig.PV_MW[lvl + 1] or 0), dec1(num("SolarMw")))
					elseif x.kind == "bat" then ("%d/%d MWh stored"):format(math.floor(num("BatSoc")), math.floor(num("BatMax")))
					elseif x.kind == "ely" then ("%s MW · surplus becomes hydrogen"):format(dec1(WindConfig.ELY_MW[lvl + 1] or 0))
					elseif x.kind == "area" then ("room for %d turbines"):format(math.min(WindConfig.MAX_TURBINES,
						WindConfig.AREA_MAX[lvl + 1] or WindConfig.MAX_TURBINES))
					else x.desc
				row.info.Text = ("%s  Lv %d\n%s"):format(x.name, lvl, extraText)
				row.buy.Text = if cost then fmt(cost) else "MAX"
				setEnabled(row.buy, ok)
				frame.Visible = offered and currentTab == tab
			end
		end
		upBadge.Text = tostring(affordable)
		upBadge.Visible = affordable > 0

		if upOpen then
			for _, t in TABS do
				local b = tabButtons[t.id]
				b.Visible = not early or t.id == "build"
				if t.id == currentTab then
					b.BackgroundColor3 = BUTTON
				else
					secondary(b)
				end
				tabBadges[t.id].Text = tostring(tabAfford[t.id])
				tabBadges[t.id].Visible = tabAfford[t.id] > 0
			end

			-- Fehlt ShipCost (noch nicht gesetzt), gilt es als Maximum statt als Gratis-Kauf
			local shipCostAttr = player:GetAttribute("ShipCost")
			local shipCost = if type(shipCostAttr) == "number" then shipCostAttr else -1
			shipInfo.Text = ("%s  %d/%d\nrepair turbines in parallel"):format(if land then "Service crews" else "Ships",
				shipCount, WindConfig.MAX_SHIPS)
			shipBuy.Text = if shipCost < 0 then "MAX" else (if land then "Buy crew\n" else "Buy ship\n") .. fmt(shipCost)
			setEnabled(shipBuy, loaded and shipCost >= 0 and cash >= shipCost)
			showRow(shipBuy, currentTab == "build")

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
			showRow(contractBuy, currentTab == "upkeep")

			-- M6: Versicherung
			local insured = player:GetAttribute("Insurance") == true
			local insWait = num("InsWait")
			insInfo.Text = ("Insurance: %s\n%s cr/s · breakdowns cost %d%%"):format(
				if not insured then "OFF" elseif insWait > 0 then ("starts in %d s"):format(insWait) else "ON",
				dec1(num("InsPremium")), math.floor(WindConfig.INS_PAY * 100 + 0.5))
			insBtn.Text = if insured then "Cancel" else "Insure"
			setEnabled(insBtn, loaded)
			showRow(insBtn, currentTab == "upkeep")

			-- M6: Stromlieferverträge (Attribut Ppa als JSON); fehlt es, sind die Knöpfe gesperrt
			local ppa = readJson("Ppa")
			local cur = if type(ppa.cur) == "table" then ppa.cur else nil
			local offers = if type(ppa.offers) == "table" then ppa.offers else {}
			ppaStatus.Text = if cur
				then ("Power contract: %s at ×%.2f · %d min left"):format(tostring(cur.name),
					tonumber(cur.f) or 0, math.ceil((tonumber(cur.left) or 0) / 60))
				else ("Power contracts: fixed price instead of the day price · new offers in %d min")
					:format(math.ceil((tonumber(ppa.renew) or 0) / 60))
			ppaStatus.Visible = currentTab == "market"
			for i, row in ppaRows do
				local o = offers[i]
				local fee = if type(o) == "table" then tonumber(o.fee) else nil
				ppaSeen[i] = if type(o) == "table" then tonumber(o.f) else nil
				row.info.Text = if type(o) == "table"
					then ("%s ×%.2f\n%d min · fee %s cr"):format(tostring(o.name), tonumber(o.f) or 0,
						math.floor(tonumber(o.mins) or 0), fmt(fee or 0))
					else "—"
				row.buy.Text = "Sign"
				setEnabled(row.buy, loaded and cur == nil and fee ~= nil and cash >= fee)
				showRow(row.buy, currentTab == "market")
			end

			-- M7: Wasserstoff
			local h2 = num("H2")
			local h2Price = tonumber(Workspace:GetAttribute("H2Price")) or WindConfig.H2_PRICE.mid
			h2Info.Text = ("Hydrogen %s kg\n%.2f cr/kg · electrolyzer %s MW"):format(fmt(h2), h2Price, dec1(num("ElyMw")))
			h2Btn.Text = if h2 >= 1 then "Sell\n" .. fmt(h2 * h2Price * (1 + num("Bonus") / 100)) else "Sell"
			setEnabled(h2Btn, loaded and h2 >= 1)
			showRow(h2Btn, currentTab == "market")
		end

		local prestige = math.floor(num("Prestige"))
		streak.Text = ("Day streak: %d · Achievements %d/%d · Repowered ×%d · Income +%d%%"):format(
			math.floor(num("Streak")), math.floor(num("Achievements")), math.floor(num("AchTotal")), prestige,
			math.floor(num("Bonus")))

		local quests = readQuests()
		local ready = 0
		local taskReady = 0 -- abholbare Aufgaben (ohne Adventstür) für den Hinweis
		for i, row in questRows do
			local q = quests[i]
			claimable[i] = false
			if q then
				claimable[i] = loaded and q.prog >= q.need and not q.claimed
				if claimable[i] then
					ready += 1
					taskReady += 1
				end
			end
			if questOpen then
				row.row.Visible = q ~= nil
				if q then
					local progress = if q.kind == "earn" then ("%s/%s cr"):format(fmt(q.prog), fmt(q.need))
						else ("%d/%d"):format(math.floor(q.prog), math.floor(q.need))
					row.info.Text = ("%s\n%s · reward %s cr"):format(questText(q), progress, fmt(q.reward))
					row.claim.Text = if q.claimed then "Done ✓" else "Collect"
					setEnabled(row.claim, claimable[i])
				end
			end
		end
		local doors = math.floor(num("AdventReady"))
		local adventOn = player:GetAttribute("AdventOn") == true
		if adventOn and doors > 0 then
			ready += 1
		end
		if questOpen then
			adventRow.Visible = adventOn
			adventInfo.Text = ("Advent calendar: %d/24 doors open%s"):format(math.floor(num("AdventOpen")),
				if doors > 1 then (" · %d waiting"):format(doors) else "")
			adventBtn.Text = if doors > 0 then "Open door" else "Tomorrow"
			setEnabled(adventBtn, loaded and doors > 0)
			noQuests.Visible = #quests == 0 and not adventOn
			-- M10: Rückkehr-Zeile (UTC-Mitternacht = Reset der Tagesaufgaben)
			local untilReset = 86400 - os.time() % 86400
			dailyInfo.Text = ("Day %d streak · tasks reset in %dh %02dm · park stores up to %g h offline"):format(
				math.floor(num("Streak")), untilReset // 3600, untilReset % 3600 // 60, WindConfig.OFFLINE_MAX_S / 3600)
		end
		badge.Text = tostring(ready)
		badge.Visible = ready > 0

		-- M10: Hinweis: Tutorial, danach ein berechnetes nächstes Ziel; sonst aus
		local step = num("Tutorial")
		local nextGoal = ""
		if not loaded then
			hint.Text = "Loading your wind park..."
		elseif HINTS[step] then
			hint.Text = HINTS[step]
		else
			local missing = WindConfig.EVENTS_MIN_TURBINES - turbines
			local function canHire(stateName: string, costName: string): boolean
				local c = player:GetAttribute(costName)
				return num(stateName) == 0 and type(c) == "number" and cash >= c
			end
			if broken > 0 then
				nextGoal = "Next: press Repair"
			elseif affordable > 0 then
				nextGoal = ("Next: open Upgrades (%d affordable)"):format(affordable)
			elseif missing > 0 and (type(maxTurbines) ~= "number" or maxTurbines >= WindConfig.EVENTS_MIN_TURBINES) then
				nextGoal = ("Next: build %d more turbine%s (storms start at %d)"):format(missing, if missing == 1 then "" else "s",
					WindConfig.EVENTS_MIN_TURBINES)
			elseif canHire("MgrBuild", "MgrBuildCost") or canHire("MgrRepair", "MgrRepairCost") then
				nextGoal = "Next: open Managers and hire one"
			elseif taskReady > 0 then
				nextGoal = "Next: collect your task reward"
			end
			hint.Text = nextGoal
		end
		hint.TextSize = if nextGoal ~= "" then 16 else 18
		hint.Visible = hint.Text ~= ""
		local guideTarget: GuiObject? = nil
		if loaded and step == 0 then
			guideTarget = buyOne
		elseif loaded and (step == 1 or (not HINTS[step] and broken > 0)) then
			guideTarget = repair
		elseif loaded and (step == 2 or (not HINTS[step] and affordable > 0)) then
			guideTarget = upgrades
		end
		guide.Parent = guideTarget

		-- M10: erste Erfolgsmeldung der Sitzung -> einmal Favorit-Aufforderung; 5 s Grace nach dem Laden
		if loaded then
			local now = os.clock()
			loadedAt = loadedAt or now
			local ach = math.floor(num("Achievements"))
			if now - (loadedAt :: number) < 5 then
				achBase = ach
			else
				if not favAsked and achBase == 0 and ach >= 1 and game.PlaceId ~= 0 then
					favAsked = true
					pcall(function()
						AvatarEditorService:PromptSetFavorite(game.PlaceId, Enum.AvatarItemType.Asset, true)
					end)
				end
				achBase = ach
			end
		end

		if mgrOpen then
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
				else "Savings mode: off — managers spend freely"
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

		-- Forschungs-Zeitbasis immer mitführen, auch bei geschlossenem Company-Panel
		local techRaw = player:GetAttribute("Tech")
		if techRaw ~= lastTechRaw then
			lastTechRaw, techAt = techRaw, os.clock()
		end
		if parkPanel.Visible then
			renderPark()
		end
		if not companyPanel.Visible then
			return
		end

		-- M5: Company-Panel (Audit: Tabs)
		for id, s in companyLists do
			s.Visible = id == companyTab
			local b = companyTabButtons[id]
			if id == companyTab then
				b.BackgroundColor3 = BUTTON
			else
				secondary(b)
			end
		end
		local gain = math.floor(num("RepowerGain"))
		repowerInfo.Text = if gain > 0
			then "Repowering resets all parks, money, upgrades and managers. You keep research, achievements, perks, know-how and unlocked sites."
			else ("Repowering unlocks at %s cr earned this run (now %s). Each point gives +%d%% income forever and +1 know-how.")
				:format(fmt(WindConfig.PRESTIGE_MIN), fmt(num("Earned")), math.floor(WindConfig.PRESTIGE_BONUS * 100 + 0.5))
		local armed = gain > 0 and os.clock() < repowerArmedUntil
		repowerBtn.Text = if armed then ("Tap again\n(+%d)"):format(gain)
			elseif gain > 0 then ("Repower\n+%d"):format(gain)
			else "Repower"
		setEnabled(repowerBtn, loaded and gain > 0)

		-- M7: Reihe für den nächsten Standort; ist eine Reihe voll, schaltet der Server die andere frei
		local nextSea, nextLand = player:GetAttribute("NextSea"), player:GetAttribute("NextLand")
		local seaSite = if type(nextSea) == "string" then siteById[nextSea] else nil
		local landSite = if type(nextLand) == "string" then siteById[nextLand] else nil
		if repowerLand and landSite == nil then
			repowerLand = false
		elseif not repowerLand and seaSite == nil and landSite ~= nil then
			repowerLand = true
		end
		local nextSite = if repowerLand then landSite else seaSite
		lineRow.Visible = nextSite ~= nil
		lineInfo.Text = if nextSite then ("Next repowering unlocks: %s (%s)"):format(nextSite.name,
			if nextSite.land then "onshore" else "offshore") else ""
		lineBtn.Text = if repowerLand then "Pick offshore" else "Pick onshore"
		setEnabled(lineBtn, loaded and seaSite ~= nil and landSite ~= nil)

		-- M7: Standorte
		local here = siteById[tostring(player:GetAttribute("Site"))] or siteById[WindConfig.HOME_SITE]
		local unlockedList = player:GetAttribute("Sites")
		local unlocked: { [string]: boolean } = {}
		if type(unlockedList) == "string" then
			local ok, ids = pcall(HttpService.JSONDecode, HttpService, unlockedList)
			if ok and type(ids) == "table" then
				for _, id in ids do
					if type(id) == "string" then
						unlocked[id] = true
					end
				end
			end
		end
		siteInfo.Text = ("You are in %s (%s)\nwind %g m/s · power price ×%g · building ×%g · maintenance ×%g%s"):format(
			here.name, here.region, here.wind, here.price, here.build, here.maint,
			if here.land then "\nOnshore: turbines are smaller, quieter at night (22–6 h), land must be leased" else "")
		local specCost = priceOf("spec")
		specInfo.Text = ("%s%s\n%s"):format(here.spec.name, if num("Spec") > 0 then " ✓" else "", here.spec.desc)
		specBtn.Text = if specCost then "Build\n" .. fmt(specCost) else "Built ✓"
		setEnabled(specBtn, loaded and specCost ~= nil and cash >= specCost)
		for i, s in WindConfig.SITES do
			local row = siteRows[i]
			row.info.Text = ("%s%s\n%s"):format(s.name, if s.land then " (onshore)" else "", s.region)
			if s.id == here.id then
				row.btn.Text = "You are here"
			elseif unlocked[s.id] then
				row.btn.Text = "Travel"
			else
				row.btn.Text = "Locked"
			end
			setEnabled(row.btn, loaded and unlocked[s.id] == true and s.id ~= here.id)
		end

		-- M8: Lackierungen (SkinOk: JSON-Liste freigeschalteter IDs; Skin: gewählte, wirksame Lackierung)
		local hasPass = player:GetAttribute("HasPass") == true
		passRow.Visible = num("PassId") > 0 and not hasPass
		passBtn.Text = "Get pass"
		setEnabled(passBtn, loaded)
		local skinOk: { [string]: boolean } = {}
		local okRaw = player:GetAttribute("SkinOk")
		if type(okRaw) == "string" then
			local ok, ids = pcall(HttpService.JSONDecode, HttpService, okRaw)
			if ok and type(ids) == "table" then
				for _, id in ids do
					if type(id) == "string" then
						skinOk[id] = true
					end
				end
			end
		end
		local curSkin = player:GetAttribute("Skin")
		for i, skin in WindConfig.SKINS do
			local row = skinRows[i]
			local passSkin = skin.need == "pass"
			row.row.Visible = not passSkin or num("PassId") > 0 -- ohne angelegten Pass keine Pass-Lackierungen
			row.info.Text = if skinOk[skin.id] or skin.how == "" then skin.name else ("%s\nUnlock: %s"):format(skin.name, skin.how)
			row.btn.Text = if curSkin == skin.id then "In use ✓" elseif skinOk[skin.id] then "Use" else "Locked"
			setEnabled(row.btn, loaded and skinOk[skin.id] == true and curSkin ~= skin.id)
		end

		local tech = readTech()
		local autoOn = player:GetAttribute("Autopilot") == true
		autoRow.Visible = (tech.perks.auto or 0) >= 1
		autoInfo.Text = ("Autopilot: %s – repowers at %d points"):format(if autoOn then "ON" else "OFF",
			math.max(WindConfig.AUTO_MIN_GAIN, math.ceil(prestige * WindConfig.AUTO_RATIO)))
		autoBtn.Text = if autoOn then "Turn off" else "Turn on"
		setEnabled(autoBtn, loaded)

		local labFactor = math.max(0, 1 - labValue * (tech.perks.lab or 0))
		local researchLeft = math.max(0, tech.left - (os.clock() - techAt))
		for i, r in WindConfig.RESEARCH do
			local row = researchRows[i]
			row.info.Text = ("%s\n%s\n%s cr · %s min"):format(r.name, r.desc, fmt(r.cost), dec1(r.min * labFactor))
			local enabled = false
			if tech.done[r.id] then
				row.btn.Text = "Done ✓"
			elseif tech.cur == r.id then
				local s = math.ceil(researchLeft)
				row.btn.Text = ("%d:%02d"):format(s // 60, s % 60)
			elseif r.req and not tech.done[r.req] then
				row.btn.Text = "Needs\n" .. (researchNames[r.req] or r.req)
			elseif tech.cur ~= "" then
				row.btn.Text = "Lab busy"
			else
				row.btn.Text = "Start"
				enabled = loaded and cash >= r.cost
			end
			setEnabled(row.btn, enabled)
		end

		local knowHow = math.floor(num("KnowHow"))
		hqHeader.Text = ("Headquarters · ★ %d know-how"):format(knowHow)
		for i, p in WindConfig.PERKS do
			local row = perkRows[i]
			local lvl, maxLvl = tech.perks[p.id] or 0, #p.cost
			-- Endlos-Perks (grow, 300 Stufen) ohne „/max“
			local levelText = if maxLvl > 10 then ("level %d"):format(lvl) else ("level %d/%d"):format(lvl, maxLvl)
			row.info.Text = ("%s (%s)\n%s"):format(p.name, levelText, p.desc)
			local nextCost = p.cost[lvl + 1]
			local enabled = false
			if nextCost == nil then
				row.btn.Text = "Max"
			elseif p.req and (tech.perks[p.req] or 0) < 1 then
				row.btn.Text = "Needs\n" .. (perkNames[p.req] or p.req)
			else
				row.btn.Text = ("Buy ★%d"):format(nextCost)
				enabled = loaded and knowHow >= nextCost
			end
			setEnabled(row.btn, enabled)
		end
	end

	-- M9: ein Servertakt ändert ~10 Attribute; höchstens ein Render je Frame statt einem je Attribut (Handys)
	local dirty = false
	local function markDirty()
		dirty = true
	end
	player.AttributeChanged:Connect(markDirty)
	Workspace.AttributeChanged:Connect(markDirty) -- Wind, Hour, Price, Event, Forecast …
	RunService.Heartbeat:Connect(function()
		if dirty then
			dirty = false
			render()
		end
	end)
	render()
	-- Forschungs-Countdown und Repower-Bestätigung (6 s) laufen auch ohne Attributänderung weiter
	task.spawn(function()
		while true do
			task.wait(1)
			if companyPanel.Visible or questPanel.Visible then
				render()
			end
		end
	end)

	-- Gamepad: B schließt offene Panels, Y schaltet das Company-Panel um
	UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		local sel = GuiService.SelectedObject
		-- B in der HUD-Auswahl gilt als verarbeitet; trotzdem schließen, sonst nur bei freiem Input
		if gameProcessed and not (sel and sel:IsDescendantOf(gui)) then
			return
		end
		if input.KeyCode == Enum.KeyCode.ButtonB then
			for _, q in panels do
				if q.Visible then
					showPanel(nil)
					GuiService.SelectedObject = nil
					break
				end
			end
		elseif input.KeyCode == Enum.KeyCode.ButtonY then
			showPanel(companyPanel)
		end
	end)

	-- Meldungen nacheinander statt sich gegenseitig zu überschreiben (Willkommen zurück + Tagesbonus beim Beitritt);
	-- Farbe nach Art. Höchstens TOAST_QUEUE warten, bei mehr fällt die älteste wartende weg.
	local TOAST_COLORS = {
		success = SUCCESS,
		info = INFO,
		error = DANGER,
	}
	local TOAST_QUEUE = 4
	local queue: { { text: string, color: Color3 } } = {}
	local showing = false
	local function nextToast()
		local item = table.remove(queue, 1)
		if not item then
			showing = false
			toast.Visible = false
			return
		end
		showing = true
		toast.Text = item.text
		toast.BackgroundColor3 = item.color
		toast.Visible = true
		toastScale.Scale = 0.6
		TweenService:Create(toastScale, BOUNCE, { Scale = 1 }):Play()
		task.delay(math.clamp(#item.text / 18, 2.5, 6), nextToast) -- lange Meldungen länger zeigen (≈ 18 Zeichen/s)
	end
	local function pushToast(message: string, kind: string?)
		if #queue >= TOAST_QUEUE then
			table.remove(queue, 1)
		end
		local color = if kind and TOAST_COLORS[kind] then TOAST_COLORS[kind] else TOAST_COLORS.error
		table.insert(queue, { text = string.sub(message, 1, 160), color = color })
		if not showing then
			nextToast()
		end
	end
	Remotes.event("Notify").OnClientEvent:Connect(function(message: unknown, kind: unknown)
		if type(message) == "string" then
			pushToast(message, if type(kind) == "string" then kind else nil)
		end
	end)

	-- Feinschliff: neu freigeschaltete Lackierung melden (erster Wert nach dem Laden ist nur der Bestand)
	local knownSkins: { [string]: boolean }? = nil
	local function onSkinOk()
		local raw = player:GetAttribute("SkinOk")
		if type(raw) ~= "string" then
			return
		end
		local ok, ids = pcall(HttpService.JSONDecode, HttpService, raw)
		if not ok or type(ids) ~= "table" then
			return
		end
		local seen: { [string]: boolean } = {}
		for _, id in ids do
			if type(id) == "string" then
				seen[id] = true
				if knownSkins and not knownSkins[id] then
					for _, skin in WindConfig.SKINS do
						if skin.id == id then
							pushToast(("New paint unlocked: %s! Try it under Company → Paint."):format(skin.name), "success")
						end
					end
				end
			end
		end
		knownSkins = seen
	end
	player:GetAttributeChangedSignal("SkinOk"):Connect(onSkinOk)
	onSkinOk()
end

return HudController

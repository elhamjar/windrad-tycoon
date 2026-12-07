--!strict
-- HudController: Kapital, Einnahmen/s, Wind mit Balken, Turbinenzahl; Kaufleiste unten (Touch-Ziele ≥ 56 px):
-- Buy, Buy ×10, Repair, Upgrades (Panel mit Rotor/Generator/Turm). Erste-Minute-Hinweis in 3 Schritten.
-- Zeigt nur Server-Attribute an; Preise rechnet es mit denselben Shared-Formeln nach. Safe Insets: CoreUISafeInsets.

local Players = game:GetService("Players")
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

local HINTS = {
	[0] = "1/3  Tap Buy to build another wind turbine.",
	[1] = "2/3  Turbines wear down. When one needs it, tap Repair.",
	[2] = "3/3  Open Upgrades: a bigger rotor, generator or tower earns more.",
}

local UPGRADES: { { kind: TurbineEconomy.UpgradeKind, name: string } } = {
	{ kind = "rotor", name = "Rotor" },
	{ kind = "gen", name = "Generator" },
	{ kind = "tower", name = "Tower" },
}

local player = Players.LocalPlayer

local function num(name: string): number
	local value = player:GetAttribute(name)
	return if type(value) == "number" then value else 0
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

function HudController.start()
	local gui = Instance.new("ScreenGui")
	gui.Name = "Hud"
	gui.ResetOnSpawn = false
	gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	gui.Parent = player:WaitForChild("PlayerGui")

	-- Kennzahlen oben links
	local stats = panel(gui)
	stats.Position = UDim2.fromOffset(12, 12)
	stats.Size = UDim2.fromOffset(240, 132)
	list(stats, false)
	local money = label(stats, UDim2.new(1, 0, 0, 30), 28)
	money.TextColor3 = Color3.fromRGB(255, 215, 90)
	local income = label(stats, UDim2.new(1, 0, 0, 20), 18)
	local wind = label(stats, UDim2.new(1, 0, 0, 20), 18)
	local barBack = Instance.new("Frame")
	barBack.Size = UDim2.new(1, 0, 0, 8)
	barBack.BackgroundColor3 = Color3.fromRGB(50, 58, 90)
	barBack.Parent = stats
	corner(barBack, 4)
	local bar = Instance.new("Frame")
	bar.BackgroundColor3 = Color3.fromRGB(110, 200, 255)
	bar.Parent = barBack
	corner(bar, 4)
	local count = label(stats, UDim2.new(1, 0, 0, 20), 18)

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

	-- Upgrades-Panel über der Kaufleiste
	local upgradesPanel = panel(gui)
	upgradesPanel.AnchorPoint = Vector2.new(0.5, 1)
	upgradesPanel.Position = UDim2.new(0.5, 0, 1, -(TOUCH + 28))
	upgradesPanel.Size = UDim2.fromOffset(420, 3 * TOUCH + 32)
	upgradesPanel.Visible = false
	list(upgradesPanel, false)
	local upgradeRows: { [string]: { info: TextLabel, buy: TextButton } } = {}
	for i, entry in UPGRADES do
		local row = Instance.new("Frame")
		row.LayoutOrder = i
		row.Size = UDim2.new(1, 0, 0, TOUCH)
		row.BackgroundTransparency = 1
		row.Parent = upgradesPanel
		local info = label(row, UDim2.new(1, -150, 1, 0), 18)
		info.TextWrapped = true
		local buy = button(row, 140, function()
			Remotes.event("BuyUpgrade"):FireServer(entry.kind)
		end)
		buy.AnchorPoint = Vector2.new(1, 0)
		buy.Position = UDim2.fromScale(1, 0)
		upgradeRows[entry.kind] = { info = info, buy = buy }
	end

	-- Kaufleiste unten
	local barFrame = Instance.new("Frame")
	barFrame.AnchorPoint = Vector2.new(0.5, 1)
	barFrame.Position = UDim2.new(0.5, 0, 1, -12)
	barFrame.Size = UDim2.new(1, -24, 0, TOUCH)
	barFrame.BackgroundTransparency = 1
	barFrame.Parent = gui
	list(barFrame, true)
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
	end)
	upgrades.Text = "Upgrades"

	local function render()
		local loaded = player:GetAttribute("DataLoaded") == true
		local cash = num("Money")
		local turbines = num("Turbines")
		local windSpeed = Workspace:GetAttribute("Wind")
		local w = if type(windSpeed) == "number" then windSpeed else 0
		money.Text = fmt(cash) .. " cr"
		income.Text = ("+%s cr/s"):format(if num("Income") < 100 then ("%.1f"):format(num("Income")) else fmt(num("Income")))
		wind.Text = ("Wind %.1f m/s"):format(w)
		bar.Size = UDim2.fromScale(math.clamp(w / WindConfig.WIND_MAX, 0, 1), 1)
		local broken = num("Broken")
		count.Text = ("Turbines %d/%d"):format(turbines, WindConfig.MAX_TURBINES)
			.. (if broken > 0 then ("  ·  %d broken"):format(broken) else "")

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

		local left, repairCost = num("RepairLeft"), num("RepairCost")
		repair.Text = if left > 0 then ("Repairing\n%ds"):format(left)
			elseif repairCost < 0 then "Repair\nAll good"
			else "Repair\n" .. fmt(repairCost)
		setEnabled(repair, loaded and left <= 0 and repairCost >= 0 and cash >= repairCost)

		local gen = num("Gen")
		local levels: { [string]: number } = { rotor = num("Rotor"), gen = gen, tower = num("Tower") }
		local effect: { [string]: string } = {
			rotor = ("full power at %g m/s"):format(WindConfig.ROTOR_RATED[levels.rotor + 1] or 0),
			gen = ("%d MW per turbine"):format(TurbineEconomy.ratedMw(gen)),
			tower = ("+%d%% wind at the hub"):format(levels.tower * WindConfig.TOWER_WIND_PER_LVL * 100),
		}
		for _, entry in UPGRADES do
			local row = upgradeRows[entry.kind]
			local cost = TurbineEconomy.upgradeCost(entry.kind, levels[entry.kind])
			row.info.Text = ("%s  Lv %d\n%s"):format(entry.name, levels[entry.kind], effect[entry.kind])
			row.buy.Text = if cost then fmt(cost) else "MAX"
			setEnabled(row.buy, loaded and cost ~= nil and cash >= cost)
		end
	end

	player.AttributeChanged:Connect(render)
	Workspace:GetAttributeChangedSignal("Wind"):Connect(render)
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

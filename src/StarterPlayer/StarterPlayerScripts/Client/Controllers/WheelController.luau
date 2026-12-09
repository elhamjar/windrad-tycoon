--!strict
-- WheelController (M18): Glücksrad. Knopf „SPIN“ neben dem Index (mit Zähler), Panel mit Rad, Chancen in Prozent und
-- Dreh-Knopf. Der Server würfelt (Remote Spin) und meldet den Slot über das Attribut SpinResult "slot:token";
-- das Rad dreht dann ~4 s und hält mit dem Slot unter dem Zeiger. Nur gratis Drehs (täglich + Spielzeit).

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local WindConfig = require(Shared.Config.WindConfig)
local Remotes = require(Shared.Remotes)
local SettingsController = require(script.Parent.SettingsController)

local WheelController = {}

local PANEL = Color3.fromRGB(52, 72, 196)
local GREEN = Color3.fromRGB(64, 206, 76)
local GREY = Color3.fromRGB(128, 134, 150)
local PINK = Color3.fromRGB(255, 90, 220)
local TEXT = Color3.fromRGB(255, 255, 255)
local OUTLINE = Color3.fromRGB(16, 20, 54)
local FONT = Enum.Font.FredokaOne
local SHADE = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(196, 196, 210))
local WHEEL = 250
local SPIN_TIME = 4

local function chunky(obj: GuiObject, r: UDim)
	local c = Instance.new("UICorner")
	c.CornerRadius = r
	c.Parent = obj
	local s = Instance.new("UIStroke")
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Color = OUTLINE
	s.Thickness = 3
	s.Parent = obj
	local g = Instance.new("UIGradient")
	g.Color = SHADE
	g.Rotation = 90
	g.Parent = obj
end

local function label(parent: Instance, size: UDim2, textSize: number): TextLabel
	local l = Instance.new("TextLabel")
	l.Size = size
	l.BackgroundTransparency = 1
	l.Font = FONT
	l.TextSize = textSize
	l.TextColor3 = TEXT
	l.TextStrokeColor3 = OUTLINE
	l.TextStrokeTransparency = 0
	l.Parent = parent
	return l
end

local function button(parent: Instance, text: string, color: Color3): TextButton
	local b = Instance.new("TextButton")
	b.BackgroundColor3 = color
	b.Font = FONT
	b.TextSize = 20
	b.TextColor3 = TEXT
	b.TextStrokeColor3, b.TextStrokeTransparency = OUTLINE, 0
	b.Text = text
	b.AutoButtonColor = true
	b.Parent = parent
	return b
end

local function clock(s: number): string
	s = math.max(0, math.floor(s))
	return ("%d:%02d"):format(s // 60, s % 60)
end

function WheelController.start()
	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui") :: PlayerGui
	local gui = Instance.new("ScreenGui")
	gui.Name = "Wheel"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 6
	gui.IgnoreGuiInset = true

	local open = button(gui, "SPIN", PINK)
	open.AnchorPoint = Vector2.new(1, 0)
	open.Position = UDim2.new(1, -148, 0, 12)
	open.Size = UDim2.fromOffset(76, 44)
	open.TextSize = 18
	chunky(open, UDim.new(0, 12))
	local badge = label(open, UDim2.fromOffset(24, 24), 14)
	badge.AnchorPoint = Vector2.new(0.5, 0.5)
	badge.Position = UDim2.new(1, -2, 0, 2)
	badge.BackgroundTransparency = 0
	badge.BackgroundColor3 = Color3.fromRGB(230, 36, 56)
	local badgeCorner = Instance.new("UICorner")
	badgeCorner.CornerRadius = UDim.new(0.5, 0)
	badgeCorner.Parent = badge

	local panel = Instance.new("Frame")
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.fromScale(0.5, 0.5)
	panel.Size = UDim2.fromOffset(320, 420)
	panel.BackgroundColor3 = PANEL
	panel.Visible = false
	panel.Parent = gui
	chunky(panel, UDim.new(0, 18))
	local fit = Instance.new("UIScale") -- kleine Handys: Panel passt in die Höhe
	fit.Parent = panel
	local title = label(panel, UDim2.new(1, -60, 0, 40), 26)
	title.Position = UDim2.fromOffset(14, 6)
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.Text = "Lucky Wheel"
	local close = button(panel, "X", Color3.fromRGB(230, 56, 70))
	close.AnchorPoint = Vector2.new(1, 0)
	close.Position = UDim2.new(1, -8, 0, 8)
	close.Size = UDim2.fromOffset(36, 36)
	chunky(close, UDim.new(0, 10))

	-- Rad: Kreis mit 8 Feldern (Trennlinien + Beschriftung), dreht als Ganzes
	local rotor = Instance.new("Frame")
	rotor.AnchorPoint = Vector2.new(0.5, 0.5)
	rotor.Position = UDim2.new(0.5, 0, 0, 62 + WHEEL / 2)
	rotor.Size = UDim2.fromOffset(WHEEL, WHEEL)
	rotor.BackgroundColor3 = Color3.fromRGB(30, 40, 120)
	rotor.Parent = panel
	chunky(rotor, UDim.new(0.5, 0))
	local n = #WindConfig.WHEEL
	local step = 360 / n
	local total = 0
	for _, s in WindConfig.WHEEL do
		total += s.weight
	end
	for i, slot in WindConfig.WHEEL do
		-- Rotation dreht um die Mitte des Elements: eine Linie über den ganzen Durchmesser trennt zwei Felder auf einmal
		if (i - 1) * step < 180 then
			local divider = Instance.new("Frame")
			divider.AnchorPoint = Vector2.new(0.5, 0.5)
			divider.Position = UDim2.fromScale(0.5, 0.5)
			divider.Size = UDim2.new(0, 3, 1, -4)
			divider.BackgroundColor3 = OUTLINE
			divider.BorderSizePixel = 0
			divider.Rotation = (i - 1) * step
			divider.Parent = rotor
		end
		-- Feldmitte bei θ = (i − 0,5) · step, im Uhrzeigersinn von oben
		local theta = math.rad((i - 0.5) * step)
		local r = WHEEL * 0.33
		local text = label(rotor, UDim2.fromOffset(84, 40), 14)
		text.AnchorPoint = Vector2.new(0.5, 0.5)
		text.Position = UDim2.new(0.5, math.sin(theta) * r, 0.5, -math.cos(theta) * r)
		text.Rotation = (i - 0.5) * step
		text.TextWrapped = true
		text.TextColor3 = slot.color
		text.Text = ("%s\n%s%%"):format(slot.label, if slot.weight / total * 100 < 1 then
			("%.1f"):format(slot.weight / total * 100) else tostring(math.round(slot.weight / total * 100)))
	end
	local hubDot = Instance.new("Frame")
	hubDot.AnchorPoint = Vector2.new(0.5, 0.5)
	hubDot.Position = UDim2.fromScale(0.5, 0.5)
	hubDot.Size = UDim2.fromOffset(28, 28)
	hubDot.BackgroundColor3 = Color3.fromRGB(255, 200, 40)
	hubDot.Parent = rotor
	chunky(hubDot, UDim.new(0.5, 0))
	local pointer = label(panel, UDim2.fromOffset(40, 36), 34)
	pointer.AnchorPoint = Vector2.new(0.5, 0)
	pointer.Position = UDim2.new(0.5, 0, 0, 40)
	pointer.Text = "▼"
	pointer.Font = Enum.Font.BuilderSansBold -- FredokaOne hat kein ▼
	pointer.TextColor3 = Color3.fromRGB(255, 200, 40)
	pointer.ZIndex = 3

	local spinBtn = button(panel, "SPIN!", GREEN)
	spinBtn.AnchorPoint = Vector2.new(0.5, 1)
	spinBtn.Position = UDim2.new(0.5, 0, 1, -14)
	spinBtn.Size = UDim2.new(1, -28, 0, 56)
	spinBtn.TextSize = 24
	chunky(spinBtn, UDim.new(0, 14))
	local note = label(panel, UDim2.new(1, -28, 0, 22), 14)
	note.AnchorPoint = Vector2.new(0.5, 1)
	note.Position = UDim2.new(0.5, 0, 1, -74)
	note.Font = Enum.Font.BuilderSansBold
	note.Text = "Free spin every day + 1 every 20 min of play"

	local spinning = false
	local function render()
		local spins = player:GetAttribute("Spins")
		local count = if type(spins) == "number" then spins else 0
		badge.Visible = count > 0
		badge.Text = tostring(count)
		if spinning then
			spinBtn.Text = "..."
			spinBtn.BackgroundColor3 = GREY
		elseif count > 0 then
			spinBtn.Text = ("SPIN! (%d)"):format(count)
			spinBtn.BackgroundColor3 = GREEN
		else
			local nextIn = player:GetAttribute("SpinNext")
			spinBtn.Text = if type(nextIn) == "number" and nextIn > 0 then "Next spin in " .. clock(nextIn) else "Come back tomorrow"
			spinBtn.BackgroundColor3 = GREY
		end
	end
	player:GetAttributeChangedSignal("Spins"):Connect(render)
	player:GetAttributeChangedSignal("SpinNext"):Connect(function()
		if panel.Visible then
			render()
		end
	end)

	local function fitPanel()
		local camera = workspace.CurrentCamera
		local h = if camera then camera.ViewportSize.Y else 800
		fit.Scale = math.clamp((h - 80) / 420, 0.6, 1)
	end

	open.Activated:Connect(function()
		panel.Visible = not panel.Visible
		fitPanel()
		render()
	end)
	close.Activated:Connect(function()
		panel.Visible = false
	end)
	spinBtn.Activated:Connect(function()
		local spins = player:GetAttribute("Spins")
		if spinning or type(spins) ~= "number" or spins <= 0 then
			return
		end
		Remotes.event("Spin"):FireServer()
	end)

	player:GetAttributeChangedSignal("SpinResult"):Connect(function()
		local raw = player:GetAttribute("SpinResult")
		local slot = if type(raw) == "string" then tonumber(string.match(raw, "^(%d+):")) else nil
		if not slot then
			return
		end
		panel.Visible = true
		fitPanel()
		spinning = true
		render()
		local base = rotor.Rotation - rotor.Rotation % 360
		local target = base + 360 * 5 + (360 - (slot - 0.5) * step)
		local tween = TweenService:Create(rotor, TweenInfo.new(SPIN_TIME, Enum.EasingStyle.Quart, Enum.EasingDirection.Out),
			{ Rotation = target })
		tween:Play()
		tween.Completed:Wait()
		SettingsController.play("success")
		spinning = false
		render()
	end)

	gui.Parent = playerGui
	render()
end

return WheelController

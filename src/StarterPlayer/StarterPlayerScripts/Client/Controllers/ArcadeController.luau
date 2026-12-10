--!strict
-- ArcadeController (M11): Minispiel „Gull Glide“ am Automaten in der AFK-Lounge und die Lounge-Anzeige.
-- Gull Glide: eine Möwe gleitet zwischen Turmpaaren hindurch; Tippen, Klicken, Leertaste oder A lässt sie
-- aufsteigen. Ein Punkt je durchflogenem Turmpaar. Der Server zahlt (ArcadeEnd) und deckelt auf die Spielzeit.
-- Lounge: Spieler-Attribut AfkLeft (s bis zum Bonus) als Pille oben in der Mitte.

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Remotes = require(Shared.Remotes)
local WindConfig = require(Shared.Config.WindConfig)

local ArcadeController = {}

local PANEL = Color3.fromRGB(16, 20, 26)
local ACCENT = Color3.fromRGB(38, 198, 178)
local TEXT = Color3.fromRGB(236, 240, 245)
local GOLD = Color3.fromRGB(255, 205, 96)
local TOWER = Color3.fromRGB(214, 220, 226)
local FONT_BOLD = Enum.Font.BuilderSansBold

-- Spielfeld in Einheiten: Höhe 1, Breite ASPECT. Werte so gewählt, dass ein Turmpaar ~1.6 s braucht
-- (Server-Deckel WindConfig.ARCADE_GAP_S = 1.4).
local ASPECT = 1.5
local GRAVITY = 2.4
local FLAP = -0.72
local SPEED = 0.5
local SPACING = 0.8
local TOWER_W = 0.12
local GAP = 0.32
local GULL_X, GULL_R = 0.35, 0.035

type Tower = { x: number, gapY: number, scored: boolean, top: Frame, bottom: Frame }

local gui: ScreenGui
local field: Frame
local gull: Frame
local scoreLabel: TextLabel
local message: TextLabel
local againButton: TextButton
local wing: Frame
local best = 0 -- Rekord dieser Sitzung

local state = "closed" -- closed | ready | playing | over
local y, vy, score = 0.5, 0, 0
local towers: { Tower } = {}
local nextTower = 0
local stepConn: RBXScriptConnection? = nil

local function corner(parent: Instance, r: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, r)
	c.Parent = parent
end

local function button(text: string, x: number, primary: boolean): TextButton
	local b = Instance.new("TextButton")
	b.AnchorPoint = Vector2.new(0.5, 1)
	b.Position = UDim2.new(x, 0, 1, -16)
	b.Size = UDim2.fromOffset(150, 56)
	b.BackgroundColor3 = if primary then ACCENT else Color3.fromRGB(40, 47, 57)
	b.TextColor3 = if primary then Color3.fromRGB(6, 30, 28) else TEXT
	b.Font = FONT_BOLD
	b.TextSize = 22
	b.Text = text
	b.ZIndex = 5
	b.Parent = field
	corner(b, 12)
	return b
end

local function place(frame: Frame, x: number, top: number, height: number)
	frame.Position = UDim2.fromScale(x / ASPECT, top)
	frame.Size = UDim2.fromScale(TOWER_W / ASPECT, height)
end

local function clearTowers()
	for _, t in towers do
		t.top:Destroy()
		t.bottom:Destroy()
	end
	towers = {}
end

local function addTower(x: number)
	local gapY = 0.25 + math.random() * 0.5
	local function piece(): Frame
		local f = Instance.new("Frame")
		f.BackgroundColor3 = TOWER
		f.BorderSizePixel = 0
		f.ZIndex = 2
		f.Parent = field
		corner(f, 6)
		return f
	end
	table.insert(towers, { x = x, gapY = gapY, scored = false, top = piece(), bottom = piece() })
end

local function reset()
	clearTowers()
	y, vy, score = 0.5, 0, 0
	nextTower = ASPECT + 0.2
	scoreLabel.Text = "0"
	gull.Position = UDim2.fromScale(GULL_X / ASPECT, y)
	gull.Rotation = 0
	message.Text = "Tap, click, Space or A to glide up"
	message.Visible = true
	againButton.Visible = false
	state = "ready"
	Remotes.event("ArcadeStart"):FireServer()
end

local function gameOver()
	state = "over"
	best = math.max(best, score)
	message.Text = ("Score %d  ·  Best %d"):format(score, best)
	message.Visible = true
	againButton.Visible = true
	Remotes.event("ArcadeEnd"):FireServer(score)
end

local function flap()
	if state == "ready" then
		state = "playing"
		message.Visible = false
	end
	if state == "playing" then
		vy = FLAP
		wing.Rotation = -35 -- Flügelschlag, federt zurück
		TweenService:Create(wing, TweenInfo.new(0.25, Enum.EasingStyle.Quad), { Rotation = 0 }):Play()
	end
end

local function step(dt: number)
	if state ~= "playing" then
		return
	end
	dt = math.min(dt, 1 / 20) -- nach Rucklern nicht durch Türme springen
	vy += GRAVITY * dt
	y += vy * dt
	nextTower -= SPEED * dt
	if nextTower <= ASPECT then
		addTower(nextTower)
		nextTower += SPACING
	end
	for i = #towers, 1, -1 do
		local t = towers[i]
		t.x -= SPEED * dt
		if t.x < -TOWER_W then
			t.top:Destroy()
			t.bottom:Destroy()
			table.remove(towers, i)
			continue
		end
		place(t.top, t.x, 0, t.gapY - GAP / 2)
		place(t.bottom, t.x, t.gapY + GAP / 2, 1 - (t.gapY + GAP / 2))
		local overlapX = GULL_X + GULL_R > t.x and GULL_X - GULL_R < t.x + TOWER_W
		if overlapX and (y - GULL_R < t.gapY - GAP / 2 or y + GULL_R > t.gapY + GAP / 2) then
			gameOver()
			return
		end
		if not t.scored and t.x + TOWER_W < GULL_X - GULL_R then
			t.scored = true
			score += 1
			scoreLabel.Text = tostring(score)
		end
	end
	if y < GULL_R or y > 1 - GULL_R then
		gameOver()
		return
	end
	gull.Position = UDim2.fromScale(GULL_X / ASPECT, y)
	gull.Rotation = math.clamp(vy * 40, -25, 60)
end

local function close()
	if state == "playing" then
		gameOver() -- laufende Runde zählt
	end
	state = "closed"
	gui.Enabled = false
	clearTowers()
	ContextActionService:UnbindAction("GullGlideFlap")
	ContextActionService:UnbindAction("GullGlideClose")
	if stepConn then
		stepConn:Disconnect()
		stepConn = nil
	end
end

local function open()
	if state ~= "closed" then
		return
	end
	gui.Enabled = true
	-- Leertaste/A fliegen statt springen; B schließt
	ContextActionService:BindActionAtPriority("GullGlideFlap", function(_, inputState: Enum.UserInputState)
		if inputState == Enum.UserInputState.Begin then
			flap()
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.ContextActionPriority.High.Value, Enum.KeyCode.Space, Enum.KeyCode.ButtonA, Enum.KeyCode.Up)
	ContextActionService:BindActionAtPriority("GullGlideClose", function(_, inputState: Enum.UserInputState)
		if inputState == Enum.UserInputState.Begin then
			close()
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.ContextActionPriority.High.Value, Enum.KeyCode.ButtonB)
	stepConn = RunService.RenderStepped:Connect(step)
	reset()
end

local function buildGui(playerGui: PlayerGui)
	gui = Instance.new("ScreenGui")
	gui.Name = "GullGlide"
	gui.DisplayOrder = 10
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.Enabled = false
	local shade = Instance.new("Frame")
	shade.Size = UDim2.fromScale(1, 1)
	shade.BackgroundColor3 = Color3.new(0, 0, 0)
	shade.BackgroundTransparency = 0.45
	shade.Parent = gui
	field = Instance.new("Frame")
	field.AnchorPoint = Vector2.new(0.5, 0.5)
	field.Position = UDim2.fromScale(0.5, 0.5)
	field.Size = UDim2.fromScale(0.92, 0.82)
	field.BackgroundColor3 = Color3.fromRGB(60, 132, 170)
	field.ClipsDescendants = true
	field.Parent = gui
	corner(field, 16)
	local ratio = Instance.new("UIAspectRatioConstraint")
	ratio.AspectRatio = ASPECT
	ratio.Parent = field
	local sky = Instance.new("UIGradient")
	sky.Rotation = 90
	sky.Color = ColorSequence.new(Color3.fromRGB(150, 206, 230), Color3.fromRGB(46, 110, 150))
	sky.Parent = field
	-- ganze Fläche ist der Tipp-/Klickknopf (Touch und Maus)
	local tap = Instance.new("TextButton")
	tap.Size = UDim2.fromScale(1, 1)
	tap.BackgroundTransparency = 1
	tap.Text = ""
	tap.AutoButtonColor = false
	tap.Selectable = false
	tap.ZIndex = 1
	tap.Parent = field
	tap.Activated:Connect(flap)
	gull = Instance.new("Frame")
	gull.AnchorPoint = Vector2.new(0.5, 0.5)
	gull.Size = UDim2.fromScale(GULL_R * 2 / ASPECT, GULL_R * 2)
	gull.BackgroundColor3 = GOLD
	gull.ZIndex = 3
	gull.Parent = field
	corner(gull, 999)
	wing = Instance.new("Frame")
	wing.AnchorPoint = Vector2.new(0.5, 0.5)
	wing.Position = UDim2.fromScale(0.35, 0.45)
	wing.Size = UDim2.fromScale(0.9, 0.35)
	wing.BackgroundColor3 = Color3.fromRGB(255, 236, 170)
	wing.ZIndex = 4
	wing.Parent = gull
	corner(wing, 999)
	local beak = Instance.new("Frame")
	beak.AnchorPoint = Vector2.new(0, 0.5)
	beak.Position = UDim2.fromScale(0.9, 0.5)
	beak.Size = UDim2.fromScale(0.4, 0.25)
	beak.BackgroundColor3 = Color3.fromRGB(255, 130, 20)
	beak.ZIndex = 4
	beak.Parent = gull
	scoreLabel = Instance.new("TextLabel")
	scoreLabel.AnchorPoint = Vector2.new(0.5, 0)
	scoreLabel.Position = UDim2.new(0.5, 0, 0, 12)
	scoreLabel.Size = UDim2.fromOffset(160, 56)
	scoreLabel.BackgroundTransparency = 1
	scoreLabel.Font = FONT_BOLD
	scoreLabel.TextSize = 48
	scoreLabel.TextColor3 = TEXT
	scoreLabel.TextStrokeTransparency = 0.4
	scoreLabel.ZIndex = 5
	scoreLabel.Parent = field
	message = Instance.new("TextLabel")
	message.AnchorPoint = Vector2.new(0.5, 0.5)
	message.Position = UDim2.fromScale(0.5, 0.42)
	message.Size = UDim2.new(0.8, 0, 0, 48)
	message.BackgroundColor3 = PANEL
	message.BackgroundTransparency = 0.15
	message.Font = FONT_BOLD
	message.TextScaled = true
	message.TextColor3 = TEXT
	message.ZIndex = 5
	message.Parent = field
	corner(message, 10)
	local pad = Instance.new("UIPadding")
	pad.PaddingTop, pad.PaddingBottom = UDim.new(0, 8), UDim.new(0, 8)
	pad.Parent = message
	againButton = button("Again", 0.38, true)
	againButton.Activated:Connect(reset)
	button("Close", 0.62, false).Activated:Connect(close)
	gui.Parent = playerGui
end

local function buildLoungePill(player: Player, playerGui: PlayerGui)
	local screen = Instance.new("ScreenGui")
	screen.Name = "Lounge"
	screen.ResetOnSpawn = false
	local pill = Instance.new("TextLabel")
	pill.AnchorPoint = Vector2.new(0.5, 0)
	pill.Position = UDim2.new(0.5, 0, 0, 64)
	pill.Size = UDim2.fromOffset(300, 34)
	pill.BackgroundColor3 = PANEL
	pill.BackgroundTransparency = 0.15
	pill.Font = FONT_BOLD
	pill.TextSize = 18
	pill.TextColor3 = ACCENT
	pill.Visible = false
	pill.Parent = screen
	corner(pill, 17)
	local function update()
		local left = player:GetAttribute("AfkLeft")
		pill.Visible = type(left) == "number"
		if type(left) == "number" then
			local last = player:GetAttribute("AfkLast")
			pill.Text = if type(last) == "number" then ("AFK bonus in %d s  ·  last +%d cr"):format(left, last)
				else ("AFK bonus in %d s"):format(left)
		end
	end
	player:GetAttributeChangedSignal("AfkLeft"):Connect(update)
	player:GetAttributeChangedSignal("AfkLast"):Connect(update)
	update()
	screen.Parent = playerGui
end

-- Laufbänder: Streifen auf dem Band laufen sichtbar mit; wer ohne Eingabe auf einem Band steht, läuft
-- gleich schnell Richtung Haltestange (–Z) und bleibt so auf der Stelle (Band schiebt mit +Z).
local function startTreadmills(player: Player)
	local speed = WindConfig.TREADMILL_SPEED
	local stripes: { Frame } = {}
	local STRIPE_PX, SPACING_PX, PX_PER_STUD = 8, 40, 20
	local function decorate(belt: BasePart)
		local surface = Instance.new("SurfaceGui")
		surface.Face = Enum.NormalId.Top
		surface.PixelsPerStud = PX_PER_STUD
		surface.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		surface.ClipsDescendants = true
		surface.LightInfluence = 1
		local holder = Instance.new("Frame")
		holder.BackgroundTransparency = 1
		-- Top-Fläche: GUI-X läuft entlang der Bandlänge (Z), Streifen also senkrecht in der GUI = quer auf dem Band
		holder.Size = UDim2.new(1, SPACING_PX, 1, 0)
		holder.Parent = surface
		for i = 0, math.ceil(belt.Size.Z * PX_PER_STUD / SPACING_PX) do
			local s = Instance.new("Frame")
			s.BorderSizePixel = 0
			s.BackgroundColor3 = Color3.fromRGB(60, 64, 72)
			s.Size = UDim2.new(0, STRIPE_PX, 1, 0)
			s.Position = UDim2.fromOffset(i * SPACING_PX, 0)
			s.Parent = holder
		end
		surface.Parent = belt
		table.insert(stripes, holder)
	end
	task.spawn(function()
		local lounge = workspace:WaitForChild("World"):WaitForChild("AfkLounge")
		for _, child in lounge:GetChildren() do
			if child.Name == "Belt" and child:IsA("BasePart") then
				decorate(child)
			end
		end
	end)
	local controls: any = nil
	pcall(function()
		controls = (require :: any)(player:WaitForChild("PlayerScripts"):WaitForChild("PlayerModule")):GetControls()
	end)
	local offset = 0
	-- nach dem ControlModule (Input-Priorität), damit dessen Move(0) überschrieben wird
	RunService:BindToRenderStep("Treadmill", Enum.RenderPriority.Character.Value + 1, function(dt: number)
		-- shortcut: Richtung der Top-Fläche auf dem Bildschirm nicht geprüft, falls Streifen falsch laufen: Vorzeichen drehen
		offset = (offset + speed * PX_PER_STUD * dt) % SPACING_PX
		for _, holder in stripes do
			holder.Position = UDim2.fromOffset(offset - SPACING_PX, 0)
		end
		local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if not humanoid or humanoid.FloorMaterial ~= Enum.Material.DiamondPlate or humanoid.WalkSpeed <= 0 then
			return
		end
		local input = if controls then controls:GetMoveVector() else Vector3.zero
		if input.Magnitude < 0.05 then
			humanoid:Move(Vector3.new(0, 0, -math.min(1, speed / humanoid.WalkSpeed)), false)
		end
	end)
end

function ArcadeController.start()
	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui") :: PlayerGui
	buildGui(playerGui)
	buildLoungePill(player, playerGui)
	startTreadmills(player)
	-- Lohn vom Server ("Punkte:cr:Stempel") an die Ergebniszeile hängen
	player:GetAttributeChangedSignal("ArcadeResult"):Connect(function()
		local result = player:GetAttribute("ArcadeResult")
		local reward = if type(result) == "string" then tonumber(string.match(result, "^%d+:(%d+):")) else nil
		if state == "over" and reward then
			message.Text = ("Score %d  ·  Best %d  ·  +%d cr"):format(score, best, reward)
		end
	end)
	ProximityPromptService.PromptTriggered:Connect(function(prompt: ProximityPrompt)
		if prompt:GetAttribute("Arcade") then
			open()
		end
	end)
end

return ArcadeController

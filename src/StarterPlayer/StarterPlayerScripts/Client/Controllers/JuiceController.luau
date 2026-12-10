--!strict
-- JuiceController (M17): Rückmeldung, die Trend-Spiele lebendig wirken lässt. Nur lokal, nur Optik.
-- * Geld-Pops: „+123 cr“ steigt über einer laufenden eigenen Turbine auf (alle POP_S Sekunden, Betrag = Ertrag × POP_S).
-- * Neue eigene Turbine: Funken-Ring am Fuß.
-- * Wind Rush: goldener Farbton und Windstreifen um die Kamera.
-- * Dezember: leichter Schneefall um die Kamera (nicht im Sturm).

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local WindConfig = require(Shared.Config.WindConfig)
local EventClock = require(Shared.EventClock)

local JuiceController = {}

local POP_S = 1.5
local POP_RANGE = 260 -- nur sichtbare Nähe
local OUTLINE = Color3.fromRGB(16, 20, 54)
local CASH = Color3.fromRGB(120, 255, 120)

local function fmt(n: number): string
	if n >= 1e9 then
		return ("%.1fB"):format(n / 1e9)
	elseif n >= 1e6 then
		return ("%.1fM"):format(n / 1e6)
	elseif n >= 1e4 then
		return ("%.1fk"):format(n / 1e3)
	end
	return tostring(math.floor(n + 0.5))
end

-- eigene Turbinen: Modell liegt in einem Plot mit OwnerUserId = ich
local function isMine(model: Instance): boolean
	local node: Instance? = model.Parent
	while node and node ~= Workspace do
		local owner = node:GetAttribute("OwnerUserId")
		if owner ~= nil then
			return owner == Players.LocalPlayer.UserId
		end
		node = node.Parent
	end
	return false
end

local function popAt(position: Vector3, amount: number)
	local anchor = Instance.new("Part")
	anchor.Anchored, anchor.CanCollide, anchor.CanTouch, anchor.CanQuery = true, false, false, false
	anchor.Transparency = 1
	anchor.Size = Vector3.one
	anchor.CFrame = CFrame.new(position)
	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromScale(10, 2.5)
	bb.LightInfluence = 0
	bb.AlwaysOnTop = false
	bb.MaxDistance = POP_RANGE
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.FredokaOne
	label.TextScaled = true
	label.Text = "+" .. fmt(amount) .. " cr"
	label.TextColor3 = CASH
	label.TextStrokeColor3 = OUTLINE
	label.TextStrokeTransparency = 0
	label.Parent = bb
	bb.Parent = anchor
	anchor.Parent = Workspace
	local info = TweenInfo.new(1.4, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(anchor, info, { CFrame = anchor.CFrame + Vector3.new(0, 10, 0) }):Play()
	TweenService:Create(label, info, { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
	task.delay(1.5, function()
		anchor:Destroy()
	end)
end

local function ring(model: Model)
	local base = model:GetPivot().Position
	local p = Instance.new("Part")
	p.Anchored, p.CanCollide, p.CanTouch, p.CanQuery = true, false, false, false
	p.Transparency = 1
	p.Size = Vector3.new(1, 1, 1)
	p.CFrame = CFrame.new(base + Vector3.new(0, 3, 0))
	local fx = Instance.new("ParticleEmitter")
	fx.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	fx.Color = ColorSequence.new(Color3.fromRGB(255, 240, 150))
	fx.LightEmission = 1
	fx.Size = NumberSequence.new(2, 0)
	fx.Lifetime = NumberRange.new(0.6, 1)
	fx.Speed = NumberRange.new(20, 30)
	fx.SpreadAngle = Vector2.new(5, 180) -- flacher Ring
	fx.Rate = 0
	fx.Parent = p
	p.Parent = Workspace
	fx:Emit(50)
	task.delay(1.5, function()
		p:Destroy()
	end)
end

local function cameraEmitter(name: string, props: { [string]: any }): (Part, ParticleEmitter)
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored, part.CanCollide, part.CanTouch, part.CanQuery = true, false, false, false
	part.Transparency = 1
	part.Size = Vector3.new(120, 1, 120)
	part.Parent = Workspace
	local fx = Instance.new("ParticleEmitter")
	fx.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	fx.Rate = 0
	for key, value in props do
		(fx :: any)[key] = value
	end
	fx.Parent = part
	return part, fx
end

function JuiceController.start()
	local player = Players.LocalPlayer
	local started = os.clock()

	-- neue eigene Turbine (nach dem ersten Laden): Funken-Ring
	CollectionService:GetInstanceAddedSignal("Turbine"):Connect(function(model: Instance)
		if os.clock() - started > 5 and model:IsA("Model") then
			task.defer(function()
				if isMine(model) then
					ring(model)
				end
			end)
		end
	end)

	-- Geld-Pops
	task.spawn(function()
		while true do
			task.wait(POP_S)
			local income = player:GetAttribute("Income")
			local camera = Workspace.CurrentCamera
			if type(income) == "number" and income > 0 and camera then
				local mine: { Model } = {}
				for _, model in CollectionService:GetTagged("Turbine") do
					if model:IsA("Model") and model:GetAttribute("Stopped") ~= true and isMine(model) then
						table.insert(mine, model)
					end
				end
				if #mine > 0 then
					local model = mine[math.random(#mine)]
					local hub = model:FindFirstChild("Hub") :: BasePart?
					local at = if hub then hub.Position + Vector3.new(0, 4, 0) else model:GetPivot().Position + Vector3.new(0, 40, 0)
					if (at - camera.CFrame.Position).Magnitude < POP_RANGE then
						popAt(at, income * POP_S)
					end
				end
			end
		end
	end)

	-- Rush-Farbton, Windstreifen, Dezember-Schnee
	local tint = Instance.new("ColorCorrectionEffect")
	tint.Name = "RushTint"
	tint.Parent = Lighting
	local streakPart, streaks = cameraEmitter("RushStreaks", {
		Color = ColorSequence.new(Color3.fromRGB(255, 255, 255)),
		Transparency = NumberSequence.new(0.5),
		Size = NumberSequence.new(0.15),
		Squash = NumberSequence.new(-3), -- liegende Striche
		Lifetime = NumberRange.new(0.6, 0.9),
		Speed = NumberRange.new(90, 120),
		EmissionDirection = Enum.NormalId.Right,
		LightInfluence = 0,
	})
	local snowPart, snow = cameraEmitter("Snow", {
		Color = ColorSequence.new(Color3.fromRGB(255, 255, 255)),
		Transparency = NumberSequence.new(0.15),
		Size = NumberSequence.new(0.35),
		Lifetime = NumberRange.new(6, 8),
		Speed = NumberRange.new(6, 9),
		SpreadAngle = Vector2.new(25, 25),
		EmissionDirection = Enum.NormalId.Bottom,
		LightInfluence = 1,
		RotSpeed = NumberRange.new(-60, 60),
	})
	local december = os.date("!*t").month == WindConfig.SNOW_MONTH
	local rushK = 0
	RunService.RenderStepped:Connect(function(dt: number)
		local camera = Workspace.CurrentCamera
		if not camera then
			return
		end
		local pos = camera.CFrame.Position
		local now = math.floor(Workspace:GetServerTimeNow())
		local on = EventClock.rush(now) or EventClock.mega(now) -- M20: Farbton auch beim Mega Storm
		rushK += ((if on then 1 else 0) - rushK) * (1 - math.exp(-dt / 1.5))
		tint.TintColor = Color3.new(1, 1, 1):Lerp(Color3.fromRGB(255, 236, 205), rushK)
		tint.Saturation = 0.15 * rushK
		streakPart.CFrame = CFrame.new(pos + Vector3.new(-50, 10, 0)) * CFrame.Angles(0, 0, math.rad(90))
		streaks.Rate = rushK * 120
		snowPart.CFrame = CFrame.new(pos + Vector3.new(0, 40, 0))
		snow.Rate = if december and player:GetAttribute("Event") ~= "storm" then 140 else 0
	end)
end

return JuiceController

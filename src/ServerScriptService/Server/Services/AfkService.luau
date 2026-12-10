--!strict
-- AfkService (M11): AFK-Lounge zwischen Spawn und Küste mit Laufbändern und dem Arcade-Automaten „Gull Glide“.
-- * Lounge: wer mit geladenem Park in der Zone steht, sammelt Sekunden; alle AFK_PAY_S zahlt onAfk.
--   Spieler-Attribut AfkLeft = s bis zum nächsten Bonus (nil = nicht in der Lounge), für den Client.
-- * Arcade: ArcadeStart (nur am Automaten) merkt die Startzeit; ArcadeEnd(score) zahlt über onArcade,
--   der die Punkte auf die Spielzeit deckelt (GoalsLogic.arcadeReward). Ohne Start kein Lohn.
-- Hinweis: Das Laufband verhindert den Roblox-Kick nach 20 min ohne Eingabe NICHT (der zählt Eingaben, nicht Bewegung).

local Players = game:GetService("Players")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local WindConfig = require(Shared.Config.WindConfig)
local Remotes = require(Shared.Remotes)

local RateLimiter = require(script.Parent.RateLimiter)

local AfkService = {}

local CENTER = Vector3.new(0, 0, -62) -- y kommt von LAND_TOP
local HALF_X, HALF_Z = 24, 16
local TEAL = Color3.fromRGB(38, 198, 178)
local SLATE = Color3.fromRGB(46, 52, 60)
local STEEL = Color3.fromRGB(70, 78, 88)

local seconds: { [Player]: number } = {}
local startAt: { [Player]: number } = {}
local rounds: { [Player]: { number } } = {} -- Zeitpunkte bezahlter Arcade-Runden der letzten Stunde
local cabinet: BasePart
local belts: { BasePart } = {}

local function part(props: { [string]: any }, parent: Instance): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for key, value in props do
		(p :: any)[key] = value
	end
	p.Parent = parent
	return p
end

local function label(parent: Instance, text: string, size: UDim2, offset: Vector3, color: Color3)
	local board = Instance.new("BillboardGui")
	board.Size = size
	board.StudsOffset = offset
	board.MaxDistance = 220
	board.LightInfluence = 0
	board.Parent = parent
	local l = Instance.new("TextLabel")
	l.Size = UDim2.fromScale(1, 1)
	l.BackgroundTransparency = 1
	l.Font = Enum.Font.BuilderSansBold
	l.TextScaled = true
	l.TextColor3 = color
	l.TextStrokeTransparency = 0.5
	l.Text = text
	l.Parent = board
end

-- Lounge bauen: Boden, 4 Laufbänder mit Haltestange, Automat, Schild. ~30 Teile.
local function build(parent: Instance, top: number)
	local folder = Instance.new("Folder")
	folder.Name = "AfkLounge"
	local c = Vector3.new(CENTER.X, top, CENTER.Z)
	local floor = part({
		Name = "Floor", Size = Vector3.new(HALF_X * 2, 0.4, HALF_Z * 2), Position = c + Vector3.new(0, 0.2, 0),
		Material = Enum.Material.SmoothPlastic, Color = SLATE,
	}, folder)
	label(floor, "AFK LOUNGE", UDim2.fromOffset(320, 56), Vector3.new(0, 14, 0), TEAL)
	label(floor, "Stand here: bonus cash every 30 s", UDim2.fromOffset(320, 30), Vector3.new(0, 11, 0), Color3.new(1, 1, 1))
	part({ -- Akzentkante vorne (Richtung Küste)
		Name = "Trim", Size = Vector3.new(HALF_X * 2, 0.1, 0.8), Position = c + Vector3.new(0, 0.45, HALF_Z - 0.4),
		Material = Enum.Material.Neon, Color = TEAL, CanCollide = false, CastShadow = false,
	}, folder)
	for k = 1, 4 do
		local x = c.X - 15 + (k - 1) * 8
		local z = c.Z - 4
		part({
			Name = "TreadmillBase", Size = Vector3.new(5, 0.8, 11), Position = Vector3.new(x, top + 0.8, z),
			Material = Enum.Material.Metal, Color = STEEL,
		}, folder)
		local belt = part({
			Name = "Belt", Size = Vector3.new(4, 0.2, 10.4), Position = Vector3.new(x, top + 1.3, z),
			Material = Enum.Material.DiamondPlate, Color = Color3.fromRGB(28, 30, 34),
		}, folder)
		-- Band läuft nach hinten; ArcadeController lässt die Figur gleich schnell zur Stange laufen = Laufen auf der Stelle
		belt.AssemblyLinearVelocity = Vector3.new(0, 0, WindConfig.TREADMILL_SPEED)
		table.insert(belts, belt)
		for _, side in { -1, 1 } do
			part({
				Name = "Post", Size = Vector3.new(0.3, 4, 0.3), Position = Vector3.new(x + side * 2.3, top + 3.2, z - 5.2),
				Material = Enum.Material.Metal, Color = STEEL,
			}, folder)
		end
		part({ -- Haltestange am Bandende: hält stehende Spieler auf dem Band
			Name = "Rail", Size = Vector3.new(4.9, 0.3, 0.3), Position = Vector3.new(x, top + 5, z - 5.2),
			Material = Enum.Material.Metal, Color = STEEL,
		}, folder)
		part({
			Name = "Stop", Size = Vector3.new(4.6, 3, 0.4), Position = Vector3.new(x, top + 2.6, z - 5.6),
			Material = Enum.Material.Glass, Color = Color3.fromRGB(180, 220, 230), Transparency = 0.6,
		}, folder)
		part({
			Name = "Screen", Size = Vector3.new(2, 1.1, 0.15), Position = Vector3.new(x, top + 5.6, z - 5.2),
			Material = Enum.Material.Neon, Color = TEAL, CanCollide = false, CastShadow = false,
		}, folder)
	end
	cabinet = part({
		Name = "ArcadeCabinet", Size = Vector3.new(4, 7, 3), Position = c + Vector3.new(17, 3.5, -6),
		Material = Enum.Material.SmoothPlastic, Color = Color3.fromRGB(30, 36, 44),
	}, folder)
	part({
		Name = "ArcadeScreen", Size = Vector3.new(3, 2.2, 0.2), Position = cabinet.Position + Vector3.new(0, 1.2, 1.55),
		Material = Enum.Material.Neon, Color = Color3.fromRGB(255, 200, 40), CanCollide = false, CastShadow = false,
	}, folder)
	label(cabinet, "GULL GLIDE", UDim2.fromOffset(200, 36), Vector3.new(0, 5.5, 0), Color3.fromRGB(255, 205, 96))
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "ArcadePrompt"
	prompt.ActionText = "Play"
	prompt.ObjectText = "Gull Glide"
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = WindConfig.ARCADE_REACH - 4
	prompt.RequiresLineOfSight = false
	prompt:SetAttribute("Arcade", true)
	prompt.Parent = cabinet
	folder.Parent = parent
end

local function rootOf(player: Player): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function inLounge(root: BasePart, top: number): boolean
	local p = root.Position
	return math.abs(p.X - CENTER.X) <= HALF_X and math.abs(p.Z - CENTER.Z) <= HALF_Z and p.Y < top + 20
end

-- Fahrer aller Autos, die gerade auf einem Laufband stehen (geheimer Erfolg „Car-dio“).
local function driversOnBelts(): { Player }
	local cars = workspace:FindFirstChild("Cars")
	if not cars then
		return {}
	end
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { cars }
	local found: { Player } = {}
	for _, belt in belts do
		for _, hit in workspace:GetPartBoundsInBox(belt.CFrame + Vector3.new(0, 2, 0), belt.Size + Vector3.new(0, 4, 0), params) do
			local model = hit:FindFirstAncestorOfClass("Model")
			local seat = model and model:FindFirstChildOfClass("VehicleSeat")
			local occupant = seat and seat.Occupant
			local player = occupant and Players:GetPlayerFromCharacter(occupant.Parent)
			if player and not table.find(found, player) then
				table.insert(found, player)
			end
		end
	end
	return found
end

-- isReady: Park geladen. onAfk(player, s): Bonus für s Sekunden zahlen. onArcade(player, score, elapsed): Lohn zahlen.
-- onCarBelt(player): Spieler fährt mit dem Auto auf einem Laufband (geheimer Erfolg).
function AfkService.init(parent: Instance, top: number, isReady: (Player) -> boolean, onAfk: (Player, number) -> (),
	onArcade: (Player, number, number) -> (), onCarBelt: (Player) -> ())
	build(parent, top)
	Players.PlayerRemoving:Connect(function(player: Player)
		seconds[player] = nil
		startAt[player] = nil
		rounds[player] = nil
	end)

	local startLimiter = RateLimiter.new(3, 0.5)
	Remotes.event("ArcadeStart").OnServerEvent:Connect(function(player: Player)
		if not startLimiter:allow(player) or not isReady(player) then
			return
		end
		local root = rootOf(player)
		if not root or (root.Position - cabinet.Position).Magnitude > WindConfig.ARCADE_REACH then
			return
		end
		startAt[player] = os.clock()
	end)
	local endLimiter = RateLimiter.new(3, 0.5)
	Remotes.event("ArcadeEnd").OnServerEvent:Connect(function(player: Player, score: unknown)
		if not endLimiter:allow(player) then
			return
		end
		if type(score) ~= "number" or score ~= score or score < 0 or score > 1e6 or score % 1 ~= 0 then
			return
		end
		local began = startAt[player]
		if not began or not isReady(player) then
			return
		end
		startAt[player] = nil
		-- höchstens ARCADE_ROUNDS_PER_HOUR bezahlte Runden je Stunde; darüber zählt die Runde mit 0 Punkten
		local now = os.clock()
		local list = rounds[player] or {}
		while list[1] and now - list[1] > 3600 do
			table.remove(list, 1)
		end
		rounds[player] = list
		local paid = #list < WindConfig.ARCADE_ROUNDS_PER_HOUR
		if paid then
			table.insert(list, now)
		end
		onArcade(player, if paid then score :: number else 0, now - began)
	end)

	task.spawn(function()
		while true do
			task.wait(1)
			for _, player in driversOnBelts() do
				if isReady(player) then
					pcall(onCarBelt, player)
				end
			end
			for _, player in Players:GetPlayers() do
				local root = rootOf(player)
				if root and isReady(player) and inLounge(root, top) then
					local s = (seconds[player] or 0) + 1
					if s >= WindConfig.AFK_PAY_S then
						s = 0
						local ok, err = pcall(function()
							onAfk(player, WindConfig.AFK_PAY_S)
						end)
						if not ok then
							warn("[AfkService] Fehler:", err)
						end
					end
					seconds[player] = s
					player:SetAttribute("AfkLeft", WindConfig.AFK_PAY_S - s)
				elseif seconds[player] then
					seconds[player] = nil
					player:SetAttribute("AfkLeft", nil)
					player:SetAttribute("AfkLast", nil)
				end
			end
		end
	end)
end

return AfkService

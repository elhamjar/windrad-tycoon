--!strict
-- CarService (M13): kostenlose Mietautos an den Ständen (PlotLayout.carStands, Optik in TownBuilder).
-- SpawnCar(stand): Rate-Limit → Ganzzahl im Bereich → Figur lebt und steht am Stand (CAR_STAND_REACH) →
-- altes Auto des Spielers weg, neues auf einen freien Platz am Stand, Spieler auf den Fahrersitz.
-- Je Spieler höchstens ein Auto. Gefahren wird auf dem Client des Besitzers (Netzwerkbesitz, CarController);
-- den Fahrersitz darf nur der Besitzer nehmen (Beifahrersitz ist nur Optik). Leere Autos verschwinden nach CAR_IDLE_S,
-- Autos im Wasser oder unter dem Land sofort. Kollisionsgruppen: Autos fahren durch Figuren (niemand wird umgefahren).

local Players = game:GetService("Players")
local PhysicsService = game:GetService("PhysicsService")
local Workspace = game:GetService("Workspace")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local WindConfig = require(Shared.Config.WindConfig)
local PlotLayout = require(Shared.PlotLayout)
local Remotes = require(Shared.Remotes)

local CarBuilder = require(script.Parent.CarBuilder)
local DataService = require(script.Parent.DataService)
local RateLimiter = require(script.Parent.RateLimiter)

local CarService = {}

CarService.CARS = "Cars"
CarService.CHARACTERS = "Characters"

type Entry = { model: Model, idleSince: number? }

local cars: { [Player]: Entry } = {}

local function isInt(v: unknown): boolean
	return type(v) == "number" and v == v and v % 1 == 0 and math.abs(v) < 1e15
end

-- Figurenteile in die Gruppe „Characters“ (auch NPCs nutzen das, siehe NpcService)
function CarService.markCharacter(model: Instance)
	local function mark(d: Instance)
		if d:IsA("BasePart") then
			d.CollisionGroup = CarService.CHARACTERS
		end
	end
	for _, d in model:GetDescendants() do
		mark(d)
	end
	model.DescendantAdded:Connect(mark)
end

local function remove(player: Player)
	local entry = cars[player]
	cars[player] = nil
	if entry then
		entry.model:Destroy()
	end
end

-- Freier Platz am Stand: nach rechts versetzt, falls dort schon ein Auto steht
local function freeSpot(x: number, z: number, top: number): CFrame?
	local params = OverlapParams.new()
	params.CollisionGroup = CarService.CARS
	for k = 0, 3 do
		local cf = CFrame.new(x + k * 7, top + 0.2, z)
		local hits = Workspace:GetPartBoundsInBox(cf * CFrame.new(0, 2.5, 0), Vector3.new(6, 4, 11), params)
		local blocked = false
		for _, hit in hits do
			if hit.CollisionGroup == CarService.CARS then
				blocked = true
				break
			end
		end
		if not blocked then
			return cf
		end
	end
	return nil
end

function CarService.init(top: number)
	for _, group in { CarService.CARS, CarService.CHARACTERS } do
		if not PhysicsService:IsCollisionGroupRegistered(group) then
			PhysicsService:RegisterCollisionGroup(group)
		end
	end
	PhysicsService:CollisionGroupSetCollidable(CarService.CARS, CarService.CHARACTERS, false)
	local function watch(player: Player)
		if player.Character then
			CarService.markCharacter(player.Character)
		end
		player.CharacterAdded:Connect(CarService.markCharacter)
	end
	for _, player in Players:GetPlayers() do
		watch(player)
	end
	Players.PlayerAdded:Connect(watch)

	local folder = Instance.new("Folder")
	folder.Name = "Cars"
	folder.Parent = Workspace
	local stands = PlotLayout.carStands()
	local notify = Remotes.event("Notify")
	local limiter = RateLimiter.new(1, 1 / WindConfig.CAR_SPAWN_COOLDOWN_S)

	Remotes.event("SpawnCar").OnServerEvent:Connect(function(player: Player, index: unknown)
		if not limiter:allow(player) or not isInt(index) then
			return
		end
		local stand = stands[index :: number]
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if not stand or not root or not root:IsA("BasePart") or not humanoid or humanoid.Health <= 0 then
			return
		end
		local at = Vector3.new(stand.x, root.Position.Y, stand.z)
		if (root.Position - at).Magnitude > WindConfig.CAR_STAND_REACH then
			return
		end
		remove(player)
		local spot = freeSpot(stand.x, stand.z, top)
		if not spot then
			notify:FireClient(player, "All parking spots are taken. Try again in a moment.", "info")
			return
		end
		local model = CarBuilder.build(spot, CarBuilder.COLORS[player.UserId % #CarBuilder.COLORS + 1], true)
		model.Name = player.Name .. "_Car"
		model:SetAttribute("OwnerUserId", player.UserId)
		for _, d in model:GetDescendants() do
			if d:IsA("BasePart") then
				d.CollisionGroup = CarService.CARS
			end
		end
		model.Parent = folder
		local skid = model.PrimaryPart :: BasePart
		skid:SetNetworkOwner(player)
		local entry: Entry = { model = model, idleSince = os.clock() }
		cars[player] = entry
		local seat = model:FindFirstChild("DriverSeat") :: VehicleSeat
		local lv = skid:FindFirstChildOfClass("LinearVelocity") :: LinearVelocity
		local av = skid:FindFirstChildOfClass("AngularVelocity") :: AngularVelocity
		seat:GetPropertyChangedSignal("Occupant"):Connect(function()
			local occupant = seat.Occupant
			if occupant and Players:GetPlayerFromCharacter(occupant.Parent) ~= player then
				local weld = seat:FindFirstChild("SeatWeld")
				if weld then
					weld:Destroy() -- fremder Fahrer: sofort wieder runter
				end
				occupant.Jump = true
				return
			end
			entry.idleSince = if occupant then nil else os.clock()
			if not occupant then
				lv.VectorVelocity = Vector3.zero
				av.AngularVelocity = Vector3.zero
			end
		end)
		seat:Sit(humanoid)
	end)

	DataService.onLeaving(remove)

	task.spawn(function()
		while true do
			task.wait(2)
			local now = os.clock()
			for player, entry in cars do
				local skid = entry.model.PrimaryPart
				if not entry.model.Parent or not skid then
					cars[player] = nil
				elseif skid.Position.Y < top - 2.5 then
					remove(player)
					notify:FireClient(player, "Your car went for a swim. Grab a new one at a car stand.", "info")
				elseif entry.idleSince and now - entry.idleSince > WindConfig.CAR_IDLE_S then
					remove(player)
				end
			end
		end
	end)
end

return CarService

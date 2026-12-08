--!strict
-- CarController (M13): Mietautos. Prompt am Stand (Attribut CarStand) → SpawnCar(stand); der Server setzt den Spieler
-- auf den Fahrersitz und gibt ihm den Netzwerkbesitz. Solange der eigene Humanoid im „DriverSeat“ sitzt, stellt
-- dieser Client LinearVelocity/AngularVelocity der Kufe nach CarDrive (Gas/Lenkung aus VehicleSeat: Tastatur,
-- Gamepad, Touch-Stick). Fährt das Auto gegen etwas, übernimmt das Tempo die echte Geschwindigkeit (kein Aufladen).

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local RunService = game:GetService("RunService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local CarDrive = require(Shared.CarDrive)
local Remotes = require(Shared.Remotes)

local CarController = {}

function CarController.start()
	local player = Players.LocalPlayer
	local spawnCar = Remotes.event("SpawnCar")
	ProximityPromptService.PromptTriggered:Connect(function(prompt: ProximityPrompt, who: Player)
		local stand = prompt:GetAttribute("CarStand")
		if who == player and type(stand) == "number" then
			spawnCar:FireServer(stand)
		end
	end)

	local HOVER = 0.6 -- wie im CarBuilder: Kufenmitte über dem Boden
	local ray = RaycastParams.new()
	ray.FilterType = Enum.RaycastFilterType.Exclude
	ray.CollisionGroup = "Cars" -- ignoriert Figuren (Gruppe „Characters“)
	ray.IgnoreWater = true
	local speed = 0
	RunService.Heartbeat:Connect(function(dt: number)
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local seat = humanoid and humanoid.SeatPart
		if not seat or not seat:IsA("VehicleSeat") or seat.Name ~= "DriverSeat" then
			speed = 0
			return
		end
		local car = seat.Parent
		local skid = car and car:IsA("Model") and car.PrimaryPart
		local lv = skid and skid:FindFirstChildOfClass("LinearVelocity")
		local av = skid and skid:FindFirstChildOfClass("AngularVelocity")
		if not skid or not lv or not av then
			return
		end
		local look = skid.CFrame.LookVector
		local forward = Vector3.new(look.X, 0, look.Z)
		if forward.Magnitude < 0.1 then
			return
		end
		forward = forward.Unit
		local actual = skid.AssemblyLinearVelocity:Dot(forward)
		if math.abs(actual) + 6 < math.abs(speed) then
			speed = actual -- gegen eine Wand oder ein anderes Auto gefahren
		end
		speed = CarDrive.step(speed, seat.ThrottleFloat, dt)
		-- Schwebehöhe: Kufenmitte HOVER über dem Boden; ohne Boden (Meer, Kante) fällt das Auto
		ray.FilterDescendantsInstances = { car :: Instance }
		local hit = workspace:Raycast(skid.Position + Vector3.new(0, 3, 0), Vector3.new(0, -12, 0), ray)
		local vy = if hit then math.clamp((hit.Position.Y + HOVER - skid.Position.Y) * 10, -40, 25) else -40
		lv.VectorVelocity = forward * speed + Vector3.new(0, vy, 0)
		av.AngularVelocity = Vector3.new(0, CarDrive.yawRate(speed, seat.SteerFloat), 0)
	end)
end

return CarController

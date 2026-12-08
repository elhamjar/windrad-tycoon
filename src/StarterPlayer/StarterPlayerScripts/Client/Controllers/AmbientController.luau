--!strict
-- AmbientController: dreht die Deko-Rotoren der Stadt nur lokal (Tag „Spin“ aus TownBuilder: Model mit verankertem
-- „Hub“, Teile angeschweißt). Drehung um die Hub-Achse lokal Z mit Attribut SpinSpeed (rad/s), skaliert mit dem
-- Workspace-Wind; nur in Sichtweite (SPIN_VIEW), damit ferne Rotoren nichts kosten.

local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local AmbientController = {}

local SPIN_VIEW = 1200

type Spin = { hub: BasePart, base: CFrame, speed: number, angle: number }

local spins: { [Instance]: Spin } = {}

local function add(model: Instance)
	task.spawn(function()
		local hub = model:WaitForChild("Hub", 10) -- Teile können nach dem Tag ankommen
		if hub and hub:IsA("BasePart") and model.Parent then
			local speed = model:GetAttribute("SpinSpeed")
			spins[model] = { hub = hub, base = hub.CFrame, speed = if type(speed) == "number" then speed else 1,
				angle = math.random() * math.pi * 2 }
		end
	end)
end

function AmbientController.start()
	for _, model in CollectionService:GetTagged("Spin") do
		add(model)
	end
	CollectionService:GetInstanceAddedSignal("Spin"):Connect(add)
	CollectionService:GetInstanceRemovedSignal("Spin"):Connect(function(model: Instance)
		spins[model] = nil
	end)
	RunService.RenderStepped:Connect(function(dt: number)
		local camera = Workspace.CurrentCamera
		if not camera then
			return
		end
		local eye = camera.CFrame.Position
		local wind = Workspace:GetAttribute("Wind")
		local gust = if type(wind) == "number" then math.clamp(wind / 10, 0.3, 1.6) else 1
		for _, s in spins do
			if (s.base.Position - eye).Magnitude < SPIN_VIEW then
				s.angle = (s.angle + dt * s.speed * gust) % (math.pi * 2)
				s.hub.CFrame = s.base * CFrame.Angles(0, 0, s.angle)
			end
		end
	end)
end

return AmbientController

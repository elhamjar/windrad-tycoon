--!strict
-- RotorController: dreht die Rotoren nur lokal (Hub.CFrame; die Blätter sind angeschweißt).
-- Tempo nach PowerCurve.spinFactor des Besitzers (dessen ParkWind, sonst Workspace-Wind; Turm hebt den Nabenwind,
-- Rotor senkt den Nennwind), mit Trägheit (ROTOR_INERTIA_S); bei Stopped läuft der Rotor aus.
-- Nur in Sichtweite: eigene bis ROTOR_VIEW_OWN, fremde bis ROTOR_VIEW_OTHER, höchstens ROTOR_MAX_SPINNING.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local WindConfig = require(Shared.Config.WindConfig)
local PowerCurve = require(Shared.PowerCurve)

local RotorController = {}

-- owner wird einmal ermittelt: Turbinen werden bei Plot-Freigabe zerstört, der Besitzer wechselt also nie.
type Rotor = { model: Model, hub: BasePart, base: CFrame, angle: number, speed: number, owner: Player? }

local rotors: { [Model]: Rotor } = {}

local function ownerOf(model: Model): Player?
	local plot = model.Parent and model.Parent.Parent
	local userId = plot and plot:GetAttribute("OwnerUserId")
	return if type(userId) == "number" and userId ~= 0 then Players:GetPlayerByUserId(userId) else nil
end

local function add(model: Instance)
	if not model:IsA("Model") then
		return
	end
	task.spawn(function()
		local hub = model:WaitForChild("Hub", 10) -- Teile können nach dem Tag ankommen
		if hub and hub:IsA("BasePart") and model.Parent then
			rotors[model] = { model = model, hub = hub, base = hub.CFrame, angle = 0, speed = 0, owner = ownerOf(model) }
		end
	end)
end

function RotorController.start()
	local me = Players.LocalPlayer
	for _, model in CollectionService:GetTagged("Turbine") do
		add(model)
	end
	CollectionService:GetInstanceAddedSignal("Turbine"):Connect(add)
	CollectionService:GetInstanceRemovedSignal("Turbine"):Connect(function(model: Instance)
		rotors[model :: Model] = nil
	end)

	RunService.RenderStepped:Connect(function(dt: number)
		local camera = Workspace.CurrentCamera
		if not camera then
			return
		end
		local eye = camera.CFrame.Position
		local wind = Workspace:GetAttribute("Wind")
		local globalWind = if type(wind) == "number" then wind else 0
		local sfByOwner: { [Player]: number } = {}
		local ease = 1 - math.exp(-dt / WindConfig.ROTOR_INERTIA_S)
		local spinning = 0
		-- zwei Durchgänge: eigene Rotoren zuerst, damit die Obergrenze nie die eigenen stehen lässt
		for pass = 1, 2 do
			for model, rotor in rotors do
				if spinning >= WindConfig.ROTOR_MAX_SPINNING then
					break
				end
				if rotor.owner == nil or rotor.owner.Parent == nil then
					rotor.owner = ownerOf(model) -- selten: Besitzer war beim Hinzufügen noch nicht auflösbar
				end
				local owner = rotor.owner
				if owner == nil or (owner == me) ~= (pass == 1) then
					continue
				end
				local range = if pass == 1 then WindConfig.ROTOR_VIEW_OWN else WindConfig.ROTOR_VIEW_OTHER
				if (rotor.base.Position - eye).Magnitude > range then
					continue
				end
				local sf = sfByOwner[owner]
				if sf == nil then
					-- Wind am Park des Besitzers: geschützte Parks drehen im Sturm weiter
					local parkWind = owner:GetAttribute("ParkWind")
					sf = PowerCurve.spinFactor(if type(parkWind) == "number" then parkWind else globalWind, tonumber(owner:GetAttribute("Rotor")) or 0,
						tonumber(owner:GetAttribute("Tower")) or 0, tonumber(owner:GetAttribute("CutOut")))
					sfByOwner[owner] = sf
				end
				-- Trägheit: Rotor läuft weich hoch und aus (auch beim Abschalten, Defekt oder Sturm)
				local target = if model:GetAttribute("Stopped") == true then 0 else WindConfig.ROTOR_SPIN_MAX * sf
				rotor.speed += (target - rotor.speed) * ease
				if rotor.speed > 0.01 then
					spinning += 1
					rotor.angle = (rotor.angle + dt * rotor.speed) % (math.pi * 2)
					rotor.hub.CFrame = rotor.base * CFrame.Angles(0, 0, rotor.angle)
				end
			end
		end
	end)
end

return RotorController

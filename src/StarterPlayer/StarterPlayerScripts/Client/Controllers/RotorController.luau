--!strict
-- RotorController: dreht die Rotoren nur lokal (Hub.CFrame; die Blätter sind angeschweißt).
-- Tempo nach powerFactor des Besitzers (dessen ParkWind, sonst Workspace-Wind; Rotor/Turm-Stufe), still bei Stopped.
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
type Rotor = { model: Model, hub: BasePart, base: CFrame, angle: number, owner: Player? }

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
			rotors[model] = { model = model, hub = hub, base = hub.CFrame, angle = 0, owner = ownerOf(model) }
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
		local pfByOwner: { [Player]: number } = {}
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
				if (rotor.base.Position - eye).Magnitude > range or model:GetAttribute("Stopped") == true then
					continue
				end
				local pf = pfByOwner[owner]
				if pf == nil then
					-- Wind am Park des Besitzers: geschützte Parks drehen im Sturm weiter
					local parkWind = owner:GetAttribute("ParkWind")
					pf = PowerCurve.turbinePf(if type(parkWind) == "number" then parkWind else globalWind, tonumber(owner:GetAttribute("Rotor")) or 0,
						tonumber(owner:GetAttribute("Tower")) or 0, tonumber(owner:GetAttribute("CutOut")))
					pfByOwner[owner] = pf
				end
				if pf > 0 then
					spinning += 1
					rotor.angle = (rotor.angle + dt * WindConfig.ROTOR_SPIN_MAX * pf) % (math.pi * 2)
					rotor.hub.CFrame = rotor.base * CFrame.Angles(0, 0, rotor.angle)
				end
			end
		end
	end)
end

return RotorController

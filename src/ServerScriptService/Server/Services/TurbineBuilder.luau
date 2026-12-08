--!strict
-- TurbineBuilder: eine Turbine aus 8 Teilen (Budget ≤ 12): Fundament, Turm, Gondel, Statuslicht,
-- Rotor = Nabe (verankert) + 3 Blätter, fest verschweißt. Der Server bewegt den Rotor nie;
-- der Client dreht ihn lokal über Hub.CFrame (RotorController). Rotorachse = lokale Z-Achse (zum Meer).
-- Tag „Turbine“, Attribut Stopped (defekt oder in Reparatur).

local CollectionService = game:GetService("CollectionService")

local TurbineBuilder = {}

local TOWER_TOP = 37
local HUB_Y = TOWER_TOP + 1.5
local BLADE_LENGTH = 10

TurbineBuilder.COLOR_OK = Color3.fromRGB(80, 200, 120)
TurbineBuilder.COLOR_WORN = Color3.fromRGB(255, 180, 60)
TurbineBuilder.COLOR_DOWN = Color3.fromRGB(230, 60, 60)
TurbineBuilder.COLOR_REPAIR = Color3.fromRGB(80, 160, 255)

local WHITE = Color3.fromRGB(235, 238, 240)

local function part(model: Model, name: string, size: Vector3, cframe: CFrame, props: { [string]: any }?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = cframe
	p.Color = WHITE
	p.Material = Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if props then
		for key, value in props do
			(p :: any)[key] = value
		end
	end
	p.Parent = model
	return p
end

-- base: Fußpunkt auf der Meeresoberfläche (y = 0), ausgerichtet wie die Welt.
function TurbineBuilder.build(index: number, base: CFrame, parent: Instance): Model
	local model = Instance.new("Model")
	model.Name = "Turbine" .. index
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	model:SetAttribute("Index", index)
	model:SetAttribute("Stopped", false)

	part(model, "Foundation", Vector3.new(4.5, 6, 4.5), base, { Color = Color3.fromRGB(230, 190, 40) })
	part(model, "Tower", Vector3.new(TOWER_TOP - 3, 2.2, 2.2),
		base * CFrame.new(0, (TOWER_TOP + 3) / 2, 0) * CFrame.Angles(0, 0, math.rad(90)), { Shape = Enum.PartType.Cylinder })
	model.PrimaryPart = part(model, "Nacelle", Vector3.new(3, 3, 6), base * CFrame.new(0, HUB_Y, 1))
	part(model, "Light", Vector3.new(1, 1, 1), base * CFrame.new(0, HUB_Y + 1.8, -1.5), {
		Shape = Enum.PartType.Ball,
		Material = Enum.Material.Neon,
		Color = TurbineBuilder.COLOR_OK,
		CanCollide = false,
	})

	local hub = part(model, "Hub", Vector3.new(2.4, 2.4, 2.4), base * CFrame.new(0, HUB_Y, 4.6), { Shape = Enum.PartType.Ball })
	for i = 0, 2 do
		local blade = part(model, "Blade", Vector3.new(1.4, BLADE_LENGTH, 0.4),
			hub.CFrame * CFrame.Angles(0, 0, i * math.pi * 2 / 3) * CFrame.new(0, 1 + BLADE_LENGTH / 2, 0),
			{ Anchored = false, CanCollide = false, CanTouch = false, CanQuery = false, CastShadow = false, Massless = true })
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = hub
		weld.Part1 = blade
		weld.Parent = blade
	end

	CollectionService:AddTag(model, "Turbine")
	model.Parent = parent
	return model
end

-- M8: Lackierung (WindConfig.SKINS) auf Turm, Gondel, Nabe, Blätter und Fundament; Attribut Skin verhindert Doppelarbeit.
function TurbineBuilder.paint(model: Model, skin: { id: string, body: Color3, blade: Color3, base: Color3, shine: number? })
	if model:GetAttribute("Skin") == skin.id then
		return
	end
	model:SetAttribute("Skin", skin.id)
	for _, p in model:GetChildren() do
		if p:IsA("BasePart") and p.Name ~= "Light" then
			p.Color = if p.Name == "Blade" then skin.blade elseif p.Name == "Foundation" then skin.base else skin.body
			p.Reflectance = skin.shine or 0
		end
	end
end

-- Statusfarbe: ausgefallen rot, in Reparatur blau, verschlissen (< 40 %) gelb, sonst grün.
function TurbineBuilder.setStatus(model: Model, cond: number, down: boolean, repairing: boolean)
	local stopped = down or repairing
	if model:GetAttribute("Stopped") ~= stopped then
		model:SetAttribute("Stopped", stopped)
	end
	local color = if repairing then TurbineBuilder.COLOR_REPAIR
		elseif down then TurbineBuilder.COLOR_DOWN
		elseif cond < 40 then TurbineBuilder.COLOR_WORN
		else TurbineBuilder.COLOR_OK
	local light = model:FindFirstChild("Light") :: BasePart?
	if light and light.Color ~= color then
		light.Color = color
	end
end

return TurbineBuilder

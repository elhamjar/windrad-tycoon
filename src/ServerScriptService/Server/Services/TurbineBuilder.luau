--!strict
-- TurbineBuilder: eine Turbine aus 11 Teilen (Budget ≤ 12): Fundament, Turm (2 Zylinder), Gondel, Statuslicht, 2 Gefahrenfeuer,
-- Rotor = Nabe (verankert) + 3 Keilblätter, fest verschweißt. Der Server bewegt den Rotor nie;
-- der Client dreht ihn lokal über Hub.CFrame (RotorController). Rotorachse = lokale Z-Achse (zum Meer).
-- Tag „Turbine“, Attribut Stopped (defekt oder in Reparatur).

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local TurbineBuilder = {}

local TOWER_TOP = 37
local HUB_Y = TOWER_TOP + 1.5
local BLADE_LENGTH = 10

TurbineBuilder.COLOR_OK = Color3.fromRGB(80, 200, 120)
TurbineBuilder.COLOR_WORN = Color3.fromRGB(255, 180, 60)
TurbineBuilder.COLOR_DOWN = Color3.fromRGB(230, 60, 60)
TurbineBuilder.COLOR_REPAIR = Color3.fromRGB(80, 160, 255)

local WHITE = Color3.fromRGB(235, 238, 240)

local function part(model: Model, name: string, size: Vector3, cframe: CFrame, props: { [string]: any }?, class: string?): Part
	local p = Instance.new(class or "Part") :: Part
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

-- M11: Blender-Modell (assets/blender/make_turbine.py). Nach dem Import in Studio als
-- ReplicatedStorage/Assets/TurbineMeshes (Model mit MeshParts Body, Hub, Blades; Pivot = Ursprung aus Blender)
-- gespeichert, ersetzt es Turm, Gondel, Nabe und Blätter. Fehlt es, baut build() weiter aus Parts.
-- MESH_YAW: Drehung um die Hochachse, falls der Import den Rotor nicht zum Meer (+Z) zeigen lässt.
local MESH_YAW = 180
local MESH_HUB_FWD = 3.6 -- Rotormitte vor der Turmachse (wie HUB_FWD im Blender-Skript)
type MeshSet = { body: MeshPart, hub: MeshPart, blades: MeshPart }

local function meshSet(): MeshSet?
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local set = assets and assets:FindFirstChild("TurbineMeshes")
	local body = set and set:FindFirstChild("Body", true)
	local hub = set and set:FindFirstChild("Hub", true)
	local blades = set and set:FindFirstChild("Blades", true)
	if body and body:IsA("MeshPart") and hub and hub:IsA("MeshPart") and blades and blades:IsA("MeshPart") then
		return { body = body, hub = hub, blades = blades }
	end
	return nil
end

-- Nachtkennzeichnung wie an echten Anlagen: rotes Gefahrenfeuer auf dem Gondeldach und ein Feuerring am Turm.
-- Gebaut „aus“ (dunkel); NightController schaltet nachts im Takt (Tag „AviationLight“). paint() lässt sie aus.
local LIGHT_OFF = Color3.fromRGB(70, 16, 16)
local function aviationLights(model: Model, base: CFrame, roofY: number, ringDiameter: number)
	local beacon = part(model, "Beacon", Vector3.new(0.6, 0.6, 0.6), base * CFrame.new(0, roofY + 0.3, 0.6),
		{ Shape = Enum.PartType.Ball, Color = LIGHT_OFF, CanCollide = false, CanTouch = false, CanQuery = false, CastShadow = false })
	local ring = part(model, "TowerLight", Vector3.new(0.3, ringDiameter, ringDiameter),
		base * CFrame.new(0, 20, 0) * CFrame.Angles(0, 0, math.rad(90)),
		{ Shape = Enum.PartType.Cylinder, Color = LIGHT_OFF, CanCollide = false, CanTouch = false, CanQuery = false, CastShadow = false })
	CollectionService:AddTag(beacon, "AviationLight")
	CollectionService:AddTag(ring, "AviationLight")
end

local function placeMesh(model: Model, template: MeshPart, name: string, pivot: CFrame, anchored: boolean): MeshPart
	local m = template:Clone()
	m.Name = name
	m.Anchored = anchored
	m.CanCollide, m.CanTouch, m.CanQuery = false, false, false
	m.Massless = true
	m.Color = WHITE
	m.Material = Enum.Material.SmoothPlastic
	m:PivotTo(pivot * CFrame.Angles(0, math.rad(MESH_YAW), 0))
	m.Parent = model
	return m
end

-- 6 Teile: Fundament (schon gebaut), Turm+Gondel (Mesh), Licht, Nabe (unsichtbarer Drehpunkt), Spinner, Blätter.
-- Der Drehpunkt bleibt ein Part, damit RotorController unabhängig von der Mesh-Ausrichtung um lokal Z dreht.
local function buildFromMeshes(model: Model, base: CFrame, parent: Instance, meshes: MeshSet): Model
	model.PrimaryPart = placeMesh(model, meshes.body, "Tower", base * CFrame.new(0, 3, 0), true)
	part(model, "Light", Vector3.new(0.8, 0.8, 0.8), base * CFrame.new(0, HUB_Y + 1.9, -2.5), {
		Shape = Enum.PartType.Ball, Material = Enum.Material.Neon, Color = TurbineBuilder.COLOR_OK,
		CanCollide = false, CanTouch = false, CastShadow = false,
	})
	aviationLights(model, base, HUB_Y + 1.25, 2.15) -- Blender: Gondeldach HUB_Y + 1.25, Turm Ø ≈ 2.0 bei y = 20
	local hub = part(model, "Hub", Vector3.new(0.4, 0.4, 0.4), base * CFrame.new(0, HUB_Y, MESH_HUB_FWD),
		{ Transparency = 1, CanCollide = false, CanTouch = false, CanQuery = false, CastShadow = false })
	local rotorParts: { [string]: MeshPart } = { Spinner = meshes.hub, Blade = meshes.blades }
	for name, template in rotorParts do
		local m = placeMesh(model, template, name, hub.CFrame, false)
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = hub
		weld.Part1 = m
		weld.Parent = m
	end
	CollectionService:AddTag(model, "Turbine")
	model.Parent = parent
	return model
end

-- base: Fußpunkt auf der Meeresoberfläche (y = 0), ausgerichtet wie die Welt.
function TurbineBuilder.build(index: number, base: CFrame, parent: Instance): Model
	local model = Instance.new("Model")
	model.Name = "Turbine" .. index
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	model:SetAttribute("Index", index)
	model:SetAttribute("Stopped", false)

	-- 9 Teile: Fundament, Turm (2 Zylinder, nach oben schlanker), Gondel, Licht, Nabe, 3 Blätter.
	local UPRIGHT = CFrame.Angles(0, 0, math.rad(90)) -- Zylinderachse (lokal X) nach oben
	-- Monopile bis zum Meeresgrund (WorldBuilder.SEABED), sonst schwebt er im Terrain-Wasser
	part(model, "Foundation", Vector3.new(17, 5.6, 5.6), base * CFrame.new(0, -6, 0) * UPRIGHT,
		{ Shape = Enum.PartType.Cylinder, Color = Color3.fromRGB(226, 196, 70), CanTouch = false })
	local meshes = meshSet()
	if meshes then
		return buildFromMeshes(model, base, parent, meshes)
	end
	local lowerLen, upperLen = 20, TOWER_TOP - 23
	part(model, "Tower", Vector3.new(lowerLen, 2.4, 2.4), base * CFrame.new(0, 3 + lowerLen / 2, 0) * UPRIGHT,
		{ Shape = Enum.PartType.Cylinder, CanTouch = false, CastShadow = false })
	part(model, "TowerTop", Vector3.new(upperLen, 1.7, 1.7), base * CFrame.new(0, 23 + upperLen / 2, 0) * UPRIGHT,
		{ Shape = Enum.PartType.Cylinder, CanTouch = false, CanCollide = false })
	-- Gondel: liegender Zylinder entlang Z (zum Meer)
	model.PrimaryPart = part(model, "Nacelle", Vector3.new(6, 2.6, 2.6), base * CFrame.new(0, HUB_Y, 1) * CFrame.Angles(0, math.rad(90), 0),
		{ Shape = Enum.PartType.Cylinder, CanTouch = false, CanCollide = false })
	part(model, "Light", Vector3.new(0.8, 0.8, 0.8), base * CFrame.new(0, HUB_Y + 1.7, -1.5), {
		Shape = Enum.PartType.Ball,
		Material = Enum.Material.Neon,
		Color = TurbineBuilder.COLOR_OK,
		CanCollide = false,
		CanTouch = false,
		CastShadow = false,
	})
	aviationLights(model, base, HUB_Y + 1.3, 2.55)

	local hub = part(model, "Hub", Vector3.new(2.4, 2.4, 2.4), base * CFrame.new(0, HUB_Y, 4.6),
		{ Shape = Enum.PartType.Ball, CanCollide = false, CanTouch = false, CanQuery = false, CastShadow = false })
	for i = 0, 2 do
		-- Keilblatt: Sehne an der Wurzel breit, Spitze schmal; Dicke entlang Nabenachse (Z)
		local blade = part(model, "Blade", Vector3.new(0.3, BLADE_LENGTH, 1.7),
			hub.CFrame * CFrame.Angles(0, 0, i * math.pi * 2 / 3) * CFrame.new(0, 1 + BLADE_LENGTH / 2, 0) * CFrame.Angles(0, math.rad(90), 0),
			{ Anchored = false, CanCollide = false, CanTouch = false, CanQuery = false, CastShadow = false, Massless = true }, "WedgePart")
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
	model:SetAttribute("Mut", nil) -- mutate() färbt die Blätter danach wieder
	for _, p in model:GetChildren() do
		if p:IsA("BasePart") and p.Name ~= "Light" and not CollectionService:HasTag(p, "AviationLight") then
			p.Color = if p.Name == "Blade" then skin.blade elseif p.Name == "Foundation" then skin.base else skin.body
			p.Reflectance = skin.shine or 0
		end
	end
end

-- M16: Mutation zeigen: Blätter leuchten in der Mutationsfarbe, Funken an der Nabe, Schild „RAINBOW ×8“ über der Gondel.
-- Ohne Mutation: Effekte weg, Lackierung wird beim nächsten paint() wieder aufgetragen. Attribut Mut gegen Doppelarbeit;
-- der Client spielt bei einer neuen Mutation einen Effekt ab (EventController) und lässt Rainbow-Blätter die Farbe wechseln.
function TurbineBuilder.mutate(model: Model, mut: { id: string, name: string, mul: number, color: Color3 }?)
	local id = if mut then mut.id else ""
	if (model:GetAttribute("Mut") or "") == id and model:GetAttribute("Mut") ~= nil then
		return
	end
	model:SetAttribute("Mut", id)
	for _, name in { "MutFx", "MutTag" } do
		local old = model:FindFirstChild(name, true)
		if old then
			old:Destroy()
		end
	end
	local hub = model:FindFirstChild("Hub") :: BasePart?
	for _, p in model:GetChildren() do
		if p:IsA("BasePart") and p.Name == "Blade" then
			if mut then
				p.Color = mut.color
				p.Material = Enum.Material.Neon
			elseif p.Material == Enum.Material.Neon then -- war mutiert: Lackierung neu auftragen lassen
				p.Material = Enum.Material.SmoothPlastic
				model:SetAttribute("Skin", nil)
			end
			if mut and mut.id == "rainbow" then
				CollectionService:AddTag(p, "RainbowBlade")
			else
				CollectionService:RemoveTag(p, "RainbowBlade")
			end
		end
	end
	if not mut or not hub then
		return
	end
	local fx = Instance.new("ParticleEmitter")
	fx.Name = "MutFx"
	fx.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	fx.Color = ColorSequence.new(mut.color)
	fx.LightEmission = 1
	fx.Size = NumberSequence.new(1.2, 0)
	fx.Lifetime = NumberRange.new(0.8, 1.4)
	fx.Rate = 6
	fx.Speed = NumberRange.new(2, 4)
	fx.SpreadAngle = Vector2.new(180, 180)
	fx.Parent = hub
	local tag = Instance.new("BillboardGui")
	tag.Name = "MutTag"
	tag.Size = UDim2.fromScale(12, 2.4)
	tag.StudsOffset = Vector3.new(0, 7, 0)
	tag.MaxDistance = 160
	tag.LightInfluence = 0
	local text = Instance.new("TextLabel")
	text.Size = UDim2.fromScale(1, 1)
	text.BackgroundTransparency = 1
	text.Font = Enum.Font.FredokaOne
	text.TextScaled = true
	text.Text = ("%s ×%s"):format(string.upper(mut.name), tostring(mut.mul))
	text.TextColor3 = mut.color
	text.TextStrokeTransparency = 0
	text.TextStrokeColor3 = Color3.fromRGB(20, 20, 30)
	text.Parent = tag
	tag.Parent = hub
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

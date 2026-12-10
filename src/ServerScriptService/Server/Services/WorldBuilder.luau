--!strict
-- WorldBuilder: Küste mit Land, Kai, Meer, Spawn und PLOT_COUNT Plots (Lage aus PlotLayout).
-- Je Plot ein Model mit Pad (PrimaryPart, Besitzerschild) und Ordner „Turbines“.
-- Attribute am Plot: PlotIndex, OwnerUserId (0 = frei).
-- Optik nur hier (kein Balancing): ruhige, gedeckte Palette, Beton/SmoothPlastic, wenig Dekor.

local Workspace = game:GetService("Workspace")
local Lighting = game:GetService("Lighting")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local WindConfig = require(Shared.Config.WindConfig)
local PlotLayout = require(Shared.PlotLayout)
local TownBuilder = require(script.Parent.TownBuilder)

local WorldBuilder = {}

WorldBuilder.LAND_TOP = 2 -- studs; Meeresoberfläche liegt bei y = 0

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

-- Dekor: nicht kollidierend, ohne Schatten, nicht abfragbar (günstig für Handys).
-- Budget: Plaza 1 + je Plot 9 (Trim, 4 Poller, 2 Masten, 2 Lampen) = 73 Teile.
local DECOR: { [string]: boolean } = { CanCollide = false, CanTouch = false, CanQuery = false, CastShadow = false }
local ACCENTS = {
	Color3.fromRGB(86, 142, 176), Color3.fromRGB(110, 160, 130), Color3.fromRGB(196, 160, 96), Color3.fromRGB(170, 120, 120),
	Color3.fromRGB(130, 120, 170), Color3.fromRGB(96, 156, 156), Color3.fromRGB(184, 140, 110), Color3.fromRGB(120, 140, 110),
}
local UPRIGHT = CFrame.Angles(0, 0, math.rad(90)) -- Zylinderachse (lokal X) zeigt nach oben
local STEEL = Color3.fromRGB(70, 78, 88)

local function decor(props: { [string]: any }, parent: Instance): Part
	for key, value in DECOR do
		if props[key] == nil then
			props[key] = value
		end
	end
	return part(props, parent)
end

local function buildDecor(x: number, i: number, parent: Instance)
	local top = WorldBuilder.LAND_TOP
	decor({
		Name = "Trim", Size = Vector3.new(40, 0.1, 1), Position = Vector3.new(x, top + 0.55, -5),
		Material = Enum.Material.SmoothPlastic, Color = ACCENTS[(i - 1) % #ACCENTS + 1],
	}, parent)
	for k = 1, 4 do -- Poller an der Kaikante
		decor({
			Name = "Bollard", Size = Vector3.new(1.2, 0.9, 0.9),
			CFrame = CFrame.new(x + (k - 2.5) * 10, top + 0.7, -1.4) * UPRIGHT,
			Shape = Enum.PartType.Cylinder, Material = Enum.Material.Metal, Color = STEEL,
		}, parent)
	end
	for _, side in { -1, 1 } do -- Laterne: Mast + Leuchtkugel (kein Licht-Objekt, keine Skripte)
		decor({
			Name = "LampPole", Size = Vector3.new(7, 0.5, 0.5),
			CFrame = CFrame.new(x + side * 17, top + 4, -22) * UPRIGHT,
			Shape = Enum.PartType.Cylinder, Material = Enum.Material.Metal, Color = STEEL,
		}, parent)
		decor({
			Name = "LampHead", Size = Vector3.new(1.2, 1.2, 1.2), Position = Vector3.new(x + side * 17, top + 7.8, -22),
			Shape = Enum.PartType.Ball, Material = Enum.Material.Neon, Color = Color3.fromRGB(255, 232, 190),
		}, parent)
	end
end

-- Fester Werkshof je Plot (12 Teile), Lage relativ zur Plotmitte x: Weg zur Straße, Betriebsgebäude (+22, −38),
-- Umspannwerk (−22, −40) mit Kabelgraben zum Kai, Anleger (+22) ins Wasser. Ausbauten je Stufe baut ParkVisuals.
local function buildYard(x: number, i: number, parent: Instance)
	local top = WorldBuilder.LAND_TOP
	local accent = ACCENTS[(i - 1) % #ACCENTS + 1]
	decor({ Name = "Path", Size = Vector3.new(4, 0.1, 80), Position = Vector3.new(x, top + 0.05, -64),
		Material = Enum.Material.Concrete, Color = Color3.fromRGB(196, 198, 196) }, parent)
	part({ Name = "OpsBuilding", Size = Vector3.new(16, 8, 10), Position = Vector3.new(x + 22, top + 4, -38),
		Material = Enum.Material.SmoothPlastic, Color = Color3.fromRGB(226, 228, 224) }, parent)
	decor({ Name = "OpsRoof", Size = Vector3.new(17, 0.6, 11), Position = Vector3.new(x + 22, top + 8.3, -38),
		Material = Enum.Material.Metal, Color = Color3.fromRGB(84, 92, 102) }, parent)
	decor({ Name = "OpsStripe", Size = Vector3.new(16.2, 1, 10.2), Position = Vector3.new(x + 22, top + 6.6, -38),
		Material = Enum.Material.SmoothPlastic, Color = accent }, parent)
	decor({ Name = "OpsDoor", Size = Vector3.new(3, 4.6, 0.2), Position = Vector3.new(x + 22, top + 2.3, -32.9),
		Material = Enum.Material.Metal, Color = STEEL }, parent)
	part({ Name = "Jetty", Size = Vector3.new(5, 0.5, 26), Position = Vector3.new(x + 22, top - 0.4, 12),
		Material = Enum.Material.WoodPlanks, Color = Color3.fromRGB(150, 120, 88) }, parent)
	decor({ Name = "JettyEdge", Size = Vector3.new(5.2, 0.2, 0.6), Position = Vector3.new(x + 22, top - 0.05, 24.7),
		Material = Enum.Material.SmoothPlastic, Color = Color3.fromRGB(240, 196, 40) }, parent)
	decor({ Name = "SubstationPad", Size = Vector3.new(22, 0.15, 14), Position = Vector3.new(x - 22, top + 0.08, -40),
		Material = Enum.Material.Pebble, Color = Color3.fromRGB(150, 150, 146) }, parent)
	for _, f in { { 0, -33, 22, 0.2 }, { 0, -47, 22, 0.2 }, { -11, -40, 0.2, 14 }, { 11, -40, 0.2, 14 } } do
		decor({ Name = "Fence", Size = Vector3.new(f[3], 3, f[4]), Position = Vector3.new(x - 22 + f[1], top + 1.5, f[2]),
			Material = Enum.Material.Metal, Color = Color3.fromRGB(150, 156, 160), Transparency = 0.55 }, parent)
	end
	decor({ Name = "CableTrench", Size = Vector3.new(1.2, 0.12, 27), Position = Vector3.new(x - 22, top + 0.06, -19.5),
		Material = Enum.Material.Asphalt, Color = Color3.fromRGB(60, 62, 66) }, parent)
end

-- Meer als Terrain-Wasser mit Sandgrund (Wellen, Spiegelung), Flachwasser vor dem Kai, Hügel als Horizont.
WorldBuilder.SEABED = -12
local function buildTerrain(width: number)
	local terrain = Workspace.Terrain
	-- Welt reicht seitlich 1500 über die Plots hinaus: kein sichtbarer Rand von Land, Meer und Hügeln (TownBuilder)
	local span = width + 3000
	terrain:FillBlock(CFrame.new(0, WorldBuilder.SEABED - 2, 600), Vector3.new(span, 4, 1200), Enum.Material.Sand)
	terrain:FillBlock(CFrame.new(0, WorldBuilder.SEABED / 2, 600), Vector3.new(span, -WorldBuilder.SEABED, 1200), Enum.Material.Water)
	terrain:FillBlock(CFrame.new(0, -8, 6), Vector3.new(width, 8, 12), Enum.Material.Sand)
	terrain:FillBlock(CFrame.new(0, -2, -770), Vector3.new(span, 8, 660), Enum.Material.Grass) -- Hinterland; Hügel baut TownBuilder
	-- Land neben dem Land-Teil: reicht 8 studs darunter, Oberkante 0.4 tiefer (keine Lücke, kein Flimmern an der Naht)
	local edge = math.min(width, 2048) / 2 -- Teile sind höchstens 2048 lang: das Land-Teil endet bei ±1024
	local sideW = span / 2 - edge + 8
	for _, side in { -1, 1 } do
		terrain:FillBlock(CFrame.new(side * (edge - 8 + sideW / 2), -2.2, -220), Vector3.new(sideW, 7.6, 440), Enum.Material.Grass)
	end
	terrain:SetMaterialColor(Enum.Material.Grass, Color3.fromRGB(112, 146, 100)) -- wie das Land-Teil, keine sichtbare Naht
	terrain.WaterColor = Color3.fromRGB(28, 96, 128)
	terrain.WaterTransparency = 0.3
	terrain.WaterReflectance = 0.6
	terrain.WaterWaveSize = 0.15
	terrain.WaterWaveSpeed = 10
end

-- Landschaft (nur Deko, ~480 Teile): Küstenstraße hinter den Werkshöfen, Bäume, Dünen, zwei Leuchttürme. Stadt: TownBuilder.
local function buildLandscape(width: number, parent: Folder)
	local top = WorldBuilder.LAND_TOP
	local scenery = Instance.new("Folder")
	scenery.Name = "Scenery"
	decor({ Name = "Road", Size = Vector3.new(width, 0.12, 10), Position = Vector3.new(0, top + 0.06, -110),
		Material = Enum.Material.Asphalt, Color = Color3.fromRGB(78, 80, 84) }, scenery)
	local function nearPlot(x: number): boolean
		for i = 1, WindConfig.PLOT_COUNT do
			if math.abs(x - PlotLayout.plotX(i)) < 52 then
				return true
			end
		end
		return false
	end
	local stands = PlotLayout.carStands()
	local function nearStand(x: number, z: number): boolean
		for _, s in stands do
			if math.abs(x - s.x - 9) < 24 and math.abs(z - s.z) < 14 then
				return true
			end
		end
		return false
	end
	local rng = Random.new(42)
	local trees = 0
	for _ = 1, 600 do
		if trees >= 260 then
			break
		end
		local x, z = rng:NextNumber(-width / 2 + 15, width / 2 - 15), rng:NextNumber(-436, -30)
		local blocked = math.abs(z + 110) < 10 or (z > -106 and nearPlot(x)) or (math.abs(x) < 70 and z > -106)
			or (math.abs(x) < 220 and z < -104) or math.abs(z + 470) < 12 or nearStand(x, z) -- Stadt, Stromtrasse, Autostände
		if not blocked then
			trees += 1
			local h = rng:NextNumber(4, 8)
			decor({ Name = "Trunk", Size = Vector3.new(h, 0.9, 0.9), CFrame = CFrame.new(x, top + h / 2, z) * UPRIGHT,
				Shape = Enum.PartType.Cylinder, Material = Enum.Material.Wood, Color = Color3.fromRGB(104, 78, 56) }, scenery)
			local d = rng:NextNumber(5, 9)
			decor({ Name = "Canopy", Size = Vector3.new(d, d, d), Position = Vector3.new(x, top + h + d * 0.3, z),
				Shape = Enum.PartType.Ball, Material = Enum.Material.Grass,
				Color = Color3.fromHSV(rng:NextNumber(0.24, 0.32), rng:NextNumber(0.4, 0.55), rng:NextNumber(0.42, 0.58)) }, scenery)
		end
	end
	for i = 0, WindConfig.PLOT_COUNT do -- Dünen zwischen den Plots und an beiden Enden
		local cx = PlotLayout.plotX(1) + (i - 0.5) * WindConfig.PLOT_PITCH
		for k = -1, 1 do
			local dune = decor({ Name = "Dune", Size = Vector3.new(rng:NextNumber(14, 22), 4, 9),
				Position = Vector3.new(cx + k * 40 + rng:NextNumber(-8, 8), top - 0.6, -13),
				Material = Enum.Material.Sand, Color = Color3.fromRGB(220, 206, 166) }, scenery)
			local mesh = Instance.new("SpecialMesh")
			mesh.MeshType = Enum.MeshType.Sphere
			mesh.Parent = dune
		end
	end
	for _, side in { -1, 1 } do -- Leuchttürme an den Kai-Enden
		local lx = side * (width / 2 - 30)
		decor({ Name = "Lighthouse", Size = Vector3.new(24, 5, 5), CFrame = CFrame.new(lx, top + 12, -4) * UPRIGHT,
			Shape = Enum.PartType.Cylinder, Material = Enum.Material.SmoothPlastic, Color = Color3.fromRGB(240, 240, 236), CanCollide = true }, scenery)
		for _, y in { 6, 16 } do
			decor({ Name = "Band", Size = Vector3.new(3, 5.2, 5.2), CFrame = CFrame.new(lx, top + y, -4) * UPRIGHT,
				Shape = Enum.PartType.Cylinder, Material = Enum.Material.SmoothPlastic, Color = Color3.fromRGB(196, 50, 44) }, scenery)
		end
		decor({ Name = "Lantern", Size = Vector3.new(3.4, 3.4, 3.4), Position = Vector3.new(lx, top + 25.5, -4),
			Shape = Enum.PartType.Ball, Material = Enum.Material.Neon, Color = Color3.fromRGB(255, 226, 150) }, scenery)
	end
	scenery.Parent = parent
end

local function effect(class: string): any
	local e: any = Lighting:FindFirstChildOfClass(class :: any) or Instance.new(class :: any)
	e.Parent = Lighting
	return e
end

-- Weiches, helles Tageslicht, leichter Dunst über dem Meer. Future-Licht (default.project.json): echte Spiegelungen
-- auf den PBR-Materialien (MaterialLibrary); schwache Geräte schalten von selbst auf einfachere Schatten zurück.
local function buildLighting()
	-- Technology ist für Skripte gesperrt: steht in default.project.json (Lighting.$properties)
	Lighting.ClockTime = 14
	Lighting.GeographicLatitude = 45
	Lighting.Brightness = 2.4
	Lighting.Ambient = Color3.fromRGB(120, 130, 142)
	Lighting.OutdoorAmbient = Color3.fromRGB(140, 150, 162)
	Lighting.ColorShift_Top = Color3.fromRGB(255, 244, 228)
	Lighting.EnvironmentDiffuseScale = 1
	Lighting.EnvironmentSpecularScale = 1
	Lighting.GlobalShadows = true
	Lighting.ShadowSoftness = 0.25
	local atmo = effect("Atmosphere")
	atmo.Density = 0.3
	atmo.Offset = 0.25
	atmo.Color = Color3.fromRGB(190, 206, 224)
	atmo.Decay = Color3.fromRGB(150, 170, 196)
	atmo.Glare = 0.1
	atmo.Haze = 1.4
	local bloom = effect("BloomEffect")
	bloom.Intensity = 0.25
	bloom.Size = 22
	bloom.Threshold = 1.1
	local cc = effect("ColorCorrectionEffect")
	cc.Saturation = 0.06
	cc.Contrast = 0.06
end

local function buildPlot(i: number, parent: Instance): Model
	local plot = Instance.new("Model")
	plot.Name = "Plot" .. i
	plot:SetAttribute("PlotIndex", i)
	plot:SetAttribute("OwnerUserId", 0)
	local x = PlotLayout.plotX(i)
	local pad = part({
		Name = "Pad",
		Size = Vector3.new(40, 0.5, 20),
		Position = Vector3.new(x, WorldBuilder.LAND_TOP + 0.25, -14),
		Material = Enum.Material.Concrete,
		Color = Color3.fromRGB(176, 180, 182),
	}, plot)
	plot.PrimaryPart = pad

	local board = Instance.new("BillboardGui")
	board.Name = "OwnerBoard"
	board.Size = UDim2.fromOffset(260, 48)
	board.StudsOffset = Vector3.new(0, 9, 0)
	board.MaxDistance = 400
	board.Parent = pad
	local label = Instance.new("TextLabel")
	label.Name = "OwnerLabel"
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.BuilderSansBold
	label.TextScaled = true
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextStrokeTransparency = 0.4
	label.Text = "Free Plot"
	label.Parent = board

	buildDecor(x, i, plot)
	buildYard(x, i, plot)
	local facilities = Instance.new("Folder") -- Ausbauten je Stufe (ParkVisuals)
	facilities.Name = "Facilities"
	facilities.Parent = plot
	local turbines = Instance.new("Folder")
	turbines.Name = "Turbines"
	turbines.Parent = plot
	plot.Parent = parent
	return plot
end

function WorldBuilder.build(): { Model }
	-- Die graue Template-Baseplate eines neuen Places (2048×16×2048, Oberkante y = 0) liegt genau auf
	-- Meereshöhe und überdeckt das Meer; sie und ihr SpawnLocation gehören nicht zur Welt.
	for _, name in { "Baseplate", "SpawnLocation" } do
		local template = Workspace:FindFirstChild(name)
		if template and template:IsA("BasePart") then
			template:Destroy()
		end
	end
	buildLighting()
	local world = Instance.new("Folder")
	world.Name = "World"
	local width = WindConfig.PLOT_COUNT * WindConfig.PLOT_PITCH + 400
	local top = WorldBuilder.LAND_TOP
	part({
		Name = "Land",
		-- endet 0.2 vor der Kaikante: gleiche Vorderfläche bei z = 0 flimmerte (Gras gegen Beton)
		Size = Vector3.new(width, 4, 439.8),
		Position = Vector3.new(0, top - 2, -220.1),
		Material = Enum.Material.Grass,
		Color = Color3.fromRGB(112, 146, 100),
	}, world)
	part({ -- Sandband hinter dem Kai
		Name = "Beach",
		Size = Vector3.new(width, 0.1, 10),
		Position = Vector3.new(0, top + 0.03, -11),
		Material = Enum.Material.Sand,
		Color = Color3.fromRGB(214, 202, 168),
	}, world)
	part({ -- Kai: Betonstreifen an der Küstenlinie, Oberkante y = 2.1
		Name = "Quay",
		Size = Vector3.new(width, 2, 6),
		Position = Vector3.new(0, top - 0.9, -3),
		Material = Enum.Material.Concrete,
		Color = Color3.fromRGB(168, 172, 176),
	}, world)
	part({ -- dunkle Kaikante
		Name = "QuayEdge",
		Size = Vector3.new(width, 0.3, 0.6),
		Position = Vector3.new(0, top + 0.2, -0.25), -- steht 0.05 vor dem Kai, keine gemeinsame Fläche
		Material = Enum.Material.Concrete,
		Color = Color3.fromRGB(96, 104, 112),
		CastShadow = false,
	}, world)
	buildTerrain(width) -- Meer: Terrain-Wasser, Oberfläche y = 0
	buildLandscape(width, world)
	TownBuilder.build(world, top, width) -- Stadt mit Marktplatz und Spawn, Hinterland

	local plotsFolder = Instance.new("Folder")
	plotsFolder.Name = "Plots"
	plotsFolder.Parent = world
	local plots = {}
	for i = 1, WindConfig.PLOT_COUNT do
		table.insert(plots, buildPlot(i, plotsFolder))
	end
	world.Parent = Workspace
	return plots
end

return WorldBuilder

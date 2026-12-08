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

local function effect(class: string): any
	local e: any = Lighting:FindFirstChildOfClass(class :: any) or Instance.new(class :: any)
	e.Parent = Lighting
	return e
end

-- Weiches, helles Tageslicht, leichter Dunst über dem Meer; ShadowMap, damit es auch auf Handys läuft.
local function buildLighting()
	-- Technology ist für Skripte gesperrt: steht in default.project.json (Lighting.$properties)
	Lighting.ClockTime = 14
	Lighting.GeographicLatitude = 45
	Lighting.Brightness = 2.4
	Lighting.Ambient = Color3.fromRGB(120, 130, 142)
	Lighting.OutdoorAmbient = Color3.fromRGB(140, 150, 162)
	Lighting.ColorShift_Top = Color3.fromRGB(255, 244, 228)
	Lighting.EnvironmentDiffuseScale = 0.6
	Lighting.EnvironmentSpecularScale = 0.5
	Lighting.GlobalShadows = true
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
		Size = Vector3.new(width, 4, 220),
		Position = Vector3.new(0, top - 2, -110),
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
		Position = Vector3.new(0, top + 0.2, -0.3),
		Material = Enum.Material.Concrete,
		Color = Color3.fromRGB(96, 104, 112),
		CastShadow = false,
	}, world)
	-- Einfache, begehbare Wasserfläche (kein Terrain): oben bei y = 0, reicht weit über die Plots hinaus
	part({
		Name = "Sea",
		Size = Vector3.new(width + 1200, 2, 1200),
		Position = Vector3.new(0, -1, 600),
		Material = Enum.Material.SmoothPlastic,
		Color = Color3.fromRGB(40, 108, 150),
		Reflectance = 0.15,
	}, world)
	part({ -- helles Flachwasser vor dem Kai
		Name = "Shallows",
		Size = Vector3.new(width, 0.1, 16),
		Position = Vector3.new(0, 0.03, 8),
		Material = Enum.Material.SmoothPlastic,
		Color = Color3.fromRGB(78, 156, 184),
		Reflectance = 0.1,
		CanCollide = false,
		CastShadow = false,
	}, world)
	local spawn = Instance.new("SpawnLocation")
	spawn.Anchored = true
	spawn.Neutral = true
	spawn.Size = Vector3.new(14, 1, 14)
	spawn.Position = Vector3.new(0, top + 0.5, -120)
	spawn.Material = Enum.Material.Concrete
	spawn.Color = Color3.fromRGB(150, 156, 160)
	spawn.Parent = world
	decor({ -- runder Platz um den Spawn (Tafel bei (0, 11, -150) bleibt frei)
		Name = "Plaza", Size = Vector3.new(0.2, 32, 32), CFrame = CFrame.new(0, top + 0.1, -120) * UPRIGHT,
		Shape = Enum.PartType.Cylinder, Material = Enum.Material.Concrete, Color = Color3.fromRGB(182, 186, 188),
	}, world)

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

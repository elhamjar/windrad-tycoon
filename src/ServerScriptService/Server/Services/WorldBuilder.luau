--!strict
-- WorldBuilder: Küste mit Land, Meer, Spawn und PLOT_COUNT Plots (Lage aus PlotLayout).
-- Je Plot ein Model mit Pad (PrimaryPart, Besitzerschild) und Ordner „Turbines“.
-- Attribute am Plot: PlotIndex, OwnerUserId (0 = frei).

local Workspace = game:GetService("Workspace")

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
		Color = Color3.fromRGB(190, 190, 185),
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
	local world = Instance.new("Folder")
	world.Name = "World"
	local width = WindConfig.PLOT_COUNT * WindConfig.PLOT_PITCH + 400
	part({
		Name = "Land",
		Size = Vector3.new(width, 4, 220),
		Position = Vector3.new(0, WorldBuilder.LAND_TOP - 2, -110),
		Material = Enum.Material.Grass,
		Color = Color3.fromRGB(96, 150, 72),
	}, world)
	part({
		Name = "Beach",
		Size = Vector3.new(width, 1, 8),
		Position = Vector3.new(0, WorldBuilder.LAND_TOP - 0.4, -2),
		Material = Enum.Material.Sand,
		Color = Color3.fromRGB(220, 205, 160),
	}, world)
	-- Einfache, begehbare Wasserfläche (kein Terrain): oben bei y = 0, reicht weit über die Plots hinaus
	part({
		Name = "Sea",
		Size = Vector3.new(width + 1200, 2, 1200),
		Position = Vector3.new(0, -1, 600),
		Material = Enum.Material.SmoothPlastic,
		Color = Color3.fromRGB(38, 104, 160),
		Reflectance = 0.1,
	}, world)
	local spawn = Instance.new("SpawnLocation")
	spawn.Anchored = true
	spawn.Neutral = true
	spawn.Size = Vector3.new(14, 1, 14)
	spawn.Position = Vector3.new(0, WorldBuilder.LAND_TOP + 0.5, -120)
	spawn.Parent = world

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

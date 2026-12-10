--!strict
-- TownBuilder: Windkraft-Städtchen „Breezeport“ hinter der Küstenstraße (z < −110) und das Hinterland.
-- Raster: Alleen x = ±62 und ±206, Querstraßen z = −218 und −326, Hintergasse z = −434; Land endet bei z = −440.
-- Mitte: Marktplatz (Spawn, Wind-Denkmal, Upgrade-Markthalle und 6 Stände mit ProximityPrompt), Mühlenpark,
-- Gemeinschafts-Windrad mit Solarfeld. Seiten: je 3 Häuserblöcke (Solardächer, Kleinwindräder, Windspiele).
-- Hinterland: Hochspannungsleitung (z = −470) und Onshore-Windräder auf Hügeln (z ≈ −600).
-- Mietauto-Stände (M13) an der Küstenstraße, Kiosk-Prompt mit Attribut CarStand (CarService/CarController).
-- Prompts tragen OpenPanel = "upgrades" und OpenTab (build/upkeep/market); das HUD öffnet das Panel lokal.
-- Drehende Deko: Model mit Tag „Spin“, verankerter „Hub“ (Achse lokal Z) und angeschweißten Teilen,
-- Attribut SpinSpeed (rad/s); AmbientController dreht nur lokal. Nur Optik, kein Balancing.

local CollectionService = game:GetService("CollectionService")
local Workspace = game:GetService("Workspace")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")

local CarBuilder = require(script.Parent.CarBuilder)
local TurbineBuilder = require(script.Parent.TurbineBuilder)
local PlotLayout = require(Shared.PlotLayout)

local TownBuilder = {}

local UPRIGHT = CFrame.Angles(0, 0, math.rad(90)) -- Zylinderachse (lokal X) nach oben
local SMOOTH = Enum.Material.SmoothPlastic
local ROOF_MAT = Enum.Material.ClayRoofTiles -- echte Dachziegel (MaterialLibrary legt eine realistische Variante darüber)
local TEAL = Color3.fromRGB(38, 198, 178)
local WHITE = Color3.fromRGB(242, 244, 244)
local STEEL = Color3.fromRGB(70, 78, 88)
local STONE = Color3.fromRGB(184, 178, 166)
local ASPHALT = Color3.fromRGB(70, 72, 76)
local WALK = Color3.fromRGB(204, 202, 194)
local HEDGE = Color3.fromRGB(74, 120, 72)
local WOOD = Color3.fromRGB(150, 112, 78)
local GLASS = Color3.fromRGB(126, 168, 196)
local LAMP = Color3.fromRGB(255, 232, 190)
local WALLS = {
	Color3.fromRGB(240, 228, 206), Color3.fromRGB(206, 224, 234), Color3.fromRGB(238, 208, 194), Color3.fromRGB(214, 230, 206),
	Color3.fromRGB(248, 244, 234), Color3.fromRGB(226, 216, 238), Color3.fromRGB(250, 226, 172),
}
local ROOFS = { Color3.fromRGB(168, 74, 62), Color3.fromRGB(64, 82, 104), Color3.fromRGB(124, 92, 70), Color3.fromRGB(44, 112, 112) }
local ACCENTS = {
	TEAL, Color3.fromRGB(240, 150, 60), Color3.fromRGB(86, 142, 196), Color3.fromRGB(226, 84, 84),
	Color3.fromRGB(240, 200, 70), Color3.fromRGB(130, 110, 190),
}

-- Gebäude (solid) kollidieren und werfen Schatten; Deko ist nicht kollidierend, schattenlos, nicht abfragbar.
local function make(class: string, parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3,
	material: Enum.Material?, solid: boolean?): BasePart
	local p: BasePart = Instance.new(class :: any) :: any
	p.Anchored = true
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material or SMOOTH
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.CanTouch = false
	if not solid then
		p.CanCollide, p.CanQuery, p.CastShadow = false, false, false
	end
	p.Parent = parent
	return p
end

local function box(parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material?, solid: boolean?): BasePart
	return make("Part", parent, name, size, cf, color, material, solid)
end

local function wedge(parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material?, solid: boolean?): BasePart
	return make("WedgePart", parent, name, size, cf, color, material, solid)
end

-- Zylinder: Achse = lokale X-Achse von cf (mit UPRIGHT senkrecht)
local function cyl(parent: Instance, name: string, len: number, d: number, cf: CFrame, color: Color3, material: Enum.Material?, solid: boolean?): BasePart
	local p = make("Part", parent, name, Vector3.new(len, d, d), cf, color, material, solid)
	;(p :: Part).Shape = Enum.PartType.Cylinder
	return p
end

local function ball(parent: Instance, name: string, d: number, pos: Vector3, color: Color3, material: Enum.Material?): BasePart
	local p = make("Part", parent, name, Vector3.new(d, d, d), CFrame.new(pos), color, material)
	;(p :: Part).Shape = Enum.PartType.Ball
	return p
end

-- Schrift auf einer Fläche: Titel, optional Untertitel. Immer gleich hell (LightInfluence 0).
local function sign(p: BasePart, face: Enum.NormalId, title: string, sub: string?, fg: Color3)
	local gui = Instance.new("SurfaceGui")
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 24
	gui.LightInfluence = 0
	gui.MaxDistance = 350
	gui.Parent = p
	local function text(t: string, y: number, h: number, font: Enum.Font)
		local l = Instance.new("TextLabel")
		l.BackgroundTransparency = 1
		l.Position = UDim2.fromScale(0.04, y)
		l.Size = UDim2.fromScale(0.92, h)
		l.Font = font
		l.TextScaled = true
		l.TextColor3 = fg
		l.Text = t
		l.Parent = gui
	end
	if sub then
		text(title, 0.06, 0.58, Enum.Font.BuilderSansBold)
		text(sub, 0.66, 0.28, Enum.Font.BuilderSansMedium)
	else
		text(title, 0.12, 0.76, Enum.Font.BuilderSansBold)
	end
end

local function prompt(p: BasePart, objectText: string, tab: string, reach: number)
	local pp = Instance.new("ProximityPrompt")
	pp.ActionText = "Upgrades"
	pp.ObjectText = objectText
	pp.MaxActivationDistance = reach
	pp.RequiresLineOfSight = false
	pp:SetAttribute("OpenPanel", "upgrades")
	pp:SetAttribute("OpenTab", tab)
	pp.Parent = p
end

-- Rotor: Hub verankert, Blätter (Ebene lokal XY) angeschweißt; colors reihum je Blatt (eine Farbe = 3 Blätter).
local function spinner(parent: Instance, hubCF: CFrame, colors: { Color3 }, len: number, chord: number, speed: number,
	hubD: number, hubColor: Color3?): Model
	local model = Instance.new("Model")
	model.Name = "Spinner"
	local hub = make("Part", model, "Hub", Vector3.new(hubD, hubD, hubD), hubCF, hubColor or colors[1])
	;(hub :: Part).Shape = Enum.PartType.Ball
	local n = if #colors > 1 then #colors else 3
	for i = 0, n - 1 do
		local blade = box(model, "Blade", Vector3.new(chord, len, 0.2),
			hubCF * CFrame.Angles(0, 0, i * math.pi * 2 / n) * CFrame.new(0, hubD * 0.3 + len / 2, 0), colors[i % #colors + 1])
		blade.Anchored = false
		blade.Massless = true
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = hub
		weld.Part1 = blade
		weld.Parent = blade
	end
	model.PrimaryPart = hub
	model:SetAttribute("SpinSpeed", speed)
	CollectionService:AddTag(model, "Spin")
	model.Parent = parent
	return model
end

-- Kleinwindrad (6 Teile): Mast ab base (Boden, Rotor zeigt lokal +Z)
local function smallTurbine(parent: Instance, base: CFrame, height: number)
	cyl(parent, "MiniMast", height, 0.45, base * CFrame.new(0, height / 2, 0) * UPRIGHT, WHITE, Enum.Material.Metal)
	box(parent, "MiniNacelle", Vector3.new(0.9, 0.9, 2), base * CFrame.new(0, height, -0.2), WHITE)
	spinner(parent, base * CFrame.new(0, height, 1), { WHITE }, 3.2, 0.6, 2.4, 0.7, TEAL)
end

local function lamp(parent: Instance, x: number, z: number, y: number)
	cyl(parent, "LampPole", 9, 0.45, CFrame.new(x, y + 4.5, z) * UPRIGHT, STEEL, Enum.Material.Metal)
	box(parent, "LampHead", Vector3.new(1.4, 0.8, 1.4), CFrame.new(x, y + 9.2, z), LAMP, Enum.Material.Neon)
end

local function tree(parent: Instance, x: number, z: number, y: number, rng: Random)
	local h = rng:NextNumber(4, 7)
	cyl(parent, "Trunk", h, 0.9, CFrame.new(x, y + h / 2, z) * UPRIGHT, Color3.fromRGB(104, 78, 56), Enum.Material.Wood)
	local d = rng:NextNumber(5, 8)
	ball(parent, "Canopy", d, Vector3.new(x, y + h + d * 0.3, z),
		Color3.fromHSV(rng:NextNumber(0.24, 0.33), rng:NextNumber(0.4, 0.55), rng:NextNumber(0.42, 0.58)), Enum.Material.Grass)
end

local function bench(parent: Instance, base: CFrame)
	box(parent, "BenchBase", Vector3.new(4, 1.3, 1), base * CFrame.new(0, 0.65, 0), STONE, Enum.Material.Concrete)
	box(parent, "BenchSeat", Vector3.new(5, 0.4, 1.8), base * CFrame.new(0, 1.5, 0), WOOD, Enum.Material.WoodPlanks, true)
	box(parent, "BenchBack", Vector3.new(5, 1.5, 0.3), base * CFrame.new(0, 2.4, 0.8), WOOD, Enum.Material.WoodPlanks)
end

-- Windsack: Mast + 3 kürzer werdende Ringe in Windrichtung (+X), orange/weiß
local function windsock(parent: Instance, x: number, z: number, y: number)
	cyl(parent, "SockPole", 9, 0.3, CFrame.new(x, y + 4.5, z) * UPRIGHT, WHITE, Enum.Material.Metal)
	for k = 0, 2 do
		cyl(parent, "Sock", 1.4, 1.3 - k * 0.25, CFrame.new(x + 0.9 + k * 1.4, y + 8.6 - k * 0.25, z) * CFrame.Angles(0, 0, math.rad(-8)),
			if k % 2 == 0 then Color3.fromRGB(240, 120, 40) else WHITE, Enum.Material.Fabric)
	end
end

local BRICKS = { Color3.fromRGB(164, 88, 70), Color3.fromRGB(146, 80, 66), Color3.fromRGB(184, 118, 92) }
local TRIM = Color3.fromRGB(248, 248, 244)

-- Fenster mit Rahmen (und vorne Sprosse und Bank); Ebene lokal XY, Außenseite zeigt nach dir (+1) oder hinten (−1)
local function window(parent: Instance, base: CFrame, x: number, y: number, z: number, dir: number, front: boolean)
	box(parent, "WindowFrame", Vector3.new(3.4, 3.2, 0.16), base * CFrame.new(x, y, z + dir * 0.06), TRIM)
	local glass = box(parent, "Window", Vector3.new(2.8, 2.6, 0.2), base * CFrame.new(x, y, z + dir * 0.1), GLASS)
	glass.Reflectance = 0.25
	if front then
		box(parent, "Mullion", Vector3.new(0.18, 2.6, 0.24), base * CFrame.new(x, y, z + dir * 0.12), TRIM)
		box(parent, "Sill", Vector3.new(3.8, 0.25, 0.5), base * CFrame.new(x, y - 1.6, z + dir * 0.3), TRIM)
	end
end

-- Satteldachhaus, Ursprung = Mitte der Hausfront am Boden, Front lokal +Z zur Straße, 10 studs Vorgarten.
-- Würfel: Putz/Backstein/Holz, 1–2 Geschosse, Giebel in Wandfarbe, Schiefer-Dach mit First, Vordach über der Tür,
-- Fenster rundum, Garage mit Einfahrt (manchmal mit Auto), Solardach, Schornstein, Kleinwindrad oder Windspiel,
-- Briefkasten, Hecke oder Lattenzaun, Baum im Garten.
local function house(parent: Instance, base: CFrame, lotW: number, rng: Random)
	local w = rng:NextNumber(14, math.min(20, lotW - 20))
	local d = rng:NextNumber(11, 14)
	local floors = if rng:NextNumber() < 0.45 then 2 else 1
	local h, f0 = floors * 7, 0.4 -- Wandhöhe, Oberkante Sockel
	local eave = f0 + h
	local rh = math.max(4, w * 0.36)
	local style = rng:NextInteger(1, 3) -- 1 Putz, 2 Backstein, 3 Holz
	local wall = if style == 2 then BRICKS[rng:NextInteger(1, #BRICKS)] else WALLS[rng:NextInteger(1, #WALLS)]
	local wallMat = if style == 2 then Enum.Material.Brick elseif style == 3 then Enum.Material.WoodPlanks else Enum.Material.Plaster
	local roof = ROOFS[rng:NextInteger(1, #ROOFS)]
	local accent = ROOFS[rng:NextInteger(1, #ROOFS)]
	box(parent, "Plinth", Vector3.new(w + 0.4, 0.8, d + 0.4), base * CFrame.new(0, 0.4, -d / 2), STONE, Enum.Material.Concrete)
	box(parent, "House", Vector3.new(w, h, d), base * CFrame.new(0, f0 + h / 2, -d / 2), wall, wallMat, true)
	local run = w / 2 + 1 -- Dach steht 1 stud über (Traufe)
	local gh = rh * (w / 2) / run -- Giebelhöhe auf der Dachneigung
	for _, s in { -1, 1 } do
		wedge(parent, "Roof", Vector3.new(d + 2, rh, run), base * CFrame.new(s * run / 2, eave + rh / 2, -d / 2)
			* CFrame.Angles(0, math.rad(-90 * s), 0), roof, ROOF_MAT, true)
		for _, z in { -0.2, -d + 0.2 } do -- Giebeldreiecke vorne und hinten in Wandfarbe
			wedge(parent, "Gable", Vector3.new(0.4, gh, w / 2), base * CFrame.new(s * w / 4, eave + gh / 2, z)
				* CFrame.Angles(0, math.rad(-90 * s), 0), wall, wallMat, true)
		end
	end
	box(parent, "Ridge", Vector3.new(0.8, 0.4, d + 2.2), base * CFrame.new(0, eave + rh + 0.05, -d / 2), Color3.fromRGB(50, 54, 60), Enum.Material.Slate)
	if floors == 2 then
		box(parent, "Cornice", Vector3.new(w + 0.3, 0.35, d + 0.3), base * CFrame.new(0, f0 + 7, -d / 2), TRIM)
	end
	-- Tür mit Rahmen, Vordach und Stufe
	box(parent, "DoorFrame", Vector3.new(3.4, 5.2, 0.2), base * CFrame.new(0, f0 + 2.6, 0.08), TRIM)
	box(parent, "Door", Vector3.new(2.4, 4.5, 0.3), base * CFrame.new(0, f0 + 2.25, 0.15), accent, Enum.Material.Wood)
	box(parent, "Porch", Vector3.new(4.4, 0.3, 2), base * CFrame.new(0, f0 + 5.6, 1), roof, ROOF_MAT)
	box(parent, "Step", Vector3.new(4, 0.4, 1.4), base * CFrame.new(0, 0.2, 0.7), STONE, Enum.Material.Concrete)
	for f = 1, floors do
		local y = f0 + (f - 1) * 7 + 3.8
		local xs: { number } = if f == 1 then { -w * 0.3, w * 0.3 } else { -w * 0.3, 0, w * 0.3 }
		for _, x in xs do
			window(parent, base, x, y, 0, 1, true)
			if style == 3 then -- Fensterläden
				for _, k in { -1, 1 } do
					box(parent, "Shutter", Vector3.new(1.2, 3, 0.15), base * CFrame.new(x + k * 2.35, y, 0.1), accent, Enum.Material.Wood)
				end
			end
		end
		for _, x in { -w * 0.25, w * 0.25 } do
			window(parent, base, x, y, -d, -1, false)
		end
	end
	for _, s in { -1, 1 } do -- Seitenfenster im Erdgeschoss
		local glass = box(parent, "Window", Vector3.new(0.2, 2.6, 2.8), base * CFrame.new(s * (w / 2 + 0.1), f0 + 3.8, -d / 2), GLASS)
		glass.Reflectance = 0.25
		box(parent, "WindowFrame", Vector3.new(0.16, 3.2, 3.4), base * CFrame.new(s * (w / 2 + 0.06), f0 + 3.8, -d / 2), TRIM)
	end
	local roll = rng:NextNumber()
	if roll < 0.55 then -- Solarmodule auf der Dachseite lokal +X
		local slope = math.sqrt(run * run + rh * rh)
		local panel = box(parent, "RoofSolar", Vector3.new(slope * 0.62, 0.2, d * 0.7),
			base * CFrame.new(run / 2, eave + rh / 2, -d / 2) * CFrame.Angles(0, 0, -math.atan2(rh, run)) * CFrame.new(0, 0.2, 0),
			Color3.fromRGB(34, 52, 88))
		panel.Reflectance = 0.3
	end
	if rng:NextNumber() < 0.4 then
		local ch = rh * 0.55 + 1.8
		box(parent, "Chimney", Vector3.new(1.8, ch, 1.8), base * CFrame.new(-w / 4, eave + ch / 2, -d * 0.65), Color3.fromRGB(150, 90, 74), Enum.Material.Brick, true)
		box(parent, "ChimneyCap", Vector3.new(2.2, 0.3, 2.2), base * CFrame.new(-w / 4, eave + ch + 0.15, -d * 0.65), Color3.fromRGB(70, 74, 80))
	end
	local garage = rng:NextNumber() < 0.6
	local gx = -(w / 2 + 5)
	if garage then
		box(parent, "Garage", Vector3.new(9, 6, 10), base * CFrame.new(gx, 3, -5), wall, wallMat, true)
		box(parent, "GarageRoof", Vector3.new(9.6, 0.4, 10.6), base * CFrame.new(gx, 6.2, -5), roof, ROOF_MAT)
		box(parent, "GarageDoor", Vector3.new(7, 4.6, 0.2), base * CFrame.new(gx, 2.4, 0.08), Color3.fromRGB(226, 228, 228), Enum.Material.Metal)
		box(parent, "Driveway", Vector3.new(8, 0.12, 10), base * CFrame.new(gx, 0.06, 5), Color3.fromRGB(116, 118, 122), Enum.Material.Asphalt)
		if rng:NextNumber() < 0.5 then
			CarBuilder.build(base * CFrame.new(gx, 0.12, 5.1), CarBuilder.COLORS[rng:NextInteger(1, #CarBuilder.COLORS)], false).Parent = parent
		end
	end
	local side = w / 2 + 4.5
	if roll > 0.6 then
		smallTurbine(parent, base * CFrame.new(side, 0, -3), rng:NextNumber(12, 16))
	else -- Windspiel im Vorgarten
		cyl(parent, "PinStick", 3.4, 0.2, base * CFrame.new(side - 1, 1.7, 4) * UPRIGHT, WHITE)
		spinner(parent, base * CFrame.new(side - 1, 3.4, 4.2), { ACCENTS[2], ACCENTS[3], ACCENTS[4], ACCENTS[5] }, 0.9, 0.6,
			3.5, 0.3, WHITE)
	end
	box(parent, "MailboxPost", Vector3.new(0.25, 3.2, 0.25), base * CFrame.new(2.8, 1.6, 8.4), WOOD, Enum.Material.Wood)
	box(parent, "Mailbox", Vector3.new(0.9, 0.8, 1.4), base * CFrame.new(2.8, 3.4, 8.4), accent)
	-- Hecke oder (bei Holzhäusern) weißer Lattenzaun, mit Lücke für Weg und Einfahrt
	local fence = style == 3
	local inner = if garage then w / 2 + 1 else lotW / 2 - 0.5
	for _, seg in { { 1.8, lotW / 2 - 0.5 }, { -inner, -1.8 } } do
		local len = math.abs(seg[2] - seg[1])
		box(parent, if fence then "Fence" else "Hedge", Vector3.new(len, if fence then 1.3 else 1.5, if fence then 0.3 else 1.1),
			base * CFrame.new((seg[1] + seg[2]) / 2, if fence then 0.65 else 0.75, 9.3),
			if fence then TRIM else HEDGE, if fence then Enum.Material.WoodPlanks else Enum.Material.Grass)
	end
	box(parent, "Walk", Vector3.new(2.6, 0.1, 10), base * CFrame.new(0, 0.05, 5), WALK, Enum.Material.Concrete)
	local back = base * CFrame.new(rng:NextNumber(-lotW / 3, lotW / 3), 0, -d - rng:NextNumber(8, 14))
	tree(parent, back.X, back.Z, base.Y, rng)
end

-- Mietauto-Stand (PlotLayout.carStands): 4 Parkplätze ab (x, z) nach +X, Kiosk mit Prompt (Attribut CarStand)
local function carStand(parent: Instance, top: number, index: number, x: number, z: number)
	box(parent, "CarBay", Vector3.new(28, 0.12, 15), CFrame.new(x + 10.5, top + 0.06, z), ASPHALT, Enum.Material.Asphalt)
	for k = 0, 4 do
		box(parent, "BayLine", Vector3.new(0.3, 0.04, 12), CFrame.new(x - 3.5 + k * 7, top + 0.13, z), WHITE)
	end
	local kiosk = box(parent, "CarKiosk", Vector3.new(3, 3.4, 2.4), CFrame.new(x - 7, top + 1.7, z - 2), TEAL, SMOOTH, true)
	box(parent, "CarKioskRoof", Vector3.new(4, 0.4, 3.4), CFrame.new(x - 7, top + 3.6, z - 2), WHITE)
	cyl(parent, "CarSignPost", 8, 0.35, CFrame.new(x - 7, top + 4, z + 1.2) * UPRIGHT, STEEL, Enum.Material.Metal)
	local board = box(parent, "CarSign", Vector3.new(8, 2.2, 0.3), CFrame.new(x - 7, top + 8.4, z + 1.2), Color3.fromRGB(20, 26, 32))
	sign(board, Enum.NormalId.Front, "CAR RENTAL", "Free · press E at the kiosk", WHITE)
	sign(board, Enum.NormalId.Back, "CAR RENTAL", "Free · press E at the kiosk", WHITE)
	local pp = Instance.new("ProximityPrompt")
	pp.ActionText = "Get car"
	pp.ObjectText = "Car Rental"
	pp.MaxActivationDistance = 12
	pp.RequiresLineOfSight = false
	pp:SetAttribute("CarStand", index)
	pp.Parent = kiosk
end

-- Gehweg-Ring um ein Grundstück (x0..x1, zS..zN), 3 breit, Oberkante 0.3 über dem Land
local function curbRing(parent: Instance, top: number, x0: number, x1: number, zN: number, zS: number)
	local cx, cz, w, l = (x0 + x1) / 2, (zN + zS) / 2, x1 - x0, zN - zS
	box(parent, "Sidewalk", Vector3.new(w + 6, 0.3, 3), CFrame.new(cx, top + 0.15, zN + 1.5), WALK, Enum.Material.Concrete)
	box(parent, "Sidewalk", Vector3.new(w + 6, 0.3, 3), CFrame.new(cx, top + 0.15, zS - 1.5), WALK, Enum.Material.Concrete)
	box(parent, "Sidewalk", Vector3.new(3, 0.3, l), CFrame.new(x0 - 1.5, top + 0.15, cz), WALK, Enum.Material.Concrete)
	box(parent, "Sidewalk", Vector3.new(3, 0.3, l), CFrame.new(x1 + 1.5, top + 0.15, cz), WALK, Enum.Material.Concrete)
end

-- Turbine Lofts: dreigeschossiges Flachdach-Haus mit Glasbalkonen und 5 Dach-Windrädern
local function lofts(parent: Instance, top: number, x0: number, x1: number, zFront: number)
	local w, d, h = x1 - x0 - 12, 16, 23
	local base = CFrame.new((x0 + x1) / 2, top, zFront)
	box(parent, "Lofts", Vector3.new(w, h, d), base * CFrame.new(0, h / 2, -d / 2), Color3.fromRGB(232, 236, 236), Enum.Material.Plaster, true)
	for f = 0, 2 do
		local band = box(parent, "LoftWindows", Vector3.new(w - 4, 2.8, 0.2), base * CFrame.new(0, 3.4 + f * 6.6, 0.12), GLASS)
		band.Reflectance = 0.25
		if f > 0 then
			box(parent, "Balcony", Vector3.new(w - 2, 0.5, 1.6), base * CFrame.new(0, f * 6.6 + 0.6, 0.8), Color3.fromRGB(200, 204, 206), SMOOTH, true)
			local rail = box(parent, "BalconyGlass", Vector3.new(w - 2, 1.2, 0.1), base * CFrame.new(0, f * 6.6 + 1.45, 1.55), Color3.fromRGB(190, 220, 230))
			rail.Transparency = 0.5
		end
	end
	box(parent, "LoftsParapet", Vector3.new(w + 0.6, 0.8, d + 0.6), base * CFrame.new(0, h + 0.4, -d / 2), STEEL, Enum.Material.Metal, true)
	box(parent, "LoftsStripe", Vector3.new(w + 0.2, 0.6, d + 0.2), base * CFrame.new(0, 0.9, -d / 2), TEAL, SMOOTH)
	local board = box(parent, "LoftsSign", Vector3.new(30, 3, 0.3), base * CFrame.new(0, h - 2, 0.25), Color3.fromRGB(20, 26, 32))
	sign(board, Enum.NormalId.Back, "TURBINE LOFTS", nil, WHITE)
	box(parent, "LoftsEntrance", Vector3.new(6, 4.6, 0.3), base * CFrame.new(0, 2.3, 0.3), Color3.fromRGB(40, 60, 76))
	for k = -2, 2 do
		smallTurbine(parent, base * CFrame.new(k * w / 5.5, h + 0.8, -d / 2), 6)
	end
end

local function block(parent: Instance, top: number, x0: number, x1: number, zN: number, zS: number, rng: Random, loftsNorth: boolean)
	curbRing(parent, top, x0, x1, zN, zS)
	local lotW = (x1 - x0) / 3
	for k = 0, 2 do
		local cx = x0 + lotW * (k + 0.5)
		if not loftsNorth then
			house(parent, CFrame.new(cx, top, zN - 10), lotW, rng)
		end
		house(parent, CFrame.new(cx, top, zS + 10) * CFrame.Angles(0, math.pi, 0), lotW, rng)
	end
	if loftsNorth then
		lofts(parent, top, x0, x1, zN - 6)
	end
end

local function streets(parent: Instance, top: number)
	-- Alleen von der Küstenstraße bis zur Hintergasse; Querstraßen liegen 0.02 höher (kein Z-Fighting an Kreuzungen)
	for _, x in { -206, -62, 62, 206 } do
		box(parent, "Avenue", Vector3.new(10, 0.12, 323), CFrame.new(x, top + 0.06, -276.5), ASPHALT, Enum.Material.Asphalt)
	end
	for _, z in { -218, -326 } do
		box(parent, "CrossStreet", Vector3.new(422, 0.14, 10), CFrame.new(0, top + 0.07, z), ASPHALT, Enum.Material.Asphalt)
	end
	box(parent, "BackLane", Vector3.new(422, 0.14, 8), CFrame.new(0, top + 0.07, -434), ASPHALT, Enum.Material.Asphalt)
	for x = -210, 210, 14 do -- Mittelstreifen der Küstenstraße im Ort, Lücke am Zebrastreifen
		if math.abs(x) > 12 then
			box(parent, "Dash", Vector3.new(6, 0.04, 0.4), CFrame.new(x, top + 0.13, -110), WHITE)
		end
	end
	for k = -3, 3 do -- Zebrastreifen vor dem Marktplatz
		box(parent, "Zebra", Vector3.new(1.3, 0.04, 9), CFrame.new(k * 2.6, top + 0.13, -110), WHITE)
	end
	for _, x in { -206, -62, 62, 206 } do -- Laternen an einer Alleeseite
		for z = -140, -420, -40 do
			lamp(parent, x + 6.5, z, top + 0.3)
		end
	end
	for _, x in { -188, -152, -116, -80, 80, 116, 152, 188 } do
		lamp(parent, x, -116.5, top + 0.3)
	end
end

local function stallProp(parent: Instance, base: CFrame, kind: string)
	if kind == "blade" then
		wedge(parent, "PropBlade", Vector3.new(0.4, 1.2, 7), base * CFrame.new(0, 3.6, 1.6) * CFrame.Angles(0, math.pi / 2, 0), WHITE)
	elseif kind == "cable" then
		cyl(parent, "PropReel", 1.6, 2.4, base * CFrame.new(0, 4.4, 1.6), Color3.fromRGB(196, 120, 60), Enum.Material.Wood)
	elseif kind == "repair" then
		box(parent, "PropToolbox", Vector3.new(2.4, 1.2, 1.2), base * CFrame.new(-1.5, 3.9, 1.6), Color3.fromRGB(210, 60, 50))
	elseif kind == "insure" then
		box(parent, "PropClipboard", Vector3.new(1.6, 2.2, 0.15), base * CFrame.new(1.4, 4.3, 1.2) * CFrame.Angles(math.rad(-20), 0, 0), WHITE)
	elseif kind == "power" then
		box(parent, "PropBattery", Vector3.new(2.2, 2.2, 1.6), base * CFrame.new(0, 4.4, 1.6), Color3.fromRGB(70, 170, 90))
	else
		for _, k in { -1, 1 } do
			cyl(parent, "PropTank", 3, 1.4, base * CFrame.new(k * 1.2, 4.8, 1.6) * UPRIGHT, if k < 0 then WHITE else TEAL)
		end
	end
end

-- Marktstand (Ursprung Boden, Front lokal +Z): Theke mit Prompt, Pfosten, Markise, Namensschild, Requisite
local function stall(parent: Instance, base: CFrame, name: string, color: Color3, tab: string, kind: string)
	local counter = box(parent, "StallCounter", Vector3.new(8, 3, 2.2), base * CFrame.new(0, 1.5, 1.6), WOOD, Enum.Material.WoodPlanks, true)
	box(parent, "StallCloth", Vector3.new(8.4, 0.2, 2.6), base * CFrame.new(0, 3.1, 1.6), color, Enum.Material.Fabric)
	for _, px in { -3.9, 3.9 } do
		box(parent, "StallPost", Vector3.new(0.4, 7.4, 0.4), base * CFrame.new(px, 3.7, 2.6), WHITE)
		box(parent, "StallPost", Vector3.new(0.4, 11, 0.4), base * CFrame.new(px, 5.5, -2.2), WHITE)
	end
	wedge(parent, "StallAwning", Vector3.new(9.2, 1.6, 5.8), base * CFrame.new(0, 8.2, 0.2) * CFrame.Angles(0, math.pi, 0), color, Enum.Material.Fabric)
	box(parent, "StallTrim", Vector3.new(9.2, 0.7, 0.15), base * CFrame.new(0, 7.1, 3.1), WHITE, Enum.Material.Fabric)
	local board = box(parent, "StallSign", Vector3.new(7.6, 1.8, 0.3), base * CFrame.new(0, 10, -2.3), Color3.fromRGB(24, 30, 38))
	sign(board, Enum.NormalId.Back, name, nil, WHITE)
	stallProp(parent, base, kind)
	prompt(counter, name, tab, 10)
end

-- Upgrade-Markthalle: offene Front lokal +Z, 60 breit (lokal X), 22 tief, Satteldach mit 3 Dach-Windrädern
local function marketHall(parent: Instance, base: CFrame)
	local W, D, H, RH = 60, 22, 12, 6
	local wall = Color3.fromRGB(240, 232, 214)
	local roof = Color3.fromRGB(58, 70, 86)
	box(parent, "HallFloor", Vector3.new(W, 0.3, D), base * CFrame.new(0, 0.15, 0), Color3.fromRGB(176, 166, 154), Enum.Material.Slate, true)
	box(parent, "HallWall", Vector3.new(W, H, 1), base * CFrame.new(0, H / 2, -D / 2 + 0.5), wall, Enum.Material.Plaster, true)
	for _, s in { -1, 1 } do
		box(parent, "HallWall", Vector3.new(1, H, D), base * CFrame.new(s * (W / 2 - 0.5), H / 2, 0), wall, Enum.Material.Plaster, true)
		for _, z in { -1, 1 } do -- Giebeldreieck aus zwei Keilen
			wedge(parent, "HallGable", Vector3.new(1, RH, D / 2), base * CFrame.new(s * (W / 2 - 0.5), H + RH / 2, z * D / 4)
				* CFrame.Angles(0, if z > 0 then math.pi else 0, 0), wall, Enum.Material.Plaster, true)
		end
	end
	for _, z in { -1, 1 } do
		wedge(parent, "HallRoof", Vector3.new(W + 2, RH, D / 2 + 1), base * CFrame.new(0, H + RH / 2, z * (D / 4 + 0.5))
			* CFrame.Angles(0, if z > 0 then math.pi else 0, 0), roof, SMOOTH, true)
	end
	for _, x in { -20, -7, 7, 20 } do
		box(parent, "HallColumn", Vector3.new(1.4, H, 1.4), base * CFrame.new(x, H / 2, D / 2 - 0.7), wall, Enum.Material.Plaster, true)
	end
	local fascia = box(parent, "HallSign", Vector3.new(W, 3.4, 1), base * CFrame.new(0, H - 1.7, D / 2 - 0.5), Color3.fromRGB(20, 26, 32), SMOOTH, true)
	sign(fascia, Enum.NormalId.Back, "UPGRADE MARKET", "Blades · Cables · Service · Power", WHITE)
	box(parent, "HallStripe", Vector3.new(W + 0.2, 0.8, 1.2), base * CFrame.new(0, H - 3.8, D / 2 - 0.5), TEAL)
	box(parent, "HallLight", Vector3.new(W - 6, 0.3, 1), base * CFrame.new(0, H - 0.3, -2), LAMP, Enum.Material.Neon)
	local counter = box(parent, "HallCounter", Vector3.new(30, 3.4, 2.4), base * CFrame.new(0, 2, 4), WOOD, Enum.Material.WoodPlanks, true)
	box(parent, "HallCounterTop", Vector3.new(31, 0.3, 2.8), base * CFrame.new(0, 3.85, 4), TEAL)
	prompt(counter, "Upgrade Market", "build", 18)
	-- Schaustücke: Rotorblatt an der Rückwand, Solarmodul, Batteriecontainer, Wasserstofftank
	wedge(parent, "ShowBlade", Vector3.new(0.5, 2.4, 24), base * CFrame.new(0, 8, -D / 2 + 1.4) * CFrame.Angles(0, math.pi / 2, 0), WHITE)
	local pv = box(parent, "ShowSolar", Vector3.new(7, 0.2, 4), base * CFrame.new(-20, 2.6, -5) * CFrame.Angles(math.rad(25), 0, 0), Color3.fromRGB(34, 52, 88))
	pv.Reflectance = 0.3
	box(parent, "ShowBattery", Vector3.new(6, 4.6, 3), base * CFrame.new(20, 2.6, -6), Color3.fromRGB(70, 170, 90), SMOOTH, true)
	cyl(parent, "ShowTank", 6, 3, base * CFrame.new(-7, 1.8, -7), WHITE, SMOOTH, true)
	for _, x in { -20, 0, 20 } do
		smallTurbine(parent, base * CFrame.new(x, H + RH - 0.2, 0), 5)
	end
end

-- Holländer-Windmühle mit 4 Segelgattern (Ursprung Boden, Flügel lokal +Z)
local function windmill(parent: Instance, base: CFrame)
	local dark = Color3.fromRGB(70, 74, 70)
	cyl(parent, "MillBase", 1, 24, base * CFrame.new(0, 0.5, 0) * UPRIGHT, STONE, Enum.Material.Concrete, true)
	cyl(parent, "MillTower", 10, 15, base * CFrame.new(0, 6, 0) * UPRIGHT, Color3.fromRGB(150, 80, 62), Enum.Material.Brick, true)
	cyl(parent, "MillGallery", 0.8, 19, base * CFrame.new(0, 11.4, 0) * UPRIGHT, WOOD, Enum.Material.WoodPlanks, true)
	cyl(parent, "MillTower", 8, 12.5, base * CFrame.new(0, 15.8, 0) * UPRIGHT, dark, Enum.Material.WoodPlanks, true)
	cyl(parent, "MillTower", 5, 10.5, base * CFrame.new(0, 22.3, 0) * UPRIGHT, dark, Enum.Material.WoodPlanks, true)
	local cap = box(parent, "MillCap", Vector3.new(11.5, 7, 11.5), base * CFrame.new(0, 24.8, 0), Color3.fromRGB(56, 60, 58), Enum.Material.WoodPlanks)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = cap
	box(parent, "MillDoor", Vector3.new(3, 5, 0.4), base * CFrame.new(0, 3.5, 7.4), Color3.fromRGB(96, 70, 52), Enum.Material.Wood)
	box(parent, "MillWindow", Vector3.new(1.6, 2, 0.3), base * CFrame.new(0, 16, 6.2), GLASS)
	local model = Instance.new("Model")
	model.Name = "MillSails"
	local hubCF = base * CFrame.new(0, 25, 6.6)
	local hub = make("Part", model, "Hub", Vector3.new(1.8, 1.8, 1.8), hubCF, dark, Enum.Material.Wood)
	local SAIL = Color3.fromRGB(236, 226, 206)
	for i = 0, 3 do
		local arm = hubCF * CFrame.Angles(0, 0, i * math.pi / 2)
		local spar = box(model, "Spar", Vector3.new(0.5, 23, 0.5), arm * CFrame.new(0, 12, 0), dark, Enum.Material.Wood)
		local sail = box(model, "Sail", Vector3.new(4.4, 17, 0.15), arm * CFrame.new(2.6, 13.5, -0.1), SAIL, Enum.Material.Fabric)
		for _, p in { spar, sail } do
			p.Anchored = false
			p.Massless = true
			local weld = Instance.new("WeldConstraint")
			weld.Part0 = hub
			weld.Part1 = p
			weld.Parent = p
		end
	end
	model.PrimaryPart = hub
	model:SetAttribute("SpinSpeed", 0.6)
	CollectionService:AddTag(model, "Spin")
	model.Parent = parent
end

local function square(parent: Instance, top: number, rng: Random)
	local y = top + 0.2 -- Pflaster-Oberkante
	box(parent, "SquarePaving", Vector3.new(114, 0.2, 98), CFrame.new(0, top + 0.1, -164), Color3.fromRGB(206, 198, 182), Enum.Material.Pavement, true)
	-- Windrose um den Brunnen
	cyl(parent, "WindRose", 0.06, 40, CFrame.new(0, y + 0.03, -164) * UPRIGHT, Color3.fromRGB(170, 158, 140), Enum.Material.Slate)
	for i, spec in { { 0, 36, 2.6 }, { 90, 36, 2.6 }, { 45, 26, 1.6 }, { 135, 26, 1.6 } } do
		box(parent, "RosePoint", Vector3.new(spec[2], 0.06, spec[3]), CFrame.new(0, y + 0.06, -164) * CFrame.Angles(0, math.rad(spec[1]), 0),
			if i <= 2 then TEAL else Color3.fromRGB(70, 80, 92))
	end
	-- Wind-Denkmal: Brunnen mit weißem Windrad
	cyl(parent, "FountainRim", 1.6, 18, CFrame.new(0, y + 0.8, -164) * UPRIGHT, STONE, Enum.Material.Concrete, true)
	local water = cyl(parent, "FountainWater", 0.2, 16.4, CFrame.new(0, y + 1.5, -164) * UPRIGHT, Color3.fromRGB(70, 150, 190), Enum.Material.SmoothPlastic) -- Glas bricht mit Future-Licht alles dahinter (sah zersplittert aus)
	water.Transparency = 0.3
	local pedestal = box(parent, "Pedestal", Vector3.new(4, 4, 4), CFrame.new(0, y + 2, -164), STONE, Enum.Material.Concrete, true)
	sign(pedestal, Enum.NormalId.Back, "BREEZEPORT", "Powered by the wind", Color3.fromRGB(30, 40, 50))
	cyl(parent, "MonumentMast", 20, 1.3, CFrame.new(0, y + 14, -164) * UPRIGHT, WHITE, SMOOTH, true)
	box(parent, "MonumentNacelle", Vector3.new(1.8, 1.8, 4), CFrame.new(0, y + 24.5, -164.6), WHITE)
	spinner(parent, CFrame.new(0, y + 24.5, -162.2), { WHITE }, 9, 1.4, 1.1, 1.6, TEAL)
	-- Spawn zur Küstenstraße hin
	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "SpawnLocation"
	spawn.Anchored = true
	spawn.Neutral = true
	spawn.Size = Vector3.new(12, 0.4, 12)
	spawn.Position = Vector3.new(0, y + 0.2, -130)
	spawn.Material = Enum.Material.Concrete
	spawn.Color = TEAL
	spawn.TopSurface = Enum.SurfaceType.Smooth
	spawn.Parent = parent
	-- Eingangstor an der Straße mit Windrad
	for _, s in { -1, 1 } do
		box(parent, "GatePillar", Vector3.new(2.4, 14, 2.4), CFrame.new(s * 15, top + 7, -117), WHITE, SMOOTH, true)
	end
	local gate = box(parent, "GateSign", Vector3.new(33, 3.4, 1.4), CFrame.new(0, top + 13.4, -117), Color3.fromRGB(20, 26, 32), SMOOTH, true)
	sign(gate, Enum.NormalId.Back, "WELCOME TO BREEZEPORT", "Upgrade Market ahead", WHITE)
	sign(gate, Enum.NormalId.Front, "TO THE WIND PARKS", nil, WHITE)
	smallTurbine(parent, CFrame.new(0, top + 15.1, -117), 4)
	-- Fahnen an der Nordkante, Windsäcke an den Ecken, Bänke, Pflanzkübel, Laternen
	for i, x in { -42, -30, -20, 20, 30, 42 } do
		cyl(parent, "FlagPole", 12, 0.3, CFrame.new(x, y + 6, -121) * UPRIGHT, WHITE, Enum.Material.Metal)
		box(parent, "Flag", Vector3.new(4, 2.4, 0.1), CFrame.new(x + 2.15, y + 10.6, -121), ACCENTS[i], Enum.Material.Fabric)
	end
	for _, x in { -52, 52 } do
		windsock(parent, x, -122, y)
	end
	for a = 45, 315, 90 do
		bench(parent, CFrame.new(0, y, -164) * CFrame.Angles(0, math.rad(a), 0) * CFrame.new(0, 0, 15))
	end
	for _, p in { { -22, -132 }, { 22, -132 }, { -22, -198 }, { 22, -198 } } do
		box(parent, "Planter", Vector3.new(4.5, 1.2, 4.5), CFrame.new(p[1], y + 0.6, p[2]), STONE, Enum.Material.Concrete, true)
		tree(parent, p[1], p[2], y + 1.2, rng)
	end
	for _, p in { { -48, -124 }, { 48, -124 }, { -48, -204 }, { 48, -204 }, { -20, -164 }, { 20, -164 } } do
		lamp(parent, p[1], p[2], y)
	end
	-- Markthalle an der Westseite (offen nach Osten), Stände an der Ostseite (offen nach Westen)
	marketHall(parent, CFrame.new(-42, y, -166) * CFrame.Angles(0, math.rad(90), 0))
	local stalls = {
		{ "Blade Works", "build", "blade" }, { "Tower & Cable", "build", "cable" }, { "Repair Depot", "upkeep", "repair" },
		{ "Insurance", "upkeep", "insure" }, { "Power Exchange", "market", "power" }, { "Hydrogen Hub", "market", "h2" },
	}
	for k, s in stalls do
		stall(parent, CFrame.new(42, y, -138 - (k - 1) * 11) * CFrame.Angles(0, math.rad(-90), 0), s[1], ACCENTS[k], s[2], s[3])
	end
end

local function millPark(parent: Instance, top: number, rng: Random)
	curbRing(parent, top, -54, 54, -226, -318)
	box(parent, "ParkPath", Vector3.new(4, 0.1, 92), CFrame.new(0, top + 0.05, -272), Color3.fromRGB(214, 200, 170), Enum.Material.Ground)
	box(parent, "ParkPath", Vector3.new(108, 0.1, 4), CFrame.new(0, top + 0.06, -272), Color3.fromRGB(214, 200, 170), Enum.Material.Ground)
	windmill(parent, CFrame.new(0, top, -272))
	cyl(parent, "PondRim", 0.5, 24, CFrame.new(-30, top + 0.25, -248) * UPRIGHT, STONE, Enum.Material.Concrete)
	local pond = cyl(parent, "Pond", 0.2, 22, CFrame.new(-30, top + 0.45, -248) * UPRIGHT, Color3.fromRGB(70, 150, 190), Enum.Material.SmoothPlastic) -- Glas bricht mit Future-Licht alles dahinter (sah zersplittert aus)
	pond.Transparency = 0.25
	for i, c in { Color3.fromRGB(226, 60, 70), Color3.fromRGB(250, 210, 60), Color3.fromRGB(240, 130, 190), Color3.fromRGB(246, 140, 50) } do
		box(parent, "Tulips", Vector3.new(16, 0.7, 1.8), CFrame.new(30, top + 0.35, -240 - i * 3.2), c, Enum.Material.Grass)
	end
	for _, p in { { -36, -300 }, { -20, -306 }, { 34, -298 }, { 44, -306 }, { -46, -236 }, { 46, -290 }, { -44, -284 }, { 18, -236 } } do
		tree(parent, p[1], p[2], top, rng)
	end
	bench(parent, CFrame.new(-30, top, -262) * CFrame.Angles(0, math.pi, 0))
	bench(parent, CFrame.new(30, top, -258) * CFrame.Angles(0, math.pi, 0))
end

-- Gemeinschafts-Windrad auf einem flachen Hügel, davor ein kleines Solarfeld
local function communityTurbine(parent: Instance, top: number, rng: Random)
	curbRing(parent, top, -54, 54, -334, -427)
	Workspace.Terrain:FillBall(Vector3.new(0, -16, -372), 22, Enum.Material.Grass)
	local model = TurbineBuilder.build(0, CFrame.new(0, top + 1.5, -372), parent)
	CollectionService:RemoveTag(model, "Turbine") -- kein Park-Rotor: dreht über AmbientController
	model:SetAttribute("SpinSpeed", 1.3)
	CollectionService:AddTag(model, "Spin")
	model.Name = "CommunityTurbine"
	for row = 0, 3 do
		local z = -400 - row * 6.5
		for _, x in { -30, 30 } do
			local pv = box(parent, "SolarRow", Vector3.new(36, 0.2, 4), CFrame.new(x, top + 1.6, z) * CFrame.Angles(math.rad(-22), 0, 0), Color3.fromRGB(34, 52, 88))
			pv.Reflectance = 0.3
			box(parent, "SolarRack", Vector3.new(34, 1.2, 0.4), CFrame.new(x, top + 0.6, z), STEEL, Enum.Material.Metal)
		end
	end
	for _, p in { { -46, -344 }, { 46, -344 }, { -24, -352 }, { 26, -350 } } do
		tree(parent, p[1], p[2], top, rng)
	end
end

-- Hinterland: Hügel (Terrain), Onshore-Windräder auf den Kuppen, Hochspannungsleitung davor
local function countryside(parent: Instance, top: number, width: number)
	local terrain = Workspace.Terrain
	local span = width + 1200
	local half = (width + 3000) / 2 -- Rand des Geländes (WorldBuilder.buildTerrain)
	local rng = Random.new(11)
	local k = 0
	-- Alle Gras-Kugeln merken: Bodenhöhe für Bäume wird daraus berechnet (Strahlen treffen frisch
	-- gefülltes Gelände noch nicht zuverlässig)
	local balls: { { c: Vector3, r: number } } = {}
	local function hill(c: Vector3, r: number)
		terrain:FillBall(c, r, Enum.Material.Grass)
		table.insert(balls, { c = c, r = r })
	end
	local function groundY(x: number, z: number): number
		local y = top
		for _, b in balls do
			local d2 = b.r * b.r - (x - b.c.X) ^ 2 - (z - b.c.Z) ^ 2
			if d2 > 0 then
				y = math.max(y, b.c.Y + math.sqrt(d2))
			end
		end
		return y
	end
	-- Sanfte Hügelkette: flache Kugelkappe (großer Radius, wenig Höhe) plus kleinere Kuppe obenauf,
	-- dazwischen niedrige Sättel; statt einzelner steiler Halbkugeln
	for x = -span / 2 + 120, span / 2 - 120, 230 do
		local hx = x + rng:NextNumber(-40, 40)
		local hz = -600 + rng:NextNumber(-30, 30)
		local r1, h1 = rng:NextNumber(200, 240), rng:NextNumber(16, 24)
		hill(Vector3.new(hx, top + h1 - r1, hz), r1)
		local r2, h2 = rng:NextNumber(110, 130), h1 + rng:NextNumber(14, 22)
		hill(Vector3.new(hx, top + h2 - r2, hz), r2)
		hill(Vector3.new(hx + 115, top + 10 - 170, hz + rng:NextNumber(-20, 20)), 170)
		if math.abs(hx) < width / 2 + 100 then
			k += 1
			local model = TurbineBuilder.build(k, CFrame.new(hx, top + h2 - 2, hz), parent)
			CollectionService:RemoveTag(model, "Turbine")
			model:SetAttribute("SpinSpeed", 1.2 + rng:NextNumber(0, 0.4))
			CollectionService:AddTag(model, "Spin")
			model.Name = "OnshoreTurbine"
		end
	end
	-- Felder-Flickenteppich hinter den Hügeln (nur flacher Boden: y-Fenster knapp um die Oberfläche)
	terrain:SetMaterialColor(Enum.Material.LeafyGrass, Color3.fromRGB(176, 172, 86)) -- reifes Getreide
	terrain:SetMaterialColor(Enum.Material.Ground, Color3.fromRGB(128, 100, 70)) -- gepflügter Acker
	terrain:SetMaterialColor(Enum.Material.Rock, Color3.fromRGB(122, 116, 108)) -- warmer Fels statt Blaugrau
	for fx = -half + 80, half - 200, 150 do
		for fz = -740, -1000, -100 do
			local pick = rng:NextInteger(1, 4)
			if pick < 4 then
				local x0, z0 = fx + rng:NextNumber(-10, 10), fz + rng:NextNumber(-8, 8)
				local region = Region3.new(Vector3.new(x0, top - 8, z0 - 84), Vector3.new(x0 + 136, top + 4, z0)):ExpandToGrid(4)
				terrain:ReplaceMaterial(region, 4, Enum.Material.Grass, if pick == 1 then Enum.Material.Ground else Enum.Material.LeafyGrass)
			end
		end
	end
	-- Bergkette als Horizont hinten und an beiden Seiten: gestuft (Grasfuß, Fels, Gipfel), Schneekappe auf hohen Gipfeln
	local function mountain(mx: number, mz: number, peak: number, r: number)
		-- Kegel aus gestapelten, kleiner werdenden Kugeln (je Lage leicht versetzt = zerklüftet)
		local layers: { { r: number, p: number, m: Enum.Material } } = {
			{ r = 1, p = 0.22, m = Enum.Material.Grass }, { r = 0.62, p = 0.42, m = Enum.Material.Rock },
			{ r = 0.42, p = 0.6, m = Enum.Material.Rock }, { r = 0.28, p = 0.78, m = Enum.Material.Rock },
			{ r = 0.17, p = 0.92, m = Enum.Material.Rock }, { r = 0.1, p = 1, m = Enum.Material.Rock },
		}
		for i, l in layers do
			local lr, lp = r * l.r, peak * l.p
			local j = if i > 1 then r * 0.08 else 0
			terrain:FillBall(Vector3.new(mx + rng:NextNumber(-j, j), top + lp - lr, mz + rng:NextNumber(-j, j) * 0.5), lr, l.m)
		end
		if peak > 130 then
			terrain:FillBall(Vector3.new(mx, top + peak - r * 0.11, mz), r * 0.13, Enum.Material.Snow) -- ragt nur knapp über den Fels
		end
	end
	for mx = -half, half, 200 do
		mountain(mx + rng:NextNumber(-50, 50), -1120 + rng:NextNumber(-30, 30), rng:NextNumber(120, 200), rng:NextNumber(230, 280))
	end
	for _, side in { -1, 1 } do
		for mz = -960, 100, 176 do -- bis ins Meer: Felskap schließt die Küste seitlich ab
			mountain(side * (half - 40), mz + rng:NextNumber(-30, 30), rng:NextNumber(80, 140), rng:NextNumber(200, 240))
		end
	end
	-- Wäldchen auf Hügeln und Wiesen (nicht in den Bergen, nicht unter der Stromtrasse, Stadtrand frei)
	for _ = 1, 45 do -- Haine: je 4–8 Bäume dicht beieinander
		local cx, cz = rng:NextNumber(-half + 300, half - 300), rng:NextNumber(-900, -500) -- groundY kennt die Berge nicht: Abstand halten
		if math.abs(cx) < 230 and cz > -520 then
			continue
		end
		for _ = 1, rng:NextInteger(4, 8) do
			local x, z = cx + rng:NextNumber(-22, 22), cz + rng:NextNumber(-22, 22)
			if math.abs(z + 470) > 14 then
				tree(parent, x, z, groundY(x, z) - 0.3, rng)
			end
		end
	end
	for _ = 1, 70 do -- Küstenwiesen neben den Plots (Land-Streifen x > 1024, flach)
		local x, z = rng:NextNumber(1060, half - 300) * (if rng:NextNumber() < 0.5 then -1 else 1), rng:NextNumber(-420, -40)
		tree(parent, x, z, top - 0.6, rng)
	end
	-- Verborgene Masse unter y = -40 (Kugel-Unterseiten von Hügeln und Bergen) wieder leeren: spart Millionen Voxel
	-- (Speicher, Replikation, Start). Sichtbar ist dort nichts: Meeresboden -16, Land-Unterkante -6.
	-- in Kacheln: FillBlock lehnt zu große Bereiche ab („Extents are too large“)
	for ax = -half - 300, half + 300 - 1, 512 do
		for az = -1500, 1300 - 1, 512 do
			terrain:FillBlock(CFrame.new(ax + 256, -240, az + 256), Vector3.new(512, 400, 512), Enum.Material.Air)
		end
	end
	for i = 0, 14 do
		local x = -1120 + i * 160
		make("TrussPart", parent, "Pylon", Vector3.new(2, 38, 2), CFrame.new(x, top + 19, -470), STEEL, Enum.Material.Metal, true)
		box(parent, "PylonPeak", Vector3.new(0.6, 4, 0.6), CFrame.new(x, top + 40, -470), STEEL, Enum.Material.Metal)
		for _, y in { 34, 28 } do
			box(parent, "PylonArm", Vector3.new(0.8, 0.8, 18), CFrame.new(x, top + y, -470), STEEL, Enum.Material.Metal)
			if i > 0 then
				for _, dz in { -8.5, 8.5 } do
					box(parent, "Cable", Vector3.new(160, 0.15, 0.15), CFrame.new(x - 80, top + y - 0.6, -470 + dz), Color3.fromRGB(40, 40, 44))
				end
			end
		end
	end
end

-- Baut Stadt und Hinterland in parent (Ordner „Town“). top = Oberkante Land, width = Weltbreite.
function TownBuilder.build(parent: Instance, top: number, width: number)
	local town = Instance.new("Folder")
	town.Name = "Town"
	local rng = Random.new(7)
	streets(town, top)
	square(town, top, rng)
	millPark(town, top, rng)
	communityTurbine(town, top, rng)
	for _, s in { -1, 1 } do
		local x0, x1 = if s > 0 then 70 else -198, if s > 0 then 198 else -70
		block(town, top, x0, x1, -118, -210, rng, s < 0)
		block(town, top, x0, x1, -226, -318, rng, false)
		block(town, top, x0, x1, -334, -427, rng, false)
	end
	for i, stand in PlotLayout.carStands() do
		carStand(town, top, i, stand.x, stand.z)
	end
	countryside(town, top, width)
	town.Parent = parent
end

return TownBuilder

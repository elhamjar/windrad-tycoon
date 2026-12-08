--!strict
-- ParkVisuals: macht Ausbauten im Werkshof sichtbar (Ordner Plot.Facilities). Je Gruppe ein Unterordner mit Attribut
-- Level; neu gebaut wird nur, wenn sich die Stufe ändert. Nur Deko (nicht kollidierend), Lage relativ zur Plotmitte:
--   Umspannwerk (−22, −40): Trafos nach Netzanschluss-Stufe     Solarfeld (+6..+42, −54..−100): 2 Reihen je Stufe
--   Batterie (−9, ab −54): 1 Container je Stufe                 Elektrolyseur (−30, ab −56): 1 Tank je Stufe
--   Wartungshafen: Kran am Anleger ab Stufe 1                   Hubschrauber: Landeplatz auf dem Betriebsgebäude
-- Budget voll ausgebaut ≈ 55 Teile je Plot.

local WorldBuilder = require(script.Parent.WorldBuilder)

local ParkVisuals = {}

export type Levels = { cable: number, pv: number, bat: number, ely: number, port: number, heli: number }

local UPRIGHT = CFrame.Angles(0, 0, math.rad(90))
local STEEL = Color3.fromRGB(70, 78, 88)

local function deco(parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3, props: { [string]: any }?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored, p.CanCollide, p.CanTouch, p.CanQuery, p.CastShadow = true, false, false, false, true
	p.Size, p.CFrame, p.Color = size, cf, color
	p.Material = Enum.Material.SmoothPlastic
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	if props then
		for k, v in props do
			(p :: any)[k] = v
		end
	end
	p.Parent = parent
	return p
end

local BUILD: { [string]: (f: Folder, x: number, top: number, lvl: number) -> () } = {
	cable = function(f, x, top, lvl)
		for k = 1, math.min(4, math.ceil(lvl / 2)) do -- 1 Trafo je 2 Stufen, höchstens 4
			local tx = x - 22 + (k - 2.5) * 5
			deco(f, "Transformer", Vector3.new(3.4, 3.6, 4), CFrame.new(tx, top + 1.8, -41), Color3.fromRGB(120, 132, 120))
			deco(f, "Bushing", Vector3.new(1.6, 0.6, 0.6), CFrame.new(tx, top + 4.4, -41) * UPRIGHT, Color3.fromRGB(160, 96, 70),
				{ Shape = Enum.PartType.Cylinder })
		end
	end,
	pv = function(f, x, top, lvl)
		for r = 1, math.min(10, lvl * 2) do
			local z = -52 - r * 4.6
			deco(f, "SolarPanel", Vector3.new(36, 0.25, 3.2), CFrame.new(x + 24, top + 1.6, z) * CFrame.Angles(math.rad(-25), 0, 0),
				Color3.fromRGB(34, 52, 92), { Material = Enum.Material.Glass, Reflectance = 0.25 })
			deco(f, "SolarRail", Vector3.new(36, 1, 0.3), CFrame.new(x + 24, top + 0.6, z), STEEL, { CastShadow = false })
		end
	end,
	bat = function(f, x, top, lvl)
		for k = 1, math.min(5, lvl) do
			local z = -50 - k * 9.5
			deco(f, "Battery", Vector3.new(3.4, 3.4, 8.4), CFrame.new(x - 9, top + 1.7, z), Color3.fromRGB(236, 238, 236))
			deco(f, "BatteryLight", Vector3.new(3.5, 0.3, 8.5), CFrame.new(x - 9, top + 2.8, z), Color3.fromRGB(38, 198, 178),
				{ Material = Enum.Material.Neon, CastShadow = false })
		end
	end,
	ely = function(f, x, top, lvl)
		for k = 1, math.min(5, lvl) do
			local z = -50 - k * 9
			deco(f, "H2Tank", Vector3.new(10, 5.5, 5.5), CFrame.new(x - 31, top + 5, z) * UPRIGHT, Color3.fromRGB(230, 236, 240),
				{ Shape = Enum.PartType.Cylinder })
			deco(f, "H2Band", Vector3.new(1, 5.7, 5.7), CFrame.new(x - 31, top + 7.5, z) * UPRIGHT, Color3.fromRGB(70, 140, 210),
				{ Shape = Enum.PartType.Cylinder, CastShadow = false })
		end
	end,
	port = function(f, x, top, lvl)
		if lvl < 1 then
			return
		end
		local h = 8 + lvl * 2 -- Kran wächst mit der Stufe
		deco(f, "CraneMast", Vector3.new(1.2, h, 1.2), CFrame.new(x + 26, top + h / 2, 20), Color3.fromRGB(240, 190, 40))
		deco(f, "CraneJib", Vector3.new(1, 1, 12), CFrame.new(x + 26, top + h, 15), Color3.fromRGB(240, 190, 40))
		deco(f, "CraneHook", Vector3.new(0.2, h * 0.6, 0.2), CFrame.new(x + 26, top + h * 0.7, 10), STEEL, { CastShadow = false })
	end,
	heli = function(f, x, top, lvl)
		if lvl < 1 then
			return
		end
		deco(f, "Helipad", Vector3.new(0.2, 9, 9), CFrame.new(x + 22, top + 8.7, -38) * UPRIGHT, Color3.fromRGB(60, 140, 80),
			{ Shape = Enum.PartType.Cylinder })
		deco(f, "HelipadMark", Vector3.new(0.21, 5, 1), CFrame.new(x + 22, top + 8.72, -38) * UPRIGHT, Color3.fromRGB(245, 245, 245),
			{ CastShadow = false })
	end,
}

-- levels = nil räumt alles ab (Plot freigegeben).
function ParkVisuals.sync(plot: Model, levels: Levels?)
	local root = plot:FindFirstChild("Facilities")
	local pad = plot.PrimaryPart
	if not root or not pad then
		return
	end
	local x, top = pad.Position.X, WorldBuilder.LAND_TOP
	for kind, build in BUILD do
		local lvl = if levels then math.max(0, math.floor((levels :: any)[kind] or 0)) else 0
		local group = root:FindFirstChild(kind)
		if group and group:GetAttribute("Level") == lvl then
			continue
		end
		if group then
			group:Destroy()
		end
		if lvl > 0 then
			local f = Instance.new("Folder")
			f.Name = kind
			f:SetAttribute("Level", lvl)
			build(f, x, top, lvl)
			f.Parent = root
		end
	end
end

return ParkVisuals

--!strict
-- ShipController: Wartungsschiffe je belegtem Plot, nur lokal (keine Server-Teile, flüssige Fahrt).
-- Anzahl = Spieler-Attribut Ships (höchstens MAX_SHIPS); läuft eine Reparatur (TurbineStates „r“), fährt je Auftrag ein
-- Schiff vom Anleger (Plotmitte +22) zur Turbine und danach zurück. Turbinen über RENDER_CAP haben kein Modell,
-- ihr Platz im Raster (PlotLayout.slot) bleibt aber gleich, das Schiff fährt also trotzdem an die richtige Stelle.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local WindConfig = require(Shared.Config.WindConfig)
local PlotLayout = require(Shared.PlotLayout)

local ShipController = {}

local SPEED = 16 -- studs/s
local TURN = 3 -- Kursänderung (rad/s)

type Ship = { model: Model, root: BasePart, pos: Vector3, heading: number }
local fleets: { [number]: { Ship } } = {} -- PlotIndex -> Schiffe

local folder = Instance.new("Folder")
folder.Name = "ClientShips"

local function piece(model: Model, size: Vector3, offset: CFrame, color: Color3, material: Enum.Material?): Part
	local p = Instance.new("Part")
	p.Anchored, p.CanCollide, p.CanTouch, p.CanQuery = true, false, false, false
	p.Size, p.Color = size, color
	p.Material = material or Enum.Material.SmoothPlastic
	p.CFrame = offset
	p.Parent = model
	return p
end

-- 4 Teile: Rumpf, Deckstreifen, Steuerhaus, Signallicht. Bug zeigt nach lokal −Z.
local function newShip(): Ship
	local model = Instance.new("Model")
	model.Name = "ServiceShip"
	local root = piece(model, Vector3.new(3.2, 1.4, 9), CFrame.new(), Color3.fromRGB(236, 120, 40))
	piece(model, Vector3.new(3.3, 0.3, 9.1), CFrame.new(0, 0.6, 0), Color3.fromRGB(240, 240, 236))
	piece(model, Vector3.new(2.4, 2, 2.8), CFrame.new(0, 1.7, 1.6), Color3.fromRGB(240, 240, 236))
	piece(model, Vector3.new(0.5, 0.5, 0.5), CFrame.new(0, 2.9, 1.6), Color3.fromRGB(255, 200, 60), Enum.Material.Neon)
	model.PrimaryPart = root
	model.Parent = folder
	return { model = model, root = root, pos = Vector3.zero, heading = math.pi }
end

local function berth(px: number, i: number): Vector3
	local side = if i % 2 == 1 then -4.5 else 4.5
	return Vector3.new(px + 22 + side, 0.2, 4 + ((i - 1) // 2) * 9)
end

local function ownerOfPlot(index: number): Player?
	for _, p in Players:GetPlayers() do
		if p:GetAttribute("PlotIndex") == index then
			return p
		end
	end
	return nil
end

function ShipController.start()
	folder.Parent = Workspace
	local t0 = os.clock()
	RunService.Heartbeat:Connect(function(dt: number)
		local now = os.clock() - t0
		for index = 1, WindConfig.PLOT_COUNT do
			local owner = ownerOfPlot(index)
			local want = if owner then math.clamp(tonumber(owner:GetAttribute("Ships")) or 0, 0, WindConfig.MAX_SHIPS) else 0
			local fleet: { Ship } = fleets[index] or {}
			fleets[index] = fleet
			local px = PlotLayout.plotX(index)
			while #fleet < want do
				local s = newShip()
				s.pos = berth(px, #fleet + 1)
				table.insert(fleet, s)
			end
			while #fleet > want do
				(table.remove(fleet) :: Ship).model:Destroy()
			end
			if want == 0 then
				continue
			end
			-- Ziele: je laufender Reparatur das nächste freie Schiff
			local states = owner and owner:GetAttribute("TurbineStates")
			local targets: { Vector3 } = {}
			if type(states) == "string" then
				for k = 1, #states do
					if #targets >= #fleet then
						break
					end
					if string.byte(states, k) == 114 then -- "r"
						local dx, dz = PlotLayout.slot(k)
						table.insert(targets, Vector3.new(px + dx - 5, 0.2, dz - 2))
					end
				end
			end
			for i, s in fleet do
				local goal = targets[i] or berth(px, i)
				local delta = Vector3.new(goal.X - s.pos.X, 0, goal.Z - s.pos.Z)
				local dist = delta.Magnitude
				if dist > 0.5 then
					local course = math.atan2(-delta.X, -delta.Z)
					local diff = (course - s.heading + math.pi) % (2 * math.pi) - math.pi
					s.heading += math.clamp(diff, -TURN * dt, TURN * dt)
					s.pos += delta.Unit * math.min(dist, SPEED * dt)
				end
				local bob = math.sin(now * 1.6 + i + index) * 0.15
				s.model:PivotTo(CFrame.new(s.pos.X, s.pos.Y + bob, s.pos.Z) * CFrame.Angles(0, s.heading, math.sin(now + i) * 0.04))
			end
		end
	end)
end

return ShipController

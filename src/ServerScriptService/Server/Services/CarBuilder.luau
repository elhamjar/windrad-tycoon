--!strict
-- CarBuilder (M13): kleines E-Auto aus Teilen, 10.4 lang, 5.6 breit, Front = lokal −Z, base = Boden unter der Mitte.
-- drivable = true: Cabrio mit VehicleSeat „DriverSeat“ (Beifahrersitz nur Optik), alles unverankert und an die unsichtbare,
-- reibungsfreie Kufe „Skid“ (PrimaryPart) geschweißt; LinearVelocity/AngularVelocity an der Kufe stellt der
-- Fahrer-Client (CarController). Tag „Car“. Sonst verankerte Deko mit geschlossener Kabine (Einfahrten).

local CollectionService = game:GetService("CollectionService")

local CarBuilder = {}

CarBuilder.COLORS = {
	Color3.fromRGB(38, 198, 178), Color3.fromRGB(226, 84, 84), Color3.fromRGB(86, 142, 196), Color3.fromRGB(240, 200, 70),
	Color3.fromRGB(242, 244, 244), Color3.fromRGB(70, 78, 88), Color3.fromRGB(240, 150, 60), Color3.fromRGB(130, 110, 190),
}

local L, W = 10.4, 5.6
local DARK = Color3.fromRGB(34, 36, 40)
local GLASS = Color3.fromRGB(70, 96, 118)

function CarBuilder.build(base: CFrame, color: Color3, drivable: boolean): Model
	local model = Instance.new("Model")
	model.Name = if drivable then "Car" else "ParkedCar"
	local parts: { BasePart } = {}
	local function add(class: string, name: string, size: Vector3, cf: CFrame, col: Color3, material: Enum.Material?): BasePart
		local p: BasePart = Instance.new(class :: any) :: any
		p.Name = name
		p.Size = size
		p.CFrame = base * cf
		p.Color = col
		p.Material = material or Enum.Material.SmoothPlastic
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.Anchored = not drivable
		p.CanCollide, p.CanTouch, p.CanQuery, p.CastShadow = false, false, false, false
		p.Massless = drivable
		p.Parent = model
		table.insert(parts, p)
		return p
	end
	local function wheelLike(name: string, len: number, d: number, cf: CFrame, col: Color3)
		local p = add("Part", name, Vector3.new(len, d, d), cf, col);
		(p :: Part).Shape = Enum.PartType.Cylinder
	end

	local body = add("Part", "Body", Vector3.new(W, 1.6, L), CFrame.new(0, 1.9, 0), color)
	body.CanCollide, body.CanQuery, body.CastShadow = true, true, true
	add("Part", "Stripe", Vector3.new(1, 0.05, 3.4), CFrame.new(0, 2.72, -3.2), Color3.fromRGB(245, 245, 245))
	for _, z in { -1, 1 } do
		add("Part", "Bumper", Vector3.new(W + 0.2, 0.6, 0.4), CFrame.new(0, 1.3, z * (L / 2 + 0.1)), DARK)
		for _, x in { -1, 1 } do
			add("Part", if z < 0 then "Headlight" else "Taillight", Vector3.new(1.1, 0.45, 0.1), CFrame.new(x * 1.9, 2.15, z * (L / 2 + 0.02)),
				if z < 0 then Color3.fromRGB(255, 240, 210) else Color3.fromRGB(220, 40, 40), Enum.Material.Neon)
			wheelLike("Wheel", 0.9, 2.3, CFrame.new(x * (W / 2 - 0.25), 1.15, z * 3.3), DARK)
			wheelLike("Hubcap", 0.95, 1.1, CFrame.new(x * (W / 2 - 0.25), 1.15, z * 3.3), Color3.fromRGB(190, 194, 198))
		end
	end

	if not drivable then
		local cabin = add("Part", "Cabin", Vector3.new(W - 0.4, 1.8, 5.2), CFrame.new(0, 3.6, 0.6), GLASS)
		cabin.Reflectance = 0.3
		add("Part", "Roof", Vector3.new(W - 0.2, 0.3, 4.6), CFrame.new(0, 4.6, 0.7), color)
		model.PrimaryPart = body
		return model
	end

	local shield = add("Part", "Windshield", Vector3.new(W - 0.6, 1.6, 0.15), CFrame.new(0, 3.5, -1.4) * CFrame.Angles(math.rad(25), 0, 0), GLASS)
	shield.Transparency = 0.45
	add("Part", "RearDeck", Vector3.new(W, 0.6, 2.4), CFrame.new(0, 3, 3.9), color)
	for _, x in { -1.3, 1.3 } do
		add("Part", "SeatBack", Vector3.new(2, 2, 0.4), CFrame.new(x, 3.8, 2.3), DARK)
	end
	local seat = Instance.new("VehicleSeat")
	seat.Name = "DriverSeat"
	seat.Size = Vector3.new(2, 0.4, 2)
	seat.CFrame = base * CFrame.new(-1.3, 2.9, 1.1)
	seat.Color = DARK
	seat.HeadsUpDisplay = false
	seat.MaxSpeed = 0 -- Antrieb kommt nicht vom Sitz, sondern von CarController
	seat.Massless = true
	seat.CanTouch = true -- Sitzen per Berühren erlaubt (Besitzer prüft CarService)
	seat.Parent = model
	table.insert(parts, seat)
	-- Beifahrersitz nur Optik: ein echter Seat fängt den Fahrer beim Aussteigen sofort wieder ein
	add("Part", "PassengerSeat", Vector3.new(2, 0.4, 2), CFrame.new(1.3, 2.9, 1.1), DARK)

	-- Kufe: unsichtbarer Träger ohne Kollision; die Fahrhöhe hält CarController per Bodenstrahl (Y der LinearVelocity),
	-- so rollt das Auto über Bordsteine. Mit Wänden kollidiert die Karosserie. Räder sind nur Optik.
	local skid = add("Part", "Skid", Vector3.new(W - 0.4, 1, L - 0.6), CFrame.new(0, 0.6, 0), color)
	skid.Transparency = 1
	skid.CanCollide = false
	skid.Massless = false
	skid.CustomPhysicalProperties = PhysicalProperties.new(0.7, 0, 0, 100, 100)
	body.CustomPhysicalProperties = PhysicalProperties.new(0.1, 0, 0, 100, 100)
	for _, p in parts do
		p.Anchored = false
		if p ~= skid then
			local weld = Instance.new("WeldConstraint")
			weld.Part0 = skid
			weld.Part1 = p
			weld.Parent = p
		end
	end
	model.PrimaryPart = skid
	local att = Instance.new("Attachment")
	att.Name = "Drive"
	att.Parent = skid
	local lv = Instance.new("LinearVelocity")
	lv.Attachment0 = att
	lv.RelativeTo = Enum.ActuatorRelativeTo.World
	lv.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
	lv.ForceLimitsEnabled = true
	lv.ForceLimitMode = Enum.ForceLimitMode.PerAxis
	lv.MaxAxesForce = Vector3.new(15000, 1e5, 15000) -- Y trägt das Auto (Schwebehöhe, CarController)
	lv.VectorVelocity = Vector3.zero
	lv.Parent = skid
	local av = Instance.new("AngularVelocity")
	av.Attachment0 = att
	av.RelativeTo = Enum.ActuatorRelativeTo.World
	av.MaxTorque = 1e6 -- hält Nicken und Rollen bei 0: das Auto kippt nicht
	av.AngularVelocity = Vector3.zero
	av.Parent = skid
	CollectionService:AddTag(model, "Car")
	return model
end

return CarBuilder

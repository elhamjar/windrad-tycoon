--!strict
-- NpcService (M13): Bewohner aus NpcData als R15-Figuren (HumanoidDescription: Hautfarbe, „Kleidung“ als Körperfarbe,
-- einfacher Hut als Teil). Namensschild über dem Kopf, ProximityPrompt „Talk“ (Taste F, Attribut NpcId); den Dialog
-- zeigt der Client (DialogController), der Server schickt nichts. Steher sind verankert und spielen Idle,
-- Läufer gehen ihre Wegpunkte im Kreis (Humanoid:MoveTo) mit Lauf-Animation. Figuren sind in der Gruppe „Characters“,
-- Autos fahren also durch sie hindurch. Fehlt der Avatar-Dienst (z. B. offline), fehlt nur die Figur.

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local NpcData = require(Shared.NpcData)

local CarService = require(script.Parent.CarService)

local NpcService = {}

-- Standard-Animationen von Roblox (R15)
local IDLE = "rbxassetid://507766388"
local WALK = "rbxassetid://507777826"

local function rgb(t: { number }): Color3
	return Color3.fromRGB(t[1], t[2], t[3])
end

local function groundY(x: number, z: number, top: number, ignore: { Instance }): number
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	-- knapp über dem Boden starten: unter Dächern (Markthalle) soll der Strahl den Hallenboden treffen, nicht das Dach
	local hit = Workspace:Raycast(Vector3.new(x, top + 6, z), Vector3.new(0, -20, 0), params)
	return if hit then hit.Position.Y else top
end

local function hat(model: Model, kind: string, color: Color3)
	local head = model:FindFirstChild("Head")
	if not head or not head:IsA("BasePart") then
		return
	end
	local p = Instance.new("Part")
	p.Name = "Hat"
	p.CanCollide, p.CanTouch, p.CanQuery, p.Massless = false, false, false, true
	p.Material = Enum.Material.SmoothPlastic
	if kind == "hardhat" then
		p.Size, p.Color = Vector3.new(1.5, 0.7, 1.6), Color3.fromRGB(250, 204, 40)
		p.CFrame = head.CFrame * CFrame.new(0, 0.6, 0)
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Parent = p
	elseif kind == "tophat" then
		p.Shape = Enum.PartType.Cylinder
		p.Size, p.Color = Vector3.new(1.1, 1.1, 1.1), Color3.fromRGB(30, 30, 34)
		p.CFrame = head.CFrame * CFrame.new(0, 0.95, 0) * CFrame.Angles(0, 0, math.rad(90))
	else
		p.Size, p.Color = Vector3.new(1.3, 0.35, 1.3), color
		p.CFrame = head.CFrame * CFrame.new(0, 0.55, -0.1)
	end
	local weld = Instance.new("WeldConstraint")
	weld.Part0, weld.Part1 = head, p
	weld.Parent = p
	p.Parent = model
end

local function nameplate(root: BasePart, name: string, role: string)
	local gui = Instance.new("BillboardGui")
	gui.Name = "Nameplate"
	gui.Size = UDim2.fromOffset(200, 44)
	gui.StudsOffset = Vector3.new(0, 3.6, 0)
	gui.MaxDistance = 70
	gui.Parent = root
	local function line(text: string, font: Enum.Font, color: Color3, y: number, h: number)
		local l = Instance.new("TextLabel")
		l.BackgroundTransparency = 1
		l.Size = UDim2.fromScale(1, h)
		l.Position = UDim2.fromScale(0, y)
		l.Font = font
		l.TextColor3 = color
		l.TextStrokeTransparency = 0.5
		l.TextScaled = true
		l.Text = text
		l.Parent = gui
	end
	line(name, Enum.Font.BuilderSansBold, Color3.new(1, 1, 1), 0, 0.6)
	line(role, Enum.Font.BuilderSansMedium, Color3.fromRGB(38, 198, 178), 0.58, 0.42)
end

local function play(humanoid: Humanoid, id: string, looped: boolean): AnimationTrack?
	local animator = humanoid:FindFirstChildOfClass("Animator") or Instance.new("Animator", humanoid)
	local anim = Instance.new("Animation")
	anim.AnimationId = id
	local ok, track = pcall(function()
		return (animator :: Animator):LoadAnimation(anim)
	end)
	if ok and track then
		track.Looped = looped
		track:Play()
		return track
	end
	return nil
end

local function spawnNpc(npc: NpcData.Npc, folder: Folder, top: number)
	local desc = Instance.new("HumanoidDescription")
	local skin, shirt, pants = rgb(npc.skin), rgb(npc.shirt), rgb(npc.pants)
	desc.HeadColor, desc.LeftArmColor, desc.RightArmColor = skin, shirt, shirt
	desc.TorsoColor, desc.LeftLegColor, desc.RightLegColor = shirt, pants, pants
	local ok, model = pcall(function()
		return Players:CreateHumanoidModelFromDescription(desc, Enum.HumanoidRigType.R15)
	end)
	if not ok or not model then
		warn("[NPC] Figur nicht erstellt:", npc.id, model)
		return
	end
	local humanoid = model:FindFirstChildOfClass("Humanoid") :: Humanoid
	local root = model:FindFirstChild("HumanoidRootPart") :: BasePart
	model.Name = npc.name
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.WalkSpeed = npc.speed or 8
	for _, d in model:GetDescendants() do
		if d:IsA("LocalScript") or d:IsA("Script") then
			d:Destroy() -- kein Animate-Skript: Animationen spielt der Server
		end
	end
	if npc.hat then
		hat(model, npc.hat, shirt)
	end
	nameplate(root, npc.name, npc.role)
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Talk"
	prompt.ObjectText = npc.name
	prompt.KeyboardKeyCode = Enum.KeyCode.F -- E bleibt für Markt und Autos
	prompt.GamepadKeyCode = Enum.KeyCode.ButtonY
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false
	prompt:SetAttribute("NpcId", npc.id)
	prompt.Parent = root

	local x, z = npc.at[1], npc.at[2]
	local y = groundY(x, z, top, { folder, Workspace:FindFirstChild("Cars") :: Instance }) + humanoid.HipHeight + root.Size.Y / 2
	local pos = Vector3.new(x, y, z)
	model:PivotTo(CFrame.lookAt(pos, pos + Vector3.new(npc.face[1], 0, npc.face[2])))
	CarService.markCharacter(model)
	local path = npc.path
	if not path then
		root.Anchored = true
	end
	model.Parent = folder
	if not path then
		play(humanoid, IDLE, true)
		return
	end
	root:SetNetworkOwner(nil)
	local walk = play(humanoid, WALK, true)
	if walk then
		walk:AdjustSpeed(humanoid.WalkSpeed / 12)
	end
	task.spawn(function()
		local k = 1
		while model.Parent and humanoid.Health > 0 do
			k = k % #path + 1
			humanoid:MoveTo(Vector3.new(path[k][1], y, path[k][2]))
			humanoid.MoveToFinished:Wait() -- endet spätestens nach 8 s, auch wenn etwas im Weg steht
		end
	end)
end

function NpcService.init(top: number)
	local folder = Instance.new("Folder")
	folder.Name = "NPCs"
	folder.Parent = Workspace
	for _, npc in NpcData.LIST do
		task.spawn(spawnNpc, npc, folder, top)
	end
end

return NpcService

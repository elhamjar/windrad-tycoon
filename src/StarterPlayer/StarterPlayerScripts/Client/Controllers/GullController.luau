--!strict
-- GullController: goldene Möwen in Workspace.Gulls (vom Server). Fremde Möwen: ProximityPrompt lokal aus.
-- Eigene Möwen: lokales Schweben und langsames Kreisen um den einmal erfassten Server-Pivot (nur Client).

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local GullController = {}

local RADIUS = 3 -- Kreisradius in Studs
local CIRCLE_SPEED = 0.6 -- rad/s
local BOB_HEIGHT = 0.6
local BOB_SPEED = 2

local player = Players.LocalPlayer

-- Eigene Möwen: Basis-Pivot (erst gesetzt, wenn die PrimaryPart da ist) und Phase
local mine: { [Model]: { base: CFrame?, phase: number } } = {}

local function disablePrompt(d: Instance)
	if d:IsA("ProximityPrompt") then
		d.Enabled = false
	end
end

local function setup(model: Model)
	local owner = model:GetAttribute("OwnerId")
	if type(owner) ~= "number" then
		-- OwnerId kommt evtl. nach dem Modell an: dann erneut prüfen
		local conn: RBXScriptConnection
		conn = model:GetAttributeChangedSignal("OwnerId"):Connect(function()
			conn:Disconnect()
			setup(model)
		end)
		return
	end
	if owner == player.UserId then
		mine[model] = { base = nil, phase = math.random() * math.pi * 2 }
		return
	end
	for _, d in model:GetDescendants() do
		disablePrompt(d)
	end
	model.DescendantAdded:Connect(disablePrompt) -- Prompt kann nach dem Modell replizieren
end

local function onChild(child: Instance)
	if child:IsA("Model") and child.Name == "GoldenGull" then
		setup(child)
	end
end

local function watch(folder: Instance)
	for _, child in folder:GetChildren() do
		onChild(child)
	end
	folder.ChildAdded:Connect(onChild)
end

function GullController.start()
	-- Kein WaitForChild: der Server legt den Ordner evtl. erst später an
	local folder = Workspace:FindFirstChild("Gulls")
	if folder then
		watch(folder)
	else
		local conn: RBXScriptConnection
		conn = Workspace.ChildAdded:Connect(function(child)
			if child.Name == "Gulls" then
				conn:Disconnect()
				watch(child)
			end
		end)
	end

	RunService.Heartbeat:Connect(function()
		local t = os.clock()
		for model, state in mine do
			if model.Parent == nil then
				mine[model] = nil
				continue
			end
			if model.PrimaryPart == nil then
				continue -- noch nicht gestreamt
			end
			if state.base == nil then
				state.base = model:GetPivot()
			end
			local base = state.base :: CFrame
			local a = t * CIRCLE_SPEED + state.phase
			-- Blickrichtung entlang der Kreisbahn
			model:PivotTo(base * CFrame.new(math.cos(a) * RADIUS, math.sin(t * BOB_SPEED + state.phase) * BOB_HEIGHT,
				math.sin(a) * RADIUS) * CFrame.Angles(0, math.pi - a, 0))
		end
	end)
end

return GullController

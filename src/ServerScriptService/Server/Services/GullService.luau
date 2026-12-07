--!strict
-- GullService: Goldene Möwe als Weltobjekt (Original Z. 1616, 1665). Der Server setzt je Spieler alle
-- GULL_MIN_S–GULL_MAX_S eine Möwe für GULL_SHOW_S neben dessen Figur; gefangen wird per ProximityPrompt
-- (Maus, Touch, Gamepad). Der Server prüft Besitzer, Existenz und Nähe; die Möwe wird vor der Gutschrift
-- entfernt, ein zweiter Fang ist damit unmöglich. Fremde Möwen blendet der Client aus (GullController).
-- Belohnung und Zähler macht der Aufrufer (onCatch → GoalsLogic.catchGull).

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local WindConfig = require(Shared.Config.WindConfig)

local RateLimiter = require(script.Parent.RateLimiter)

type Gull = { model: Model, untilAt: number }

local GullService = {}

local rng = Random.new()
local folder: Folder
local gulls: { [Player]: Gull } = {}
local nextAt: { [Player]: number } = {}

local function rootOf(player: Player): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function remove(player: Player)
	local gull = gulls[player]
	gulls[player] = nil
	if gull then
		gull.model:Destroy()
	end
end

-- Einfaches Modell: goldener Körper, zwei Flügel, Schnabel (4 Teile, verankert, ohne Kollision).
local function build(player: Player, position: Vector3): Model
	local model = Instance.new("Model")
	model.Name = "GoldenGull"
	model:SetAttribute("OwnerId", player.UserId)
	local function part(name: string, size: Vector3, offset: CFrame, color: Color3): BasePart
		local p = Instance.new("Part")
		p.Name = name
		p.Size = size
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, false, false, false
		p.Material = Enum.Material.Neon
		p.Color = color
		p.CFrame = CFrame.new(position) * offset
		p.Parent = model
		return p
	end
	local gold = Color3.fromRGB(255, 200, 40)
	local body = part("Body", Vector3.new(1.4, 1.2, 2.6), CFrame.identity, gold)
	part("WingL", Vector3.new(3, 0.2, 1.2), CFrame.new(-2, 0.3, 0) * CFrame.Angles(0, 0, math.rad(15)), gold)
	part("WingR", Vector3.new(3, 0.2, 1.2), CFrame.new(2, 0.3, 0) * CFrame.Angles(0, 0, math.rad(-15)), gold)
	part("Beak", Vector3.new(0.4, 0.4, 0.8), CFrame.new(0, 0, -1.6), Color3.fromRGB(255, 130, 20))
	model.PrimaryPart = body
	local light = Instance.new("PointLight")
	light.Color, light.Range, light.Brightness = gold, 10, 2
	light.Parent = body
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Catch"
	prompt.ObjectText = "Golden Gull"
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = WindConfig.GULL_REACH
	prompt.RequiresLineOfSight = false
	prompt.Parent = body
	model.Parent = folder
	return model
end

local function spawnFor(player: Player, root: BasePart)
	local angle = rng:NextNumber() * math.pi * 2
	local distance = 8 + rng:NextNumber() * 6 -- innerhalb der Prompt-Reichweite
	local position = root.Position + Vector3.new(math.cos(angle) * distance, 5, math.sin(angle) * distance)
	local model = build(player, position)
	gulls[player] = { model = model, untilAt = os.clock() + WindConfig.GULL_SHOW_S }
	local prompt = (model.PrimaryPart :: BasePart):FindFirstChildOfClass("ProximityPrompt") :: ProximityPrompt
	prompt.Triggered:Connect(function(by: Player)
		GullService.tryCatch(by, model)
	end)
end

local limiter = RateLimiter.new(4, 2)
local catchHandler: (Player) -> () = function() end

-- Fang nur durch den Besitzer, nur solange die Möwe lebt und nah ist; kein yield bis zur Gutschrift.
function GullService.tryCatch(player: Player, model: Model)
	if not limiter:allow(player) then
		return
	end
	local gull = gulls[player]
	if not gull or gull.model ~= model or model:GetAttribute("OwnerId") ~= player.UserId then
		return
	end
	local root = rootOf(player)
	local body = model.PrimaryPart
	if not root or not body or (root.Position - body.Position).Magnitude > WindConfig.GULL_REACH + 6 then
		return
	end
	remove(player)
	catchHandler(player)
end

local stepPlayer: (Player, number, (Player) -> boolean) -> () -- unten definiert (Möwe je Spieler setzen/entfernen)
local isFast: (Player) -> boolean = function()
	return false
end

-- isReady: Spieler hat einen geladenen Park. onCatch: Belohnung gutschreiben und melden.
-- fast: Perk „Gull food“ (halber Abstand zwischen den Möwen).
function GullService.init(isReady: (Player) -> boolean, onCatch: (Player) -> (), fast: (Player) -> boolean)
	catchHandler = onCatch
	isFast = fast
	folder = Instance.new("Folder")
	folder.Name = "Gulls"
	folder.Parent = Workspace
	Players.PlayerRemoving:Connect(function(player: Player)
		remove(player)
		nextAt[player] = nil
	end)
	task.spawn(function()
		while true do
			task.wait(1)
			local now = os.clock()
			for _, player in Players:GetPlayers() do
				local ok, err = pcall(function()
					stepPlayer(player, now, isReady)
				end)
				if not ok then
					warn("[GullService] Fehler:", err)
				end
			end
		end
	end)
end

function stepPlayer(player: Player, now: number, isReady: (Player) -> boolean)
	local gull = gulls[player]
	if gull and now >= gull.untilAt then
		remove(player) -- entwischt
	end
	if not isReady(player) then
		nextAt[player] = nil
	elseif nextAt[player] == nil then
		nextAt[player] = now + WindConfig.GULL_FIRST_S
	elseif not gulls[player] and now >= nextAt[player] then
		local root = rootOf(player)
		if root then
			spawnFor(player, root)
			nextAt[player] = now + (WindConfig.GULL_MIN_S + rng:NextNumber() * (WindConfig.GULL_MAX_S - WindConfig.GULL_MIN_S))
				/ (if isFast(player) then 2 else 1)
		end
	end
end

return GullService

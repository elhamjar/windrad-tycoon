--!strict
-- PlotService: vergibt Plots beim Beitritt, teleportiert auf das eigene Pad und gibt sie beim Verlassen frei.
-- Der Server ist alleinige Quelle für Besitz: Plot-Attribut OwnerUserId (0 = frei),
-- Spieler-Attribut PlotIndex (-1 = kein Plot frei). Andere Services hängen sich über onAssigned ein.

local Players = game:GetService("Players")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Remotes = require(Shared.Remotes)
local DataService = require(script.Parent.DataService)

type Callback = (player: Player, plot: Model) -> ()

local PlotService = {}

local plots: { Model } = {}
local plotByPlayer: { [Player]: Model } = {}
local assignedCallbacks: { Callback } = {}

local function setOwnerLabel(plot: Model, text: string)
	local label = plot:FindFirstChild("OwnerLabel", true)
	if label and label:IsA("TextLabel") then
		label.Text = text
	end
end

local function teleportToPlot(player: Player, plot: Model)
	local character = player.Character
	local root = character and character:WaitForChild("HumanoidRootPart", 10)
	if not root or not character or plotByPlayer[player] ~= plot or character.Parent == nil then
		return
	end
	-- Auf das Pad, Blick aufs Meer (+Z) zu den eigenen Turbinen
	local pad = plot.PrimaryPart :: BasePart
	local position = pad.Position + Vector3.new(0, 4, 0)
	character:PivotTo(CFrame.lookAt(position, position + Vector3.new(0, 0, 1)))
end

local function assign(player: Player)
	if plotByPlayer[player] then
		return
	end
	for _, plot in plots do
		if plot:GetAttribute("OwnerUserId") == 0 then
			plot:SetAttribute("OwnerUserId", player.UserId)
			setOwnerLabel(plot, player.DisplayName .. "'s Wind Park")
			plotByPlayer[player] = plot
			player:SetAttribute("PlotIndex", plot:GetAttribute("PlotIndex"))
			for _, callback in assignedCallbacks do
				task.spawn(callback, player, plot)
			end
			if player.Character then
				task.spawn(teleportToPlot, player, plot)
			end
			return
		end
	end
	player:SetAttribute("PlotIndex", -1)
	warn(("[PlotService] Kein freier Plot für %s"):format(player.Name))
	Remotes.event("Notify"):FireClient(player, "Server is full right now. Please join another server.", "error")
end

local function release(player: Player)
	local plot = plotByPlayer[player]
	if not plot then
		return
	end
	plotByPlayer[player] = nil
	for _, name in { "Turbines", "Facilities" } do -- Facilities: Ausbauten (ParkVisuals)
		local folder = plot:FindFirstChild(name)
		if folder then
			folder:ClearAllChildren()
		end
	end
	setOwnerLabel(plot, "Free Plot")
	plot:SetAttribute("OwnerUserId", 0)
	-- Wartet jemand ohne Plot (Server war voll), rückt er nach
	for _, waiting in Players:GetPlayers() do
		if waiting ~= player and waiting:GetAttribute("PlotIndex") == -1 then
			assign(waiting)
			break
		end
	end
end

function PlotService.onAssigned(callback: Callback)
	table.insert(assignedCallbacks, callback)
end

function PlotService.getPlot(player: Player): Model?
	return plotByPlayer[player]
end

function PlotService.init(allPlots: { Model })
	plots = allPlots
	local function onPlayerAdded(player: Player)
		player.CharacterAdded:Connect(function()
			local plot = plotByPlayer[player]
			if plot then
				task.defer(teleportToPlot, player, plot) -- nach dem Spawnen, sonst überschreibt Roblox die Position
			end
		end)
		assign(player)
	end
	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end
	DataService.onLeaving(release)
end

return PlotService

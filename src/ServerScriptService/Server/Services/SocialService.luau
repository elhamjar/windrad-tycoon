--!strict
-- SocialService (M12): Parks besuchen, Likes, Server-Ziel.
-- * Visit(target): 0 = eigener Plot, −1 = Lounge, sonst UserId eines Spielers mit Plot. Server teleportiert.
-- * Like(userId): nur in der Nähe des fremden Pads (LIKE_REACH), 1 je Park und UTC-Tag (GoalsLogic.like, gespeichert).
-- * Server-Ziel: Runde GOAL_ROUND_S; Fortschritt = Summe der Einnahmen (earned) seit Rundenbeginn bzw. Beitritt.
--   Erreicht → jeder Anwesende bekommt serverGoalReward. Workspace-Attribute GoalProgress/GoalTarget/GoalLeft/GoalDone.
-- Daten und HUD-Aktualisierung kommen von ParkService (dataOf, changed), wie bei AfkService.

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local WindConfig = require(Shared.Config.WindConfig)
local Remotes = require(Shared.Remotes)

local DataService = require(script.Parent.DataService)
local GoalsLogic = require(script.Parent.GoalsLogic)
local PlotService = require(script.Parent.PlotService)
local RateLimiter = require(script.Parent.RateLimiter)
local WindSchema = require(script.Parent.WindSchema)

type Data = WindSchema.Data

local SocialService = {}

local LIKE_REACH = 150 -- studs vom fremden Pad
local LOUNGE = Vector3.new(0, 3, -36) -- vor der AFK-Lounge, Blick zur Lounge

local function isInt(v: unknown): boolean
	return type(v) == "number" and v == v and v % 1 == 0 and math.abs(v) < 1e15
end

local function padOf(player: Player): BasePart?
	local plot = PlotService.getPlot(player)
	return plot and plot.PrimaryPart
end

function SocialService.init(top: number, dataOf: (Player) -> Data?, changed: (Player) -> ())
	local notify = Remotes.event("Notify")

	local visitLimiter = RateLimiter.new(2, 1)
	Remotes.event("Visit").OnServerEvent:Connect(function(player: Player, target: unknown)
		if not visitLimiter:allow(player) or not isInt(target) then
			return
		end
		local character = player.Character
		if not character or not character:FindFirstChild("HumanoidRootPart") then
			return
		end
		local where: CFrame
		if target == -1 then
			where = CFrame.lookAt(LOUNGE + Vector3.new(0, top, 0), LOUNGE + Vector3.new(0, top, -10))
		else
			local owner = if target == 0 then player else Players:GetPlayerByUserId(target :: number)
			local pad = owner and padOf(owner)
			if not pad then
				return
			end
			local p = pad.Position + Vector3.new(0, 4, 0)
			where = CFrame.lookAt(p, p + Vector3.new(0, 0, 1))
		end
		character:PivotTo(where)
	end)

	local likeLimiter = RateLimiter.new(3, 0.5)
	Remotes.event("Like").OnServerEvent:Connect(function(player: Player, userId: unknown)
		if not likeLimiter:allow(player) or not isInt(userId) then
			return
		end
		local owner = Players:GetPlayerByUserId(userId :: number)
		local likerData, ownerData = dataOf(player), owner and dataOf(owner)
		local pad = owner and padOf(owner)
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if not owner or not likerData or not ownerData or not pad or not root or not root:IsA("BasePart") then
			return
		end
		if player.AccountAge < WindConfig.LIKE_MIN_ACCOUNT_DAYS then
			notify:FireClient(player, ("Likes unlock when your Roblox account is %d days old."):format(WindConfig.LIKE_MIN_ACCOUNT_DAYS), "info")
			return
		end
		if (root.Position - pad.Position).Magnitude > LIKE_REACH then
			notify:FireClient(player, "Visit the park first, then like it.", "info")
			return
		end
		local reward, why = GoalsLogic.like(likerData, ownerData, player.UserId, owner.UserId, os.time())
		if not reward then
			notify:FireClient(player, if why == "done" then "You already liked this park today."
				elseif why == "limit" then "That's all likes for today." else "You can't like your own park.", "info")
			return
		end
		notify:FireClient(player, ("You liked %s's park."):format(owner.DisplayName), "success")
		notify:FireClient(owner, ("%s liked your park! +%d cr"):format(player.DisplayName, reward), "success")
		owner:SetAttribute("Likes", ownerData.likes)
		changed(owner)
	end)

	-- Server-Ziel
	local snapshot: { [Player]: number } = {}
	local roundEnd, target, done = 0, 0, false
	local function startRound()
		local sum = 0
		for _, p in Players:GetPlayers() do
			local d = dataOf(p)
			if d then
				snapshot[p] = d.earned
				sum += GoalsLogic.typicalEps(d)
			end
		end
		target = GoalsLogic.serverGoalTarget(sum)
		roundEnd = os.clock() + WindConfig.GOAL_ROUND_S
		done = false
	end
	DataService.onLeaving(function(p: Player)
		snapshot[p] = nil -- Fortschritt der Gegangenen fällt weg (Daten sind dann nicht mehr da)
	end)
	task.spawn(function()
		task.wait(5)
		startRound()
		while true do
			task.wait(1)
			if os.clock() >= roundEnd then
				startRound()
			end
			local progress = 0
			for _, p in Players:GetPlayers() do
				local d = dataOf(p)
				if d then
					p:SetAttribute("Likes", d.likes)
					if snapshot[p] == nil or d.earned < (snapshot[p] :: number) then
						snapshot[p] = d.earned -- neu beigetreten oder Repowering (earned zurückgesetzt)
					end
					progress += d.earned - (snapshot[p] :: number)
				end
			end
			if not done and progress >= target then
				done = true
				for _, p in Players:GetPlayers() do
					local d = dataOf(p)
					if d then
						notify:FireClient(p, ("Server goal reached together! +%d cr"):format(GoalsLogic.serverGoalReward(d)), "success")
						changed(p)
					end
				end
			end
			Workspace:SetAttribute("GoalProgress", math.floor(math.min(progress, target)))
			Workspace:SetAttribute("GoalTarget", target)
			Workspace:SetAttribute("GoalLeft", math.max(0, math.ceil(roundEnd - os.clock())))
			Workspace:SetAttribute("GoalDone", done)
		end
	end)
end

return SocialService

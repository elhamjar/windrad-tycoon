--!strict
-- LeaderboardService (M8): globale Rangliste „Lifetime earnings“ als Tafel neben dem Spawn.
-- Alle LB_REFRESH_S Sekunden: eigene Werte per UpdateAsync schreiben (nur wenn höher, damit ein Gastmodus oder
-- ein älterer Server nie einen besseren Wert überschreibt), dann die Top LB_SIZE lesen.
-- Ohne DataStore (Studio ohne API-Zugriff): Tafel zeigt die Spieler dieses Servers. In Studio wird nie geschrieben.

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local WindConfig = require(Shared.Config.WindConfig)

export type Entry = { userId: number, name: string, worth: number }

local LeaderboardService = {}

local MAX_VALUE = 2 ^ 53 -- OrderedDataStore speichert Ganzzahlen; darüber verliert JSON die Genauigkeit
local names: { [number]: string } = {}
local written: { [number]: number } = {} -- zuletzt geschriebener Wert je Spieler (spart Schreibbudget)

local function fmt(n: number): string
	local units: { { size: number, suffix: string } } =
		{ { size = 1e12, suffix = "T" }, { size = 1e9, suffix = "B" }, { size = 1e6, suffix = "M" }, { size = 1e3, suffix = "k" } }
	for _, u in units do
		if n >= u.size then
			return ("%.1f%s"):format(n / u.size, u.suffix)
		end
	end
	return tostring(math.floor(n))
end

local function nameOf(userId: number): string
	if names[userId] then
		return names[userId]
	end
	local online = Players:GetPlayerByUserId(userId)
	local ok, name = pcall(function()
		return if online then online.Name else Players:GetNameFromUserIdAsync(userId)
	end)
	local result = if ok and type(name) == "string" then name else "Player"
	names[userId] = result
	return result
end

-- Tafel mit Titel und LB_SIZE Zeilen; steht hinter dem Spawn, Schrift zeigt Richtung Plots (+Z).
local function buildBoard(): { title: TextLabel, rows: { TextLabel } }
	local board = Instance.new("Part")
	board.Name = "Leaderboard"
	board.Anchored = true
	board.Size = Vector3.new(26, 18, 1)
	board.Position = Vector3.new(0, 11, -150)
	board.Color = Color3.fromRGB(13, 17, 36)
	board.Material = Enum.Material.SmoothPlastic
	board.Parent = Workspace:FindFirstChild("World") or Workspace
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Back
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 30
	gui.Parent = board
	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = gui
	local function line(order: number, size: number): TextLabel
		local l = Instance.new("TextLabel")
		l.LayoutOrder = order
		l.Size = UDim2.new(1, 0, 0, size)
		l.BackgroundTransparency = 1
		l.Font = Enum.Font.BuilderSansBold
		l.TextScaled = true
		l.TextColor3 = Color3.fromRGB(238, 244, 255)
		l.Text = ""
		l.Parent = gui
		return l
	end
	local title = line(0, 80)
	title.TextColor3 = Color3.fromRGB(255, 215, 90)
	local rows = {}
	for i = 1, WindConfig.LB_SIZE do
		table.insert(rows, line(i, 44))
	end
	return { title = title, rows = rows }
end

local function show(board: { title: TextLabel, rows: { TextLabel } }, title: string, entries: { Entry })
	board.title.Text = title
	for i, row in board.rows do
		local e = entries[i]
		row.Text = if e then ("%d. %s · %s cr"):format(i, e.name, fmt(e.worth)) else ""
	end
end

-- current(): Werte der Spieler auf diesem Server (aus ParkService).
function LeaderboardService.start(current: () -> { Entry })
	local board = buildBoard()
	local okStore, store = pcall(function()
		return DataStoreService:GetOrderedDataStore(WindConfig.LB_STORE)
	end)
	show(board, "Leaderboard loading …", {})
	task.spawn(function()
		task.wait(10) -- erste Spieler sind geladen
		while true do
			local mine = current()
			for _, e in mine do
				names[e.userId] = e.name
			end
			local top: { Entry }? = nil
			if okStore then
				for _, e in mine do
					local value = math.clamp(math.floor(e.worth), 0, MAX_VALUE)
					if value > 0 and written[e.userId] ~= value and not RunService:IsStudio() then -- Studio-Werte nicht in die echte Liste
						local ok = pcall(function()
							store:UpdateAsync(tostring(e.userId), function(old: number?): number?
								return if type(old) == "number" and old >= value then nil else value
							end)
						end)
						if ok then
							written[e.userId] = value
						end
					end
				end
				local ok, list = pcall(function(): { Entry }
					local result: { Entry } = {}
					for _, item in store:GetSortedAsync(false, WindConfig.LB_SIZE):GetCurrentPage() do
						local userId = tonumber(item.key)
						if userId and type(item.value) == "number" then
							table.insert(result, { userId = userId, name = nameOf(userId), worth = item.value })
						end
					end
					return result
				end)
				if ok then
					top = list
				end
			end
			if top then
				show(board, "Top wind companies · lifetime earnings", top)
			else
				table.sort(mine, function(a, b)
					return a.worth > b.worth
				end)
				show(board, "This server · lifetime earnings", mine)
			end
			task.wait(WindConfig.LB_REFRESH_S)
		end
	end)
end

return LeaderboardService

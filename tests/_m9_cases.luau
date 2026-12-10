-- M9-Tests: Prüfliste vor der Veröffentlichung und Offline-Lasttest der Spiellogik (8 volle Parks, 60 s bei TICK_HZ).
local fails = 0
local function check(name, cond)
	if cond then
		print("PASS", name)
	else
		fails += 1
		print("FAIL", name)
	end
end

__mods.WindConfig = __loaders.WindConfig()
__mods.Codes = if __loaders.Codes then __loaders.Codes() else nil
Shared.Config = { WindConfig = __mods.WindConfig }
local C = __mods.WindConfig
__mods.PowerCurve = __loaders.PowerCurve()
__mods.TurbineEconomy = __loaders.TurbineEconomy()
__mods.Tech = __loaders.Tech()
__mods.WindSchema = __loaders.WindSchema()
__mods.GoalsLogic = __loaders.GoalsLogic()
__mods.ParkLogic = __loaders.ParkLogic()
__mods.ManagerLogic = __loaders.ManagerLogic()
__mods.TechLogic = __loaders.TechLogic()
local S = __mods.WindSchema
local G = __mods.GoalsLogic
local K = __mods.ParkLogic
local M = __mods.ManagerLogic
local T = __mods.TechLogic
local R = __loaders.ReleaseCheck()

local function has(list, part)
	for _, s in list do
		if string.find(s, part, 1, true) then
			return true
		end
	end
	return false
end

do -- Prüfliste
	local issues = R.issues({ maxPlayers = 8, httpEnabled = false })
	check("8 Spieler, Http aus: kein Hinweis dazu", not has(issues, "Max Players") and not has(issues, "HttpEnabled"))
	check("Max Players falsch wird gemeldet", has(R.issues({ maxPlayers = 50 }), "Max Players is 50"))
	check("HttpEnabled an wird gemeldet", has(R.issues({ maxPlayers = 8, httpEnabled = true }), "HttpEnabled"))
	check("HttpEnabled unbekannt (nil): kein Hinweis", not has(R.issues({ maxPlayers = 8 }), "HttpEnabled"))
	check("Pass-ID 0 wird gemeldet", (C.SKIN_PASS_ID ~= 0) == not has(issues, "SKIN_PASS_ID"))
	local zero = 0
	for _, s in C.SITES do
		if s.placeId == 0 then
			zero += 1
		end
	end
	check("fehlende Place-IDs werden gezählt", (zero > 0) == has(issues, ("%d of %d sites"):format(zero, #C.SITES)))
end

do -- Lasttest: so viel wie ParkService je Park und Takt rechnet (ohne Instanzen und JSON)
	local rng = newRng(9)
	local parks = {}
	for p = 1, C.PLOT_COUNT do
		local d = S.default()
		for _ = 2, C.MAX_TURBINES do
			table.insert(d.turbines, { cond = 30 + p * 5, down = false })
		end
		d.money, d.cable, d.ships, d.rotor, d.gen, d.tower = 1e9, 3, 3, 4, 4, 4
		d.mgr.build, d.mgr.repair = true, true
		parks[p] = { data = d, rt = K.newRuntime(), clock = 0 }
	end
	local dt = 1 / C.TICK_HZ
	local ticks = 60 * C.TICK_HZ
	local now = 1796083200
	local t0 = os.clock()
	local errors = 0
	for i = 1, ticks do
		local wind = 6 + 8 * math.abs(math.sin(i / 40))
		for _, park in parks do
			local ok = pcall(function()
				local d, rt = park.data, park.rt
				if i % 37 == 0 then
					K.defect(d, rt, rng)
				end
				local env = { wind = wind, price = 1.1, storm = false, rng = rng, hour = 12, h2Price = 3 }
				K.tick(d, rt, env, dt)
				K.awayTick(d, dt)
				K.trackAverage(d, 100, dt)
				park.clock += dt
				if park.clock >= 1 / C.MGR_HZ then
					park.clock = 0
					M.run(d, rt, { wind = wind, price = 1.1, storm = false, calm = false, stormSoon = false })
				end
				G.checkAch(d)
				T.finishResearch(d, now)
				K.ppaEnd(d, now)
				-- publish
				K.repairQuote(d, rt)
				K.jobSummary(rt)
				K.buyQuote(d, 1)
				K.buyQuote(d, 10)
				G.questView(d)
				T.view(d, now)
				for _, o in K.ppaOffers(now) do
					K.ppaFee(d, o)
				end
				for _, skin in C.SKINS do
					G.skinOk(d, skin, false)
				end
			end)
			if not ok then
				errors += 1
			end
		end
	end
	local ms = (os.clock() - t0) * 1000 / ticks
	print(("Lasttest: %d Parks, %d Takte, %.3f ms je Servertakt"):format(#parks, ticks, ms))
	check("Lasttest: keine Fehler im Takt", errors == 0)
	check("Lasttest: ein Servertakt mit 8 vollen Parks unter 5 ms", ms < 5)
	local reps = 0
	for _, park in parks do
		reps += #park.data.turbines
	end
	check("Lasttest: Parks bleiben gültig (≤ MAX_TURBINES je Park)", reps <= C.PLOT_COUNT * C.MAX_TURBINES)
end

print(fails == 0 and "ALL PASS" or ("FAILURES: " .. fails))
if fails > 0 then
	error("tests failed")
end

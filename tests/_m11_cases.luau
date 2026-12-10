-- M11-Tests: AFK-Lounge-Bonus und Arcade-Lohn (Deckel auf die Spielzeit).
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
local S = __mods.WindSchema
local G = __mods.GoalsLogic

-- AFK: Startpark bekommt mindestens AFK_MIN_EPS je s
local d = S.default()
local before = d.money
local r = G.afkReward(d, C.AFK_PAY_S)
check("afk min rate", r >= C.AFK_MIN_EPS * C.AFK_PAY_S and d.money == before + r)
-- AFK skaliert mit dem Park
local big = S.default()
for _ = 1, 40 do
	table.insert(big.turbines, big.turbines[1])
end
check("afk scales", G.afkReward(big, C.AFK_PAY_S) > r)
check("afk below park income", G.afkReward(big, 1) <= math.max(C.AFK_MIN_EPS, G.typicalEps(big)) + 1)

-- Arcade: Deckel auf Spielzeit
local a = S.default()
local m0 = a.money
local reward, points = G.arcadeReward(a, 1000, 14)
check("arcade capped by time", points == math.floor(14 / C.ARCADE_GAP_S) and reward > 0 and a.money == m0 + reward)
local _, p2 = G.arcadeReward(a, 1000, 10000)
check("arcade capped by max", p2 == C.ARCADE_MAX_SCORE)
local r3, p3 = G.arcadeReward(a, 5, 0.5)
check("arcade instant end pays nothing", p3 == 0 and r3 == 0)
local _, p4 = G.arcadeReward(a, 3, 60)
check("arcade honest score kept", p4 == 3)
local _, p5 = G.arcadeReward(a, -4, 60)
check("arcade negative clamped", p5 == 0)

-- Rotor-Drehzahl: proportional bis Nennwind, dann 1; ausserhalb Ein-/Abschaltwind 0; Upgrades drehen schneller
__mods.ParkLogic = __loaders.ParkLogic()
local P = __mods.PowerCurve
local K = __mods.ParkLogic
check("spin 0 below cut-in", P.spinFactor(C.CUT_IN - 1, 0, 0) == 0)
check("spin 0 above cut-out", P.spinFactor(C.CUT_OUT + 1, 0, 0) == 0)
check("spin 1 above rated", P.spinFactor(C.ROTOR_RATED[1] + 2, 0, 0) == 1)
local mid = P.spinFactor(6, 0, 0)
check("spin linear below rated", math.abs(mid - 6 / C.ROTOR_RATED[1]) < 1e-9)
check("rotor upgrade spins faster", P.spinFactor(6, 5, 0) > mid)
check("tower upgrade spins faster", P.spinFactor(6, 0, 3) > mid)
-- Statuscodes der Park-Uebersicht
local pd = S.default()
local rt = K.newRuntime()
for _ = 1, 4 do table.insert(pd.turbines, table.clone(pd.turbines[1])) end
pd.turbines[2].cond = 10
pd.turbines[3].down = true
rt.jobs[4] = { active = true, left = 5 }
rt.jobs[5] = { active = false, left = 5 }
local codes = K.statusCodes(pd, rt)
check("status codes " .. codes, codes == "owdrq")

-- M12: Likes und Server-Ziel
local la, lb = S.default(), S.default()
local mb = lb.money
local rw = G.like(la, lb, 1, 2, 1e6)
check("like pays owner", rw ~= nil and rw >= C.LIKE_MIN and lb.money == mb + rw and lb.likes == 1)
local r2, why2 = G.like(la, lb, 1, 2, 1e6 + 10)
check("like once per day", r2 == nil and why2 == "done" and lb.likes == 1)
check("like next day ok", G.like(la, lb, 1, 2, 1e6 + 86400) ~= nil and lb.likes == 2)
local r4, why4 = G.like(la, la, 1, 1, 1e6)
check("no self like", r4 == nil and why4 == "own")
for id = 10, 10 + C.LIKES_PER_DAY do G.like(la, S.default(), 1, id, 3e6) end
check("daily like limit", #la.liked.ids == C.LIKES_PER_DAY)
local saneL = S.sanitize({ version = S.VERSION, likes = -5, liked = { d = 3, ids = { 1, 0/0, -2, 4.5, 7 } } })
check("sanitize likes", saneL.likes == 0 and #saneL.liked.ids == 2 and saneL.liked.d == 3)
check("goal min", G.serverGoalTarget(0) == C.GOAL_MIN)
check("goal scales", G.serverGoalTarget(100) == math.max(C.GOAL_MIN, 100 * C.GOAL_ROUND_S * C.GOAL_SHARE))
local gd = S.default()
local gm = gd.money
local gr = G.serverGoalReward(gd)
check("goal reward", gr >= C.GOAL_REWARD_MIN and gd.money == gm + gr)

if fails > 0 then
	print(("M11: %d FAIL"):format(fails))
	error("M11 failed")
end
print("ALL PASS")

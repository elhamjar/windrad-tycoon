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

if fails > 0 then
	print(("M11: %d FAIL"):format(fails))
	error("M11 failed")
end
print("ALL PASS")

-- M13-Tests: Fahrverhalten der Mietautos, Autostände, NPC-Dialoge (alle Verweise gültig).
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
__mods.PlotLayout = __loaders.PlotLayout()
__mods.CarDrive = __loaders.CarDrive()
__mods.NpcData = __loaders.NpcData()
local D = __mods.CarDrive
local P = __mods.PlotLayout
local N = __mods.NpcData

-- Vollgas: erreicht nach genug Zeit genau CAR_MAX_SPEED, nie mehr
local v = 0
for _ = 1, 600 do
	v = D.step(v, 1, 1 / 60)
end
check("car top speed", math.abs(v - C.CAR_MAX_SPEED) < 1e-6)
-- Gegengas bremst schneller als Beschleunigen
local braked = D.step(30, -1, 0.1)
local accel = D.step(0, 1, 0.1)
check("car brake stronger", 30 - braked > accel)
-- Rückwärts gedeckelt
v = 0
for _ = 1, 600 do
	v = D.step(v, -1, 1 / 60)
end
check("car reverse cap", math.abs(v + C.CAR_MAX_SPEED * C.CAR_REVERSE_SHARE) < 1e-6)
-- Ausrollen ohne Gas endet bei 0, nicht darunter
v = 10
for _ = 1, 600 do
	v = D.step(v, 0, 1 / 60)
end
check("car coast to stop", v == 0)
-- Lenkung: im Stand keine, rechts = negative Gierrate, rückwärts gespiegelt, gedeckelt
check("car no turn at rest", D.yawRate(0, 1) == 0)
check("car right turn", D.yawRate(C.CAR_MAX_SPEED, 1) == -C.CAR_TURN)
check("car reverse turn", D.yawRate(-C.CAR_TURN_FULL_AT, 1) == C.CAR_TURN)
check("car steer clamp", D.yawRate(C.CAR_MAX_SPEED, 5) == -C.CAR_TURN)

-- Stände: einer in der Stadt plus einer je Plot, alle nördlich der Küstenstraße und auseinander
local stands = P.carStands()
check("car stands count", #stands == C.PLOT_COUNT + 1)
local apart = true
for i, a in stands do
	for j, b in stands do
		if i ~= j and math.abs(a.x - b.x) < 40 then
			apart = false
		end
	end
	if a.z <= -105 or a.z >= -80 then
		apart = false
	end
end
check("car stands apart and by the road", apart)

-- NPCs: eindeutige IDs, Startknoten, jede Wahl führt zu einem Knoten oder einer bekannten Aktion
local ids, valid = {}, true
for _, npc in N.LIST do
	if ids[npc.id] or not npc.nodes.start or #npc.at ~= 2 or #npc.face ~= 2 then
		valid = false
	end
	ids[npc.id] = true
	for _, node in npc.nodes do
		if #node.choices == 0 or #node.text == 0 then
			valid = false
		end
		for _, choice in node.choices do
			local ok = (choice.go ~= nil and npc.nodes[choice.go] ~= nil and choice.action == nil)
				or (choice.go == nil and table.find(N.ACTIONS, choice.action) ~= nil)
			if not ok then
				valid = false
				print("  bad choice", npc.id, choice.text)
			end
		end
	end
	if npc.path and #npc.path < 2 then
		valid = false
	end
end
check("npc dialogs valid", valid and #N.LIST >= 8)
check("npc get", N.get("mayor") ~= nil and N.get("nobody") == nil)

if fails == 0 then
	print("ALL PASS")
else
	print(("%d FAILED"):format(fails))
	error("tests failed")
end

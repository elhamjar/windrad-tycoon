--!strict
-- WheelLogic (M18): gratis Glücksrad. Reine Logik ohne Instanzen, offline getestet.
-- * 1 Gratis-Dreh je UTC-Tag (spin.day = letzter Tag mit Gratis-Dreh), dazu gespeicherte Extra-Drehs (spin.extra)
--   aus Spielzeit: alle SPIN_EVERY_S Sekunden online einer, höchstens SPIN_MAX.
-- * Gewinn nach Gewicht (WindConfig.WHEEL). Mutation ohne passende Turbine (alle schon gleich/höher) → Ersatz in Geld.
-- Kein bezahlter Zufall: Drehs gibt es nur über Zeit.

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local WindConfig = require(Shared.Config.WindConfig)
local TurbineEconomy = require(Shared.TurbineEconomy)
local GoalsLogic = require(script.Parent.GoalsLogic)
local MutationLogic = require(script.Parent.MutationLogic)
local WindSchema = require(script.Parent.WindSchema)

type Data = WindSchema.Data

local WheelLogic = {}

local DAY = 86400

local function freeReady(data: Data, now: number): boolean
	return data.spin.day ~= now // DAY
end

function WheelLogic.ready(data: Data, now: number): number
	return (if freeReady(data, now) then 1 else 0) + data.spin.extra
end

-- Spielzeit sammeln (nur online, im Servertakt)
function WheelLogic.tick(data: Data, dt: number)
	if data.spin.extra >= WindConfig.SPIN_MAX then
		data.spin.acc = 0
		return
	end
	data.spin.acc += dt
	if data.spin.acc >= WindConfig.SPIN_EVERY_S then
		data.spin.acc -= WindConfig.SPIN_EVERY_S
		data.spin.extra += 1
	end
end

-- Sekunden bis zum nächsten Extra-Dreh (0 = Speicher voll)
function WheelLogic.nextIn(data: Data): number
	if data.spin.extra >= WindConfig.SPIN_MAX then
		return 0
	end
	return math.ceil(WindConfig.SPIN_EVERY_S - data.spin.acc)
end

local function cashFor(data: Data, slot: WindConfig.WheelSlot): number
	return math.round(math.max(slot.min or 0, GoalsLogic.typicalEps(data) * (slot.secs or 0)))
end

-- Dreht einmal. Liefert (ok, Slot-Index, Meldung, Turbinen-Index bei Mutation)
function WheelLogic.spin(data: Data, now: number, rng: Random): (boolean, number, string, number?)
	if freeReady(data, now) then
		data.spin.day = now // DAY
	elseif data.spin.extra > 0 then
		data.spin.extra -= 1
	else
		return false, 0, "No spins left. You get a free spin every day and one every 20 minutes of play.", nil
	end
	local total = 0
	for _, slot in WindConfig.WHEEL do
		total += slot.weight
	end
	local roll = rng:NextNumber() * total
	local index = #WindConfig.WHEEL
	for i, slot in WindConfig.WHEEL do
		roll -= slot.weight
		if roll < 0 then
			index = i
			break
		end
	end
	local slot = WindConfig.WHEEL[index]
	if slot.kind == "mut" and slot.mut then
		local candidates: { number } = {}
		for i, t in data.turbines do
			if TurbineEconomy.mutMul(t.mut) < TurbineEconomy.mutMul(slot.mut) then
				table.insert(candidates, i)
			end
		end
		if #candidates > 0 then
			local target = candidates[math.clamp(math.floor(rng:NextNumber() * #candidates) + 1, 1, #candidates)]
			MutationLogic.apply(data, target, slot.mut)
			return true, index, ("Wheel: Turbine #%d is now %s!"):format(target, string.upper(slot.label)), target
		end
		-- alle Turbinen haben schon eine gleich gute oder bessere Mutation: Geld statt Mutation
		local gain = math.round(math.max(3000, GoalsLogic.typicalEps(data) * 900))
		data.money += gain
		return true, index, ("Wheel: %s – all turbines already shine, +%d cr instead!"):format(slot.label, gain), nil
	elseif slot.kind == "kh" then
		data.kh += slot.kh or 1
		return true, index, ("Wheel: +%d know-how!"):format(slot.kh or 1), nil
	end
	local gain = cashFor(data, slot)
	data.money += gain
	return true, index, ("Wheel: +%d cr!"):format(gain), nil
end

-- Chancen in Prozent je Slot (fürs Rad)
function WheelLogic.odds(): { number }
	local total = 0
	for _, slot in WindConfig.WHEEL do
		total += slot.weight
	end
	local out = {}
	for i, slot in WindConfig.WHEEL do
		out[i] = slot.weight / total * 100
	end
	return out
end

return WheelLogic

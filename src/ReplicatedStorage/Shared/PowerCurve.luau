--!strict
-- PowerCurve: Leistungskurve, Nabenwind, Parkeffekt, Wirkungsgrad. Reine Logik (Original Z. 1001–1003, 1009, 1179–1180).

local WindConfig = require(script.Parent.Config.WindConfig)

local PowerCurve = {}

-- 0 unter Cut-in und ab Cut-out, 1 ab Nennwind, dazwischen (v³ − cutIn³)/(rated³ − cutIn³).
function PowerCurve.powerFactor(v: number, rated: number?, cutIn: number?, cutOut: number?): number
	local r = rated or WindConfig.ROTOR_RATED[1]
	local lo = cutIn or WindConfig.CUT_IN
	local hi = cutOut or WindConfig.CUT_OUT
	if v < lo or v >= hi then
		return 0
	elseif v >= r then
		return 1
	end
	return (v ^ 3 - lo ^ 3) / (r ^ 3 - lo ^ 3)
end

function PowerCurve.hubWind(wind: number, towerLvl: number): number
	return wind * (1 + WindConfig.TOWER_WIND_PER_LVL * towerLvl)
end

-- Leistungsfaktor einer Turbine des Spielers: Nabenwind nach Turm, Nennwind nach Rotor-Stufe (parkPF im Original).
-- cutOut: Forschung storm (Tech.cutOut), sonst CUT_OUT. M7: cutIn und ratedShift (Schwachwind-Rotoren, Tech.cutIn/ratedShift).
function PowerCurve.turbinePf(wind: number, rotorLvl: number, towerLvl: number, cutOut: number?, cutIn: number?,
	ratedShift: number?): number
	local rated = WindConfig.ROTOR_RATED[math.clamp(math.floor(rotorLvl), 0, #WindConfig.ROTOR_RATED - 1) + 1]
		+ (ratedShift or 0)
	return PowerCurve.powerFactor(PowerCurve.hubWind(wind, towerLvl), rated, cutIn, cutOut)
end

-- Drehzahl-Anteil 0..1 fürs Bild: echte Anlagen drehen etwa proportional zum Wind (feste Schnelllaufzahl) bis
-- zum Nennwind, darüber konstant; außerhalb Ein-/Abschaltwind stehen sie. Turm (Nabenwind) und Rotor (Nennwind)
-- wirken also sichtbar mit.
function PowerCurve.spinFactor(wind: number, rotorLvl: number, towerLvl: number, cutOut: number?, cutIn: number?,
	ratedShift: number?): number
	if PowerCurve.turbinePf(wind, rotorLvl, towerLvl, cutOut, cutIn, ratedShift) <= 0 then
		return 0
	end
	local rated = WindConfig.ROTOR_RATED[math.clamp(math.floor(rotorLvl), 0, #WindConfig.ROTOR_RATED - 1) + 1]
		+ (ratedShift or 0)
	return math.min(1, PowerCurve.hubWind(wind, towerLvl) / rated)
end

-- Parkeffekt: Turbinen nehmen sich gegenseitig Wind (Anteil Verlust bei n Turbinen); Wake-Steering −20 % je Stufe.
function PowerCurve.wakeLoss(n: number, steerLvl: number?): number
	return math.min(WindConfig.WAKE_MAX, math.max(0, n - WindConfig.WAKE_FREE) * WindConfig.WAKE_PER_TURBINE)
		* math.max(0, 1 - 0.2 * (steerLvl or 0))
end

-- Sonnenstand 0..1 zur Spielstunde h (sunF, Z. 1013, ohne Jahreszeiten); im Sturm SUN_STORM.
function PowerCurve.sun(h: number, storm: boolean): number
	return math.max(0, math.sin((h - 6) / 12 * math.pi)) * (if storm then WindConfig.SUN_STORM else 1)
end

-- Abgenutzt = weniger Leistung; defekt oder in Reparatur = steht (Aufrufer übergibt down = true).
function PowerCurve.efficiency(cond: number, down: boolean): number
	if down then
		return 0
	end
	return WindConfig.EFF_BASE + (1 - WindConfig.EFF_BASE) * cond / 100
end

return PowerCurve

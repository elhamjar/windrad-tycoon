--!strict
-- EventClock (M20): Zeitplan der Server-Events nach der Unix-Zeit (UTC), gleich auf Server und Client.
-- * Wind Rush: alle RUSH_EVERY s für RUSH_S s (×RUSH_MUL).
-- * Mega Storm: einmal pro Woche (MEGA_WDAY, MEGA_HOUR UTC) für MEGA_S s: ×MEGA_MUL, Rainbow- und
--   Charged-Chancen laufen wie bei Rush und Sturm. Feste Uhrzeit = alle kommen gleichzeitig (Trend „Admin Abuse“).
-- Reine Funktionen, offline getestet.

local WindConfig = require(script.Parent.Config.WindConfig)

local EventClock = {}

local DAY = 86400
-- mega() prüft nur den Starttag: das Event darf nicht über Mitternacht UTC laufen
assert(WindConfig.MEGA_HOUR * 3600 + WindConfig.MEGA_S <= DAY, "Mega Storm must end before midnight UTC")

-- (läuft gerade, Sekunden bis Ende bzw. bis zum Start)
function EventClock.rush(now: number): (boolean, number)
	local phase = now % WindConfig.RUSH_EVERY
	if phase < WindConfig.RUSH_S then
		return true, WindConfig.RUSH_S - phase
	end
	return false, WindConfig.RUSH_EVERY - phase
end

function EventClock.mega(now: number): (boolean, number)
	now = math.floor(now)
	local t = os.date("!*t", now) :: any
	local dayStart = now - (t.hour * 3600 + t.min * 60 + t.sec)
	local start = dayStart + WindConfig.MEGA_HOUR * 3600 + ((WindConfig.MEGA_WDAY - t.wday) % 7) * DAY
	if now >= start + WindConfig.MEGA_S then
		start += 7 * DAY
	end
	if now >= start then
		return true, start + WindConfig.MEGA_S - now
	end
	return false, start - now
end

-- Ertragsfaktor der Events (Mega Storm ersetzt den Rush, beide zugleich zählen nicht doppelt)
function EventClock.mul(rush: boolean, mega: boolean): number
	return if mega then WindConfig.MEGA_MUL elseif rush then WindConfig.RUSH_MUL else 1
end

return EventClock

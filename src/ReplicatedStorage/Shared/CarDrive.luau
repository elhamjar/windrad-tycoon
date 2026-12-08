--!strict
-- CarDrive (M13): Fahrverhalten der Mietautos, reine Mathematik (Client rechnet damit, Tests prüfen es).
-- throttle/steer kommen aus VehicleSeat.ThrottleFloat/SteerFloat (−1..1). Tempo in studs/s, positiv = vorwärts.

local WindConfig = require(script.Parent.Config.WindConfig)

local CarDrive = {}

-- Neues Tempo nach dt: Gas beschleunigt bis zum Ziel, Gegengas bremst stark, ohne Gas rollt das Auto aus.
function CarDrive.step(speed: number, throttle: number, dt: number): number
	local t = math.clamp(throttle, -1, 1)
	local target = if t >= 0 then t * WindConfig.CAR_MAX_SPEED else t * WindConfig.CAR_MAX_SPEED * WindConfig.CAR_REVERSE_SHARE
	local rate = if t == 0 then WindConfig.CAR_COAST
		elseif speed ~= 0 and (target - speed) * speed < 0 then WindConfig.CAR_BRAKE
		else WindConfig.CAR_ACCEL
	return speed + math.clamp(target - speed, -rate * dt, rate * dt)
end

-- Gierrate um die Hochachse (rad/s): rechts lenken = im Uhrzeigersinn von oben; im Stand keine, rückwärts gespiegelt.
function CarDrive.yawRate(speed: number, steer: number): number
	return -math.clamp(steer, -1, 1) * WindConfig.CAR_TURN * math.clamp(speed / WindConfig.CAR_TURN_FULL_AT, -1, 1)
end

return CarDrive

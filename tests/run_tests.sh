#!/usr/bin/env bash
# Offline-Logiktests (ohne Roblox). Benötigt die Luau-CLI im PATH oder LUAU=/pfad/zu/luau.
# Alle Suiten laufen auch nach einem Fehler weiter; der Exitcode ist 1, wenn eine fehlschlägt.
set -uo pipefail
cd "$(dirname "$0")"
LUAU="${LUAU:-luau}"
SRC=../src
status=0
trap 'rm -f _m0_run.luau _m1_run.luau _m2_run.luau _m3_run.luau _m4_run.luau _m5_run.luau _m6_run.luau _m7_run.luau _m8_run.luau _m9_run.luau _m11_run.luau _m13_run.luau _m16_run.luau _m18_run.luau' EXIT

# Modul als Lader-Funktion einbetten: require-Zeilen lesen aus __mods, export type -> type.
wrap() {
	echo "__loaders.$1 = function()"
	sed -e 's/^export type/type/' \
		-e '/^--!strict/d' \
		-e '/^local Shared = game/d' \
		-e 's/^local \([A-Za-z]*\) = require(.*)$/local \1 = __mods.\1/' "$2"
	echo "end"
}

echo "== M0: PowerCurve, TurbineEconomy, WindModel, WindSchema =="
{
	cat _prelude.luau
	wrap WindConfig $SRC/ReplicatedStorage/Shared/Config/WindConfig.luau
	wrap PowerCurve $SRC/ReplicatedStorage/Shared/PowerCurve.luau
	wrap TurbineEconomy $SRC/ReplicatedStorage/Shared/TurbineEconomy.luau
	wrap WindModel $SRC/ReplicatedStorage/Shared/WindModel.luau
	wrap Codes $SRC/ServerScriptService/Server/Services/Codes.luau
	wrap WindSchema $SRC/ServerScriptService/Server/Services/WindSchema.luau
	cat _cases.luau
} > _m0_run.luau
"$LUAU" _m0_run.luau || status=1

echo "== M1: PlotLayout, ParkLogic =="
{
	cat _prelude.luau
	wrap WindConfig $SRC/ReplicatedStorage/Shared/Config/WindConfig.luau
	wrap PowerCurve $SRC/ReplicatedStorage/Shared/PowerCurve.luau
	wrap TurbineEconomy $SRC/ReplicatedStorage/Shared/TurbineEconomy.luau
	wrap Tech $SRC/ReplicatedStorage/Shared/Tech.luau
	wrap PlotLayout $SRC/ReplicatedStorage/Shared/PlotLayout.luau
	wrap Codes $SRC/ServerScriptService/Server/Services/Codes.luau
	wrap WindSchema $SRC/ServerScriptService/Server/Services/WindSchema.luau
	wrap GoalsLogic $SRC/ServerScriptService/Server/Services/GoalsLogic.luau
	wrap ParkLogic $SRC/ServerScriptService/Server/Services/ParkLogic.luau
	cat _m1_cases.luau
} > _m1_run.luau
"$LUAU" _m1_run.luau || status=1

echo "== M2: Tagespreis, Ereignisse, Schiffe, Sturm, Vertrag =="
{
	cat _prelude.luau
	wrap WindConfig $SRC/ReplicatedStorage/Shared/Config/WindConfig.luau
	wrap PowerCurve $SRC/ReplicatedStorage/Shared/PowerCurve.luau
	wrap TurbineEconomy $SRC/ReplicatedStorage/Shared/TurbineEconomy.luau
	wrap Tech $SRC/ReplicatedStorage/Shared/Tech.luau
	wrap WindModel $SRC/ReplicatedStorage/Shared/WindModel.luau
	wrap Codes $SRC/ServerScriptService/Server/Services/Codes.luau
	wrap WindSchema $SRC/ServerScriptService/Server/Services/WindSchema.luau
	wrap GoalsLogic $SRC/ServerScriptService/Server/Services/GoalsLogic.luau
	wrap ParkLogic $SRC/ServerScriptService/Server/Services/ParkLogic.luau
	cat _m2_cases.luau
} > _m2_run.luau
"$LUAU" _m2_run.luau || status=1

echo "== M3: Tagesbonus, Tagesaufgaben, Erfolge, Goldmöwe =="
{
	cat _prelude.luau
	wrap WindConfig $SRC/ReplicatedStorage/Shared/Config/WindConfig.luau
	wrap PowerCurve $SRC/ReplicatedStorage/Shared/PowerCurve.luau
	wrap TurbineEconomy $SRC/ReplicatedStorage/Shared/TurbineEconomy.luau
	wrap Tech $SRC/ReplicatedStorage/Shared/Tech.luau
	wrap Codes $SRC/ServerScriptService/Server/Services/Codes.luau
	wrap WindSchema $SRC/ServerScriptService/Server/Services/WindSchema.luau
	wrap GoalsLogic $SRC/ServerScriptService/Server/Services/GoalsLogic.luau
	wrap ParkLogic $SRC/ServerScriptService/Server/Services/ParkLogic.luau
	cat _m3_cases.luau
} > _m3_run.luau
"$LUAU" _m3_run.luau || status=1

echo "== M4: Manager, Sparmodus, Offline-Ertrag =="
{
	cat _prelude.luau
	wrap WindConfig $SRC/ReplicatedStorage/Shared/Config/WindConfig.luau
	wrap PowerCurve $SRC/ReplicatedStorage/Shared/PowerCurve.luau
	wrap TurbineEconomy $SRC/ReplicatedStorage/Shared/TurbineEconomy.luau
	wrap Tech $SRC/ReplicatedStorage/Shared/Tech.luau
	wrap Codes $SRC/ServerScriptService/Server/Services/Codes.luau
	wrap WindSchema $SRC/ServerScriptService/Server/Services/WindSchema.luau
	wrap GoalsLogic $SRC/ServerScriptService/Server/Services/GoalsLogic.luau
	wrap ParkLogic $SRC/ServerScriptService/Server/Services/ParkLogic.luau
	wrap ManagerLogic $SRC/ServerScriptService/Server/Services/ManagerLogic.luau
	cat _m4_cases.luau
} > _m4_run.luau
"$LUAU" _m4_run.luau || status=1

echo "== M5: Forschung, Repowering, Konzernzentrale, Autopilot =="
{
	cat _prelude.luau
	wrap WindConfig $SRC/ReplicatedStorage/Shared/Config/WindConfig.luau
	wrap PowerCurve $SRC/ReplicatedStorage/Shared/PowerCurve.luau
	wrap TurbineEconomy $SRC/ReplicatedStorage/Shared/TurbineEconomy.luau
	wrap Tech $SRC/ReplicatedStorage/Shared/Tech.luau
	wrap Codes $SRC/ServerScriptService/Server/Services/Codes.luau
	wrap WindSchema $SRC/ServerScriptService/Server/Services/WindSchema.luau
	wrap GoalsLogic $SRC/ServerScriptService/Server/Services/GoalsLogic.luau
	wrap ParkLogic $SRC/ServerScriptService/Server/Services/ParkLogic.luau
	wrap ManagerLogic $SRC/ServerScriptService/Server/Services/ManagerLogic.luau
	wrap TechLogic $SRC/ServerScriptService/Server/Services/TechLogic.luau
	cat _m5_cases.luau
} > _m5_run.luau
"$LUAU" _m5_run.luau || status=1

echo "== M6: Ausbauten, Solar, Batterie, Versicherung, Liefervertraege =="
{
	cat _prelude.luau
	wrap WindConfig $SRC/ReplicatedStorage/Shared/Config/WindConfig.luau
	wrap PowerCurve $SRC/ReplicatedStorage/Shared/PowerCurve.luau
	wrap TurbineEconomy $SRC/ReplicatedStorage/Shared/TurbineEconomy.luau
	wrap Tech $SRC/ReplicatedStorage/Shared/Tech.luau
	wrap Codes $SRC/ServerScriptService/Server/Services/Codes.luau
	wrap WindSchema $SRC/ServerScriptService/Server/Services/WindSchema.luau
	wrap GoalsLogic $SRC/ServerScriptService/Server/Services/GoalsLogic.luau
	wrap ParkLogic $SRC/ServerScriptService/Server/Services/ParkLogic.luau
	wrap ManagerLogic $SRC/ServerScriptService/Server/Services/ManagerLogic.luau
	wrap TechLogic $SRC/ServerScriptService/Server/Services/TechLogic.luau
	cat _m6_cases.luau
} > _m6_run.luau
"$LUAU" _m6_run.luau || status=1

echo "== M7: Standorte, Onshore, Wasserstoff =="
{
	cat _prelude.luau
	wrap WindConfig $SRC/ReplicatedStorage/Shared/Config/WindConfig.luau
	wrap PowerCurve $SRC/ReplicatedStorage/Shared/PowerCurve.luau
	wrap TurbineEconomy $SRC/ReplicatedStorage/Shared/TurbineEconomy.luau
	wrap Tech $SRC/ReplicatedStorage/Shared/Tech.luau
	wrap WindModel $SRC/ReplicatedStorage/Shared/WindModel.luau
	wrap Codes $SRC/ServerScriptService/Server/Services/Codes.luau
	wrap WindSchema $SRC/ServerScriptService/Server/Services/WindSchema.luau
	wrap GoalsLogic $SRC/ServerScriptService/Server/Services/GoalsLogic.luau
	wrap ParkLogic $SRC/ServerScriptService/Server/Services/ParkLogic.luau
	wrap ManagerLogic $SRC/ServerScriptService/Server/Services/ManagerLogic.luau
	wrap TechLogic $SRC/ServerScriptService/Server/Services/TechLogic.luau
	cat _m7_cases.luau
} > _m7_run.luau
"$LUAU" _m7_run.luau || status=1

echo "== M8: Advent, Lackierungen, Rangliste =="
{
	cat _prelude.luau
	wrap WindConfig $SRC/ReplicatedStorage/Shared/Config/WindConfig.luau
	wrap PowerCurve $SRC/ReplicatedStorage/Shared/PowerCurve.luau
	wrap TurbineEconomy $SRC/ReplicatedStorage/Shared/TurbineEconomy.luau
	wrap Tech $SRC/ReplicatedStorage/Shared/Tech.luau
	wrap Codes $SRC/ServerScriptService/Server/Services/Codes.luau
	wrap WindSchema $SRC/ServerScriptService/Server/Services/WindSchema.luau
	wrap GoalsLogic $SRC/ServerScriptService/Server/Services/GoalsLogic.luau
	wrap ParkLogic $SRC/ServerScriptService/Server/Services/ParkLogic.luau
	wrap ManagerLogic $SRC/ServerScriptService/Server/Services/ManagerLogic.luau
	wrap TechLogic $SRC/ServerScriptService/Server/Services/TechLogic.luau
	cat _m8_cases.luau
} > _m8_run.luau
"$LUAU" _m8_run.luau || status=1

echo "== M9: Pruefliste, Lasttest =="
{
	cat _prelude.luau
	wrap WindConfig $SRC/ReplicatedStorage/Shared/Config/WindConfig.luau
	wrap PowerCurve $SRC/ReplicatedStorage/Shared/PowerCurve.luau
	wrap TurbineEconomy $SRC/ReplicatedStorage/Shared/TurbineEconomy.luau
	wrap Tech $SRC/ReplicatedStorage/Shared/Tech.luau
	wrap Codes $SRC/ServerScriptService/Server/Services/Codes.luau
	wrap WindSchema $SRC/ServerScriptService/Server/Services/WindSchema.luau
	wrap GoalsLogic $SRC/ServerScriptService/Server/Services/GoalsLogic.luau
	wrap ParkLogic $SRC/ServerScriptService/Server/Services/ParkLogic.luau
	wrap ManagerLogic $SRC/ServerScriptService/Server/Services/ManagerLogic.luau
	wrap TechLogic $SRC/ServerScriptService/Server/Services/TechLogic.luau
	wrap ReleaseCheck $SRC/ServerScriptService/Server/Services/ReleaseCheck.luau
	cat _m9_cases.luau
} > _m9_run.luau
"$LUAU" _m9_run.luau || status=1

echo "== M11: AFK-Lounge, Arcade =="
{
	cat _prelude.luau
	wrap WindConfig $SRC/ReplicatedStorage/Shared/Config/WindConfig.luau
	wrap PowerCurve $SRC/ReplicatedStorage/Shared/PowerCurve.luau
	wrap TurbineEconomy $SRC/ReplicatedStorage/Shared/TurbineEconomy.luau
	wrap Tech $SRC/ReplicatedStorage/Shared/Tech.luau
	wrap Codes $SRC/ServerScriptService/Server/Services/Codes.luau
	wrap WindSchema $SRC/ServerScriptService/Server/Services/WindSchema.luau
	wrap GoalsLogic $SRC/ServerScriptService/Server/Services/GoalsLogic.luau
	wrap ParkLogic $SRC/ServerScriptService/Server/Services/ParkLogic.luau
	cat _m11_cases.luau
} > _m11_run.luau
"$LUAU" _m11_run.luau || status=1

echo "== M13: Autos, Stände, NPC-Dialoge =="
{
	cat _prelude.luau
	wrap WindConfig $SRC/ReplicatedStorage/Shared/Config/WindConfig.luau
	wrap PlotLayout $SRC/ReplicatedStorage/Shared/PlotLayout.luau
	wrap CarDrive $SRC/ReplicatedStorage/Shared/CarDrive.luau
	wrap NpcData $SRC/ReplicatedStorage/Shared/NpcData.luau
	cat _m13_cases.luau
} > _m13_run.luau
"$LUAU" _m13_run.luau || status=1

echo "== M16: Mutationen, Wind Rush, Freunde =="
{
	cat _prelude.luau
	wrap WindConfig $SRC/ReplicatedStorage/Shared/Config/WindConfig.luau
	wrap PowerCurve $SRC/ReplicatedStorage/Shared/PowerCurve.luau
	wrap TurbineEconomy $SRC/ReplicatedStorage/Shared/TurbineEconomy.luau
	wrap Tech $SRC/ReplicatedStorage/Shared/Tech.luau
	wrap Codes $SRC/ServerScriptService/Server/Services/Codes.luau
	wrap WindSchema $SRC/ServerScriptService/Server/Services/WindSchema.luau
	wrap GoalsLogic $SRC/ServerScriptService/Server/Services/GoalsLogic.luau
	wrap ParkLogic $SRC/ServerScriptService/Server/Services/ParkLogic.luau
	wrap EventClock $SRC/ReplicatedStorage/Shared/EventClock.luau
	wrap MutationLogic $SRC/ServerScriptService/Server/Services/MutationLogic.luau
	cat _m16_cases.luau
} > _m16_run.luau
"$LUAU" _m16_run.luau || status=1

echo "== M18: Glücksrad =="
{
	cat _prelude.luau
	wrap WindConfig $SRC/ReplicatedStorage/Shared/Config/WindConfig.luau
	wrap PowerCurve $SRC/ReplicatedStorage/Shared/PowerCurve.luau
	wrap TurbineEconomy $SRC/ReplicatedStorage/Shared/TurbineEconomy.luau
	wrap Tech $SRC/ReplicatedStorage/Shared/Tech.luau
	wrap Codes $SRC/ServerScriptService/Server/Services/Codes.luau
	wrap WindSchema $SRC/ServerScriptService/Server/Services/WindSchema.luau
	wrap GoalsLogic $SRC/ServerScriptService/Server/Services/GoalsLogic.luau
	wrap EventClock $SRC/ReplicatedStorage/Shared/EventClock.luau
	wrap MutationLogic $SRC/ServerScriptService/Server/Services/MutationLogic.luau
	wrap WheelLogic $SRC/ServerScriptService/Server/Services/WheelLogic.luau
	cat _m18_cases.luau
} > _m18_run.luau
"$LUAU" _m18_run.luau || status=1

[ "$status" -eq 0 ] && echo "== ALL SUITES PASS ==" || echo "== SOME SUITES FAILED =="
exit "$status"

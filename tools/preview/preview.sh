#!/usr/bin/env bash
# Welt-Vorschau ohne Studio: baut die Welt mit dem echten Server-Code gegen mock.luau, schreibt die Teile nach
# out/parts.txt und rendert sie mit Blender. Ansichten: overview town square street plot top (Standard: 4 davon).
#   LUAU=<luau.exe> BLENDER=<blender.exe> bash tools/preview/preview.sh [view ...]
set -euo pipefail
cd "$(dirname "$0")"
LUAU="${LUAU:-luau}"
BLENDER="${BLENDER:-blender}"
SRC=../../src
S=$SRC/ServerScriptService/Server/Services
mkdir -p out
wrap() {
	echo "__loaders.$1 = function()"
	sed -e 's/^export type/type/' -e '/^--!strict/d' -e '/^local Shared = game/d' \
		-e 's/^local \([A-Za-z]*\) = require(.*)$/local \1 = __mods.\1/' "$2"
	echo "end"
}
{
	cat mock.luau
	wrap WindConfig $SRC/ReplicatedStorage/Shared/Config/WindConfig.luau
	wrap PlotLayout $SRC/ReplicatedStorage/Shared/PlotLayout.luau
	wrap CarBuilder $S/CarBuilder.luau
	wrap TownBuilder $S/TownBuilder.luau
	wrap WorldBuilder $S/WorldBuilder.luau
	wrap ParkVisuals $S/ParkVisuals.luau
	wrap TurbineBuilder $S/TurbineBuilder.luau
	cat _scene.luau
} > out/_run.luau
"$LUAU" out/_run.luau > out/parts.txt
echo "Teile: $(wc -l < out/parts.txt)"
"$BLENDER" --background --factory-startup --python render_world.py -- "$(pwd -W)/out/parts.txt" "$(pwd -W)/out" "$@" 2>&1 | grep -E "RENDERED|PARTS|Error|Traceback" || true

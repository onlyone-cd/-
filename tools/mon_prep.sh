#!/bin/bash
# 从 monster 包切出每种生物 Idle 的第一帧，放大 6 倍存进 godot 根做缩略图
set -u
GODOT="$LOCALAPPDATA/Microsoft/WinGet/Packages/GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe/Godot_v4.7.2-stable_win64_console.exe"
PROJ="C:/Users/PC/WorkBuddy/2026-11-16-16-30-38/godot"
SRC="/d/wb_asset_lab/ex/monster/monster"
OUT="/d/wb_asset_lab/_idle1"
rm -rf "$OUT"; mkdir -p "$OUT"

for d in "$SRC"/*/; do
  c=$(basename "$d")
  f=$(ls "$d" | grep -i "^Idle" | head -1)
  [ -z "$f" ] && continue
  dims=$(echo "$f" | grep -oE "[0-9]+x[0-9]+" | head -1)
  w=${dims%x*}
  h=${dims#*x}
  cp "$d/$f" "$PROJ/_tmp_mon.png"
  "$GODOT" --headless --path "$PROJ" --script res://tools/slice_frame.gd \
    -- --src=res://_tmp_mon.png --dst="res://_mon_${c}.png" \
    --x=0 --y=0 --w="$w" --h="$h" --scale=6 >/dev/null 2>&1
  cp "$PROJ/_mon_${c}.png" "$OUT/${c}.png"
  echo "$c ${w}x${h}"
done

rm -f "$PROJ"/_mon_*.png "$PROJ/_tmp_mon.png"
echo "OUT $(ls "$OUT" | wc -l)"

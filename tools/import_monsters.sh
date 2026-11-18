#!/bin/bash
# 从 monster 包挑出与原游戏野兽对得上的几种，把 Idle / Run 条带拷进工程
set -u
SRC="/d/wb_asset_lab/ex/monster/monster"
DST="C:/Users/PC/WorkBuddy/2026-11-16-16-30-38/godot/assets/units/anim"
mkdir -p "$DST"

# 游戏里的 key : 素材包里的生物
MAP="dog:Bunny wilddog:Trunk boar:AngryPig bear:Rino snake:Chameleon"

for pair in $MAP; do
  k="${pair%%:*}"; c="${pair##*:}"
  for act in Idle Run; do
    f=$(ls "$SRC/$c" | grep -i "^$act" | head -1)
    if [ -z "$f" ]; then echo "缺 $c $act"; continue; fi
    cp "$SRC/$c/$f" "$DST/${k}_$(echo $act | tr 'A-Z' 'a-z').png"
    echo "${k}_$(echo $act | tr 'A-Z' 'a-z').png  <- $c/$f"
  done
done
ls -la "$DST"

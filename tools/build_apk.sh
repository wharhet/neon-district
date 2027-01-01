#!/usr/bin/env bash
# 打包安卓 APK：版本号从 git 提交号自动生成写入 version.txt（禁止手写），
# 游戏内左上角显示该版本号。用法：bash tools/build_apk.sh
set -euo pipefail
cd "$(dirname "$0")/.."
GODOT="${GODOT:-$HOME/workspace/neon-district-game/tools/Godot_v4.3-stable_linux.x86_64}"
git rev-parse --short HEAD > version.txt
echo "版本: $(cat version.txt)"
"$GODOT" --headless --path . --export-debug "Android" ../../your_files/neon-district.apk
ls -lh ../../your_files/neon-district.apk

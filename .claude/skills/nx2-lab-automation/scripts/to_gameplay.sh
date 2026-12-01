#!/bin/zsh

# SPDX-FileCopyrightText: Copyright 2026 Eglantine Emulator Project
# SPDX-License-Identifier: GPL-3.0-or-later
# Boot Ocarina of Time hidden and load the newest save. Extra arguments go to `lab_ctl launch`
# (e.g. --tensor, --env NAME=VALUE). Needs $D/qt-copy.ini with keyboard bindings merged in.
REPO=${REPO:-${0:A:h}/../../../..}
D=${D:-${TMPDIR:-/tmp}/ootlab}
for ((i = 1; i <= $#; ++i)); do
  case ${argv[i]} in
    --game) GAME=${argv[i+1]} ;;
    --game=*) GAME=${argv[i]#--game=} ;;
  esac
done
if [[ ! -f ${GAME:-} || ! -r $GAME ]]; then
  print -u2 'Set GAME to a readable game file or pass --game FILE.'
  exit 2
fi
GAME=${GAME:A}
cd -- "$REPO" || exit 1
L=(python3 -I tools/nx2/lab_ctl.py -d "$D")
# Unattended runs must be silent: the null audio engine, muted (see mute_audio.py).
if [ -f "$D/qt-copy.ini" ]; then
  /usr/bin/python3 ".claude/skills/nx2-lab-automation/scripts/mute_audio.py" "$D/qt-copy.ini"
fi
$L stop 2>/dev/null
$L launch --hidden --max-seconds 420 --config "$D/qt-copy.ini" \
  --dump-dir "$D/oot-shader-dump" "$@" --game "$GAME" || exit 1
sleep 84; $L press a --hold 200   # title (fully up by ~81 s) -> load screen
sleep 9;  $L press a --hold 200   # newest save
sleep 4;  $L press a --hold 200   # confirm
# Loading is black for ~25-35 s; gameplay is the first bright frame (~145 s from launch).
for i in {1..20}; do
  sleep 4
  luma=$($L capture --settle 1 --out "$D/to_gameplay.png" 2>/dev/null | grep -o '"luma": [0-9.]*' | grep -o '[0-9.]*$')
  [[ -n $luma ]] && (( luma > 0.3 )) && break
done

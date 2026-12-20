#!/bin/bash
# usage: sim.sh TAG [runs] [seed]
TAG=$1; RUNS=${2:-50}; SEED=${3:-20261220}
P=/home/claude/game/SixBulletsToMidnight-new_balance
OUT=/tmp/sim/$TAG
rm -rf $OUT; mkdir -p $OUT
cd $P
for prof in beginner/balanced/tricks/heal_and_ammo expert/balanced/tricks/expert_strategic; do
  name=$(echo $prof | cut -d/ -f1)
  godot --headless --path . res://tests/playtest/playtest_runner.tscn -- --mode run --runs $RUNS --seed $SEED --chapter chapter_01 --max-duels 120 --retries 0 --profiles $prof --out $OUT/$name > $OUT/$name.log 2>&1 &
done
wait
python3 /home/claude/tools/analyze.py $OUT

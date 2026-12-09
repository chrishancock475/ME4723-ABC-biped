#!/bin/bash
# expo_step.sh - one sequencer run with the working-walk settings (master of 2026-12-05, firmware d5d5ddc5), then the
# verdict of analysis/step_verdict.py. Written 2026-12-07 for the expo-day search on the left-hip zero.
#   bash pc_controller/tests/expo_step.sh                 one step, installed zeros
#   ZERO0=1326 bash pc_controller/tests/expo_step.sh      one step, left-hip zero 1326 us for this power-up (not saved)
#   SEQ=4 ZERO0=1326 bash pc_controller/tests/expo_step.sh    four steps
# Env: SEQ (1), SQ_PHL and SQ_PHR (0.25: chassis-rotation share for steps standing on the left / right leg), ZERO0 (left hip, none = as installed), ZERO3 (right knee, 1489), PHI_FIN (0.5), CH_RATE (0.2), EXTRA.
# The robot must be in its rest pose, hands off, a hand ready to catch it. The app must be disconnected (one Bluetooth link).
cd "$(dirname "$0")/.." || exit 1
Z0=""; [ -n "$ZERO0" ] && Z0="--pset zero0=$ZERO0"
f="${TEMP:-/tmp}/expo_step_$(date +%H%M%S).txt"
python tests/first_walk.py --start-side R --seq ${SEQ:-1} --upright-deg 3 --k-scale 0.75 --pset fade=0.15 --pset k_knee=1 --pset s_trim=0.6 --pset acc_tau=5 --pset notch_q=2 --pset notch2_f=5.45 --pset notch2_q=2 --pset stop_ph=3.38 --pset phi_out=4 --pset phi_fin=${PHI_FIN:-0.5} --pset sq_phl=${SQ_PHL:-0.25} --pset sq_phr=${SQ_PHR:-0.25} --pset sq_land=4 --pset fin_s=3 --pset sq_lout=-1 --pset sq_lean=1 --pset ch_tol=2.5 $Z0 --pset zero3=${ZERO3:-1489} --pset sq_rate=10 --pset ch_r=${CH_RATE:-0.2} --auto-trim 6 --contact-target ${CH_TL:--20.5} --contact-target-2 ${CH_TR:--23.5} --stand-qsum 6.16 ${EXTRA} --end-s 4 --max-tilt 45 > "$f" 2>&1
grep -E "start:|upright|auto-trim after|ev seq|E-STOP|sequence ended|standing after|not found|did not|refus|Traceback|Error" "$f" | cut -c1-200
python ../analysis/step_verdict.py "$(ls -t tests/logs_cam/first_walk_*_serial.log | head -1)"

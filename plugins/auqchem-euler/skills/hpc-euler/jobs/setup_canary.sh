#!/usr/bin/env bash
# SPDX-License-Identifier: Apache-2.0
# Copy the Euler canary project to ~/auqchem/canary (or $1) with your share filled in, and print the steps.
# Light (file copy only): fine on a login node. It submits nothing.
set -euo pipefail
_jd=$(dirname "$(readlink -f "$0")")
source "$_jd/euler_env.sh"
DEST=${1:-$HOME/auqchem/canary}
SHARE=$(site_value DEFAULT_ASSOC)
PY=$(site_value PY)
[[ -n $SHARE && $SHARE != \<* ]] || die "DEFAULT_ASSOC is not set in $AUQ_SITE_CONF"
[[ -x ${PY:-} ]] || die "PY= in $AUQ_SITE_CONF is not set: run build_python.sh first"
[[ -e $DEST ]] && die "$DEST exists: remove it or give another folder"
mkdir -p "$DEST"
cp -a "$_jd/../canary/." "$DEST/"
sed -i "s|^assoc = <share_name>|assoc = $SHARE|" "$DEST/config/stages.ini"
cat <<EOF
Canary project: $DEST (assoc = $SHARE)
Run, one at a time (each is light; the job itself runs on a compute node):
  cd $DEST
  $PY $AUQJOB submit canary_none --dry-run      # shows the sbatch line: -A $SHARE, no -p, --hold
  $PY $AUQJOB submit canary_none                 # prints the job id <id>; the job is held
  squeue -j <id> -o '%i %a %P %T %r'             # account must read plain '$SHARE'
  $PY $AUQJOB guard once                         # the guard releases it within your caps (or: auqjob release <id>)
  $PY $AUQJOB wait job:<id>:COMPLETED --max 270  # repeat until it is done (about 2 minutes of run time)
  cat work/canary_none/main/facts.txt
  sacct -j <id> -o JobID,Account,Partition,ReqMem,MaxRSS,State,Elapsed
  $PY $AUQJOB status
Expected: account '$SHARE' in squeue and sacct, a *.4h partition chosen by Slurm, TMPDIR set (--tmp=1G),
MOLCAS_MEM/OMP_NUM_THREADS/PYTHONPATH unset in facts.txt, status 'done'.
EOF

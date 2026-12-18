#!/usr/bin/env bash
# SPDX-License-Identifier: Apache-2.0
# Queue the whole Euler setup (light: sbatch calls only, fine on a login node):
#   build_python  ->  run_tests, build_openmolcas, build_sharc   (the three run in parallel once Python is built)
# Usage: bash submit_setup.sh [--dry-run] [--only python|tests|openmolcas|sharc]
# Account: from ~/.slurm/defaults (or export SBATCH_ACCOUNT). Logs: $AUQ_SW/build-logs/auq-*-<jobid>.log
set -euo pipefail
_jd=$(dirname "$(readlink -f "$0")")
source "$_jd/euler_env.sh"
rm -rf "$BUILD_TMP"   # euler_env made one; nothing is built here
DRY=0; ONLY=""
while [[ $# -gt 0 ]]; do
  case $1 in --dry-run) DRY=1; shift;; --only) ONLY=$2; shift 2;; *) die "unknown option $1";; esac
done
command -v sbatch >/dev/null || die "no sbatch here: run this on Euler"
acct=${SBATCH_ACCOUNT:-$(sed -n 's/^account=//p' "$HOME/.slurm/defaults" 2>/dev/null | tail -n 1)}
[[ -n $acct ]] || die "no account: put account=<share> in ~/.slurm/defaults"
cd "$AUQ_SW/build-logs"
sub() {  # sub <script> [dependency]
  local a=(--parsable --export=ALL,AUQ_EULER_JOBS="$_jd",AUQ_SITE_CONF="$AUQ_SITE_CONF")
  [[ -n ${2:-} ]] && a+=(--dependency="afterok:$2" --kill-on-invalid-dep=yes)
  if [[ $DRY == 1 ]]; then echo "sbatch ${a[*]} $_jd/$1" >&2; echo "DRY$RANDOM"; else sbatch "${a[@]}" "$_jd/$1"; fi
}
log "account $acct; AUQ_SW $AUQ_SW; logs in $PWD"
case $ONLY in
  "")  py=$(sub build_python.sh); log "build_python    $py"
       log "run_tests       $(sub run_tests.sh "$py")   (after $py)"
       log "build_openmolcas $(sub build_openmolcas.sh "$py")   (after $py)"
       log "build_sharc     $(sub build_sharc.sh "$py")   (after $py)";;
  python)     log "build_python $(sub build_python.sh)";;
  tests)      log "run_tests $(sub run_tests.sh)";;
  openmolcas) log "build_openmolcas $(sub build_openmolcas.sh)";;
  sharc)      log "build_sharc $(sub build_sharc.sh)";;
  *) die "--only python|tests|openmolcas|sharc";;
esac
log "watch: squeue --me    results: grep RESULT $PWD/auq-*.log"

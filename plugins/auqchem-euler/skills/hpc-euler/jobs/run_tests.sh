#!/bin/bash -l
# SPDX-License-Identifier: Apache-2.0
# AUQChem checks in a compute job (ETH rule: tests do not run on login nodes):
#   auqjob doctor, auqjob selftest (mock Slurm, incl. the Euler options), the AUQChem test suite (tests/run_all.sh)
#   with the qc-base env, and the CPU check (no AVX-512 on Zen2/Zen3).
#   sbatch jobs/run_tests.sh        Ends with "RESULT tests: PASS" or "RESULT tests: FAIL (<what>)".
#SBATCH -J auq-tests
#SBATCH -n 1 -c 4 --mem-per-cpu=2000 --time=01:00:00 --tmp=5G
#SBATCH -o auq-tests-%j.log
set -uo pipefail
_self=$0; [[ -n ${SLURM_JOB_ID:-} ]] && _self=$(scontrol show job "$SLURM_JOB_ID" 2>/dev/null | sed -n 's/^ *Command=\([^ ]*\).*/\1/p')
_jd=${AUQ_EULER_JOBS:-$(dirname "$(readlink -f "${_self:-$0}")")}
[[ -r $_jd/euler_env.sh ]] || _jd=$(ls -d "$HOME"/.claude/plugins/cache/*/auqchem-euler/*/skills/hpc-euler/jobs 2>/dev/null | sort -V | tail -n 1)
source "${_jd:?set AUQ_EULER_JOBS}/euler_env.sh"
set +e
require_job
export AUQ_SITE_CONF
PY=$(site_value PY); QCPY=$AUQ_SW/envs/qc-base/bin/python
[[ -x ${PY:-} ]] || die "PY= in $AUQ_SITE_CONF is not an executable Python: run build_python.sh first"
[[ -x $QCPY ]] || die "$QCPY missing: run build_python.sh first"
failed=()
log "node $(hostname)  cpu: $(grep -m1 'model name' /proc/cpuinfo | cut -d: -f2)  auqchem: $AUQCHEM_ROOT"

log "== auqjob doctor"
"$PY" "$AUQJOB" doctor; rc=$?; log "doctor rc=$rc"; [[ $rc == 0 ]] || failed+=(doctor)

log "== auqjob selftest"
"$PY" "$AUQJOB" selftest 2>&1 | tail -n 5; rc=${PIPESTATUS[0]}; log "selftest rc=$rc"; [[ $rc == 0 ]] || failed+=(selftest)

log "== Euler options present in this auqchem"
grep -q PARTITION_MODE "$AUQCHEM_ROOT"/skills/hpc-s3df/scripts/auqjob/bin/*.py 2>/dev/null \
  || grep -rq PARTITION_MODE "$AUQCHEM_ROOT/skills/hpc-s3df/scripts/auqjob" || failed+=(partition_mode)
grep -rq WAIT_OK_EXTRA "$AUQCHEM_ROOT/skills/hpc-s3df/scripts/auqjob" || failed+=(wait_ok_extra)

log "== AUQChem test suite (codes molcas/sharc/ukrmol skipped here; they get their own build checks)"
# PATCH 2026-12-18: full output (was | tail -n 15, which hid the FAIL lines) and keep the per-test logs
AUQ_PY=$QCPY bash "$AUQCHEM_ROOT/tests/run_all.sh" 2>&1; rc=$?
log "run_all rc=$rc"; [[ $rc == 0 ]] || failed+=(run_all)
keep=$AUQ_SW/build-logs/tests-${SLURM_JOB_ID:-local}
mkdir -p "$keep" && cp -a "${TMPDIR:-/tmp}"/auq_tests_* "$keep"/ 2>/dev/null && log "per-test logs kept in $keep" || log "WARNING: could not copy the per-test logs to $keep"

log "== CPU check: the env's numpy must not need AVX-512 on this node"
"$QCPY" -c 'import numpy; numpy.show_runtime()' 2>&1 | grep -E -i 'baseline|found|not_found|avx512' | head -n 6
grep -q -o -m1 avx512f /proc/cpuinfo && log "this node has AVX-512 (Zen4): run once more on a Zen2/Zen3 node to be sure" \
  || log "this node has no AVX-512: the CPU check is meaningful here"

if ((${#failed[@]})); then log "RESULT tests: FAIL (${failed[*]})"; exit 1; fi
log "RESULT tests: PASS"

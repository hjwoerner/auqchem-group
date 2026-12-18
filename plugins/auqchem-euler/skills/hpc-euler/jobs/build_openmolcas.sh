#!/bin/bash -l
# SPDX-License-Identifier: Apache-2.0
# OpenMolcas at AUQChem's validated commit, MKL ILP64 + OpenMP + HDF5, under AUQ_SW (openmolcas skill, build_and_run.md).
#   sbatch jobs/build_openmolcas.sh
# Builds (versioned folders are never overwritten; an existing one stops the job):
#   $AUQ_SW/openmolcas/v26.06-mkl-omp        upstream b65003763 (= v26.06-890-gb65003763)
#   $AUQ_SW/openmolcas/v26.06-mkl-omp-crpr   the same + patches/openmolcas/crpr_mkproj_nish.patch  (CRPR=0 to skip)
# Each: <dir>/src (source), <dir>/build (MOLCAS=<dir>/build), BUILD_INFO, verify logs. Then test/standard 000 and 003
# must pass ("Happy landing" and the check files) and the result is registered in $AUQ_SW/REGISTRY.md.
# CPU target: -march=x86-64-v3 -mtune=znver3 (AVX2/FMA): runs on every Euler compute node (Zen2/3/4) and on the Intel
# login nodes; never AVX-512 (SIGILL on Zen2/Zen3) and never -march=native.
#SBATCH -J auq-build-openmolcas
#SBATCH -n 1 -c 16 --mem-per-cpu=2000 --time=08:00:00 --tmp=20G
#SBATCH -o auq-build-openmolcas-%j.log
set -euo pipefail
_self=$0; [[ -n ${SLURM_JOB_ID:-} ]] && _self=$(scontrol show job "$SLURM_JOB_ID" 2>/dev/null | sed -n 's/^ *Command=\([^ ]*\).*/\1/p')
_jd=${AUQ_EULER_JOBS:-$(dirname "$(readlink -f "${_self:-$0}")")}
[[ -r $_jd/euler_env.sh ]] || _jd=$(ls -d "$HOME"/.claude/plugins/cache/*/auqchem-euler/*/skills/hpc-euler/jobs 2>/dev/null | sort -V | tail -n 1)
source "${_jd:?set AUQ_EULER_JOBS}/euler_env.sh"
require_job

OM_COMMIT=${OM_COMMIT:-b65003763f488a3519f88638accba262aa4ef42c}
OM_URL=${OM_URL:-https://gitlab.com/Molcas/OpenMolcas.git}
NAME=${OM_NAME:-v26.06-mkl-omp}
CPUFLAGS=${CPUFLAGS:--march=x86-64-v3 -mtune=znver3}
CRPR=${CRPR:-1}
PATCH=$AUQCHEM_ROOT/patches/openmolcas/crpr_mkproj_nish.patch
BASE=$AUQ_SW/openmolcas/$NAME
targets=("$BASE"); [[ $CRPR == 1 ]] && targets+=("$BASE-crpr")
for d in "${targets[@]}"; do [[ -e $d ]] && die "$d exists: versioned builds are never overwritten (use OM_NAME=<new> or remove it yourself)"; done
_ok=0; trap '[[ $_ok == 1 ]] || { for d in "${targets[@]}"; do [[ -e $d/BUILD_INFO ]] || rm -rf "$d"; done; }' EXIT  # unfinished builds only

euler_modules
[[ -n ${MKLROOT:-} ]] || die "MKLROOT not set: load the MKL module (EULER_MODULES) or export MKLROOT"
command -v gfortran >/dev/null && command -v cmake >/dev/null || die "need gfortran and cmake"
log "gfortran $(gfortran -dumpfullversion)  cmake $(cmake --version | head -n1 | cut -d' ' -f3)  MKLROOT=$MKLROOT  cpu flags: $CPUFLAGS  $NCPU cores"

# Source: one clone at the pinned commit (network: eth_proxy in a job)
if [[ ${NO_MODULES:-0} != 1 && -n ${SLURM_JOB_ID:-} ]]; then set +u; module load eth_proxy; set -u; fi
SRC=$BUILD_TMP/openmolcas-src
git clone -q --filter=blob:none "$OM_URL" "$SRC"
git -C "$SRC" checkout -q "$OM_COMMIT"
desc=$(git -C "$SRC" describe --tags 2>/dev/null || echo "$OM_COMMIT")
log "source $desc"

build_one() {  # build_one <prefix> <patch or ''>
  local P=$1 patch=$2
  mkdir -p "$P"
  cp -a "$SRC" "$P/src"
  if [[ -n $patch ]]; then
    (cd "$P/src" && patch -p1 --dry-run -s < "$patch" && patch -p1 < "$patch") || die "patch $patch does not apply"
    cp "$patch" "$P/"
  fi
  mkdir -p "$P/build"
  ( cd "$P/build"
    export PATH=$AUQ_SW/envs/qc-base/bin:$PATH   # PATCH 2026-12-18: pymolcas needs pyparsing (system python3 lacks it)
    cmake "$P/src" -DCMAKE_BUILD_TYPE=Release -DLINALG=MKL -DMKLROOT="$MKLROOT" -DOPENMP=ON -DHDF5=ON -DMPI=OFF \
      -DCMAKE_Fortran_FLAGS="$CPUFLAGS" -DCMAKE_C_FLAGS="$CPUFLAGS" -DCMAKE_CXX_FLAGS="$CPUFLAGS"
    make -j "$NCPU"
  ) > "$P/build.log" 2>&1 || { tail -n 40 "$P/build.log"; die "build failed: $P/build.log"; }
  { echo "commit $OM_COMMIT ($desc)"; echo "patch ${patch:-none}"; echo "cpu flags $CPUFLAGS"
    echo "gfortran $(gfortran -dumpfullversion); MKLROOT $MKLROOT"; echo "modules ${EULER_STACK:-stack/2025-06} ${EULER_MODULES:-gcc/12.2.0 cmake hdf5/1.12.3 openblas openmpi/4.1.7 fftw/3.3.10-7ychwvk} MKLROOT=$MKLROOT"
    echo "built $(date +%F) on $(hostname) by build_openmolcas.sh"; } > "$P/BUILD_INFO"
  log "built $P"
}

verify_one() {  # verify_one <prefix>: test/standard 000 and 003 (build_and_run.md: both must land, 003 its check file)
  # NB: the group name is required. "pymolcas verify 000 003" runs NO test and still says "completed" with rc 0.
  local P=$1 rc=0 res
  export MOLCAS=$P/build MOLCAS_THREADS=1 OMP_NUM_THREADS=1 MKL_NUM_THREADS=1 MOLCAS_MEM=2000
  # pymolcas needs python3 with pyparsing + six: the group env, not Euler's system python
  [[ -x $AUQ_SW/envs/qc-base/bin/python3 ]] && export PATH=$AUQ_SW/envs/qc-base/bin:$PATH
  mkdir -p "$BUILD_TMP/verify"
  ( cd "$BUILD_TMP/verify" && "$MOLCAS/pymolcas" verify --tmp "$BUILD_TMP/verify" standard:000,003 ) > "$P/verify.log" 2>&1 || rc=$?
  res=$P/build/test/result
  cp "$res" "$P/verify_result.txt" 2>/dev/null || true
  grep -E '^[0-9]:standard:' "$res" 2>/dev/null | sed 's/^/  /'
  if [[ $rc == 0 ]] && grep -q '^1:standard:000 OK' "$res" && grep -q '^1:standard:003 OK' "$res" \
     && grep -q 'Failed critical tests\* 0' "$res"; then
    log "VERIFY PASS $P"; return 0
  fi
  log "VERIFY FAIL $P (rc=$rc): see $P/verify.log and $P/verify_result.txt"; return 1
}

build_one "$BASE" ""
verify_one "$BASE" && t=ok || t=FAIL
register "| openmolcas | $desc ($OM_COMMIT) | mkl-omp ILP64, OpenMP, HDF5, $CPUFLAGS | $BASE/build | $(date +%F) build_openmolcas.sh | test/standard 000 003: $t | $([[ $t == ok ]] && echo current || echo broken) |"
if [[ $CRPR == 1 ]]; then
  build_one "$BASE-crpr" "$PATCH"
  verify_one "$BASE-crpr" && t2=ok || t2=FAIL
  register "| openmolcas | $desc + crpr_mkproj_nish.patch | mkl-omp-crpr (as above) | $BASE-crpr/build | $(date +%F) build_openmolcas.sh | test/standard 000 003: $t2 | $([[ $t2 == ok ]] && echo current || echo broken) |"
fi
rm -rf "$BUILD_TMP"
_ok=1
[[ $t == ok && ${t2:-ok} == ok ]] || { log "RESULT openmolcas: FAIL"; exit 1; }
site_fill MOLCAS "$BASE/build"
log "RESULT openmolcas: PASS  site.conf: MOLCAS=$BASE/build"

#!/usr/bin/env bash
# SPDX-License-Identifier: Apache-2.0
# Sourced by the hpc-euler setup jobs (jobs/*.sh). Not run on its own.
# Gives: AUQ_SW (from site.conf), AUQCHEM_ROOT (the installed auqchem plugin), JOBS_DIR, log(), die(),
#        euler_modules (loads the build toolchain), site_value <KEY>, register <row>.
# Environment overrides (all optional):
#   AUQ_SITE_CONF   site.conf to read (default ~/auqchem/site.conf)
#   AUQ_SW          software root (default: AUQ_SW= in site.conf)
#   AUQCHEM_ROOT    auqchem plugin root (default: newest ~/.claude/plugins/cache/*/auqchem/*/)
#   EULER_STACK     module stack (default stack/2025-06)
#   EULER_MODULES   modules to load after the stack (default "gcc/12.2.0 cmake hdf5/1.12.3 openblas openmpi/4.1.7 fftw/3.3.10-7ychwvk";
#                   MKLROOT defaults to the system MKL 2023.2)
#   NO_MODULES=1    do not touch modules (local tests off Euler)
set -euo pipefail
JOBS_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)

log() { printf '%s %s\n' "$(date '+%F %T')" "$*"; }
die() { log "ERROR: $*" >&2; exit 1; }

AUQ_SITE_CONF=${AUQ_SITE_CONF:-$HOME/auqchem/site.conf}
site_value() {  # site_value KEY -> value of KEY= in site.conf (empty if absent); values are literal, no expansion
  [[ -r $AUQ_SITE_CONF ]] || return 0
  sed -n "s/^[[:space:]]*$1[[:space:]]*=[[:space:]]*//p" "$AUQ_SITE_CONF" | sed 's/[[:space:]]*#.*$//' | tail -n 1
}
AUQ_SW=${AUQ_SW:-$(site_value AUQ_SW)}
[[ -n ${AUQ_SW:-} ]] || die "AUQ_SW is not set: put AUQ_SW=<dir> in $AUQ_SITE_CONF or export AUQ_SW"
AUQ_SW=${AUQ_SW/#\~/$HOME}
case $AUQ_SW in
  /cluster/scratch/*) die "AUQ_SW=$AUQ_SW is on purged scratch (files deleted after 15 days)";;
esac
if [[ -d $AUQ_SW ]] && [[ -n $(find "$AUQ_SW" -maxdepth 0 -perm -0002 2>/dev/null) ]]; then
  die "AUQ_SW=$AUQ_SW is world-writable: not a safe software root"
fi
mkdir -p "$AUQ_SW"/{python,envs,openmolcas,sharc,cache/uv,cache/pip,build-logs,src}
export UV_CACHE_DIR=$AUQ_SW/cache/uv PIP_CACHE_DIR=$AUQ_SW/cache/pip UV_PYTHON_INSTALL_DIR=$AUQ_SW/python
export PYTHONNOUSERSITE=1

if [[ -z ${AUQCHEM_ROOT:-} ]]; then
  AUQCHEM_ROOT=$(ls -d "$HOME"/.claude/plugins/cache/*/auqchem/*/ 2>/dev/null | sort -V | tail -n 1 || true)
  AUQCHEM_ROOT=${AUQCHEM_ROOT%/}
fi
[[ -n ${AUQCHEM_ROOT:-} && -d $AUQCHEM_ROOT/skills/hpc-s3df ]] || die "auqchem plugin not found: set AUQCHEM_ROOT"
AUQJOB=$AUQCHEM_ROOT/skills/hpc-s3df/scripts/auqjob/bin/auqjob

# Build space: node-local $TMPDIR in a job (needs #SBATCH --tmp), else a folder under AUQ_SW (never /tmp on a
# login node: builds belong on compute nodes, ETH rule).
if [[ -n ${SLURM_JOB_ID:-} ]]; then
  BUILD_TMP=${TMPDIR:?no TMPDIR in this job: submit with --tmp=<size>}/auqbuild_$SLURM_JOB_ID
else
  BUILD_TMP=${BUILD_TMP:-$AUQ_SW/src/tmp_build_$$}
fi
mkdir -p "$BUILD_TMP"
NCPU=${SLURM_CPUS_PER_TASK:-$(nproc)}

euler_modules() {
  [[ ${NO_MODULES:-0} == 1 ]] && { log "NO_MODULES=1: using the tools on PATH"; return 0; }
  local f
  for f in /etc/profile.d/z00_lmod.sh /etc/profile.d/lmod.sh /etc/profile.d/modules.sh; do
    type module >/dev/null 2>&1 && break
    if [[ -r $f ]]; then set +u; source "$f"; set -u; fi
  done
  type module >/dev/null 2>&1 || die "no 'module' command (set NO_MODULES=1 off Euler)"
  set +u   # Lmod scripts read unset variables
  module purge
  module load "${EULER_STACK:-stack/2025-06}"
  local m
  for m in ${EULER_MODULES:-gcc/12.2.0 cmake hdf5/1.12.3 openblas openmpi/4.1.7 fftw/3.3.10-7ychwvk}; do   # PATCH 2026-12-18: stack/2025-06 names
    module load "$m" || die "module load $m failed: check 'module avail $m' under ${EULER_STACK:-stack/2025-06} and set EULER_MODULES"
  done
  export MKLROOT=${MKLROOT:-/cluster/software/commercial/intel/2023.2/x86_64/mkl/2023.2.0}   # PATCH 2026-12-18: no MKL module in stack/2025-06; system MKL 2023.2
  [[ -e $MKLROOT/lib/intel64/libmkl_gf_ilp64.so || -e $MKLROOT/lib/libmkl_gf_ilp64.so ]] || die "no MKL ILP64 under MKLROOT=$MKLROOT"
  module list 2>&1 | sed 's/^/  /'
  set -u
}

# One row per build in $AUQ_SW/REGISTRY.md (hpc-s3df software_root.md); append-only.
register() {
  local f=$AUQ_SW/REGISTRY.md
  [[ -e $f ]] || printf '%s\n' "# Software registry (hpc-s3df software_root.md)" "" \
    "| name | version/commit | variant | path | built (date, script) | tests passed | status |" \
    "|---|---|---|---|---|---|---|" > "$f"
  printf '%s\n' "$*" >> "$f"
}

# A build must run in a job (ETH: heavy work off login nodes). LOCAL_OK=1 allows it elsewhere (tests off Euler).
require_job() {
  [[ -n ${SLURM_JOB_ID:-} || ${LOCAL_OK:-0} == 1 ]] && return 0
  case $(hostname) in eu-login-*) die "this is a login node: submit with sbatch (ETH rule: builds on compute nodes)";; esac
  die "not in a Slurm job: submit with sbatch (LOCAL_OK=1 only for tests off Euler)"
}

# site_fill KEY VALUE: write KEY=VALUE into site.conf only where KEY is absent, empty, a "<...>" placeholder or a
# commented "# KEY=<...>" line (backup first). A real value already there is never overwritten: it is printed instead.
site_fill() {
  local k=$1 v=$2 cur
  [[ -w $AUQ_SITE_CONF ]] || { log "set in $AUQ_SITE_CONF:  $k=$v"; return 0; }
  cur=$(site_value "$k")
  if [[ -n $cur && $cur != \<* ]]; then
    [[ $cur == "$v" ]] || log "site.conf keeps $k=$cur (not overwritten); this build is at $v"
    return 0
  fi
  cp -p "$AUQ_SITE_CONF" "$AUQ_SITE_CONF.bak.$(date +%Y%m%d%H%M%S)"
  if grep -q -E "^[[:space:]]*(# *)?${k}[[:space:]]*=" "$AUQ_SITE_CONF"; then
    sed -i -E "0,/^[[:space:]]*(# *)?${k}[[:space:]]*=.*/s||$k=$v|" "$AUQ_SITE_CONF"
  else
    printf '%s=%s\n' "$k" "$v" >> "$AUQ_SITE_CONF"
  fi
  log "site.conf: $k=$v"
}

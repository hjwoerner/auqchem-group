#!/bin/bash -l
# SPDX-License-Identifier: Apache-2.0
# SHARC 4.1 at AUQChem's validated commit (sharc skill, bugs_and_patched_binary.md), under AUQ_SW:
#   $AUQ_SW/sharc/4.1           upstream tree (SHARC=$AUQ_SW/sharc/4.1/bin): python tools + gfortran build, no pysharc
#   $AUQ_SW/sharc/4.1-patched   AUQChem's patch series (patches/sharc/series) via build_sharc_patched.sh:
#                               SHARC_X=$AUQ_SW/sharc/4.1-patched/bin/sharc.x; wfoverlap.x built here (needs 0002) and
#                               linked into 4.1/bin (the upstream wfoverlap does not build with Perl >= 5.18)
# Check: the SHARC LVC_overlap test (4 S + 3 T, SHARC_LVC) with the patched binary, and its restart.ctrl fields.
#   sbatch jobs/build_sharc.sh          (after build_python.sh; SHARC's python tools get their own env envs/sharc-4.1)
#SBATCH -J auq-build-sharc
#SBATCH -n 1 -c 8 --mem-per-cpu=2000 --time=02:00:00 --tmp=10G
#SBATCH -o auq-build-sharc-%j.log
set -euo pipefail
_self=$0; [[ -n ${SLURM_JOB_ID:-} ]] && _self=$(scontrol show job "$SLURM_JOB_ID" 2>/dev/null | sed -n 's/^ *Command=\([^ ]*\).*/\1/p')
_jd=${AUQ_EULER_JOBS:-$(dirname "$(readlink -f "${_self:-$0}")")}
[[ -r $_jd/euler_env.sh ]] || _jd=$(ls -d "$HOME"/.claude/plugins/cache/*/auqchem-euler/*/skills/hpc-euler/jobs 2>/dev/null | sort -V | tail -n 1)
source "${_jd:?set AUQ_EULER_JOBS}/euler_env.sh"
require_job

SH_COMMIT=${SH_COMMIT:-ec7ae73723ff710f4fa3f2fbfb2b798a53b6976d}
SH_URL=${SH_URL:-https://github.com/sharc-md/sharc4.git}
UP=$AUQ_SW/sharc/4.1
PA=$AUQ_SW/sharc/4.1-patched
CPUFLAGS=${CPUFLAGS:--march=x86-64-v3 -mtune=znver3}
PY=$(site_value PY)
[[ -x ${PY:-} ]] || die "PY= in $AUQ_SITE_CONF is not an executable Python: run build_python.sh first"
SENV=$AUQ_SW/envs/sharc-4.1      # SHARC 4.1's python tools (conda_env_sharc4.1.yml minus pytorch/gfortran)
SENV_PKGS=${SENV_PKGS:-numpy scipy h5py matplotlib pyparsing netcdf4 pyscf numba sympy pyyaml opt_einsum threadpoolctl joblib ase openmm}
for d in "$UP" "$PA" "$SENV"; do [[ -e $d ]] && die "$d exists: versioned builds are never overwritten"; done
# A failed run removes only the folders it created itself, so it can simply be resubmitted
_ok=0; trap '[[ $_ok == 1 ]] || { rm -rf "$UP" "$PA" "$SENV"; log "failed: removed the partial $UP, $PA and $SENV"; }' EXIT

euler_modules
[[ -n ${MKLROOT:-} ]] || die "MKLROOT not set (wfoverlap links MKL ILP64): load the MKL module"
findlib() {  # findlib <name> -> directory holding lib<name>.so (module paths first)
  local d
  for d in ${LD_LIBRARY_PATH:+${LD_LIBRARY_PATH//:/ }} ${LIBRARY_PATH:+${LIBRARY_PATH//:/ }} /usr/lib64 /usr/lib/x86_64-linux-gnu /usr/lib; do
    [[ -e $d/lib$1.so ]] && { echo "$d"; return 0; }
  done
  return 1
}
BLASDIR=$(findlib openblas) || die "libopenblas.so not found: load the openblas module"
FFTWDIR=$(findlib fftw3) || die "libfftw3.so not found: load the fftw module"
LIBS="-L$BLASDIR -Wl,-rpath,$BLASDIR -lopenblas -L$FFTWDIR -Wl,-rpath,$FFTWDIR -lfftw3 -lgfortran"
log "gfortran $(gfortran -dumpfullversion)  openblas $BLASDIR  fftw $FFTWDIR  MKLROOT $MKLROOT"

if [[ ${NO_MODULES:-0} != 1 && -n ${SLURM_JOB_ID:-} ]]; then set +u; module load eth_proxy; set -u; fi
SRC=$BUILD_TMP/sharc-src
git clone -q --filter=blob:none "$SH_URL" "$SRC"
git -C "$SRC" checkout -q "$SH_COMMIT"
log "source $(git -C "$SRC" log -1 --format='%h %cs %s')"

# 1. Upstream tree: copy (no .git), build sharc.x + tools with gfortran/OpenBLAS/FFTW, install into 4.1/bin
mkdir -p "$UP"
git -C "$SRC" archive "$SH_COMMIT" | tar -x -C "$UP"
echo "$SH_COMMIT" > "$UP/UPSTREAM_COMMIT"
( cd "$UP/source"
  make install USE_PYSHARC=false USE_COMPILER=gnu USE_LIBS=gnu F90=gfortran CC=gcc \
    F90FLAGS="-O3 -fPIC -g -ffree-line-length-none $CPUFLAGS" LD="$LIBS"      # serial: the Makefile misses module deps
) > "$UP/build.log" 2>&1 || { tail -n 30 "$UP/build.log"; die "upstream build failed: $UP/build.log"; }
log "upstream built: $(ls "$UP/bin"/*.x | xargs -n1 basename | tr '\n' ' ')"

# 2. Patched sharc.x (AUQChem series, -finit-local-zero -finit-derived), via AUQChem's own script
ENV_PREFIX=$BUILD_TMP F90=gfortran CC=gcc LIBS="$LIBS" \
  bash "$AUQCHEM_ROOT/patches/sharc/build_sharc_patched.sh" "$SRC" "$PA" > "$BUILD_TMP/patched.log" 2>&1 \
  || { tail -n 30 "$BUILD_TMP/patched.log"; die "patched build failed"; }
cp "$BUILD_TMP/patched.log" "$PA/build_driver.log"
log "patched sharc.x: $(sha1sum "$PA/bin/sharc.x" | cut -c1-12)  patches: $(grep -v '^#' "$PA/PATCHES" | tr '\n' ' ')"

# 3. wfoverlap (ASCII reader: OpenMolcas files go through SHARC_MOLCAS, no COLUMBUS libs), MKL ILP64 + OpenMP
MKLLIB=$MKLROOT/lib/intel64; [[ -d $MKLLIB ]] || MKLLIB=$MKLROOT/lib   # PATCH 2026-12-18: system MKL 2023.2 layout
( cd "$PA/wfoverlap/source"
  make wfoverlap_ascii.x FC=gfortran \
    FCFLAGS="-O2 -cpp -ffree-line-length-none -fdefault-integer-8 -fopenmp -DEXTBLAS $CPUFLAGS" \
    LALIB="-L$MKLLIB -Wl,-rpath,$MKLLIB -lmkl_gf_ilp64 -lmkl_gnu_thread -lmkl_core -lgomp -lpthread -lm -ldl"
) > "$PA/wfoverlap_build.log" 2>&1 || { tail -n 30 "$PA/wfoverlap_build.log"; die "wfoverlap build failed"; }
ln -sfn "$PA/bin/wfoverlap_ascii.x" "$UP/bin/wfoverlap.x"
log "wfoverlap: $PA/bin/wfoverlap_ascii.x (linked as $UP/bin/wfoverlap.x)"

# 4. The python env for SHARC's interfaces (SHARC_LVC, SHARC_MOLCAS, ... import pyscf, numba, ...)
"$PY" -m venv "$SENV"
"$SENV/bin/pip" install -q --upgrade pip
"$SENV/bin/pip" install -q $SENV_PKGS || die "pip install into $SENV failed"
"$SENV/bin/pip" freeze > "$AUQ_SW/envs/sharc-4.1.lock"
"$SENV/bin/python" -c 'from pyscf import gto, scf; m=gto.M(atom="H 0 0 0; H 0 0 0.74", basis="sto-3g", verbose=0); e=scf.RHF(m).kernel(); assert abs(e+1.1167)<1e-3, e; print("pyscf ok on this node", round(e, 6))' \
  || die "pyscf does not run on this node (AVX-512 build on a Zen2/Zen3 node? pyscf skill)"
log "env $SENV ok"

# 5. LVC_overlap test with the patched binary (sharc skill: keywords_and_lvc_tests.md, fast test recipe)
T=$BUILD_TMP/lvc_test; cp -a "$UP/tests/INPUT/LVC_overlap" "$T"
sed -i '/phase_correction_algo/d' "$T/input"
( set +u; source "$UP/bin/sharcvars.sh"; set -u
  export PATH=$SENV/bin:$PATH SCRADIR=$BUILD_TMP/lvc_scr OMP_NUM_THREADS=1
  cd "$T" && timeout 1800 "$PA/bin/sharc.x" input ) > "$PA/lvc_test.log" 2>&1 && rc=0 || rc=$?
# Pass = all steps ran, step 0 identical to the reference (deterministic before any hop), energy conserved.
# Later steps are NOT compared: the reference was made with phase_correction_algo zhou2020 (removed here, as the
# recipe says) and an Intel build, so hops after ~13 fs may differ legitimately.
stats() { awk '$1 ~ /^[0-9]+$/ {if (n==0) f0=$7; n++; if (min=="" || $7<min) min=$7; if ($7>max) max=$7} END {printf "%d %s %.6f\n", n, f0, max-min}' "$1" 2>/dev/null; }
read -r steps e0 win < <(stats "$T/output.lis" || echo "0 nan nan")
read -r ref_steps r0 rwin < <(stats "$UP/tests/RESULTS/LVC_overlap/output.lis")
t_ok=FAIL
if [[ $rc == 0 && ${steps:-0} -gt 0 && $steps == "$ref_steps" ]] \
   && awk -v a="$e0" -v b="$r0" -v w="$win" 'BEGIN {d=a-b; if (d<0) d=-d; exit !(d < 1e-4 && w < 0.05)}'; then t_ok=ok; fi
log "LVC_overlap: rc=$rc steps $steps/$ref_steps; step-0 Etot $e0 vs $r0; Etot window $win eV (reference $rwin; need < 0.05) -> $t_ok"
[[ $t_ok == ok ]] || { tail -n 20 "$PA/lvc_test.log"; tail -n 20 "$T/QM/QM.err" 2>/dev/null; }
cp "$T/output.lis" "$PA/lvc_test_output.lis" 2>/dev/null || true

register "| sharc | 4.1 ($SH_COMMIT) | upstream, gfortran, no pysharc, $CPUFLAGS | $UP (SHARC=$UP/bin) | $(date +%F) build_sharc.sh | built | current |"
register "| env sharc-4.1 | lock: envs/sharc-4.1.lock | $SENV_PKGS | $SENV (PATH for SHARC python tools) | $(date +%F) build_sharc.sh | pyscf H2 RHF | current |"
register "| sharc.x | 4.1 + $(grep -v '^#' "$PA/PATCHES" | tr '\n' ' ') | patched, -finit-local-zero -finit-derived; wfoverlap_ascii MKL ILP64 | $PA/bin/sharc.x (SHARC_X) | $(date +%F) build_sharc.sh | LVC_overlap: $t_ok | $([[ $t_ok == ok ]] && echo current || echo broken) |"
rm -rf "$BUILD_TMP"
_ok=1   # keep the builds (also a failed test: its logs are the evidence; REGISTRY says broken)
[[ $t_ok == ok ]] || { log "RESULT sharc: FAIL"; exit 1; }
site_fill SHARC "$UP/bin"; site_fill SHARC_X "$PA/bin/sharc.x"
log "RESULT sharc: PASS  site.conf: SHARC=$UP/bin  SHARC_X=$PA/bin/sharc.x  (python tools: PATH=$SENV/bin:\$PATH)"

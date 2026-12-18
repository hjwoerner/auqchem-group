#!/bin/bash -l
# SPDX-License-Identifier: Apache-2.0
# Standalone CPython + the shared analysis env under AUQ_SW (hpc-s3df software_root.md), for site.conf PY=.
#   sbatch jobs/build_python.sh            (on Euler; account from ~/.slurm/defaults)
# Result: $AUQ_SW/python/cpython-3.12.*/bin/python3.12 (PY=) and $AUQ_SW/envs/qc-base (numpy scipy h5py matplotlib
# pillow; lock file qc-base.lock). site.conf gets PY= where it is missing or a placeholder (backup kept).
#SBATCH -J auq-build-python
#SBATCH -n 1 -c 4 --mem-per-cpu=2000 --time=01:00:00 --tmp=10G
#SBATCH -o auq-build-python-%j.log
set -euo pipefail
# Find jobs/ (Slurm runs a spool copy of this script, so $0 is not its real path)
_self=$0; [[ -n ${SLURM_JOB_ID:-} ]] && _self=$(scontrol show job "$SLURM_JOB_ID" 2>/dev/null | sed -n 's/^ *Command=\([^ ]*\).*/\1/p')
_jd=${AUQ_EULER_JOBS:-$(dirname "$(readlink -f "${_self:-$0}")")}
[[ -r $_jd/euler_env.sh ]] || _jd=$(ls -d "$HOME"/.claude/plugins/cache/*/auqchem-euler/*/skills/hpc-euler/jobs 2>/dev/null | sort -V | tail -n 1)
source "${_jd:?set AUQ_EULER_JOBS}/euler_env.sh"
require_job
PYVER=${PYVER:-3.12}
log "AUQ_SW=$AUQ_SW  python $PYVER  build space $BUILD_TMP"

# Network: compute nodes reach the internet only through the ETH proxy module [docs]
if [[ ${NO_MODULES:-0} != 1 && -n ${SLURM_JOB_ID:-} ]]; then set +u; module load eth_proxy; set -u; fi

# PATCH (pilot 2026-12-18): system python3 on Euler lacks ensurepip -> bootstrap uv with the stack Python
if [[ ${NO_MODULES:-0} != 1 && -n ${SLURM_JOB_ID:-} ]]; then set +u; module load stack/2025-06 python/3.13.0; set -u; fi

# 1. uv, bootstrapped into the build space with the system Python (3.10 on Euler; no uv/conda there)
python3 -m venv "$BUILD_TMP/boot"
"$BUILD_TMP/boot/bin/pip" install -q --upgrade pip uv
UV=$BUILD_TMP/boot/bin/uv
log "uv $("$UV" --version)"

# 2. CPython (python-build-standalone, generic x86-64: runs on every node, no AVX-512 trap); no links in ~/.local/bin
"$UV" python install "$PYVER" --no-bin 2>/dev/null || "$UV" python install "$PYVER"
PY=$("$UV" python find --managed-python "$PYVER" 2>/dev/null || "$UV" python find "$PYVER")
PY=$(readlink -f "$PY")
[[ $PY == "$AUQ_SW"/python/* ]] || die "uv picked $PY, not a Python under $AUQ_SW/python"
rm -f "$HOME/.local/bin/python$PYVER" "$HOME/.local/bin/python3" 2>/dev/null || true
"$PY" -c 'import sys, ssl, sqlite3, ctypes; print("python ok", sys.version.split()[0])'

# 3. The shared analysis env (AUQChem's tests need numpy scipy h5py matplotlib pillow)
ENV=$AUQ_SW/envs/qc-base
if [[ -e $ENV ]]; then
  log "$ENV exists: kept (a new env gets a new name; versioned folders are never overwritten)"
else
  "$UV" venv -q --python "$PY" "$ENV"
  "$UV" pip install -q --python "$ENV/bin/python" numpy scipy h5py matplotlib pillow pyparsing six   # pyparsing/six: pymolcas
  "$UV" pip freeze --python "$ENV/bin/python" > "$AUQ_SW/envs/qc-base.lock"
fi
"$ENV/bin/python" - <<'EOF'
import numpy, scipy, h5py, matplotlib, PIL, numpy.linalg as la
a = numpy.random.default_rng(1).random((300, 300)); la.eigh(a + a.T)
print("qc-base ok: numpy", numpy.__version__, "scipy", scipy.__version__, "h5py", h5py.__version__)
EOF

# 4. site.conf: PY= (only where it is missing or a placeholder)
site_fill PY "$PY"
register "| cpython | $("$PY" -c 'import sys;print(sys.version.split()[0])') | python-build-standalone via uv | $PY | $(date +%F) build_python.sh | import check | current |"
register "| env qc-base | lock: envs/qc-base.lock | numpy scipy h5py matplotlib pillow pyparsing six | $ENV | $(date +%F) build_python.sh | import + eigh | current |"
rm -rf "$BUILD_TMP"
log "DONE build_python: PY=$PY  QCPY=$ENV/bin/python"

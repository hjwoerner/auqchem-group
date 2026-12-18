#!/usr/bin/env bash
# SPDX-License-Identifier: Apache-2.0
# Euler header for an auqjob stage script: start from auqchem's templates/stage_array.slurm and put this block
# right after its own header. auqjob passes -A, -c, --time, --hold and the tag; do NOT add #SBATCH -p here
# (PARTITION_MODE=auto). Per-core memory and local disk are site-dependent [verify]:
#SBATCH --mem-per-cpu=<MB>
#SBATCH --tmp=<GB>G
set -euo pipefail

# A clean module environment: never rely on the submitting shell (hpc-s3df rule 8)
module purge
module load stack/<version>                      # [verify] module -t avail stack
# module load <compiler> <mpi> <hdf5> ...        # only what the build in REGISTRY.md was linked against

# Software from the group root (site.conf AUQ_SW); one registered build per code
export MOLCAS=<AUQ_SW>/openmolcas/<version>-<variant>
export PATH=$MOLCAS/bin:$PATH
export PYTHONNOUSERSITE=1

# Threads and memory are set here, never inherited
export OMP_NUM_THREADS=${SLURM_CPUS_PER_TASK:-1} MKL_NUM_THREADS=${SLURM_CPUS_PER_TASK:-1}
export MOLCAS_THREADS=${SLURM_CPUS_PER_TASK:-1}
export MOLCAS_MEM=<MB per process, below the job's memory>

# Node-local scratch for OpenMolcas; results are copied back by the stage before it ends
export WorkDir=${TMPDIR:?no node-local TMPDIR}/molcas_${SLURM_JOB_ID}_${SLURM_ARRAY_TASK_ID:-0}
mkdir -p "$WorkDir"

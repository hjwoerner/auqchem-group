#!/usr/bin/env bash
# SPDX-License-Identifier: Apache-2.0
# Euler canary stage: records what the job really got (account, partition, node, CPU, memory, $TMPDIR), then runs
# a 60 s sleep under the auqjob wrapper (heartbeat, marker). Submit with: auqjob submit canary_none
#SBATCH --nodes=1 --ntasks=1
#SBATCH --tmp=1G
source "${AUQ_JOB_SH:?submit this script with auqjob submit}"
auq_begin
auq_set_unit; unit=$AUQ_UNIT_VALUE
d=work/$AUQ_STAGE/$unit; mkdir -p "$d"
{
  echo "date        $(date -Is)"
  echo "job         ${SLURM_JOB_ID:-} account=${SLURM_JOB_ACCOUNT:-?} partition=${SLURM_JOB_PARTITION:-?} qos=${SLURM_JOB_QOS:-?}"
  echo "node        $(hostname)  cpus_on_node=${SLURM_CPUS_ON_NODE:-?}  mem_per_node=${SLURM_MEM_PER_NODE:-?} mem_per_cpu=${SLURM_MEM_PER_CPU:-?}"
  echo "cpu         $(grep -m1 'model name' /proc/cpuinfo | cut -d: -f2 | sed 's/^ *//')  avx512f=$(grep -q -m1 avx512f /proc/cpuinfo && echo yes || echo no)"
  echo "tmpdir      TMPDIR=${TMPDIR:-unset}  $(df -h "${TMPDIR:-/tmp}" 2>/dev/null | tail -n 1)"
  echo "cgroup_mem  $(cat /sys/fs/cgroup/memory.max 2>/dev/null || cat /sys/fs/cgroup/memory/memory.limit_in_bytes 2>/dev/null || echo ?)"
  echo "env_scrub   MOLCAS_MEM=${MOLCAS_MEM:-unset} OMP_NUM_THREADS=${OMP_NUM_THREADS:-unset} PYTHONPATH=${PYTHONPATH:-unset}"
} > "$d/facts.txt"
cat "$d/facts.txt"
# The command itself writes the stage marker (auq_run checks it when the command ends)
auq_run --name main -- bash -c "sleep 60 && echo PASS > '$d/done.txt'"
auq_end 0 done

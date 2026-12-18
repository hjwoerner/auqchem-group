#!/usr/bin/env bash
# SPDX-License-Identifier: Apache-2.0
# euler_discover.sh - collect the Euler facts that AUQChem's site.conf and guard.conf need. READ-ONLY: it submits,
# cancels, writes and installs nothing, and makes no network request outside the cluster.
# Usage (on an Euler login node):  bash euler_discover.sh > euler_facts_$(date +%F).txt
# The last section is a DRAFT site.conf; review every line before copying it.
set -u
USER=${USER:-$(id -un)}
section() { printf '\n===== %s =====\n' "$*"; }
run() {                              # run a command if it exists; never fail the script
  local c=$1; shift
  if command -v "$c" >/dev/null 2>&1; then "$c" "$@" 2>&1 | head -n 200; else echo "($c: not found)"; fi
}

section "host and date"
hostname; date -Is; uname -srm
echo "USER=$USER HOME=$HOME SCRATCH=${SCRATCH:-unset}"

section "Slurm config (limits auqjob needs)"
run scontrol show config | grep -E '^(ClusterName|SLURM_VERSION|MaxArraySize|MaxJobCount|PreemptType|PreemptMode|DefMemPer|MaxMemPer|JobSubmitPlugins|SelectTypeParameters|PriorityType)'

section "partitions: name, time limit, nodes, CPUs, features"
run sinfo -o '%P|%l|%D|%c|%m|%f' | sort -u

section "partition state, priority tier and preemption (Euler preempts by tier)"
if command -v scontrol >/dev/null 2>&1; then
  scontrol -o show partition 2>/dev/null |
    sed -E 's/.*PartitionName=([^ ]+).*PriorityTier=([^ ]+).*MaxTime=([^ ]+).*PreemptMode=([^ ]+).*State=([^ ]+).*/\1 tier=\2 maxtime=\3 preempt=\4 state=\5/' |
    head -n 60
else
  echo "(scontrol: not found)"
fi

section "your accounts (associations)"
run sacctmgr -nP show assoc user="$USER" format=account,partition,qos,defaultqos,grptres,maxtres,maxwall
run my_share_info
echo "--- ~/.slurm/defaults"; cat "$HOME/.slurm/defaults" 2>/dev/null || echo "(none)"

section "QoS: preemption and limits"
run sacctmgr -nP show qos format=name,priority,preempt,preemptmode,maxwall,maxtrespu,maxjobspu

section "account CPU limits as the guard reads them"
for a in $(sacctmgr -nP show assoc user="$USER" format=account 2>/dev/null | sort -u); do
  echo "--- $a"
  run scontrol show assoc_mgr accounts="$a" flags=assoc | grep -E 'ClusterName=|GrpTRES=' | head -n 6
done

section "CPU of this login node (AVX-512?)"
grep -m1 'model name' /proc/cpuinfo
grep -m1 -o -E 'avx512f' /proc/cpuinfo || echo "no avx512f on this login node"

section "storage and quotas"
run lquota
for d in "$HOME" "${SCRATCH:-/cluster/scratch/$USER}" /cluster/project /cluster/work; do
  [ -e "$d" ] && df -h "$d" 2>/dev/null | tail -n 1 | sed "s|^|$d: |"
done
# Group-storage candidates: writable, NOT world-writable (mode 1777 dirs are shared scratch, never group storage).
echo "your Unix groups: $(id -Gn 2>/dev/null)"
ls -d /cluster/project/*/ /cluster/work/*/ 2>/dev/null | while read -r d; do
  [ -w "$d" ] || continue
  if [ -n "$(find "$d" -maxdepth 0 -perm -0002 2>/dev/null)" ]; then
    echo "world-writable (NOT group storage, do not use): $d"
  else
    echo "group-storage candidate: $(stat -c '%U:%G %A' "$d" 2>/dev/null) $d"
  fi
done
ls "${SCRATCH:-/cluster/scratch/$USER}"/__USAGE_RULES__ 2>/dev/null && head -n 30 "${SCRATCH:-/cluster/scratch/$USER}"/__USAGE_RULES__

section "module stack and candidate codes"
if type module >/dev/null 2>&1; then
  module -t avail stack 2>&1 | head -n 20
  for m in openmolcas molcas sharc pyscf hdf5 intel-oneapi-mkl openblas openmpi python eth_proxy; do
    echo "--- module spider $m"; module -t spider "$m" 2>&1 | head -n 8
  done
else
  echo "(module command not available in this shell: run with bash -l)"
fi

section "python and tools"
for p in python3 python3.12 python3.11 python3.10; do command -v "$p" >/dev/null && echo "$p: $(command -v "$p") $("$p" -V 2>&1)"; done
for t in git uv conda micromamba tmux node claude; do printf '%s: %s\n' "$t" "$(command -v "$t" || echo -)"; done

section "DRAFT site.conf (review every line)"
max_arr=$(scontrol show config 2>/dev/null | awk -F'= *' '/^MaxArraySize/{print $2}')
slurm_bin=$(command -v sbatch >/dev/null 2>&1 && dirname "$(command -v sbatch)" || echo "<dir of sbatch>")
# The account Slurm charges by default (~/.slurm/defaults, else the user's DefaultAccount), not the first one by name
acct=$(sed -n 's/^ *account *= *//p' "$HOME/.slurm/defaults" 2>/dev/null | head -n 1)
[ -n "$acct" ] || acct=$(sacctmgr -nP show user "$USER" format=defaultaccount 2>/dev/null | head -n 1)
# Longest limit among partitions that are UP (a DOWN partition's limit is not usable)
longest=$(sinfo -h -o '%a %l' 2>/dev/null | awk '$1=="up"{print $2}' | grep -v infinite |
          awk -F'[-:]' '{s=(NF==4)?$1*86400+$2*3600+$3*60+$4:$1*3600+$2*60+$3; print s, $0}' | sort -n | tail -n 1 | cut -d' ' -f2)
cat <<EOF
SLURM_BIN=$slurm_bin
LOGIN_NODES=
PARTITION_MODE=auto
SCONTROL_ACCOUNT=plain
SQUEUE_ACCOUNT=share
DEFAULT_ASSOC=${acct:-<account from my_share_info>}
MAX_ARRAY_INDEX=$( [ -n "$max_arr" ] && echo $(( max_arr - 1 )) || echo "<MaxArraySize - 1>" )
MAX_TIME_DEFAULT=${longest:-<longest standard partition limit>}
TIME_FACTOR=1.5
PREEMPT_MODE_${acct:-<account>}=off      # keep only if the partitions jobs land in have the top tier (section above)
AUQ_SW=<group storage>/software
PY=<group storage>/software/python/<cpython>/bin/python3.12
EOF
echo
echo "Note: DEFAULT_ASSOC is your default account; if you hold several shares, choose the one the work should be charged to."

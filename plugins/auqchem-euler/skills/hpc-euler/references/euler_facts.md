# Euler facts for AUQChem

One line per fact: value, source, status. [docs 2026-12-18] = read in docs.hpc.ethz.ch on that date (pages named);
[verify] = still to be read on the cluster with `scripts/euler_discover.sh`. Change a status to
[validated <date>] only with that evidence; the maintainer commits it and members run
`claude plugin marketplace update auqchem-group`.

| Fact | Value | Used for | Status / source |
|---|---|---|---|
| AI-agent policy | public data only for general cloud AI; agent runs on Euler, never with your key; heavy work on compute nodes | everything | [docs 2026-12-18] tutorials/ai-agents |
| Login | `euler.ethz.ch` (load balancer over 50 login nodes, Intel Xeon E3, 32 GB) | where Claude starts | [docs 2026-12-18] hardware/login_nodes |
| SSH | `ssh -a` / `ForwardAgent no`; ControlMaster keeps you on one login node | safe login | [docs 2026-12-18] connections/ssh |
| Slurm | 25.05 (since 13 Jan 2026); non-exclusive nodes | auqjob | [docs 2026-12-18] batchsystem/slurm |
| Partitions | do not specify; routed by `--time` (names like `normal.24h`, `gpu.24h` in squeue) | PARTITION_MODE=auto | [docs 2026-12-18] batchsystem/slurm |
| Longest wall time | `<D-HH:MM:SS>` | MAX_TIME_DEFAULT | [verify] `sinfo -o '%P %l'` |
| Default wall time | 1 h | auqjob always sets -t | [docs 2026-12-18] |
| MaxArraySize | `<n>` | MAX_ARRAY_INDEX = n - 1 | [verify] `scontrol show config` |
| Accounts | shares, `-A <share_name>` (e.g. `es_<group>`); `public` for all ETH; default in `~/.slurm/defaults` | DEFAULT_ASSOC | [docs 2026-12-18] |
| Share limits | fair share, elastic at peaks, no exclusive resources | guard BASE_ required | [docs 2026-12-18] users/shareholders |
| GrpTRES cpu on the share | `<none or n>` | guard | [verify] discovery "account CPU limits" |
| Preemption | none documented | PREEMPT_MODE_=off | [verify] `sacctmgr show qos` |
| ReqNodeNotAvail | normal queue wait, no action | WAIT_OK_EXTRA | [docs 2026-12-18] batchsystem/slurm |
| Environment | jobs inherit the submitting shell's environment | EXPORT_SCRUB, module purge | [docs 2026-12-18] |
| Memory | `--mem-per-cpu` documented | stage headers | [docs 2026-12-18]; `--mem` behaviour [verify] in canary |
| Slurm from inside jobs | `srun sbatch --wrap=...` documented | guard/agent in a batch job | [docs 2026-12-18]; [verify] `auqjob doctor` in a job |
| Home | `/cluster/home/$USER`, 50 GB, 500k files, backed up | small state only | [docs 2026-12-18] hardware/storage |
| Scratch | `/cluster/scratch/$USER`, Lustre, 2.5 TB, 1M files, files > 15 days deleted, no backup, no timestamp tricks | run dirs, finalize within 15 d | [docs 2026-12-18] |
| Project | `/cluster/project/<group>`, NFS, snapshots + backups, never purged | AUQ_SW, projects, results | [docs 2026-12-18]; path, quota [verify] `lquota <path>` |
| Work | `/cluster/work/<group>`, Lustre, backups, `nobackup/` folders excluded | large results | [docs 2026-12-18]; path, quota [verify] |
| Node-local scratch | `$TMPDIR` only with `--tmp=<size>` (default 0); 340 GB-1.8 TB | OpenMolcas WorkDir | [docs 2026-12-18] |
| CPUs | AMD EPYC 7742/7H12 (Zen2), 7763 (Zen3), 9654 (Zen4, AVX-512); fat nodes 2-4 TB | build target znver2; SIGILL trap | [docs 2026-12-18] hardware/cpu_nodes |
| Node feature names | `<sinfo -o %f>` | `--constraint` if ever needed | [verify] |
| Stacks | modules: stack/2025-06, 2024-06, 2024-04; Spack: 2026-06 (gcc 15, OpenMPI 5, Python 3.14), 2025-06 | builds, stage headers | [docs 2026-12-18] software/software-stack |
| Site QC modules | openmolcas/25.02; sharc/3.0.2, 4.0 (not AUQChem's validated builds) | group builds needed | [docs 2026-12-18] |
| Internet from compute nodes | `module load eth_proxy` | installs, Claude in a job | [docs 2026-12-18] |
| Claude Code in a job | euler-tunnel + tmux in the job | long agent sessions | [docs 2026-12-18] tutorials/ai-agents |

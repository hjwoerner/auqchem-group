# Euler facts for AUQChem

One line per fact: value, source, status. [docs 2026-12-18] = read in docs.hpc.ethz.ch on that date (pages named);
[validated 2026-12-18] = read on the cluster on that date from a login node with `scripts/euler_discover.sh`, or with
the follow-up `scontrol show partition` where the row says so; [verify] = still to be checked on the cluster.
Change a status to [validated <date>] only with that evidence; the maintainer commits it and members run
`claude plugin marketplace update auqchem-group`. Group-specific values (share name and size, group paths) live in
the group's site.conf on Euler, not in this public file: `<share>` and `<group>` below.

| Fact | Value | Used for | Status / source |
|---|---|---|---|
| AI-agent policy | public data only for general cloud AI; agent runs on Euler, never with your key; heavy work on compute nodes | everything | [docs 2026-12-18] tutorials/ai-agents |
| Login | `euler.ethz.ch` (load balancer over 50 login nodes, 32 GB). Login node CPU: Intel Xeon E3-1284L v4, **no AVX-512** | where Claude starts; never build `-march=native` here | [docs 2026-12-18] hardware/login_nodes; CPU [validated 2026-12-18] |
| SSH | `ssh -a` / `ForwardAgent no`; ControlMaster keeps you on one login node | safe login | [docs 2026-12-18] connections/ssh |
| Slurm | 25.05.9; client commands in `/cluster/apps/slurm/bin`; non-exclusive nodes; `SelectTypeParameters=CR_CORE_MEMORY,CR_ONE_TASK_PER_CORE`; `DefMemPerNode=UNLIMITED`; lua job-submit plugin | auqjob, SLURM_BIN | [validated 2026-12-18] `scontrol show config`; non-exclusive [docs 2026-12-18] |
| Partitions | do not specify; routed by `--time` (lua submit plugin). Families `normal`, `bigmem`, `ultramem`, `gpu`, `gpuhe`, `gpupr`, `cuda13pr`, each as `.4h`, `.24h`, `.120h`, `.bulk`; also `hw_nodes`, `canary` | PARTITION_MODE=auto | [docs 2026-12-18] batchsystem/slurm; names [validated 2026-12-18] `sinfo` |
| Partition state | **UP:** all `*.4h` (MaxTime 04:00:00), all `*.24h` (2-00:00:00), `hw_nodes`. **DOWN:** all `*.120h` and `*.bulk` (MaxTime 15-00:00:00; 5-00:00:00 for `gpupr`/`cuda13pr`), `canary` | MAX_TIME_DEFAULT | [validated 2026-12-18] `scontrol show partition`; whether DOWN is maintenance or permanent [verify] |
| Longest wall time | **2-00:00:00** while `*.120h`/`*.bulk` are DOWN (15-00:00:00 if they come back). `normal.120h` has a 15-day MaxTime despite its name | MAX_TIME_DEFAULT=2-00:00:00 | [validated 2026-12-18] `scontrol show partition` |
| Default wall time | 1 h per docs; partition DefaultTime: `normal.4h` 01:00:00, `normal.24h` 08:00:00, `normal.120h` 1-12:00:00, `normal.bulk` 04:00:00 | auqjob always sets -t | [docs 2026-12-18]; DefaultTime [validated 2026-12-18] `scontrol show partition` |
| MaxArraySize | 15000 (MaxJobCount 200000) | MAX_ARRAY_INDEX=14999 | [validated 2026-12-18] `scontrol show config` |
| Accounts | shares, `-A <share>`; `public` for all ETH; default in `~/.slurm/defaults` (absent unless created). `sacctmgr` also lists associations as `<partition>/<share>` and `%<...>` forms (e.g. `normal/<share>`, `%bigmem/<share>`): use the plain share name | DEFAULT_ASSOC=<share> | [docs 2026-12-18]; association list [validated 2026-12-18] `sacctmgr show assoc` |
| Account shown by squeue | `-A es_x` shows as `normal/es_x` (class prefix; QOS `es_x/normal/4`); `scontrol update ... QOS=` is refused ("Update of QOS is not supported") | SQUEUE_ACCOUNT=share (auqjob strips the class) | [validated 2026-12-18] canaries 25302781 (move failed, plain) and 25308541 (released by the guard, share) |
| Share size | per share, from `my_share_info` (cores, RAM, GPUs); `public`: 48 cores, 128 GiB, no GPUs | guard BASE_ [group] | [validated 2026-12-18] `my_share_info` |
| Share limits | fair share, elastic at peaks, no exclusive resources | guard BASE_ required | [docs 2026-12-18] users/shareholders |
| GrpTRES cpu on shares | none: `GrpTRES=cpu=N(0)` on the share and `public` associations checked | guard BASE_ required | [validated 2026-12-18] discovery "account CPU limits" |
| Share QoS | one QoS per share (`<share>/normal/<n>`) with a per-user ceiling `MaxTRESPU` (cpu=1024 seen) | per-user ceiling above BASE_ | [validated 2026-12-18] `sacctmgr show qos` |
| Preemption | `PreemptType=preempt/partition_prio`, `PreemptMode=REQUEUE` on every partition; no QoS preempts. PriorityTier: `*.4h`, `*.24h`, `*.120h`, `canary` 1000 (the top); `*.bulk` 250; `hw_nodes` 10. So jobs in `.4h`/`.24h` cannot be preempted; jobs in `*.bulk` or `hw_nodes` can be (requeued) | PREEMPT_MODE_<share>=off | [validated 2026-12-18] `scontrol show config`, `scontrol show partition`, `sacctmgr show qos`; whether auto routing ever picks `*.bulk` [verify] in the canary (`sacct -o Partition`) |
| ReqNodeNotAvail | normal queue wait, no action | WAIT_OK_EXTRA=ReqNodeNotAvail | [docs 2026-12-18] batchsystem/slurm |
| Environment | jobs inherit the submitting shell's environment, **and `~/.bashrc` runs again at job start**: a variable removed at submission (`env -u PYTHONPATH sbatch ...`) is back in the job when `.bashrc` sets it | EXPORT_SCRUB, module purge, **plus `unset PYTHONPATH ...` in the stage header** | [docs 2026-12-18]; `.bashrc` at job start [validated 2026-12-18] test job with `env -u PYTHONPATH sbatch --wrap`, and canary facts.txt |
| Memory | `--mem-per-cpu` only: the cli_filter rejects `--mem` ("Requesting memory by node is not supported"); `DefMemPerNode`/`MaxMemPerNode` UNLIMITED in config | stage `sbatch = --mem-per-cpu=`, never `mem=` | [docs 2026-12-18]; [validated 2026-12-18] canary submission refused with `mem=1G`, accepted with `--mem-per-cpu=1G` |
| Slurm from inside jobs | `srun sbatch --wrap=...` documented | guard/agent in a batch job | [docs 2026-12-18]; [verify] `auqjob doctor` in a job |
| Home | `/cluster/home/$USER`, quota 45 GB soft / 50 GB hard, 450k / 500k files, backed up | small state only | [docs 2026-12-18] hardware/storage; quota [validated 2026-12-18] `lquota` |
| Scratch | `/cluster/scratch/$USER`, Lustre, quota 2.5 TB soft / 2.7 TB hard, 1M / 1.5M files; files > 15 days deleted, no backup, no timestamp tricks (`__USAGE_RULES__` rules 2, 3) | run dirs, finalize within 15 d | [docs 2026-12-18]; quota and rules [validated 2026-12-18] `lquota`, `__USAGE_RULES__` |
| Project | `/cluster/project/<group>`, NFS, snapshots + backups, never purged; automounted, so not listed by `ls /cluster/project/*/` | AUQ_SW, projects, results | [docs 2026-12-18]; path, quota [verify] `lquota <path>` |
| Work | `/cluster/work/<group>`, Lustre, backups, `nobackup/` folders excluded; automounted group directories are writable for members | large results; AUQ_SW and the shared site.conf [group] | [docs 2026-12-18]; writable [validated 2026-12-18]; quota [verify] `lquota /cluster/work/<group>` |
| Node-local scratch | `$TMPDIR` only with `--tmp=<size>` (default 0); 340 GB-1.8 TB | OpenMolcas WorkDir | [docs 2026-12-18] |
| CPUs | CPU partitions (`normal`): AMD EPYC 7742, 7H12 (Zen2, 128 cores, ~250-500 GB), 7763 (Zen3, 128 cores, ~250 GB), 9654 (Zen4, AVX-512, 192 cores, ~380 GB). `ultramem`: 7742 at ~2 TB and 9654 at ~3 TB. GPU partitions also have EPYC 9554, 9354, 7413 and Intel Xeon Gold 6240/6240R | build target znver2; SIGILL trap | [docs 2026-12-18] hardware/cpu_nodes; [validated 2026-12-18] `sinfo` |
| Node feature names | CPU model as a feature: `EPYC_7742`, `EPYC_7H12`, `EPYC_7763`, `EPYC_9654` (also `AMD`, `Intel`, `ib`, `ethernet`, `ibfabric<n>`, `fabric8`, `new_lustre`, `production`, `cuda12`, `cuda13`, `gpu`, `gpuhe`, `gpupr`) | `--constraint` if ever needed | [validated 2026-12-18] `sinfo -o %f` |
| Stacks | modules: stack/2025-06, 2024-06, 2024-05, 2024-04, 2024-03-beta; Spack: 2026-06 (gcc 15, OpenMPI 5, Python 3.14), 2025-06 | builds, stage headers | [docs 2026-12-18] software/software-stack; module list [validated 2026-12-18] `module avail stack`; Spack 2026-06 [verify] |
| Site QC modules | openmolcas/25.02 **and openmolcas/26.06**; sharc/3.0.2, 4.0; no pyscf module. Not AUQChem's validated builds (AUQChem used a snapshot 890 commits after v26.06 with MKL ILP64 and the CRPR patch) | group builds needed for core-hole work; 26.06 module maybe for valence work after a check | [validated 2026-12-18] `module spider`; build options of openmolcas/26.06 [verify] |
| Libraries (modules) | hdf5 1.8.21-1.14.3; intel-oneapi-mkl 2023.2.0; openblas 0.3.23-0.3.28; openmpi 4.1.1-5.0.5 | builds | [validated 2026-12-18] `module spider` |
| Python | system `python3` 3.10.12 on login nodes; python modules 3.8-3.9 only; no `uv`, `conda` or `micromamba` on PATH | PY= needs a standalone CPython under AUQ_SW [group] | [validated 2026-12-18] |
| Internet from compute nodes | `module load eth_proxy` (module exists) | installs, Claude in a job | [docs 2026-12-18]; module [validated 2026-12-18] `module spider` |
| Claude Code in a job | euler-tunnel + tmux in the job (`tmux` at `/usr/bin/tmux`) | long agent sessions | [docs 2026-12-18] tutorials/ai-agents; tmux [validated 2026-12-18] |

## Discovery script, first run (2026-12-18)
The first run's draft site.conf had three wrong guesses; the first two are fixed in the script, the third is now
backed by a partition section:
- `DEFAULT_ASSOC` was the first association in sort order (a `%bigmem/<share>` form). Now: `~/.slurm/defaults`, else
  the user's DefaultAccount.
- `MAX_TIME_DEFAULT` was the longest limit of any partition, including DOWN ones (gave 15-00:00:00). Now: the longest
  among UP partitions.
- `PREEMPT_MODE_<share>=off` came from the QoS section alone, but Euler preempts by partition tier. The script now
  prints each partition's State, PriorityTier and PreemptMode; check them before keeping `off`.

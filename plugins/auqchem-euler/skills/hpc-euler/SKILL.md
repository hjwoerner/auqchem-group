---
name: hpc-euler
description: Running AUQChem campaigns (OpenMolcas, SHARC, MCTDH-type engines, UKRmol+, PySCF) on the ETH Zurich Euler Slurm cluster, within ETH's rules for AI agents. A companion to the auqchem plugin's hpc-s3df skill - every auqjob rule there applies; this skill gives the Euler side - ETH's AI-agent policy (data classification, credentials, agent runs on Euler not with access to it, heavy work off login nodes), where Claude and the guard run (euler-tunnel batch job, login node, or git-only relay), the site settings (PARTITION_MODE=auto, shares as accounts, WAIT_OK_EXTRA=ReqNodeNotAvail, BASE_ caps on a fair-share account), storage (50 GB home, 15-day scratch purge on Lustre, group project/work, $TMPDIR only with --tmp), the module/Spack stacks versus the group software root, mixed AMD Zen2/Zen3/Zen4 nodes and the AVX-512 trap, and stage-script headers. Use it for any task that mentions Euler, euler.ethz.ch, ETH cluster, shares or es_ accounts, euler-tunnel, or that sets up, submits, monitors or fixes AUQChem jobs at ETH.
---
# AUQChem on ETH Euler

**Read with** `auqchem:hpc-s3df` (the auqjob job layer and all cluster gates). This skill gives only the Euler
deltas; scientific gates are in `auqchem:qc-workflow`. "S3DF" in those skills is where the rules were learned, not a
limit: auqjob reads every site fact from `site.conf`.

**Status tags:** [docs <date>] = stated in the ETH HPC documentation (docs.hpc.ethz.ch) on that date;
[verify] = not yet checked for this group (run the discovery script); [group] = a group decision
([references/group_setup.md](references/group_setup.md)); [validated <date>] = held in a real run here.

## ETH's rules for AI agents come first [docs 2026-12-18, "Using cloud based AI agents on/with Euler"]
These are hard limits for the agent, above any AUQChem default:
1. **Data classification decides whether Claude may see it.** Only *public* data may go to general cloud AI
   services. Internal and confidential data (unpublished drafts, routine lab data, **unpublished research results**,
   NDA or industry code) only to services on ETH's list of approved external cloud services. Unlabelled data counts as
   at least internal. Before reading project data, check the project's classification in its README/METHOD.md. If it is
   missing or not cleared [group], ask the user; never assume "public".
2. **Never touch credentials.** No ETH password, verification code or private SSH key in the chat, in a terminal the
   agent drives, or in a file it can read. If a command asks for a password (ssh, git, sudo), stop and tell the user
   to run it in their own terminal. Never read `~/.ssh/id_*`. AI API keys live in a `chmod 600` file in `$HOME`, never
   in `/cluster/project`, `/cluster/work`, `/cluster/scratch` or Git.
3. **The agent runs on Euler, not with access to Euler.** The user logs in (`ssh -a`, `ForwardAgent no`) and starts
   Claude inside that session. auqjob's `ssh` mode (an agent on a laptop using the user's key) is **not used at
   ETH**: `LOGIN_NODES` stays empty in site.conf.
4. **Heavy work goes to a compute node.** Chat, edits, job scripts and `sbatch` are fine on a login node. Test
   suites (`auqjob selftest`, `tests/run_all.sh`), compiling, debugging runs, several agents in parallel: in an
   interactive or batch job.
5. **Colleagues' files:** never open another person's or partner's files in shared group storage without their
   explicit permission. Start Claude in the project directory, never in `$HOME` or the root of group storage.
6. **Command confirmation stays on.** No permission-bypass modes on Euler; destructive or shared-resource actions go
   through the user (hpc-s3df: commandNOW, never route around a refusal).
7. **No runaway submissions.** ETH names loops that submit thousands of jobs or keep resubmitting failures. auqjob's
   held submission, duplicate check, guard and "deterministic failures are not resubmitted" are the defence. Never
   bypass them with plain `sbatch` loops.
8. **When something goes wrong:** stop the agent, `scancel` the affected jobs, keep shell history and logs, and tell
   the user to report it (supervisor; ETH IT security for data leaks). Never clean up the evidence.

## Where Claude, the guard and the tests run
| Setup | auqjob mode | When |
|---|---|---|
| Claude in `tmux` **inside a batch job** started with `euler-tunnel` (compute node; `module load eth_proxy` before starting Claude) | `local` | operating a campaign: long sessions, heavy checks allowed [docs] |
| Claude on a **login node**, briefly | `local` | planning, editing, submitting. tmux here is lost on reconnect: 50 nodes behind a load balancer [docs] |
| Claude **off Euler** on a Git copy of the project; the user pulls and runs `commandNOW.sh` on Euler | `relay` | ETH's safest option; analysis and inputs, slow for live operation [docs] |

- Slurm commands work from inside a job on Euler (`srun sbatch --wrap=...` is documented) [docs], so the
  euler-tunnel session runs auqjob in `local` mode [verify with `auqjob doctor` inside the job].
- **The guard** (`auqjob guard start`) is a light long-running loop. Run it in the same euler-tunnel job as Claude,
  or in its own 1-core batch job, never as a forgotten process on a login node. It stops when that job ends:
  `auqjob status` then shows `GUARD-DOWN`, and new submissions wait held until it restarts (safe by design).
- `$PY $AUQJOB selftest` and builds: `srun --pty --cpus-per-task=4 --mem-per-cpu=4G --time=01:00:00 bash` first.

## Site settings (templates/site.conf.euler, templates/guard.conf.euler)
- **Partitions: never name them** ("Don't specify partitions" [docs]). Slurm routes by `--time`, so
  `PARTITION_MODE=auto` with `SQUEUE_ACCOUNT=share`, `SCONTROL_ACCOUNT=plain`. Euler shows a job submitted with
  `-A es_x` as account `normal/es_x` (QOS `es_x/normal/4`) and refuses QOS updates; `share` keys it by `es_x`
  [validated 2026-12-18, canary]. Needs an auqchem build with these options (check below).
- **Accounts are shares** (`-A <share_name>`, e.g. `es_<group>`; `public` is open to all ETH members) [docs]:
  `DEFAULT_ASSOC=<share>`. Also set `account=<share>` in `~/.slurm/defaults` for jobs outside auqjob [docs].
- **Fair share, no hard cap:** a share may use far more than its size at peaks if the average stays fair [docs].
  The guard finds no `GrpTRES` limit to read, so `BASE_<share>=<cores>` is **required** [group]; without it the guard
  releases nothing (F22: an unknown limit never means "no limit").
- **`ReqNodeNotAvail, UnavailableNodes:...` only means queued** on Euler ("No user action is required; just patience"
  [docs]). auqjob would re-hold and avoid such jobs: set `WAIT_OK_EXTRA=ReqNodeNotAvail` in guard.conf.
- **Jobs inherit the submitting shell's environment** [docs], **and `~/.bashrc` runs again at job start**
  [validated 2026-12-18]: auqjob's `EXPORT_SCRUB` cannot remove what `.bashrc` sets. Every stage script does
  `module purge` and `unset PYTHONPATH PYTHONHOME ...` (templates/stage_header.euler.slurm); never edit a member's
  `.bashrc` for this, their own jobs may need it.
- Default wall time is 1 h [docs]; auqjob always sets `-t` from the budget. The longest limit -> `MAX_TIME_DEFAULT`
  [verify: `sinfo -o '%P %l'`]. MaxArraySize -> `MAX_ARRAY_INDEX` [verify].
- Preemption of share jobs: none documented; `PREEMPT_MODE_<share>=off` [verify: `sacctmgr show qos`].
- Memory: Euler's cli_filter **rejects `--mem`** ("Requesting memory by node is not supported") [validated 2026-12-18,
  canary]: never use a stage's `mem=`; put `sbatch = --mem-per-cpu=<size>` in the stage. Check `ReqMem`/`MaxRSS` in the canary.
- Useful in audits: `myjobs -j <id>` (readable job summary) and `get_inefficient_jobs` (over-requested CPU/RAM) [docs].

Check that the installed auqchem has the Euler options before the first submission:

```bash
grep -q PARTITION_MODE "$AUQJOB_DIR/auqjob/siteconf.py" && grep -q WAIT_OK_EXTRA "$AUQJOB_DIR/auqjob/guard.py" &&
  grep -q '"share"' "$AUQJOB_DIR/auqjob/slurm.py" && echo ok
```

(`$AUQJOB_DIR` = `<auqchem plugin>/skills/hpc-s3df/scripts/auqjob`.) If not: stop and tell the user. The group
marketplace must point at a version that has them (README of the group repo).

## Storage [docs 2026-12-18]
| Area | Size / rules | AUQChem use |
|---|---|---|
| `$HOME` `/cluster/home/$USER` | 50 GB, 500k files; snapshots + nightly backup | `~/.auqchem` (guard state), Claude Code itself, dotfiles. No software builds, no caches |
| `$SCRATCH` `/cluster/scratch/$USER` (Lustre) | 2.5 TB, 1M files; **files older than 15 days deleted**; no backup | live campaign run directories with large files |
| `/cluster/project/<group>` (NFS) | share-dependent; snapshots, backups, never purged | `AUQ_SW` software root [group], shared `site.conf`, project trees, ledgers, finalized results |
| `/cluster/work/<group>` (Lustre) | share-dependent; backups, never purged | large results and archives; regenerable data under a `nobackup/` folder |
| `$TMPDIR` (node-local SSD) | **0 unless the job asks `--tmp=<size>`**; 340 GB to 1.8 TB per node; deleted at job end | OpenMolcas `WorkDir`, SHARC QM scratch, anything with many small files |

- **Never change file timestamps to dodge the scratch purge.** ETH treats it as an account offence (scratch rules,
  rule 3) [docs]. Instead: inputs, `config/`, the ledger and `logs/` live in group storage. Run directories on scratch
  are finalized (`auqjob finalize`) to group storage within 15 days. PROGRESS.md records the purge date of each wave.
- Lustre scratch is slow for many small files [docs]: per-task scratch on `$TMPDIR` (hpc-s3df rule 14), copy back.
- Shared group storage: `umask 002` and group-owned folders for shared trees. Private projects stay private.
- **Group storage is a folder owned by your share's Unix group** (`stat -c '%U:%G %A'`; `id -Gn` lists your groups),
  never a world-writable (mode `1777`) directory under `/cluster/work` or `/cluster/project`: those are shared scratch
  areas, anyone can pre-create or replace files there, and a site.conf or `AUQ_SW` in one is a security hole. If
  the owner is unclear, stop and ask the user.

## Software [docs 2026-12-18]
- Stacks: `module load stack/2025-06` (modules + Spack; gcc 8/12/14, oneAPI, aocc), `stack/2024-06`. The 2026-06
  stack is Spack-only: `. /cluster/software/stacks/2026-06/setup-env.sh` (gcc 15, OpenMPI 5, Python 3.14). No stack
  is loaded at login. Avoid the OpenMPI 4.1.6 of stack 2024-04 on Euler IX nodes (documented bug; use 2024-06).
- Site modules `openmolcas/25.02` and `sharc/3.0.2`, `sharc/4.0` exist but are **not** the builds AUQChem validated
  (OpenMolcas v26.06 with MKL ILP64 and the CRPR patch; SHARC 4.1 with `patches/sharc/`). Build those once into the
  group root `AUQ_SW` with the code skills' recipes and hpc-s3df `software_root.md`. Deviation [group]: the root is
  shared by the group, one maintainer per code, `REGISTRY.md` updated with every build.
- `PY=` in site.conf: a standalone CPython under `AUQ_SW` (uv), so jobs need no module for auqjob itself.
- **CPUs:** compute nodes are AMD EPYC 7742/7H12 (Zen2), 7763 (Zen3) and 9654 (Zen4, Euler IX, AVX-512); login nodes
  are Intel Xeon E3 [docs]. So:
  - build on a compute node (policy, rule 4) with an explicit target: `-march=x86-64-v3 -mtune=znver3` (AVX2/FMA)
    runs on every compute node and on the Intel login nodes. Not `-march=znver2`: it lets gcc use AMD-only
    instructions (SSE4a, ...) that crash on the Intel login nodes. Never `-march=native`, never AVX-512;
  - an AVX-512 (x86-64-v4) binary or conda package raises SIGILL on Zen2/Zen3 nodes: the pyscf skill's milano trap;
  - Euler advises against requesting CPU types unless needed [docs]. Pin a stage to Zen4 only for a measured gain,
    with the feature name from `sinfo -o "%f"` [verify].
- Compute nodes reach the internet only through `module load eth_proxy` [docs]. Install on login or interactive
  nodes; production jobs must not need the network.

## Setup jobs (jobs/) [tested off Euler 2026-12-18: full builds + tests with gcc 13, MKL 2025, OpenBLAS, FFTW; on Euler: verify]
Each is a batch script (`#SBATCH` header, builds on a compute node, ETH rule 4) that refuses to run on a login node,
never overwrites a versioned folder, registers its result in `$AUQ_SW/REGISTRY.md`, fills only missing or placeholder
`site.conf` keys (backup first) and ends with `RESULT <name>: PASS|FAIL`.
| Script | What | Default resources |
|---|---|---|
| `jobs/submit_setup.sh` | queues the four below (python first, then the other three in parallel, `afterok`) | login node, sbatch only |
| `jobs/build_python.sh` | CPython 3.12 (uv, python-build-standalone) → `PY=`; `envs/qc-base` (numpy scipy h5py matplotlib pillow pyparsing six) | 4 cores, 1 h |
| `jobs/run_tests.sh` | `auqjob doctor`, `auqjob selftest`, the Euler options, `tests/run_all.sh`, CPU check | 4 cores, 1 h |
| `jobs/build_openmolcas.sh` | OpenMolcas b65003763, MKL ILP64 + OpenMP + HDF5 → `openmolcas/v26.06-mkl-omp` (`MOLCAS=`) and `-crpr` (CRPR patch); `pymolcas verify standard:000,003` | 16 cores, 8 h (≈ 10 min on 4 cores off Euler) |
| `jobs/build_sharc.sh` | SHARC 4.1 ec7ae737 → `sharc/4.1` (`SHARC=`), patched `sharc/4.1-patched` (`SHARC_X=`), `wfoverlap_ascii.x`, `envs/sharc-4.1`; LVC_overlap test | 8 cores, 2 h |
| `jobs/setup_canary.sh` | copies `canary/` to `~/auqchem/canary` with your share and prints the canary steps | login node, copy only |
- Modules: `EULER_STACK` (default `stack/2025-06`) and `EULER_MODULES` (default `gcc/12.2.0 cmake hdf5/1.12.3 openblas
  openmpi/4.1.7 fftw/3.3.10-7ychwvk`; stack/2025-06 has no MKL module, so `MKLROOT` defaults to the system MKL 2023.2
  under `/cluster/software/commercial/intel`) [validated 2026-12-18, setup jobs PASS]. Network inside the jobs: `eth_proxy`.
- `pymolcas verify` needs the group name: `verify 000 003` runs **no** test and still reports success; the job runs
  `standard:000,003` and reads `build/test/result`.
- The LVC test passes on: all 61 steps, step-0 Etot equal to SHARC's reference, Etot window < 0.05 eV. Later steps
  are not compared (the reference used `phase_correction_algo zhou2020` and an Intel build; hops may differ).
- SHARC's python tools import pyscf, numba, ...: put `envs/sharc-4.1/bin` first on PATH in SHARC stage scripts.
- Disk: about 10 GB (OpenMolcas 2 × 3.7 GB, SHARC 0.5 GB, envs 1.5 GB, caches 0.5 GB).

## First-time setup
1. **Discover** (maintainer, on a login node, read-only): `bash scripts/euler_discover.sh > euler_facts_<date>.txt`;
   copy the results into [references/euler_facts.md](references/euler_facts.md) with [validated <date>].
2. **Group decisions** [group] in `references/group_setup.md`: data classification and the approved-service status of
   the Claude service in use; the share; `AUQ_SW`; shared site.conf path; per-person caps.
3. **Software** (maintainer, once per software root): `bash jobs/submit_setup.sh`; all four logs end with
   `RESULT ...: PASS`.
4. **Per person:** `export AUQ_SITE_CONF=<shared site.conf>` in `~/.bashrc`; `~/.auqchem/guard/guard.conf` from
   `templates/guard.conf.euler`; in a compute-node job: `bash jobs/submit_setup.sh --only tests`.
5. **Canary** per person and share: `bash jobs/setup_canary.sh`, then the steps it prints: a held 1-core, ~2-minute
   stage via `auqjob submit`. The guard releases it, it runs,
   gate PASS. Check `myjobs -j <id>`, `sacct -j <id> -o ReqMem,MaxRSS,Partition`, and while it runs
   `squeue -j <id> -o '%a %P'`: Euler prints `normal/<share>`; with `SQUEUE_ACCOUNT=share` the guard log must show
   `act=release ... to=<share>` with no `MOVE-FAILED`. A move or a job the guard leaves held means it cannot match
   the job to its pool: stop and report it before any campaign.

## References and files
- [references/euler_facts.md](references/euler_facts.md): every Euler fact with its source and status.
- [references/group_setup.md](references/group_setup.md): group decisions, onboarding, updating.
- [scripts/euler_discover.sh](scripts/euler_discover.sh): read-only fact collection with a draft site.conf.
- [jobs/](jobs/): the setup jobs above; [canary/](canary/): the canary project.
- [templates/site.conf.euler](templates/site.conf.euler), [templates/guard.conf.euler](templates/guard.conf.euler),
  [templates/stage_header.euler.slurm](templates/stage_header.euler.slurm).

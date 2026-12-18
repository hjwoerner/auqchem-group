---
name: hpc-euler
description: Running AUQChem campaigns (OpenMolcas, SHARC, MCTDH-type engines, UKRmol+, PySCF) on the ETH Zurich Euler Slurm cluster. A companion to the auqchem plugin's hpc-s3df skill - every auqjob rule there applies; this skill gives the Euler side - the first-time site setup (read-only discovery script, site.conf with PARTITION_MODE=auto for wall-time partition routing, guard.conf with per-person caps of the group's shareholder share), where the agent runs (Euler login node, laptop over ssh, or relay), storage (home, scratch purge, group project/work, node-local $TMPDIR), the module stack versus the group software root, heterogeneous CPUs and the AVX-512 trap, compute-node internet through the ETH proxy, and stage-script headers for Euler. Use it for any task that mentions Euler, euler.ethz.ch, ETH cluster, shareholder accounts or es_ accounts, or that sets up, submits, monitors or fixes AUQChem jobs at ETH.
---
# AUQChem on ETH Euler

**Read first:** `auqchem:hpc-s3df` (the auqjob job layer and all cluster gates). This skill only gives the Euler
deltas. The scientific gates are in `auqchem:qc-workflow`; per-code advice in the code skills. The `S3DF` in
their names is where they were learned, not a limit: the code reads every site fact from `site.conf`.

**Status tags.** [verify] = a general Euler fact not yet checked for this group (settle it with the discovery script
and write the answer into `references/euler_facts.md`); [group] = a decision for the group, not a site fact;
[validated <date>] = checked on Euler by this group.

## Requirement: auqjob with `PARTITION_MODE`
Euler's scheduler picks the partition from the requested wall time, and a shareholder share belongs to the account,
not to an account@partition pair [verify]. auqjob handles that with `PARTITION_MODE=auto` in site.conf: associations
are bare accounts, `sbatch` gets no `-p`, and the guard keeps one pool per account. Check that the installed auqchem
has it before the first submission:

```bash
grep -q PARTITION_MODE "$(dirname "$(dirname "$AUQJOB")")/auqjob/siteconf.py" && echo ok || echo "auqchem too old"
```

(`$AUQJOB` = `<plugin>/skills/hpc-s3df/scripts/auqjob/bin/auqjob`.) Without it, give every stage an explicit
`assoc = <account>@<partition>`, set `ASSOCS` per partition in guard.conf, and tell the user the guard then caps each
partition separately, not the account as a whole.

## First-time setup (once per person; steps 1-2 once per group)
1. **Discover** on an Euler login node: `bash <this skill>/scripts/euler_discover.sh > euler_facts_$(date +%F).txt`.
   It is read-only: Slurm config, partitions and time limits, your accounts and QoS, preemption, MaxArraySize, node
   features and CPU flags, quotas, the module stack, Python. Its last section is a draft site.conf. Copy what it found
   into `references/euler_facts.md` (one maintainer, via the group repo) and mark those lines [validated <date>].
2. **Group decisions** [group], recorded in `references/group_setup.md`:
   - the shared `site.conf` (one file, `AUQ_SITE_CONF=` pointing at it from everyone's shell profile);
   - the group software root `AUQ_SW` (one shared tree, not one per person; see below);
   - the per-person core caps for the guard (`BASE_<account>` = the cores the group may use, `CAP_PCT` per person).
3. **Per person:** `AUQ_HOME=~/.auqchem` (guard state; small), `guard.conf` from `templates/guard.conf.euler`,
   then `$PY $AUQJOB doctor` and `$PY $AUQJOB selftest` (mock Slurm, ~1 min, no jobs).
4. **Canary** (once per person and account): a held 1-core, 5-minute job through `auqjob submit`, read back with
   `squeue`, released by the guard, finished, gate PASS. hpc-s3df's live canaries list the rest.

## Where the agent runs (the access mode follows)
- **Claude Code on an Euler login node** -> auqjob `local` mode. Simplest. Keep interactive use light (login nodes
  are shared [verify the login-node rules]); start the guard detached with `auqjob guard start`, never from the chat
  (it dies with the chat). Use `tmux` so a dropped ssh connection does not kill the session.
- **Claude Code on your laptop**, project files synced or on a mounted Euler path -> `ssh` mode:
  `LOGIN_NODES=euler.ethz.ch`, an ssh key the agent can use non-interactively (`BatchMode=yes`) and, from outside the
  ETH network, the VPN [verify]. If ssh asks for anything interactive, auqjob falls back to relay.
- **A cloud Claude session** (claude.ai/code) -> `relay` mode: the agent writes `commandNOW.sh`, a person runs it on
  Euler. Fine for analysis and planning; slow for operating a live campaign.

## Accounts, partitions, wall time [verify all]
- Shareholder accounts: `my_share_info` (Euler helper) or `sacctmgr show assoc user=$USER format=account,qos`.
  Write the account into `DEFAULT_ASSOC=<account>` (no `@partition` with `PARTITION_MODE=auto`).
- Partitions follow `--time`; the longest standard limit sets `MAX_TIME_DEFAULT`. auqjob clamps the budgeted time
  (`est_h x TIME_FACTOR`) to it, so long PT2 stages need a cost test and checkpointed restarts, not a longer limit.
- Shareholder jobs are normally not preempted: `PREEMPT_MODE_<account>=off` unless `sacctmgr show qos` says otherwise.
  Then `restart = none` stages may go anywhere; keep the restart classes anyway (they decide resubmission).
- There is usually no `GrpTRES` CPU limit on a shareholder account (fair share instead). The guard then has no limit
  to read and **must** get `BASE_<account>=<cores>` in guard.conf; without it, it releases nothing there (by design, F22).
- MaxArraySize: from `scontrol show config`; `MAX_ARRAY_INDEX` = MaxArraySize - 1.

## Storage [verify sizes and purge rules with the discovery script]
| Area | Use for | Never for |
|---|---|---|
| `$HOME` (small quota) | `~/.auqchem` (site link, guard state), dotfiles | software, caches, run data |
| `/cluster/scratch/$USER` (large, old files purged) | live run directories of a campaign | anything you need after the purge window; software |
| group `/cluster/project/<group>` or `/cluster/work/<group>` (shareholder storage) | `AUQ_SW` software root, finished/archived projects, shared site.conf | per-step scratch I/O |
| `$TMPDIR` inside a job (node-local) | OpenMolcas `WorkDir`, SHARC QM scratch | results (gone at job end: copy back) |

- OpenMolcas `WorkDir` on `$TMPDIR` (hpc-s3df rule 14). Request local disk if the site needs it (`--tmp=` [verify]).
- A campaign on scratch must finalize (`auqjob finalize`) into group storage before the purge window ends. Put the
  date into PROGRESS.md.
- Package caches (`conda`, `uv`, `pip`) go to `$AUQ_SW/cache/`, never to `$HOME` (hpc-s3df software_root.md).

## Software: module stack or the group root
- Euler ships a module stack (`module load stack/<version>`, then compilers, MPI, Python [verify names]).
  `module spider openmolcas` may find a site build; use it only if it is the version and variant the skills assume
  (OpenMolcas v26.06 with MKL ILP64 and HDF5; the CRPR patch, if needed, still requires a group build).
- Otherwise build once into the **group** root `AUQ_SW` with the recipes of the code skills and
  hpc-s3df `software_root.md`. Deviation from that file [group]: the root is shared by the group, not per person.
  One maintainer per code; `umask 002`, a group-owned directory with the setgid bit, `REGISTRY.md` updated in the same
  change; users never write into another person's build.
- Stage scripts load modules explicitly (no reliance on the login shell): `templates/stage_header.euler.slurm`.
- **Heterogeneous CPUs** [verify with `sinfo -o "%f"`]: Euler mixes CPU generations. A build for AVX-512 (or a conda
  package built for x86-64-v4) raises SIGILL on nodes without it (the pyscf skill's trap). Build for the oldest
  target in use, or pin stages to one CPU type with `--constraint` (stage `sbatch = --constraint=...`), and record
  the target in REGISTRY.md.
- **Internet from compute nodes** goes through the ETH proxy (`module load eth_proxy` [verify]). Install and
  download on the login node; jobs should not need the network.

## Euler pitfalls (add each confirmed one with its date)
- Scratch purge removes inputs of a long campaign that were not touched [verify window]: keep inputs and the ledger in
  group storage, run directories on scratch.
- A job without `-A` lands on the default account, which may not be the share you mean: always `DEFAULT_ASSOC`.
- Memory: Euler may enforce per-core memory (`--mem-per-cpu`) [verify]; auqjob's stage `mem=` sets `--mem` (per node).
  Check one job's `sacct -j <id> -o ReqMem,MaxRSS` in the canary.
- Several people, one share: each person's guard caps only that person. The group cap is the sum of `BASE x PCT` over
  people; agree on it ([group]) instead of relying on fair share alone.

## References and files
- [references/euler_facts.md](references/euler_facts.md): the Euler facts, each with its status; filled from the discovery script.
- [references/group_setup.md](references/group_setup.md): group decisions (paths, caps, maintainers), onboarding a new member.
- [scripts/euler_discover.sh](scripts/euler_discover.sh): read-only fact collection with a draft site.conf.
- [templates/site.conf.euler](templates/site.conf.euler), [templates/guard.conf.euler](templates/guard.conf.euler),
  [templates/stage_header.euler.slurm](templates/stage_header.euler.slurm).

# AUQChem for the group, on ETH Euler

This repository is the group's **Claude Code plugin marketplace**. It provides:
- **`auqchem`**: [AUQChem](https://github.com/fedefirefox/AUQChem) (Agentic Ultrafast Quantum Chemistry, Federico
  Vismarra, SLAC; Apache-2.0). Skills, tested tools and the `auqjob` Slurm job layer for OpenMolcas, SHARC,
  MCTDH-type dynamics, X-ray spectroscopy, Auger, UKRmol+ and PySCF.
- **`auqchem-euler`**: our Euler companion. Its `hpc-euler` skill maps AUQChem's cluster rules (written on SLAC's
  S3DF) onto Euler and puts ETH's rules for AI agents first. It also has a read-only discovery script and site,
  guard and stage templates.

## Before anyone uses it: ETH's rules for AI agents
ETH's HPC documentation ("Using cloud based AI agents on/with Euler") sets limits that apply to every member:
- **Data:** general cloud AI services may only see *public* data. Internal and confidential data (including
  unpublished results) may only go to services on ETH's list of approved external cloud services. Decide per
  project, and record whether the group's Claude service is on that list (`references/group_setup.md`).
- **Credentials:** never let the agent see your ETH password, verification codes or SSH keys. Log in with `ssh -a`.
- **Run the agent on Euler, not with access to it:** you log in, then start Claude in your project directory. For
  long sessions, use tmux inside a batch job started with `euler-tunnel`. Heavy work runs on compute nodes.

## Install (each member, once)
```bash
claude plugin marketplace add hjwoerner/auqchem-group
```
```bash
claude plugin install auqchem@auqchem-group
```
```bash
claude plugin install auqchem-euler@auqchem-group
```
Or let a project do it: copy `project-template/.claude/settings.json` into a group project repo. Claude Code then
offers the marketplace and both plugins to anyone who opens that project.

Get updates with `claude plugin marketplace update auqchem-group`.

## First time on Euler
1. A maintainer runs the read-only discovery script on a login node. It submits nothing:
   ```bash
   bash ~/.claude/plugins/cache/auqchem-group/auqchem-euler/*/skills/hpc-euler/scripts/euler_discover.sh > euler_facts.txt
   ```
   Fill in the `[verify]` lines of `references/euler_facts.md` from its output, and commit.
2. Make the group decisions in `references/group_setup.md`:
   - the share, the shared `site.conf` and software root;
   - the per-person core caps;
   - data classification.
3. A maintainer builds the shared software once (CPython, OpenMolcas at AUQChem's commit with the CRPR variant,
   patched SHARC 4.1) with batch jobs, each ending in a test:
   ```bash
   bash ~/.claude/plugins/cache/auqchem-group/auqchem-euler/*/skills/hpc-euler/jobs/submit_setup.sh
   ```
4. Each person follows "Onboarding a new member" in the same file. Then ask Claude *"set me up for AUQChem on
   Euler"*, and the `hpc-euler` skill walks through it.

## How upgrades reach the group
- `auqchem` comes straight from upstream, [fedefirefox/AUQChem](https://github.com/fedefirefox/AUQChem), pinned to
  one commit (`sha` in `.claude-plugin/marketplace.json`; now AUQChem 1.8.0). The Euler site options
  (`PARTITION_MODE=auto`, `WAIT_OK_EXTRA`, `SQUEUE_ACCOUNT=share`) are upstream since 1.6.0, so the group fork is no
  longer needed.
- A new upstream release reaches the group only when a maintainer moves the pin, after:
  - reading upstream's `docs/RELEASE_x.y.md`;
  - `tests/run_all.sh` and `auqjob selftest` of that commit in an Euler batch job;
  - the canary (`jobs/setup_canary.sh`) released by the guard, gate PASS.
- Members then run `claude plugin marketplace update auqchem-group`. For a long campaign, record the AUQChem version
  (or commit) it started with in the project's METHOD.md.
- Group fixes for AUQChem go upstream as pull requests from a personal fork.

## Status
- Euler facts are tagged `[docs 2026-12-18]` (read in docs.hpc.ethz.ch) or `[verify]` (needs the discovery run:
  longest wall time, MaxArraySize, share limits, quotas, node feature names).

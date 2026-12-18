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
claude plugin marketplace add <org>/auqchem-group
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
3. Each person follows "Onboarding a new member" in the same file. Then ask Claude *"set me up for AUQChem on
   Euler"*, and the `hpc-euler` skill walks through it.

## Status
- **Two small `auqjob` changes** are needed for Euler. They are on branch `euler-site-options` of AUQChem
  (based on v1.5.3; all 96 job-layer tests pass, 9 of them new):
  - `PARTITION_MODE=auto`: Euler picks the partition from the wall time, and the share belongs to the account.
  - `WAIT_OK_EXTRA`: on Euler, `ReqNodeNotAvail` only means "queued", not "blocked".

  Until upstream releases them, point the `auqchem` entry in `.claude-plugin/marketplace.json` at a fork with that
  branch (`"repo": "<org>/AUQChem", "ref": "euler-site-options"`). Then return to an upstream tag. The `hpc-euler`
  skill checks for both options before the first submission.
- **Euler facts** are tagged `[docs 2026-12-18]` (read in docs.hpc.ethz.ch) or `[verify]` (needs the discovery
  run: longest wall time, MaxArraySize, share limits, quotas, node feature names).

# AUQChem for the group, on ETH Euler

This repository is the group's **Claude Code plugin marketplace**. It provides:
- **`auqchem`**: [AUQChem](https://github.com/fedefirefox/AUQChem) (Agentic Ultrafast Quantum Chemistry, Federico
  Vismarra, SLAC; Apache-2.0), pinned to a release. Skills, tested tools and the `auqjob` Slurm job layer for
  OpenMolcas, SHARC, MCTDH-type dynamics, X-ray spectroscopy, Auger, UKRmol+ and PySCF.
- **`auqchem-euler`**: our Euler companion. Its `hpc-euler` skill maps AUQChem's cluster rules (written on SLAC's
  S3DF) onto Euler. It also ships a read-only discovery script and site, guard and stage templates.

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

## Running on Euler: first time
Do steps 1–2 once for the group (a maintainer). Do steps 3–4 once per person.
1. On an Euler login node, run the read-only fact collection. It submits nothing:
   ```bash
   bash ~/.claude/plugins/cache/auqchem-group/auqchem-euler/*/skills/hpc-euler/scripts/euler_discover.sh > euler_facts.txt
   ```
   Copy the results into `plugins/auqchem-euler/skills/hpc-euler/references/euler_facts.md` and commit.
2. Make the group decisions in `references/group_setup.md`:
   - the shared `site.conf`, from `templates/site.conf.euler`;
   - the shared software root;
   - the per-person core caps.
3. Each person: `export AUQ_SITE_CONF=...` in `~/.bashrc`, and a guard config from `templates/guard.conf.euler`.
4. Run `auqjob doctor`, `auqjob selftest`, then one canary job. Ask Claude: *"set me up for AUQChem on Euler"*. The
   `hpc-euler` skill walks through it.

## Status
- `PARTITION_MODE=auto` is a small `auqjob` change for Euler: the partition is chosen from the wall time, and the
  group's share belongs to the account. It is on branch `euler-site-options` of a local AUQChem copy, with
  6 new tests; all 93 job-layer tests pass. Until it is in an upstream release, point the `auqchem` entry in
  `.claude-plugin/marketplace.json` at a fork that carries it: `"repo": "<org>/AUQChem", "ref": "euler-site-options"`.
  Switch back to the upstream tag once it is merged there.
- The Euler facts in `hpc-euler` are marked **[verify]**. They come from general knowledge of Euler, not yet from
  this group's discovery run.

# Group setup for AUQChem on Euler [group decisions]

Record each decision with its date and who made it. Members read this; the agent follows it.

## Decisions
| Item | Decision | Date |
|---|---|---|
| Claude service and ETH approval | Not confirmed as on ETH's list of approved external cloud services: **public data only** until confirmed (unpublished results stay off-limits to Claude) | 2026-12-18 |
| Data classification per project | each project README states public / internal / confidential; default for unlabelled: internal | |
| Production share | `<share_name>` (`es_...`) | |
| Shared site.conf | `/cluster/project/<group>/auqchem/site.conf`; members: `export AUQ_SITE_CONF=...` | |
| Software root `AUQ_SW` | `/cluster/project/<group>/software` (group-owned, setgid, `umask 002`) | |
| Maintainers | OpenMolcas: `<name>`; SHARC: `<name>`; UKRmol+: `<name>`; Python envs: `<name>` | |
| Guard caps | `BASE_<share>` = `<cores>`; per person CAP_PCT `<day>` / NIGHT_PCT `<night>`; the sum over people stays within what the group agreed | |
| Where campaigns live | project, config, ledger: project storage; run dirs: scratch (finalize < 15 days); bulk results: work | |
| AUQChem version | marketplace `ref` = `<tag or commit>` | |

## Onboarding a new member
1. ETH's AI-agent page read (docs.hpc.ethz.ch, "Using cloud based AI agents on/with Euler"); `ForwardAgent no` for Euler.
2. Claude Code installed in their Euler home (user-level install), signed in with the group's Claude plan; any API
   key in a `chmod 600` file in `$HOME`.
3. `claude plugin marketplace add hjwoerner/auqchem-group`, then install `auqchem@auqchem-group` and
   `auqchem-euler@auqchem-group`, or open a group project whose `.claude/settings.json` lists them.
4. `~/.bashrc`: `export AUQ_SITE_CONF=<shared site.conf>`; `~/.slurm/defaults`: `account=<share_name>`.
5. `~/.auqchem/guard/guard.conf` from `templates/guard.conf.euler` with their caps.
6. `bash jobs/submit_setup.sh --only tests` (doctor, selftest, test suite in a compute job); then
   `bash jobs/setup_canary.sh` and the canary steps it prints (SKILL.md).
   The shared software itself is built once per software root by a maintainer: `bash jobs/submit_setup.sh`.

## Updating AUQChem for the group
- The marketplace installs upstream AUQChem (fedefirefox/AUQChem) at one pinned commit (`sha` in the group repo's
  `.claude-plugin/marketplace.json`). Since 1.6.0 upstream carries the Euler site options, so there is no group fork
  [group, 2026-12-19].
- To move the pin (maintainer): read upstream's `docs/RELEASE_x.y.md`; run `tests/run_all.sh` and `auqjob selftest`
  of the new commit in an Euler batch job; run the canary (guard release, gate PASS); then update the `sha`, push,
  and tell the group. Members: `claude plugin marketplace update auqchem-group`.
- A running campaign keeps the version it started with (recorded in the project's METHOD.md).

# Group setup for AUQChem on Euler [group decisions]

Record each decision with its date and who made it. Members read this; the agent follows it.

## Decisions
| Item | Decision | Date |
|---|---|---|
| Shared site.conf | `<group storage>/auqchem/site.conf` (members: `export AUQ_SITE_CONF=...`) | |
| Software root `AUQ_SW` | `<group storage>/software` (group-owned, setgid, `umask 002`) | |
| Maintainers | OpenMolcas: `<name>`; SHARC: `<name>`; UKRmol+: `<name>`; Python envs: `<name>` | |
| Account for production | `<account>` | |
| Guard caps | BASE_ = `<cores>`, CAP_PCT = `<day>`, NIGHT_PCT = `<night>` per person | |
| Where campaigns run | run dirs on scratch, project + ledger on group storage | |
| AUQChem version | marketplace ref `<tag or commit>` | |

## Onboarding a new member
1. Claude Code installed where they will work (Euler login node or laptop); signed in with the group's Claude plan.
2. `claude plugin marketplace add <org>/auqchem-group`, then install `auqchem@auqchem-group` and
   `auqchem-euler@auqchem-group` (or open any group project repo whose `.claude/settings.json` lists them).
3. In `~/.bashrc` on Euler: `export AUQ_SITE_CONF=<group storage>/auqchem/site.conf`.
4. `mkdir -p ~/.auqchem/guard`, copy `templates/guard.conf.euler` there, set their caps from the table above.
5. `$PY $AUQJOB doctor`, `$PY $AUQJOB selftest`, then the canary job (SKILL.md, setup step 4).

## Updating AUQChem for the group
- Upstream releases: read `docs/RELEASE_x.y.md`, move the `ref` in `.claude-plugin/marketplace.json`, run the
  selftest on Euler, commit. Members: `claude plugin marketplace update auqchem-group`.
- A running campaign keeps the version it started with (record it in the project's METHOD.md).

# Euler facts for AUQChem

One line per fact: the value, its source and its status. Fill from `scripts/euler_discover.sh` (run on a login node)
and the ETH HPC documentation; change [verify] to [validated <date>] only with that evidence. The maintainer commits
changes to the group repo; everyone gets them with `claude plugin marketplace update auqchem-group`.

| Fact | Value | Used for | Status |
|---|---|---|---|
| Login host | euler.ethz.ch (ETH network or VPN) | LOGIN_NODES, ssh mode | [verify] |
| Scheduler | Slurm, partition chosen from `--time` | PARTITION_MODE=auto | [verify] |
| Partitions and limits | `<name: limit, ...>` | MAX_TIME_DEFAULT | [verify] |
| Longest standard wall time | `<D-HH:MM:SS>` | MAX_TIME_DEFAULT, cost budgets | [verify] |
| MaxArraySize | `<n>` | MAX_ARRAY_INDEX = n - 1 | [verify] |
| Group account(s) | `<account>` | DEFAULT_ASSOC, guard ASSOCS | [verify] |
| GrpTRES cpu on the account | `<none or n>` | guard BASE_ (required if none) | [verify] |
| Preemption of shareholder jobs | `<off/...>` | PREEMPT_MODE_ | [verify] |
| Memory request style | `--mem-per-cpu` enforced? | stage headers, `mem=` | [verify] |
| Node-local scratch | `$TMPDIR`, request with `--tmp` | OpenMolcas WorkDir | [verify] |
| CPU types / features | `<sinfo -o %f>` | build target, `--constraint` | [verify] |
| AVX-512 on all nodes | `<yes/no>` | conda builds, SIGILL trap | [verify] |
| $HOME quota | `<size, files>` | what may live in home | [verify] |
| Scratch path, size, purge | `/cluster/scratch/$USER`, `<size>`, `<purge window>` | run directories, finalize dates | [verify] |
| Group storage | `<path>` (project / work), quota | AUQ_SW, archives | [verify] |
| Module stack | `stack/<version>`; openmolcas module `<yes/no, version>` | stage headers, builds | [verify] |
| Compute-node internet | via `eth_proxy` module | installs only on login node | [verify] |
| Login-node usage rules | `<limits>` | where Claude Code and the guard may run | [verify] |

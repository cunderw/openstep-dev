# CLAUDE.md: rules for work in openstep-dev

This repository holds the tools for an OPENSTEP 4.2 (Intel) VM on patched QEMU, and a port of Claude Code 2.1.112 to it.
The parts are git submodules. This file holds rules and traps. The details are in the part READMEs:

- `openstep-qemu-env/README.md`: start, stop, guest control, build VMs, display and pointer.
- `openstep-xtools/README.md`: cross toolchain.
- `openstep-claude/README.md`: nxnode runtime, Node shim, `rg.js`, build and install.
- `openstep-dotfiles/README.md`: bash setup and the cron job runner.
- `openstep-clipsync/README.md`: shared clipboard.
- `openstep-nexterm/README.md`: NeXTerm.app terminal emulator, build and install.
- `openstep-pkg/`: package recipes (bash, openssh, and others). The guest copy is `/usr/local/openstep-pkg`.

Commands below that start with `./guest` or `vm/` run in `openstep-qemu-env/`.

## How to work

- Delegate execution to subagents. Run independent work in parallel. The lead session plans, briefs and coordinates.
- Ask the user one question per message.
- Write docs, READMEs and reports in ASD-STE100 Simplified Technical English: short active sentences, one topic each.
- The user's VM (`openstep-qemu-env/openstep42.img`) is for use and testing. Do builds in build VMs (see `openstep-qemu-env/README.md`, "Build VMs").
- Never restart the user's VM while a job runs in it. A reboot killed the openssh build once.
- Do system work through `./guest`, not through GUI driving.

## Guest control (`./guest`)

- `./guest 'cmd'` runs `/bin/sh -c cmd` as root. Output is at most 16 KiB.
- Its exit code is unreliable. Check the output instead.
- Execution timeout: `GUEST_TIMEOUT` (default 300 s), at most 3600 s.
- When the call ends, the agent kills background children. `nohup` and `&` do not survive.
- The agent socket (`qga.sock`) takes ONE client at a time. Other agents may hold it.
  On `ConnectionRefused` or "synchronization failed", wait 15 s and retry. Keep calls short.
  Never leave a client running in the background.
- `./guest put LOCAL /GUEST` and `./guest get /GUEST LOCAL` copy files.
- `./guest shell` opens an interactive csh over the PTY channel (`pty.sock`). `openstep-qemu-env/tools/ptyrun.py` drives it from scripts.
- `./guest halt` and `./guest reboot` stop the guest. Never run `/usr/etc/halt` or `/usr/etc/reboot` through the agent; they hang the console.

### Long jobs (cron runner)

- For jobs longer than the agent timeout, write a script to `/usr/local/var/pkg/job.sh`.
- Cron runs `/usr/local/var/pkg/runonce.sh` each minute (a line in `/usr/lib/crontab`). It runs the job once.
- While a job runs, `job.sh.running` and `job.lock` exist. Send output to a log in `/usr/local/var/pkg/`.
- After a reboot, a stale `job.lock` blocks cron. Remove it, and rename `job.sh.running` back to `job.sh` to rerun the job.
- Never touch another session's `job*` files or kill its build processes.

## Guest shell traps

- No `grep -q`, `cut` or `printf`. Use `egrep` and `echo`.
- `grep` has no `\|` alternation. It silently matches nothing. Use `egrep 'a|b'`.
- In the reference image, the user `me` and root have empty passwords. sshd rejects empty passwords, so SSH uses key login.
  QEMU forwards the telnet and ssh ports only on 127.0.0.1. Set passwords before you expose them.
- Users and groups live in NetInfo (`nidump passwd .`, `niutil`), not in `/etc/passwd`.
- The login shell of `me` is `/usr/local/bin/bash`. `/me/.profile` sets a PATH without `/usr/local/bin`;
  `/me/.bashrc` adds it. Do not change `.profile`.
- OPENSTEP Terminal.app has no UTF-8 and no ANSI colour. Use StepTTY, or telnet (port 2323) or ssh (port 2223) from a Mac terminal.

## Mac shell traps

- zsh has `noclobber`. Use `>|` to overwrite a file.
- A shell alias can hide `cc`. Use `clang` or `/usr/bin/cc`.
- Chained `sleep` commands are blocked. Use a polling loop (`perl -e 'select(undef,undef,undef,15)'`) or a background task.

## VM facts

- QEMU uses TCG only, with `-cpu pentium`. Apple Silicon has no faster x86 system emulation.
  `pentium3` gives no speed-up, and the old assembler rejects `cmov`.
- OPENSTEP uses at most 512 MB RAM. 768 MB and 1024 MB still show 512 MB.
- Stock QEMU hangs on EIDE. Use `run-patched.sh` (ostrich/openstep-qemu).
- Never capture the mouse (Ctrl+Option+G), and never add PS2Mouse next to VMTablet.
- Make disk backups only with the VM stopped (for example APFS clones with `cp -c`).

## Toolchain and runtime traps (details: openstep-xtools and openstep-claude READMEs)

- Guest cc is gcc 2.7.2.1 (C89). Build C99 code on the Mac with `openstep-xtools/bin/nxcc`, then assemble and link in the guest with `nxbuild`.
- `nxfix.py` fixes assembler differences. Each one gave a wrong program, not an error: zero-byte code padding,
  early `X = A-B` resolution, `fildll`/`fistpll`, PIC stubs, `___divdi3`, long lines.
- Compile `nxcompat.c` with `-fno-builtin`.
- Compile musl with `-ffp-eval-method=source`. The guest FPU runs at 53-bit precision.
- OPENSTEP has no `/dev/random`. nxnode seeds from timing jitter and `$HOME/.nxnode-seed`.
- After a rebuild, copy `nxnode` and `claude.qbc` to `/usr/local/lib/claude/` again. Back up the old files first.
- `http.request` is not supported. cli.js uses fetch.
- `/usr/local/bin/sha256sum` is an nxnode script. openstep-pkg needs it.

## Licensing and sharing

- Never commit `cli.js` or anything built from it (`claude.mjs`, `*.qbc`). It is © Anthropic. The build fetches it from npm.
- Never commit OPENSTEP disk images, ISOs, floppy images, ROM files, or NeXT headers (`openstep-xtools/sysroot`).
- Never commit third-party packages (StepTTY, driver packages, openstep-qemu binaries). Link to their sources.
- Do not commit `openstep-claude/trace/`, `openstep-claude/work/` or `openstep-qemu-env/shots/`. They can hold tokens or OAuth URLs.
- Public repos are under github.com/cunderw: this repository, its parts, and the forks `openstep-pkg` and `quickjs` (branch `openstep`).
- Every custom tool, script or program we build goes into a GitHub repo. Work is not done until it is in one.
  Map: runtime, shim, `rg`, `which`, launcher -> `openstep-claude`; toolchain and cross-build -> `openstep-xtools`;
  VM scripts (`run-patched.sh`, `guest`, `vm/`) -> `openstep-qemu-env`; guest dotfiles and job runner -> `openstep-dotfiles`;
  clipboard sync -> `openstep-clipsync`; terminal app -> `openstep-nexterm`; package recipe fixes -> the `openstep-pkg` fork.
  A new tool that fits none of these gets its own `openstep-<name>` repo.

## Security

- Never copy the Mac's Claude token into the guest. A shared refresh token can log the Mac out.
- Never print credential files, and never use a mask regex to "redact" them.
- The user runs commands that print tokens in their own terminal, not through `!`. A `!` command writes the command and its output into the transcript.
- Give the guest only public keys (for example `~/.ssh/id_rsa.pub`). Never read or copy a private key.

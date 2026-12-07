# openstep-dev

A development environment for OPENSTEP 4.2 (Intel) in QEMU on a Mac.
It runs Claude Code 2.1.112 inside the guest.
This repository collects the parts as git submodules.

## Clone

```sh
git clone --recursive https://github.com/cunderw/openstep-dev
cd openstep-dev
./bootstrap.sh
```

## Parts

| Path | Function |
|---|---|
| [openstep-qemu-env](https://github.com/cunderw/openstep-qemu-env) | Starts the VM on patched QEMU. `guest` runs commands in the guest and copies files. `vm/` makes build VMs. |
| [openstep-xtools](https://github.com/cunderw/openstep-xtools) | Cross toolchain. clang on the Mac compiles C99 code; the guest assembler and linker make the program. |
| [openstep-claude](https://github.com/cunderw/openstep-claude) | QuickJS host (`nxnode`), Node compatibility layer, `rg.js` and the launcher for Claude Code in the guest. |
| [openstep-dotfiles](https://github.com/cunderw/openstep-dotfiles) | bash setup and a cron job runner for long guest jobs. |
| [openstep-clipsync](https://github.com/cunderw/openstep-clipsync) | Shared clipboard between the Mac and the guest. |
| [openstep-nexterm](https://github.com/cunderw/openstep-nexterm) | NeXTerm.app, an xterm-256color terminal emulator for the guest: themes, tabs, split panes, scrollback with Find and profiles. |
| [openstep-pkg](https://github.com/cunderw/openstep-pkg) | Package recipes (bash, OpenSSH and others) to build in the guest. Fork of [turbolent/openstep-pkg](https://github.com/turbolent/openstep-pkg). |

The parts are siblings in this repository. Their scripts find each other through `../<part>`.
For example, openstep-xtools uses `../openstep-qemu-env/guest`.

## What you supply

This repository and its parts contain no OPENSTEP software and no Claude Code.

| Item | Source |
|---|---|
| OPENSTEP 4.2 installation media or an installed disk image, and a licence | Your own copy. |
| Patched QEMU | [ostrich/openstep-qemu](https://github.com/ostrich/openstep-qemu) release. Unpack it into `openstep-qemu-env/openstep-qemu/`. |
| Guest drivers | [ostrich/openstep-drivers](https://github.com/ostrich/openstep-drivers) release 2026.10.30. |
| OPENSTEP headers for the cross toolchain | `openstep-xtools/fetch-sysroot.sh` copies them from your own guest. |
| Claude Code `cli.js` 2.1.112 | `openstep-claude/fetch-cli.sh` downloads it from npm. `cli.js` is © Anthropic PBC. These repositories do not redistribute it. |

## Requirements on the Mac

- QEMU: the patched release above. Stock QEMU hangs on the EIDE "interrupt timeout".
- Xcode command line tools: `clang`, `swiftc`, `git`, `make`, `perl`, `python3`.
- Node.js and npm.
- `curl`.

`bootstrap.sh` checks these programs.

## Provision a guest (one command)

`provision` turns a fresh guest into the reference setup: packages, shell setup, SSH, clipboard sync and Claude Code.

### Prerequisites

1. Install OPENSTEP 4.2 from your own media. Follow `openstep-qemu-env/docs/INSTALL.md` to the end.
   The guest must have Developer Tools, the virtio guest agent and the network.
2. Run `./bootstrap.sh` on the Mac. It checks the Mac programs.
3. Start the guest. `openstep-qemu-env/guest 'date'` must give an answer.
4. Have an SSH key pair on the Mac (for example `~/.ssh/id_rsa.pub`). `provision` copies only the public key.
5. Get the package tarballs (see "Packages" below).

### The command

```sh
./provision --release TAG               # packages from a GitHub release of this repository
./provision --packages DIR              # packages from a local directory
```

Other options:

| Option | Function |
|---|---|
| `--guest PATH` | The guest control script. Default: `openstep-qemu-env/guest`. |
| `--vm NAME` | Use the build VM `NAME` of that guest script. |
| `--user NAME` | The desktop user. Default: `me`. |
| `--pubkey FILE` | The public key for SSH login. Default: `~/.ssh/id_ed25519.pub`, `id_ecdsa.pub` or `id_rsa.pub`. |
| `--only S1,S2`, `--skip S1,S2` | Run only these steps, or skip them. |
| `--force S1,S2` | Run these steps also when they look done (`claude`, `clipsync`, `pkgtree`, `netsurf`). |
| `--with-dev` | Also run the optional step `dev`: GCC 4.2, cctools 806 and GNU make 3.81. |
| `--with-netsurf` | Also run the optional step `netsurf`: the NetSurf web browser in `/LocalApps`. |
| `--clipsync-live` | In a build VM, use the real clipsync token (see the `clipsync` step). |
| `--list` | List the steps. |

A full run took about 15 minutes in a build VM. The `claude` step is the longest.
Each step checks the guest first. It does nothing when its work is already done. You can run `provision` again at any time.

### Steps

| Step | Function |
|---|---|
| `check` | Checks that the guest agent answers. Sets the guest clock from the Mac. Checks the user, `/bin/cc` and the free disk space (300 MB). |
| `packages` | Checks `SHA256SUMS`. Installs each package that is missing or has a different version. It installs `tar` first. It removes the files of an old version first. It runs a `post-install` script if the package has one. |
| `dev` (optional) | Installs the tarballs of `gcc42`, `cctools` and `make`. They are in `SHA256SUMS`, but not in `PACKAGES`. It needs the `tar` package, because some GCC paths are longer than the stock tar allows. |
| `pkgtree` | Copies the openstep-pkg recipes (the submodule commit) to `/usr/local/openstep-pkg`. |
| `dotfiles` | Runs openstep-dotfiles `install.sh` as root for the user: `.bashrc`, `.bash_profile`, `.inputrc`, the cron job runner, the termcap entries and bash-completion. Adds `/usr/local/bin/bash` to `/etc/shells` and makes it the login shell of the user. |
| `tools` | Installs `uname` and `neofetch` from openstep-dotfiles in `/usr/local/bin`. |
| `sshd` | Runs openstep-dotfiles `sshd/setup.sh` with your public key. Starts sshd. |
| `clipsync` | Builds `clipsyncd` on the Mac if necessary. Runs openstep-clipsync `install-guest.sh install`. |
| `claude` | Gets `cli.js` from npm, the dependencies and the guest headers. Bundles `claude.mjs` on the Mac. Builds `nxnode` (compile on the Mac, link in the guest). Compiles `claude.qbc` in the guest. Installs the runtime in `/usr/local/lib/claude`, the launcher `/usr/local/bin/claude`, `rg`, `which` and `sha256sum`. Puts a random seed in `~/.nxnode-seed`. Backs up an old `nxnode` and `claude.qbc`. |
| `netsurf` (optional) | Runs openstep-dotfiles `apps/install-netsurf.sh`. It downloads turbolent's NetSurf build, checks a pinned SHA-256 value and installs `/LocalApps/NetSurf.app`. |
| `modes` | Root has umask 077. Sets mode 755 on `/usr/local/var` and the package database, makes installed package files world-readable, and sets the home directory to 755 (sshd needs it). It does not change `/usr/local/etc`, because it holds the SSH host keys and tokens. |
| `selfcheck` | Prints PASS or FAIL for each item: bash, colour `ls`, the sshd process, an SSH login from the Mac, `claude --version` as the user, `uname -a`, `neofetch`, clipsync and the modes. With `--with-dev` it also checks `gcc-4.2`, and with `--with-netsurf` NetSurf. The exit code is 1 if one item fails. |

`provision` never copies a private key or a Claude login into the guest. It never runs `claude` as root.
After `provision`, log in to Claude Code in the guest as the user: `ssh -p 2223 me@127.0.0.1`, then `claude`.

In a build VM (`--vm`), the `clipsync` step uses a throwaway token. `clipsyncd` on the Mac keeps one guest connection.
A build VM with the real token takes the connection from your main VM. With the throwaway token, `clipsyncd` refuses the build VM.

### Packages

The packages are binary tarballs of [openstep-pkg](https://github.com/cunderw/openstep-pkg) packages, built in an OPENSTEP 4.2 guest.
Each tarball holds the files that `pkg install` recorded in `/usr/local/var/pkg/db/installed/NAME/manifest`, and that database entry.

- **From a release:** `./provision --release TAG` downloads `PACKAGES`, `SHA256SUMS` and the tarballs from
  `https://github.com/cunderw/openstep-dev/releases/download/TAG/` into `.cache/release-TAG/`.
  Set `OPENSTEP_RELEASE_URL` for a different download location.
- **From a local directory:** `./provision --packages DIR`. The directory needs `PACKAGES`, `SHA256SUMS` and the tarballs.
- **Make the tarballs yourself:** build the packages with openstep-pkg in a guest. Then run, on the Mac:
  ```sh
  tools/pack-packages.sh --guest openstep-qemu-env/guest -o /path/outside/the/repo
  ```
  The script changes nothing in the guest. It writes `NAME-VERSION-openstep42-i386.tar.gz`, `PACKAGES` and `SHA256SUMS`.
  It stops when a path is under `/me` or `/usr/local/lib/claude`, or looks like a credential.
  It packs a file that changed after its install (for example `sshd_config`) from its `FILE.orig-*` copy, and stops if there is none.
  It leaves out `info/dir`. Several packages install this index file.

- **Optional tarballs:** `gcc42`, `cctools` and `make` are in the same directory or release, and in `SHA256SUMS`, but not in `PACKAGES`.
  `--with-dev` installs them. `pack-packages.sh` adds only its own tarballs to `PACKAGES`.

Do not commit tarballs to this repository. They go into a GitHub release.

### End-to-end test

Do this test in a build VM, not in your main VM.

1. Make a read-only base image from a stopped disk that has completed INSTALL.md and has no other changes.
   Use an APFS clone: `cp -c openstep42.img base.img && chmod a-w base.img`.
2. Create and start a build VM on it: `OPENSTEP_BASE=$PWD/base.img vm/new e2e && vm/start e2e && vm/wait e2e` (in `openstep-qemu-env`).
3. Clone this repository fresh, with `--recursive`, and run `./bootstrap.sh`.
4. Run `./provision --vm e2e --release TAG` (or `--packages DIR`) from the fresh clone.
5. The self-check must show PASS for every item.
6. Also check by hand: `ssh -p PORT me@127.0.0.1` (PORT is 2200 + 10 × the VM index), `ls` shows colours, `claude` opens the REPL.
   Do not log in to Claude in a test VM with your own account.
7. Run `provision` again. Each step must report that its work is done, and the self-check must pass again.
8. Stop the VM: `vm/stop e2e`.

## Setup order (by hand)

`provision` does steps 2 to 5 for you.

1. **openstep-qemu-env and the VM.** Supply the disk image, QEMU and the drivers. Start the VM with
   `openstep-qemu-env/run-patched.sh`. Install the drivers and the guest agent. See the openstep-qemu-env README.
2. **openstep-xtools.** `./bootstrap.sh` runs `fetch-musl.sh`. With the VM running, run `openstep-xtools/fetch-sysroot.sh`.
3. **openstep-claude.** `./bootstrap.sh` runs `fetch-cli.sh`, `fetch-deps.sh` and `npm ci`.
   Then build and install as the openstep-claude README tells you.
4. **openstep-dotfiles.** Copy it into the guest and run `install.sh` there.
5. **openstep-clipsync.** Build `clipsyncd` (`cd openstep-clipsync/mac && swiftc -O -o clipsyncd clipsyncd.swift -liconv`).
   Then run `openstep-clipsync/install-guest.sh install`. `run-patched.sh` starts `clipsyncd` from then on.

## bootstrap.sh

`bootstrap.sh` does these steps:

1. It checks the programs in "Requirements on the Mac". It reports a missing patched QEMU as a warning.
2. It gets the submodules if they are missing (`git submodule update --init --recursive`).
3. It runs `openstep-xtools/fetch-musl.sh`.
4. It runs `openstep-claude/fetch-cli.sh`, `openstep-claude/fetch-deps.sh` and `npm ci` in openstep-claude.

It does not download OPENSTEP media, QEMU or drivers. It does not touch the guest.

## Submodules (planned)

These are the planned entries of `.gitmodules`:

| Path | URL |
|---|---|
| `openstep-qemu-env` | `https://github.com/cunderw/openstep-qemu-env.git` |
| `openstep-xtools` | `https://github.com/cunderw/openstep-xtools.git` |
| `openstep-claude` | `https://github.com/cunderw/openstep-claude.git` |
| `openstep-clipsync` | `https://github.com/cunderw/openstep-clipsync.git` |
| `openstep-dotfiles` | `https://github.com/cunderw/openstep-dotfiles.git` |
| `openstep-pkg` | `https://github.com/cunderw/openstep-pkg.git` |
| `openstep-nexterm` | `https://github.com/cunderw/openstep-nexterm.git` |

openstep-claude has its own submodule, `quickjs-ng` (`https://github.com/cunderw/quickjs`, branch `openstep`).
`git clone --recursive` gets it too.

## Work with Claude Code

`CLAUDE.md` holds the rules and traps for work in this environment. Claude Code reads it.

## Licence

MIT for this repository. See `LICENSE`. Each part has its own licence file.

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

## Setup order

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

openstep-claude has its own submodule, `quickjs-ng` (`https://github.com/cunderw/quickjs`, branch `openstep`).
`git clone --recursive` gets it too.

## Work with Claude Code

`CLAUDE.md` holds the rules and traps for work in this environment. Claude Code reads it.

## Licence

MIT for this repository. See `LICENSE`. Each part has its own licence file.

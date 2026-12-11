# Third-party software

Boot Bridge uses the software below, but this git repository does not contain or redistribute it. The scripts
download it, build it or unpack it on your own machine.

| Software | Author | Licence | How Boot Bridge uses it |
|---|---|---|---|
| [rEFInd](https://www.rodsbooks.com/refind/) | Roderick W. Smith | GPL-3.0 | The boot manager on the boot module. Unpacked from Debian's `refind` package, not installed. rEFInd's own icons ship with rEFInd. |
| [EDK2](https://github.com/tianocore/edk2) | TianoCore project | BSD-2-Clause-Patent | The UEFI drivers `AtaAtapiPassThruDxe` and `AtaBusDxe`, built from Debian's `edk2` source package by `scripts/build/edk2-build.sh`. |
| [GRUB](https://www.gnu.org/software/grub/) | GNU Project | GPL-3.0-or-later | The OS boot loader on the SATA disk's EFI partition. rEFInd starts it. Installed by the OS, not by Boot Bridge. |
| [Debian](https://www.debian.org/) | Debian Project | Various free licences | The OS, and the source of the packages above. Also the build container (`debian:trixie`). |
| [OpenMediaVault](https://www.openmediavault.org/) | OpenMediaVault project | GPL-3.0 | The NAS OS in the TS-877 case study. |

## Code in this repository that comes from or goes to upstream

- `scripts/build/StallTimerLib/` is a small EDK2 library written for this project. It uses EDK2's licence,
  BSD-2-Clause-Patent (see its own `LICENSE`), so that it can go upstream to EDK2. It is copied into the EDK2
  source tree at build time.
- Everything else in this repository is GPL-3.0-or-later (see `LICENSE`). This includes the Boot Bridge rEFInd
  theme artwork in `config/theme/bootbridge/` and `docs/assets/`.

## Built files and images are not in git

The boot module image (`*.img`), the built drivers (`*.efi`) and downloaded packages (`*.deb`) are not in git
(see `.gitignore`). You build them yourself from the scripts.

If you distribute a built image or built `.efi` files to other people, you distribute rEFInd and EDK2 binaries.
You must then meet their licence terms. For rEFInd (GPL-3.0) this means that you must also give the
corresponding source code, or a written offer for it, and keep its licence and copyright notices. For EDK2
(BSD-2-Clause-Patent) you must keep its copyright notice and disclaimer.

## Trademarks

QNAP, QTS and TS-877 are trademarks of QNAP Systems, Inc. This project is not affiliated with or endorsed by
QNAP.

OpenMediaVault and Debian are trademarks of their owners. Other names in this repository can also be
trademarks of their owners. This project uses them only to identify the products.

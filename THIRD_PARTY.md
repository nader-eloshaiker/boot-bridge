# Third-party software

Boot Bridge uses the software in the table below. The git repository does not contain this software. The build
script downloads it, builds it or unpacks it. The release image (`bootbridge.img`) contains rEFInd and the two
EDK2 drivers.

| Software | Author | Licence | How Boot Bridge uses it |
|---|---|---|---|
| [rEFInd](https://www.rodsbooks.com/refind/) | Roderick W. Smith | GPL-3.0 | The boot menu on the boot device, with its icons. The build unpacks it from the `refind` package of Debian. It does not install the package. |
| [EDK2](https://github.com/tianocore/edk2) | TianoCore project | BSD-2-Clause-Patent | The UEFI drivers `AtaAtapiPassThruDxe` and `AtaBusDxe`. `scripts/build/edk2-build.sh` builds them from the `edk2` source package of Debian. |
| [GRUB](https://www.gnu.org/software/grub/) | GNU Project | GPL-3.0-or-later | The boot loader in the EFI partition of the SATA disk. rEFInd starts it. The operating system installs it, not Boot Bridge. |
| [Debian](https://www.debian.org/) | Debian Project | Different free licences | The source of the packages above, and the build container (`debian:trixie`). |
| [OpenMediaVault](https://www.openmediavault.org/) | OpenMediaVault project | GPL-3.0 | The NAS system in the TS-877 case study. |

## Code in this repository that comes from upstream or goes to upstream

- `scripts/build/StallTimerLib/` is a small EDK2 library for this project. It uses the EDK2 licence,
  BSD-2-Clause-Patent (see its own `LICENSE`), so that it can go into EDK2. The build copies it into the EDK2
  source tree.
- All other files in this repository are GPL-3.0-or-later (see `LICENSE`). This includes the artwork of the Boot
  Bridge theme in `config/theme/bootbridge/` and `docs/assets/`.

## Built files and images

The built files are not in git (see `.gitignore`): the image (`*.img`), the drivers (`*.efi`) and the downloaded
packages (`*.deb`).

The release image contains rEFInd and EDK2 binaries. It meets their licences as follows:

- `EFI/BOOT/licences/` on the image holds the licence texts of Boot Bridge, rEFInd and EDK2.
- `EFI/BOOT/IMAGE-INFO.txt` on the image gives the versions, the source locations and a checksum for each file.
- The source of rEFInd is in the `refind` source package of Debian and on the rEFInd project page. The source of
  the drivers is the `edk2` source package of Debian, plus `scripts/build/` in this repository.

If you give a built image or built `.efi` files to other people, you also give rEFInd and EDK2 binaries. You must
then obey their licences:

- rEFInd (GPL-3.0): give the source code, or a written offer for it, and keep the licence and copyright notices.
- EDK2 (BSD-2-Clause-Patent): keep the copyright notice and the disclaimer.

## Trademarks

QNAP, QTS and TS-877 are trademarks of QNAP Systems, Inc. Boot Bridge is not related to QNAP, and QNAP does not
support it.

OpenMediaVault and Debian are trademarks of their owners. Other names in this repository can also be trademarks
of their owners. Boot Bridge uses these names only to identify the products.

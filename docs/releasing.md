# Make a release

This page is for maintainers. It tells how to build, check and publish a release of `bootbridge.img`.

> **Caution:** A release goes to people who write it to their NAS. Do not publish an image that has not
> started on real hardware. If the image has not started on a NAS, publish it as a pre-release, and say so in
> the release notes.

## Versions

Boot Bridge uses [Semantic Versioning](https://semver.org/spec/v2.0.0.html). The tag has the form `vMAJOR.MINOR.PATCH`,
for example `v0.1.0`.

- Increase MAJOR when a user must change something by hand (for example `local.conf`) after the update.
- Increase MINOR for a new function (for example a new driver or a new badge).
- Increase PATCH for a fix.

## Before you build

1. Make sure that `main` has all the changes for the release, and that the working tree is clean.
2. Run the privacy check from the repository root. It must print nothing, except the `FILE_GUID` line of
   `StallTimerLib.inf`:

   ```sh
   grep -rnE --exclude-dir=out "[0-9A-F]{12,}|[0-9a-f]{8}-[0-9a-f]{4}-|192\.168" docs scripts config *.md .github
   ```

3. In `CHANGELOG.md`, change `## [Unreleased]` to `## [X.Y.Z] - YYYY-MM-DD`. Add a new empty
   `## [Unreleased]` section above it.
4. In `docs/models.md`, update the list of tested models.

## Build

1. Delete the old output, so that the drivers are built again from the source:

   ```sh
   rm -rf scripts/build/out
   ```

2. Build the image:

   ```sh
   scripts/build/make-image.sh
   ```

3. Compare the driver checksums in `scripts/build/out/IMAGE-INFO.txt` with the last release. If they are
   different, find out why before you continue. A new `edk2` package of Debian can be the cause.
4. Read the rEFInd version in `IMAGE-INFO.txt`. If it is different from the last release, write this in the
   release notes.

The checksum of the full image changes at each build, because the file system gets a new volume ID and new file
times. The checksums of the files in `IMAGE-INFO.txt` do not change when the sources are the same.

## Test

1. Run the virtual machine test, and look at the screenshots (see [vm-test.md](vm-test.md)):

   ```sh
   scripts/build/test-image-qemu.sh
   ```

2. Write the image to a USB stick, and start a NAS from it. Make sure that the menu shows the systems on the
   SATA disks, and that the normal system starts.
3. Write down the model, the BIOS version and the result. Put them in the release notes.

## Get the rEFInd source

The image contains rEFInd (GPL-3.0). Each release must give its source. Download the source package of the
rEFInd version in `IMAGE-INFO.txt` (here `0.14.2-2.1`):

```sh
mkdir -p scripts/build/out/refind-source
docker run --rm -v "$PWD/scripts/build/out/refind-source":/out debian:trixie bash -euo pipefail -c '
  sed -i "s/^Types: deb$/Types: deb deb-src/" /etc/apt/sources.list.d/debian.sources
  apt-get update -qq && cd /out && apt-get source -qq --download-only refind=0.14.2-2.1'
```

You get three files: `refind_*.dsc`, `refind_*.orig.tar.gz` and `refind_*.debian.tar.xz`.

## Publish

1. Make a tag, and push it:

   ```sh
   git tag -a vX.Y.Z -m "Boot Bridge X.Y.Z"
   git push origin vX.Y.Z
   ```

2. Write the release notes in a file, for example `scripts/build/out/notes.md`. Use the template below.
3. Make the release with the GitHub CLI. Add `--prerelease` if the image has not started on a NAS.

   ```sh
   cd scripts/build/out
   gh release create vX.Y.Z --title "Boot Bridge X.Y.Z" --notes-file notes.md \
       bootbridge.img bootbridge.img.sha256 IMAGE-INFO.txt refind-source/*
   ```

4. Download `bootbridge.img` from the release page, and check it:

   ```sh
   sha256sum -c bootbridge.img.sha256
   ```

5. The first time that the repository is public: in `docs/index.html`, put the repository URL into the two
   links marked `data-repo`.

## Template for the release notes

```markdown
## Boot Bridge X.Y.Z

> **Warning:** Boot Bridge is tested on <MODELS> only. Other x86 QNAP models will probably work the same way,
> but nobody has tested them. There is no warranty. A mistake can make your NAS unable to start, and you can
> lose data. Read docs/install.md before you start.

Write bootbridge.img to a USB stick, and start the NAS from it. Check the download first:
`sha256sum -c bootbridge.img.sha256`.

### Changes
<from CHANGELOG.md>

### Tested on
- <model>, BIOS <version>, <OS>: <result>
- Virtual machine (QEMU, OVMF): <result>

### Contents
- rEFInd <version> (GPL-3.0). The source is attached (refind_*.dsc, .orig.tar.gz, .debian.tar.xz).
- EDK2 AtaAtapiPassThruDxe and AtaBusDxe from Debian edk2 <version> (BSD-2-Clause-Patent), with StallTimerLib.
- The Boot Bridge theme and configuration (GPL-3.0-or-later).
- IMAGE-INFO.txt lists each file with its checksum.

QNAP and QTS are trademarks of QNAP Systems, Inc. Boot Bridge is not related to QNAP, and QNAP does not
support it.
```

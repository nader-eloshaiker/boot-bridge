## What this changes

<!-- One or two sentences. Link the issue, if there is one. -->

## Tested on

<!-- QNAP model, firmware version and OS. Or write "not tested on hardware". -->

## Checklist

- [ ] This pull request makes one change.
- [ ] I ran this from the repository root, and it printed nothing:
      `grep -rnE --exclude-dir=out "[0-9A-F]{12,}|[0-9a-f]{8}-[0-9a-f]{4}-|192\.168" docs scripts config *.md .github`
- [ ] The change has no serial numbers, UUIDs, MBR signatures, IP addresses, host names, user names or home
      paths. It uses `<PLACEHOLDER>` values in their place.
- [ ] I ran `shellcheck` on each script that I added or changed.
- [ ] Scripts find disks by serial number, label or UUID, never by `sdX`.
- [ ] Scripts back up what they change before they write.
- [ ] I updated the documents and `CHANGELOG.md` (under "Unreleased"), if necessary. The documents use
      ASD Simplified Technical English (see `CONTRIBUTING.md`).
- [ ] I agree that my contribution is licensed under GPL-3.0-or-later
      (or BSD-2-Clause-Patent for `scripts/build/StallTimerLib/`).

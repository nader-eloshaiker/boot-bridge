# Contributing to Boot Bridge

Thank you for your help. Boot Bridge is tested on one QNAP model only, a TS-877. So the most useful help is
a test on a different model.

## Send a test report from your QNAP model

This is the most valuable contribution.

1. Read the `README.md`, and make an image of your boot module before you change it.
2. Do the test in "How to tell whether your firmware has the problem" in the `README.md`.
3. Open a new issue on the project's GitHub page, and select the **Model report** form.
4. Fill in the fields. Paste the output of `lspci -nn` and the rEFInd log if you can.

A report is also useful when the method fails. Tell us what you saw.

## Report a bug

1. Make sure that the problem occurs with the latest `main`.
2. Open a new issue, and select the **Bug report** form.
3. Tell us the model, the step or script, what you expected, and what occurred.

Do not report security problems in a public issue. See `SECURITY.md`.

## Keep private values out

Everything in this repository is public. Before you paste output or send a change, remove:

- disk serial numbers
- UUIDs and PARTUUIDs
- MBR disk signatures
- IP addresses and MAC addresses
- host names and domain names
- user names and home paths

Use `<PLACEHOLDER>` values instead, for example `<ROOT_UUID>` or `<NAS_IP>`. Before you send a pull request,
run this from the repository root. It must print nothing:

```sh
grep -rnE "[0-9A-F]{12,}|[0-9a-f]{8}-[0-9a-f]{4}-|192\.168" docs scripts config README.md
```

## Scripts

- Use bash. Start each script with `#!/bin/bash` and `set -euo pipefail`.
- Find disks by serial number, label or UUID. Never use a fixed `sdX` name. Device names change between boots.
- Check the target disk before the script writes to it. Stop if the check fails.
- Back up a file or a partition before the script changes it.
- Put the values for one machine in variables at the top, as `<PLACEHOLDER>` values.
- Run `shellcheck` on each script that you add or change. Fix the warnings, or explain why you keep one.
- Use 4 spaces for indentation (see `.editorconfig`).

## Documents

- Write in plain English. Use short sentences and the active voice.
- Write one step per sentence. Use numbered lists for steps.
- Put a warning before the step that it applies to.
- Keep the `README.md` about QNAP in general. Put notes about one model in `docs/<model>/`.

## Pull requests

1. Make one change per pull request.
2. Fill in the checklist in the pull request template.
3. Tell us which model you tested on, or that you did not test on hardware.

You do not need to sign off your commits.

## Licence of contributions

When you send a contribution, you agree that it is licensed under the GPL-3.0-or-later, the licence of this
project (see `LICENSE`).

The exception is `scripts/build/StallTimerLib/`. Contributions there are licensed under BSD-2-Clause-Patent,
the licence of EDK2, so that the code can go upstream.

## Code of conduct

This project follows the [Contributor Covenant](CODE_OF_CONDUCT.md). Be kind and respectful.

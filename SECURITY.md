# Security policy

## Supported versions

Only the latest `main` is supported. There are no releases yet. Fixes go to `main`.

## Scope

Boot Bridge is a set of scripts and a configuration. The scripts run as root. They write to disks, to the QNAP
boot module and to the firmware boot entries (with `efibootmgr`). A bug in them can make a NAS unbootable or
destroy data.

Examples of problems that are in scope:

- A script writes to a disk that it did not check by serial number, label or UUID.
- A script can write to the wrong disk when device names change.
- A script or a document puts private values (serials, UUIDs, IP addresses) in a public place.
- A script downloads or runs code without a check that you can expect.

Problems in rEFInd, EDK2, GRUB, Debian or the QNAP firmware are out of scope. Report them to those projects.

## Secure Boot is a known trade-off

Boot Bridge needs Secure Boot off, or rEFInd and the drivers signed with your own keys. This is a known
trade-off of the method, and not a vulnerability. With Secure Boot off, a person with physical access or root
access can change the boot chain. The `README.md` tells you about this requirement.

## Report a vulnerability

Do not open a public issue for a security problem.

1. Go to the project's GitHub page.
2. Open the **Security** tab.
3. Select **Report a vulnerability**. This sends a private report to the maintainers.
4. Tell us the script or file, the steps to reproduce the problem, and the possible effect.

Remove serial numbers, UUIDs, IP addresses and host names from what you send.

The maintainers do this work in their free time. We will try to reply within 14 days.

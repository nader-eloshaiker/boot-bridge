# Test scripts (TS-877 case study)

These scripts ran on one NAS, a QNAP TS-877, on 2026-12-09 and 2026-12-10. They made a test USB stick for
each test in the [test log](../../docs/qnap-ts-877/test-log-2026-12.md). They are here as a record. You do not
need them to use Boot Bridge. To install Boot Bridge, use the [install guide](../../docs/install.md).

> **Warning:** Do not run these scripts as they are. They are for one machine. Values like
> `<TEST_STICK_SERIAL>` and `<ROOT_UUID>` are placeholders. Each script erases a USB stick. There is no
> warranty. A mistake can erase the wrong disk.

## The scripts

| Script | Test in the test log | What it does |
|---|---|---|
| `01-grub-ahci-stick.sh` | Test 1 and test 2 | Erases the test stick, and makes one FAT32 partition (`DOMTEST`). Puts a GRUB menu on it with these entries: the UEFI shell (test 1), and GRUB's own `ahci` module (test 2). Copies the running kernel and initrd to `/domtest` on the M.2. |
| `02-refind-stick.sh` | Test 3 | Puts rEFInd 0.14.2 on the test stick, from the Debian package (unpacked, not installed). rEFInd shows if the firmware has its own SATA driver. |
| `02b-refind-fix.sh` | Test 3 | Reads the rEFInd log from the stick. Sets `timeout 0`, and hides the other USB sticks, so that rEFInd cannot start a system by accident. |
| `03b-refind-ahci-drivers.sh` | Test 4 | Adds the EDK2 drivers `AtaAtapiPassThruDxe` and `AtaBusDxe` to rEFInd. rEFInd then sees the M.2 and starts the kernel directly. |
| `04-grub-chain.sh` | Test 5 | rEFInd loads the EDK2 drivers, and then starts a GRUB without `insmod ahci`. GRUB reads the M.2 through the drivers. This is design B, the design that Boot Bridge uses. |

Test 6 has no script of its own. It used step 1 of the plan (`scripts/migrate/`) and
`scripts/build/edk2-build.sh`.

## How the scripts are safe

Each script finds the test stick by its serial number, never by its `sdX` name. The scripts that erase or fill
the stick also do some or all of these checks before they write:

- The device is a USB device, and its model is the expected model.
- No partition of the stick is mounted.
- The root file system has the expected UUID.

Use the same checks in your own scripts.

Each script writes a log to `/root/dom-boot-test-2026-12-09/`.

## Lessons from the tests

- The UEFI shell did not start on the TS-877 (blank screen).
- GRUB's own `ahci` module finds all disks, but it takes many minutes.
- In rEFInd, `timeout -1` starts the default entry at once. Use `timeout 0` for a test.
- Do not install the `refind` package of Debian on the NAS. Its setup writes to the ESP and to the firmware boot
  entries.

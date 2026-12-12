# NVMe driver test on a TS-x53D with a QM2 card (2026-12-12)

This test checks the EDK2 NVMe driver (`NvmExpressDxe`) of Boot Bridge on real hardware. The NAS is a TS-x53D
with a QM2 card that holds two NVMe M.2 SSDs.

## The NAS

| Item | Value |
|---|---|
| Model | TS-x53D (Intel Celeron, Gemini Lake) |
| BIOS | AMI, UEFI 2.70, `Q04WAR09` (2020-06-17) |
| SATA | Intel `8086:31e3`, AHCI, 2 × 3.5" HDD |
| NVMe | QM2 card: ASMedia ASM1812 PCIe switch `1b21:1812`, 2 × Samsung 970 EVO Plus `144d:a808` |
| System | Linux on a USB SSD. The NVMe SSDs and the HDDs hold ZFS only, with no ESP. |

## How the test worked

The image was `bootbridge.img` from the current source, with three additions on the USB stick:

- The EFI Shell of Debian (`efi-shell-x64`) as `\EFI\tools\shellx64.efi`.
- A menu entry for the shell, `default_selection` on that entry, `timeout 3`, `log_level 1`, and
  `scanfor manual,internal`. Without `manual`, rEFInd ignores a `menuentry`.
- A `startup.nsh` script. It writes the output of `map`, `devices`, `drivers`, `pci` and `dh -p BlockIo` to the
  stick, and then restarts the NAS. If the NAS starts from the stick again, the script starts the system's GRUB
  and does not test again.

A one-time boot entry (`efibootmgr -n`) started the stick once. The boot order did not change. Nobody needed a
screen or a keyboard on the NAS. The script was tested in a virtual machine first.

## Round 1: rEFInd loads the drivers as usual

**Result:** the firmware of this NAS has its own NVMe driver ("AMI NVMe BUS Driver") and its own SATA driver
("AMI AHCI BUS Driver"). Before rEFInd started, the firmware drivers already used both NVMe SSDs and both HDDs.

- The Boot Bridge NVMe driver loaded, but it was not used. A controller can have only one driver, and the
  firmware driver had the controllers first.
- The Boot Bridge `AtaBusDxe` driver connected to the SATA interface of the firmware driver. Thus each HDD showed
  two times: one time from the firmware driver (`Sata(n,0xFFFF,0)`) and one time from Boot Bridge
  (`Sata(n,0xFF,0)`). rEFInd found each ZFS volume of the HDDs two times. A system on such a disk would show two
  times in the menu.

## Round 2: the Boot Bridge NVMe driver takes the controllers

The script disconnected the two NVMe controllers from the firmware driver (`disconnect`), and connected them again
(`connect`). The firmware then selects the driver with the highest version. The Boot Bridge driver has version
`0x10`, and the AMI driver has version `0x1`.

**Result:**

- Both `disconnect` and `connect` commands gave "Success".
- The Boot Bridge NVMe driver took both controllers behind the ASM1812 switch. The AMI driver was not used.
- The Boot Bridge driver found the namespace of each SSD, and made a block device for each (`BlockIo`,
  `BlockIo2` and `DiskInfo`).

**Not tested:** reading a partition through the Boot Bridge driver. The `connect` command of the script
connected only the controllers, not the drivers above them, so the partitions did not show. When rEFInd starts,
it connects all drivers. A full test needs an NVMe SSD with an ESP.

## What this means

- The Boot Bridge NVMe driver works with NVMe SSDs on a QM2 card behind a PCIe switch, on real QNAP hardware.
- Some QNAP models, such as this TS-x53D, can already start from SATA and NVMe disks. They do not need Boot
  Bridge. To check your NAS, do the test in "Does your NAS have the problem?" in the [README](../README.md).
- On such a model, Boot Bridge can show each SATA disk two times.

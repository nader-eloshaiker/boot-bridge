# The boot module and its header (TS-877)

> **Warning:** These notes describe one TS-877. Other models can use a different header or a different pin
> order. Measure your own board before you connect anything. A plug that is turned 180° connects +5 V to ground.
> There is no warranty.

QNAP, QTS and TS-877 are trademarks of QNAP Systems, Inc. Boot Bridge is not related to QNAP, and QNAP does
not support it.

## The boot module

- An Apacer 4 GB USB disk on module (DOM), from about 2017. Linux shows it as model `USB DISK MODULE`, 3.8 GB.
- It is horizontal: its board lies flat, parallel to the motherboard. Its socket is on the underside of its
  board, at a right angle to the board, and pushes straight down onto the header.
- The socket is a 2 × 5 female socket at 2.54 mm. Pin 9 is blocked (the key of the USB 2.0 header standard).
- The datasheet of this Apacer family gives: pin 1 +5 V, pin 3 USB D-, pin 5 USB D+, pin 7 ground. The even pins
  are not connected. This is port 1 of the standard internal USB 2.0 header.
- The module has a write-protect jumper.

On the TS-877, fans sit directly above the module. A replacement must also lie flat. A vertical module does not
fit.

## The header on the motherboard (`DOM1`)

- 2 × 4 pins at about 2.54 mm: pins 1 to 8 only. There is no pin 9, no pin 10, and no key.
- The silkscreen shows the pin numbers. The odd pins (1, 3, 5, 7) are in one row.

Meter test (the NAS off and unplugged):

| Test | Result | Meaning |
|---|---|---|
| Pin 7 to pin 8 | Open | The two rows are not the same signals. |
| Pin 1 to pin 2 | Open | |
| Pin 7 to the chassis | Closed | Pin 7 is ground (port 1). |
| Pin 8 to the chassis | Open | Pin 8 is not ground. Port 2 is not connected. |

**Result:** `DOM1` has **one USB port** (pins 1, 3, 5, 7), in the standard layout. The boot module uses the same
pins.

> **Caution:** The header has no key. A 9-pin plug fits in both directions. Turned 180°, it connects +5 V (pin
> 1) to ground (pin 7). Before the first start, mark pin 1 on the board and on the plug, and check that they
> agree.

A cable with two USB sockets for a 9-pin header gives only one working socket on `DOM1`. For two USB devices on
`DOM1`, you need a USB hub with a hub chip, not a passive splitter.

## A replacement for the boot module

A modern device on `DOM1` can tell if the slow start from power-off (test 7 of the
[test log](test-log-2026-12.md)) comes from the old module or from the firmware. It can also be a third boot
device after the two USB sticks.

| Option | Notes |
|---|---|
| Industrial horizontal USB DOM, for example Innodisk USB EDC Horizontal 2SE3 (SLC) | The same shape as the original. Order the standard type with a 9-pin 2.54 mm connector, not the low-profile type with 2.0 mm. Expensive in small quantities. The older 2SE2 series is end of life. |
| Used industrial horizontal USB DOM (for example ATP "Big 9-pin") | Cheaper. Ask the seller for the dimensions. Test the full capacity before use. |
| An adapter board and a small USB stick | The cheapest. Use an adapter whose board lies flat and parallel to the motherboard, with the 2 × 5 socket on its underside, like the DOM. The USB-A socket must lie flat, so that the stick lies flat under the fans. Many "90°" adapters stand up from the header: they do not fit under the fans. |

For any option:

1. Check the height against the space under the fans.
2. If the device or cable has its own wiring, check with a meter that the USB socket connects to pins 1, 3, 5
   and 7.
3. Mark pin 1, and check the direction before the first start.
4. Put Boot Bridge on the device the same way as on a USB stick, with its own disk ID.
5. Time a start from power-off.

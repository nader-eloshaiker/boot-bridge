/** @file
  TimerLib on top of the firmware's Boot Services Stall(). See StallTimerLib.inf.

  SPDX-License-Identifier: BSD-2-Clause-Patent
**/

#include <Uefi.h>
#include <Library/BaseLib.h>
#include <Library/TimerLib.h>
#include <Library/UefiBootServicesTableLib.h>

STATIC UINT64  mTscFrequency = 0;

/**
  Stalls the CPU for at least the given number of microseconds.
**/
UINTN
EFIAPI
MicroSecondDelay (
  IN UINTN  MicroSeconds
  )
{
  gBS->Stall (MicroSeconds);
  return MicroSeconds;
}

/**
  Stalls the CPU for at least the given number of nanoseconds (rounded up to whole microseconds).
**/
UINTN
EFIAPI
NanoSecondDelay (
  IN UINTN  NanoSeconds
  )
{
  gBS->Stall ((NanoSeconds + 999) / 1000);
  return NanoSeconds;
}

/**
  TSC ticks per second, measured once over a 1 ms Stall().
**/
STATIC
UINT64
TscFrequency (
  VOID
  )
{
  UINT64  Start;

  if (mTscFrequency == 0) {
    Start = AsmReadTsc ();
    gBS->Stall (1000);
    mTscFrequency = MultU64x32 (AsmReadTsc () - Start, 1000);
    if (mTscFrequency == 0) {
      mTscFrequency = 1;
    }
  }

  return mTscFrequency;
}

UINT64
EFIAPI
GetPerformanceCounter (
  VOID
  )
{
  return AsmReadTsc ();
}

UINT64
EFIAPI
GetPerformanceCounterProperties (
  OUT UINT64  *StartValue  OPTIONAL,
  OUT UINT64  *EndValue    OPTIONAL
  )
{
  if (StartValue != NULL) {
    *StartValue = 0;
  }

  if (EndValue != NULL) {
    *EndValue = MAX_UINT64;
  }

  return TscFrequency ();
}

UINT64
EFIAPI
GetTimeInNanoSecond (
  IN UINT64  Ticks
  )
{
  UINT64  Frequency;
  UINT64  Remainder;
  UINT64  NanoSeconds;

  Frequency   = TscFrequency ();
  NanoSeconds = MultU64x32 (DivU64x64Remainder (Ticks, Frequency, &Remainder), 1000000000u);
  // Remainder < Frequency (a few GHz), so Remainder * 10^9 fits in 64 bits.
  return NanoSeconds + DivU64x64Remainder (MultU64x32 (Remainder, 1000000000u), Frequency, NULL);
}

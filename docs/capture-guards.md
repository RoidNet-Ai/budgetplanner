# Capture guards: make the guard prove itself first

Written after a night of store-art work where three guards were added to the
emulator capture lane and two of them failed on their first run. Both failed in
the safe direction - they produced nothing rather than something wrong - and both
cost a full dispatch to discover. This is the paragraph worth reading before
writing the fourth one.

**A guard has to be checked before it judges anything else.** Every guard is code,
and code that has never run is a guess. The three failures were:

1. **The empty capture.** `adb exec-out screencap` returned a 0-byte file on the
   last frame of a job, and the file was uploaded with the set. The fix was a
   size check, a retry, and a loud failure. This one worked because the condition
   was simple and testable: `[ -s file ]`.
2. **The screen check with a data marker.** A frame was only captured if the page
   showed "Total paid" - a line that appears once a bill has been marked paid.
   Nothing was paid, so the check refused every bills frame and the chunk
   produced no files at all. The marker had to be the page's identity ("Monthly
   bills"), not its data. A marker should be something that cannot be absent:
   structure is better than a title, a title is better than a body line, and a
   body line is better than a figure.
3. **The check calling a function that was not there.** An edit removed `ui_has`
   and left the screen check calling it. `bash -n` passes a script that calls a
   function which does not exist, so the failure only appeared on the runner,
   after the boot, as `ui_has: command not found` on the first screen of every
   chunk - sixteen jobs, no frames. The fix is a `declare -F` loop over every
   helper the walk calls, before the emulator is used.

The pattern in all three: **the guard reports on the wrong thing and reports
success.** A 0-byte file is a file. A missing function exits non-zero but only
after the work has been spent. A data marker is absent for a reason that has
nothing to do with the screen.

So before adding a guard, ask three questions:

- What does it do when the thing it is checking for is fine? (If the answer is
  "nothing", prove it: run it once against a known-good frame and see the frame
  come out.)
- What does it do when the thing it is checking for is absent *for a reason that
  is not a defect*? (A free-tier seed has no paid bills. A phone board is taller
  than a tablet board. Both are normal states.)
- If it fires wrongly, does the run say so, or does it just produce less?

The last one is the difference between a guard and a silence. Every guard in this
lane now names the frame it refused and why, and the job goes red if its chunk is
short. A guard that quietly drops a frame is worse than no guard, because the set
still looks complete.

## The viewer downscales, so "I looked at it" is a claim with a size

A 1080x1920 capture opens in the file viewer at 804x1429, and a 1600x2560 one
opens smaller still. The viewer fits the picture to the screen; it does not show
it at 1:1. Everything that matters at the bottom edge of these frames - a glyph
cut through its middle, an Arabic-Indic digit where a Latin one belongs, a
one-pixel band under a card - lives in the rows the downscale averages away.

So: a frame inspected through the viewer has been inspected at 804x1429, not at
1080x1920. Say it that way when reporting, and when a defect turns on a few
pixels, crop that region out of the file and look at the crop at 1:1 before
calling the frame clean or torn. The crop is the instrument; the full frame is
the overview.

# Coreflame performance and stability notes

Findings from an audit of the shell (November 2026), ranked by how much they hurt, and what was
changed. Measured on a 4-thread laptop on battery under niri.

## Measured

| | Before | After |
|---|---|---|
| Idle CPU of the shell (90 s sample) | 1.6 %, bursts to 12 % | 0.35 % |
| Main-thread wakeups per second | about 28 | about 11 |
| Shell memory | 604–642 MB after an hour | 518–523 MB just after start |
| Theme builds (matugen) per login | 2 (light, then the real form) | 1 |
| Fresh start in a clean sandbox | 364 MB | 360 MB |

The memory "after" figure is taken just after a start; compare again after an hour of use. The
fresh-start figure is unchanged, as expected: the savings come from what no longer piles up during
a session.

## Stability: why each login brought a new bug

1. **The form was chosen after the shell started.** Settings load in pieces, so the shell first
   came up as Phainon (the default), then the schedule switched it about 2 s later over IPC. That
   one late switch caused most login bugs: a light theme build then a dark one, the wallpaper
   changing under the opening cinematic, the old wallpaper staying with the new form's cut-out,
   and a transformation toast and sound at every login.
   **Fixed:** `guard.sh preselect` runs just before DMS starts and writes this hour's form,
   wallpaper and light/dark into the settings, so the shell starts in the right form. Installed by
   `coreflame.sh arm`.
2. **Form side effects ran 3–4 times per login** (wallpaper, desktop files, sound), once for each
   intermediate form value. **Fixed:** they wait 300 ms for the form to stop changing and run once.
3. **The startup switch counted as a manual one** (island animation, toast, sound).
   **Fixed:** nothing reacts to form changes until the shell has settled (4 s).
4. **The fail-safe checked the backend at a single moment** and could drop to stock DMS when the
   backend was briefly slow. **Fixed:** it falls back only if the backend never connected.

## Performance and battery

1. **Panels never unloaded.** The dashboard, control panel, clipboard, process list, power menu
   and cinematic player stayed in memory after their first use, and hidden control-panel widgets
   kept polling (the network indicator every 2 s). **Fixed:** a closed panel is unloaded after a
   minute. The launcher and notepad stay loaded, so they open instantly. (Changed on 18 November
   2026: panels are kept again, without their polling; see "Smoothness pass on DMS 2.1".)
2. **The lock-screen video kept decoding with the screen off**, and on battery it played the full
   1080p clip at full brightness. **Fixed:** it pauses while the screen is off. On battery it
   loops a 720p, 24 fps copy (`cinematics/lock-lite.mp4`; shell CPU about 3 % instead of 4.2 %,
   20–35 MB less memory), dims the laptop panel to 60 % until the next input, and does not start
   below 20 % battery. On mains it loops the full clip as before.
3. **The depth clock blurred the whole screen** to put a glow under a few lines of text.
   **Fixed:** only a box around the time and date is blurred.
4. **The Chimera mascot animated whenever CPU load passed 15 %**, including on battery and while
   locked. **Fixed:** it animates only on full motion and stops while locked.
5. **The edge dock rebuilt its window list on every window-title change**, even while hidden.
   **Fixed:** it builds only while visible.
6. **"Reduce motion" in DMS settings was ignored.** **Fixed:** it now means the still tier.

## The app-open animation

Under Power Saver the shell replaced your own niri window animation with a 150 ms linear fade
that looked like no animation at all. Otherwise it used the 650 ms eclipse shader, also on battery.
**Fixed:** the eclipse played on mains outside Power Saver only, with niri's own animation on
battery or under Power Saver. **Changed again (12 November 2026), by request:** the eclipse now
plays in every power mode, battery and Power Saver included. It costs a short GPU burst (650 ms)
per window opened or closed and nothing in between. DMS's "reduce motion" does not turn the
eclipse off: DMS 2.0's settings migration switches it on from an old island-only toggle.

## After the per-form redesign

Measured on the live shell in the Flame Reaver form, idle, on mains, 4 November 2026.

| | Budget | Measured |
|---|---|---|
| Idle CPU of the shell (90 s sample) | 0.35 % | 0.10 % |
| Main-thread wakeups per second (90 s) | about 11 | 2.3 (16.9 across all threads) |
| Shell memory just after start | about 520 MB | 485–495 MB |
| Opening the dashboard, control centre, launcher or power menu | | +10 to +25 MB while open, back to 499 MB about a minute after closing |

The new looks follow the redesign's rules: the cracks, tides, shards, drapes and medallions are
static shapes drawn once; motion runs only while a panel opens; there is no blur in the new
pieces (the Khaslana lock mural and its blur are gone); and each panel builds only the open
form's layout, and only while it is shown.

The later pieces keep to the same rules: the dashboard's full views (DashSheet), DMS's own
windows and menus in the form's frame, the power menu's loop, Khaslana's island wings and its
golden-blood marks (small static slivers instead of long cracks). Where a form frame replaces a
stock window, DMS's background blur under it is switched off. The only effects they add are soft
drop shadows (RectangularShadow, no offscreen layer) and a mask on the Flame Reaver's wallpaper
thumbnails, both only while the panel is open.

### Spot check, 5 November 2026

The live shell after 1 h 18 min, Khaslana form, on mains, Performance profile, with the machine in
use (load average about 2), 90 s sample:

| | Measured |
|---|---|
| Shell CPU | 2.4 % |
| Main-thread wakeups per second | 31.6 (83 across all threads) |
| Shell memory | 564 MB |

Not an idle figure and not comparable with the Flame Reaver row above. With the CPU busy, the
chimera was awake and walking (on mains with full motion it steps every 90–300 ms, faster the
busier the CPU), and the render thread drew about 9 frames a second for it. An idle Khaslana
measurement on battery is still to be taken.

## Smoothness pass on DMS 2.1 (18 November 2026)

After the move to DMS 2.1.2, stock DMS felt smoother than Coreflame. Measured in the nested
sandbox (`dev/run-nested.sh`), Khaslana form, on mains, by logging a timestamp when a panel is asked
to open and on every animation frame (a throwaway probe build, not part of the repo); five opens
of each panel, medians.

**What was wrong.** Every island panel is a full-screen layer surface that is mapped when it opens.
Mapping it and drawing its first frame took longer than the panel's opening animation (150–200
ms), and the animation started at the moment of the request. So the motion ran out before
anything was on screen, and the panel appeared late and already open. On top of that, closed
panels were unloaded after a minute, so most opens also had to build the panel first, and the
process list and control-panel layout were rebuilt on every open.

| Panel | Before: worst gap during the opening | After | Before: fully open | After | After: request to first frame |
|---|---|---|---|---|---|
| Dashboard | 154 ms | 27 ms | 372 ms | 288 ms | 111 ms |
| Control panel | 90 ms | 17 ms | 241 ms | 254 ms | 77 ms |
| Launcher | 95 ms | 17 ms | 249 ms | 280 ms | 103 ms |
| Process list | 114 ms | 52 ms | 276 ms | 351 ms | 107 ms |
| Power menu | 53 ms | 17 ms | 199 ms | 238 ms | 62 ms |
| Clipboard | 71 ms | 17 ms | 217 ms | 255 ms | 77 ms |

17 ms is one frame at 60 Hz: those panels now open without a dropped frame, with all ten frames
of the motion on screen. "Fully open" is about as long as before, but before most of that time was
a frozen screen followed by a jump. Stock DMS's control centre reaches its first frame in 82–96 ms
in the same sandbox, the same range as Coreflame's panels now.

**Changed:**

1. **A panel waits for its first frame before it moves** (`Modules/Coreflame/PanelGate.qml`), as
   DMS does for its own popouts. The look, durations and easings are unchanged.
2. **Panels are built 8 s after start and kept** instead of being unloaded a minute after closing.
   This saves the build on each open (about 80 ms for the dashboard, 170 ms for the process list).
   Closed panels hold no service refs, so they cost memory, not CPU: idle CPU in the sandbox was
   the same before and after opening every panel once (3.3 % and 3.2 %, with a backup running), and
   memory rose by about 60 MB (396 to 459 MB). The control panel's plugin widgets (the network
   indicator polls every 2 s) are still let go a minute after it closes.
3. **The process list keeps its tabs** once built and starts sampling only once the panel is fully
   open, so the first sample no longer refills the list mid-animation.

**Fixed while testing:** the clipboard panel was always empty on DMS 2.1 (its history is now
split into pinned entries and pages), the dashboard's notification ages no longer moved (the
service's minute tick was renamed), and the process filter chips wrapped into a column under the
form fonts.

**Not changed (they would change the look):** the eclipse window animation is 650 ms and shows
the window only after about 420 ms, against 250 ms for niri's own; Khaslana's panels use a
slow-start curve and run 15 % longer than the others.

## Not changed yet

- The opening cinematic still waits a fixed 2 s for the desktop instead of waiting for it to be
  ready, and a timed-out wait counts as played.
- If the schedule cannot switch forms after five tries, it gives up without a message.
- The stock bar can be created before settings finish loading (DMS behaviour).
- The niri layout file is rewritten even when unchanged (DMS behaviour).
- `wallpapers/phianon.png` in the repo is 5760×3120; decoding it costs memory on every wallpaper
  change. The installed copy can be scaled down (2880×1560 decodes in 0.28 s instead of 1.0 s);
  `install.sh` copies with `cp -n`, so it never overwrites a scaled copy.

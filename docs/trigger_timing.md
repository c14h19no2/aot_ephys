# Trigger timing and the offset report

Every run writes `<run_id>_trigger_offsets.pdf` and prints a three-line summary
such as:

```text
Trigger offsets (audio - visual): N=86, median=+7.695 ms, SD=0.598 ms.
Range=[+3.715, +7.763] ms; absolute-offset P95=7.746 ms; software/driver estimates.
Beyond median +/-2 ms (trial QC rule): 2/86 (2.3%); beyond +/-2 ms of zero: 86/86.
```

(A steady-mode run on the Windows test laptop. The two triggers beyond the
median are run start and run end; see section 6.)

This page explains where both numbers come from, how the trigger time is
predicted, and what the report can and cannot tell you.

> **In short.** For each trigger, the offset is
> *PsychPortAudio's reported audio start* minus *Psychtoolbox's reported
> visual onset of the matching Flip*. Both are software estimates on the
> computer's clock. Neither is a measurement of light on the screen or of the
> pulse on the cable. A small SD means every trigger kept the same relation to
> its frame request. The median value itself depends on how the computer
> reports Flip times; it is not the physical delay between picture and pulse.
> That delay must be measured once with a photodiode (see
> [Measuring the real delay](#9-measuring-the-real-delay)).

## 1. Clock and terms

All times are absolute seconds on Psychtoolbox's `GetSecs` clock, the same
clock for audio and video. Log columns end in `_getsecs`.

| Term | Meaning | Where it is logged |
| --- | --- | --- |
| Refresh interval (IFI) | Time between screen refreshes, measured by PTB when the window opens: at least 100 samples, until their spread is below 0.2 ms or 10 s have passed (16.6635 ms in the example run, about 60 Hz). | manifest `scheduling_ifi_s`, `ifi_valid_samples`, `ifi_stddev_s` |
| Planned onset | When the schedule wants the stimulus. For a video or blank: the pre-fixation onset plus the configured pre-fixation duration (1.0 s). | not logged separately; it sets the request below |
| Flip request time | The `when` passed to `Screen('Flip', window, when)`: half a refresh before the planned onset. PTB shows the frame at the first refresh after this time. | flips `requested_deadline_getsecs` |
| Predicted onset | The refresh at which that Flip is expected to appear, counted in whole refreshes from the previous logged Flip (section 3). | markers `predicted_visual_getsecs` |
| Planned audio time | The time the trigger WAV is scheduled for. It is always the predicted onset. | markers `planned_audio_getsecs` |
| Reported visual onset | `StimulusOnsetTime` returned by the onset Flip. | flips `stimulus_onset_getsecs`, copied to markers `associated_flip_getsecs` |
| Reported audio start | `StartTime` reported by PsychPortAudio for that WAV. | markers `audio_start_getsecs` |
| Offset | Reported audio start minus reported visual onset. Positive: audio reported after the picture. | markers `audio_visual_delta_s`; PDF y-axis in ms |

`request_getsecs` in the markers file is a different time: when the audio
reservation was made, not the Flip request.

## 2. How one video onset is scheduled

Each video (and blank) trial starts with a pre-fixation Flip. The steps below
describe held mode (`display.steady_flip: false`). Steady mode, the default,
differs in steps 1, 4 and 5: fixation keeps being refreshed until the onset
and the onset frame is drawn just before its Flip (see
[section 10](#10-held-and-steady-onset-modes)). From the pre-fixation Flip on:

1. **Draw the first frame.** The first movie frame (or the blank screen),
   fixation and optional photodiode patch are drawn into the back buffer. The
   fixation stays on screen while the new frame waits
   (`+ephys/@Session/onsetFlip.m`).
2. **Fix the Flip request time.**
   `request = max(lastVBL + IFI/2, plannedOnset - IFI/2)`, where `lastVBL` is
   the time logged for the previous Flip
   (`Session.computeFlipRequestTime`). For a video trial this is
   `plannedOnset - IFI/2`: half a refresh early, so that the frame is due at
   the refresh nearest the planned onset.
3. **Predict the onset** from the request (section 3).
4. **Reserve the audio** for exactly the predicted onset
   (`ephys.submitPreparedOnset` → `TriggerOutput.schedule` →
   `WavTriggerBackend.submit`, which calls
   `PsychPortAudio('Start', slave, 1, predictedOnset)`). This happens about
   0.2-1 s before the onset (markers `audio_lead_s`; at least 0.1 s is
   required, `markers.wav.minimum_lead_s`).
5. **Call `Screen('Flip', window, request)`** straight away. The call waits
   inside PTB until the request time and then swaps the buffers. Nothing else
   is drawn or loaded in between.
6. **Associate.** The Flip's reported onset is attached to the trigger's
   marker row, and the offset is computed (`TriggerOutput.associate`).

The audio is never moved after it is reserved. If a Flip comes late, the
trigger still plays at the predicted time, and the offset shows the
difference.

## 3. How the onset is predicted

`ephys.predictVisualOnset` uses the same rule as Psychtoolbox's
`PredictVisualOnsetForTime`, applied to the Session's own log:

```text
predictedOnset = lastVBL + (floor((request - lastVBL) / IFI) + 1) * IFI + vblDuration
```

In words: starting from the time logged for the previous Flip, count whole
refresh intervals, and take the first refresh boundary after the request
time. `vblDuration` is PTB's blanking correction. It is 0 when PTB cannot
measure the blanking period, as on the Windows test laptop (manifest
`display_timing.vbl_duration_s`).

Two details matter:

- The prediction is anchored to the **logged** previous Flip, not to PTB's
  internal "last Flip" value. On the Windows test laptop that internal value
  changed depending on when it was read, which moved some triggers by 7-13 ms.
  Using the log keeps every trigger in the same relation to its request.
- The refresh grid is built from PTB's own timestamps. If those timestamps
  are shifted from the real screen refreshes, the predicted onset is shifted
  the same way.

## 4. How the two reported times are obtained

**Visual onset.** `[vbl, onset, returned] = Screen('Flip', window, request)`.
PTB fills `onset` with its estimate of when the new frame started to appear.
When the graphics driver lets PTB read the screen's scan position, PTB
corrects the time to the start of the refresh. On the Windows test laptop
(Intel HD Graphics 520) that reading is broken, so PTB uses *basic
timestamping*: it reads the clock as soon as it sees the buffer swap reported
as complete. In the example run, `onset` equals `vbl`, and `Screen('Flip')`
returned 0.02-0.03 ms later.

**Audio start.** After scheduling, the backend asks
`PsychPortAudio('GetStatus', slave)` for `StartTime`: PsychPortAudio's
estimate of when the first sample of the WAV leaves the sound card, based on
its schedule and the latency the audio driver reports (10 ms for WASAPI on the
test laptop). When playback starts on schedule, this equals the requested
time. In the held-mode run of section 5 it matched the planned audio time to
0.000 ms for all 86 triggers. So the reported audio start is the plan; it does not measure
the analog output.

## 5. Worked example

Trial 1 of a held-mode run of `sub-zhangsan_ses-01_run-01_task-video` on the
Windows test laptop (2026-10-27, morning). Times are in ms after the
pre-fixation Flip (`lastVBL`).

| Step | Time (ms) | Log column |
| --- | ---: | --- |
| Pre-fixation Flip (`lastVBL`) | 0.000 | flips `vbl_getsecs` |
| Audio reserved | 13.4 | markers `request_getsecs` |
| Onset Flip called (waits inside PTB) | 23.754 | flips `flip_submit_getsecs` |
| Planned onset (pre-fixation + 1.0 s) | 1000.000 | - |
| Flip request = planned − IFI/2 | 991.668 | flips `requested_deadline_getsecs` |
| **Reported visual onset** | **992.637** | flips `stimulus_onset_getsecs` |
| Flip returned | 992.659 | flips `flip_return_getsecs` |
| Predicted onset = 60 × 16.6635 ms | 999.809 | markers `predicted_visual_getsecs` |
| **Reported audio start** (= planned audio time) | **999.809** | markers `audio_start_getsecs` |
| **Offset** | **+7.172** | markers `audio_visual_delta_s` |

The prediction: `(991.668 − 0) / 16.6635 = 59.5` refreshes, rounded down to
59, plus 1 gives refresh 60, at 999.809 ms. It is 0.19 ms earlier than the
nominal 1000 ms because the measured refresh interval is slightly shorter
than 1/60 s.

## 6. Why the offset is about +7 ms on the Windows test laptop

The offset can be split into two parts:

```text
offset = (predicted onset − request) − (reported visual onset − request)
```

- **Predicted onset − request** is where the request falls within the
  refresh cycle. For videos and blanks it is about half a refresh (8.14 ms
  median), because the request is placed half a refresh before the planned
  onset.
- **Reported visual onset − request**: PTB reported the onset Flip as
  complete only about 0.7 ms (median) after the request time, not at the next
  refresh.

So `8.14 − 0.70 ≈ 7.44 ms`, the median for all 84 video and blank onsets of
the held-mode run (SD 0.34 ms). A full steady-mode run on the same laptop the
same evening gave the same picture: the onset Flip was reported 0.63 ms after
its request, video onsets +7.71 ms (SD 0.33 ms), blanks +7.12 ms (SD 0.09 ms).
The likely reason for the early report is the Windows desktop
compositor: it can accept the new frame before the screen actually refreshes,
and PTB's basic timestamp marks that acceptance. If so, the reported visual
onset is early, and the picture appears at the predicted refresh or later.
The logs alone cannot confirm this.

The run-start and run-end triggers are single points with different values
(+10.738 ms and +0.061 ms in the held-mode run; +3.715 ms and +5.093 ms in
the steady-mode run). Their planned time is "now + at least 0.1 s
+ 3 refreshes" rather than a point on the trial schedule, so their request
falls at a different place in the refresh cycle (in the held-mode run 12.46 ms
and 1.64 ms before the predicted refresh). The same rule then gives a
different offset. They are not drift, and the trial QC (section 7) does not
include them.

On a Mac with an external display (`submission_mode` =
`macos_external_target`), the Flip is held back until the predicted onset
before it is submitted, so offsets there have a different typical value.

## 7. What the offset can and cannot show

It **can** show:

- whether every trigger kept the same relation to its frame request
  (small SD, no drift over time on page 1);
- outliers: a trial whose Flip was reported late or whose audio did not start
  on schedule;
- failures recorded during the run (red circles in the PDF).

It **cannot** show:

- when the picture actually changed on the screen;
- when the analog pulse actually left the sound card or reached the
  recording system;
- therefore, the real delay between picture and trigger.

**Trial QC.** The ±2 ms reference (`markers.wav.max_sync_error_s`) applies
to the spread of the offsets, not to their size. A trigger counts as a sync
issue only when its offset differs from the **run's median offset** by more
than 2 ms. A constant offset, such as the +7.4 ms on the Windows test laptop,
is therefore not an issue: it is one fixed relation, which a photodiode
measurement turns into a correction (section 9). A trial whose offset jumps
away from the others is an issue.

- The median is taken over the same triggers as the PDF (section 8),
  including run start and run end. It is saved in the manifest as
  `run_qc.audio_visual_median_s`. If no trigger has both timestamps, the
  median is unknown and no offset is judged.
- Per trial, `trial_qc.tsv` gives `audio_sync_issue_count`,
  `max_abs_audio_visual_delta_s` (largest offset from zero) and
  `max_abs_delta_from_run_median_s` (largest distance from the median).
  `run_qc.audio_sync_issue_count` is the sum over trials.
- A sync issue sets `software_marker_issue`, so the trial's `quality_state`
  is `timing_anomaly_detected`. It never stops a run.
- Run start and run end are not trials, so they are not in the trial QC,
  but they are in the console and PDF counts.

`sync_status` in the markers file is still `within_tolerance` or
`out_of_tolerance` relative to zero, because the median is only known after
the run. The trial QC does not use `out_of_tolerance`; only the failure
states `failed`, `late` and `missing_timestamp` still count directly.

## 8. Reading the PDF

The report has two pages with the same header and footer.

**Header.** Run name and page title, then `N` (plotted triggers), median,
SD, range, how many lie more than 2 ms from the median (the trial QC rule,
section 7) and how many lie beyond ±2 ms of zero.

**Page 1: Offset over time.**
x-axis: seconds from the run-start Flip (or from the first plotted Flip when
there is no run-start pair). y-axis: audio start − visual Flip, in ms. The
green band and dashed lines mark ±2 ms around zero; the trial QC uses ±2 ms
around the median instead. Markers by event: video onset (blue
circles), blank onset (green squares), run start (orange diamond), run end
(red cross), video offset (purple triangles, off by default). A large red
circle marks an event that failed but still has both timestamps.

Look for: a flat, narrow band (good); a step or slope (the relation changed
during the run); isolated points (single trials to check in the flips and
markers files).

**Page 2: Offset distribution.** Histogram of the same values for video and
blank onsets; run start and run end are drawn as vertical lines. A single
narrow peak means a stable relation.

**Footer.** Run status (complete or aborted), total events, how many were
excluded, how many failed events are plotted, and a reminder that these are
estimates.

**Which triggers are plotted.** A trigger is included when its status is
`complete` or `failed` and it has both a reported audio start and an
associated Flip. Cancelled reservations (for example after Q), dummy markers
(memory task) and triggers without both timestamps are excluded and counted
in the footer. No value is ever filled in or simulated.

The same numbers are saved in the manifest under `trigger_offset_report`, and
per trigger in the markers file.

## 9. Measuring the real delay

To know when the stimulus appeared relative to the trigger in your recording:

1. Enable the photodiode patch (`photodiode.enabled` in the site file) and fix
   a photodiode over it.
2. Record the photodiode and the trigger output on two channels of the
   **same** recording system.
3. Save both channels (a two-channel WAV, a CSV/TSV with one column per
   channel and a time column, or the BioSemi BDF file) and let the script
   pair them with the run's markers:

   ```matlab
   report = analyze_aot_ephys_photodiode('C:\path\to\recording.wav', 1,1,1,1);
   report = analyze_aot_ephys_photodiode('C:\path\to\recording.bdf', 1,1,1,1);
   ```

   A BDF file is read by channel label: the photodiode from `"Photo"` and
   the trigger from `"Status"` unless `'PhotodiodeChannel'` or
   `'TriggerChannel'` name others (labels or channel numbers). On `Status`
   the trigger lines carry the serial bytes (bits 1-8; `'StatusMask'`
   selects other bits): each new code is a pulse, paired with the byte's
   logged write time, and its code is checked against the logged one. The
   lines of one byte do not switch at the same instant, so a sample caught
   between two codes (a 2 before a 3) is counted with the code beside it.
   An analog trigger channel is taken to be the WAV output, except in a
   serial-only run; `'TriggerSource','serial'` or `'wav'` says otherwise
   (in a `both` run, a TTL from the serial box recorded on an analog
   input is `'serial'`). At 1024 Hz each edge is known to within about
   half a millisecond.

   The run is named as for `run_aot_ephys` (subject, session, run and the
   optional recording number; `'Task','practice'` for a practice run), and
   its output folder is found under the site's `paths.output_root`, on the
   newest date unless `'Date','yyyy-mm-dd'` picks one. The folder path
   itself (for example the value `run_aot_ephys` returned) works too, so the
   analysis can run in a later MATLAB session. The script detects the
   recorded trigger pulses, matches them to the run's logged pulses (the clock
   offset and drift are fitted; missing, extra and ambiguous pulses are
   listed, never guessed), pairs every movie onset with the rising edge of
   its flash and prints a `PHOTODIODE TIMING` block: median, SD, range, P95
   and drift of trigger edge − photodiode edge, in ms and in refreshes, plus
   how long after the logged Flip time the light appeared. It writes
   `<run>_photodiode_onsets.tsv`, `<run>_photodiode.json` and
   `<run>_photodiode.pdf` into the run folder. Options: `'Invert',true` for
   a photodiode whose signal drops when lit; `'PhotodiodeChannel'` and
   `'TriggerChannel'` (WAV channels or text columns, default 1 and 2);
   `'SampleRate'` or `'TimeColumn'` for text files; `'Window'` (pairing
   window around each pulse, default 0.1 s). A recording loaded into MATLAB
   can be passed as a struct with `photodiode`, `trigger` and
   `sample_rate_hz`.

If that difference is constant, use the triggers recorded in your
electrophysiology data and correct every onset by this one constant. On the
Windows test laptop expect it to differ from the software offset in the PDF,
possibly by about one refresh (16.7 ms), because of the compositor and triple
buffering. See [hardware_validation.md](hardware_validation.md).

## 10. Held and steady onset modes

`display.steady_flip` (video task) chooses how each WAV-marked onset is
presented. It is `true` in `config/experiment.yml`, so steady is the default;
a site file can set `false`. Both modes use the same planned onset, Flip
request rule, onset prediction and audio lead.

| | Held (`steady_flip: false`) | Steady (`steady_flip: true`, default) |
| --- | --- | --- |
| Pre-fixation | One Flip at its onset; the next movie loads; then the screen is not refreshed again before the onset. | One Flip at its onset; the next movie loads; then fixation is refreshed on every grid slot up to the onset. |
| Onset frame | Drawn right after loading and held in the back buffer for up to about 1 s. | Drawn after the last held refresh, about 3-4 ms before its Flip. |
| Audio reservation | Just before the onset Flip call, 0.2-1 s ahead. | As soon as the onset slot is known, before the refresh stream, 0.2-1 s ahead. Reserving inside the stream would cost a refresh: one reservation takes 1-25 ms. |
| Onset `submission_mode` | `direct` | `steady_direct` |
| Manifest `display_timing.onset_flip_mode` | `held` | `steady` |

The run-end pulse follows the mode: in steady mode the final baseline is
refreshed every frame up to its end slot. The run-start pulse is presented the
same way in both modes. Q during the refresh stream cancels the reserved
pulse, as in held mode.

**What the Windows test laptop logs showed** (8 trials of run 8 per mode,
full screen, 2026-10-27). Held: software offset median +7.38 ms, SD 0.31 ms.
Steady: the refresh stream was continuous in every trial after loading, and
each onset was reported at the same point relative to its request as the
refreshes just before it; median +7.68 ms, but one trial at −0.42 ms
(SD 2.85 ms). Where a Flip is reported relative to its request changed between
trials (about 1.2 ms or 8.9 ms after it), because it depends on where the
request falls within the screen's real refresh cycle, which the software
cannot see. A full steady-mode run of all 84 trials (same evening) had a
continuous refresh stream in 80 trials and the same offsets as the full
held-mode run (video onsets +7.71 vs +7.44 ms median, SD 0.33 vs 0.34 ms).
The software offsets therefore cannot decide between the modes; the
photodiode can.

**Comparing both modes in one photodiode session**

1. Enable the patch in the site file: `photodiode.enabled: true`,
   `photodiode.approved_placement: true` and a corner rectangle, for example
   `rect_px: [0, 0, 60, 60]`. It is white during every movie and black
   otherwise, so each movie onset gives a rising edge. Blanks have no patch.
   With full-window movies the patch covers that corner of the movie, which
   the approval accepts. Keep the same corner for both modes: a patch at the
   top of the screen lights up almost one refresh earlier than one at the
   bottom.
2. Record the photodiode and the trigger output on two channels of the same
   recording system.
3. Run once with `display.steady_flip: false` and once with `true`, as
   separate recordings (use another run or recording number, or Overwrite).
   Check `display_timing.onset_flip_mode` in each manifest.
4. Run `analyze_aot_ephys_photodiode` on each recording (section 9) and
   compare the spread (SD, range, outliers) of trigger edge − photodiode edge
   between the modes; keep the mode with the smaller spread. Its median is
   the constant to correct in analysis.

### The first video after a blank (Windows test laptop)

On the Windows test laptop the first video after a blank (and trial 1)
lit up with a different delay after its Flip than the other videos, by a
few milliseconds or by a whole refresh, while the triggers and Flips
themselves stayed on plan. With the trial timing of those tests (no response
phase yet), the screen showed unchanged fixation for about 4.6 s before
those onsets, and 1.1 s before other videos. Giving every video
trial the same movie loading did not remove the difference.

Unchanged screen content is not the cause either: in a test run a small
corner square changed slightly on every fixation frame, so the picture never
stayed the same, and the first videos after blanks still lit up a refresh
sooner than the others. That test setting has since been removed.

The remaining difference was movie playback: before other videos a movie
had played until about 1.1 s earlier (now 1.2-3.2 s, with the response phase),
before the first video after a blank none for several seconds. So the video task (native playback) plays a movie
hidden whenever the screen shows a blank: every blank trial loads the run's
first scheduled movie like a video trial (startup preload and lookahead
included), starts it at the blank onset, decodes and draws it on every
refresh of the blank, and fills the window with the background before the
fixation is drawn, so the screen and the photodiode show a normal blank. It
stops and is released at the blank offset. The initial fixation plays the
same movie hidden for one video duration, ending one post-fixation before
the baseline ends, so trial 1 also follows recent playback; its
`hidden_movie_start` and `hidden_movie_end` events mark it. This is part of
the design and has no setting. Triggers, blank identity and the schedule are
unchanged; the blank's flip rows carry the hidden movie's frame details, its
preparation and onset events name the movie, and
`display_timing.hidden_blank_movie` in the manifest records it.

On the Windows test laptop, with the hidden movie in blanks, the first
videos after blanks lit up 23.0 ms after their Flip, the same as the other
videos (10.5 ms without it, in the run before). On another computer, the
photodiode check in section 9 shows whether trial 1 and the first videos
after blanks match the other videos.

## 11. Serial (COM port) triggers

With `markers.backend: serial` the run sends one code byte per event to the
serial port in `markers.serial.port` (for example `COM3`, a BioSemi USB
trigger interface or another USB-to-TTL box that puts the byte on the
recording system's trigger lines),
through Psychtoolbox's IOPort. The bytes are in `markers.serial.codes`
(defaults: run start 1, run end 2, video onset 3, blank onset 4, fixation
onset 7, forward response 8, backward response 9; 5 and 6 belonged to the
removed offset triggers).

How it relates to the WAV timing:

- A WAV pulse is scheduled ahead to start at the predicted onset of the
  frame (`planned_audio_getsecs`). A serial byte cannot be scheduled, so the
  event is armed when the run plans it, and after `Screen('Flip')` returns
  for that event the backend waits until that same planned time and then
  writes (`markers.serial.timing: wav`, the default). Both backends
  therefore mark the same moment relative to the screen: on the Windows
  test laptop the Flip returns at its timestamp and the planned time is
  about 7.7 ms later, so the byte waits about 7.7 ms. The wait happens before
  the next frame is drawn, which still leaves about 7 ms for it.
- `timing: flip` writes as soon as the Flip returns instead, about 7.7 ms
  earlier than the WAV pulse on that laptop.
- A late Flip cannot be undone: the WAV pulse would have started on time,
  the byte goes out late and is flagged `serial_after_planned_time`. Q
  before the Flip cancels the armed event; no byte is sent.
- The BioSemi USB trigger interface holds a byte on its trigger lines until
  the next one. The lines go back to 0 `markers.serial.reset_after_s`
  (default 10 ms) after each code, at the next refresh, and always before
  the next code, so two identical events in a row stay separate events.
  The lines are set to 0 when the port opens, and the last code is cleared
  at the end of the run.
- The markers file keeps its columns: `audio_start_getsecs` holds the
  IOPort write-completion time (the byte reached the driver),
  `write_getsecs` the time just before the write, and `serial_code` the
  byte. `audio_visual_delta_s` is then write time − Flip timestamp
  (about +7.7 ms with `timing: wav` on the test laptop, like the WAV
  offsets), and the usual offset summary, PDF and trial QC apply.
- What the software cannot see is the USB and box latency between the
  write and the electrical edge. USB-serial adapters buffer bytes for up to
  one "latency timer" period (16 ms by default on FTDI adapters; set it to
  1 ms in Device Manager, Port Settings, Advanced). Measure the remaining
  constant with the photodiode (section 9); `analyze_aot_ephys_photodiode`
  treats every recorded pulse of a serial run as positive and does not
  expect two amplitude classes.

**Response triggers.** In the video task every forward/backward judgment
key press inside a video's or blank's answer window (its response phase,
from the offset Flip, up to `protocol.video_response_s`) sends a trigger
with every backend; presses outside it are logged only, so no response
trigger falls during a video, in the post-fixation or in the next
pre-fixation, before the next onset. A video's answer ends its response
phase at the next refresh; the next onset still follows one post-fixation
and one pre-fixation (in which the next movie loads) later, so the shorter
trial moves the next onset earlier but does not change how it is timed or
triggered. The
trigger is the WAV pulse `TrigN16.wav`
(`markers.waveforms.video_response`, shared by both directions) and, with
serial or both, a byte (`video_response_forward` 8,
`video_response_backward` 9). It goes out when the program reads the
press, at the next refresh (or after a movie load, which can take a few
hundred milliseconds), not at the press itself.

- The WAV pulse plays at once. Because an immediate start can land up to
  `minimum_lead_s` later on the device, a press within that time before a
  booked pulse (an onset) has its pulse booked just after that pulse
  instead, flagged `response_moved_after_booked_pulse` in
  `audio_qc_flags`. Onsets are booked at least `minimum_lead_s` ahead, so a
  later onset never meets a response pulse. A press while the previous
  response pulse is still booked or playing gets no WAV pulse (logged as a
  QC failure, or `wav_response_not_played` with both, where its byte still
  goes out).
- If another code is still on the serial lines, the byte waits until they
  have returned to 0 for 2 ms, so the two codes stay separate on the
  recording; an onset byte never waits for a response.

Each `video_response` row in the markers file has the press time
(`input_getsecs`, the keyboard queue's timestamp), the pulse start
(`audio_start_getsecs`) and the byte write time (`serial_write_getsecs`);
the serial summary after the run prints the press-to-byte delay, and the
judgment event in the events file names the row (`marker_event_id`). For
reaction times, use `input_getsecs`, or subtract the logged delay from the
recorded trigger. A failed response trigger is logged and does not stop
the run. Video and blank offsets send no trigger; their actual Flip times
are logged.

The audio settings (`markers.waveforms`, `markers.wav`) stay in the
configuration and are not used by a serial run; `max_sync_error_s` remains
the trial QC reference.

**Both at once (`markers.backend: both`).** To compare the two outputs in
one recording, `both` schedules every WAV pulse as usual and writes the
serial byte for the same event at the WAV pulse's planned start. The
markers file keeps the WAV in its audio columns and adds
`serial_write_getsecs`, `serial_status` and `serial_qc_flags`; a failed
serial write is recorded there and the WAV pulses continue. After the run
the terminal adds:

```text
Serial bytes: 86 written; 0 flagged (see serial_qc_flags).
  serial - WAV planned start: median +0.350 ms, range [...] ms (N=86).
  serial - WAV reported start: median +0.350 ms, range [...] ms (N=86).
  serial - visual Flip: median +8.000 ms, range [...] ms (N=86).
```

These are software times. On the BioSemi recording, record the WAV (an
analog input) and the serial codes (the Status channel) together with the
photodiode to see the real offsets.

## Code references

| Step | File |
| --- | --- |
| Request time | `+ephys/@Session/Session.m` (`computeFlipRequestTime`) |
| Prediction | `+ephys/predictVisualOnset.m`, `+ephys/blankingDuration.m` |
| Draw, reserve, Flip | `+ephys/@Session/onsetFlip.m`, `+ephys/submitPreparedOnset.m`, `+ephys/@Session/submitOnsetFlip.m` |
| Steady onset mode | `+ephys/@Session/steadyOnsetFlip.m`, `+ephys/@Session/repeatFixation.m` |
| Audio schedule and start time | `+ephys/WavTriggerBackend.m` (`submit`, `observedStart`) |
| Association and `sync_status` | `+ephys/TriggerOutput.m` (`associate`, `checkSync`) |
| Summary and PDF | `+ephys/triggerOffsetSummary.m`, `+ephys/printTriggerOffsetSummary.m`, `+ephys/writeTriggerOffsetReport.m` |

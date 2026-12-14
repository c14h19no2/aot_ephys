# Changes

## 2026-12-14 — Response arrows

- During a video's response phase (from its offset Flip to the
  post-fixation) a small black filled triangle on each side of the
  fixation, pointing left and right, reminds the participant to answer
  (black like the fixation's dot, a smaller luminance change than white on
  the gray background, and distinct from the white diagonal lines).
  Blanks show none. New settings `stimulus.fixation.response_arrow_size_deg`
  (0.2, length and base width), `response_arrow_offset_deg` (0.4, centre to
  centre) and `response_arrow_rgb255`; each arrow must stay outside the
  fixation's surround. On the Windows test laptop at 60 cm they are about
  13 px, centred 26 px from the fixation. Timing is unchanged: the arrows
  are drawn on the response-phase fixation frames.

## 2026-12-14 — Answers only after the video; an answer ends the response phase

- Protocol change: the answer window is now the response phase only, from
  the offset Flip of the video (or blank) to the post-fixation. Presses
  during the video are logged as `video_judgment` events but send no
  trigger and are not scored (`early_presses`). The instruction now says to
  press after the movie ends.
- `protocol.video_response_s` grows from 1.5 to 2.0 s and is now a timeout:
  a video's first answer ends its response phase at the next refreshes and
  the post-fixation follows at once, with no feedback (the `response_end`
  event says "Answered"). A video without an answer after 2 s gets the red
  no-answer dot in the post-fixation, as before. Trials are therefore
  3.7-5.7 s long and the run is shorter when answers are fast; onsets and
  their triggers are unaffected, since the next movie still loads in the
  1.0 s pre-fixation. Blanks need no answer: their response phase always
  runs the full 2 s, and their presses are triggered and recorded, not
  scored.
- Scoring: `rt_s` is now timed from the video's offset (the window's
  start); `*_judgments.tsv` gains `window_start_getsecs` and
  `early_presses`, and the terminal block counts presses during a video.
- Tests: the runtime tests of the response phase were not running (they
  sat in a private methods block); they now run, with new ones for the
  window and for an answer ending the phase.

## 2026-12-12 — Fixed 60 cm viewing distance

- New `display.viewing_distance_cm: 60`. The movie (and the memory pictures
  and the fixation) is now sized so that it covers `stimulus.target_size_deg`
  (14.42 x 8.14 deg) at 60 cm: 2 x 60 x tan(angle/2) cm per axis (15.18 x
  8.54 cm), converted to pixels with the site's `display.screen_size_cm` and
  `resolution_px`. On the Windows test laptop that is 941 x 529 px instead of
  the full 1920 x 1080 window. Before, the movie filled the window and the
  run dialog only suggested a distance.
- The run dialog shows the fixed distance and the movie's angle and size on
  the screen. A run refuses to start if the movie would not fit the screen.
  Without `display.screen_size_cm` the movie fills the window, with a
  warning in the dialog and in MATLAB; a Debug window (not full screen) is
  also filled. `viewing_distance_cm: null` restores the window fit.
- The distance can be changed per run: the run dialog has a Distance field,
  preset from the site (60 cm by default), and its movie-size line follows
  the value entered; from the command line, `'ViewingDistance',cm`. The
  distance used is saved in the resolved config and the manifest.

## 2026-12-12 — Forward/backward judgment in the video task

- In the video task (and the practice task) the participant judges each
  movie as forward or backward: the right arrow for forward and the left
  arrow for backward by default, set by `input.video_forward_key` and
  `input.video_backward_key`. The instruction screen names the keys set.
  Presses are read with the existing keyboard queue on every refresh and
  logged as `video_judgment` events.
- Protocol change: a response phase of fixation, `protocol.video_response_s`
  (1.5 s), follows every video and blank before the post-fixation, which
  grows from 0.1 to 0.2 s, so each trial lasts 5.2 s instead of 3.6 s and
  the answer window is 4.0 s. The offset Flip opens the
  `response` phase, and a `response_end` event marks the post-fixation
  start. The hidden movie before trial 1 now ends one response phase plus
  one post-fixation before the initial fixation ends.
- After the run, each press goes to the last onset before it: the first
  press in a video's answer window (onset to the end of the response phase)
  is that video's answer; later presses, presses after the window and
  presses during blanks are counted but not scored. The terminal prints a
  VIDEO JUDGMENT PERFORMANCE block with the accuracy (overall, forward,
  backward) and the median RT; the manifest saves it as `video_judgment`,
  and `*_judgments.tsv` has one row per trial (a blank's row records its
  presses, unscored).
- No-answer feedback: when a video's answer window ends without a judgment
  key, a red dot (`stimulus.fixation.no_response_dot_diameter_deg`, 0.09135,
  half the surround; `no_response_dot_rgb255`) covers the fixation's centre
  during that trial's post-fixation, logged as a `no_response_feedback`
  event. Presses still queued are read just before that frame is drawn.
  Blanks need no answer and get no dot.
- Response triggers: every judgment key press inside a video's or blank's
  answer window (onset to the end of the response phase) sends a trigger
  with every backend; presses outside any window send none. Blank presses
  are triggered and recorded, never scored: the WAV pulse `TrigN16.wav` (new `markers.waveforms`
  entry `video_response`, shared by both directions) and, with serial or
  both, a byte `video_response_forward` 8 or `video_response_backward` 9
  (new entries in `markers.serial.codes`). It goes out when the press is
  read, at the next refresh. A WAV pulse that could overlap a booked pulse
  is booked just after it (flagged `response_moved_after_booked_pulse`); a
  byte waits while another code is on the lines until they have been 0 for
  2 ms. Onset triggers never wait for a response. Each `video_response` row
  in the markers file has the press time and the trigger times, the serial
  summary prints the press-to-byte delay, and the judgment event names its
  row. A failed response trigger is logged and does not stop the run.
- Movie and blank offsets no longer send a trigger, and the
  `markers.video_offset_enabled` switch is gone; offsets are still logged
  with their actual Flip times. `TrigN16.wav`, which offsets used, now marks
  responses. The serial codes `video_offset` (5) and `blank_offset` (6) are
  removed. Older runs with offset triggers still load and analyse as before.

## 2026-11-12 — Hidden movie in blanks and before trial 1

- Design change for the video task with native playback: every blank
  trial loads, decodes and draws the run's first scheduled movie like a
  video trial, and the end of the initial fixation does the same before
  trial 1 (one video duration, ending one post-fixation before the baseline
  ends). The background is painted over the movie before each Flip, so the
  screen and the photodiode show a normal blank or fixation. Blanks also
  load the next movie during their pre-fixation, like video trials. There
  is no setting for it. Blank identity, triggers, the schedule, trial counts
  and durations are unchanged.
- Why: on the Windows test laptop, a video onset that followed several
  seconds without movie playback (the first video after a blank, and
  sometimes trial 1) lit up about one refresh sooner after its Flip than the
  other videos, while triggers and Flips stayed on plan. Giving every video
  trial the same movie loading, and changing the screen on every fixation
  frame (a temporary corner-square test), did not remove the difference.
  With the hidden movie in blanks, the first videos after blanks lit up
  23.0 ms after their Flip, the same as the other videos (10.5 ms without).
- Logs: blank frames carry the hidden movie's frame details, the blank's
  preparation and onset events name it, the initial fixation's
  `hidden_movie_start`/`hidden_movie_end` events mark its playback, and the
  manifest's `display_timing.hidden_blank_movie` records it.

## 2026-11-11 — Serial (COM port) trigger backend

- `markers.backend: serial` sends one code byte per event to
  `markers.serial.port` (for example `COM3`, a BioSemi USB trigger
  interface) through IOPort, with the bytes in `markers.serial.codes` (run
  start 1, run end 2, video onset 3, blank onset 4, video offset 5, blank
  offset 6, fixation onset 7 by default). A marked event is armed when
  planned; after the event's `Screen('Flip')` returns, the byte is written
  at the time the WAV pulse would start (`timing: wav`, default), so both
  backends mark the same moment, or at once (`timing: flip`). A Flip later
  than that time is flagged `serial_after_planned_time`. The lines return
  to 0 `reset_after_s` (10 ms) after each code and before the next one, so
  repeated events stay separate. Q before the Flip cancels the armed event
  and nothing is sent. The markers file gains a
  `serial_code` column; `audio_start_getsecs` holds the IOPort write time
  for serial runs, so the offset summary, PDF and trial QC apply unchanged.
  The manifest records `trigger_serial` (port, settings, codes).
- `markers.backend: both` sends the WAV pulse and the serial byte for every
  event, the byte at the WAV pulse's planned start, to compare the two in
  one recording. The markers file adds `serial_write_getsecs`,
  `serial_status` and `serial_qc_flags`; after the run the terminal prints
  serial − WAV planned start, serial − WAV reported start and serial −
  Flip.
- `analyze_aot_ephys_photodiode` reads BioSemi BDF recordings: the
  photodiode channel (`"Photo"` by default) and the serial bytes on the
  `Status` trigger lines (bits 1-8, `'StatusMask'` for others). Each byte is
  paired with its logged write time (`serial_write_getsecs`), also in a
  `both` run, and its code is checked against the logged `serial_code`. A
  sample caught while the lines change (a 2 before a 3) belongs to the code
  beside it. `'TriggerSource'` (`wav` or `serial`) says which output an
  analog trigger channel recorded; a serial run expects positive pulses of
  one class and no fixed width.
- The offset summary and PDF now say "trigger start" rather than "audio".

## 2026-11-11 — Photodiode measurement script

- New `analyze_aot_ephys_photodiode(recording, sub, ses, run[, rec])` for the
  physical timing check. The run is named as for `run_aot_ephys` and its
  output folder found under the site's output root (newest date unless
  `'Date'`), or given as a folder path. From one recording of the trigger
  output and a photodiode over the patch (WAV, CSV/TSV or a struct), it
  detects the trigger pulses,
  matches them to the run's logged pulses (clock offset and drift fitted;
  missing, extra and ambiguous pulses listed), checks polarity and amplitude
  class, pairs each movie onset with the rising edge of its flash, and
  prints a `PHOTODIODE TIMING` block: median, SD, range, P95 and drift of
  trigger edge − photodiode edge, and how long after the logged Flip time
  the light appeared. It writes `<run>_photodiode_onsets.tsv`,
  `<run>_photodiode.json` and `<run>_photodiode.pdf` into the run folder.
  Unpaired onsets stay unknown. See `docs/trigger_timing.md`, section 9.

## 2026-11-03 — Memory performance after the run

- A memory run now prints the participant's performance when it ends (also
  after Q): pictures shown and answered, yes/no counts, accuracy, hits, false
  alarms, d' (log-linear correction) and median RT. The values are saved in
  the manifest as `memory_performance`.
- Saved memory schedules are scored without an answer file: a picture is
  "seen" (Y) when its clip was in one of that session's saved video
  schedules. This reproduces all 72 archived answer files. The video
  schedules used are listed in the resolved config (`answer_schedules`) and
  copied with the run's sources. An explicit `'Answers'` TSV still takes
  precedence; a custom schedule without one stays unscored.

## 2026-11-03 — Originals optional on a run computer

- Native runs play only the prepared copies, so they no longer require the
  original videos: `paths.video_root` (and `paths.practice_video_root`) may
  be empty or lack files. The manifest records `media[].original_present`;
  the size of a missing original stays unknown. The frames backend still
  needs the originals.
- Without an original folder, `verify_aot_ephys_media` for a schedule or
  `('Task','practice')` checks the copies only and says so.
  `prepare_aot_ephys_native_media` stops before converting if any original
  is missing.

## 2026-11-03 — Practice task

- New task `practice` (`'Task','practice'`, or Task practice in the dialog,
  which then fixes Run at 1). It is the video task with one schedule shared by
  all subjects, `config/runs/practice/practice_videos.yml`: sixteen clips from
  the practice set, eight forward (`S_`) and eight backward (`R_S_`), each clip
  in one direction only and shown once, plus 3 blanks, 19 trials. At most two
  videos in a row share a direction, and blanks are never first or last.
  It needs no schedule set or subject-map entry. Output is `…_task-practice`; `run_identity.task`
  records the task for every run.
- New site settings `paths.practice_video_root` for the practice clips and
  `playback.practice_native_media_root` for their copies, both kept apart from
  the main video folders; only the practice task needs them.
  `prepare_aot_ephys_native_media('Task','practice')` and
  `verify_aot_ephys_media('Task','practice')` handle just those sixteen clips,
  in the practice copy folder.
- The "native map missing" error names the folder it looked in.
- `playback.max_texture_bytes` is now 1.25 GiB (was 1 GiB), so the next
  1280 x 720, 60 fps practice clip can be prepared during the current one
  (two need 1.11 GB). Main videos are unaffected (two need 1.01 GB).
- A run that stops while loading, before audio and EyeLink are set up (for
  example with missing playback copies), no longer prints three "Dot indexing
  is not supported" cleanup warnings before its error.

## 2026-11-01 — Memory task fixes Run at 1 in the dialog

- All memory schedules are saved as run 1 of their session, so choosing the
  memory task in the run dialog sets Run to 1 and greys it out; switching
  back to video restores the previous run number. The command line is
  unchanged.

## 2026-10-31 — Approved photodiode patch may cover the movie

- With `photodiode.approved_placement: true` the photodiode patch may now
  cover part of the stimulus, such as a corner of a full-window movie. Before,
  any overlap stopped the run (`ephys:PhotodiodeOverlap`), so with movies that
  fill the window no rectangle was possible. An unapproved overlap still stops
  it, and the patch must still lie inside the window.
- The photodiode settings are commented in `config/experiment.yml` and
  described in `docs/configuration.md`.
- Verified 250 unit tests on MATLAB R2022b Update 10.

## 2026-10-28 — Overwrite also needed for runs recorded on an earlier day

- A run name that already has an output folder from an earlier day now stops
  before it starts, like one from today, unless Overwrite is given (dialog
  checkbox or `'Overwrite',true`). Before, the dialog only warned and the
  command line went ahead silently. With Overwrite the new recording goes into
  today's folder; the earlier folder is left as it is (a folder from today is
  still renamed `_replaced-<time>`). The manifest lists the earlier dates in
  `run_output.earlier_dates`.
- In the dialog a ticked Overwrite applies only to the run shown when it was
  ticked; changing subject, session, run or task clears it.
- Verified 249 unit tests on MATLAB R2022b Update 10.

## 2026-10-28 — Shorter refresh calibration at window open

- The refresh-interval measurement after `Screen('OpenWindow')` now stops once
  it has 100 samples with a spread below 0.2 ms (PTB's default target was
  0.05 ms), still with a 10 s timeout. On the Windows test laptop the spread is
  usually 0.1-0.2 ms, so the old target often ran the full 10 s (about 600
  samples) behind the PTB start-up screen, without changing the result: runs
  measured 60.011-60.012 Hz with 100 or 600 samples. The display check
  (spread up to 1 ms, 60 +/- 2 Hz) is unchanged.

## 2026-10-28 — Fixation in degrees, as in the original Python task

- `stimulus.fixation` is now set in degrees of visual angle in
  `config/experiment.yml`: gray surround 0.18270° with a raised-cosine edge
  over its outer 30% (PsychoPy `raisedCosine`, `fringeWidth = 0.3`), black dot
  0.03654°, and two white 0.00788° lines at 45° and 135°. It stays at the
  window (movie) centre.
- The specification's 0.00788° white outline around the dot is optional:
  `outline_width_deg` is 0 (no outline) by default.
- Drawing order: surround, lines, then the dot (and outline, if set). The
  specification draws the lines last, but at a few pixels across they hide
  most of the black dot, which then looks white.
- `ephys.fixationGeometry` converts the angles to pixels from the movie's
  pixel width and `stimulus.target_size_deg` (the viewing distance at which the
  movie has its target angle), so they hold on any screen without per-site
  pixel values: on a 1920-pixel movie 24.20, 4.84 and 1.04 px. Surround and
  dot are 8 x 8 supersampled textures made at window open and drawn
  pixel-aligned; the lines are anti-aliased (`DrawLines`, smooth) with alpha
  blending enabled only for the fixation. The manifest saves the pixel
  geometry and the driver's smooth-line width range as `fixation`.
- Removed `dot_radius_px`, `surround_diameter_px` and `line_width_px`; site
  files that still set them stop with an unknown-field error.
- Verified 248 unit tests on MATLAB R2022b Update 10.

## 2026-10-28 — 60 Hz default refresh rate

- `display.expected_refresh_hz` in `config/experiment.yml` is now 60 (was 120),
  the rate of both current sites. A site with another rate sets it in its site
  file. Verified 243 unit tests on MATLAB R2022b Update 10.

## 2026-10-28 — Viewing distance for the target movie size

- New `stimulus.target_size_deg` in `config/experiment.yml`, default
  `[14.42, 8.14]` degrees, and new `display.screen_size_cm` (visible picture
  width and height in cm, default `null`) for the site file.
- `ephys.viewingDistance` computes the eye-to-screen distance at which the
  fitted movie (window fit with `movie_scale`, at the target's aspect) has the
  target angle: one distance per axis from the movie's size in cm, and their
  mean. If the measured screen aspect differs from the resolution's, the angle
  at that distance is reported as well.
- The run dialog (560 × 360 px) starts with a site row: a dropdown of
  `config/site.*.yml` (the site in `active_site.yml` preselected and marked
  "(active)"), then that site's screen size, resolution and refresh rate, the
  viewing distance in bold (or a request for `display.screen_size_cm`), and a
  warning when it is not approved for acquisition. Subject, session, run, task
  and Overwrite follow after a gap. Choosing another site and pressing Start
  writes it to `active_site.yml`, keeping its comments; Cancel changes nothing.
  New helpers: `ephys.siteChoices`, `ephys.setActiveSite`,
  `ephys.siteSummary`, `ephys.siteSummaryText`.
- The manifest saves the viewing distance as `viewing`. Invalid sizes stop a run
  in `validateConfig` (`ephys:ScreenSize`, `ephys:TargetSize`); the dialog
  shows them in red.
- Verified 243 unit tests on MATLAB R2022b Update 10.

## 2026-10-28 — No video hashing at run start

- A native video run no longer computes the SHA-256 of original videos and
  native copies before opening the window. It still requires each JSON map to
  be valid and each native copy to exist (`ephys:NativeMediaMissing`). Changed
  bytes are no longer detected at run start (`ephys:NativeMediaChanged` is gone).
- In the manifest, `media.sha256` is empty for native videos and the
  `native_sha256` field is no longer written; `native_map.source_sha256` and
  `native_map.sha256` are the values recorded at preparation, not checked
  during the run. Memory pictures and the legacy frames backend are still
  hashed; configuration files and trigger WAVs are hashed as before.
- New `verify_aot_ephys_media` checks originals and copies against their maps
  outside a run: all MP4s of the selected site, or one saved schedule with
  `(sub,ses,run)`. It reports `map_missing`, `map_invalid`, `original_missing`,
  `original_changed`, `native_missing` and `native_changed`, warns if any are
  found and needs neither FFmpeg nor Python.
- The all-videos mode of `prepare_aot_ephys_native_media` and the new check
  skip hidden files such as macOS `._name.mp4` sidecars.
- On the Windows test laptop, the run-start media check for run 8 (67 videos)
  fell from 12.3-13.5 s to 0.1-0.2 s. `verify_aot_ephys_media(1,1,8)` took
  12 s and found all 67 videos matching their maps.
- Verified 231 unit tests on MATLAB R2022b Update 10.

## 2026-10-27 — Cheaper trigger polling

- `WavTriggerBackend` still reads the master and slave status on every poll,
  but passes a receipt to the marker table only when it changed. Before, a
  pending reservation rewrote its marker row on every poll, about four times
  per refresh, through the whole pre-fixation and final fixation. Polling also
  no longer rebuilds the empty receipt template. Marker rows, timeouts,
  completion and Q cancellation are unchanged.
- In the last run on the Windows test laptop, refreshes with a pending
  reservation took a median 8.5-8.9 ms of MATLAB work against 3.1-3.3 ms
  without one. Benchmark of `TriggerOutput.poll` with a fake audio device on
  the same laptop: 544 to 157 us per poll with a pending reservation (about
  103 us of it is the fake device; a real status call takes about 17 us), and
  47 to 6 us per poll without one.
- In the next full run on that laptop, median MATLAB work per refresh fell
  from 8.5 to 4.5 ms in pre-fixation and from 8.9 to 3.9 ms in final fixation.
- Verified 227 unit tests on MATLAB R2022b Update 10.

## 2026-10-27 — Trigger offset QC relative to the run median

- The trial QC counts a trigger offset as a sync issue only when it differs
  from the run's median offset by more than `markers.wav.max_sync_error_s`
  (2 ms). A constant offset is no longer an issue; before, every offset
  beyond ±2 ms of zero (`sync_status` `out_of_tolerance`) was. The failure
  states `failed`, `late` and `missing_timestamp` still count. The median
  uses the same triggers as the offset PDF, including run start and run end;
  without any observed pair it is unknown and no offset is judged.
- New fields: `trial_qc.tsv` `max_abs_delta_from_run_median_s`;
  manifest `run_qc.audio_visual_median_s` and `run_qc.audio_sync_issue_count`.
  `sync_status` in the markers file is unchanged (relative to zero).
- The console summary and the PDF header also give the number of triggers
  more than 2 ms from the median, beside the count beyond ±2 ms of zero.
- Re-running the QC on the saved steady-mode run from the Windows test laptop
  (median +7.695 ms): timing anomalies fall from 84 trials to 6, all with
  missed deadlines; the largest trial distance from the median is 1.833 ms.
- Verified 225 unit tests on MATLAB R2022b Update 10.

## 2026-10-27 — Steady onset mode

- New setting `display.steady_flip` (video task), `true` by default in
  `config/experiment.yml`; a site file can set `false`. When `true`, fixation
  is refreshed on every grid slot up to each WAV-marked onset (video, blank
  and run end) instead of holding the drawn onset frame, so the display
  pipeline is in the same continuous state at every onset. The WAV is
  reserved as soon as the onset slot is known, before the refresh stream; the
  onset uses the same prediction and Flip request rule as held mode
  (`false`), which was the only behaviour before this change.
- The manifest records `display_timing.onset_flip_mode` (`held` or `steady`);
  steady onsets have `submission_mode` `steady_direct`.
- On the Windows test laptop the refresh stream was continuous after loading
  (80 of 84 trials in a full steady run), and the software offsets did not
  separate the modes (video onsets +7.44 ms held vs +7.71 ms steady, SD
  0.34 vs 0.33 ms). docs/trigger_timing.md describes how to compare them with
  a photodiode.
- Verified 222 unit tests on MATLAB R2022b Update 10, including steady-mode
  Session runs on a simulated display (continuous refresh, onset slot, Q after
  the reservation, run end and the Mac external-backend wait).

## 2026-10-26 — First version of aot_ephys

New repository. The earlier development history is kept outside it.

- Presents saved video (forward, reverse, blank) and memory schedules with
  named analog WAV triggers (PsychPortAudio, 48000 Hz, channel 2), per-Flip
  timing logs, event and marker logs, and post-run QC with a trigger-offset PDF.
- `run_aot_ephys()` opens a dialog for subject, session, run, task and
  Overwrite, with a live preview of the output folder and schedule.
- Subject labels: numbers are zero-padded to three digits (`sub-003`) and use
  their own schedule set; letters-and-digits names take theirs from the
  untracked `config/subjects.local.yml`.
- Each run is saved in `<output_root>/<yyyy-mm-dd>/<run_id>`. Overwrite
  renames an existing same-day folder to `_replaced-<HHMMSS>`; nothing is
  deleted, and a refused repeat never writes into an existing recording.
- Onset and offset pulses are scheduled from the Session's logged Flip
  timeline, so each pulse keeps a fixed relation to its frame request.
- Fixation and blank refreshes follow a fixed onset + n × IFI grid; the
  initial-fixation refresh guard stops a run before the first trial when the
  display loop presents too few refreshes.
- Pressing Q saves the observed part as aborted, attempts the one run-end
  pulse and prints a "Run stopped with Q." banner instead of an error.
- Timeline and trigger logs use bounded-write chunked storage, so the first
  run in a fresh MATLAB session keeps the full refresh rate.
- Verified 216 unit tests on MATLAB R2022b Update 10.

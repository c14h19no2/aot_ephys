# Running the experiment

## Start on a configured computer

Change MATLAB's current folder to the project and run the experiment:

```matlab
cd('C:\path\to\aot_ephys');
run_aot_ephys();
```

The current folder is what lets MATLAB find `run_aot_ephys` and `+ephys`; the
bundled YAML library is added to the path when configuration is first read.

## Set up a new computer

Run `setup_aot` only on a new computer, or when Psychtoolbox is not on the
MATLAB path:

```matlab
setup_aot();                                            % New computer.
setup_aot('PsychtoolboxPath','C:\path\to\Psychtoolbox'); % Also add PTB.
```

Setup adds the project and YAML paths for the current session only, creates
missing local configuration files and preserves existing site/selector edits.
It does not open the display or audio device, convert media, or save the
global path.

Edit `config/site.local.yml` for this computer:

- `paths.video_root`: original movies. Needed to prepare copies and to check
  originals; a run computer can leave it empty (see below).
- `playback.native_media_root`: prepared MP4/JSON pairs.
- `paths.practice_video_root` and `playback.practice_native_media_root`: the
  practice clips and their prepared copies, in separate folders, when using
  the practice task.
- `paths.output_root`: recordings; each run gets a new directory inside a
  folder named after the collection date (`yyyy-mm-dd`).
- `paths.picture_root`: memory pictures, when using the memory task.
- Display index, resolution, refresh reference, and fixation geometry.
- Audio device and `markers.wav.output_channel` (default 2), or
  `markers.backend: serial` with `markers.serial.port` (for example `COM3`)
  to send one code byte per event to a USB-to-TTL box instead.
- The site acquisition approval field, after the site's setup has been reviewed.

The common experiment timing stays in `config/experiment.yml`. The current
initial/final baselines are 5 s each; each video/blank has 1.0 s pre-fixation,
2.5 s stimulus, a response phase of up to 2.0 s (it ends at a video's answer)
and 0.2 s post-fixation. Read the YAML for the current values.

## Prepare media once

Native experiment playback needs MATLAB, Psychtoolbox and verified MP4/JSON
pairs. FFmpeg, ffprobe and Python are used only on the preparation computer:

```matlab
prepare_aot_ephys_native_media();        % All MP4 files in the selected video root.
prepare_aot_ephys_native_media(1,1,8);   % Alternatively, only movies from this run.
```

Preparation preserves original movies. Playback copies retain original
filenames in the configured external directory. Another acquisition computer
can reuse the MP4/JSON pairs without running conversion there. JSON paths are
relocated using the selected site.

A run does not hash video files; it checks only that each map is valid and its
copy exists. After preparing or copying media, or before a session, check that
originals and copies still match the SHA-256 values recorded in their maps.
This needs neither FFmpeg nor Python, and reads every file once:

```matlab
verify_aot_ephys_media(1,1,8);   % Movies of one run (67 files, about 12 s).
verify_aot_ephys_media();        % All MP4 files in the selected video root.
```

It prints each mismatch (`map_missing`, `map_invalid`, `original_missing`,
`original_changed`, `native_missing`, `native_changed`) and warns if any are
found; `results = verify_aot_ephys_media(...)` also returns one row per video.

Runs play only the copies, so a run computer does not need the original
movies: copy the MP4/JSON pairs and leave `paths.video_root` (or
`paths.practice_video_root`) empty. Each original found there is still listed
in the manifest with its size; a missing one is recorded with
`original_present: false` and an unknown size. Without originals,
`verify_aot_ephys_media(1,1,8)` or `verify_aot_ephys_media('Task','practice')`
checks the copies only; preparation and the all-videos check need them.

The practice clips (`paths.practice_video_root`) need playback copies too.
They are kept apart from the main videos: their copies go into their own
folder, `playback.practice_native_media_root` (for example
`…\aot_movie\derived_media\practice_native`), never into
`playback.native_media_root`. Prepare and check only the sixteen clips of the
practice schedule:

```matlab
prepare_aot_ephys_native_media('Task','practice');
verify_aot_ephys_media('Task','practice');
```

## Practice before the first session

The practice task presents the shared schedule
`config/runs/practice/practice_videos.yml` exactly like a video run (baselines,
fixation, triggers and logs): sixteen clips, eight forward (`S_`) and eight
backward (`R_S_`), each shown once, plus 3 blanks: 19 trials, about 80 s
after Space. Every subject uses the
same order, and no schedule set or subject-map entry is needed. Choose Task
`practice` in the dialog (Run is then fixed at 1), or:

```matlab
practiceOut = run_aot_ephys(1,1,1,'Task','practice');
```

The output is named `…_task-practice`, and its manifest records
`run_identity.task` as `practice`. To use other clips, edit the YAML and
prepare their playback copies.

## Start a run

```matlab
videoOut = run_aot_ephys();         % Dialog: subject, session, run, task, Overwrite.
videoOut = run_aot_ephys(1,1,8);
videoOut = run_aot_ephys(1,1,8,2);  % Another recording of the same schedule.
videoOut = run_aot_ephys('patientname',1,8);
memoryOut = run_aot_ephys(1,1,1,2,'Task','memory');
practiceOut = run_aot_ephys(1,1,1,'Task','practice');
```

Subject, session and run choose the saved schedule. A numeric subject is
zero-padded to three digits (`sub-003`) and uses its own schedule set; a name
such as `patientname` (`sub-patientname`; letters and digits only, since
underscores separate the parts of the output name) must be listed in the local
`config/subjects.local.yml`, which maps labels to schedule sets. The optional
fourth ID only labels the output recording. Output goes to
`<output_root>/<yyyy-mm-dd>/<name>`. If the same name already has an output
folder, today or on an earlier day, the run stops before it starts, unless
`'Overwrite',true` (or the dialog checkbox) is given. A folder from today is
then renamed `<name>_replaced-<HHMMSS>` and kept; folders from earlier days are
left as they are, and the new recording goes into today's folder. The manifest
lists those earlier dates in `run_output.earlier_dates`.
The return value is the output directory. Schedules are stored in
[`config/runs`](../config/runs/README.md), inside this repository.

The first row of the dialog chooses the site: every `config/site.*.yml` except
the example, with the one in `config/active_site.yml` preselected and marked
"(active)". Under it the dialog shows that site's screen size, resolution and
refresh rate. The Distance row is the eye-to-screen distance for this run,
preset from the site (`display.viewing_distance_cm`, default 60 cm); change
it to the distance you seat the participant at. Under it, in bold, the dialog
shows the movie's angle and size on the screen at that distance, updated as
you type. The movie is sized to be `stimulus.target_size_deg` (14.42 ×
8.14°) at that distance, so `display.screen_size_cm` must be measured with a
ruler in the site file (see [configuration](configuration.md)); without it
the movie fills the window and the dialog warns. From the command line the
same is `'ViewingDistance',cm`.
A site that is not approved for acquisition is flagged there. If you choose
another site, Start writes it to `config/active_site.yml` (comments are kept),
so this and later runs use it; Cancel changes nothing.

Below that, enter subject, session, run, task and Overwrite as before. The
memory test has one schedule per session, saved as run 1, and practice has one
shared schedule, so choosing the memory or practice task sets Run to 1 and
greys it out (switching back to video restores the previous run). The dialog shows the output path and schedule while you
type, and enables Start only for a valid request. Labels appear in folder names and manifests; use
study codes rather than real names.

Loading precedes the Space instruction screen. After Space, the video task
presents the initial baseline, the saved sequence once, the final baseline and
the run-end event. Blank slots share video onset waveforms. Q aborts and saves
the observed portion; after a run starts, it also attempts exactly one run-end
waveform. Q before Space emits no run-boundary waveform. Q is not an error:
`run_aot_ephys` prints a short banner ("Run stopped with Q.") and returns the
output folder, with status
`"aborted"` as its optional second output. J/K are the memory
yes/no keys. In the video task (and practice) the participant judges each
movie: the right arrow for forward and the left arrow for backward by default
(`input.video_forward_key` / `video_backward_key`; the instruction screen
names the keys set).

After a video run (also one stopped with Q), the terminal shows the
judgments, for example:

```text
==============================================================================
 VIDEO JUDGMENT PERFORMANCE
==============================================================================
Keys: RightArrow = forward, LeftArrow = backward. Answer window: up to 2.0 s after each video (response phase).
Videos: 72 shown, 71 answered, 1 not answered; median RT 0.64 s from video offset.
Accuracy 87.3% (62/71 answered); 86.1% counting unanswered videos as wrong.
Forward 88.9% (32 of 36 shown), backward 85.7% (30 of 36 shown).
==============================================================================
```

Answers count only after the video. Each video is followed by a response
phase of fixation, the answer window, of up to 2.0 s
(`protocol.video_response_s`), then the 0.2 s post-fixation. The first
judgment key in the response phase is that video's answer: the response
phase ends at the next refresh and the post-fixation follows at once, with
no feedback, so trials are shorter when answers are fast. During a video's
response phase a small black arrow on each side of the fixation reminds the
participant to answer (`stimulus.fixation.response_arrow_*`); blanks show
none. Every press in
the window sends a response trigger, and so does every press in a blank's
response phase: blanks need no answer, so theirs always lasts the full
2.0 s and their presses are recorded and triggered, not scored. Presses
during the video are logged only, with no trigger, and counted as early;
later presses in a window and presses in blanks are counted but not scored.
When a video's response phase times out without an answer, a red dot covers
the fixation's centre during the post-fixation
(`stimulus.fixation.no_response_dot_*`; event `no_response_feedback`). The summary is saved in the manifest as
`video_judgment`, and one row per trial (blanks unscored) in
`*_judgments.tsv`.

After a memory run (also one stopped with Q), the terminal shows the
participant's performance, for example:

```text
==============================================================================
 MEMORY PERFORMANCE
==============================================================================
Memory: 360 pictures shown, 360 answered (yes 175, no 185); median RT 0.84 s.
Accuracy 81.4% (293/360). Hits 152/180 (84.4%), false alarms 26/180 (14.4%), d' 2.07.
Answer key: "seen" = clip shown in this session's 10 video runs (saved schedules).
==============================================================================
```

A picture is "seen" (Y) when its clip was in one of that session's saved
video schedules, `config/runs/main/…_sub_XX_ses_YY_run_*.yml`; clips from
earlier sessions count as not seen. This reproduces every archived answer
file. An `'Answers'` TSV, if given, is used instead; a custom memory schedule
without one is not scored ("Accuracy unknown"). Only answered pictures are
scored, and d' uses the log-linear correction. The same values are saved in
the manifest as `memory_performance`, and each response's expected answer and
correctness in the events TSV.

Device initialization, initial video loading and the Space wait run at normal
scheduling priority. After Space, a non-Debug run raises priority before the
run-start event; completion and abort cleanup return it to normal. This startup
order supports cold video-engine initialization on Windows without first
running a separate movie experiment.

At the end of the initial baseline, the refresh guard checks that the display
loop presented at least `display.refresh_guard_min_fraction` (default 90%) of
the baseline's refreshes. If not, the run stops before the first trial with a
`ephys:RefreshGuard` message, the output is saved as aborted and one run-end
waveform is attempted. Before repeating with a new recording number (or with
Overwrite, which keeps the aborted folder under a `_replaced` name), close
screen sharing or remote-control tools and other demanding programs, use the
intended display mode and mains power, and confirm the PTB sync test passes.

Full input documentation is in [run_arguments.md](run_arguments.md).

## Change screens/sites

Create another local file such as `config/site.lab.yml`, then edit the local
selector `config/active_site.yml`:

```yaml
site_file: site.lab.yml
```

Its relative paths resolve from the selector's directory. An explicit
`'Site',sitePath` overrides the selector for one call. The configuration merge
order is common experiment, selected site, and Debug overrides when enabled.
The example site is a setup template. Video/image geometry preserves aspect
ratio and fits the actual window; any unused area uses the gray background.

## Debug and inspect output

```matlab
out = run_aot_ephys(1,1,8,3,'Debug',true,'DebugSkipSyncTests',true);
timeline = ephys.reconstructTimeline(out);
disp(timeline.trials)
```

Debug uses a smaller window and shorter trial phases, retaining shared baseline
durations. It still requires the selected movies unless a debug schedule is
explicitly used. Recoverable timing/decoder QC findings are recorded and the
schedule continues. See [output records and QC](log_format.md).

After updating loaded MATLAB classes, finish the current run, then execute
`clear classes; rehash` before the next run. Keep the computer unlocked during
display use. Software/driver timing estimates and successful playback do not
constitute physical display/electrical timing measurements.

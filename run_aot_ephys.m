function [outputDir,status] = run_aot_ephys(subject,sessionNumber,runNumber,varargin)
%RUN_AOT_EPHYS Run scanner-free AOT with named WAV triggers and timing logs.
% Default Site comes from config/active_site.yml; explicit Site overrides it.
% out = run_aot_ephys() asks for site, viewing distance, subject, session,
% run, task and Overwrite;
% Start makes the chosen site the one in config/active_site.yml.
% out = run_aot_ephys(sub,ses,run[,recordingNumber],'Name',value,...)
% Example: run_aot_ephys(1,1,8,2) repeats run 8 into a record-02 folder.
% 'ViewingDistance',cm sets the eye-to-screen distance for this run (default:
% display.viewing_distance_cm in the YAML, 60); the movie is sized for it.
% A run name already recorded today or on an earlier day stops unless
% 'Overwrite',true: today's folder is then renamed _replaced-<time>, and
% earlier days' folders are left as they are.
% Output: <paths.output_root>/<yyyy-mm-dd>/sub-001_ses-01_run-08_task-video...
% status is "complete", "aborted" (Q pressed; no error is raised) or
% "cancelled" (dialog closed). Other failures raise an error after saving.
if nargin==0
    choice = ephys.runRequestDialog();
    outputDir = "";
    status = "cancelled";
    if isempty(choice)
        fprintf('Run cancelled before start.\n');
        return;
    end
    [outputDir,status] = run_aot_ephys(choice.subject,choice.session,choice.run, ...
        'Task',choice.task,'Overwrite',choice.overwrite, ...
        'ViewingDistance',choice.viewing_distance);
    return;
end
request = ephys.resolveRunRequest(subject,sessionNumber,runNumber,varargin{:});
p = request.options;
task = request.task;
schedulePath = request.schedule_path;
[config,provenance] = ephys.loadConfig(task,schedulePath, ...
    request.site_path,p.Debug,p.Answers,request.site_selection_path);
config = ephys.applyViewingDistance(config,p.ViewingDistance);
config.run_identity = request.identity;
% A run already recorded on another day also needs Overwrite; its earlier
% folder is left as it is.
earlier = ephys.earlierRecordings(config.paths.output_root,request.collection_date,request.run_id);
assert(isempty(earlier) || p.Overwrite,'ephys:RecordedBefore', ...
    ['%s was already recorded on %s (in %s). Check subject, session and run, ' ...
    'or pass ''Overwrite'',true to record it again (the earlier folder is kept).'], ...
    request.run_id,strjoin(earlier,", "),string(config.paths.output_root));
config.run_output = struct('collection_date',request.collection_date, ...
    'overwrite',p.Overwrite,'replaced_output',"",'earlier_dates',earlier);
if task == "memory"
    if contains(schedulePath,"memory_main_complete")
        config.task.memory_variant = "main_memory_mainexp_complete";
    elseif contains(schedulePath,"memory_main")
        config.task.memory_variant = "archived_memory_main";
    else
        config.task.memory_variant = "explicit_custom_schedule";
    end
end
config.debug_simulated_input_only = p.DebugSimulatedInputOnly;
if p.DebugSkipSyncTests
    config.display.skip_sync_tests = true;
    warning('ephys:DebugSyncOverride', ...
        'PTB synchronization checks are disabled for this debug run.');
end
if p.DebugSimulatedInputOnly
    warning('ephys:DebugSimulatedInput', ...
        'Keyboard input is simulated for this debug run.');
end
ephys.validateConfig(config);
ephys.assertSessionImplementation();
job = ephys.Session(config,provenance,request.run_id,p.Backend);
guard = onCleanup(@() job.close()); %#ok<NASGU>
[outputDir,status] = ephys.runSession(job);
end

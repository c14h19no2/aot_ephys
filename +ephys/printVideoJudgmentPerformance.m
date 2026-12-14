function printVideoJudgmentPerformance(perf)
%PRINTVIDEOJUDGMENTPERFORMANCE Print the forward/backward judgment scores after a video run.
% Separator lines set the block apart for the experimenter.
rule = repmat('=',1,78);
fprintf('\n%s\n VIDEO JUDGMENT PERFORMANCE\n%s\n',rule,rule);
fprintf('Keys: %s = forward, %s = backward.',perf.forward_key,perf.backward_key);
if isfinite(perf.answer_window_s)
    fprintf(' Answer window: up to %.1f s after each video (response phase).',perf.answer_window_s);
end
fprintf('\n');
fprintf('Videos: %d shown, %d answered, %d not answered',perf.presented, ...
    perf.answered,perf.unanswered);
if isfinite(perf.median_rt_s)
    fprintf('; median RT %.2f s from video offset',perf.median_rt_s);
end
fprintf('.\n');
switch perf.status
    case "scored"
        fprintf('Accuracy %s (%d/%d answered); %s counting unanswered videos as wrong.\n', ...
            percent(perf.accuracy),perf.correct,perf.scored,percent(perf.accuracy_all));
        fprintf('Forward %s (%s of %d shown), backward %s (%s of %d shown).\n', ...
            percent(perf.forward_accuracy),count(perf.forward_correct),perf.forward_presented, ...
            percent(perf.backward_accuracy),count(perf.backward_correct),perf.backward_presented);
    case "no_responses"
        fprintf('No forward/backward key was pressed after the videos; nothing to score.\n');
    case "no_known_condition"
        fprintf('No answered video has a forward/backward file name; nothing to score.\n');
    case "no_videos"
        fprintf('No video was shown.\n');
end
if perf.unknown_condition > 0
    fprintf('%d video(s) have no forward/backward file name and are not scored.\n', ...
        perf.unknown_condition);
end
early = 0;
if isfield(perf,'early_presses'), early = perf.early_presses; end
other = early+perf.extra_presses+perf.late_presses+perf.blank_presses+perf.presses_before_first_onset;
if other > 0
    fprintf(['Not scored: %d press(es) during a video, %d repeated within a window, ' ...
        '%d after the window, %d during blanks, %d before the first trial.\n'],early, ...
        perf.extra_presses,perf.late_presses,perf.blank_presses,perf.presses_before_first_onset);
end
if perf.simulated
    fprintf('Responses were simulated (Debug), not from a participant.\n');
end
fprintf('%s\n\n',rule);
end

function text = percent(value)
text = 'n/a';
if isfinite(value), text = sprintf('%.1f%%',100*value); end
end

function text = count(value)
text = 'n/a';
if isfinite(value), text = sprintf('%d',value); end
end

function [perf,trials] = videoJudgmentPerformance(events,config)
%VIDEOJUDGMENTPERFORMANCE Score the forward/backward judgments of a video run.
% [perf,trials] = ephys.videoJudgmentPerformance(events,config) reads the
% run's events: video_onset and blank_onset (onset_getsecs) and the
% video_judgment key presses (input_getsecs, response_type forward or
% backward). Each press belongs to the last onset at or before it. The answer
% window is the response phase: from the offset (the trial's video_offset or
% blank_offset event, else onset + video_duration_s) to the post-fixation
% (its response_end event, else the offset + video_response_s). The first
% press in a video's window is that video's answer, timed from the offset
% (rt_s), and later ones are extra; presses during the video (early), after
% the window (late), during blanks, or before the first onset are counted
% but not scored. An answer is correct when it matches the movie's condition
% (forward/backward, from its file name); a movie of unknown condition is
% not scored. accuracy is correct/answered; accuracy_all counts unanswered
% videos as wrong. trials has one row per video or blank onset, in
% presentation order; a blank's row records its first press in the same
% window, which is never scored (blank_presses counts all of its presses).
perf = struct('status',"",'presented',0,'answered',0,'unanswered',0, ...
    'scored',0,'correct',NaN,'accuracy',NaN,'accuracy_all',NaN, ...
    'forward_presented',0,'forward_correct',NaN,'forward_accuracy',NaN, ...
    'backward_presented',0,'backward_correct',NaN,'backward_accuracy',NaN, ...
    'unknown_condition',0,'median_rt_s',NaN,'extra_presses',0,'early_presses',0, ...
    'late_presses',0, ...
    'blank_presses',0,'presses_before_first_onset',0,'simulated',false, ...
    'forward_key',"",'backward_key',"",'answer_window_s',NaN);
videoSeconds = NaN;
responseSeconds = NaN;
if nargin>=2 && isfield(config,'input')
    perf.forward_key = string(config.input.video_forward_key);
    perf.backward_key = string(config.input.video_backward_key);
end
if nargin>=2 && isfield(config,'protocol') && isfield(config.protocol,'video_response_s')
    videoSeconds = config.protocol.video_duration_s;
    responseSeconds = config.protocol.video_response_s;
    perf.answer_window_s = responseSeconds;
end
row = struct('trial_nr',NaN,'video_file',"",'condition',"",'onset_getsecs',NaN, ...
    'window_start_getsecs',NaN,'window_end_getsecs',NaN,'response',"", ...
    'response_type',"",'response_getsecs',NaN,'rt_s',NaN,'correct',NaN, ...
    'early_presses',0,'extra_presses',0,'late_presses',0);
trials = repmat(row,0,1);
if isempty(events), perf.status = "no_videos"; return; end
type = string({events.event_type});
onsetTime = [events.onset_getsecs];
isOnset = (type=="video_onset" | type=="blank_onset") & isfinite(onsetTime);
onsets = events(isOnset);
[~,order] = sort([onsets.onset_getsecs]);
onsets = onsets(order);
onsetKind = string({onsets.event_type});
offsets = events((type=="video_offset" | type=="blank_offset") & isfinite(onsetTime));
ends = events(type=="response_end" & isfinite(onsetTime));
for k = 1:numel(onsets)
    r = row;
    r.trial_nr = onsets(k).trial_nr;
    r.video_file = string(onsets(k).video_file);
    r.condition = string(onsets(k).condition);
    r.onset_getsecs = onsets(k).onset_getsecs;
    % The answer window is the response phase: offset to post-fixation.
    r.window_start_getsecs = r.onset_getsecs+videoSeconds;
    if ~isempty(offsets)
        mine = offsets([offsets.trial_nr]==r.trial_nr & [offsets.onset_getsecs]>=r.onset_getsecs);
        if ~isempty(mine), r.window_start_getsecs = min([mine.onset_getsecs]); end
    end
    r.window_end_getsecs = r.window_start_getsecs+responseSeconds;
    if ~isempty(ends)
        mine = ends([ends.trial_nr]==r.trial_nr & [ends.onset_getsecs]>=r.onset_getsecs);
        if ~isempty(mine), r.window_end_getsecs = min([mine.onset_getsecs]); end
    end
    if ~isfinite(r.window_start_getsecs), r.window_start_getsecs = r.onset_getsecs; end
    if ~isfinite(r.window_end_getsecs), r.window_end_getsecs = Inf; end
    trials(end+1,1) = r; %#ok<AGROW>
end
isVideo = onsetKind(:)=="video_onset";

presses = events(type=="video_judgment");
if ~isempty(presses)
    pressTime = [presses.input_getsecs];
    presses = presses(isfinite(pressTime));
    [~,order] = sort([presses.input_getsecs]);
    presses = presses(order);
end
for p = 1:numel(presses)
    t = presses(p).input_getsecs;
    perf.simulated = perf.simulated || logical(presses(p).simulated);
    k = find([onsets.onset_getsecs]<=t,1,'last');
    if isempty(k)
        perf.presses_before_first_onset = perf.presses_before_first_onset+1;
    else
        % Recorded on its trial's row; only a video's answer is scored.
        if ~isVideo(k), perf.blank_presses = perf.blank_presses+1; end
        if t < trials(k).window_start_getsecs
            trials(k).early_presses = trials(k).early_presses+1;
            if isVideo(k), perf.early_presses = perf.early_presses+1; end
        elseif t >= trials(k).window_end_getsecs
            trials(k).late_presses = trials(k).late_presses+1;
            if isVideo(k), perf.late_presses = perf.late_presses+1; end
        elseif strlength(trials(k).response_type)>0
            trials(k).extra_presses = trials(k).extra_presses+1;
            if isVideo(k), perf.extra_presses = perf.extra_presses+1; end
        else
            trials(k).response = string(presses(p).response);
            trials(k).response_type = string(presses(p).response_type);
            trials(k).response_getsecs = t;
            trials(k).rt_s = t-trials(k).window_start_getsecs;
            if isVideo(k) && any(trials(k).condition==["forward","backward"])
                trials(k).correct = double(trials(k).response_type==trials(k).condition);
            end
        end
    end
end
videos = trials(isVideo);

perf.presented = numel(videos);
if perf.presented == 0, perf.status = "no_videos"; return; end
answered = strlength([videos.response_type])>0;
perf.answered = sum(answered);
perf.unanswered = perf.presented-perf.answered;
condition = [videos.condition];
known = condition=="forward" | condition=="backward";
perf.unknown_condition = sum(~known);
if perf.answered == 0, perf.status = "no_responses"; return; end
perf.median_rt_s = median([videos(answered).rt_s]);
correct = [videos.correct];
scored = answered & known;
perf.scored = sum(scored);
if perf.scored == 0, perf.status = "no_known_condition"; return; end
perf.status = "scored";
perf.correct = sum(correct(scored));
perf.accuracy = perf.correct/perf.scored;
perf.accuracy_all = perf.correct/sum(known);
for c = ["forward","backward"]
    shown = condition==c;
    perf.(c+"_presented") = sum(shown);
    if any(shown)
        perf.(c+"_correct") = sum(correct(shown & scored));
        perf.(c+"_accuracy") = perf.(c+"_correct")/sum(shown & scored);
    end
end
end

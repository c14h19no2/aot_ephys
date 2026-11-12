function name = blankStandIn(c)
%BLANKSTANDIN Movie played hidden during blanks and before trial 1, or "".
% Part of the video-task design with native playback: blank trials, and the
% end of the initial fixation, play the run's first scheduled movie under a
% background fill, so every video onset follows the same recent decoding and
% drawing work while the screen shows the blank or fixation. "" for other
% tasks, the legacy frames backend and a schedule without movies.
name = "";
if ~isfield(c,'task_kind') || string(c.task_kind) ~= "video" || ...
        ~isfield(c,'playback') || string(c.playback.backend) ~= "native" || ...
        ~isfield(c,'schedule')
    return;
end
movies = c.schedule(c.schedule ~= "blank");
if ~isempty(movies), name = string(movies(1)); end
end

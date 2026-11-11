function [raw,marker] = submitPreparedOnset(requestTime,predictedOnset,reserveFcn,flipFcn,frameReady)
%SUBMITPREPAREDONSET Reserve the marker and immediately dispatch a prepared Flip.
% Drawing, media preparation, prediction and input checks belong before this
% function. Both callbacks use frozen absolute deadlines. The Flip callback
% records its actual Screen call time; a display-specific wait belongs there.
% A Flip callback that accepts a second argument receives the reserved marker,
% so a backend that emits at onset can be released right after the Flip.
    marker = reserveFcn(predictedOnset);
    if nargin(flipFcn) ~= 1
        raw = flipFcn(requestTime,marker);
    else
        raw = flipFcn(requestTime);
    end
    raw.frame_ready_getsecs = frameReady;
end

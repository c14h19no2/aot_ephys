function drawResponseArrows(window, fixation, screenFcn)
%DRAWRESPONSEARROWS The response cue: an arrow left and right of the fixation.
% fixation is ephys.fixationGeometry's result: response_arrow_left_xy and
% response_arrow_right_xy are the triangles' vertices, filled in
% response_arrow_rgb255. Shown during a video's response phase as a reminder
% to answer; nothing is drawn when the arrows are not configured.
if nargin < 3
    screenFcn = @Screen;
end
if isempty(fixation.response_arrow_right_xy)
    return;
end
screenFcn('FillPoly',window,fixation.response_arrow_rgb255,fixation.response_arrow_left_xy,1);
screenFcn('FillPoly',window,fixation.response_arrow_rgb255,fixation.response_arrow_right_xy,1);
end

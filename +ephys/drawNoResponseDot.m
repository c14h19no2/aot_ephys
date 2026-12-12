function drawNoResponseDot(window, fixation, screenFcn)
%DRAWNORESPONSEDOT The no-answer feedback dot over the fixation's centre.
% fixation is ephys.fixationGeometry's result: the dot is centred on
% center_px, no_response_dot_diameter_px across, in no_response_dot_rgb255.
if nargin < 3
    screenFcn = @Screen;
end
radius = fixation.no_response_dot_diameter_px/2;
c = fixation.center_px;
screenFcn('FillOval',window,fixation.no_response_dot_rgb255, ...
    [c(1)-radius c(2)-radius c(1)+radius c(2)+radius]);
end

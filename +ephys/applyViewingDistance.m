function config = applyViewingDistance(config,distanceCm)
%APPLYVIEWINGDISTANCE Set this run's eye-to-screen distance, if one is given.
% distanceCm is the run's 'ViewingDistance' (the run dialog's Distance), in
% cm; [] keeps display.viewing_distance_cm from the YAML (default 60). The
% movie, memory pictures and fixation are then sized for that distance.
if nargin < 2 || isempty(distanceCm), return; end
assert(isnumeric(distanceCm) && isscalar(distanceCm) && isreal(distanceCm) && ...
    isfinite(distanceCm) && distanceCm > 0,'ephys:ViewingDistance', ...
    'ViewingDistance must be a positive distance in cm.');
config.display.viewing_distance_cm = double(distanceCm);
end

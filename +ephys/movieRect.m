function rect = movieRect(config,sourceSize)
%MOVIERECT Fit the complete source to the movie area, preserving its aspect ratio.
% The movie area is the window, or, with display.viewing_distance_cm set, the
% area that stimulus.target_size_deg covers at that distance: 2*d*tan(a/2) cm
% per axis, in pixels through display.screen_size_cm and resolution_px.
% Without a screen size (or target angle) the window is used, and the run
% dialog and the session warn that the distance could not be applied. A
% window that is not full screen (Debug) is also filled: the screen size
% describes the whole display, not the window.
% sourceSize is [width height]; at movie_scale=1 at least one source
% dimension fills the area. Without sourceSize, return the scaled area. All
% rectangles are centered in the window.
resolution = cell2mat(config.display.resolution_px);
resolution = resolution(:)';
area = resolution;
distance = viewingDistanceSetting(config);
if ~isempty(distance) && fullScreen(config)
    screen = numbers(field(config,'display','screen_size_cm'));
    target = numbers(field(config,'stimulus','target_size_deg'));
    if numel(screen)==2 && all(isfinite(screen) & screen>0) && numel(target)==2
        area = 2*distance*tand(target/2).*resolution./screen;
    end
end
sizePx = area * config.stimulus.movie_scale;
if nargin > 1 && ~isempty(sourceSize)
    assert(isnumeric(sourceSize) && isreal(sourceSize) && numel(sourceSize) == 2 && ...
        all(isfinite(sourceSize(:))) && all(sourceSize(:) > 0), ...
        'ephys:MediaGeometry','Source dimensions must be positive finite [width height].');
    sourceSize = double(sourceSize(:)');
    fitScale = min(area ./ sourceSize);
    sizePx = sourceSize * fitScale * config.stimulus.movie_scale;
end
center = resolution / 2;
rect = [center-sizePx/2, center+sizePx/2];
end

function distance = viewingDistanceSetting(config)
% display.viewing_distance_cm, or [] when unset (null).
distance = [];
if isfield(config.display,'viewing_distance_cm') && ~isempty(config.display.viewing_distance_cm)
    distance = double(config.display.viewing_distance_cm);
end
end

function yes = fullScreen(config)
yes = ~isfield(config.display,'full_screen') || isempty(config.display.full_screen) || ...
    logical(config.display.full_screen);
end

function value = field(config,section,name)
value = [];
if isfield(config,section) && isfield(config.(section),name), value = config.(section).(name); end
end

function value = numbers(value)
% YAML lists arrive as cells; null as [].
if iscell(value), value = cell2mat(value); end
value = double(value(:)');
end

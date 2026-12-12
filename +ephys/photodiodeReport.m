function report=photodiodeReport(photodiode,trigger,sampleRate,markers,config,options)
%PHOTODIODEREPORT Pair a run's recorded trigger pulses with its photodiode flashes.
% photodiode and trigger are the two channels of one recording (same clock
% and sample rate). markers is the run's markers table (ephys.readTimelineRows)
% or struct array, and config its resolved configuration (protocol,
% markers.wav, display). options is a struct whose fields are all optional:
% Invert, PhotodiodeThreshold, TriggerThreshold, Window (pairing window in
% seconds, default 0.1), MinOnS (shortest movie-length flash, default half the
% movie), AlignTolerance (default 0.1), RefreshIntervalS, TriggerSource and
% TriggerCodes. TriggerSource says which output the trigger channel recorded:
% "wav" pairs it with the logged WAV audio starts, "serial" with the logged
% serial byte writes (default: "serial" for a run with markers.backend
% serial, otherwise "wav"; a "both" run recorded either one). TriggerCodes
% true means trigger holds the code on digital trigger lines at each sample
% (e.g. a masked BioSemi Status channel): pulses start where a nonzero code
% appears, and each code is checked against the logged serial code.
% For every movie onset, delta_s = trigger edge - photodiode edge: positive
% when the trigger follows the light. picture_after_flip_s is the software
% trigger/visual offset minus delta_s: how long after the logged Flip time
% the light appeared, if the recorded pulse starts at the logged trigger time.
% Nothing is simulated: unpaired onsets keep NaN and are listed as issues.
if nargin<6||isempty(options), options=struct(); end
source=triggerSource(options,config);
serial=source=="serial";
fromCodes=logical(option(options,'TriggerCodes',false));
videoDuration=config.protocol.video_duration_s;
limit=config.markers.wav.max_sync_error_s;
ifi=option(options,'RefreshIntervalS',NaN);
if ~isfinite(ifi), ifi=1/config.display.expected_refresh_hz; end
window=option(options,'Window',.1);
minOn=option(options,'MinOnS',NaN);
if ~isfinite(minOn), minOn=.5*videoDuration; end
photodiode=double(photodiode(:)); trigger=double(trigger(:));
assert(numel(photodiode)==numel(trigger),'ephys:RecordingChannels', ...
    'The photodiode and trigger channels must have the same number of samples.');
edges=ephys.photodiodeEdges(photodiode,sampleRate, ...
    option(options,'PhotodiodeThreshold',NaN),option(options,'Invert',false));
if fromCodes
    pulses=ephys.statusPulses(trigger,sampleRate); triggerThreshold=NaN;
else
    [pulses,triggerThreshold]=ephys.triggerPulses(trigger,sampleRate, ...
        option(options,'TriggerThreshold',NaN));
end
m=markerRows(markers);
issues=strings(0,1);

% Logged pulses: emitted waveforms with a software audio-start estimate, or
% serial bytes with their write time.
emitted=false(numel(m),1);
for k=1:numel(m)
    if serial
        emitted(k)=string(m(k).serial_status)=="complete"&&isfinite(m(k).serial_write_getsecs);
    else
        emitted(k)=any(string(m(k).status)==["complete","failed"])&& ...
            isfinite(m(k).audio_start_getsecs)&& ...
            strlength(string(m(k).cancellation_status))==0;
    end
end
m=m(emitted);
timeField='audio_start_getsecs';
if serial, timeField='serial_write_getsecs'; end
logged=reshape([m.(timeField)],[],1);
[logged,order]=sort(logged);
m=m(order);
alignment=ephys.alignRecordedPulses([pulses.time_s]',logged, ...
    option(options,'AlignTolerance',.1));
triggerTime=nan(numel(m),1);
for k=1:numel(m)
    if isfinite(alignment.recorded_index(k))
        triggerTime(k)=pulses(alignment.recorded_index(k)).time_s;
    end
end
if alignment.missing_count>0
    issues(end+1)=sprintf('%d logged pulse(s) have no recorded pulse.',alignment.missing_count);
end
if alignment.ambiguous_count>0
    issues(end+1)=sprintf('%d logged pulse(s) match several recorded pulses.',alignment.ambiguous_count);
end
if alignment.extra_count>0
    issues(end+1)=sprintf('%d recorded pulse(s) match no logged pulse.',alignment.extra_count);
end

% Waveform recognition: polarity and amplitude class of each matched pulse.
% WAV pulses have two amplitudes and both polarities; serial-driven TTL
% pulses are all alike, so only their polarity (positive) is checked, and
% recorded codes are compared with the logged serial codes.
[pulseClass,classResolved]=amplitudeClasses([pulses.amplitude]');
if serial||fromCodes, classResolved=false; end
waveformCheck=repmat("unmatched",numel(m),1);
for k=1:numel(m)
    index=alignment.recorded_index(k);
    if ~isfinite(index), continue; end
    key=string(m(k).trigger_key);
    expectedPolarity=1; expectedClass="high";
    if ~serial&&(any(key==["run_end","video_offset"])||startsWith(key,"video_response"))
        expectedPolarity=-1;   % TrigN08, TrigN16 (offsets in older runs, responses)
    end
    if any(key==["run_start","run_end"]), expectedClass="low"; end
    if pulses(index).polarity~=expectedPolarity
        waveformCheck(k)="polarity";
    elseif fromCodes&&isfinite(m(k).serial_code)&&pulses(index).code~=m(k).serial_code
        waveformCheck(k)="code";
    elseif serial||fromCodes
        waveformCheck(k)="ok";
    elseif ~classResolved
        waveformCheck(k)="unresolved";
    elseif pulseClass(index)~=expectedClass
        waveformCheck(k)="amplitude";
    else
        waveformCheck(k)="ok";
    end
end
mismatched=sum(waveformCheck=="polarity"|waveformCheck=="amplitude");
if mismatched>0
    issues(end+1)=sprintf('%d pulse(s) have an unexpected polarity or amplitude class.',mismatched);
end
codeMismatches=sum(waveformCheck=="code");
if codeMismatches>0
    issues(end+1)=sprintf('%d recorded code(s) differ from the logged serial code.',codeMismatches);
end
expectedWidth=NaN;
if ~serial
    expectedWidth=median([m.pulse_width_s],'omitnan');
    if ~isfinite(expectedWidth), expectedWidth=100/48000; end
end
widthMedian=median([pulses.width_s]);
% A serial box sets its own pulse width, so only WAV pulses have an expected one.
if ~isempty(pulses)&&isfinite(expectedWidth)&& ...
        (widthMedian<.5*expectedWidth||widthMedian>1.5*expectedWidth)
    issues(end+1)=sprintf('Recorded pulse width %.2f ms differs from the %.2f ms waveform.', ...
        1000*widthMedian,1000*expectedWidth);
end

% Flashes: lit stretches at least minOn long are movies.
segments=edges.segments;
durations=[segments.duration_s]';
flashes=segments(durations>=minOn);
shortFlashes=segments(durations<minOn);
flashStart=[flashes.start_s]'; flashEnd=[flashes.end_s]';
flashUsed=false(numel(flashes),1);
onsetMarkers=find(string({m.event_type})=="video_onset");
blankMarkers=find(string({m.event_type})=="blank_onset");
offsetMarkers=find(string({m.event_type})=="video_offset");

onset=struct('marker_nr',NaN,'trial_nr',NaN,'video_file',"",'condition',"", ...
    'logged_s',NaN,'trigger_s',NaN,'photodiode_s',NaN,'delta_s',NaN, ...
    'delta_refreshes',NaN,'software_delta_s',NaN,'picture_after_flip_s',NaN, ...
    'lit_duration_s',NaN,'waveform_check',"",'status',"");
onsets=repmat(onset,numel(onsetMarkers),1);
for n=1:numel(onsetMarkers)
    k=onsetMarkers(n);
    row=onset;
    row.marker_nr=m(k).marker_nr; row.trial_nr=m(k).trial_nr;
    row.video_file=string(m(k).video_file); row.condition=string(m(k).condition);
    row.logged_s=logged(k); row.trigger_s=triggerTime(k);
    row.software_delta_s=m(k).audio_visual_delta_s;
    if serial, row.software_delta_s=m(k).serial_write_getsecs-m(k).associated_flip_getsecs; end
    row.waveform_check=waveformCheck(k);
    if ~isfinite(triggerTime(k))
        row.status="no_trigger";
        if alignment.status(k)=="ambiguous", row.status="ambiguous_trigger"; end
        % The light may still be there: look near the pulse's predicted time.
        predicted=alignment.offset_s+alignment.slope*(logged(k)-logged(1));
        candidates=find(abs(flashStart-predicted)<=window);
        if isscalar(candidates)
            flashUsed(candidates)=true;
            row.photodiode_s=flashStart(candidates);
            row.lit_duration_s=flashes(candidates).duration_s;
        end
    else
        candidates=find(abs(flashStart-triggerTime(k))<=window);
        if isempty(candidates)
            row.status="no_flash";
        elseif numel(candidates)>1
            row.status="ambiguous_flash";
        else
            flashUsed(candidates)=true;
            row.status="paired";
            row.photodiode_s=flashStart(candidates);
            row.delta_s=row.trigger_s-row.photodiode_s;
            row.delta_refreshes=row.delta_s/ifi;
            row.picture_after_flip_s=row.software_delta_s-row.delta_s;
            row.lit_duration_s=flashes(candidates).duration_s;
        end
    end
    onsets(n)=row;
end
blank=struct('marker_nr',NaN,'trial_nr',NaN,'trigger_s',NaN,'status',"");
blanks=repmat(blank,numel(blankMarkers),1);
for n=1:numel(blankMarkers)
    k=blankMarkers(n);
    row=blank; row.marker_nr=m(k).marker_nr; row.trial_nr=m(k).trial_nr;
    row.trigger_s=triggerTime(k);
    if ~isfinite(triggerTime(k))
        row.status="no_trigger";
    elseif any(abs(flashStart-triggerTime(k))<=window)
        row.status="flash_at_blank";
        flashUsed(abs(flashStart-triggerTime(k))<=window)=true;
    else
        row.status="blank_ok";
    end
    blanks(n)=row;
end
offsetRow=struct('marker_nr',NaN,'trial_nr',NaN,'trigger_s',NaN, ...
    'photodiode_s',NaN,'delta_s',NaN,'status',"");
offsets=repmat(offsetRow,numel(offsetMarkers),1);
for n=1:numel(offsetMarkers)
    k=offsetMarkers(n);
    row=offsetRow; row.marker_nr=m(k).marker_nr; row.trial_nr=m(k).trial_nr;
    row.trigger_s=triggerTime(k);
    if ~isfinite(triggerTime(k))
        row.status="no_trigger";
    else
        candidates=find(abs(flashEnd-triggerTime(k))<=window);
        if isempty(candidates), row.status="no_flash";
        elseif numel(candidates)>1, row.status="ambiguous_flash";
        else
            row.status="paired"; row.photodiode_s=flashEnd(candidates);
            row.delta_s=row.trigger_s-row.photodiode_s;
        end
    end
    offsets(n)=row;
end
unexpected=flashStart(~flashUsed);
statuses=string({onsets.status});
for status=["no_flash","ambiguous_flash","no_trigger","ambiguous_trigger"]
    count=sum(statuses==status);
    if count>0
        issues(end+1)=sprintf('%d movie onset(s): %s.',count,strrep(status,'_',' ')); %#ok<AGROW>
    end
end
flashAtBlank=sum(string({blanks.status})=="flash_at_blank");
if flashAtBlank>0
    issues(end+1)=sprintf('%d flash(es) at a blank.',flashAtBlank);
end
if ~isempty(unexpected)
    issues(end+1)=sprintf('%d movie-length flash(es) match no onset (first at %.3f s).', ...
        numel(unexpected),unexpected(1));
end
if numel(flashes)~=numel(onsetMarkers)
    issues(end+1)=sprintf('%d movie-length flash(es) for %d video onsets.', ...
        numel(flashes),numel(onsetMarkers));
end

% An inverted signal lights up between the movies instead.
litFit=0; darkFit=0;
if ~isempty(segments)
    litFit=mean(abs(durations-videoDuration)<=.2*videoDuration);
    gaps=[segments(2:end).start_s]'-[segments(1:end-1).end_s]';
    if ~isempty(gaps), darkFit=mean(abs(gaps-videoDuration)<=.2*videoDuration); end
end
suspectedInverted=~isempty(segments)&&darkFit>litFit&&litFit<.5;
if suspectedInverted
    advice='pass ''Invert'',true';
    if edges.inverted, advice='remove ''Invert'''; end
    issues(end+1)=sprintf(['The dark stretches, not the lit ones, last as long as a movie: ' ...
        'the photodiode signal may be inverted (%s).'],advice);
end

paired=onsets(statuses=="paired");
delta=[paired.delta_s]';
summary=struct('paired_count',numel(paired),'onset_count',numel(onsets), ...
    'median_s',NaN,'mean_s',NaN,'stddev_s',NaN,'min_s',NaN,'max_s',NaN, ...
    'p95_abs_dev_s',NaN,'reference_limit_s',limit,'beyond_reference_count',NaN, ...
    'drift_ms_per_min',NaN,'refresh_interval_s',ifi,'median_refreshes',NaN, ...
    'picture_after_flip_median_s',NaN,'picture_after_flip_sd_s',NaN, ...
    'lit_duration_median_s',NaN,'expected_lit_duration_s',videoDuration);
if ~isempty(delta)
    summary.median_s=median(delta); summary.mean_s=mean(delta);
    summary.min_s=min(delta); summary.max_s=max(delta);
    if numel(delta)>=2, summary.stddev_s=std(delta); end
    summary.p95_abs_dev_s=percentile(abs(delta-summary.median_s),.95);
    summary.beyond_reference_count=sum(abs(delta-summary.median_s)>limit);
    summary.median_refreshes=summary.median_s/ifi;
    times=[paired.trigger_s]';
    if numel(delta)>=3&&max(times)>min(times)
        coefficients=polyfit(times-times(1),delta,1);
        summary.drift_ms_per_min=coefficients(1)*1000*60;
    end
    after=[paired.picture_after_flip_s]'; after=after(isfinite(after));
    if ~isempty(after)
        summary.picture_after_flip_median_s=median(after);
        if numel(after)>=2, summary.picture_after_flip_sd_s=std(after); end
    end
    summary.lit_duration_median_s=median([paired.lit_duration_s]);
elseif ~isempty(onsets)
    issues(end+1)="No movie onset could be paired with a flash.";
end
status="complete";
if ~isempty(issues), status="problems"; end

report=struct('status',status,'issues',issues, ...
    'recording',struct('sample_rate_hz',sampleRate,'samples',numel(trigger), ...
        'duration_s',numel(trigger)/sampleRate), ...
    'photodiode',struct('inverted',edges.inverted,'threshold',edges.threshold, ...
        'dark_level',edges.dark_level,'lit_level',edges.lit_level, ...
        'rising_count',numel(edges.rising_s),'falling_count',numel(edges.falling_s), ...
        'movie_flash_count',numel(flashes),'short_flash_count',numel(shortFlashes), ...
        'min_movie_flash_s',minOn,'lit_duration_median_s',median(durations), ...
        'suspected_inverted',suspectedInverted), ...
    'trigger',struct('source',source,'from_codes',fromCodes, ...
        'code_mismatch_count',codeMismatches, ...
        'threshold',triggerThreshold,'pulse_count',numel(pulses), ...
        'positive_count',sum([pulses.polarity]>0),'negative_count',sum([pulses.polarity]<0), ...
        'low_class_count',sum(pulseClass=="low"),'high_class_count',sum(pulseClass=="high"), ...
        'class_resolved',classResolved,'width_median_s',widthMedian, ...
        'expected_width_s',expectedWidth), ...
    'markers',struct('total',numel(emitted),'emitted',numel(m), ...
        'video_onset',numel(onsetMarkers),'blank_onset',numel(blankMarkers), ...
        'video_offset',numel(offsetMarkers), ...
        'run_start',sum(string({m.event_type})=="run_start"), ...
        'run_end',sum(string({m.event_type})=="run_end")), ...
    'alignment',rmfield(alignment,{'recorded_index','status','extra'}), ...
    'pairing_window_s',window,'onsets',onsets,'blanks',blanks,'offsets',offsets, ...
    'unexpected_flash_s',unexpected,'summary',summary, ...
    'sign_convention',"delta_s = trigger edge - photodiode edge; positive when the trigger follows the light");
end

function value=option(options,name,default)
value=default;
if isfield(options,name)&&~isempty(options.(name)), value=options.(name); end
end

function source=triggerSource(options,config)
% Which logged times the recorded trigger is paired with.
backend="";
if isfield(config,'markers')&&isfield(config.markers,'backend')
    backend=string(config.markers.backend);
end
source=string(option(options,'TriggerSource',"auto"));
if source=="auto"
    source="wav";
    if backend=="serial", source="serial"; end
end
assert(any(source==["wav","serial"]),'ephys:TriggerSource', ...
    'TriggerSource must be "auto", "wav" or "serial".');
assert(~(source=="serial"&&backend=="wav")&&~(source=="wav"&&backend=="serial"), ...
    'ephys:TriggerSource','This run (markers.backend %s) logged no %s triggers.',backend,source);
end

function rows=markerRows(markers)
if istable(markers), rows=table2struct(markers); else, rows=markers(:); end
end

function [label,resolved]=amplitudeClasses(amplitude)
% Two classes split at the largest gap in log amplitude, when there is one.
label=repmat("",numel(amplitude),1); resolved=false;
if numel(amplitude)<2||max(amplitude)<1.4*min(amplitude), return; end
[sorted,order]=sort(log(amplitude));
[~,gap]=max(diff(sorted));
label(order(1:gap))="low"; label(order(gap+1:end))="high";
resolved=true;
end

function value=percentile(values,fraction)
values=sort(values(:)); n=numel(values);
if n==0, value=NaN; return; end
position=1+fraction*(n-1); low=floor(position); high=min(n,low+1);
value=values(low)+(position-low)*(values(high)-values(low));
end

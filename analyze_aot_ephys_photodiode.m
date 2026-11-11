function report=analyze_aot_ephys_photodiode(recording,varargin)
%ANALYZE_AOT_EPHYS_PHOTODIODE Pair recorded trigger pulses with photodiode flashes.
% report=analyze_aot_ephys_photodiode(recording,sub,ses,run[,recordingNumber],...)
% report=analyze_aot_ephys_photodiode(recording,runFolder,...)
% recording is one recording of two channels on the same clock, the photodiode
% over the patch and the trigger output: a struct with fields photodiode,
% trigger and sample_rate_hz; a WAV file (channel 1 photodiode, channel 2
% trigger unless 'PhotodiodeChannel'/'TriggerChannel' say otherwise); a
% BioSemi BDF file (channels by label or index, default "Photo" and
% "Status"); or a CSV/TSV/TXT file with one column per channel, read with
% readmatrix, plus 'SampleRate' or 'TimeColumn' (a column of seconds).
% A BDF Status trigger holds the serial byte codes on its trigger lines
% (bits 1-8 by default, 'StatusMask' picks others); each byte is paired with
% its logged write time and its code is checked. Any other trigger channel
% is an analog pulse: the WAV output unless the run used the serial backend
% alone ('TriggerSource' "wav" or "serial" overrides this).
% The run is named as for run_aot_ephys (subject, session, run and the
% optional recording number, with 'Task' and 'Site'); its output folder is
% found under the site's paths.output_root, the newest date unless 'Date'
% (yyyy-mm-dd) picks one. A folder path works too. The run's *_markers.tsv
% and *_resolved_config.json are read.
% Options: 'Invert' (the photodiode drops when lit), 'PhotodiodeThreshold',
% 'TriggerThreshold', 'Window' (pairing window, s), 'MinOnS', 'TriggerSource',
% 'StatusMask', 'Output'
% (folder for the TSV/JSON/PDF, default the run folder; "" writes nothing),
% 'Print' (default true), 'Task', 'Site', 'SubjectMap', 'Date'.
% For each movie onset, delta_s = trigger edge - photodiode edge; positive
% when the trigger follows the light. See docs/hardware_validation.md.
[runFolder,identifiers,args]=splitRunArguments(varargin);
parser=inputParser;
addParameter(parser,'Task',"video",@(x) ischar(x)||(isstring(x)&&isscalar(x)));
addParameter(parser,'Site',"",@(x) ischar(x)||(isstring(x)&&isscalar(x)));
addParameter(parser,'SubjectMap',"",@(x) ischar(x)||(isstring(x)&&isscalar(x)));
addParameter(parser,'Date',"",@(x) ischar(x)||(isstring(x)&&isscalar(x)));
addParameter(parser,'PhotodiodeChannel',1,@isChannel);
addParameter(parser,'TriggerChannel',2,@isChannel);
addParameter(parser,'TriggerSource',"auto",@(x) any(strcmpi(string(x),["auto","wav","serial"])));
addParameter(parser,'StatusMask',255,@(x) isnumeric(x)&&isscalar(x)&&x>=1&&x<2^24&&x==round(x));
addParameter(parser,'TimeColumn',[],@(x) isempty(x)||(isnumeric(x)&&isscalar(x)&&x>=1));
addParameter(parser,'SampleRate',NaN,@(x) isnumeric(x)&&isscalar(x));
addParameter(parser,'Invert',false,@(x) islogical(x)&&isscalar(x));
addParameter(parser,'PhotodiodeThreshold',NaN,@(x) isnumeric(x)&&isscalar(x));
addParameter(parser,'TriggerThreshold',NaN,@(x) isnumeric(x)&&isscalar(x));
addParameter(parser,'Window',.1,@(x) isnumeric(x)&&isscalar(x)&&x>0);
addParameter(parser,'MinOnS',NaN,@(x) isnumeric(x)&&isscalar(x));
addParameter(parser,'Output',"",@(x) ischar(x)||(isstring(x)&&isscalar(x)));
addParameter(parser,'Print',true,@(x) islogical(x)&&isscalar(x));
parse(parser,args{:});
p=parser.Results;
p.Defaults=parser.UsingDefaults;
outputGiven=~ismember('Output',parser.UsingDefaults);

otherDates=strings(0,1);
if ~isempty(identifiers)
    request=ephys.resolveRunRequest(identifiers{:},'Task',p.Task,'Site',p.Site, ...
        'SubjectMap',p.SubjectMap);
    [runFolder,dates,chosen]=ephys.findRunOutput(request.site_path,request.run_id,p.Date);
    otherDates=dates(dates~=chosen);
end
assert(isfolder(runFolder),'ephys:RunFolder','Run folder not found: %s',runFolder);
found=dir(fullfile(runFolder,'*_markers.tsv'));
assert(isscalar(found),'ephys:RunFolder', ...
    'Expected exactly one *_markers.tsv in %s (found %d).',runFolder,numel(found));
stem=string(extractBefore(found.name,'_markers.tsv'));
markers=ephys.readTimelineRows(fullfile(runFolder,found.name),ephys.emptyMarker());
configPath=fullfile(runFolder,stem+"_resolved_config.json");
assert(isfile(configPath),'ephys:RunFolder','Missing %s',configPath);
config=jsondecode(fileread(configPath));
options=struct('Invert',p.Invert,'PhotodiodeThreshold',p.PhotodiodeThreshold, ...
    'TriggerThreshold',p.TriggerThreshold,'Window',p.Window,'MinOnS',p.MinOnS, ...
    'RefreshIntervalS',NaN,'TriggerSource',lower(string(p.TriggerSource)), ...
    'TriggerCodes',false);
manifestPath=fullfile(runFolder,stem+"_manifest.json");
if isfile(manifestPath)
    manifest=jsondecode(fileread(manifestPath));
    if isfield(manifest,'measured_ifi_s')&&isfinite(manifest.measured_ifi_s)
        options.RefreshIntervalS=manifest.measured_ifi_s;
    end
end

[photodiode,trigger,sampleRate,source,codes]=loadRecording(recording,p);
options.TriggerCodes=codes;
% Codes on the trigger lines came from the serial port.
if codes&&options.TriggerSource=="auto", options.TriggerSource="serial"; end
report=ephys.photodiodeReport(photodiode,trigger,sampleRate,markers,config,options);
report.run_id=stem;
report.run_folder=runFolder;
report.recording.source=source;
report.files=struct();
output=string(p.Output);
if ~outputGiven, output=runFolder; end
if strlength(output)>0
    assert(isfolder(output),'ephys:OutputFolder','Output folder not found: %s',output);
    report.files=ephys.writePhotodiodeReport(output,stem,report);
    report.files.folder=output;
end
if p.Print
    fprintf('Run: %s\n',runFolder);
    if ~isempty(otherDates)
        fprintf('The same run was also recorded on %s; pass ''Date'' to analyse one of those.\n', ...
            strjoin(otherDates,", "));
    end
    ephys.printPhotodiodeReport(report);
    if strlength(output)>0
        fprintf('Saved %s, %s and %s in %s\n',report.files.onsets_tsv, ...
            report.files.report_json,report.files.pdf,output);
    end
end
end

function [runFolder,identifiers,args]=splitRunArguments(args)
% A folder path, or subject, session, run and an optional recording number
% (a text subject label is followed by its session number).
runFolder=""; identifiers={};
assert(~isempty(args),'ephys:RunFolder', ...
    'Give the run''s output folder, or its subject, session and run.');
first=args{1};
isText=ischar(first)||(isstring(first)&&isscalar(first));
if isText&&(numel(args)<2||~isnumeric(args{2}))
    runFolder=string(first); args=args(2:end);
    return;
end
assert(numel(args)>=3&&isnumeric(args{2})&&isnumeric(args{3}),'ephys:RunIdentity', ...
    'Give subject, session and run (and optionally the recording number).');
identifiers=args(1:3); args=args(4:end);
if ~isempty(args)&&~(ischar(args{1})||isstring(args{1}))
    identifiers{end+1}=args{1}; args=args(2:end);
end
end

function ok=isChannel(x)
ok=(isnumeric(x)&&isscalar(x)&&x>=1&&x==round(x))|| ...
    ((ischar(x)||(isstring(x)&&isscalar(x)))&&strlength(string(x))>0);
end

function [photodiode,trigger,sampleRate,source,codes]=loadRecording(recording,p)
codes=false;
if isstruct(recording)
    for field=["photodiode","trigger","sample_rate_hz"]
        assert(isfield(recording,field),'ephys:Recording', ...
            'A recording struct needs photodiode, trigger and sample_rate_hz.');
    end
    photodiode=recording.photodiode; trigger=recording.trigger;
    sampleRate=recording.sample_rate_hz; source="struct";
    return;
end
assert(ischar(recording)||(isstring(recording)&&isscalar(recording)), ...
    'ephys:Recording','The recording must be a struct or a file name.');
source=string(recording);
assert(isfile(source),'ephys:Recording','Recording file not found: %s',source);
[~,~,extension]=fileparts(source);
if strcmpi(extension,'.bdf')
    channels={p.PhotodiodeChannel,p.TriggerChannel};
    if ismember('PhotodiodeChannel',p.Defaults), channels{1}="Photo"; end
    if ismember('TriggerChannel',p.Defaults), channels{2}="Status"; end
    photodiode=ephys.readBdf(source,channels{1}); trigger=ephys.readBdf(source,channels{2});
    sampleRate=photodiode.sample_rate_hz;
    assert(trigger.sample_rate_hz==sampleRate,'ephys:Recording', ...
        'The photodiode (%g Hz) and trigger (%g Hz) channels differ in sample rate.', ...
        sampleRate,trigger.sample_rate_hz);
    codes=strcmpi(trigger.channels,"Status");
    photodiode=photodiode.data;
    if codes, trigger=bitand(trigger.data,p.StatusMask); else, trigger=trigger.data; end
    return;
end
assert(isnumeric(p.PhotodiodeChannel)&&isnumeric(p.TriggerChannel),'ephys:RecordingChannel', ...
    'Channel labels work for BDF files only; give column numbers.');
if strcmpi(extension,'.wav')
    [data,sampleRate]=audioread(char(source));
    assert(~isfinite(p.SampleRate)||p.SampleRate==sampleRate,'ephys:Recording', ...
        'The WAV file is sampled at %g Hz, not the given SampleRate.',sampleRate);
else
    data=readmatrix(char(source),'FileType','text');
    data(all(isnan(data),2),:)=[]; % header lines read as numbers
    if ~isempty(p.TimeColumn)
        time=data(:,p.TimeColumn);
        steps=diff(time);
        sampleRate=1/median(steps);
        assert(all(steps>0)&&max(abs(steps-1/sampleRate))<=.1/sampleRate, ...
            'ephys:Recording','The time column is not evenly spaced.');
    else
        sampleRate=p.SampleRate;
        assert(isfinite(sampleRate)&&sampleRate>0,'ephys:Recording', ...
            'Give ''SampleRate'' (Hz) or ''TimeColumn'' for a text recording.');
    end
end
assert(size(data,2)>=max(p.PhotodiodeChannel,p.TriggerChannel),'ephys:Recording', ...
    'The recording has %d channel(s); PhotodiodeChannel/TriggerChannel exceed that.',size(data,2));
photodiode=data(:,p.PhotodiodeChannel); trigger=data(:,p.TriggerChannel);
end

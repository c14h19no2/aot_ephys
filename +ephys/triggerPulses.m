function [pulses,threshold]=triggerPulses(signal,sampleRate,threshold,mergeWindowS)
%TRIGGERPULSES Onset, polarity, amplitude and width of recorded trigger pulses.
% [pulses,threshold]=ephys.triggerPulses(x,fs) finds every stretch where the
% recorded trigger channel exceeds the threshold (default a quarter of the
% largest excursion, so both amplitude classes count). Lobes closer than
% mergeWindowS (default 5 ms, for the undershoot of an AC-coupled input)
% belong to one pulse. time_s is the first threshold crossing, interpolated
% between samples, in seconds from the first sample; polarity and amplitude
% come from the leading lobe, width_s is that lobe's length.
if nargin<3||isempty(threshold), threshold=NaN; end
if nargin<4||isempty(mergeWindowS), mergeWindowS=.005; end
assert(isnumeric(sampleRate)&&isscalar(sampleRate)&&isfinite(sampleRate)&&sampleRate>0, ...
    'ephys:SampleRate','The sample rate must be a positive number.');
x=double(signal(:));
assert(numel(x)>=2&&all(isfinite(x)),'ephys:TriggerSignal', ...
    'The trigger signal needs at least two finite samples.');
if ~isfinite(threshold), threshold=.25*max(abs(x)); end
assert(threshold>0,'ephys:TriggerThreshold', ...
    'The trigger channel is flat: no pulse threshold could be chosen.');
above=abs(x)>threshold;
starts=find(above&~[false;above(1:end-1)]);
stops=find(above&~[above(2:end);false]);
mergeSamples=round(mergeWindowS*sampleRate);
pulse=struct('time_s',NaN,'polarity',NaN,'amplitude',NaN,'width_s',NaN,'end_s',NaN);
pulses=repmat(pulse,0,1);
k=1;
while k<=numel(starts)
    first=starts(k); lobeEnd=stops(k); last=lobeEnd;
    while k<numel(starts)&&starts(k+1)-last<=mergeSamples
        k=k+1; last=stops(k);
    end
    polarity=1;
    if x(first)<0, polarity=-1; end
    y=polarity*x;
    % The leading lobe ends where the signal falls back to the threshold,
    % also when an opposite lobe follows without a gap.
    fallen=find(y(first:last)<=threshold,1);
    if ~isempty(fallen), lobeEnd=first+fallen-2; end
    crossing=0;
    if first>1
        % y(first-1)<=threshold<y(first).
        crossing=(first-2)+(threshold-y(first-1))/(y(first)-y(first-1));
    end
    pulses(end+1,1)=struct('time_s',crossing/sampleRate,'polarity',polarity, ...
        'amplitude',max(y(first:lobeEnd)),'width_s',(lobeEnd-first+1)/sampleRate, ...
        'end_s',(last-1)/sampleRate); %#ok<AGROW>
    k=k+1;
end
end

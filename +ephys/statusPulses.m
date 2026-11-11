function pulses=statusPulses(codes,sampleRate,settleS)
%STATUSPULSES One pulse per code recorded on digital trigger lines.
% pulses=ephys.statusPulses(codes,fs) takes the code on the trigger lines at
% every sample (for example the BioSemi Status channel with its flag bits
% masked off) and starts a pulse wherever the code changes to a nonzero
% value, also straight from another code. The lines of one byte do not all
% switch at once, so a sample caught mid-change can show a mix (2 before a
% 3): a code that lasts less than settleS (default 2 ms) next to another
% nonzero code belongs to that code's pulse, the next one if nonzero, else
% the previous one. time_s is halfway between the last sample before the
% pulse and its first sample, in seconds from the first sample: the change
% happened somewhere between them. The fields match ephys.triggerPulses
% (polarity +1, amplitude = the code) plus code, the settled code.
if nargin<3||isempty(settleS), settleS=.002; end
assert(isnumeric(sampleRate)&&isscalar(sampleRate)&&isfinite(sampleRate)&&sampleRate>0, ...
    'ephys:SampleRate','The sample rate must be a positive number.');
codes=double(codes(:));
assert(all(isfinite(codes)&codes>=0&codes==round(codes)),'ephys:TriggerSignal', ...
    'Trigger codes must be nonnegative integers.');
% Stretches of one code: first sample, last sample, code.
first=find([true;codes(2:end)~=codes(1:end-1)]);
last=[first(2:end)-1;numel(codes)];
value=codes(first);
k=1;
while k<=numel(value)
    before=k>1&&value(k-1)~=0; after=k<numel(value)&&value(k+1)~=0;
    short=(last(k)-first(k)+1)/sampleRate<settleS;
    if value(k)~=0&&short&&(before||after)
        if after
            first(k+1)=first(k);          % the next code starts here
        else
            last(k-1)=last(k);            % the previous code ends here
        end
        first(k)=[]; last(k)=[]; value(k)=[];
        k=max(1,k-1);
        continue;
    end
    if k>1&&value(k)==value(k-1)
        % Two stretches of one code, once a mixed sample between them is gone.
        last(k-1)=last(k);
        first(k)=[]; last(k)=[]; value(k)=[];
        continue;
    end
    k=k+1;
end
keep=value~=0;
first=first(keep); last=last(keep); value=value(keep);
pulse=struct('time_s',NaN,'polarity',1,'amplitude',NaN,'width_s',NaN,'end_s',NaN,'code',NaN);
pulses=repmat(pulse,numel(first),1);
for k=1:numel(first)
    time=(first(k)-1.5)/sampleRate;
    if first(k)==1, time=0; end
    pulses(k).time_s=time;
    pulses(k).amplitude=value(k);
    pulses(k).code=value(k);
    pulses(k).width_s=(last(k)-first(k)+1)/sampleRate;
    pulses(k).end_s=(last(k)-1)/sampleRate;
end
end

function summary=printSerialTriggerSummary(markers)
%PRINTSERIALTRIGGERSUMMARY Serial byte times against the WAV pulse and the Flip.
% Prints nothing when no serial byte was written. serial - WAV planned is
% how far the byte was from the moment the WAV pulse was booked for;
% serial - WAV start uses the reported audio start (both backends at once);
% serial - Flip compares with the event's Flip timestamp. Software
% timestamps only: USB and device latency are not included.
summary=struct('count',0,'minus_wav_planned_ms',[],'minus_wav_start_ms',[], ...
    'minus_flip_ms',[],'flagged',0,'response_delay_ms',[]);
if isempty(markers), return; end
written=[markers.serial_write_getsecs];
written=isfinite(written);
summary.count=sum(written);
if summary.count==0, return; end
m=markers(written);
serial=[m.serial_write_getsecs];
summary.minus_wav_planned_ms=1000*(serial-[m.planned_audio_getsecs]);
% With both backends the audio start is the WAV's; serial-only runs store
% the write time there too.
both=any(serial~=[m.audio_start_getsecs]);
if both, summary.minus_wav_start_ms=1000*(serial-[m.audio_start_getsecs]); end
summary.minus_flip_ms=1000*(serial-[m.associated_flip_getsecs]);
summary.flagged=sum(strlength(string({m.serial_qc_flags}))>0);
fprintf('Serial bytes: %d written; %d flagged (see serial_qc_flags).\n',summary.count,summary.flagged);
printLine('serial - WAV planned start',summary.minus_wav_planned_ms);
if both, printLine('serial - WAV reported start',summary.minus_wav_start_ms); end
printLine('serial - visual Flip',summary.minus_flip_ms);
% Response bytes go out when the key press is read, at the next refresh.
response=string({m.event_type})=="video_response";
summary.response_delay_ms=1000*([m(response).serial_write_getsecs]-[m(response).input_getsecs]);
printLine('response byte - key press',summary.response_delay_ms);
end

function printLine(label,values)
values=values(isfinite(values));
if isempty(values), return; end
fprintf('  %s: median %+.3f ms, range [%+.3f, %+.3f] ms (N=%d).\n', ...
    label,median(values),min(values),max(values),numel(values));
end

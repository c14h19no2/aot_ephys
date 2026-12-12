function key=waveformKey(triggerKey)
%WAVEFORMKEY The markers.waveforms entry that plays a trigger key.
% Both judgment directions (video_response_forward/backward) share the
% video_response waveform; every other trigger key is its own entry.
key=string(triggerKey);
if startsWith(key,"video_response"), key="video_response"; end
end

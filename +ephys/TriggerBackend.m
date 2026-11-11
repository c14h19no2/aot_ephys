classdef TriggerBackend < handle
    %TRIGGERBACKEND Named-event, nonblocking waveform reservation contract.
    % submit(key,eventId,when,eventType) reserves the event at when (NaN means
    % immediate). release(eventId,onsetTime) is called right after the event's
    % Flip returned: a backend that emits at onset does so then; a backend that
    % scheduled ahead returns []. poll observes the device without waiting.
    % cancel must preserve any pulse already started.
    methods
        function configure(~,~)
        end
        function open(~)
        end
        function receipt=submit(~,~,~,~,~) %#ok<STOUT>
            error('ephys:BackendNotImplemented','Implement a named-event trigger backend.');
        end
        function receipt=release(~,~,~)
            receipt=[];
        end
        function receipts=poll(~)
            receipts=repmat(ephys.emptyTriggerReceipt(),0,1);
        end
        function receipt=cancel(~,~) %#ok<STOUT>
            error('ephys:BackendNotImplemented','Backend does not support cancelling reservations.');
        end
        function close(~)
        end
    end
end

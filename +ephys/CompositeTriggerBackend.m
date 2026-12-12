classdef CompositeTriggerBackend < ephys.TriggerBackend
    %COMPOSITETRIGGERBACKEND WAV pulses and a serial byte for every event.
    % markers.backend "both": the WAV backend schedules each pulse ahead as
    % usual and owns the marker row's audio fields. The serial byte for the
    % same event is written at the WAV pulse's planned start (markers.serial
    % timing wav) and recorded in serial_code, serial_write_getsecs,
    % serial_status and serial_qc_flags, so one run compares the two outputs.
    % A failed serial write is recorded, not fatal: the WAV pulses continue.
    % A video response gets both too, but its byte is never armed for a Flip:
    % it goes out when the press is read (or once the lines are free), while
    % its WAV pulse may be booked later to avoid another pulse. If the WAV
    % pulse cannot be played, or the event has no waveform, the row reports
    % the serial byte alone, with no audio start.
    properties (SetAccess=private)
        Wav
        Serial
        SerialOnly=strings(0,1) % event IDs sent as a serial byte only
        Responses=strings(0,1)  % response IDs with a WAV pulse and a byte
    end
    methods
        function obj=CompositeTriggerBackend(wav,serial)
            if nargin<1||isempty(wav), wav=ephys.WavTriggerBackend(); end
            if nargin<2||isempty(serial), serial=ephys.SerialTriggerBackend(); end
            obj.Wav=wav; obj.Serial=serial;
        end
        function configure(obj,settings)
            obj.Wav.configure(settings);
            obj.Serial.configure(settings);
        end
        function open(obj)
            obj.Wav.open();
            try
                obj.Serial.open();
            catch cause
                try, obj.Wav.close(); catch, end
                rethrow(cause);
            end
        end
        function receipt=submit(obj,key,eventId,when,eventType)
            if nargin<5, eventType=key; end
            response=string(eventType)=="video_response";
            serialWhen=when;
            if response, serialWhen=NaN; end   % written now, not at a Flip
            wavFailure="";
            if obj.Wav.hasWaveform(key)
                try
                    receipt=obj.Wav.submit(key,eventId,when,eventType);
                catch cause
                    if ~response, rethrow(cause); end
                    wavFailure=string(cause.message);   % e.g. its pulse still playing
                end
            else
                wavFailure="no waveform";
            end
            if strlength(wavFailure)>0
                obj.SerialOnly(end+1,1)=string(eventId);
                receipt=serialOnly(obj.Serial.submit(key,eventId,serialWhen,eventType));
                if response
                    receipt.audio_qc_flags="wav_response_not_played: "+wavFailure;
                end
                return;
            end
            serial=obj.Serial.submit(key,eventId,serialWhen,eventType);
            receipt=copySerial(receipt,serial);
            if response, obj.Responses(end+1,1)=string(eventId); end
        end
        function receipt=release(obj,eventId,onsetTime)
            % Only the serial fields: the WAV fields stay as the WAV backend
            % reports them.
            serial=obj.Serial.release(eventId,onsetTime);
            receipt=copySerial(struct('event_id',string(eventId)),serial);
        end
        function receipts=poll(obj)
            % WAV reports carry empty serial fields; leave the row's serial
            % fields (set at submit and release) alone.
            receipts=withoutSerial(obj.Wav.poll());
            % Drives the serial line resets; receipts of WAV events were merged
            % at release, those of serial-only events are reported here.
            % The two kinds carry different fields, so a mix is a cell list.
            serial=obj.Serial.poll();
            extra={};
            for k=1:numel(serial)
                id=string(serial(k).event_id);
                if any(obj.SerialOnly==id)
                    extra{end+1,1}=serialOnly(serial(k)); %#ok<AGROW>
                elseif any(obj.Responses==id)
                    % A held response byte went out: only its serial fields.
                    extra{end+1,1}=copySerial(struct('event_id',id),serial(k)); %#ok<AGROW>
                end
            end
            if ~isempty(extra)
                receipts=[num2cell(receipts(:));extra];
            end
        end
        function receipt=cancel(obj,eventId)
            if any(obj.SerialOnly==string(eventId))
                receipt=serialOnly(obj.Serial.cancel(eventId));
                return;
            end
            receipt=withoutSerial(obj.Wav.cancel(eventId));
            try
                serial=obj.Serial.cancel(eventId);
                receipt.serial_status=serial.status;
            catch
                % Already written and reported: nothing left to cancel.
            end
        end
        function close(obj)
            first=[];
            try, obj.Wav.close(); catch cause, first=cause; end
            try, obj.Serial.close(); catch cause, if isempty(first), first=cause; end, end
            if ~isempty(first), rethrow(first); end
        end
    end
end

function receipts=withoutSerial(receipts)
receipts=rmfield(receipts,intersect(fieldnames(receipts), ...
    {'serial_code','serial_write_getsecs','serial_status','serial_qc_flags'}));
end

function receipt=serialOnly(receipt)
% A serial-only event's receipt: the byte is the event, no audio was played.
receipt.audio_start_getsecs=NaN;
end

function receipt=copySerial(receipt,serial)
% The serial outcome in the serial-only fields of a receipt.
receipt.serial_code=serial.serial_code;
receipt.serial_write_getsecs=serial.serial_write_getsecs;
receipt.serial_status=serial.status;
receipt.serial_qc_flags=serial.serial_qc_flags;
if serial.status=="failed"
    flag="serial_write_failed: "+serial.error;
    if strlength(receipt.serial_qc_flags)==0, receipt.serial_qc_flags=flag;
    else, receipt.serial_qc_flags=receipt.serial_qc_flags+"|"+flag; end
end
end

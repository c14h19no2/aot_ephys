classdef CompositeTriggerBackend < ephys.TriggerBackend
    %COMPOSITETRIGGERBACKEND WAV pulses and a serial byte for every event.
    % markers.backend "both": the WAV backend schedules each pulse ahead as
    % usual and owns the marker row's audio fields. The serial byte for the
    % same event is written at the WAV pulse's planned start (markers.serial
    % timing wav) and recorded in serial_code, serial_write_getsecs,
    % serial_status and serial_qc_flags, so one run compares the two outputs.
    % A failed serial write is recorded, not fatal: the WAV pulses continue.
    properties (SetAccess=private)
        Wav
        Serial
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
            receipt=obj.Wav.submit(key,eventId,when,eventType);
            serial=obj.Serial.submit(key,eventId,when,eventType);
            receipt=copySerial(receipt,serial);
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
            % Drives the serial line resets; its receipts were merged at release.
            obj.Serial.poll();
        end
        function receipt=cancel(obj,eventId)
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

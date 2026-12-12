classdef SerialTriggerBackend < ephys.TriggerBackend
    %SERIALTRIGGERBACKEND One code byte per event on a serial port, via IOPort.
    % Made for a USB trigger interface such as BioSemi's, which holds the byte
    % on its trigger lines until the next byte. A scheduled event is armed at
    % submit and written by release, which the Session calls right after the
    % event's Flip returned. With markers.serial.timing "wav" (default) release
    % waits until the time the WAV pulse would start (the predicted onset of
    % that frame) before writing, so both backends mark the same moment; with
    % "flip" it writes at once. A late Flip cannot be undone: the byte then
    % goes out right away and is flagged. An immediate event (when NaN) is
    % written at submit; a response (video_response_*) is held while another
    % code is still on the lines, and written at a later poll once the lines
    % have been 0 for MinLowS, so the two codes stay separate on the
    % recording. Unless reset_after_s is 0, the lines return to 0 that
    % long after each code (at the next poll), and always before the next code,
    % so repeated events stay separate. Timestamps are IOPort write times on
    % the GetSecs clock: the byte reached the driver, not the electrical output.
    properties (Constant)
        MaxWaitS=.05 % longest wait for a planned time; longer means a bad plan
        MinLowS=.002 % lines at 0 at least this long before a held response
    end
    properties (SetAccess=private)
        Settings=struct()
        Codes=struct()
        Timing="wav"
        ResetAfter=.01
        Port=[]
        IsOpen=false
        PortFcn
        ClockFcn
        WaitFcn
        Metadata=struct()
        ResetDue=NaN    % when the lines should return to 0
        ResetCount=0
        LastResetAt=-Inf % when the lines last returned to 0
        % Built in the constructor: a property default is evaluated once per
        % MATLAB session, and would keep an older receipt layout.
        Pending     % armed, not yet written
        Held        % responses waiting for the lines to return to 0
        Completed
    end
    methods
        function obj=SerialTriggerBackend(portFcn,clockFcn,waitFcn)
            if nargin<1||isempty(portFcn), portFcn=@IOPort; end
            if nargin<2||isempty(clockFcn), clockFcn=@GetSecs; end
            if nargin<3||isempty(waitFcn), waitFcn=@(s) WaitSecs(s); end
            obj.PortFcn=portFcn; obj.ClockFcn=clockFcn; obj.WaitFcn=waitFcn;
            obj.Pending=repmat(ephys.emptyTriggerReceipt(),0,1);
            obj.Held=repmat(ephys.emptyTriggerReceipt(),0,1);
            obj.Completed=repmat(ephys.emptyTriggerReceipt(),0,1);
        end
        function configure(obj,settings)
            assert(~obj.IsOpen,'ephys:TriggerState','Cannot configure an open serial port.');
            obj.Settings=settings;
            obj.Codes=ephys.serialTriggerCodes(settings.serial);
            obj.Timing=string(settings.serial.timing);
            obj.ResetAfter=settings.serial.reset_after_s;
        end
        function open(obj)
            if obj.IsOpen, return; end
            assert(~isempty(fieldnames(obj.Codes)),'ephys:TriggerState', ...
                'Configure serial triggers before opening.');
            s=obj.Settings.serial;
            config=sprintf('BaudRate=%d DataBits=8 Parity=None StopBits=1 FlowControl=None', ...
                s.baud_rate);
            extra=strtrim(string(s.port_config));
            if strlength(extra)>0, config=[config ' ' char(extra)]; end
            port=char(strtrim(string(s.port)));
            try
                obj.Port=obj.PortFcn('OpenSerialPort',port,config);
                assert(isnumeric(obj.Port)&&isscalar(obj.Port)&&obj.Port>=0, ...
                    'ephys:SerialPort','IOPort did not return a serial port handle for %s.',port);
                % Drop anything queued before the run, and start from all lines low.
                obj.PortFcn('Purge',obj.Port);
                obj.PortFcn('Write',obj.Port,uint8(0),1);
            catch cause
                obj.releaseHandle();
                error('ephys:SerialPort','Could not open serial trigger port %s: %s',port,cause.message);
            end
            obj.Metadata=struct('port',string(port),'baud_rate',s.baud_rate, ...
                'config',string(config),'codes',obj.Codes,'timing',obj.Timing, ...
                'reset_after_s',obj.ResetAfter,'reset_count',0,'timestamp_basis', ...
                "IOPort write timestamps on the GetSecs clock; not measured electrical edges");
            obj.IsOpen=true;
        end
        function receipt=submit(obj,key,eventId,when,eventType)
            assert(obj.IsOpen,'ephys:TriggerState','Serial trigger backend is not open.');
            if nargin<5||strlength(string(eventType))==0, eventType=key; end
            % A code per event type (blank_onset), else per key (a response
            % direction: video_response_forward).
            name=string(eventType);
            if ~isfield(obj.Codes,name), name=string(key); end
            assert(isfield(obj.Codes,name),'ephys:SerialCode', ...
                'No serial code configured for event %s.',name);
            receipt=ephys.emptyTriggerReceipt(eventId);
            receipt.serial_code=obj.Codes.(name);
            receipt.planned_audio_getsecs=when;
            if isfinite(when)
                % Armed: written by release, after the event's Flip.
                obj.Pending(end+1,1)=receipt;
            elseif startsWith(name,"video_response") && obj.linesBusy()
                % Held until the current code has been reset (see poll).
                receipt.status="queued"; receipt.serial_status="queued";
                obj.Held(end+1,1)=receipt;
            else
                receipt=obj.write(receipt);
                obj.enqueue(receipt);
            end
        end
        function receipt=release(obj,eventId,~)
            ix=find(string({obj.Pending.event_id})==string(eventId),1);
            assert(isscalar(ix),'ephys:MarkerReceipt','Unknown armed serial event: %s.',eventId);
            receipt=obj.Pending(ix); obj.removePending(ix);
            if obj.Timing=="wav"
                % The WAV pulse starts at the planned (predicted onset) time.
                wait=receipt.planned_audio_getsecs-obj.ClockFcn();
                if wait>obj.MaxWaitS
                    receipt.serial_qc_flags=addFlag(receipt.serial_qc_flags,"serial_wait_capped");
                    wait=0;
                end
                if wait>0, obj.WaitFcn(wait); end
            end
            receipt=obj.write(receipt);
            if obj.Timing=="wav" && receipt.write_getsecs>receipt.planned_audio_getsecs+.001
                % The Flip returned after the planned time; the WAV pulse would
                % have started on time, the byte could not.
                receipt.serial_qc_flags=addFlag(receipt.serial_qc_flags,"serial_after_planned_time");
            end
            obj.enqueue(receipt);
        end
        function receipts=poll(obj)
            if isfinite(obj.ResetDue) && obj.ClockFcn()>=obj.ResetDue
                obj.writeReset(0);   % nonblocking: polls run inside refresh loops
            end
            if ~isempty(obj.Held) && ~obj.linesBusy()
                % One held response per poll: its own code then needs a reset.
                receipt=obj.write(obj.Held(1));
                obj.Held(1)=[]; obj.Held=obj.Held(:);
                obj.enqueue(receipt);
            end
            receipts=obj.Completed;
            obj.Completed=repmat(ephys.emptyTriggerReceipt(),0,1);
        end
        function receipt=cancel(obj,eventId)
            now=obj.ClockFcn();
            held=find(string({obj.Held.event_id})==string(eventId),1);
            if ~isempty(held)
                % A held response was never written.
                receipt=obj.Held(held); obj.Held(held)=[]; obj.Held=obj.Held(:);
                receipt.cancel_request_getsecs=now;
                receipt.status="cancelled"; receipt.cancellation_status="cancelled_before_start";
                receipt.serial_status="cancelled"; receipt.completion_getsecs=now;
                obj.enqueue(receipt);
                return;
            end
            ix=find(string({obj.Pending.event_id})==string(eventId),1);
            if isempty(ix)
                ix=find(string({obj.Completed.event_id})==string(eventId),1,'last');
                assert(~isempty(ix),'ephys:MarkerReceipt','Unknown serial event to cancel.');
                receipt=obj.Completed(ix);
                receipt.cancellation_status="already_started";
                receipt.cancel_request_getsecs=now;
                obj.enqueue(receipt);
                return;
            end
            % Nothing was written for an armed event, so cancelling is exact.
            receipt=obj.Pending(ix); obj.removePending(ix);
            receipt.cancel_request_getsecs=now;
            receipt.status="cancelled"; receipt.cancellation_status="cancelled_before_start";
            receipt.serial_status="cancelled";
            receipt.completion_getsecs=now;
            obj.enqueue(receipt);
        end
        function close(obj)
            if ~obj.IsOpen&&isempty(obj.Port), return; end
            now=obj.ClockFcn();
            for k=1:numel(obj.Pending)
                % Armed but never released: no byte was sent.
                r=obj.Pending(k);
                r.status="cancelled"; r.cancellation_status="never_released";
                r.serial_status="cancelled";
                r.completion_getsecs=now;
                obj.enqueue(r);
            end
            obj.Pending=repmat(ephys.emptyTriggerReceipt(),0,1);
            try
                % Held responses still go out, each after a reset and a low gap.
                while ~isempty(obj.Held)
                    if isfinite(obj.ResetDue)
                        wait=obj.ResetDue-obj.ClockFcn();
                        if wait>0, obj.WaitFcn(wait); end
                        obj.writeReset(1);
                    end
                    wait=obj.LastResetAt+obj.MinLowS-obj.ClockFcn();
                    if wait>0, obj.WaitFcn(wait); end
                    receipt=obj.write(obj.Held(1));
                    obj.Held(1)=[]; obj.Held=obj.Held(:);
                    obj.enqueue(receipt);
                end
                if isfinite(obj.ResetDue)
                    % Keep the last code (e.g. run end) up for its full width.
                    wait=obj.ResetDue-obj.ClockFcn();
                    if wait>0, obj.WaitFcn(wait); end
                    obj.writeReset(1);
                end
            catch
                % Closing the port below still releases it.
            end
            obj.Metadata.reset_count=obj.ResetCount;
            obj.releaseHandle();
            obj.IsOpen=false;
        end
    end
    methods (Access=private)
        function receipt=write(obj,receipt)
            try
                if isfinite(obj.ResetDue)
                    % A repeated code must follow a 0 to count as a new event.
                    obj.writeReset(1);
                end
                [count,when,errmsg,preWrite,postWrite]=obj.PortFcn('Write',obj.Port, ...
                    uint8(receipt.serial_code),1);
                receipt.write_getsecs=preWrite;
                receipt.audio_start_getsecs=when;
                receipt.serial_write_getsecs=when;
                receipt.completion_getsecs=postWrite;
                if count~=1||(~isempty(errmsg)&&strlength(string(errmsg))>0)
                    error('ephys:SerialWrite','Serial write sent %d of 1 byte: %s',count,string(errmsg));
                end
                receipt.status="complete";
                receipt.serial_status="complete";
                if obj.ResetAfter>0, obj.ResetDue=when+obj.ResetAfter; end
            catch cause
                receipt.status="failed"; receipt.serial_status="failed";
                receipt.qc_only_failure=false;
                receipt.error=string(cause.message);
                receipt.completion_getsecs=obj.ClockFcn();
            end
        end
        function writeReset(obj,blocking)
            obj.PortFcn('Write',obj.Port,uint8(0),blocking);
            obj.ResetDue=NaN;
            obj.ResetCount=obj.ResetCount+1;
            obj.LastResetAt=obj.ClockFcn();
        end
        function busy=linesBusy(obj)
            % A code is up, or the lines returned to 0 too recently.
            busy=isfinite(obj.ResetDue)||obj.ClockFcn()<obj.LastResetAt+obj.MinLowS;
        end
        function removePending(obj,ix)
            % Deleting the last element leaves 1x0; keep a column so that
            % (end+1,1) appends to row 1 rather than leaving an empty row.
            obj.Pending(ix)=[];
            obj.Pending=obj.Pending(:);
        end
        function enqueue(obj,receipt)
            ix=find(string({obj.Completed.event_id})==receipt.event_id,1);
            if isempty(ix), obj.Completed(end+1,1)=receipt; else, obj.Completed(ix)=receipt; end
            obj.Completed=obj.Completed(:);
        end
        function releaseHandle(obj)
            if ~isempty(obj.Port)
                try, obj.PortFcn('Close',obj.Port); catch, end
                obj.Port=[];
            end
        end
    end
end

function flags=addFlag(flags,value)
if strlength(flags)==0, flags=value;
elseif ~any(split(flags,"|")==value), flags=flags+"|"+value;
end
end

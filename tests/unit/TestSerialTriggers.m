classdef TestSerialTriggers < matlab.unittest.TestCase
    % Serial (COM port, e.g. BioSemi USB trigger) triggers: one byte per event.
    methods (Test)
        function portOpensWithTheConfiguredSettingsAndLowLines(tc)
            [o,f]=TestSerialTriggers.output(); cleanup=onCleanup(@() delete(o)); %#ok<NASGU>
            open=f.Calls{1};
            tc.verifyEqual(open(1:2),{'OpenSerialPort','COM3'});
            tc.verifyEqual(open{3},'BaudRate=115200 DataBits=8 Parity=None StopBits=1 FlowControl=None');
            tc.verifyEqual(f.Calls{2}{1},'Purge');
            tc.verifyEqual(f.Written(:,2),0);          % all trigger lines start low
            tc.verifyEqual(o.Backend.Metadata.port,"COM3");
            tc.verifyEqual(o.Backend.Metadata.timing,"wav");
            tc.verifyEqual(o.Backend.Metadata.codes.blank_onset,4);
            tc.verifyEmpty(f.codes());
            o.close();
        end
        function wavTimingWritesAtThePlannedPulseTime(tc)
            % The WAV pulse starts at the predicted onset; so does the byte,
            % although the Flip returned earlier.
            [o,f]=TestSerialTriggers.output(); cleanup=onCleanup(@() delete(o)); %#ok<NASGU>
            c=ephys.context("video",1,"movie_fw.mp4");
            r=o.schedule("video_onset",c,10.2);
            tc.verifyEqual(r.status,"queued");
            tc.verifyEqual(r.serial_code,3);
            tc.verifyEqual(r.trigger_key,"video_onset");
            tc.verifyEmpty(f.codes());                  % nothing before the Flip
            f.Now=10.1925;                              % the onset Flip returned
            row=o.release(r.event_id,10.1924);
            tc.verifyEqual(row.status,"complete");
            tc.verifyEqual(f.codes(),3);
            tc.verifyEqual(row.write_getsecs,10.2,'AbsTol',1e-12);
            tc.verifyEqual(row.audio_start_getsecs,10.2003,'AbsTol',1e-12);
            tc.verifyEqual(row.serial_write_getsecs,10.2003,'AbsTol',1e-12);
            tc.verifyEqual(row.serial_status,"complete");
            tc.verifyEqual(row.serial_qc_flags,"");
            row=o.associate(r.event_id,struct('seq',9,'stimulus',10.1924));
            tc.verifyEqual(row.audio_visual_delta_s,.0079,'AbsTol',1e-12);
            % A Flip that returns after the planned time cannot be undone.
            f.Now=10.3; o.poll();                       % the reset is done by then
            r=o.schedule("video_onset",c,10.5);
            f.Now=10.52;
            row=o.release(r.event_id,10.519);
            tc.verifyEqual(row.write_getsecs,10.52,'AbsTol',1e-12);
            tc.verifyEqual(row.serial_qc_flags,"serial_after_planned_time");
            o.close();
        end
        function flipTimingWritesAsSoonAsTheFlipReturns(tc)
            s=TestSerialTriggers.settings(); s.serial.timing='flip';
            [o,f]=TestSerialTriggers.output(s); cleanup=onCleanup(@() delete(o)); %#ok<NASGU>
            r=o.schedule("video_onset",ephys.context("video",1,"movie_fw.mp4"),10.2);
            f.Now=10.1925;
            row=o.release(r.event_id,10.1924);
            tc.verifyEqual(row.write_getsecs,10.1925,'AbsTol',1e-12);
            tc.verifyEqual(row.serial_qc_flags,"");
            o.close();
        end
        function linesReturnToZeroBetweenCodes(tc)
            [o,f]=TestSerialTriggers.output(); cleanup=onCleanup(@() delete(o)); %#ok<NASGU>
            c=ephys.context("video",1,"movie_fw.mp4");
            r=o.schedule("video_onset",c,10.1);
            f.Now=10.1; o.release(r.event_id,10.1);
            f.Now=10.105; o.poll();
            tc.verifyEqual(f.Written(end,2),3);         % 5 ms: still up
            f.Now=10.111; o.poll();
            tc.verifyEqual(f.Written(end,2),0);         % 10 ms after the write: low
            nonblocking=f.Calls{end};
            tc.verifyEqual(nonblocking([1 4]),{'Write',0});
            % The same code again, before its reset was due, still gets a 0 first.
            r=o.schedule("video_onset",c,10.2); f.Now=10.2; o.release(r.event_id,10.2);
            r=o.schedule("video_onset",c,10.204); f.Now=10.204; o.release(r.event_id,10.204);
            tc.verifyEqual(f.Written(end-2:end,2)',[3 0 3]);
            % Close keeps the last code up for its full width, then resets.
            o.close();
            tc.verifyEqual(f.Written(end,2),0);
            tc.verifyGreaterThanOrEqual(f.Written(end,1),10.204+.01);
            % At the poll, before the repeated code, and at close.
            tc.verifyEqual(o.Backend.Metadata.reset_count,3);
            % reset_after_s 0 holds every code until the next one.
            s=TestSerialTriggers.settings(); s.serial.reset_after_s=0;
            [o2,f2]=TestSerialTriggers.output(s); cleanup2=onCleanup(@() delete(o2)); %#ok<NASGU>
            r=o2.schedule("video_onset",c,10.1); f2.Now=10.1; o2.release(r.event_id,10.1);
            f2.Now=11; o2.poll(); o2.close();
            tc.verifyEqual(f2.Written(:,2)',[0 3]);
        end
        function blankAndVideoEventsGetTheirOwnBytes(tc)
            [o,f]=TestSerialTriggers.output(); cleanup=onCleanup(@() delete(o)); %#ok<NASGU>
            r=o.schedule("blank_onset",ephys.context("video",2,""),10.0);
            tc.verifyEqual(r.trigger_key,"video_onset");   % the shared WAV key
            tc.verifyEqual(r.serial_code,4);               % its own serial byte
            o.release(r.event_id,10.0);
            r=o.emit("run_end",ephys.context("video",0,""),[],NaN,"");
            tc.verifyEqual(r.status,"complete");           % immediate: written at submit
            tc.verifyEqual(r.serial_code,2);
            tc.verifyEqual(f.codes(),[4 2]);
            o.close();
        end
        function cancelledEventIsNeverWritten(tc)
            [o,f]=TestSerialTriggers.output(); cleanup=onCleanup(@() delete(o)); %#ok<NASGU>
            c=ephys.context("video",1,"movie_fw.mp4");
            o.schedule("video_onset",c,10.2);
            o.cancelPending();
            rows=o.records();
            tc.verifyEqual(rows.status,"cancelled");
            tc.verifyEqual(rows.cancellation_status,"cancelled_before_start");
            tc.verifyEmpty(f.codes());
            % After the byte went out, cancelling reports that it already started.
            r=o.schedule("video_onset",c,10.0);
            o.release(r.event_id,10.0);
            receipt=o.Backend.cancel(r.event_id);
            tc.verifyEqual(receipt.cancellation_status,"already_started");
            tc.verifyEqual(f.codes(),3);
            o.close();
        end
        function armedEventsAreCancelledAtCloseAndFailuresRaise(tc)
            [o,f]=TestSerialTriggers.output(); cleanup=onCleanup(@() delete(o)); %#ok<NASGU>
            c=ephys.context("video",1,"movie_fw.mp4");
            o.schedule("video_onset",c,10.2);
            o.close();                        % armed only: nothing was sent
            tc.verifyEqual(o.records().status,"cancelled");
            tc.verifyEqual(o.records().cancellation_status,"never_released");
            tc.verifyEmpty(f.codes());
            tc.verifyEqual(f.Calls{end}{1},'Close');
            [o2,f2]=TestSerialTriggers.output(); cleanup2=onCleanup(@() delete(o2)); %#ok<NASGU>
            f2.FailWrite=true;
            r=o2.schedule("video_onset",c,10.0);
            tc.verifyError(@() o2.release(r.event_id,10.0),'ephys:TriggerFailure');
            tc.verifyEqual(o2.records().status,"failed");
            f3=FakeSerialPort(); f3.FailOpen=true;
            o3=ephys.TriggerOutput(TestSerialTriggers.settings(), ...
                TestSerialTriggers.backend(f3),30,@() f3.Now);
            tc.verifyError(@() o3.open(),'ephys:SerialPort');
        end
        function bothSendsTheWavPulseAndTheByteAtItsPlannedStart(tc)
            % markers.backend both: one clock drives the fake audio device and port.
            audio=FakeWavAudio(); port=FakeSerialPort(); port.ClockFcn=@() audio.Now;
            wav=TestWavTriggers.backend(audio);
            serial=ephys.SerialTriggerBackend(@(varargin) port.call(varargin{:}), ...
                @() audio.Now,@(s) audio.advance(s));
            settings=TestSerialTriggers.settings(); settings.backend="both";
            o=ephys.TriggerOutput(settings,ephys.CompositeTriggerBackend(wav,serial),30,@() audio.Now);
            cleanup=onCleanup(@() delete(o)); %#ok<NASGU>
            o.open();
            c=ephys.context("video",1,"movie_fw.mp4");
            r=o.schedule("video_onset",c,10.2);
            tc.verifyEqual(r.waveform_file,"TrigP16.wav");   % the WAV is booked ahead
            tc.verifyEqual(r.serial_code,3);
            tc.verifyTrue(isnan(r.serial_write_getsecs));
            tc.verifyEmpty(port.codes());
            audio.Now=10.1925;                               % the onset Flip returned
            o.release(r.event_id,10.1924);
            tc.verifyEqual(port.codes(),3);
            % Polls bring the WAV start; they keep the serial fields.
            audio.Now=10.21; o.poll();
            row=o.records();
            tc.verifyEqual(row.status,"complete");
            tc.verifyEqual(row.audio_start_getsecs,10.2,'AbsTol',1e-12);
            % The write starts at the WAV's planned start and takes 0.3 ms.
            tc.verifyEqual(row.serial_write_getsecs,10.2003,'AbsTol',1e-9);
            tc.verifyEqual(row.serial_status,"complete");
            tc.verifyEqual(row.serial_qc_flags,"");
            row=o.associate(r.event_id,struct('seq',3,'stimulus',10.1924));
            tc.verifyEqual(row.audio_visual_delta_s,.0076,'AbsTol',1e-12);   % still the WAV's
            tc.verifyEqual(row.serial_write_getsecs,10.2003,'AbsTol',1e-9);
            text=evalc('summary=ephys.printSerialTriggerSummary(o.records());');
            tc.verifyEqual(summary.count,1);
            tc.verifyEqual(summary.minus_wav_planned_ms,.3,'AbsTol',1e-6);
            tc.verifyEqual(summary.minus_wav_start_ms,.3,'AbsTol',1e-6);
            tc.verifySubstring(text,'serial - WAV planned start: median +0.300 ms');
            tc.verifySubstring(text,'serial - WAV reported start: median +0.300 ms');
            tc.verifySubstring(text,'serial - visual Flip: median +7.900 ms');
            % Q before the Flip: both are cancelled and no byte goes out.
            r=o.schedule("video_onset",c,10.9);
            o.cancelPending();
            rows=o.records();
            tc.verifyEqual(rows(2).status,"cancelled");
            tc.verifyEqual(rows(2).serial_status,"cancelled");
            tc.verifyEqual(port.codes(),3);
            o.close();
            tc.verifyFalse(port.Open);
            % A failed serial write is recorded without stopping the WAV pulses.
            audio2=FakeWavAudio(); port2=FakeSerialPort(); port2.ClockFcn=@() audio2.Now;
            serial2=ephys.SerialTriggerBackend(@(varargin) port2.call(varargin{:}), ...
                @() audio2.Now,@(s) audio2.advance(s));
            o2=ephys.TriggerOutput(settings,ephys.CompositeTriggerBackend( ...
                TestWavTriggers.backend(audio2),serial2),30,@() audio2.Now);
            cleanup2=onCleanup(@() delete(o2)); %#ok<NASGU>
            o2.open(); port2.FailWrite=true;
            r=o2.schedule("video_onset",c,10.2);
            audio2.Now=10.1925; row=o2.release(r.event_id,10.1924);
            tc.verifyEqual(row.serial_status,"failed");
            tc.verifySubstring(row.serial_qc_flags,"serial_write_failed");
            tc.verifyEqual(row.status,"queued");
            audio2.Now=10.21; o2.poll();
            tc.verifyEqual(o2.records().status,"complete");
            o2.close();
        end
        function responsesGetTheirOwnBytesAfterTheLinesClear(tc)
            % A judgment key press: code 8 forward, 9 backward, written at
            % once on free lines, else after the reset and MinLowS at 0.
            tc.verifyEqual(ephys.markerKey("video_response","backward"),"video_response_backward");
            tc.verifyError(@() ephys.markerKey("video_response","yes"),'ephys:TriggerResponse');
            [o,f]=TestSerialTriggers.output(); cleanup=onCleanup(@() delete(o)); %#ok<NASGU>
            c=ephys.context("video",1,"movie_fw.mp4");
            r=o.emit("video_response",c,[],9.99,"forward");
            tc.verifyEqual([r.trigger_key r.status r.response_type],["video_response_forward" "complete" "forward"]);
            tc.verifyEqual(r.serial_code,8);
            tc.verifyEqual(r.input_getsecs,9.99);
            tc.verifyEqual(f.codes(),8);
            % A second press while 8 is up is held.
            r=o.emit("video_response",c,[],10.001,"backward");
            tc.verifyEqual(r.status,"queued");
            tc.verifyEqual(f.codes(),8);
            f.Now=10.011; o.poll();                  % reset due: lines to 0
            tc.verifyEqual(f.codes(),8);             % still held: 0 not yet long enough
            f.Now=10.0131; o.poll();
            tc.verifyEqual(f.codes(),[8 9]);
            rows=o.records();
            tc.verifyEqual(rows(2).status,"complete");
            tc.verifyEqual(rows(2).serial_write_getsecs,10.0134,'AbsTol',1e-9);
            tc.verifyEqual(f.Written(end-1,2),0);    % a 0 between the two codes
            text=evalc('summary=ephys.printSerialTriggerSummary(o.records());');
            tc.verifyEqual(summary.response_delay_ms,1000*[10.0006-9.99 10.0134-10.001],'AbsTol',1e-6);
            tc.verifySubstring(text,'response byte - key press');
            % Q drops a held response; close sends one still held.
            r=o.emit("video_response",c,[],10.014,"forward");
            o.cancelPending();
            rows=o.records();
            tc.verifyEqual(rows(end).status,"cancelled");
            r=o.emit("video_response",c,[],10.015,"forward"); %#ok<NASGU>
            o.close();
            tc.verifyEqual(f.codes(),[8 9 8]);
            tc.verifyEqual(f.Written(end,2),0);       % and the lines end low
            % A failed response byte is logged; the run goes on.
            [o,f]=TestSerialTriggers.output(); cleanup=onCleanup(@() delete(o)); %#ok<NASGU>
            f.FailWrite=true;
            r=o.emit("video_response",c,[],9.99,"forward");
            tc.verifyEqual(r.status,"failed");
            tc.verifyTrue(r.qc_only_failure);
            o.close();
        end
        function bothSendsResponsesAsAWavPulseAndAByte(tc)
            % A judgment press: the shared TrigN16 pulse and the byte (8 or 9).
            audio=FakeWavAudio(); port=FakeSerialPort(); port.ClockFcn=@() audio.Now;
            serial=ephys.SerialTriggerBackend(@(varargin) port.call(varargin{:}), ...
                @() audio.Now,@(s) audio.advance(s));
            settings=TestSerialTriggers.settings(); settings.backend="both";
            o=ephys.TriggerOutput(settings,ephys.CompositeTriggerBackend( ...
                TestWavTriggers.backend(audio),serial),30,@() audio.Now);
            cleanup=onCleanup(@() delete(o)); %#ok<NASGU>
            o.open();
            c=ephys.context("video",1,"movie_fw.mp4");
            r=o.emit("video_response",c,[],10.04,"forward");
            tc.verifyEqual(r.waveform_file,"TrigN16.wav");
            tc.verifyEqual(r.serial_code,8);
            tc.verifyEqual(r.serial_status,"complete");      % the byte at once
            tc.verifyEqual(r.sync_status,"nonvisual");
            tc.verifyEqual(port.codes(),8);
            audio.Now=10.06; o.poll();
            rows=o.records();
            tc.verifyEqual(rows(1).status,"complete");
            tc.verifyEqual(rows(1).audio_start_getsecs,10,'AbsTol',1e-9);   % played at once
            tc.verifyEqual(rows(1).audio_qc_flags,"");
            % A press shortly before a booked onset pulse: the pulse is moved
            % to just after it; the byte still goes out at once.
            r=o.schedule("video_onset",c,10.2);
            audio.Now=10.15; o.poll();
            r2=o.emit("video_response",c,[],10.15,"backward");
            width=100/48000;
            tc.verifyEqual(r2.planned_audio_getsecs,10.2+width+.01,'AbsTol',1e-9);
            tc.verifySubstring(r2.audio_qc_flags,"response_moved_after_booked_pulse");
            tc.verifyEqual(port.codes(),[8 9]);
            % A second press while that pulse is still booked: byte only.
            r3=o.emit("video_response",c,[],10.16,"forward");
            tc.verifyTrue(isnan(r3.audio_start_getsecs));
            tc.verifySubstring(r3.audio_qc_flags,"wav_response_not_played");
            audio.Now=10.1925; o.release(r.event_id,10.1924);   % the onset byte
            audio.Now=10.3; o.poll(); audio.Now=10.31; o.poll(); audio.Now=10.32; o.poll();
            rows=o.records();
            tc.verifyEqual([rows.status],repmat("complete",1,4));
            tc.verifyEqual(port.codes(),[8 9 3 8]);
            tc.verifyEqual(rows(3).audio_start_getsecs,10.2+width+.01,'AbsTol',1e-9);
            o.close();
        end
        function scheduledBackendsIgnoreRelease(tc)
            o=ephys.TriggerOutput(TestWavTriggers.settings(),ephys.DummyTriggerBackend(@() 10),30,@() 10);
            o.open();
            r=o.schedule("video_onset",ephys.context("video",1,"movie_fw.mp4"),10.2);
            tc.verifyEmpty(o.release(r.event_id,10.2));
            tc.verifyEqual(o.records().status,"queued");
        end
        function configIsCheckedBeforeAnyPortOpens(tc)
            s=TestSerialTriggers.settings();
            tc.verifyEqual(ephys.serialTriggerCodes(s.serial).fixation_onset,7);
            bad=s.serial; bad.port='';
            tc.verifyError(@() ephys.serialTriggerCodes(bad),'ephys:SerialPort');
            bad=s.serial; bad.codes.blank_onset=3;
            tc.verifyError(@() ephys.serialTriggerCodes(bad),'ephys:SerialCode');
            bad=s.serial; bad.codes.run_end=0;
            tc.verifyError(@() ephys.serialTriggerCodes(bad),'ephys:SerialCode');
            bad=s.serial; bad.codes.run_end=256;
            tc.verifyError(@() ephys.serialTriggerCodes(bad),'ephys:SerialCode');
            bad=s.serial; bad.codes=rmfield(bad.codes,'fixation_onset');
            tc.verifyError(@() ephys.serialTriggerCodes(bad),'ephys:SerialCode');
            bad=s.serial; bad.baud_rate=0;
            tc.verifyError(@() ephys.serialTriggerCodes(bad),'ephys:SerialConfig');
            bad=s.serial; bad.timing='early';
            tc.verifyError(@() ephys.serialTriggerCodes(bad),'ephys:SerialConfig');
            bad=s.serial; bad.reset_after_s=-1;
            tc.verifyError(@() ephys.serialTriggerCodes(bad),'ephys:SerialConfig');
            % The run configuration accepts the serial backend with its port set.
            root=ephys.projectRoot();
            [c,~]=ephys.loadConfig("video",fullfile(root,'config','runs','debug_blank.yml'), ...
                testSite(),true,"");
            tc.verifyEqual(string(c.markers.serial.timing),"wav");
            tc.verifyEqual(c.markers.serial.reset_after_s,.01);
            c.markers.backend="serial"; c.markers.serial.port="COM3";
            ephys.validateConfig(c);
            c.markers.serial.port="";
            tc.verifyError(@() ephys.validateConfig(c),'ephys:SerialPort');
            c.markers.backend="parallel";
            tc.verifyError(@() ephys.validateConfig(c),'ephys:BackendSelection');
        end
    end
    methods (Static)
        function s=settings()
            s=TestWavTriggers.settings();
            s.backend="serial";
            s.serial=struct('port','COM3','baud_rate',115200,'port_config','', ...
                'timing','wav','reset_after_s',.01, ...
                'codes',struct('run_start',1,'run_end',2,'video_onset',3,'blank_onset',4, ...
                    'fixation_onset',7,'video_response_forward',8,'video_response_backward',9));
        end
        function b=backend(f)
            b=ephys.SerialTriggerBackend(@(varargin) f.call(varargin{:}),@() f.Now, ...
                @(s) f.advance(s));
        end
        function [o,f]=output(settings)
            if nargin<1, settings=TestSerialTriggers.settings(); end
            f=FakeSerialPort(); b=TestSerialTriggers.backend(f);
            o=ephys.TriggerOutput(settings,b,30,@() f.Now);
            o.open();
        end
    end
end

classdef TestFixedFixationRuntime < matlab.unittest.TestCase
    % Exercise the real Session refresh loop using an isolated clock/display.
    properties
        Folder
        SteadyFlip = false % display.steady_flip for createJob; held unless a test sets it.
        FinalSeconds = 0 % Final baseline duration for createJob.
        ResponseSeconds = 0 % protocol.video_response_s for createJob.
    end
    methods (TestMethodSetup)
        function isolateDevices(tc)
            fixture=tc.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture);
            tc.Folder=fixture.Folder;
            tc.writeStub('Screen',[
                "function varargout=Screen(varargin)"
                "[varargout{1:nargout}]=TestFixedFixationRuntime.sim('screen',varargin{:});"
                "end"]);
            tc.writeStub('GetSecs',[
                "function value=GetSecs"
                "value=TestFixedFixationRuntime.sim('time');"
                "end"]);
            tc.writeStub('WaitSecs',[
                "function WaitSecs(varargin)"
                "TestFixedFixationRuntime.sim('wait',varargin{:});"
                "end"]);
            tc.writeStub('ismac',[
                "function value=ismac"
                "value=TestFixedFixationRuntime.sim('platform');"
                "end"]);
            for name=["HideCursor","ShowCursor","Priority","DrawFormattedText"]
                tc.writeStub(name,["function value="+name+"(varargin)";"value=0;";"end"]);
            end
            TestFixedFixationRuntime.sim('reset');
            tc.applyFixture(matlab.unittest.fixtures.PathFixture(tc.Folder));
            TestFixedFixationRuntime.clearStubs();
            tc.addTeardown(@TestFixedFixationRuntime.clearStubs);
        end
    end
    methods (Test)
        function baselineRequestsStayOnOriginalGridAndEndAtOriginalBoundary(tc)
            job=tc.createJob();
            job.run();
            rows=job.Log.Flips(1:job.Log.FlipCount);
            rows=rows(ismember([rows.phase],["initial_fixation","initial_fixation_end"]));
            refresh=rows(isfinite([rows.refresh_index]));
            tc.verifyNotEmpty(refresh);
            onset=rows(1).stimulus_onset_getsecs;
            expected=onset+[refresh.refresh_index]*job.IFI;
            tc.verifyEqual([refresh.refresh_target_getsecs],expected,'AbsTol',1e-10);
            tc.verifyEqual([refresh.requested_deadline_getsecs],expected-.5*job.IFI,'AbsTol',1e-10);
            tc.verifyEqual(rows(end).stimulus_onset_getsecs,onset+.2,'AbsTol',1e-10);
            tc.verifyTrue(all([refresh.refresh_skipped_slots]==0));
        end
        function drawingStallSkipsExpiredSlotsWithoutMovingThePhaseClock(tc)
            TestFixedFixationRuntime.sim('set','stallOnDraw',3);
            TestFixedFixationRuntime.sim('set','stallSeconds',.065);
            job=tc.createJob();
            job.run();
            rows=job.Log.Flips(1:job.Log.FlipCount);
            rows=rows(ismember([rows.phase],["initial_fixation","initial_fixation_end"]));
            refresh=rows(isfinite([rows.refresh_index]));
            onset=rows(1).stimulus_onset_getsecs;
            tc.verifyGreaterThan(refresh(1).refresh_index,1);
            tc.verifyGreaterThan(refresh(1).refresh_skipped_slots,0);
            tc.verifyEqual([refresh.refresh_target_getsecs], ...
                onset+[refresh.refresh_index]*job.IFI,'AbsTol',1e-10);
            tc.verifyTrue(all([refresh.flip_submit_getsecs]<[refresh.refresh_target_getsecs]));
            tc.verifyEqual(rows(end).stimulus_onset_getsecs,onset+.2,'AbsTol',1e-10);
        end
        function quitDetectedAfterPreparationPreventsThePendingRefresh(tc)
            TestFixedFixationRuntime.sim('set','stallOnDraw',3);
            TestFixedFixationRuntime.sim('set','stallSeconds',.010);
            TestFixedFixationRuntime.sim('set','quitAt',10+1/60+.005);
            job=tc.createJob();
            tc.verifyError(@() job.run(),'ephys:UserAbort');
            state=TestFixedFixationRuntime.sim('state');
            tc.verifyEqual(numel(state.requests),2);
            tc.verifyEqual(job.Log.FlipCount,2);
            tc.verifyEqual(job.QuitInputTime,10+1/60+.010,'AbsTol',1e-10);
        end
        function macGuardReselectsAfterWaitOversleepWithoutCatchupFlips(tc)
            % Select the guard explicitly so this test also runs on Windows.
            TestFixedFixationRuntime.sim('set','macBackend',true);
            TestFixedFixationRuntime.sim('set','imagingMode',2^20);
            TestFixedFixationRuntime.sim('set','waitOvershoot',.040);
            job=tc.createJob();
            job.run();
            rows=job.Log.Flips(1:job.Log.FlipCount);
            rows=rows(ismember([rows.phase],["initial_fixation","initial_fixation_end"]));
            refresh=rows(isfinite([rows.refresh_index]));
            onset=rows(1).stimulus_onset_getsecs;
            tc.verifyGreaterThan(refresh(1).refresh_index,1);
            tc.verifyGreaterThan(refresh(1).refresh_skipped_slots,0);
            tc.verifyTrue(all([refresh.submission_mode]=="fixed_fixation_macos_target"));
            tc.verifyTrue(all([refresh.flip_submit_getsecs]< ...
                [refresh.refresh_target_getsecs]+.5*job.IFI));
            tc.verifyEqual([refresh.refresh_target_getsecs], ...
                onset+[refresh.refresh_index]*job.IFI,'AbsTol',1e-10);
            tc.verifyEqual(rows(end).stimulus_onset_getsecs,onset+.2,'AbsTol',1e-10);
        end
        function shortBaselineRecordsTheGuardWithoutDecision(tc)
            job=tc.createJob();
            job.run();
            % Refresh calibration: 100 samples, 0.2 ms spread target, 10 s timeout.
            state=TestFixedFixationRuntime.sim("state");
            tc.verifyEqual(state.flipIntervalArguments,{100,0.0002,10});
            tc.verifyEqual(job.RefreshGuard.status,"not_evaluated");
            events=job.Log.Events(1:job.Log.EventCount);
            guard=events([events.event_type]=="refresh_guard");
            tc.verifyNumElements(guard,1);
            tc.verifyEqual(guard.status,"not_evaluated");
            tc.verifyEqual(guard.trial_nr,0);
        end
        function healthyBaselinePassesWithoutDelayingTheFirstTrial(tc)
            job=tc.createJob(1.2);
            job.run();
            tc.verifyEqual(job.RefreshGuard.status,"passed");
            tc.verifyEqual(job.RefreshGuard.presented_slots,job.RefreshGuard.available_slots);
            % The live decision reads slot indices only; metrics come after the run.
            tc.verifyTrue(isnan(job.RefreshGuard.interval_median_ms));
            rows=job.Log.Flips(1:job.Log.FlipCount);
            baseline=rows([rows.phase]=="initial_fixation");
            boundary=rows([rows.phase]=="initial_fixation_end");
            first=rows([rows.phase]=="pre_fixation");
            % Baseline duration and the first trial's refresh are unchanged.
            tc.verifyEqual(boundary.stimulus_onset_getsecs, ...
                baseline(1).stimulus_onset_getsecs+1.2,'AbsTol',1e-10);
            tc.verifyEqual(first(1).stimulus_onset_getsecs, ...
                boundary.stimulus_onset_getsecs+job.IFI,'AbsTol',1e-10);
        end
        function audioIsScheduledOnTheLoggedFlipTimeline(tc)
            job=tc.createJob(.2,true);
            job.run();
            markers=job.Triggers.records();
            tc.verifyEqual(sort([markers.event_type]), ...
                sort(["run_start","blank_onset","blank_onset","run_end"]));
            rows=job.Log.flipRecords();
            for k=1:numel(markers)
                m=markers(k);
                flip=rows([rows.flip_seq]==m.associated_flip_seq);
                tc.verifyNumElements(flip,1);
                % Each pulse targets the frame its Flip request presents: the
                % first refresh after the request on the logged timeline.
                tc.verifyEqual(m.planned_audio_getsecs,flip.stimulus_onset_getsecs, ...
                    'AbsTol',1e-9,char(m.event_type));
                lead=m.planned_audio_getsecs-flip.requested_deadline_getsecs;
                tc.verifyGreaterThan(lead,0,char(m.event_type));
                tc.verifyLessThanOrEqual(lead,job.IFI+1e-9,char(m.event_type));
                if m.event_type=="blank_onset"
                    % Trial boundaries request half a refresh early, in every trial.
                    tc.verifyEqual(lead,.5*job.IFI,'AbsTol',1e-9,char(m.event_type));
                end
            end
        end
        function slowBaselineLoopStopsBeforeTheFirstTrial(tc)
            % Every draw costs 100 ms, so most baseline refresh slots expire.
            TestFixedFixationRuntime.sim('set','stallEachDraw',.1);
            job=tc.createJob(1.2);
            tc.verifyError(@() job.run(),'ephys:RefreshGuard');
            tc.verifyEqual(job.RefreshGuard.status,"failed");
            tc.verifyLessThan(job.RefreshGuard.presented_fraction,.9);
            % A failure stops the run, so its message includes the interval.
            tc.verifyGreaterThan(job.RefreshGuard.interval_median_ms,50);
            tc.verifySubstring(char(job.RefreshGuard.message),'median refresh interval');
            rows=job.Log.Flips(1:job.Log.FlipCount);
            tc.verifyTrue(any([rows.phase]=="initial_fixation_end"));
            tc.verifyTrue(all([rows.trial_nr]==0));
            events=job.Log.Events(1:job.Log.EventCount);
            guard=events([events.event_type]=="refresh_guard");
            tc.verifyNumElements(guard,1);
            tc.verifyEqual(guard.status,"failed");
            tc.verifyFalse(any([events.event_type]=="pre_fixation_onset"));
        end
    end
    methods (Test)
        function acquisitionRunUsesDatedFolderAndKeepsReplacedOutput(tc)
            root=fullfile(tc.Folder,'outputs');
            old=fullfile(root,'2026-10-25','fixed_fixation');
            mkdir(old);
            fid=fopen(fullfile(old,'old_markers.tsv'),'w'); fprintf(fid,'kept\n'); fclose(fid);
            runOutput=struct('root',root,'collection_date',"2026-10-25", ...
                'overwrite',true,'replaced_output',"");
            job=tc.createJob(.2,false,runOutput);
            tc.verifyEqual(job.OutputDir,string(old));
            replaced=job.Config.run_output.replaced_output;
            tc.verifyTrue(startsWith(replaced,string(old)+"_replaced-"));
            tc.verifyTrue(isfile(fullfile(replaced,'old_markers.tsv')));
            tc.verifyEmpty(dir(fullfile(old,'*.tsv')));
            job.run();
            tc.verifyGreaterThan(job.Log.FlipCount,0);
            % A refused repeat must leave the existing recording untouched.
            fid=fopen(fullfile(old,'fixed_fixation_manifest.json'),'w'); fprintf(fid,'kept'); fclose(fid);
            before=string({dir(old).name});
            runOutput.overwrite=false;
            lastwarn('','');
            tc.verifyError(@() tc.createJob(.2,false,runOutput),'ephys:OutputExists');
            % close() on the unfinished object must finish cleanly.
            [~,warningId]=lastwarn;
            tc.verifyNotEqual(warningId,'MATLAB:class:DestructorError');
            tc.verifyEqual(string({dir(old).name}),before);
            tc.verifyEqual(fileread(fullfile(old,'fixed_fixation_manifest.json')),'kept');
        end
    end
    methods (Test)
        function serialBytesFollowTheirFlipsAtTheWavTime(tc)
            % markers.backend serial: each byte is written after its event's
            % Flip returned, at the time the WAV pulse would start, in held
            % and steady modes alike.
            for steady=[false true]
                tc.SteadyFlip=steady;
                % The scripted input sends Space once per run.
                TestFixedFixationRuntime.sim('set','spaceSent',false);
                % The port follows the session clock; its writes take no time.
                port=FakeSerialPort(); port.ClockFcn=@GetSecs; port.WriteSeconds=0;
                backend=ephys.SerialTriggerBackend(@(varargin) port.call(varargin{:}), ...
                    @GetSecs,@(s) WaitSecs(s));
                job=tc.createJob(.2,true,[],backend);
                job.run();
                job.close();   % as runSession does: the port closes with the session
                markers=job.Triggers.records();
                rows=job.Log.flipRecords();
                tc.verifyEqual([markers.status],repmat("complete",1,4));
                tc.verifyEqual(port.codes(),[1 4 4 2]);
                tc.verifyEqual([markers.serial_code],[1 4 4 2]);
                for k=1:numel(markers)
                    flip=rows([rows.flip_seq]==markers(k).associated_flip_seq);
                    tc.verifyNumElements(flip,1);
                    % After the Flip returned and not before the WAV time.
                    tc.verifyGreaterThanOrEqual(markers(k).write_getsecs,flip.flip_return_getsecs);
                    tc.verifyGreaterThanOrEqual(markers(k).write_getsecs, ...
                        markers(k).planned_audio_getsecs-1e-9);
                    next=rows([rows.flip_seq]==flip.flip_seq+1);
                    if ~isempty(next)
                        tc.verifyLessThanOrEqual(markers(k).audio_start_getsecs,next.flip_submit_getsecs);
                    end
                    tc.verifyEqual(markers(k).audio_visual_delta_s, ...
                        markers(k).audio_start_getsecs-flip.stimulus_onset_getsecs,'AbsTol',1e-12);
                end
                tc.verifyFalse(port.Open);
                tc.verifyEqual(port.Written(end,2),0);   % lines low at the end
            end
        end
        function heldModeKeepsOneFlipBeforeEachOnset(tc)
            job=tc.createJob(.2,true);
            job.run();
            tc.verifyEqual(job.DisplayTiming.onset_flip_mode,"held");
            rows=job.Log.flipRecords();
            for trial=1:2
                tc.verifyNumElements(rows([rows.trial_nr]==trial & [rows.phase]=="pre_fixation"),1);
            end
            onsets=rows([rows.phase]=="blank" & [rows.phase_flip_seq]==1);
            tc.verifyEqual(unique([onsets.submission_mode]),"direct");
        end
        function steadyFlipRefreshesEveryFrameUpToEachOnset(tc)
            tc.SteadyFlip=true;
            job=tc.createJob(.2,true);
            job.run();
            tc.verifyEqual(job.DisplayTiming.onset_flip_mode,"steady");
            rows=job.Log.flipRecords();
            markers=job.Triggers.records();
            onsets=markers([markers.event_type]=="blank_onset");
            tc.verifyNumElements(onsets,2);
            lead=job.Config.markers.wav.minimum_lead_s;
            for m=onsets(:)'
                onset=rows([rows.flip_seq]==m.associated_flip_seq);
                held=rows([rows.trial_nr]==onset.trial_nr & [rows.phase]=="pre_fixation");
                anchor=held(1).stimulus_onset_getsecs;
                slot=round(job.Config.protocol.video_pre_fixation_s/job.IFI);
                % Every refresh between the pre-fixation onset and the onset
                % slot was flipped, and the onset landed on its slot.
                tc.verifyEqual([held(2:end).refresh_index],1:slot-1);
                tc.verifyEqual(onset.stimulus_onset_getsecs,anchor+slot*job.IFI,'AbsTol',1e-9);
                tc.verifyEqual(onset.submission_mode,"steady_direct");
                % The WAV targets that slot at the usual lead, and refreshing
                % continued after it was reserved.
                tc.verifyEqual(m.planned_audio_getsecs,onset.stimulus_onset_getsecs,'AbsTol',1e-9);
                tc.verifyGreaterThanOrEqual(m.planned_audio_getsecs-m.write_getsecs,lead);
                tc.verifyTrue(any([held.flip_submit_getsecs]>m.write_getsecs));
            end
        end
        function quitDuringSteadyRefreshCancelsTheReservedOnset(tc)
            tc.SteadyFlip=true;
            TestFixedFixationRuntime.sim('set','quitWhenReserved',true);
            job=tc.createJob(.2,true);
            tc.verifyError(@() job.run(),'ephys:UserAbort');
            job.stopPresentation();
            markers=job.Triggers.records();
            onset=markers([markers.event_type]=="blank_onset");
            tc.verifyNumElements(onset,1);
            tc.verifyEqual(onset.status,"cancelled");
            rows=job.Log.flipRecords();
            tc.verifyFalse(any([rows.phase]=="blank"));
        end
        function steadyFlipRefreshesTheFinalBaselineUpToRunEnd(tc)
            tc.SteadyFlip=true;
            tc.FinalSeconds=.2;
            job=tc.createJob(.2,true);
            job.run();
            rows=job.Log.flipRecords();
            held=rows([rows.phase]=="final_fixation");
            endFlip=rows([rows.phase]=="final_fixation_end");
            tc.verifyNumElements(endFlip,1);
            slot=round(.2/job.IFI);
            tc.verifyEqual([held(2:end).refresh_index],1:slot-1);
            tc.verifyEqual(endFlip.stimulus_onset_getsecs, ...
                held(1).stimulus_onset_getsecs+slot*job.IFI,'AbsTol',1e-9);
            tc.verifyEqual(endFlip.submission_mode,"steady_direct");
            markers=job.Triggers.records();
            runEnd=markers([markers.event_type]=="run_end");
            tc.verifyNumElements(runEnd,1);
            tc.verifyEqual(runEnd.associated_flip_seq,endFlip.flip_seq);
            tc.verifyEqual(runEnd.planned_audio_getsecs,endFlip.stimulus_onset_getsecs,'AbsTol',1e-9);
        end
        function steadyFlipKeepsTheMacExternalTargetWait(tc)
            % The Mac external-backend submission policy applies unchanged.
            TestFixedFixationRuntime.sim('set','macBackend',true);
            TestFixedFixationRuntime.sim('set','imagingMode',2^20);
            tc.SteadyFlip=true;
            job=tc.createJob(.2,true);
            job.run();
            rows=job.Log.flipRecords();
            onsets=rows([rows.phase]=="blank" & [rows.phase_flip_seq]==1);
            tc.verifyEqual(unique([onsets.submission_mode]),"steady_macos_external_target");
            held=rows([rows.trial_nr]==1 & [rows.phase]=="pre_fixation");
            tc.verifyTrue(all([held(2:end).submission_mode]=="fixed_fixation_macos_target"));
            slot=round(job.Config.protocol.video_pre_fixation_s/job.IFI);
            tc.verifyEqual(onsets(1).stimulus_onset_getsecs, ...
                held(1).stimulus_onset_getsecs+slot*job.IFI,'AbsTol',1e-9);
        end
        function steadyFlipSettingIsOnByDefaultAndLogical(tc)
            shared=ephys.readYaml(fullfile(ephys.projectRoot(),'config','experiment.yml'));
            tc.verifyEqual(shared.display.steady_flip,true);
            schedule=fullfile(ephys.projectRoot(),'config','runs','debug_blank.yml');
            [c,~]=ephys.loadConfig("video",schedule,testSite(),true,"");
            c.display.steady_flip=1;
            tc.verifyError(@() ephys.validateConfig(c),'ephys:SteadyFlipConfig');
        end
    end
    methods (Test)
        function responsePhaseFollowsEachOffsetBeforeThePostFixation(tc)
            % protocol.video_response_s: fixation from the offset Flip, then
            % the post-fixation; the next trial starts one post-fixation later.
            % A blank's response phase always runs its full length.
            tc.ResponseSeconds=.1;
            job=tc.createJob(.2,true);
            job.run();
            events=job.Log.eventRecords();
            rows=job.Log.flipRecords();
            offsets=events([events.event_type]=="blank_offset");
            ends=events([events.event_type]=="response_end");
            tc.verifyNumElements(ends,2);
            tc.verifyEqual([offsets.phase],["response" "response"]);
            for k=1:2
                % The response phase ends on its grid, one response duration on.
                tc.verifyEqual(ends(k).onset_getsecs,offsets(k).onset_getsecs+.1,'AbsTol',job.IFI+1e-9);
                tc.verifyEqual(ends(k).planned_onset_getsecs,offsets(k).onset_getsecs+.1,'AbsTol',1e-9);
                inPhase=rows([rows.trial_nr]==offsets(k).trial_nr & [rows.phase]=="response");
                tc.verifyGreaterThan(numel(inPhase),1);   % refreshed through the phase
            end
            starts=events([events.event_type]=="pre_fixation_onset");
            tc.verifyEqual(starts(2).onset_getsecs,ends(1).onset_getsecs+.02,'AbsTol',job.IFI+1e-9);
            % Blanks need no answer: no arrows, no feedback dot, no feedback event.
            tc.verifyEqual(TestFixedFixationRuntime.sim('state').polys,0);
            tc.verifyEqual(TestFixedFixationRuntime.sim('state').ovals,0);
            tc.verifyFalse(any([events.event_type]=="no_response_feedback"));
        end
        function onlyResponsePhasePressesAreTriggered(tc)
            % The answer window is the response phase: a press there sends a
            % response trigger (in a blank too, unscored), a press during the
            % blank itself is logged only. A blank's phase is not shortened.
            % The simulated session is deterministic: a first run gives the
            % blank's times for the presses of the next runs.
            tc.ResponseSeconds=.3;
            job=tc.createJob(.2,true);
            job.run();
            events=job.Log.eventRecords();
            blankOnset=events(find([events.event_type]=="blank_onset",1)).onset_getsecs;
            blankOffset=events(find([events.event_type]=="blank_offset",1)).onset_getsecs;
            for k=1:2
                TestFixedFixationRuntime.sim('reset');
                TestFixedFixationRuntime.sim('set','pressKey',"rightarrow");
                inResponse=k==1;
                pressAt=blankOnset+.05;
                if inResponse, pressAt=blankOffset+.05; end
                TestFixedFixationRuntime.sim('set','pressAt',pressAt);
                job=tc.createJob(.2,true);
                job.run();
                events=job.Log.eventRecords();
                judgments=events([events.event_type]=="video_judgment");
                tc.verifyNumElements(judgments,1);
                tc.verifyEqual(judgments.response,"rightarrow");
                tc.verifyEqual(judgments.response_type,"forward");
                tc.verifyGreaterThanOrEqual(judgments.input_getsecs,pressAt);
                markers=job.Triggers.records();
                response=markers([markers.event_type]=="video_response");
                if inResponse
                    tc.verifyNumElements(response,1);
                    tc.verifyEqual(response.trigger_key,"video_response_forward");
                    tc.verifyEqual(response.condition,"blank");
                    tc.verifyEqual(response.input_getsecs,judgments.input_getsecs);
                    tc.verifyEqual(judgments.marker_event_id,response.event_id);
                else
                    tc.verifyEmpty(response);   % during the blank: no window yet
                    tc.verifyEqual(judgments.marker_event_id,"");
                end
                ends=events([events.event_type]=="response_end");
                tc.verifyEqual(ends(1).onset_getsecs,blankOffset+.3,'AbsTol',job.IFI+1e-9);
                tc.verifyEqual(TestFixedFixationRuntime.sim('state').ovals,0);
                tc.verifyFalse(any([events.event_type]=="no_response_feedback"));
            end
            % Any other key stays an ordinary key press.
            TestFixedFixationRuntime.sim('reset');
            TestFixedFixationRuntime.sim('set','pressKey',"x");
            TestFixedFixationRuntime.sim('set','pressAt',blankOffset+.05);
            job=tc.createJob(.2,true);
            job.run();
            events=job.Log.eventRecords();
            tc.verifyEmpty(events([events.event_type]=="video_judgment"));
            tc.verifyTrue(any([events.event_type]=="key_press" & [events.response]=="x"));
        end
        function answerEndsAScoredResponsePhase(tc)
            % A video's window (the probe scores the blanks as videos): its
            % answer ends the response phase at the next refreshes and the
            % post-fixation follows without a dot; a window without one
            % times out and shows the no-answer dot.
            tc.ResponseSeconds=.3;
            job=tc.createJob(.2,true);
            job.ScoreBlanks=true;
            job.run();
            events=job.Log.eventRecords();
            offsets=events([events.event_type]=="blank_offset");
            ends=events([events.event_type]=="response_end");
            for k=1:2   % no answer: both time out
                tc.verifyEqual(ends(k).onset_getsecs,offsets(k).onset_getsecs+.3,'AbsTol',job.IFI+1e-9);
            end
            tc.verifyNumElements(events([events.event_type]=="no_response_feedback"),2);
            tc.verifyGreaterThan(TestFixedFixationRuntime.sim('state').ovals,0);
            % The response arrows (two triangles) on every response-phase
            % frame, from the offset Flip on; none in other phases.
            rows=job.Log.flipRecords();
            responseFrames=sum([rows.phase]=="response");
            polys=TestFixedFixationRuntime.sim('state').polys;
            tc.verifyGreaterThanOrEqual(polys,2*responseFrames);
            tc.verifyLessThanOrEqual(polys,2*(responseFrames+2));   % a drawn, unsubmitted frame

            TestFixedFixationRuntime.sim('reset');
            TestFixedFixationRuntime.sim('set','pressKey',"leftarrow");
            pressAt=offsets(1).onset_getsecs+.05;
            TestFixedFixationRuntime.sim('set','pressAt',pressAt);
            job=tc.createJob(.2,true);
            job.ScoreBlanks=true;
            job.run();
            events=job.Log.eventRecords();
            ends=events([events.event_type]=="response_end");
            % Trial 1 ends within a few refreshes of its answer.
            tc.verifyGreaterThan(ends(1).onset_getsecs,pressAt);
            tc.verifyLessThanOrEqual(ends(1).onset_getsecs,pressAt+3*job.IFI+1e-9);
            tc.verifyEqual(ends(1).detail,"Answered: the response phase ended at the answer");
            starts=events([events.event_type]=="pre_fixation_onset");
            tc.verifyEqual(starts(2).onset_getsecs,ends(1).onset_getsecs+.02,'AbsTol',job.IFI+1e-9);
            % Only trial 2 (no answer) gets the no-answer dot.
            feedback=events([events.event_type]=="no_response_feedback");
            tc.verifyNumElements(feedback,1);
            tc.verifyEqual(feedback.trial_nr,2);
            markers=job.Triggers.records();
            tc.verifyNumElements(markers([markers.event_type]=="video_response"),1);
        end
    end
    methods (Access=private)
        function writeStub(tc,name,lines)
            fid=fopen(fullfile(tc.Folder,char(name+".m")),'w');
            guard=onCleanup(@() fclose(fid)); %#ok<NASGU>
            fprintf(fid,'%s\n',char(join(lines,newline)));
        end
        function job=createJob(tc,initialSeconds,withMarkers,runOutput,backend)
            if nargin<2, initialSeconds=.2; end
            if nargin<3, withMarkers=false; end
            if nargin<5, backend=[]; end
            schedule=fullfile(ephys.projectRoot(),'config','runs','debug_blank.yml');
            [c,p]=ephys.loadConfig("video",schedule,testSite(),true,"");
            c.schedule="blank";
            c.debug_simulated_input_only=true;
            c.display.resolution_px={1440,900};
            c.display.skip_sync_tests=false;
            c.photodiode.enabled=false;
            c.eyelink.enabled=false;
            c.markers.run_boundary_enabled=false;
            c.markers.blank_enabled=false;
            c.markers.fixation_onset_enabled=false;
            c.playback.startup_preload_movies=0;
            c.protocol.video_initial_fixation_s=initialSeconds;
            c.protocol.video_final_fixation_s=tc.FinalSeconds;
            c.display.steady_flip=tc.SteadyFlip;
            c.protocol.video_pre_fixation_s=.2;
            c.protocol.video_duration_s=.2;
            c.protocol.video_post_fixation_s=.02;
            c.protocol.video_response_s=tc.ResponseSeconds;
            if withMarkers
                % Two blanks: the second onset follows a blank, as in the
                % trials whose PTB prediction drifted on the Windows laptop.
                c.schedule=["blank";"blank"];
                c.markers.run_boundary_enabled=true;
                c.markers.blank_enabled=true;
            end
            c.paths.output_root=tempname(tc.Folder);
            if nargin>=4 && ~isempty(runOutput)
                c.paths.output_root=runOutput.root;
                c.run_output=rmfield(runOutput,'root');
            end
            if isa(backend,'ephys.SerialTriggerBackend')
                c.markers.backend="serial"; c.markers.serial.port="COM3";
            end
            job=FixedFixationSessionProbe(c,p,"fixed_fixation",@TestFixedFixationRuntime.input,backend);
            tc.addTeardown(@() delete(job));
        end
    end
    methods (Static)
        function [key,time]=input(job)
            state=TestFixedFixationRuntime.sim('state');
            key=""; time=NaN;
            if job.CurrentRunPhase=="instruction" && ~state.spaceSent
                key="space"; time=state.time;
                TestFixedFixationRuntime.sim('set','spaceSent',true);
                return;
            end
            if state.time>=state.pressAt
                % One participant key press at a set time.
                key=state.pressKey; time=state.time;
                TestFixedFixationRuntime.sim('set','pressAt',Inf);
                return;
            end
            if state.time>=state.quitAt
                key="q"; time=state.time;
                TestFixedFixationRuntime.sim('set','quitAt',Inf);
            end
            if state.quitWhenReserved && job.Triggers.Count>0 && ...
                    any([job.Triggers.records().event_type]=="blank_onset")
                % Q while a reserved onset is still in the future.
                key="q"; time=state.time;
                TestFixedFixationRuntime.sim('set','quitWhenReserved',false);
            end
        end
        function clearStubs()
            clear Screen GetSecs WaitSecs HideCursor ShowCursor Priority ismac DrawFormattedText
        end
        function varargout=sim(action,varargin)
            persistent state
            switch string(action)
                case "reset"
                    state=struct('time',10,'ifi',1/60,'preference',0, ...
                        'windows',[],'requests',[],'draws',0, ...
                        'stallOnDraw',0,'stallSeconds',0,'stallEachDraw',0,'quitAt',Inf, ...
                        'imagingMode',0,'waitOvershoot',0,'macBackend',false,'spaceSent',false, ...
                        'quitWhenReserved',false,'blend',{{'GL_ONE','GL_ZERO'}}, ...
                        'pressKey',"",'pressAt',Inf,'ovals',0,'polys',0);
                case "state"
                    varargout={state};
                case "set"
                    state.(varargin{1})=varargin{2};
                case "time"
                    varargout={state.time};
                case "platform"
                    varargout={state.macBackend};
                case "wait"
                    state.time=state.time+varargin{end}+state.waitOvershoot;
                    state.waitOvershoot=0;
                case "screen"
                    command=lower(string(varargin{1}));
                    switch command
                        case "preference"
                            old=state.preference;
                            if numel(varargin)>2, state.preference=varargin{3}; end
                            varargout={old};
                        case "screens"
                            varargout={0};
                        case "openwindow"
                            state.windows=10; varargout={10};
                        case "rect"
                            varargout={[0 0 1440 900]};
                        case "getwindowinfo"
                            % A bogus internal last-Flip time; predictions must not read it.
                            varargout={struct('ImagingMode',state.imagingMode,'SpecialFlags',0, ...
                                'LastVBLTime',-1)};
                        case "getflipinterval"
                            state.flipIntervalArguments=varargin(3:end);
                            varargout={state.ifi,100,0};
                        case "fillrect"
                            state.draws=state.draws+1;
                            if state.draws==state.stallOnDraw
                                state.time=state.time+state.stallSeconds;
                            end
                            state.time=state.time+state.stallEachDraw;
                        case "filloval"
                            state.ovals=state.ovals+1;
                        case "fillpoly"
                            state.polys=state.polys+1;
                        case {"drawline","drawingfinished","textsize","drawtexture"}
                        case "maketexture"
                            varargout={20};
                        case "drawlines"
                            % As PTB: smoothing (argument 6) needs alpha blending.
                            if numel(varargin)>=7 && varargin{7}~=0
                                assert(strcmp(state.blend{1},'GL_SRC_ALPHA'),'test:SmoothWithoutBlending', ...
                                    'Line smoothing does not work with alpha-blending disabled.');
                            end
                            % Smooth and aliased line-width ranges of the driver.
                            varargout={0.5,10,1,10};
                        case "blendfunction"
                            varargout=state.blend;
                            if numel(varargin)>=4, state.blend=varargin(3:4); end
                        case "flip"
                            request=varargin{3};
                            state.requests(end+1)=request;
                            slot=ceil((max(state.time,request)-10)/state.ifi-1e-9);
                            state.time=10+slot*state.ifi;
                            varargout={state.time,state.time,state.time,0};
                        case "windows"
                            varargout={state.windows};
                        case "close"
                            state.windows=[];
                        otherwise
                            error('test:UnexpectedScreen','Unexpected Screen command %s.',command);
                    end
            end
        end
    end
end

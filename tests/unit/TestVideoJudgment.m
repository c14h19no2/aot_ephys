classdef TestVideoJudgment < matlab.unittest.TestCase
    % Forward/backward judgments of the video task: assigned to onsets by
    % time, scored against the movie's condition, and printed after the run.
    methods (Test)
        function judgmentsAreScoredPerVideo(tc)
            events = TestVideoJudgment.events();
            [perf,trials] = ephys.videoJudgmentPerformance(events,TestVideoJudgment.config());
            tc.verifyEqual(perf.status,"scored");
            tc.verifyEqual([perf.presented perf.answered perf.unanswered perf.scored],[3 2 1 2]);
            tc.verifyEqual(perf.correct,1);
            tc.verifyEqual(perf.accuracy,.5,'AbsTol',1e-12);
            tc.verifyEqual(perf.accuracy_all,1/3,'AbsTol',1e-12);
            tc.verifyEqual([perf.forward_presented perf.forward_correct perf.forward_accuracy],[2 1 1]);
            tc.verifyEqual([perf.backward_presented perf.backward_correct perf.backward_accuracy],[1 0 0]);
            tc.verifyEqual(perf.median_rt_s,.4,'AbsTol',1e-12);
            tc.verifyEqual([perf.early_presses perf.extra_presses perf.late_presses ...
                perf.blank_presses perf.presses_before_first_onset],[1 1 1 1 1]);
            tc.verifyEqual(perf.answer_window_s,1,'AbsTol',1e-12);   % the response phase
            tc.verifyEqual([perf.forward_key perf.backward_key],["RightArrow" "LeftArrow"]);
            % One row per trial, in presentation order; the first press in
            % the response phase counts, timed from the offset. The blank
            % (trial 2) records its press, unscored.
            tc.verifyEqual([trials.trial_nr],[1 2 3 4]);
            tc.verifyEqual([trials.condition],["forward" "blank" "backward" "forward"]);
            tc.verifyEqual([trials.response_type],["forward" "forward" "forward" ""]);
            tc.verifyEqual([trials.rt_s],[.3 .5 .5 NaN],'AbsTol',1e-12);
            tc.verifyEqual([trials.correct],[1 NaN 0 NaN]);
            tc.verifyEqual([trials.early_presses],[1 0 0 0]);
            tc.verifyEqual([trials.extra_presses],[1 0 0 0]);
            tc.verifyEqual([trials.late_presses],[1 0 0 0]);
            tc.verifyEqual([trials.window_start_getsecs],[12.5 16.5 20.5 24.5],'AbsTol',1e-12);
            tc.verifyEqual([trials.window_end_getsecs],[13.2 17.5 21.1 25.5],'AbsTol',1e-12);
            text = evalc('ephys.printVideoJudgmentPerformance(perf)');
            tc.verifySubstring(text,' VIDEO JUDGMENT PERFORMANCE');
            tc.verifySubstring(text,['Keys: RightArrow = forward, LeftArrow = backward. ' ...
                'Answer window: up to 1.0 s after each video']);
            tc.verifySubstring(text,'Videos: 3 shown, 2 answered, 1 not answered; median RT 0.40 s from video offset');
            tc.verifySubstring(text,'Accuracy 50.0% (1/2 answered); 33.3% counting unanswered videos as wrong.');
            tc.verifySubstring(text,'Forward 100.0% (1 of 2 shown), backward 0.0% (0 of 1 shown).');
            tc.verifySubstring(text,['1 press(es) during a video, 1 repeated within a window, ' ...
                '1 after the window, 1 during blanks, 1 before the first trial']);
            % Without offset and response_end events the window follows the
            % durations: video_duration_s after the onset, video_response_s long.
            type = string({events.event_type});
            plain = events(type~="response_end" & type~="video_offset" & type~="blank_offset");
            [~,trials] = ephys.videoJudgmentPerformance(plain,TestVideoJudgment.config());
            tc.verifyEqual([trials.window_start_getsecs],[12.5 16.5 20.5 24.5],'AbsTol',1e-12);
            tc.verifyEqual([trials.window_end_getsecs],[13.5 17.5 21.5 25.5],'AbsTol',1e-12);
            tc.verifyEqual([trials.early_presses],[1 0 0 0]);
            tc.verifyEqual([trials.late_presses],[1 0 0 0]);
        end
        function runsWithoutAnswersAreReported(tc)
            events = TestVideoJudgment.events();
            events = events(string({events.event_type})~="video_judgment");
            perf = ephys.videoJudgmentPerformance(events,TestVideoJudgment.config());
            tc.verifyEqual(perf.status,"no_responses");
            tc.verifyEqual([perf.presented perf.answered],[3 0]);
            tc.verifySubstring(evalc('ephys.printVideoJudgmentPerformance(perf)'), ...
                'No forward/backward key was pressed');
            [perf,trials] = ephys.videoJudgmentPerformance(repmat(ephys.emptyEvent(),0,1), ...
                TestVideoJudgment.config());
            tc.verifyEqual(perf.status,"no_videos");
            tc.verifyEmpty(trials);
        end
        function instructionNamesTheConfiguredKeys(tc)
            c = TestVideoJudgment.config();
            text = ephys.videoJudgmentInstruction(c);
            tc.verifySubstring(text,'press RIGHT ARROW if it plays forward');
            tc.verifySubstring(text,'or LEFT ARROW if it plays backward');
            tc.verifySubstring(text,'after the movie ends');
            c.input.video_forward_key = "f"; c.input.video_backward_key = "j";
            text = ephys.videoJudgmentInstruction(c);
            tc.verifySubstring(text,'press F if it plays forward');
            tc.verifySubstring(text,'or J if it plays backward');
        end
        function noResponseDotCoversTheFixationCentre(tc)
            c = TestVideoJudgment.config();
            g = ephys.fixationGeometry(c);
            perDegree = g.dot_diameter_px/c.stimulus.fixation.dot_diameter_deg;
            tc.verifyEqual(g.no_response_dot_diameter_px, ...
                perDegree*c.stimulus.fixation.no_response_dot_diameter_deg,'RelTol',1e-3);
            tc.verifyEqual(g.no_response_dot_rgb255,[255 0 0]);
            calls = {};
            ephys.drawNoResponseDot(10,g,@record);
            tc.verifyNumElements(calls,1);
            tc.verifyEqual(calls{1}{1},'FillOval');
            tc.verifyEqual(calls{1}{3},[255 0 0]);
            r = g.no_response_dot_diameter_px/2;
            tc.verifyEqual(calls{1}{4},[g.center_px-r g.center_px+r],'AbsTol',1e-9);
            bad = c; bad.stimulus.fixation.no_response_dot_diameter_deg = 0;
            tc.verifyError(@() ephys.validateConfig(bad),'ephys:FixationGeometry');
            bad = c; bad.stimulus.fixation.no_response_dot_rgb255 = {300,0,0};
            tc.verifyError(@() ephys.validateConfig(bad),'ephys:FixationGeometry');
            function record(varargin), calls{end+1} = varargin; end
        end
        function responseArrowsFlankTheFixation(tc)
            c = TestVideoJudgment.config();
            g = ephys.fixationGeometry(c);
            perDegree = g.dot_diameter_px/c.stimulus.fixation.dot_diameter_deg;
            half = perDegree*c.stimulus.fixation.response_arrow_size_deg/2;
            offset = perDegree*c.stimulus.fixation.response_arrow_offset_deg;
            centre = g.center_px;
            % The right triangle points right, the left one mirrors it.
            tc.verifyEqual(g.response_arrow_right_xy, [centre(1)+offset+half centre(2); ...
                centre(1)+offset-half centre(2)-half; centre(1)+offset-half centre(2)+half], ...
                'RelTol',1e-3);
            tc.verifyEqual(g.response_arrow_left_xy(:,1),2*centre(1)-g.response_arrow_right_xy(:,1),'AbsTol',1e-9);
            tc.verifyEqual(g.response_arrow_left_xy(:,2),g.response_arrow_right_xy(:,2));
            tc.verifyEqual(g.response_arrow_rgb255,[0 0 0]);
            calls = {};
            ephys.drawResponseArrows(10,g,@record);
            tc.verifyNumElements(calls,2);
            tc.verifyEqual(calls{1}{1},'FillPoly');
            tc.verifyEqual(calls{1}{4},g.response_arrow_left_xy);
            tc.verifyEqual(calls{2}{4},g.response_arrow_right_xy);
            % An arrow over the fixation's surround is refused.
            bad = c; bad.stimulus.fixation.response_arrow_offset_deg = 0.1;
            tc.verifyError(@() ephys.validateConfig(bad),'ephys:FixationGeometry');
            bad = c; bad.stimulus.fixation.response_arrow_rgb255 = {0,0,300};
            tc.verifyError(@() ephys.validateConfig(bad),'ephys:FixationGeometry');
            function record(varargin), calls{end+1} = varargin; end
        end
        function judgmentKeysMustBeDistinct(tc)
            c = TestVideoJudgment.config();
            ephys.validateConfig(c);
            bad = c; bad.input.video_backward_key = bad.input.video_forward_key;
            tc.verifyError(@() ephys.validateConfig(bad),'ephys:InputKeys');
            bad = c; bad.input.video_forward_key = bad.input.quit_key;
            tc.verifyError(@() ephys.validateConfig(bad),'ephys:InputKeys');
        end
    end
    methods (Static)
        function c = config()
            [c,~] = ephys.loadConfig("video",fullfile(ephys.projectRoot(),'config','runs', ...
                'debug_blank.yml'),testSite(),true,"");
            % The main protocol's video and response durations.
            c.protocol.video_duration_s = 2.5;
            c.protocol.video_response_s = 1.0;   % a shorter response phase
        end
        function rows = events()
            % Videos 1, 3, 4 and a blank (trial 2), 2.5 s each with a 1 s
            % response phase from the offset. Video 1 is answered at 12.8
            % (its phase ends at 13.2), video 3 at 21.0 (ends at 21.1), video
            % 4 times out. Presses: before the first onset, during video 1,
            % twice in its window, after it, and in the blank's window.
            rows = repmat(ephys.emptyEvent(),0,1);
            rows(end+1,1) = TestVideoJudgment.onset(1,"video_onset","a_fw.mp4","forward",10);
            rows(end+1,1) = TestVideoJudgment.onset(2,"blank_onset","","blank",14);
            rows(end+1,1) = TestVideoJudgment.onset(3,"video_onset","b_rv.mp4","backward",18);
            rows(end+1,1) = TestVideoJudgment.onset(4,"video_onset","c_fw.mp4","forward",22);
            rows(end+1,1) = TestVideoJudgment.onset(1,"video_offset","","forward",12.5);
            rows(end+1,1) = TestVideoJudgment.onset(2,"blank_offset","","blank",16.5);
            rows(end+1,1) = TestVideoJudgment.onset(3,"video_offset","","backward",20.5);
            rows(end+1,1) = TestVideoJudgment.onset(4,"video_offset","","forward",24.5);
            rows(end+1,1) = TestVideoJudgment.onset(1,"response_end","","forward",13.2);
            rows(end+1,1) = TestVideoJudgment.onset(2,"response_end","","blank",17.5);
            rows(end+1,1) = TestVideoJudgment.onset(3,"response_end","","backward",21.1);
            rows(end+1,1) = TestVideoJudgment.onset(4,"response_end","","forward",25.5);
            rows(end+1,1) = TestVideoJudgment.press("rightarrow","forward",9);
            rows(end+1,1) = TestVideoJudgment.press("leftarrow","backward",11);
            rows(end+1,1) = TestVideoJudgment.press("rightarrow","forward",12.8);
            rows(end+1,1) = TestVideoJudgment.press("leftarrow","backward",13.0);
            rows(end+1,1) = TestVideoJudgment.press("leftarrow","backward",13.8);
            rows(end+1,1) = TestVideoJudgment.press("rightarrow","forward",17);
            rows(end+1,1) = TestVideoJudgment.press("rightarrow","forward",21);
        end
        function row = onset(trial,type,file,condition,time)
            row = ephys.emptyEvent();
            row.trial_nr = trial; row.event_type = type; row.video_file = file;
            row.condition = condition; row.onset_getsecs = time;
        end
        function row = press(key,type,time)
            row = ephys.emptyEvent();
            row.event_type = "video_judgment"; row.response = key;
            row.response_type = type; row.input_getsecs = time; row.onset_getsecs = time;
        end
    end
end

classdef TestHiddenBlankMovie < matlab.unittest.TestCase
    % Part of the video-task design with native playback: blank trials and
    % the end of the initial fixation play the first scheduled movie hidden
    % under the background (ephys.blankStandIn).
    methods (Test)
        function standInIsTheFirstScheduledMovie(tc)
            c = TestHiddenBlankMovie.config();
            tc.verifyFalse(isfield(c.playback,'hidden_movie_in_blanks'));
            c.schedule = ["blank";"b_fw.mp4";"blank";"a_fw.mp4"];
            ephys.validateConfig(c);
            tc.verifyEqual(ephys.blankStandIn(c),"b_fw.mp4");
        end
        function noStandInWhereNothingCanPlay(tc)
            c = TestHiddenBlankMovie.config();
            c.schedule = ["blank";"a_fw.mp4"];
            % Not for the memory task or the legacy frames backend.
            other = c; other.task_kind = "memory";
            tc.verifyEqual(ephys.blankStandIn(other),"");
            other = c; other.playback.backend = "frames";
            tc.verifyEqual(ephys.blankStandIn(other),"");
            % A schedule without movies has nothing to play.
            other = c; other.schedule = ["blank";"blank"];
            ephys.validateConfig(other);
            tc.verifyEqual(ephys.blankStandIn(other),"");
        end
    end
    methods (Static)
        function c = config()
            root = ephys.projectRoot();
            [c,~] = ephys.loadConfig("video",fullfile(root,'config','runs','debug_blank.yml'), ...
                testSite(),true,"");
        end
    end
end

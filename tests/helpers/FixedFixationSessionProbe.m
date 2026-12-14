classdef FixedFixationSessionProbe < ephys.Session
    %FIXEDFIXATIONSESSIONPROBE Keep runtime refresh tests free of disk reports.
    % ScoreBlanks makes each blank's answer window behave as a video's
    % (scored: an answer ends the response phase, none gives the no-answer
    % dot), so the blank-only simulated runs can exercise it.
    properties
        ScoreBlanks = false
    end
    methods
        function obj=FixedFixationSessionProbe(config,provenance,runId,inputFcn,backend)
            if nargin<5||isempty(backend), backend=ephys.DummyTriggerBackend(); end
            obj@ephys.Session(config,provenance,runId,backend,inputFcn);
        end
        function status=finish(~,status,varargin)
            % Exercise real close/cleanup without exporting a participant report.
        end
    end
    methods (Access=protected)
        function scored=scoresWindow(obj,isBlank)
            scored=obj.ScoreBlanks || ~isBlank;
        end
    end
end

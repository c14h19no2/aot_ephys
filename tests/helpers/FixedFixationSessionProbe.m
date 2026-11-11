classdef FixedFixationSessionProbe < ephys.Session
    %FIXEDFIXATIONSESSIONPROBE Keep runtime refresh tests free of disk reports.
    methods
        function obj=FixedFixationSessionProbe(config,provenance,runId,inputFcn,backend)
            if nargin<5||isempty(backend), backend=ephys.DummyTriggerBackend(); end
            obj@ephys.Session(config,provenance,runId,backend,inputFcn);
        end
        function status=finish(~,status,varargin)
            % Exercise real close/cleanup without exporting a participant report.
        end
    end
end

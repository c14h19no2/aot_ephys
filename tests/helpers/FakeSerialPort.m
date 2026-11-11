classdef FakeSerialPort < handle
    %FAKESERIALPORT Deterministic IOPort model for serial trigger tests.
    % Records every call; a write takes WriteSeconds of the fake clock and
    % returns IOPort's [count, when, errmsg, prewrite, postwrite, lastcheck].
    properties
        Now=10
        Calls={}
        Written=zeros(0,2) % [write completion time, byte]
        FailOpen=false
        FailWrite=false
        WriteSeconds=.0003
        Handle=5
        Open=false
        ClockFcn=[] % when set, Now follows this clock (a session's GetSecs)
    end
    methods
        function advance(obj,seconds), obj.Now=obj.Now+seconds; end
        function codes=codes(obj)
            % Bytes written, without the opening 0 and the resets.
            codes=obj.Written(obj.Written(:,2)~=0,2)';
        end
        function varargout=call(obj,command,varargin)
            if ~isempty(obj.ClockFcn), obj.Now=obj.ClockFcn(); end
            obj.Calls{end+1}=[{command},varargin];
            switch command
                case 'OpenSerialPort'
                    if obj.FailOpen, error('test:SerialOpen','Injected serial open failure.'); end
                    obj.Open=true; varargout={obj.Handle,''};
                case 'Purge'
                    assert(obj.Open&&varargin{1}==obj.Handle,'test:SerialHandle','Purge of an unknown port.');
                case 'Write'
                    assert(obj.Open&&varargin{1}==obj.Handle,'test:SerialHandle', ...
                        'Write to a closed or unknown port.');
                    if obj.FailWrite, error('test:SerialWrite','Injected serial write failure.'); end
                    data=varargin{2};
                    assert(isa(data,'uint8'),'test:SerialData','Serial data must be uint8.');
                    before=obj.Now;
                    % A nonblocking write (blocking 0) returns at once.
                    if numel(varargin)<3||varargin{3}~=0, obj.Now=obj.Now+obj.WriteSeconds; end
                    obj.Written(end+1,:)=[obj.Now double(data(1))];
                    varargout={numel(data),obj.Now,'',before,obj.Now,obj.Now};
                case 'Close'
                    obj.Open=false;
                otherwise
                    error('test:UnexpectedIOPort','Unexpected IOPort command %s.',command);
            end
        end
    end
end

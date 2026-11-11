function alignment=alignRecordedPulses(recorded_s,logged_s,tolerance_s)
%ALIGNRECORDEDPULSES Match recorded trigger pulses to a run's logged pulses.
% Both inputs are times in seconds on different clocks: the recording's, and
% the run's software audio-start estimates. A pair of anchors fixes the clock
% offset, a linear fit absorbs clock drift, and every logged pulse is then
% matched to the one recorded pulse within the tolerance (none: missing;
% several, or one claimed twice: ambiguous). Recorded pulses that match no
% logged pulse are extra. recorded_index(k) is the recorded pulse of logged
% pulse k, or NaN; offset_s is the recorded time of the first logged pulse.
if nargin<3||isempty(tolerance_s), tolerance_s=.1; end
recorded=double(recorded_s(:)); logged=double(logged_s(:));
n=numel(logged);
alignment=struct('recorded_index',nan(n,1),'status',repmat("missing",n,1), ...
    'extra',(1:numel(recorded))','matched_count',0,'missing_count',n, ...
    'ambiguous_count',0,'extra_count',numel(recorded),'slope',1,'offset_s',NaN, ...
    'drift_ppm',NaN,'residual_sd_s',NaN,'residual_max_s',NaN,'tolerance_s',tolerance_s);
if isempty(recorded)||isempty(logged), return; end
relative=logged-logged(1);
% Anchor: the pair among the first pulses of each list that explains most pulses.
best=-1; offset=NaN;
for i=1:min(5,numel(recorded))
    for j=1:min(5,n)
        candidate=recorded(i)-relative(j);
        score=sum(isfinite(matchWithin(recorded,relative+candidate,tolerance_s)));
        if score>best, best=score; offset=candidate; end
    end
end
slope=1; tolerance=tolerance_s;
for pass=1:3
    [recordedIndex,status]=matchWithin(recorded,slope*relative+offset,tolerance);
    matched=isfinite(recordedIndex);
    if sum(matched)>=3&&max(relative(matched))-min(relative(matched))>10
        coefficients=polyfit(relative(matched),recorded(recordedIndex(matched)),1);
        slope=coefficients(1); offset=coefficients(2);
    elseif any(matched)
        offset=median(recorded(recordedIndex(matched))-slope*relative(matched));
    end
    residual=recorded(recordedIndex(matched))-(slope*relative(matched)+offset);
    spread=0;
    if numel(residual)>=2, spread=std(residual); end
    tolerance=min(tolerance_s,max(.005,5*spread));
end
alignment.recorded_index=recordedIndex;
alignment.status=status;
alignment.extra=setdiff((1:numel(recorded))',recordedIndex(matched));
alignment.matched_count=sum(matched);
alignment.missing_count=sum(status=="missing");
alignment.ambiguous_count=sum(status=="ambiguous");
alignment.extra_count=numel(alignment.extra);
alignment.slope=slope;
alignment.offset_s=offset;
alignment.drift_ppm=1e6*(slope-1);
if ~isempty(residual)
    alignment.residual_max_s=max(abs(residual));
    if numel(residual)>=2, alignment.residual_sd_s=std(residual); end
end
alignment.tolerance_s=tolerance;
end

function [recordedIndex,status]=matchWithin(recorded,predicted,tolerance)
n=numel(predicted);
recordedIndex=nan(n,1); status=repmat("missing",n,1);
for k=1:n
    candidates=find(abs(recorded-predicted(k))<=tolerance);
    if numel(candidates)==1
        recordedIndex(k)=candidates; status(k)="matched";
    elseif numel(candidates)>1
        status(k)="ambiguous";
    end
end
% One recorded pulse explains at most one logged pulse.
[counts,values]=groupcounts(recordedIndex(isfinite(recordedIndex)));
for value=values(counts>1)'
    claimed=recordedIndex==value;
    recordedIndex(claimed)=NaN; status(claimed)="ambiguous";
end
end

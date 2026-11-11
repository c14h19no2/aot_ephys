function edges=photodiodeEdges(signal,sampleRate,threshold,invert)
%PHOTODIODEEDGES Rising and falling crossings of a two-level light signal.
% edges=ephys.photodiodeEdges(x,fs) splits the samples into dark and lit
% (Otsu's method) and puts the threshold midway between the two levels, then
% finds every crossing with hysteresis (10% of the level separation) and
% sub-sample interpolation. Times are seconds from the first sample.
% edges.segments lists the lit stretches, from a rising edge to the next
% falling edge. A finite threshold replaces the automatic one; invert=true
% analyses a signal that drops when lit. Levels and the threshold are
% reported in the signal's own units.
if nargin<3||isempty(threshold), threshold=NaN; end
if nargin<4||isempty(invert), invert=false; end
assert(isnumeric(sampleRate)&&isscalar(sampleRate)&&isfinite(sampleRate)&&sampleRate>0, ...
    'ephys:SampleRate','The sample rate must be a positive number.');
x=double(signal(:));
assert(numel(x)>=2&&all(isfinite(x)),'ephys:PhotodiodeSignal', ...
    'The photodiode signal needs at least two finite samples.');
orientation=1;
if invert, orientation=-1; end
x=orientation*x; threshold=orientation*threshold;
if ~isfinite(threshold), threshold=midpoint(x,otsuThreshold(x)); end
[low,high]=levels(x,threshold);
margin=max(0,.1*(high-low));
above=x>threshold+margin; below=x<threshold-margin;
upIndex=find(above&~[false;above(1:end-1)]);
downIndex=find(below&~[false;below(1:end-1)]);
events=sortrows([upIndex ones(size(upIndex));downIndex -ones(size(downIndex))],1);
index=(1:numel(x))';
lastAtOrBelow=cummax(index.*(x<=threshold));
lastAtOrAbove=cummax(index.*(x>=threshold));
lit=x(1)>threshold;
rising=zeros(0,1); falling=zeros(0,1);
for k=1:size(events,1)
    i=events(k,1);
    if events(k,2)>0&&~lit
        % x(j)<=threshold<x(j+1) for the last such j before this sample.
        j=lastAtOrBelow(i);
        if j>=1
            rising(end+1,1)=((j-1)+(threshold-x(j))/(x(j+1)-x(j)))/sampleRate; %#ok<AGROW>
            lit=true;
        end
    elseif events(k,2)<0&&lit
        j=lastAtOrAbove(i);
        if j>=1
            falling(end+1,1)=((j-1)+(x(j)-threshold)/(x(j)-x(j+1)))/sampleRate; %#ok<AGROW>
            lit=false;
        end
    end
end
segment=struct('start_s',NaN,'end_s',NaN,'duration_s',NaN);
segments=repmat(segment,0,1);
for k=1:numel(rising)
    next=falling(find(falling>rising(k),1));
    if isempty(next), break; end
    segments(end+1,1)=struct('start_s',rising(k),'end_s',next, ...
        'duration_s',next-rising(k)); %#ok<AGROW>
end
edges=struct('sample_rate_hz',sampleRate,'inverted',logical(invert), ...
    'threshold',orientation*threshold,'dark_level',orientation*low, ...
    'lit_level',orientation*high,'initially_lit',x(1)>threshold, ...
    'rising_s',rising,'falling_s',falling,'segments',segments);
end

function [low,high]=levels(x,threshold)
low=median(x(x<=threshold)); high=median(x(x>threshold));
if isempty(low)||~isfinite(low), low=min(x); end
if isempty(high)||~isfinite(high), high=max(x); end
end

function threshold=midpoint(x,split)
[low,high]=levels(x,split);
threshold=(low+high)/2;
if ~(high>low), threshold=split; end
end

function threshold=otsuThreshold(x)
% The histogram split that minimizes the within-class variance.
bins=256; low=min(x); high=max(x);
if ~(high>low), threshold=low; return; end
counts=histcounts(x,linspace(low,high,bins+1));
centers=low+(high-low)*((1:bins)-.5)/bins;
p=counts/sum(counts);
w0=cumsum(p); w1=1-w0;
mu=cumsum(p.*centers);
between=(mu(end)*w0-mu).^2./(w0.*w1);
between(w0<=0|w1<=0)=0;
[~,k]=max(between);
threshold=low+(high-low)*k/bins;
end

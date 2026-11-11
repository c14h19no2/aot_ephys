function writeTestBdf(path,labels,sampleRate,digital,physicalRange,extraBytes)
%WRITETESTBDF Write a small BioSemi BDF file for tests.
% labels names the channels; digital holds one column of integer samples per
% channel (a whole number of 1 s records). Signed channels map the digital
% range -2^23..2^23-1 onto physicalRange (one [min max] row per channel); a
% channel labelled "Status" is written as unsigned 24-bit values. extraBytes
% are appended after the records (a record cut short).
labels=string(labels); n=numel(labels);
if nargin<5||isempty(physicalRange), physicalRange=repmat([-2^23 2^23-1],n,1); end
if nargin<6, extraBytes=uint8([]); end
assert(size(digital,2)==n&&mod(size(digital,1),sampleRate)==0);
records=size(digital,1)/sampleRate;
[fid,message]=fopen(path,'w','l');
assert(fid>=0,message);
closer=onCleanup(@() fclose(fid));
pad=@(text,width) [char(text) repmat(' ',1,width-strlength(string(text)))];
fwrite(fid,[255 uint8('BIOSEMI')],'uint8');
fwrite(fid,[pad('test',80) pad('test recording',80) '11.11.26' '16.08.41' ...
    pad(sprintf('%d',256*(n+1)),8) pad('24BIT',44) pad(sprintf('%d',records),8) ...
    pad('1',8) pad(sprintf('%d',n),4)],'char');
status=strcmpi(labels,"Status");
digitalMin=repmat(-2^23,1,n); digitalMax=repmat(2^23-1,1,n);
digitalMin(status)=0; digitalMax(status)=2^24-1;
each=@(f,width) cellfun(@(x) pad(x,width),f,'UniformOutput',false);
fields={cellstr(labels),repmat({'test'},1,n),repmat({'uV'},1,n), ...
    arrayfun(@(x) sprintf('%.8g',x),physicalRange(:,1)','UniformOutput',false), ...
    arrayfun(@(x) sprintf('%.8g',x),physicalRange(:,2)','UniformOutput',false), ...
    arrayfun(@(x) sprintf('%d',x),digitalMin,'UniformOutput',false), ...
    arrayfun(@(x) sprintf('%d',x),digitalMax,'UniformOutput',false), ...
    repmat({''},1,n),repmat({sprintf('%d',sampleRate)},1,n),repmat({''},1,n)};
widths=[16 80 8 8 8 8 8 80 8 32];
for k=1:numel(fields)
    text=each(fields{k},widths(k));
    fwrite(fid,[text{:}],'char');
end
for r=1:records
    rows=(r-1)*sampleRate+(1:sampleRate);
    for c=1:n
        precision='bit24';
        if status(c), precision='ubit24'; end
        fwrite(fid,digital(rows,c),precision);
    end
end
fwrite(fid,extraBytes,'uint8');
end

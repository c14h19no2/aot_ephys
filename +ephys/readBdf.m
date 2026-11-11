function recording=readBdf(path,channels)
%READBDF Read channels of a BioSemi BDF file (the 24-bit variant of EDF).
% recording=ephys.readBdf(path,channels) reads the requested channels only;
% channels is a string array of labels (case-insensitive) or a vector of
% 1-based indices. recording.data has one column per requested channel in
% physical units (the header's scaling), except the BioSemi "Status" channel,
% which is returned as its raw unsigned 24-bit value: trigger lines in bits
% 1-16, status flags above. recording.labels lists every channel in the file;
% recording.channels the requested ones. All requested channels must share
% one sample rate. A final record cut short (a recording that was stopped
% abruptly) is dropped.
assert(ischar(path)||(isstring(path)&&isscalar(path)),'ephys:Recording', ...
    'The BDF path must be text.');
path=char(path);
[fid,message]=fopen(path,'r','l');
assert(fid>=0,'ephys:Recording','Cannot open %s: %s',path,message);
closer=onCleanup(@() fclose(fid));
fixed=fread(fid,256,'*uint8')';
assert(numel(fixed)==256&&fixed(1)==255&&strcmp(char(fixed(2:8)),'BIOSEMI'), ...
    'ephys:Recording','%s is not a BioSemi BDF file.',path);
headerBytes=field(fixed,185,8);
recordCount=field(fixed,237,8);
recordSeconds=field(fixed,245,8);
n=field(fixed,253,4);
signal=fread(fid,256*n,'*uint8')';
assert(numel(signal)==256*n,'ephys:Recording','The header of %s is cut short.',path);
offset=0;
labels=columns(16); transducer=columns(80); %#ok<NASGU>
units=columns(8);
physicalMin=str2double(columns(8)); physicalMax=str2double(columns(8));
digitalMin=str2double(columns(8)); digitalMax=str2double(columns(8));
columns(80);                                   % prefiltering
perRecord=reshape(str2double(columns(8)),1,[]);
assert(all(isfinite(perRecord)&perRecord>0)&&isfinite(recordSeconds)&&recordSeconds>0, ...
    'ephys:Recording','The header of %s has no valid sample counts.',path);

recordBytes=3*sum(perRecord);
info=dir(path);
available=floor((info.bytes-headerBytes)/recordBytes);
if ~isfinite(recordCount)||recordCount<0||recordCount>available
    recordCount=available;
end

if isnumeric(channels)
    index=channels(:)';
    assert(all(index>=1&index<=n&index==round(index)),'ephys:RecordingChannel', ...
        'Channel indices must lie between 1 and %d.',n);
else
    wanted=string(channels);
    index=zeros(1,numel(wanted));
    for k=1:numel(wanted)
        found=find(strcmpi(labels,strtrim(wanted(k))),1);
        assert(~isempty(found),'ephys:RecordingChannel', ...
            'No channel "%s" in %s. Channels: %s.',wanted(k),path,strjoin(labels,", "));
        index(k)=found;
    end
end
rates=perRecord(index)/recordSeconds;
assert(all(rates==rates(1)),'ephys:RecordingChannel', ...
    'The requested channels have different sample rates (%s Hz).',mat2str(rates));

starts=[0 cumsum(3*perRecord(1:end-1))];
data=zeros(recordCount*perRecord(index(1)),numel(index));
for k=1:numel(index)
    c=index(k); count=perRecord(c);
    status=strcmpi(labels(c),"Status");
    precision=sprintf('%d*bit24=>double',count);
    if status, precision=sprintf('%d*ubit24=>double',count); end
    fseek(fid,headerBytes+starts(c),'bof');
    % bitN reads take the skip in bits.
    values=fread(fid,recordCount*count,precision,8*(recordBytes-3*count));
    assert(numel(values)==recordCount*count,'ephys:Recording', ...
        'Channel %s of %s is shorter than its header says.',labels(c),path);
    if ~status
        gain=(physicalMax(c)-physicalMin(c))/(digitalMax(c)-digitalMin(c));
        values=(values-digitalMin(c))*gain+physicalMin(c);
    end
    data(:,k)=values;
end
recording=struct('path',string(path),'labels',labels,'units',units, ...
    'channels',labels(index),'channel_index',index,'sample_rate_hz',rates(1), ...
    'record_count',recordCount,'record_s',recordSeconds, ...
    'start',string(strtrim(char(fixed(169:184)))),'data',data);

    function value=columns(width)
        % One header field for every channel, each width characters.
        block=signal(offset+(1:width*n)); offset=offset+width*n;
        value=strtrim(string(cellstr(char(reshape(block,width,n)'))))';
    end
end

function value=field(bytes,first,width)
value=str2double(strtrim(char(bytes(first:first+width-1))));
end

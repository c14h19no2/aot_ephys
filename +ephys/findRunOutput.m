function [folder,dates,chosen]=findRunOutput(sitePath,runId,collectionDate)
%FINDRUNOUTPUT Locate a recorded run's output folder from its name.
% [folder,dates,chosen]=ephys.findRunOutput(sitePath,runId) looks under the
% site's paths.output_root for <yyyy-mm-dd>/<runId> and returns the newest
% one and its date, with every date that holds the run in dates (ascending).
% A collectionDate selects that day's folder. Renamed _replaced folders
% never match.
if nargin<3, collectionDate=""; end
root=ephys.projectRoot();
parserDir=fullfile(root,'third_party','yaml');
if ~contains(path,parserDir), addpath(parserDir); end
schema=ephys.readYaml(fullfile(root,'config','experiment.yml'));
site=ephys.readYaml(sitePath);
ephys.checkSchema(site,schema);
c=ephys.mergeConfig(schema,site);
outputRoot=string(c.paths.output_root);
assert(isscalar(outputRoot)&&strlength(outputRoot)>0,'ephys:OutputRoot', ...
    'Set paths.output_root in the site YAML: %s',sitePath);
dates=ephys.earlierRecordings(outputRoot,"",runId);
assert(~isempty(dates),'ephys:RunOutputMissing', ...
    'No output folder named %s under any date in %s.',runId,outputRoot);
collectionDate=string(collectionDate);
if strlength(collectionDate)>0
    assert(any(dates==collectionDate),'ephys:RunOutputDate', ...
        '%s was not recorded on %s; dates with this run: %s.', ...
        runId,collectionDate,strjoin(dates,", "));
    chosen=collectionDate;
else
    chosen=dates(end);
end
folder=string(fullfile(outputRoot,chosen,runId));
end

function status = runDispatch(options)
%RUNDISPATCH Execute Main.m and monitor Result/ResultWS.xlsx.
%   STATUS = RUNDISPATCH() runs the optimisation workflow defined in Main.m,
%   waits for Result/ResultWS.xlsx to be updated, and attempts to read the
%   dispatch summary sheet. STATUS.success is true when the dispatch completes
%   and the result workbook can be opened without errors. Additional metadata
%   (timestamps, file info, result table) is returned via STATUS.data.
%
%   STATUS = RUNDISPATCH(OPTIONS) allows caller overrides through the OPTIONS
%   struct. Recognised fields include:
%       * projectRoot  : Root directory containing Main.m (default: repo root).
%       * resultFile   : Absolute path to ResultWS.xlsx (default resolved from
%                        projectRoot/Result/ResultWS.xlsx).
%       * timeoutSeconds : Maximum wait for result timestamp update (default 60).
%       * pollSeconds    : Poll interval for timestamp checks (default 0.25).
%       * readRetries    : Attempts to read the result sheet (default 3).
%       * readPause      : Pause between read attempts in seconds (default 0.5).
%       * resultSheet    : Name of the sheet to read (default '逐年电量').
%
%   The helper guards against transient read issues (Excel locks) by retrying
%   sheet reads. It also reports the basic success flag produced by Main.m via
%   STATUS.data.isRight when available.

if nargin < 1 || isempty(options)
    options = struct();
end

thisDir = fileparts(mfilename('fullpath'));
defaultRoot = fileparts(thisDir);

if ~isfield(options, 'projectRoot') || isempty(options.projectRoot)
    options.projectRoot = defaultRoot;
end
if ~isfield(options, 'resultFile') || isempty(options.resultFile)
    options.resultFile = fullfile(options.projectRoot, 'Result', 'ResultWS.xlsx');
end
if ~isfield(options, 'timeoutSeconds') || isempty(options.timeoutSeconds)
    options.timeoutSeconds = 60;
end
if ~isfield(options, 'pollSeconds') || isempty(options.pollSeconds)
    options.pollSeconds = 0.25;
end
if ~isfield(options, 'readRetries') || isempty(options.readRetries)
    options.readRetries = 3;
end
if ~isfield(options, 'readPause') || isempty(options.readPause)
    options.readPause = 0.5;
end
if ~isfield(options, 'resultSheet') || isempty(options.resultSheet)
    options.resultSheet = '逐年电量';
end

status = struct('success', false, 'message', '', 'warnings', {{}} , 'data', []);

projectRoot = char(options.projectRoot);
resultFile = char(options.resultFile);
mainScript = fullfile(projectRoot, 'Main.m');

if exist(mainScript, 'file') ~= 2
    status.message = sprintf('Main script not found at %s', mainScript);
    return;
end

preInfo = localFileInfo(resultFile);

originalDir = pwd;
cleanupObj = onCleanup(@()cd(originalDir)); %#ok<NASGU>
cd(projectRoot);

try
    evalin('base', 'clear(''dispatchError'', ''isRight'');');
    evalin('base', 'try, run(''Main.m''); catch err, assignin(''base'', ''dispatchError'', err); end');
catch err
    status.message = sprintf('Error launching Main.m: %s', err.message);
    return;
end

if evalin('base', 'exist(''dispatchError'', ''var'')')
    errObj = evalin('base', 'dispatchError');
    status.message = sprintf('Main.m execution failed: %s', errObj.message);
    status.data = struct('dispatchError', errObj);
    return;
end

startTime = tic;
updatedInfo = preInfo;
updated = false;
while toc(startTime) < options.timeoutSeconds
    updatedInfo = localFileInfo(resultFile);
    if updatedInfo.exists
        if ~preInfo.exists || updatedInfo.datenum > preInfo.datenum || updatedInfo.bytes ~= preInfo.bytes
            updated = true;
            break;
        end
    end
    pause(options.pollSeconds);
end

if ~updated
    status.message = sprintf('Result file %s was not updated within %.1f seconds.', ...
        resultFile, options.timeoutSeconds);
    status.data = struct('resultFile', resultFile, 'fileInfo', updatedInfo);
    return;
end

resultTable = [];
readSuccess = false;
for attempt = 1:options.readRetries
    try
        resultTable = readtable(resultFile, 'Sheet', options.resultSheet, ...
            'PreserveVariableNames', true);
        readSuccess = true;
        break;
    catch readErr
        if attempt >= options.readRetries
            status.message = sprintf('Unable to read %s (sheet %s): %s', ...
                resultFile, options.resultSheet, readErr.message);
            status.data = struct('resultFile', resultFile, 'fileInfo', updatedInfo);
            return;
        end
        pause(options.readPause);
    end
end

baseHasFlag = evalin('base', 'exist(''isRight'', ''var'')');
if baseHasFlag
    isRight = evalin('base', 'isRight');
else
    isRight = [];
end

status.success = true;
status.message = sprintf('Dispatch completed (%s).', datestr(updatedInfo.datenum));
status.data = struct('resultFile', resultFile, 'fileInfo', updatedInfo, ...
    'resultTable', resultTable, 'isRight', isRight);

end

% -------------------------------------------------------------------------
function info = localFileInfo(filePath)
infoStruct = struct('exists', false, 'datenum', NaN, 'bytes', NaN, 'filePath', char(filePath));
if exist(filePath, 'file') == 2
    fileData = dir(filePath);
    infoStruct.exists = true;
    infoStruct.datenum = fileData.datenum;
    infoStruct.bytes = fileData.bytes;
end
info = infoStruct;
end

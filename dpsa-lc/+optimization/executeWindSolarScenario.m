function status = executeWindSolarScenario(candidate, options)
%EXECUTEWINDSOLARSCENARIO Full pipeline for wind/solar capacity evaluation.
%   STATUS = EXECUTEWINDSOLARSCENARIO(CANDIDATE) loads the wind/solar dataset,
%   assembles the candidate capacities into monthly series, writes the PVFor
%   sheet, triggers Main.m, and computes the NPV. Each stage exposes detailed
%   status information via STATUS.steps.
%
%   CANDIDATE follows the same conventions accepted by
%   optimization.assembleCapacitySeries (numeric vectors, structs with gridNames,
%   or tables with Grid/Wind/Solar columns).
%
%   STATUS = EXECUTEWINDSOLARSCENARIO(CANDIDATE, OPTIONS) customises individual
%   stages. Recognised fields include:
%       * datasetFile : Path to the wdd_* workbook (default resolved from repo).
%       * dataFile    : Path to Data/DataWS.xlsx.
%       * resultFile  : Path to Result/ResultWS.xlsx.
%       * yearRange   : Year range forwarded to load/assemble helpers.
%       * nanStrategy : NaN handling (''zero''|''interp'').
%       * energyScale : Scaling factor for monthly energy totals (default 0.01).
%       * writeSheet  : PVFor override sheet name (default 'PVFor').
%       * runDispatch : Logical flag (default true).
%       * computeNPV  : Logical flag (default true).
%       * dispatch    : Struct of overrides forwarded to optimization.runDispatch.
%       * hoursFactor : Hours factor forwarded to compute_npv (default 8755.2).
%
%   STATUS.success is true only if all enabled stages succeed. Intermediate
%   statuses can be inspected via STATUS.steps.load, STATUS.steps.assemble, etc.

if nargin < 2 || isempty(options)
    options = struct();
end

status = struct('success', false, 'message', '', 'steps', struct(), 'warnings', {{}});

baseDir = fileparts(fileparts(mfilename('fullpath')));
if ~isfield(options, 'datasetFile') || isempty(options.datasetFile)
    options.datasetFile = fullfile(baseDir, '不同网格风光装机容量及出力系数', 'wdd_300km_monthly_data.xlsx');
end
if ~isfield(options, 'dataFile') || isempty(options.dataFile)
    options.dataFile = fullfile(baseDir, 'Data', 'DataWS.xlsx');
end
if ~isfield(options, 'resultFile') || isempty(options.resultFile)
    options.resultFile = fullfile(baseDir, 'Result', 'ResultWS.xlsx');
end
if ~isfield(options, 'yearRange') || isempty(options.yearRange)
    options.yearRange = [1980 2020];
end
if ~isfield(options, 'nanStrategy') || isempty(options.nanStrategy)
    options.nanStrategy = 'zero';
end
if ~isfield(options, 'energyScale') || isempty(options.energyScale)
    options.energyScale = 0.01;
end
if ~isfield(options, 'writeSheet') || isempty(options.writeSheet)
    options.writeSheet = 'PVFor';
end
if ~isfield(options, 'runDispatch') || isempty(options.runDispatch)
    options.runDispatch = true;
end
if ~isfield(options, 'computeNPV') || isempty(options.computeNPV)
    options.computeNPV = true;
end
if ~isfield(options, 'hoursFactor') || isempty(options.hoursFactor)
    options.hoursFactor = 8755.2;
end
if ~isfield(options, 'dispatch') || ~isstruct(options.dispatch)
    options.dispatch = struct();
end

loadOptions = struct('yearRange', options.yearRange, 'nanStrategy', options.nanStrategy);
loadStatus = optimization.loadWindSolarCapacityData(options.datasetFile, loadOptions);
status.steps.load = loadStatus;
status = localAppendWarnings(status, loadStatus);
if ~loadStatus.success
    status.message = sprintf('Dataset load failed: %s', loadStatus.message);
    return;
end

assembleOptions = struct('yearRange', options.yearRange, 'energyScale', options.energyScale);
assembleStatus = optimization.assembleCapacitySeries(loadStatus.data, candidate, assembleOptions);
status.steps.assemble = assembleStatus;
status = localAppendWarnings(status, assembleStatus);
if ~assembleStatus.success
    status.message = sprintf('Series assembly failed: %s', assembleStatus.message);
    return;
end

writeOptions = struct('sheetName', options.writeSheet);
writeStatus = optimization.writePvForSeries(options.dataFile, assembleStatus.data, writeOptions);
status.steps.write = writeStatus;
status = localAppendWarnings(status, writeStatus);
if ~writeStatus.success
    status.message = sprintf('PVFor update failed: %s', writeStatus.message);
    return;
end

if options.runDispatch
    dispatchOpts = options.dispatch;
    if ~isfield(dispatchOpts, 'projectRoot') || isempty(dispatchOpts.projectRoot)
        dispatchOpts.projectRoot = baseDir;
    end
    if ~isfield(dispatchOpts, 'resultFile') || isempty(dispatchOpts.resultFile)
        dispatchOpts.resultFile = options.resultFile;
    end
    dispatchStatus = optimization.runDispatch(dispatchOpts);
    status.steps.dispatch = dispatchStatus;
    status = localAppendWarnings(status, dispatchStatus);
    if ~dispatchStatus.success
        status.message = sprintf('Dispatch failed: %s', dispatchStatus.message);
        return;
    end
else
    status.steps.dispatch = [];
end

if options.computeNPV
    candidateData = assembleStatus.data.candidate;
    windCapacity = sum(candidateData.wind);
    solarCapacity = sum(candidateData.solar);
    npvOptions = struct('dataFile', options.dataFile, 'resultFile', options.resultFile, ...
        'hoursFactor', options.hoursFactor);
    if exist('compute_npv', 'file') ~= 2
        addpath(fullfile(baseDir, 'calculation_for_npv'));
    end
    npvStatus = compute_npv(windCapacity, solarCapacity, npvOptions);
    status.steps.npv = npvStatus;
    status = localAppendWarnings(status, npvStatus);
    if ~npvStatus.success
        status.message = sprintf('NPV computation failed: %s', npvStatus.message);
        return;
    end
else
    status.steps.npv = [];
end

status.success = true;
status.message = 'Scenario executed successfully.';

end

% -------------------------------------------------------------------------
function status = localAppendWarnings(status, stepStatus)
if isstruct(stepStatus) && isfield(stepStatus, 'warnings') && ~isempty(stepStatus.warnings)
    status.warnings = [status.warnings; stepStatus.warnings(:)];
end
end

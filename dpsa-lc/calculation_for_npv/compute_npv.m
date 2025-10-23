function status = compute_npv(windCapacity, solarCapacity, options)
%COMPUTE_NPV Programmatic wrapper for the NPV calculation workflow.
%   STATUS = COMPUTE_NPV(WINDCAPACITY, SOLARCAPACITY) loads the aggregated
%   wind/solar production series from Data/DataWS.xlsx, combines them with the
%   dispatch results stored in Result/ResultWS.xlsx, and evaluates the net
%   present value (NPV) using the economic assumptions adopted in the legacy
%   calculation.
%
%   STATUS = COMPUTE_NPV(WINDCAPACITY, SOLARCAPACITY, OPTIONS) permits caller
%   overrides via an OPTIONS struct:
%       * dataFile     : Path to DataWS.xlsx (default resolved from repo root).
%       * resultFile   : Path to ResultWS.xlsx (default resolved from repo root).
%       * hoursFactor  : Hour scaling factor (default 8755.2).
%       * resultSheet  : Sheet name for dispatch summary (default '逐年电量').
%       * verbose      : When true, echoes diagnostic information.
%
%   The returned STATUS struct contains:
%       * success, message
%       * value        : Computed NPV (in 亿元)
%       * details      : Struct with intermediate series (annual energy, losses,
%                        etc.) for downstream analysis.
%
%   The implementation performs several assertions to ensure data integrity
%   (matching horizons, non-negative totals, etc.) before computing the NPV.

argumentsMissing = nargin < 2;
if argumentsMissing
    error('compute_npv:MissingInput', 'Wind and solar capacities must be supplied.');
end

if nargin < 3 || isempty(options)
    options = struct();
end

windCapacity = double(windCapacity);
solarCapacity = double(solarCapacity);
assert(isfinite(windCapacity) && isfinite(solarCapacity), ...
    'Capacity inputs must be finite numeric values.');
assert(windCapacity >= 0 && solarCapacity >= 0, ...
    'Capacity inputs must be non-negative.');

status = struct('success', false, 'message', '', 'value', NaN, 'details', []);

if ~isfield(options, 'hoursFactor') || isempty(options.hoursFactor)
    options.hoursFactor = 8755.2;
end

thisDir = fileparts(mfilename('fullpath'));
defaultRoot = fileparts(thisDir);

if ~isfield(options, 'dataFile') || isempty(options.dataFile)
    options.dataFile = fullfile(defaultRoot, 'Data', 'DataWS.xlsx');
end
if ~isfield(options, 'resultFile') || isempty(options.resultFile)
    options.resultFile = fullfile(defaultRoot, 'Result', 'ResultWS.xlsx');
end
if ~isfield(options, 'resultSheet') || isempty(options.resultSheet)
    options.resultSheet = '逐年电量';
end
if ~isfield(options, 'verbose') || isempty(options.verbose)
    options.verbose = false;
end

options.dataFile = char(options.dataFile);
options.resultFile = char(options.resultFile);
options.resultSheet = char(options.resultSheet);

if exist(options.dataFile, 'file') ~= 2
    status.message = sprintf('Data workbook not found: %s', options.dataFile);
    return;
end
if exist(options.resultFile, 'file') ~= 2
    status.message = sprintf('Result workbook not found: %s', options.resultFile);
    return;
end

try
    pvTable = readtable(options.dataFile, 'Sheet', 'PVFor', 'PreserveVariableNames', true);
catch err
    status.message = sprintf('Unable to read PVFor sheet: %s', err.message);
    return;
end

p1Idx = localFindColumn(pvTable.Properties.VariableNames, 'P1');
p2Idx = localFindColumn(pvTable.Properties.VariableNames, 'P2');
assert(~isempty(p1Idx) && ~isempty(p2Idx), 'PVFor sheet must contain P1 and P2 columns.');

monthWind = localColumnToVector(pvTable{:, p1Idx});
monthSolar = localColumnToVector(pvTable{:, p2Idx});
assert(numel(monthWind) == numel(monthSolar), 'P1/P2 column lengths differ.');
assert(mod(numel(monthWind), 12) == 0, 'Monthly series length must be divisible by 12.');
assert(~any(isnan(monthWind)) && ~any(isnan(monthSolar)), ...
    'PVFor sheet contains non-numeric entries.');

try
    resultTable = readtable(options.resultFile, 'Sheet', options.resultSheet, ...
        'PreserveVariableNames', true);
catch err
    status.message = sprintf('Unable to read result sheet %s: %s', options.resultSheet, err.message);
    return;
end

lossIdx = localFindColumn(resultTable.Properties.VariableNames, '总损失');
upIdx = localFindColumn(resultTable.Properties.VariableNames, '乌通其他上网');
assert(~isempty(lossIdx) && ~isempty(upIdx), 'Result sheet missing required columns.');

yearTotalLost = localColumnToVector(resultTable{:, lossIdx});
yearWsSw = localColumnToVector(resultTable{:, upIdx});
assert(~any(isnan(yearTotalLost)) && ~any(isnan(yearWsSw)), ...
    'Result sheet contains non-numeric entries.');

numYears = numel(yearTotalLost);
assert(numYears * 12 == numel(monthWind), ...
    'Mismatch between monthly PVFor series and annual result horizon.');

% Convert monthly series to annual sums (consistent with legacy logic)
windAnnualAvg = localMonthlyToAnnualAverage(monthWind);
solarAnnualAvg = localMonthlyToAnnualAverage(monthSolar);

assert(numel(windAnnualAvg) == numYears, ...
    'Annual series length mismatch after aggregation.');

[windOnGrid, solarOnGrid, windLost, solarLost] = localDisaggregateLosses( ...
    windAnnualAvg, solarAnnualAvg, yearTotalLost, options.hoursFactor);

windLost = windLost(:);
solarLost = solarLost(:);
windOnGrid = windOnGrid(:);
solarOnGrid = solarOnGrid(:);

totalError = sum(windOnGrid + solarOnGrid - yearWsSw(:));
assert(abs(totalError) < 1e-3, ...
    'Wind/solar on-grid totals do not match system records (error %.4g).', totalError);

params = localEconomicParameters();
npvValue = localEvaluateNPV(windOnGrid, solarOnGrid, windLost, solarLost, ...
    windCapacity, solarCapacity, params);

if options.verbose
    fprintf('Computed NPV: %.6f 亿元\n', npvValue);
end

status.success = true;
status.value = npvValue;
status.message = 'NPV computation completed.';
status.details = struct( ...
    'windAnnualAvg', windAnnualAvg, ...
    'solarAnnualAvg', solarAnnualAvg, ...
    'windOnGrid', windOnGrid, ...
    'solarOnGrid', solarOnGrid, ...
    'windLost', windLost, ...
    'solarLost', solarLost, ...
    'yearTotalLost', yearTotalLost, ...
    'yearWsSw', yearWsSw, ...
    'hoursFactor', options.hoursFactor);

catch err
    status.message = err.message;
    status.success = false;
end

end

% -------------------------------------------------------------------------
function idx = localFindColumn(varNames, target)
idx = find(strcmp(varNames, target), 1);
if isempty(idx)
    % Allow case-insensitive fallback
    idx = find(strcmpi(varNames, target), 1);
end
end

function vec = localColumnToVector(col)
if iscell(col)
    vec = cellfun(@localNumericScalar, col);
else
    vec = double(col);
end
vec = vec(:);
end

function val = localNumericScalar(x)
if isempty(x)
    val = NaN;
elseif isnumeric(x)
    val = double(x);
else
    val = str2double(x);
end
end

function annualAvg = localMonthlyToAnnualAverage(monthly)
assert(mod(numel(monthly), 12) == 0, 'Monthly series must span full years.');
numYears = numel(monthly) / 12;
annualAvg = zeros(numYears, 1);
for k = 1:numYears
    seg = monthly((k - 1) * 12 + 1 : k * 12);
    annualAvg(k) = sum(seg) / 12;
end
end

function [windOnGrid, solarOnGrid, windLost, solarLost] = localDisaggregateLosses( ...
    windAnnualAvg, solarAnnualAvg, totalLost, hoursFactor)
numYears = numel(totalLost);
windOnGrid = zeros(numYears, 1);
solarOnGrid = zeros(numYears, 1);
windLost = zeros(numYears, 1);
solarLost = zeros(numYears, 1);

for k = 1:numYears
    totalOutput = windAnnualAvg(k) + solarAnnualAvg(k);
    if totalOutput <= 0
        windLost(k) = 0;
        solarLost(k) = 0;
    else
        windLost(k) = (windAnnualAvg(k) / totalOutput) * totalLost(k);
        solarLost(k) = (solarAnnualAvg(k) / totalOutput) * totalLost(k);
    end
    windOnGrid(k) = (windAnnualAvg(k) * hoursFactor / 1e5) - windLost(k);
    solarOnGrid(k) = (solarAnnualAvg(k) * hoursFactor / 1e5) - solarLost(k);
end
end

function params = localEconomicParameters()
params = struct();
params.bw = 0.35 * 1e8;
params.bs = 0.35 * 1e8;
params.comw = 25.0 / 1000;
params.coms = 15.0 / 1000;
params.cinw = 4760 * 1000;
params.cins = 4480 * 1000;
params.discountRate = 0.05;
end

function npvValue = localEvaluateNPV(windOnGrid, solarOnGrid, windLost, solarLost, ...
    windCapacity, solarCapacity, params)
numYears = numel(windOnGrid);
pw = windOnGrid + windLost;
ps = solarOnGrid + solarLost;

nrw = zeros(numYears, 1);
nrs = zeros(numYears, 1);
windFactor = 0.0;
solarFactor = 0.0;
for y = 1:numYears
    costWind = params.comw * pw(y) * 1e8;
    costSolar = params.coms * ps(y) * 1e8;
    nrw(y) = params.bw * (pw(y) - windLost(y)) - costWind;
    nrs(y) = params.bs * (ps(y) - solarLost(y)) - costSolar;
    windFactor = windFactor + (1 / (1 + params.discountRate)^(y - 2));
    solarFactor = solarFactor + (1 / (1 + params.discountRate)^(y - 2));
end

avgNrw = mean(nrw);
avgNrs = mean(nrs);
npvValue = (windFactor * avgNrw + solarFactor * avgNrs - ...
    params.cinw * windCapacity - params.cins * solarCapacity) / 1e8;
end

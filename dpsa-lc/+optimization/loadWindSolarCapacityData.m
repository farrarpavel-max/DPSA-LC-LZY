function status = loadWindSolarCapacityData(workbookPath, options)
%LOADWINDSOLARCAPACITYDATA Parse wind/solar grid metadata and capacity factors.
%   STATUS = LOADWINDSOLARCAPACITYDATA(WORKBOOKPATH) reads the Excel workbook
%   at WORKBOOKPATH and returns a STATUS structure containing grid metadata,
%   wind/solar capacity-factor time series, and auxiliary diagnostics. The
%   function expects the workbook to include separate sheets for grid-level
%   capacity bounds and monthly capacity-factor ratios for wind and solar
%   resources. Sheet discovery is performed dynamically using keyword
%   matching, so the workbook may localise sheet names (e.g. "Grid_Info").
%
%   STATUS = LOADWINDSOLARCAPACITYDATA(WORKBOOKPATH, OPTIONS) allows callers
%   to override default behaviour. Recognised fields include:
%       * yearRange    : two-element vector [yearStart yearEnd], default
%                        [1980 2020]. Monthly series are trimmed to this
%                        inclusive range.
%       * nanStrategy  : either 'zero' or 'interp'. Missing capacity-factor
%                        entries are coerced to zero or filled by linear
%                        interpolation across time. Default is 'zero'.
%       * tolerance    : numeric tolerance for capacity-factor range checks;
%                        defaults to 1e-6.
%
%   The returned STATUS structure contains:
%       * success  : logical flag indicating success.
%       * message  : descriptive status text.
%       * data     : struct with parsed metadata and time series (present on
%                    success).
%       * warnings : cell array of warning messages encountered during load.
%
%   This helper performs several unit-style assertions (e.g. month counts,
%   sheet alignment) to guard against malformed inputs. Assertion failures
%   are surfaced via the STATUS.message field.

%   Copyright...

if nargin < 2 || isempty(options)
    options = struct();
end

if ~isfield(options, 'yearRange') || isempty(options.yearRange)
    options.yearRange = [1980 2020];
end
if numel(options.yearRange) ~= 2 || options.yearRange(1) > options.yearRange(2)
    error('loadWindSolarCapacityData:InvalidYearRange', ...
        'yearRange must be a two-element vector [start end] with start <= end.');
end
if ~isfield(options, 'nanStrategy') || isempty(options.nanStrategy)
    options.nanStrategy = 'zero';
end
validStrategies = {'zero', 'interp'};
if ~any(strcmpi(options.nanStrategy, validStrategies))
    error('loadWindSolarCapacityData:InvalidNaNStrategy', ...
        'nanStrategy must be ''zero'' or ''interp''.');
end
if ~isfield(options, 'tolerance') || isempty(options.tolerance)
    options.tolerance = 1e-6;
end

status = struct('success', false, 'message', '', 'data', [], 'warnings', {{}});

if nargin < 1 || isempty(workbookPath)
    status.message = 'An Excel workbook path is required.';
    return;
end

if ~ischar(workbookPath) && ~isstring(workbookPath)
    status.message = 'Workbook path must be a character vector or string scalar.';
    return;
end

workbookPath = char(workbookPath);
if exist(workbookPath, 'file') ~= 2
    status.message = sprintf('Workbook not found: %s', workbookPath);
    return;
end

try
    [~, sheetList] = xlsfinfo(workbookPath);
    if isempty(sheetList)
        error('loadWindSolarCapacityData:EmptyWorkbook', ...
            'Workbook %s does not contain any sheets.', workbookPath);
    end

    gridSheet = localFindSheet(sheetList, {'grid', 'info'});
    pvSheet   = localFindSheet(sheetList, {'pv', 'ratio'});
    windSheet = localFindSheet(sheetList, {'wind', 'ratio'});

    if isempty(gridSheet) || isempty(pvSheet) || isempty(windSheet)
        error('loadWindSolarCapacityData:SheetDiscoveryFailed', ...
            ['Unable to discover required sheets (grid metadata, PV ratios, ' ...
             'wind ratios). Ensure the workbook contains appropriately named sheets.']);
    end

    gridTable = readtable(workbookPath, 'Sheet', gridSheet, 'PreserveVariableNames', true);
    assert(size(gridTable, 2) >= 3, 'Grid metadata sheet must contain at least three columns.');

    gridNames = localToString(gridTable{:, 1});
    windCapMax = localToDouble(gridTable{:, 2});
    solarCapMax = localToDouble(gridTable{:, 3});
    gridNames = gridNames(:);
    windCapMax = windCapMax(:);
    solarCapMax = solarCapMax(:);

    pvSeries = localReadSeries(workbookPath, pvSheet);
    windSeries = localReadSeries(workbookPath, windSheet);

    assert(isequal(pvSeries.headers, windSeries.headers), ...
        'PV and wind sheets report different grid columns.');
    assert(numel(gridNames) >= numel(pvSeries.headers), ...
        'Grid metadata does not cover all PV/wind grid columns.');

    % Align grid metadata order to series order
    [isMember, idx] = ismember(pvSeries.headers, gridNames);
    assert(all(isMember), 'Grid metadata missing entries for: %s', strjoin(pvSeries.headers(~isMember), ', '));
    gridNames = gridNames(idx);
    windLimits = windCapMax(idx);
    solarLimits = solarCapMax(idx);

    assert(isequal(pvSeries.time, windSeries.time), ...
        'PV and wind time indices do not align.');

    subsetMask = localSelectTimeMask(pvSeries.time, options.yearRange);
    assert(any(subsetMask), 'Requested yearRange contains no data in workbook %s.', workbookPath);

    pvValues = pvSeries.values(subsetMask, :);
    windValues = windSeries.values(subsetMask, :);
    timeVector = pvSeries.time(subsetMask);

    [pvValues, pvWarnings] = localResolveMissing(pvValues, options.nanStrategy, 'PV');
    [windValues, windWarnings] = localResolveMissing(windValues, options.nanStrategy, 'wind');
    status.warnings = [status.warnings; pvWarnings(:); windWarnings(:)];

    localValidateRange(pvValues, options.tolerance, 'PV capacity factors');
    localValidateRange(windValues, options.tolerance, 'Wind capacity factors');

    expectedMonths = (options.yearRange(2) - options.yearRange(1) + 1) * 12;
    assert(size(pvValues, 1) == expectedMonths, ...
        'Expected %d monthly rows between %d and %d, found %d.', ...
        expectedMonths, options.yearRange(1), options.yearRange(2), size(pvValues, 1));

    data = struct();
    data.time = timeVector;
    data.gridNames = pvSeries.headers(:);
    data.gridInfo = table(gridNames, windLimits, solarLimits, ...
        'VariableNames', {'GridName', 'WindCapacityMax', 'SolarCapacityMax'});
    data.windCapacityMax = windLimits(:);
    data.solarCapacityMax = solarLimits(:);
    data.windCapacityFactors = windValues;
    data.solarCapacityFactors = pvValues;
    data.yearRange = options.yearRange;
    data.monthCount = size(pvValues, 1);
    data.gridCount = numel(pvSeries.headers);
    data.sourceWorkbook = workbookPath;

    status.success = true;
    status.message = sprintf('Loaded %d grids across %d monthly records (%d-%d).', ...
        data.gridCount, data.monthCount, options.yearRange(1), options.yearRange(2));
    status.data = data;
catch loadErr
    status.message = loadErr.message;
    status.success = false;
end

end

% -------------------------------------------------------------------------
function sheet = localFindSheet(sheetList, keywords)
matchScore = zeros(size(sheetList));
for i = 1:numel(sheetList)
    nameLower = lower(sheetList{i});
    for j = 1:numel(keywords)
        if contains(nameLower, lower(keywords{j}))
            matchScore(i) = matchScore(i) + 1;
        end
    end
end
[~, idx] = max(matchScore);
if matchScore(idx) == 0
    sheet = '';
else
    sheet = sheetList{idx};
end
end

function arr = localToString(col)
if iscell(col)
    arr = string(col(:));
else
    arr = string(col);
end
arr = strtrim(arr);
end

function arr = localToDouble(col)
if iscell(col)
    arr = cellfun(@localToDoubleScalar, col);
else
    arr = double(col);
end
end

function val = localToDoubleScalar(value)
if isempty(value)
    val = NaN;
elseif isnumeric(value)
    val = double(value);
else
    val = str2double(value);
end
end

function series = localReadSeries(workbookPath, sheetName)
raw = readtable(workbookPath, 'Sheet', sheetName, 'PreserveVariableNames', true);
assert(size(raw, 2) >= 2, 'Sheet %s must contain a time column and at least one grid column.', sheetName);

timeRaw = raw{:, 1};
series.time = localParseTimeVector(timeRaw);
series.headers = raw.Properties.VariableNames(2:end);
series.values = localToDouble(raw{:, 2:end});
end

function timeVec = localParseTimeVector(timeRaw)
timeVec = NaT(numel(timeRaw), 1);
for i = 1:numel(timeRaw)
    token = timeRaw(i);
    if ismissing(token)
        continue;
    end
    if isnumeric(token)
        token = sprintf('%06d', round(token));
    elseif isstring(token)
        token = char(token);
    elseif ischar(token)
        % already char
    else
        token = char(string(token));
    end
    token = strtrim(token);
    if isempty(token)
        continue;
    end
    assert(numel(token) == 6, 'Time entries must be YYYYMM formatted strings.');
    yearNum = str2double(token(1:4));
    monthNum = str2double(token(5:6));
    assert(~isnan(yearNum) && ~isnan(monthNum), 'Invalid time token: %s', token);
    timeVec(i) = datetime(yearNum, monthNum, 1);
end
end

function mask = localSelectTimeMask(timeVec, yearRange)
startDate = datetime(yearRange(1), 1, 1);
endDate = datetime(yearRange(2), 12, 1);
mask = timeVec >= startDate & timeVec <= endDate;
end

function [values, warnings] = localResolveMissing(values, strategy, label)
warnings = {};
if any(isnan(values(:)))
    switch lower(strategy)
        case 'zero'
            values(isnan(values)) = 0;
            warnings{end + 1, 1} = sprintf('%s capacity factors contained NaN entries (coerced to zero).', label);
        case 'interp'
            for c = 1:size(values, 2)
                col = values(:, c);
                if any(isnan(col))
                    col = localLinearFill(col);
                    if any(isnan(col))
                        col(isnan(col)) = 0;
                        warnings{end + 1, 1} = sprintf('%s column %d required zero-fill after interpolation.', label, c);
                    end
                    values(:, c) = col;
                end
            end
    end
end
end

function filled = localLinearFill(col)
idx = find(~isnan(col));
filled = col;
if numel(idx) < 2
    return;
end
x = (1:numel(col))';
filled = interp1(idx, col(idx), x, 'linear');
end

function localValidateRange(values, tol, label)
minVal = min(values(:));
maxVal = max(values(:));
assert(minVal >= -tol && maxVal <= 1 + tol, ...
    '%s must fall within [0, 1]. Observed range [%g, %g].', label, minVal, maxVal);
end

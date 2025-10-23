function status = assembleCapacitySeries(dataset, candidate, options)
%ASSEMBLECAPACITYSERIES Aggregate per-grid capacity factors into series.
%   STATUS = ASSEMBLECAPACITYSERIES(DATASET, CANDIDATE) combines the
%   capacity-factor matrices contained in DATASET (as returned by
%   loadWindSolarCapacityData) with the per-grid capacity specification in
%   CANDIDATE to produce aggregated monthly series suitable for the DPSA
%   optimiser. The resulting series are aligned to the requested year range
%   and returned within the STATUS structure.
%
%   STATUS = ASSEMBLECAPACITYSERIES(DATASET, CANDIDATE, OPTIONS) allows
%   additional control via an OPTIONS struct with the following fields:
%       * yearRange   : [start end] inclusive years. Defaults to
%                      DATASET.yearRange.
%       * energyScale : Scalar multiplier applied to monthly energy outputs.
%                      Defaults to 0.01 (i.e., 10^5 kWh unit consistent with
%                      the legacy PVFor sheet). Use 1.0 to retain MWh output.
%       * headers     : Cell array of column headers (default {'P1','P2'}).
%
%   The returned STATUS structure mirrors the shape used by other helpers:
%       * success, message, warnings
%       * data.time          : datetime vector of selected months
%       * data.series        : [nMonths x 2] matrix [windSeries, solarSeries]
%       * data.headers       : column headers (typically {'P1','P2'})
%       * data.energyScale   : scale factor applied to the MWh totals
%       * data.monthHours    : hours per month (pre-scale)
%       * data.candidate     : struct with wind/solar capacity vectors
%
%   Basic validations are performed to ensure candidate capacities respect
%   per-grid bounds and that the resulting series dimensions mirror the
%   expected optimiser horizon.

if nargin < 3 || isempty(options)
    options = struct();
end

status = struct('success', false, 'message', '', 'warnings', {{}} , 'data', []);

if ~isstruct(dataset) || ~isfield(dataset, 'windCapacityFactors')
    status.message = 'Dataset must be a struct produced by loadWindSolarCapacityData.';
    return;
end
if nargin < 2 || isempty(candidate)
    status.message = 'Candidate capacity specification is required.';
    return;
end

if ~isfield(options, 'yearRange') || isempty(options.yearRange)
    options.yearRange = dataset.yearRange;
end
if numel(options.yearRange) ~= 2 || options.yearRange(1) > options.yearRange(2)
    status.message = 'OPTIONS.yearRange must be [start end] with start <= end.';
    return;
end
if ~isfield(options, 'energyScale') || isempty(options.energyScale)
    options.energyScale = 0.01; % convert MWh -> 10^5 kWh by default
end
if ~isfield(options, 'headers') || isempty(options.headers)
    options.headers = {'P1', 'P2'};
end

try
    gridNames = string(dataset.gridNames(:));
    gridCount = numel(gridNames);
    assert(gridCount >= 1, 'Dataset does not contain any grid definitions.');

    [windVec, solarVec, warnList] = localExtractCandidate(candidate, gridNames);
    status.warnings = [status.warnings; warnList(:)]; %#ok<AGROW>

    windVec = windVec(:);
    solarVec = solarVec(:);

    assert(numel(windVec) == gridCount && numel(solarVec) == gridCount, ...
        'Candidate capacity vectors must match the %d grid entries.', gridCount);

    windBounds = dataset.windCapacityMax(:);
    solarBounds = dataset.solarCapacityMax(:);
    windBounds(isnan(windBounds)) = inf;
    solarBounds(isnan(solarBounds)) = inf;

    localValidateCapacityBounds(windVec, windBounds, 'wind');
    localValidateCapacityBounds(solarVec, solarBounds, 'solar');

    % Select the requested year span
    startDate = datetime(options.yearRange(1), 1, 1);
    endDate = datetime(options.yearRange(2), 12, 1);

    timeVector = dataset.time(:);
    mask = timeVector >= startDate & timeVector <= endDate;
    assert(any(mask), 'Year range [%d %d] overlaps no data points.', options.yearRange(1), options.yearRange(2));

    windFactors = dataset.windCapacityFactors(mask, :);
    solarFactors = dataset.solarCapacityFactors(mask, :);
    assert(size(windFactors, 2) == gridCount && size(solarFactors, 2) == gridCount, ...
        'Capacity factor matrices are inconsistent with grid definitions.');

    selectedTime = timeVector(mask);
    expectedMonths = (options.yearRange(2) - options.yearRange(1) + 1) * 12;
    assert(numel(selectedTime) == expectedMonths, ...
        'Expected %d monthly rows within the requested year range, but found %d.', ...
        expectedMonths, numel(selectedTime));

    daysPerMonth = eomday(year(selectedTime), month(selectedTime));
    monthHours = daysPerMonth * 24;
    monthHoursCol = monthHours(:);

    % Convert capacity-factor * capacity to MWh per month
    windEnergyMWh = (windFactors .* monthHoursCol) * windVec;
    solarEnergyMWh = (solarFactors .* monthHoursCol) * solarVec;

    assert(all(isfinite(windEnergyMWh)) && all(isfinite(solarEnergyMWh)), ...
        'Computed monthly energy series contains invalid values.');

    windSeries = windEnergyMWh * options.energyScale;
    solarSeries = solarEnergyMWh * options.energyScale;

    assembled = struct();
    assembled.time = selectedTime;
    assembled.series = [windSeries, solarSeries];
    assembled.headers = options.headers(:)';
    assembled.energyScale = options.energyScale;
    assembled.monthHours = monthHoursCol;
    assembled.units = 'Scaled energy (see energyScale)';
    assembled.candidate = struct('gridNames', gridNames, ...
        'wind', windVec, 'solar', solarVec);

    status.data = assembled;
    status.success = true;
    status.message = sprintf('Assembled %d-month series for %d grids (%d-%d).', ...
        numel(selectedTime), gridCount, options.yearRange(1), options.yearRange(2));
catch err
    status.success = false;
    status.message = err.message;
end

end

% -------------------------------------------------------------------------
function [windVec, solarVec, warnings] = localExtractCandidate(candidate, gridNames)
warnings = {};
numGrids = numel(gridNames);
windVec = zeros(numGrids, 1);
solarVec = zeros(numGrids, 1);

if istable(candidate)
    candidateVars = lower(candidate.Properties.VariableNames);
    nameIdx = find(strcmp(candidateVars, 'gridname') | strcmp(candidateVars, 'grid'), 1);
    windIdx = find(strcmp(candidateVars, 'wind'), 1);
    solarIdx = find(strcmp(candidateVars, 'solar'), 1);
    assert(~isempty(nameIdx), 'Candidate table must include a GridName column.');
    gridColumn = string(candidate{:, nameIdx});
    [isMember, loc] = ismember(gridColumn, gridNames);
    assert(all(isMember), 'Candidate table references unknown grids.');
    if ~isempty(windIdx)
        windVals = double(candidate{:, windIdx});
        windVec(loc) = windVals(:);
    end
    if ~isempty(solarIdx)
        solarVals = double(candidate{:, solarIdx});
        solarVec(loc) = solarVals(:);
    end
    return;
end

if isstruct(candidate)
    if isfield(candidate, 'gridNames') && ~isempty(candidate.gridNames)
        providedNames = string(candidate.gridNames(:));
        [isMember, loc] = ismember(providedNames, gridNames);
        assert(all(isMember), 'Candidate gridNames include unknown entries.');
        if isfield(candidate, 'wind') && ~isempty(candidate.wind)
            temp = double(candidate.wind(:));
            assert(numel(temp) == numel(providedNames), ...
                'wind vector length must match provided gridNames.');
            windVec(loc) = temp;
        end
        if isfield(candidate, 'solar') && ~isempty(candidate.solar)
            temp = double(candidate.solar(:));
            assert(numel(temp) == numel(providedNames), ...
                'solar vector length must match provided gridNames.');
            solarVec(loc) = temp;
        end
        untouched = setdiff(gridNames, providedNames);
        if ~isempty(untouched)
            warnings{end + 1, 1} = sprintf('No capacity specified for %d grids (assumed zero).', numel(untouched)); %#ok<AGROW>
        end
        return;
    end

    if isfield(candidate, 'wind') && ~isempty(candidate.wind)
        windVec = double(candidate.wind(:));
    end
    if isfield(candidate, 'solar') && ~isempty(candidate.solar)
        solarVec = double(candidate.solar(:));
    end
    return;
end

if isnumeric(candidate)
    assert(numel(candidate) == numGrids || numel(candidate) == 2 * numGrids, ...
        ['Numeric candidate input must supply wind (numGrids) or concatenated ' ...
         'wind+solar (2*numGrids) values.']);
    candidate = double(candidate(:));
    if numel(candidate) == numGrids
        windVec = candidate;
        return;
    else
        windVec = candidate(1:numGrids);
        solarVec = candidate(numGrids + 1:end);
        return;
    end
end

error('Unsupported candidate specification.');
end

function localValidateCapacityBounds(capacityVec, capacityMax, label)
assert(all(capacityVec >= -1e-9), '%s capacities must be non-negative.', label);
assert(numel(capacityVec) == numel(capacityMax), 'Capacity bound mismatch for %s.', label);
excess = capacityVec - capacityMax;
assert(all(excess <= max(1e-6, 1e-6 * capacityMax)), ...
    'Candidate %s capacity exceeds grid bounds.', label);
end

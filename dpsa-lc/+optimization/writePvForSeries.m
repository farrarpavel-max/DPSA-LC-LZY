function status = writePvForSeries(dataFile, seriesData, options)
%WRITEPVFORSERIES Persist aggregated series to the PVFor worksheet.
%   STATUS = WRITEPVFORSERIES(DATAFILE, SERIESDATA) overwrites the PVFor sheet
%   inside DATAFILE (typically Data/DataWS.xlsx) with the aggregated monthly
%   wind/solar series contained in SERIESDATA. SERIESDATA is expected to be the
%   structure returned by assembleCapacitySeries, or a struct with compatible
%   fields:
%       * series  : numeric [nMonths x 2] matrix containing [P1, P2] values.
%       * headers : 1x2 cell array of column headers (defaults to {'P1','P2'}).
%
%   STATUS = WRITEPVFORSERIES(DATAFILE, SERIESDATA, OPTIONS) accepts optional
%   parameters:
%       * sheetName : Target worksheet name (default 'PVFor').
%       * lockRetry : Number of retry attempts when the workbook is locked
%                     (default 3).
%       * retryPause: Pause in seconds between retries (default 0.5).
%
%   The helper returns a STATUS struct with success, message, warnings, and
%   metadata describing the rows written. Basic assertions guard against shape
%   mismatches before attempting to write.

if nargin < 3 || isempty(options)
    options = struct();
end
if ~isfield(options, 'sheetName') || isempty(options.sheetName)
    options.sheetName = 'PVFor';
end
if ~isfield(options, 'lockRetry') || isempty(options.lockRetry)
    options.lockRetry = 3;
end
if ~isfield(options, 'retryPause') || isempty(options.retryPause)
    options.retryPause = 0.5;
end

status = struct('success', false, 'message', '', 'warnings', {{}} , 'rowsWritten', 0);

if nargin < 2 || isempty(seriesData)
    status.message = 'Series data is required.';
    return;
end
if ~isstruct(seriesData) || ~isfield(seriesData, 'series')
    status.message = 'Series data must be a struct containing a ''series'' field.';
    return;
end
if ~isfield(seriesData, 'headers') || isempty(seriesData.headers)
    seriesData.headers = {'P1', 'P2'};
end

if ~ischar(options.sheetName) && ~isstring(options.sheetName)
    status.message = 'Sheet name must be a character vector or string scalar.';
    return;
end

sheetName = char(options.sheetName);

if exist(dataFile, 'file') ~= 2
    status.message = sprintf('Data workbook not found: %s', dataFile);
    return;
end

values = double(seriesData.series);
assert(isnumeric(values) && ismatrix(values), 'Series values must form a numeric matrix.');
assert(size(values, 2) == numel(seriesData.headers), ...
    'Series column count (%d) does not match headers.', size(values, 2));
assert(all(isfinite(values(:))), 'Series contains NaN or Inf values.');

headerRow = reshape(seriesData.headers, 1, []);
cellOut = [headerRow; num2cell(values)];

attempt = 1;
while attempt <= options.lockRetry
    try
        writecell(cellOut, dataFile, 'Sheet', sheetName);
        status.success = true;
        status.message = sprintf('Updated %s with %d monthly rows.', sheetName, size(values, 1));
        status.rowsWritten = size(values, 1);
        return;
    catch writeErr
        if attempt >= options.lockRetry
            status.message = sprintf('Failed to update %s: %s', sheetName, writeErr.message);
            return;
        else
            pause(options.retryPause);
            attempt = attempt + 1;
        end
    end
end

end

function log_result(log_file, timestamp, capacities, grid_names, npv_value, status, notes)
% Log optimization result to CSV file with append/resume support
%
% Inputs:
%   log_file - Path to CSV log file
%   timestamp - Timestamp string
%   capacities - Vector of grid capacities (MW)
%   grid_names - Cell array of grid names
%   npv_value - NPV value (billion yuan)
%   status - Status string ('success', 'failed', 'infeasible', etc.)
%   notes - Optional notes string

if nargin < 7
    notes = '';
end

num_grids = length(capacities);
total_capacity = sum(capacities);

if ~exist(log_file, 'file')
    fid = fopen(log_file, 'w');
    if fid == -1
        error('Cannot create log file: %s', log_file);
    end
    
    fprintf(fid, 'Timestamp,');
    for i = 1:num_grids
        fprintf(fid, '%s_MW,', grid_names{i});
    end
    fprintf(fid, 'Total_MW,NPV_billion_yuan,Status,Notes\n');
    fclose(fid);
end

fid = fopen(log_file, 'a');
if fid == -1
    error('Cannot open log file for appending: %s', log_file);
end

fprintf(fid, '%s,', timestamp);
for i = 1:num_grids
    fprintf(fid, '%.2f,', capacities(i));
end
fprintf(fid, '%.2f,%.6f,%s,%s\n', total_capacity, npv_value, status, notes);
fclose(fid);

end

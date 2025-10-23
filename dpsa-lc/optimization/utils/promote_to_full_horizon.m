function [full_npv, full_status] = promote_to_full_horizon(capacities, cfg, grid_names)
% Promote subset-year best candidate to full-horizon validation
%
% Inputs:
%   capacities - Best capacity vector from subset-year optimization
%   cfg - Configuration structure
%   grid_names - Grid names
%
% Outputs:
%   full_npv - NPV on full horizon
%   full_status - Status string

if cfg.verbose
    fprintf('\n=== Promoting to Full Horizon Validation ===\n');
    fprintf('Evaluating capacities: ');
    for i = 1:length(capacities)
        fprintf('%s=%.2f MW ', grid_names{i}, capacities(i));
    end
    fprintf('\n');
end

backup_file = [cfg.data_file, '.backup'];
if exist(backup_file, 'file')
    copyfile(backup_file, cfg.data_file);
else
    warning('No backup file found, using current data file');
end

[full_npv, full_status] = evaluate_capacity(capacities, cfg, grid_names);

if strcmp(full_status, 'success')
    if cfg.verbose
        fprintf('Full horizon NPV: %.6f billion yuan\n', full_npv);
    end
    
    timestamp = datestr(now, 'yyyy-mm-dd_HH-MM-SS');
    log_result(cfg.log_file, timestamp, capacities, grid_names, full_npv, 'full_horizon', 'Promoted from subset-year optimization');
else
    if cfg.verbose
        fprintf('Full horizon evaluation failed with status: %s\n', full_status);
    end
end

end

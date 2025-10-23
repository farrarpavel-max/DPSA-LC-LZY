function [npv_value, status] = evaluate_capacity(capacities, cfg, grid_names, subset_years)
% Evaluate capacity configuration by running dispatch and computing NPV
% Writes PVFor, waits for dispatch completion, computes NPV
%
% Inputs:
%   capacities - Vector of grid capacities (MW), format: [wind1, solar1, wind2, solar2, ...]
%   cfg - Configuration structure
%   grid_names - Cell array of grid names
%   subset_years - Optional: vector of years to evaluate (e.g., [1,2,3])
%
% Outputs:
%   npv_value - NPV value (billion yuan), NaN if evaluation failed
%   status - Status string

if nargin < 4
    subset_years = [];
end

status = 'failed';
npv_value = NaN;

try
    original_dir = pwd;
    cd(cfg.project_root);
    
    backup_file = [cfg.data_file, '.backup'];
    if ~exist(backup_file, 'file')
        copyfile(cfg.data_file, backup_file);
    end
    
    write_pvfor_with_capacities(cfg.data_file, capacities, grid_names);
    
    if ~isempty(subset_years)
        modify_data_for_subset_years(cfg.data_file, subset_years);
    end
    
    try
        Main;
    catch ME
        warning('Dispatch optimization failed: %s', ME.message);
        cd(original_dir);
        return;
    end
    
    if ~exist(cfg.result_file, 'file')
        warning('Result file not generated: %s', cfg.result_file);
        cd(original_dir);
        return;
    end
    
    npv_value = calculate_npv_from_results(cfg.data_file, cfg.result_file, capacities);
    
    if isnan(npv_value) || isinf(npv_value)
        status = 'invalid_npv';
    else
        status = 'success';
    end
    
    cd(original_dir);
    
catch ME
    warning('Evaluation error: %s', ME.message);
    if exist('original_dir', 'var')
        cd(original_dir);
    end
    status = 'error';
end

end

function write_pvfor_with_capacities(data_file, capacities, grid_names)
% Write PVFor sheet with capacity-adjusted output coefficients

try
    pv_for = readtable(data_file, 'Sheet', 'PVFor', 'VariableNamingRule', 'preserve');
    
    num_grids = length(capacities);
    expected_cols = num_grids + 1;
    
    if width(pv_for) ~= expected_cols
        warning('PVFor sheet has %d columns, expected %d', width(pv_for), expected_cols);
    end
    
    for i = 1:min(num_grids, width(pv_for) - 1)
        col_name = pv_for.Properties.VariableNames{i + 1};
        pv_for.(col_name) = pv_for.(col_name) * capacities(i);
    end
    
    writetable(pv_for, data_file, 'Sheet', 'PVFor', 'WriteVariableNames', true);
    
catch ME
    error('Failed to write PVFor: %s', ME.message);
end

end

function modify_data_for_subset_years(data_file, subset_years)
% Modify data to use only subset of years

try
    q_table = readtable(data_file, 'Sheet', 'Q', 'VariableNamingRule', 'preserve');
    
    months_per_year = 12;
    total_rows = height(q_table);
    
    subset_row_indices = [];
    for year_idx = subset_years
        start_row = (year_idx - 1) * months_per_year + 1;
        end_row = year_idx * months_per_year;
        if end_row <= total_rows
            subset_row_indices = [subset_row_indices, start_row:end_row];
        end
    end
    
    if ~isempty(subset_row_indices)
        q_subset = q_table(subset_row_indices, :);
        writetable(q_subset, data_file, 'Sheet', 'Q', 'WriteVariableNames', true);
    end
    
catch ME
    warning('Could not modify data for subset years: %s', ME.message);
end

end

function npv_value = calculate_npv_from_results(data_file, result_file, capacities)
% Calculate NPV from dispatch results
% Adapts calculation_for_npv.m logic

try
    [~, ~, raw_data] = xlsread(data_file, 'PVFor');
    headers = raw_data(1, :);
    p1_idx = find(strcmp(headers, 'P1'));
    p2_idx = find(strcmp(headers, 'P2'));
    
    if isempty(p1_idx) || isempty(p2_idx)
        num_grids = floor(length(capacities) / 2);
        wind_capacity = sum(capacities(1:2:end));
        solar_capacity = sum(capacities(2:2:end));
    else
        data_values = raw_data(2:end, :);
        month_wcl = cell2mat(data_values(:, p1_idx));
        month_scl = cell2mat(data_values(:, p2_idx));
        
        wind_capacity = capacities(1);
        solar_capacity = capacities(2);
    end
    
    [~, ~, raw_result] = xlsread(result_file, '逐年电量');
    headers = raw_result(1, :);
    total_lost_idx = find(strcmp(headers, '总损失'));
    ws_sw_idx = find(strcmp(headers, '乌通其他上网'));
    
    if isempty(total_lost_idx) || isempty(ws_sw_idx)
        warning('Required columns not found in result file');
        npv_value = NaN;
        return;
    end
    
    result_values = raw_result(2:end, :);
    year_total_lost = cell2mat(result_values(:, total_lost_idx));
    year_ws_sw = cell2mat(result_values(:, ws_sw_idx));
    
    if exist('month_wcl', 'var')
        year_wcl = convert_monthly_to_annual_average(month_wcl);
        year_scl = convert_monthly_to_annual_average(month_scl);
    else
        year_wcl = ones(length(year_total_lost), 1) * 30;
        year_scl = ones(length(year_total_lost), 1) * 25;
    end
    
    dt = 8755.2;
    year_wsw = zeros(length(year_total_lost), 1);
    year_ssw = zeros(length(year_total_lost), 1);
    year_w_lost = zeros(length(year_total_lost), 1);
    year_s_lost = zeros(length(year_total_lost), 1);
    
    for i = 1:length(year_total_lost)
        total_output = year_wcl(i) + year_scl(i);
        if total_output == 0
            w_lost = 0.0;
            s_lost = 0.0;
        else
            w_lost = (year_wcl(i) / total_output) * year_total_lost(i);
            s_lost = (year_scl(i) / total_output) * year_total_lost(i);
        end
        
        year_wsw(i) = (year_wcl(i) * dt / 100000) - w_lost;
        year_ssw(i) = (year_scl(i) * dt / 100000) - s_lost;
        year_w_lost(i) = w_lost;
        year_s_lost(i) = s_lost;
    end
    
    years = length(year_wsw);
    pw = year_wsw + year_w_lost;
    ps = year_ssw + year_s_lost;
    
    bw = 0.35 * 10^8;
    bs = 0.35 * 10^8;
    comw = 25.0 / 1000;
    coms = 15.0 / 1000;
    cinw = 4760 * 1000;
    cins = 4480 * 1000;
    dr = 0.05;
    
    nrw = zeros(years, 1);
    nrs = zeros(years, 1);
    nw = 0.0;
    ns = 0.0;
    
    for y = 1:years
        cost_wind = comw * pw(y) * 10^8;
        cost_solar = coms * ps(y) * 10^8;
        nrw(y) = bw * (pw(y) - year_w_lost(y)) - cost_wind;
        nrs(y) = bs * (ps(y) - year_s_lost(y)) - cost_solar;
        nw = nw + 1 / (1 + dr)^((y - 1) - 1);
        ns = ns + 1 / (1 + dr)^((y - 1) - 1);
    end
    
    avg_nrw = mean(nrw);
    avg_nrs = mean(nrs);
    
    npv_value = (nw * avg_nrw + ns * avg_nrs - cinw * wind_capacity - cins * solar_capacity) / 10^8;
    
catch ME
    warning('NPV calculation error: %s', ME.message);
    npv_value = NaN;
end

end

function annual_averages = convert_monthly_to_annual_average(monthly_data)

if mod(length(monthly_data), 12) ~= 0
    error('Monthly data length must be multiple of 12');
end

year_count = length(monthly_data) / 12;
annual_averages = zeros(year_count, 1);

for i = 1:year_count
    start_idx = (i - 1) * 12 + 1;
    end_idx = start_idx + 11;
    annual_averages(i) = sum(monthly_data(start_idx:end_idx)) / 12;
end

end

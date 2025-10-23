function [grid_names, lower_bounds, upper_bounds, num_grids] = get_grid_bounds(data_file)
% Get grid capacity bounds from data file
% Reads InfoWPV sheet to extract grid names and capacity constraints
%
% Inputs:
%   data_file - Path to DataWS.xlsx
%
% Outputs:
%   grid_names - Cell array of grid names
%   lower_bounds - Vector of minimum capacities (MW)
%   upper_bounds - Vector of maximum capacities (MW)
%   num_grids - Number of grids

try
    info_wpv = readtable(data_file, 'Sheet', 'InfoWPV', 'VariableNamingRule', 'preserve');
    
    num_grids = height(info_wpv);
    grid_names = cell(num_grids, 1);
    lower_bounds = zeros(num_grids, 1);
    upper_bounds = zeros(num_grids, 1);
    
    for i = 1:num_grids
        if ismember('name', info_wpv.Properties.VariableNames)
            grid_names{i} = info_wpv.name{i};
        else
            grid_names{i} = sprintf('Grid_%d', i);
        end
        
        if ismember('CapMin', info_wpv.Properties.VariableNames)
            lower_bounds(i) = info_wpv.CapMin(i);
        else
            lower_bounds(i) = 0;
        end
        
        if ismember('CapMax', info_wpv.Properties.VariableNames)
            upper_bounds(i) = info_wpv.CapMax(i);
        else
            upper_bounds(i) = 10000;
        end
    end
    
catch ME
    warning('Could not read grid bounds from InfoWPV. Using defaults.');
    fprintf('Error: %s\n', ME.message);
    
    pv_for = readtable(data_file, 'Sheet', 'PVFor', 'VariableNamingRule', 'preserve');
    num_grids = width(pv_for) - 1;
    
    grid_names = cell(num_grids, 1);
    lower_bounds = zeros(num_grids, 1);
    upper_bounds = 10000 * ones(num_grids, 1);
    
    for i = 1:num_grids
        grid_names{i} = sprintf('Grid_%d', i);
    end
end

end

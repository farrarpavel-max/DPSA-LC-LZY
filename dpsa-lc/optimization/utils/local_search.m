function [best_capacities, best_npv, eval_count] = local_search(initial_capacities, cfg, grid_names, lower_bounds, upper_bounds)
% Local refinement using derivative-free optimization
% Supports coordinate descent and Nelder-Mead methods
%
% Inputs:
%   initial_capacities - Starting point
%   cfg - Configuration structure
%   grid_names - Grid names
%   lower_bounds - Lower capacity bounds
%   upper_bounds - Upper capacity bounds
%
% Outputs:
%   best_capacities - Refined capacity vector
%   best_npv - Best NPV found
%   eval_count - Number of evaluations used

eval_count = 0;
best_capacities = initial_capacities;
best_npv = evaluate_with_bounds(best_capacities, cfg, grid_names, lower_bounds, upper_bounds);
eval_count = eval_count + 1;

if cfg.verbose
    fprintf('Local search starting from NPV = %.6f\n', best_npv);
end

if strcmpi(cfg.local_search_method, 'coordinate_descent')
    [best_capacities, best_npv, eval_count] = coordinate_descent_search(...
        best_capacities, best_npv, cfg, grid_names, lower_bounds, upper_bounds, eval_count);
elseif strcmpi(cfg.local_search_method, 'nelder_mead')
    [best_capacities, best_npv, eval_count] = nelder_mead_search(...
        best_capacities, best_npv, cfg, grid_names, lower_bounds, upper_bounds, eval_count);
else
    warning('Unknown local search method: %s', cfg.local_search_method);
end

if cfg.verbose
    fprintf('Local search completed with NPV = %.6f after %d evaluations\n', best_npv, eval_count);
end

end

function [best_capacities, best_npv, eval_count] = coordinate_descent_search(...
    current_capacities, current_npv, cfg, grid_names, lower_bounds, upper_bounds, eval_count)

best_capacities = current_capacities;
best_npv = current_npv;
num_grids = length(current_capacities);

for iter = 1:cfg.local_search_max_iter
    improved = false;
    
    for grid_idx = 1:num_grids
        step_size = cfg.step_sizes_MW(1) * cfg.local_search_step_factor;
        
        for direction = [1, -1]
            test_capacities = best_capacities;
            test_capacities(grid_idx) = test_capacities(grid_idx) + direction * step_size;
            
            if test_capacities(grid_idx) < lower_bounds(grid_idx) || ...
               test_capacities(grid_idx) > upper_bounds(grid_idx)
                continue;
            end
            
            test_npv = evaluate_with_bounds(test_capacities, cfg, grid_names, lower_bounds, upper_bounds);
            eval_count = eval_count + 1;
            
            if test_npv > best_npv
                best_npv = test_npv;
                best_capacities = test_capacities;
                improved = true;
                if cfg.verbose
                    fprintf('  CD iter %d: grid %d improved to NPV = %.6f\n', iter, grid_idx, best_npv);
                end
                break;
            end
        end
    end
    
    if ~improved
        if cfg.verbose
            fprintf('  CD converged at iteration %d\n', iter);
        end
        break;
    end
end

end

function [best_capacities, best_npv, eval_count] = nelder_mead_search(...
    initial_capacities, initial_npv, cfg, grid_names, lower_bounds, upper_bounds, eval_count)

best_capacities = initial_capacities;
best_npv = initial_npv;
num_grids = length(initial_capacities);

simplex = zeros(num_grids + 1, num_grids);
simplex_values = zeros(num_grids + 1, 1);

simplex(1, :) = initial_capacities';
simplex_values(1) = initial_npv;

step = cfg.step_sizes_MW(1) * cfg.local_search_step_factor;
for i = 1:num_grids
    simplex(i + 1, :) = initial_capacities';
    simplex(i + 1, i) = simplex(i + 1, i) + step;
    simplex(i + 1, :) = project_to_bounds(simplex(i + 1, :), lower_bounds, upper_bounds);
    simplex_values(i + 1) = evaluate_with_bounds(simplex(i + 1, :), cfg, grid_names, lower_bounds, upper_bounds);
    eval_count = eval_count + 1;
end

alpha = cfg.nelder_mead_alpha;
gamma = cfg.nelder_mead_gamma;
rho = cfg.nelder_mead_rho;
sigma = cfg.nelder_mead_sigma;

for iter = 1:cfg.local_search_max_iter
    [sorted_values, sort_idx] = sort(simplex_values, 'descend');
    simplex = simplex(sort_idx, :);
    simplex_values = sorted_values;
    
    if simplex_values(1) > best_npv
        best_npv = simplex_values(1);
        best_capacities = simplex(1, :);
        if cfg.verbose
            fprintf('  NM iter %d: improved to NPV = %.6f\n', iter, best_npv);
        end
    end
    
    if abs(simplex_values(1) - simplex_values(end)) < cfg.local_search_tolerance
        if cfg.verbose
            fprintf('  NM converged at iteration %d\n', iter);
        end
        break;
    end
    
    centroid = mean(simplex(1:end-1, :), 1);
    
    reflected = centroid + alpha * (centroid - simplex(end, :));
    reflected = project_to_bounds(reflected, lower_bounds, upper_bounds);
    reflected_value = evaluate_with_bounds(reflected, cfg, grid_names, lower_bounds, upper_bounds);
    eval_count = eval_count + 1;
    
    if reflected_value >= simplex_values(2) && reflected_value < simplex_values(1)
        simplex(end, :) = reflected;
        simplex_values(end) = reflected_value;
    elseif reflected_value > simplex_values(1)
        expanded = centroid + gamma * (reflected - centroid);
        expanded = project_to_bounds(expanded, lower_bounds, upper_bounds);
        expanded_value = evaluate_with_bounds(expanded, cfg, grid_names, lower_bounds, upper_bounds);
        eval_count = eval_count + 1;
        
        if expanded_value > reflected_value
            simplex(end, :) = expanded;
            simplex_values(end) = expanded_value;
        else
            simplex(end, :) = reflected;
            simplex_values(end) = reflected_value;
        end
    else
        contracted = centroid + rho * (simplex(end, :) - centroid);
        contracted = project_to_bounds(contracted, lower_bounds, upper_bounds);
        contracted_value = evaluate_with_bounds(contracted, cfg, grid_names, lower_bounds, upper_bounds);
        eval_count = eval_count + 1;
        
        if contracted_value > simplex_values(end)
            simplex(end, :) = contracted;
            simplex_values(end) = contracted_value;
        else
            for i = 2:num_grids + 1
                simplex(i, :) = simplex(1, :) + sigma * (simplex(i, :) - simplex(1, :));
                simplex(i, :) = project_to_bounds(simplex(i, :), lower_bounds, upper_bounds);
                simplex_values(i) = evaluate_with_bounds(simplex(i, :), cfg, grid_names, lower_bounds, upper_bounds);
                eval_count = eval_count + 1;
            end
        end
    end
end

end

function npv = evaluate_with_bounds(capacities, cfg, grid_names, lower_bounds, upper_bounds)

capacities = project_to_bounds(capacities, lower_bounds, upper_bounds);

[npv, status] = evaluate_capacity(capacities, cfg, grid_names);

if ~strcmp(status, 'success') || isnan(npv)
    npv = -Inf;
    return;
end

penalty = 0;
for i = 1:length(capacities)
    if capacities(i) < lower_bounds(i)
        penalty = penalty + cfg.penalty_coeff_bounds * (lower_bounds(i) - capacities(i))^2;
    end
    if capacities(i) > upper_bounds(i)
        penalty = penalty + cfg.penalty_coeff_bounds * (capacities(i) - upper_bounds(i))^2;
    end
end

if npv < 0
    penalty = penalty + cfg.penalty_coeff_negative_npv * abs(npv);
end

npv = npv - penalty;

end

function projected = project_to_bounds(capacities, lower_bounds, upper_bounds)

projected = max(lower_bounds(:)', min(upper_bounds(:)', capacities));

end

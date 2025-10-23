function [best_capacities, best_npv] = run_optimization()
% Main capacity optimization driver with greedy + local search
% Implements greedy marginal-benefit build-up loop followed by
% optional derivative-free refinement (coordinate descent or Nelder-Mead)

close all; clearvars; clc;

addpath(fileparts(mfilename('fullpath')));
addpath(fullfile(fileparts(mfilename('fullpath')), 'utils'));

fprintf('\n');
fprintf('===============================================\n');
fprintf('   Capacity Optimization System\n');
fprintf('   Greedy + Local Search Method\n');
fprintf('===============================================\n\n');

cfg = config();

if cfg.verbose
    fprintf('Configuration loaded:\n');
    fprintf('  Evaluation budget: %d\n', cfg.evaluation_budget);
    fprintf('  Step sizes: [%s] MW\n', num2str(cfg.step_sizes_MW));
    fprintf('  Use subset years: %d\n', cfg.use_subset_years);
    if cfg.use_subset_years
        fprintf('  Subset years: [%s]\n', num2str(cfg.subset_years));
    end
    fprintf('  Local search enabled: %d\n', cfg.local_search_enabled);
    fprintf('  Local search method: %s\n', cfg.local_search_method);
    fprintf('\n');
end

[grid_names, lower_bounds, upper_bounds, num_grids] = get_grid_bounds(cfg.data_file);

fprintf('Grid information:\n');
for i = 1:num_grids
    fprintf('  %s: [%.0f, %.0f] MW\n', grid_names{i}, lower_bounds(i), upper_bounds(i));
end
fprintf('\n');

if ~exist(fileparts(cfg.log_file), 'dir')
    mkdir(fileparts(cfg.log_file));
end

current_capacities = lower_bounds;
current_npv = -Inf;
eval_count = 0;
no_improvement_count = 0;
best_capacities = current_capacities;
best_npv = current_npv;

fprintf('=== Phase 1: Greedy Marginal-Benefit Build-up ===\n\n');

if cfg.use_subset_years
    subset_years = cfg.subset_years;
    fprintf('Using subset years: [%s] for initial greedy search\n\n', num2str(subset_years));
else
    subset_years = [];
end

step_idx = 1;
while eval_count < cfg.evaluation_budget && no_improvement_count < cfg.max_no_improvement_count
    step_size = cfg.step_sizes_MW(min(step_idx, length(cfg.step_sizes_MW)));
    
    fprintf('Step size: %.0f MW (Evaluations: %d/%d, No improvement: %d/%d)\n', ...
        step_size, eval_count, cfg.evaluation_budget, no_improvement_count, cfg.max_no_improvement_count);
    
    best_marginal_gain = -Inf;
    best_grid_idx = -1;
    best_test_npv = -Inf;
    
    for grid_idx = 1:num_grids
        if current_capacities(grid_idx) + step_size > upper_bounds(grid_idx)
            continue;
        end
        
        test_capacities = current_capacities;
        test_capacities(grid_idx) = test_capacities(grid_idx) + step_size;
        
        [test_npv, test_status] = evaluate_capacity(test_capacities, cfg, grid_names, subset_years);
        eval_count = eval_count + 1;
        
        timestamp = datestr(now, 'yyyy-mm-dd_HH-MM-SS');
        if strcmp(test_status, 'success') && ~isnan(test_npv)
            marginal_gain = test_npv - current_npv;
            log_result(cfg.log_file, timestamp, test_capacities, grid_names, test_npv, ...
                sprintf('greedy_step%.0f', step_size), sprintf('Grid %d +%.0f MW, marginal=%.6f', grid_idx, step_size, marginal_gain));
            
            fprintf('  Grid %d (%s): +%.0f MW -> NPV = %.6f (marginal = %.6f)\n', ...
                grid_idx, grid_names{grid_idx}, step_size, test_npv, marginal_gain);
            
            if marginal_gain > best_marginal_gain
                best_marginal_gain = marginal_gain;
                best_grid_idx = grid_idx;
                best_test_npv = test_npv;
            end
        else
            log_result(cfg.log_file, timestamp, test_capacities, grid_names, NaN, test_status, ...
                sprintf('Grid %d +%.0f MW failed', grid_idx, step_size));
            fprintf('  Grid %d (%s): +%.0f MW -> FAILED (%s)\n', grid_idx, grid_names{grid_idx}, step_size, test_status);
        end
        
        if eval_count >= cfg.evaluation_budget
            fprintf('  Evaluation budget exhausted\n');
            break;
        end
    end
    
    if best_grid_idx > 0 && best_marginal_gain > 0
        current_capacities(best_grid_idx) = current_capacities(best_grid_idx) + step_size;
        current_npv = best_test_npv;
        no_improvement_count = 0;
        
        fprintf('  -> Selected Grid %d (%s): Total capacity = %.0f MW, NPV = %.6f\n\n', ...
            best_grid_idx, grid_names{best_grid_idx}, current_capacities(best_grid_idx), current_npv);
        
        if current_npv > best_npv
            best_npv = current_npv;
            best_capacities = current_capacities;
        end
    else
        no_improvement_count = no_improvement_count + 1;
        fprintf('  -> No improvement, reducing step size\n\n');
        step_idx = step_idx + 1;
        
        if step_idx > length(cfg.step_sizes_MW)
            fprintf('All step sizes exhausted\n');
            break;
        end
    end
end

fprintf('\nGreedy phase completed:\n');
fprintf('  Evaluations used: %d\n', eval_count);
fprintf('  Best NPV: %.6f\n', best_npv);
fprintf('  Best capacities: ');
for i = 1:num_grids
    fprintf('%s=%.2f MW ', grid_names{i}, best_capacities(i));
end
fprintf('\n\n');

if cfg.local_search_enabled && eval_count < cfg.evaluation_budget
    fprintf('=== Phase 2: Local Search Refinement ===\n\n');
    
    remaining_budget = cfg.evaluation_budget - eval_count;
    fprintf('Remaining evaluation budget: %d\n', remaining_budget);
    
    original_max_iter = cfg.local_search_max_iter;
    cfg.local_search_max_iter = min(cfg.local_search_max_iter, remaining_budget);
    
    [refined_capacities, refined_npv, local_eval_count] = local_search(...
        best_capacities, cfg, grid_names, lower_bounds, upper_bounds);
    
    eval_count = eval_count + local_eval_count;
    cfg.local_search_max_iter = original_max_iter;
    
    if refined_npv > best_npv
        fprintf('\nLocal search improved solution:\n');
        fprintf('  Before: NPV = %.6f\n', best_npv);
        fprintf('  After:  NPV = %.6f\n', refined_npv);
        fprintf('  Improvement: %.6f\n', refined_npv - best_npv);
        
        best_capacities = refined_capacities;
        best_npv = refined_npv;
        
        timestamp = datestr(now, 'yyyy-mm-dd_HH-MM-SS');
        log_result(cfg.log_file, timestamp, best_capacities, grid_names, best_npv, ...
            'local_search_improved', 'Local search refinement improved solution');
    else
        fprintf('\nLocal search did not improve solution\n');
    end
    
    fprintf('  Evaluations used in local search: %d\n\n', local_eval_count);
end

if cfg.use_subset_years
    fprintf('=== Phase 3: Full Horizon Validation ===\n\n');
    
    [full_npv, full_status] = promote_to_full_horizon(best_capacities, cfg, grid_names);
    
    if strcmp(full_status, 'success')
        fprintf('Full horizon validation successful\n');
        fprintf('  Subset-year NPV: %.6f\n', best_npv);
        fprintf('  Full-horizon NPV: %.6f\n', full_npv);
        fprintf('  Ratio: %.2f%%\n\n', (full_npv / best_npv) * 100);
        
        best_npv = full_npv;
    else
        fprintf('Full horizon validation failed: %s\n\n', full_status);
    end
end

fprintf('=== Optimization Complete ===\n\n');
fprintf('Final Results:\n');
fprintf('  Total evaluations: %d / %d\n', eval_count, cfg.evaluation_budget);
fprintf('  Best NPV: %.6f billion yuan\n', best_npv);
fprintf('\nBest capacity configuration:\n');
total_capacity = 0;
for i = 1:num_grids
    fprintf('  %s: %.2f MW\n', grid_names{i}, best_capacities(i));
    total_capacity = total_capacity + best_capacities(i);
end
fprintf('  Total: %.2f MW\n\n', total_capacity);

save(cfg.best_config_file, 'best_capacities', 'best_npv', 'grid_names', 'eval_count');
fprintf('Best configuration saved to: %s\n', cfg.best_config_file);
fprintf('Optimization log saved to: %s\n\n', cfg.log_file);

if cfg.plot_enabled
    plot_optimization_results(cfg.log_file, grid_names);
end

fprintf('===============================================\n\n');

end

function plot_optimization_results(log_file, grid_names)

try
    log_data = readtable(log_file);
    
    if height(log_data) == 0
        fprintf('No data to plot\n');
        return;
    end
    
    figure('Position', [100, 100, 1200, 800]);
    
    subplot(2, 1, 1);
    valid_npv = log_data.NPV_billion_yuan(~isnan(log_data.NPV_billion_yuan));
    plot(1:length(valid_npv), valid_npv, 'b.-', 'LineWidth', 1.5, 'MarkerSize', 8);
    xlabel('Evaluation Number');
    ylabel('NPV (billion yuan)');
    title('NPV Evolution During Optimization');
    grid on;
    
    if ~isempty(valid_npv)
        best_npv = max(valid_npv);
        best_idx = find(log_data.NPV_billion_yuan == best_npv, 1);
        hold on;
        plot(best_idx, best_npv, 'r*', 'MarkerSize', 15, 'LineWidth', 2);
        text(best_idx, best_npv, sprintf('  Best: %.4f', best_npv), 'FontSize', 10);
        hold off;
    end
    
    subplot(2, 1, 2);
    num_grids = length(grid_names);
    capacity_cols = 2:(num_grids + 1);
    
    if width(log_data) >= capacity_cols(end)
        for i = 1:min(num_grids, 5)
            col_idx = capacity_cols(i);
            valid_cap = table2array(log_data(:, col_idx));
            valid_cap = valid_cap(~isnan(valid_cap));
            plot(1:length(valid_cap), valid_cap, '.-', 'LineWidth', 1.5, 'DisplayName', grid_names{i});
            hold on;
        end
        hold off;
        xlabel('Evaluation Number');
        ylabel('Capacity (MW)');
        title('Capacity Evolution by Grid');
        legend('Location', 'best');
        grid on;
    end
    
    saveas(gcf, fullfile(fileparts(log_file), 'optimization_results.png'));
    fprintf('Plot saved to: %s\n', fullfile(fileparts(log_file), 'optimization_results.png'));
    
catch ME
    warning('Could not generate plots: %s', ME.message);
end

end

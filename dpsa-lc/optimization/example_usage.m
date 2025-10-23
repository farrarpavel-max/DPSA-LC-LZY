% Example usage of the capacity optimization system
% Demonstrates basic configuration and execution

clear; clc; close all;

fprintf('\n==========================================================\n');
fprintf('  Capacity Optimization - Example Usage\n');
fprintf('==========================================================\n\n');

fprintf('This example demonstrates how to use the capacity optimizer.\n');
fprintf('Press any key to continue...\n');
pause;

fprintf('\n--- Step 1: Load Default Configuration ---\n');
cfg = config();
fprintf('Configuration loaded successfully.\n');
fprintf('  Evaluation budget: %d\n', cfg.evaluation_budget);
fprintf('  Step sizes: [%s] MW\n', num2str(cfg.step_sizes_MW));
fprintf('  Local search method: %s\n', cfg.local_search_method);

fprintf('\n--- Step 2: Customize Configuration (Optional) ---\n');
fprintf('You can modify cfg parameters before optimization.\n');
fprintf('Example modifications:\n');
fprintf('  cfg.evaluation_budget = 100;  %% Reduce for faster testing\n');
fprintf('  cfg.step_sizes_MW = [50, 20]; %% Coarser steps\n');
fprintf('  cfg.local_search_enabled = false; %% Skip refinement\n');

cfg.evaluation_budget = 50;
cfg.step_sizes_MW = [100, 50];
cfg.use_subset_years = true;
cfg.subset_years = [1, 2];
cfg.local_search_enabled = false;

fprintf('\nApplied test configuration:\n');
fprintf('  Evaluation budget: %d (reduced for demo)\n', cfg.evaluation_budget);
fprintf('  Step sizes: [%s] MW\n', num2str(cfg.step_sizes_MW));
fprintf('  Subset years: [%s]\n', num2str(cfg.subset_years));

fprintf('\n--- Step 3: Run Optimization ---\n');
fprintf('Starting optimization...\n');
fprintf('Note: This is a demonstration. For real optimization,\n');
fprintf('      use the default configuration or customize as needed.\n\n');

try
    [best_capacities, best_npv] = run_optimization();
    
    fprintf('\n--- Step 4: Review Results ---\n');
    fprintf('Optimization completed successfully!\n');
    fprintf('  Best NPV: %.6f billion yuan\n', best_npv);
    fprintf('  Best capacities:\n');
    for i = 1:length(best_capacities)
        fprintf('    Grid %d: %.2f MW\n', i, best_capacities(i));
    end
    
    fprintf('\n--- Step 5: Analyze Optimization Log ---\n');
    if exist(cfg.log_file, 'file')
        log_data = readtable(cfg.log_file);
        fprintf('Log file contains %d evaluations\n', height(log_data));
        
        successful = log_data(strcmp(log_data.Status, 'success'), :);
        fprintf('Successful evaluations: %d\n', height(successful));
        
        if height(successful) > 0
            fprintf('\nTop 5 configurations by NPV:\n');
            [sorted_npv, sort_idx] = sort(successful.NPV_billion_yuan, 'descend');
            for i = 1:min(5, length(sorted_npv))
                idx = sort_idx(i);
                fprintf('  #%d: NPV = %.6f\n', i, sorted_npv(i));
            end
        end
    end
    
    fprintf('\n--- Step 6: Load Saved Results ---\n');
    if exist(cfg.best_config_file, 'file')
        loaded = load(cfg.best_config_file);
        fprintf('Best configuration loaded from file:\n');
        fprintf('  NPV: %.6f billion yuan\n', loaded.best_npv);
        fprintf('  Evaluations used: %d\n', loaded.eval_count);
    end
    
catch ME
    fprintf('\nOptimization failed with error:\n');
    fprintf('  %s\n', ME.message);
    fprintf('\nThis may be due to:\n');
    fprintf('  - Missing or invalid data files\n');
    fprintf('  - Incompatible MATLAB version (requires R2019a+)\n');
    fprintf('  - Issues with the dispatch optimization (Main.m)\n');
    fprintf('\nPlease check the prerequisites and try again.\n');
end

fprintf('\n==========================================================\n');
fprintf('  Example Complete\n');
fprintf('==========================================================\n\n');

fprintf('For production runs, use:\n');
fprintf('  [best_capacities, best_npv] = run_optimization();\n');
fprintf('with the default configuration in config.m\n\n');

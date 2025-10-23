# Quick Start Guide

## Installation Validation

Before running the optimizer, validate the installation:

```matlab
cd dpsa-lc/optimization
validate_installation()
```

This checks for:
- Required MATLAB version (R2019a+)
- All optimization files
- Data files and structure
- Core project files (Main.m, DPSA_DDDP.m, etc.)

## Basic Usage

### 1. Run with Default Configuration

```matlab
cd dpsa-lc/optimization
[best_capacities, best_npv] = run_optimization();
```

This will:
- Use default settings from `config.m`
- Perform greedy build-up with local refinement
- Evaluate on subset years [1,2,3] then validate on full horizon
- Save results to `optimization_log.csv` and `best_capacity.mat`

### 2. Run with Custom Configuration

```matlab
cd dpsa-lc/optimization

% Load and modify config
cfg_func = @config;
% Edit config.m file with your preferred settings, then:

[best_capacities, best_npv] = run_optimization();
```

### 3. Quick Test Run (Reduced Budget)

For testing or debugging, create a test script:

```matlab
cd dpsa-lc/optimization

% Temporarily modify config for quick test
% Create a copy of config.m as config_test.m with:
% - evaluation_budget = 20
% - step_sizes_MW = [100]
% - use_subset_years = true
% - subset_years = [1]
% - local_search_enabled = false

[best_capacities, best_npv] = run_optimization();
```

## Understanding Output

### Console Output

The optimizer prints progress in three phases:

**Phase 1: Greedy Build-up**
```
Step size: 100 MW (Evaluations: 5/500, No improvement: 0/20)
  Grid 1 (P1): +100 MW -> NPV = 2.345678 (marginal = 0.123456)
  Grid 2 (P2): +100 MW -> NPV = 2.456789 (marginal = 0.234567)
  -> Selected Grid 2: Total capacity = 100 MW, NPV = 2.456789
```

**Phase 2: Local Refinement**
```
Local search starting from NPV = 2.456789
  CD iter 1: grid 2 improved to NPV = 2.467890
Local search completed with NPV = 2.467890 after 15 evaluations
```

**Phase 3: Full Horizon Validation**
```
Full horizon NPV: 2.512345
Subset-year NPV: 2.467890
Ratio: 101.80%
```

### Output Files

1. **optimization_log.csv**
   - Complete history of all evaluations
   - Columns: Timestamp, Grid capacities, Total, NPV, Status, Notes
   - Can be imported to Excel/Python for analysis

2. **best_capacity.mat**
   - MATLAB data file with best solution
   - Variables: `best_capacities`, `best_npv`, `grid_names`, `eval_count`
   - Load with: `load('best_capacity.mat')`

3. **optimization_results.png**
   - Visualization of optimization progress
   - Top plot: NPV evolution
   - Bottom plot: Capacity evolution by grid

## Common Configuration Changes

### Faster Testing (Reduced Budget)

Edit `config.m`:
```matlab
cfg.evaluation_budget = 50;
cfg.step_sizes_MW = [100, 50];
cfg.use_subset_years = true;
cfg.subset_years = [1];
cfg.local_search_enabled = false;
```

### Thorough Optimization (Production)

Edit `config.m`:
```matlab
cfg.evaluation_budget = 1000;
cfg.step_sizes_MW = [100, 50, 20, 10, 5];
cfg.use_subset_years = true;
cfg.subset_years = [1, 2, 3, 4, 5];
cfg.local_search_enabled = true;
cfg.local_search_method = 'coordinate_descent';
cfg.local_search_max_iter = 100;
```

### Disable Subset-Year Approximation

For small datasets or when accuracy is critical:

Edit `config.m`:
```matlab
cfg.use_subset_years = false;
```

This evaluates every candidate on the full horizon (slower but exact).

### Change Local Search Method

Edit `config.m`:
```matlab
cfg.local_search_method = 'nelder_mead';  % Instead of 'coordinate_descent'
```

## Analyzing Results

### Load and Analyze Log

```matlab
log_data = readtable('optimization_log.csv');

% Filter successful evaluations
successful = log_data(strcmp(log_data.Status, 'success'), :);

% Find best configuration
[best_npv, idx] = max(successful.NPV_billion_yuan);
best_config = successful(idx, :);

fprintf('Best NPV: %.6f\n', best_npv);
fprintf('Best configuration:\n');
disp(best_config);

% Plot NPV progression
figure;
plot(successful.NPV_billion_yuan, 'b.-');
xlabel('Evaluation');
ylabel('NPV (billion yuan)');
title('NPV Progression');
grid on;
```

### Load Saved Best Configuration

```matlab
results = load('best_capacity.mat');

fprintf('Best NPV: %.6f billion yuan\n', results.best_npv);
fprintf('Evaluations used: %d\n', results.eval_count);
fprintf('\nBest capacities:\n');
for i = 1:length(results.best_capacities)
    fprintf('  %s: %.2f MW\n', results.grid_names{i}, results.best_capacities(i));
end
```

### Compare Multiple Runs

```matlab
% Load results from multiple optimization runs
run1 = load('optimization_run1/best_capacity.mat');
run2 = load('optimization_run2/best_capacity.mat');

fprintf('Run 1: NPV = %.6f, Evals = %d\n', run1.best_npv, run1.eval_count);
fprintf('Run 2: NPV = %.6f, Evals = %d\n', run2.best_npv, run2.eval_count);

% Plot comparison
figure;
bar([run1.best_npv, run2.best_npv]);
set(gca, 'XTickLabel', {'Run 1', 'Run 2'});
ylabel('NPV (billion yuan)');
title('Optimization Comparison');
```

## Troubleshooting

### Issue: "Cannot read grid bounds from InfoWPV"

**Solution**: Check that `Data/DataWS.xlsx` contains an `InfoWPV` sheet with columns for grid information. The optimizer will use defaults if the sheet is missing, but results may not be optimal.

### Issue: "Dispatch optimization failed"

**Solution**: 
1. Verify that `Main.m` runs successfully on its own
2. Check that all required data sheets exist in `DataWS.xlsx`
3. Ensure MATLAB version is R2019a or later
4. Review error messages in console output

### Issue: "NPV calculation returns NaN"

**Solution**:
1. Check that `Result/ResultWS.xlsx` is generated correctly
2. Verify the "逐年电量" sheet exists with required columns
3. Ensure data format matches expected structure

### Issue: "No improvement in greedy phase"

**Solution**:
1. Check initial capacities (lower_bounds) - may already be optimal
2. Try smaller step sizes
3. Verify capacity bounds are not too restrictive
4. Check if NPV function is working correctly

### Issue: Optimization is too slow

**Solution**:
1. Reduce `evaluation_budget`
2. Use fewer/larger step sizes (e.g., `[100, 50]` instead of `[100, 50, 20, 10, 5]`)
3. Use smaller `subset_years` (e.g., `[1]` or `[1, 2]`)
4. Disable local search for initial exploration

## Advanced Usage

### Resume from Log

If optimization was interrupted, you can extract the best configuration so far:

```matlab
log_data = readtable('optimization_log.csv');
successful = log_data(strcmp(log_data.Status, 'success'), :);
[~, idx] = max(successful.NPV_billion_yuan);
best_row = successful(idx, :);

% Extract capacities (adjust column indices based on actual log)
num_grids = 2;  % Adjust based on your system
capacities = zeros(num_grids, 1);
for i = 1:num_grids
    capacities(i) = best_row.(i+1);  % Columns 2 onwards are capacities
end

% Use these capacities as starting point for refinement
```

### Batch Optimization Runs

Run multiple optimizations with different configurations:

```matlab
results = struct();

for budget = [100, 200, 500]
    fprintf('\nRunning with budget = %d\n', budget);
    
    % Modify config
    cfg = config();
    cfg.evaluation_budget = budget;
    
    % Run optimization (would need to modify run_optimization to accept cfg)
    [caps, npv] = run_optimization();
    
    results(end+1).budget = budget;
    results(end).npv = npv;
    results(end).capacities = caps;
end

% Compare results
for i = 1:length(results)
    fprintf('Budget %d: NPV = %.6f\n', results(i).budget, results(i).npv);
end
```

## Getting Help

For detailed documentation, see:
- `README.md` - Complete system documentation
- `example_usage.m` - Example script with step-by-step walkthrough
- `validate_installation.m` - Installation checker
- Individual function help: `help function_name`

For issues or questions:
1. Check console error messages
2. Review log file for evaluation status
3. Verify data file format and content
4. Test with reduced evaluation budget first
5. Check MATLAB version and toolbox availability

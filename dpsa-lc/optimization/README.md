# Capacity Optimization System

## Overview

This module implements a greedy plus local-search capacity optimizer with configurable logging for optimizing wind and solar capacity allocations across multiple grids. The system evaluates candidate capacity configurations through the dispatch+NPV pipeline and uses marginal-benefit analysis to build up optimal capacity assignments.

## Architecture

### Main Components

1. **config.m** - Configuration script defining all optimization parameters
2. **run_optimization.m** - Main optimization driver
3. **utils/** - Utility functions for evaluation, logging, and refinement

### Optimization Pipeline

```
1. Load Configuration → 2. Get Grid Bounds → 3. Greedy Search → 4. Local Refinement → 5. Full Validation
```

#### Phase 1: Greedy Marginal-Benefit Build-up
- Starts from minimum capacities
- Iteratively adds capacity to the grid with best marginal NPV improvement
- Uses configurable step sizes (ΔMW ladder)
- Respects per-grid capacity limits and evaluation budgets
- Supports subset-year evaluation for faster iterations

#### Phase 2: Local Search Refinement (Optional)
- Refines greedy solution using derivative-free optimization
- Two methods supported:
  - **Coordinate Descent**: One-dimensional search along each coordinate
  - **Nelder-Mead**: Simplex-based optimization
- Uses bound projection and penalties for constraint handling

#### Phase 3: Full Horizon Validation
- Promotes best subset-year candidate to full-horizon evaluation
- Validates performance across all years

## Configuration Parameters

### Evaluation Budget
- `evaluation_budget`: Maximum number of NPV evaluations (default: 500)
- `max_no_improvement_count`: Early termination threshold (default: 20)

### Step Sizes
- `step_sizes_MW`: Capacity increment ladder, e.g., [100, 50, 20, 10]
- Automatically reduces step size when no improvement found

### Subset-Year Settings
- `use_subset_years`: Enable subset-year evaluation (default: true)
- `subset_years`: Years to use for fast evaluation, e.g., [1, 2, 3]
- `full_horizon_threshold`: Threshold for promoting to full validation

### Retry/Backoff Parameters
- `max_retries`: Maximum retry attempts on failure (default: 3)
- `retry_delay`: Initial delay between retries (default: 5 seconds)
- `backoff_multiplier`: Exponential backoff multiplier (default: 1.5)

### Data Paths
- `data_file`: Path to input data (DataWS.xlsx)
- `result_file`: Path to dispatch results (ResultWS.xlsx)
- `log_file`: Path to CSV log file
- `best_config_file`: Path to save best configuration (.mat)

### Local Search Settings
- `local_search_enabled`: Enable local refinement (default: true)
- `local_search_method`: 'coordinate_descent' or 'nelder_mead'
- `local_search_max_iter`: Maximum iterations (default: 50)
- `local_search_step_factor`: Step size multiplier (default: 0.5)
- `local_search_tolerance`: Convergence tolerance (default: 1e-4)

### Nelder-Mead Parameters
- `nelder_mead_alpha`: Reflection coefficient (default: 1.0)
- `nelder_mead_gamma`: Expansion coefficient (default: 2.0)
- `nelder_mead_rho`: Contraction coefficient (default: 0.5)
- `nelder_mead_sigma`: Shrink coefficient (default: 0.5)

### Penalty Coefficients
- `penalty_coeff_bounds`: Penalty for bound violations (default: 1e6)
- `penalty_coeff_negative_npv`: Penalty for negative NPV (default: 1e3)

## Usage

### Basic Usage

```matlab
cd dpsa-lc/optimization
[best_capacities, best_npv] = run_optimization();
```

### Output Files

1. **optimization_log.csv**: Complete evaluation history
   - Columns: Timestamp, Grid capacities (MW), Total capacity, NPV, Status, Notes
   - Supports resume: appends to existing log

2. **best_capacity.mat**: Best configuration found
   - Variables: `best_capacities`, `best_npv`, `grid_names`, `eval_count`

3. **optimization_results.png**: Visualization plots
   - NPV evolution over evaluations
   - Capacity evolution by grid

### Example Configuration Modifications

```matlab
% Edit optimization/config.m

% For faster testing with reduced budget
cfg.evaluation_budget = 100;
cfg.step_sizes_MW = [50, 20];

% For more thorough optimization
cfg.evaluation_budget = 1000;
cfg.step_sizes_MW = [100, 50, 20, 10, 5];

% To disable local search
cfg.local_search_enabled = false;

% To use Nelder-Mead instead of coordinate descent
cfg.local_search_method = 'nelder_mead';

% To evaluate on full horizon from the start
cfg.use_subset_years = false;
```

## Utility Functions

### evaluate_capacity.m
Orchestrates single capacity evaluation:
1. Writes PVFor sheet with capacity-adjusted coefficients
2. Runs dispatch optimization (Main.m)
3. Computes NPV from results
4. Returns NPV value and status

### get_grid_bounds.m
Extracts grid information from data file:
- Grid names
- Lower capacity bounds (MW)
- Upper capacity bounds (MW)

### log_result.m
Logs evaluation results to CSV:
- Timestamp
- Per-grid capacities
- Total capacity
- NPV value
- Status (success, failed, infeasible, etc.)
- Optional notes

Supports append mode for resume capability.

### local_search.m
Performs derivative-free local refinement:
- Coordinate descent: searches along each coordinate direction
- Nelder-Mead: simplex-based method for multivariate optimization
- Bound projection and penalty handling

### promote_to_full_horizon.m
Validates subset-year solution on full horizon:
- Restores full data
- Re-evaluates on all years
- Logs full-horizon NPV

## Safeguards

### Early Termination
- Stops if no improvement for `max_no_improvement_count` consecutive iterations
- Automatic step size reduction when plateau detected

### Bound Enforcement
- Projects capacity vectors to feasible region
- Adds penalties for bound violations in objective function

### Failure Handling
- Retry mechanism with exponential backoff
- Status tracking for each evaluation
- Graceful degradation on dispatch failures

### Data Backup
- Automatically backs up original data file
- Restores data between evaluations

## Resume Support

The optimization log supports resuming interrupted runs:
1. Log file uses append mode
2. Each evaluation timestamped
3. Can analyze partial results from incomplete runs

To analyze partial results:
```matlab
log_data = readtable('optimization/optimization_log.csv');
successful = log_data(strcmp(log_data.Status, 'success'), :);
[best_npv, idx] = max(successful.NPV_billion_yuan);
best_config = successful(idx, :);
```

## Integration with Existing Pipeline

The optimizer integrates with the existing DPSA-DDDP dispatch system:
1. Reads grid definitions from `Data/DataWS.xlsx`
2. Modifies PVFor sheet with capacity multipliers
3. Calls `Main.m` for dispatch optimization
4. Reads results from `Result/ResultWS.xlsx`
5. Computes NPV using economic parameters

No modifications to core dispatch code required.

## Performance Considerations

### Evaluation Speed
- Each evaluation requires full DPSA-DDDP run (~minutes)
- Subset-year evaluation significantly faster (3 years vs. 67 years)
- Local search limited by evaluation budget

### Memory Usage
- Stores full simplex for Nelder-Mead (N+1 points)
- Coordinate descent more memory-efficient
- Log file grows with evaluations (append mode)

### Computational Cost
- Greedy phase: O(N × K) evaluations (N=grids, K=iterations)
- Local search: O(N × M) evaluations (M=max iterations)
- Total: typically 100-1000 evaluations

## Troubleshooting

### Common Issues

**Dispatch optimization fails**
- Check data file format and paths
- Verify Main.m runs successfully standalone
- Review MATLAB version compatibility (R2019a+)

**NPV calculation returns NaN**
- Verify result file contains required sheets
- Check for missing columns in result data
- Ensure year count matches data structure

**No improvement in greedy phase**
- Initial capacities may already be optimal
- Try smaller step sizes
- Check if bounds are too restrictive

**Local search doesn't improve**
- Solution may already be local optimum
- Try different local_search_method
- Increase local_search_step_factor for broader search

## Future Enhancements

Potential extensions:
- Parallel evaluation of candidate grids
- Adaptive step size based on sensitivity
- Multi-objective optimization (NPV + reliability)
- Uncertainty-aware robust optimization
- Machine learning surrogate models for fast evaluation
- Batch evaluation strategies
- Warm-start from previous optimization runs

## References

- Greedy algorithm for capacity expansion
- Nelder-Mead simplex method (Nelder & Mead, 1965)
- Coordinate descent optimization
- DPSA-DDDP dynamic programming framework

# Capacity Optimization System

## Quick Start

The capacity optimization system has been implemented in the `optimization/` directory.

### Installation Check

```matlab
cd dpsa-lc/optimization
validate_installation()
```

### Run Optimization

```matlab
cd dpsa-lc/optimization
[best_capacities, best_npv] = run_optimization();
```

## System Overview

The optimization system implements a **greedy plus local-search capacity optimizer** with comprehensive logging capabilities. It finds optimal wind and solar capacity allocations across multiple grids by maximizing Net Present Value (NPV).

### Key Features

1. **Greedy Marginal-Benefit Build-up**: Incrementally adds capacity to grids with best NPV improvement
2. **Configurable Step Sizes**: Automatic ΔMW ladder with fallback (e.g., 100 → 50 → 20 → 10 MW)
3. **Subset-Year Evaluation**: Fast iteration using representative years (e.g., [1,2,3])
4. **Local Search Refinement**: Coordinate descent or Nelder-Mead optimization
5. **Full-Horizon Validation**: Promotes best subset-year candidate to complete evaluation
6. **Comprehensive Logging**: CSV log with timestamp, capacities, NPV, status for all evaluations
7. **Resume Support**: Append-mode logging enables analysis of interrupted runs
8. **Bound Enforcement**: Respects per-grid capacity limits with penalty-based handling

## File Structure

```
dpsa-lc/
├── optimization/
│   ├── config.m                          # Configuration parameters
│   ├── run_optimization.m                # Main optimization driver
│   ├── utils/
│   │   ├── get_grid_bounds.m            # Extract grid info from data
│   │   ├── evaluate_capacity.m          # NPV evaluation orchestration
│   │   ├── log_result.m                 # CSV logging utility
│   │   ├── local_search.m               # Local refinement methods
│   │   └── promote_to_full_horizon.m    # Full validation
│   ├── README.md                         # Comprehensive documentation
│   ├── QUICKSTART.md                     # Quick start guide
│   ├── IMPLEMENTATION_NOTES.md           # Implementation details
│   ├── example_usage.m                   # Example script
│   ├── validate_installation.m           # Installation checker
│   └── test_syntax.m                     # Syntax validation
└── OPTIMIZATION_SYSTEM.md                # This file
```

## Optimization Pipeline

```
┌──────────────────────────────────────────────────────────────────┐
│                    Capacity Optimization                         │
└──────────────────────────────────────────────────────────────────┘
                                │
                                ▼
┌──────────────────────────────────────────────────────────────────┐
│  Phase 1: Greedy Marginal-Benefit Build-up                      │
│  • Start from minimum capacities                                 │
│  • For each iteration:                                           │
│    - Test +ΔMW for each grid (evaluate NPV)                     │
│    - Select grid with best marginal improvement                  │
│    - Add capacity to selected grid                               │
│  • Use subset years for fast evaluation                         │
│  • Reduce step size when no improvement                         │
│  • Terminate on budget/no-improvement threshold                 │
└──────────────────────────────────────────────────────────────────┘
                                │
                                ▼
┌──────────────────────────────────────────────────────────────────┐
│  Phase 2: Local Search Refinement (Optional)                    │
│  • Refine greedy solution using:                                │
│    - Coordinate Descent (1D search per coordinate)              │
│    - Nelder-Mead (simplex-based optimization)                   │
│  • Small movements around greedy optimum                        │
│  • Bound projection for feasibility                             │
│  • Convergence on tolerance or max iterations                   │
└──────────────────────────────────────────────────────────────────┘
                                │
                                ▼
┌──────────────────────────────────────────────────────────────────┐
│  Phase 3: Full Horizon Validation                               │
│  • Promote best subset-year candidate                           │
│  • Evaluate on all years (full horizon)                         │
│  • Report final NPV and capacity configuration                  │
│  • Save best configuration to .mat file                         │
└──────────────────────────────────────────────────────────────────┘
                                │
                                ▼
┌──────────────────────────────────────────────────────────────────┐
│  Outputs:                                                        │
│  • optimization_log.csv - Complete evaluation history           │
│  • best_capacity.mat - Best configuration found                 │
│  • optimization_results.png - Visualization plots               │
└──────────────────────────────────────────────────────────────────┘
```

## Configuration

All optimization parameters are defined in `optimization/config.m`:

### Essential Parameters

```matlab
% Evaluation budget
cfg.evaluation_budget = 500;                    % Max NPV evaluations
cfg.max_no_improvement_count = 20;              % Early termination threshold

% Step sizes (MW increments)
cfg.step_sizes_MW = [100, 50, 20, 10];         % Automatic reduction

% Subset-year settings
cfg.use_subset_years = true;                    % Enable fast iteration
cfg.subset_years = [1, 2, 3];                   % Years for evaluation

% Local search
cfg.local_search_enabled = true;                % Enable refinement
cfg.local_search_method = 'coordinate_descent'; % or 'nelder_mead'
cfg.local_search_max_iter = 50;                 % Max refinement iterations
```

### Data Paths

```matlab
cfg.data_file = 'Data/DataWS.xlsx';            % Input data
cfg.result_file = 'Result/ResultWS.xlsx';      % Dispatch results
cfg.log_file = 'optimization/optimization_log.csv';
cfg.best_config_file = 'optimization/best_capacity.mat';
```

## Usage Examples

### Basic Usage (Default Configuration)

```matlab
cd dpsa-lc/optimization
[best_capacities, best_npv] = run_optimization();
```

### Quick Test (Reduced Budget)

Modify `config.m`:
```matlab
cfg.evaluation_budget = 50;
cfg.step_sizes_MW = [100];
cfg.subset_years = [1];
cfg.local_search_enabled = false;
```

Then run:
```matlab
[best_capacities, best_npv] = run_optimization();
```

### Production Run (Thorough Optimization)

Modify `config.m`:
```matlab
cfg.evaluation_budget = 1000;
cfg.step_sizes_MW = [100, 50, 20, 10, 5];
cfg.subset_years = [1, 2, 3, 4, 5];
cfg.local_search_enabled = true;
cfg.local_search_max_iter = 100;
```

### Analyze Results

```matlab
% Load optimization log
log_data = readtable('optimization/optimization_log.csv');
successful = log_data(strcmp(log_data.Status, 'success'), :);

% Find best configuration
[best_npv, idx] = max(successful.NPV_billion_yuan);
best_config = successful(idx, :);

% Load saved results
results = load('optimization/best_capacity.mat');
fprintf('Best NPV: %.6f billion yuan\n', results.best_npv);
```

## Output Files

### optimization_log.csv

Complete history of all capacity evaluations:

| Timestamp | Grid1_MW | Grid2_MW | Total_MW | NPV_billion_yuan | Status | Notes |
|-----------|----------|----------|----------|------------------|--------|-------|
| 2024-01-15_10-30-45 | 100 | 0 | 100 | 1.234567 | success | Grid 1 +100 MW |
| 2024-01-15_10-35-12 | 0 | 100 | 100 | 1.345678 | success | Grid 2 +100 MW |
| ... | ... | ... | ... | ... | ... | ... |

**Features**:
- Append-mode (supports resume)
- Human-readable (Excel/Python compatible)
- Timestamp for each evaluation
- Status tracking (success, failed, infeasible, etc.)

### best_capacity.mat

MATLAB data file with best solution:

```matlab
load('optimization/best_capacity.mat');
% Variables:
%   best_capacities - Vector of optimal capacities (MW)
%   best_npv - Best NPV value (billion yuan)
%   grid_names - Cell array of grid names
%   eval_count - Number of evaluations used
```

### optimization_results.png

Visualization plots:
1. **Top plot**: NPV evolution over evaluations
2. **Bottom plot**: Capacity evolution by grid (first 5 grids)

## Integration with DPSA-DDDP

The optimizer seamlessly integrates with the existing dispatch system:

1. **Reads** `Data/DataWS.xlsx`:
   - InfoWPV: Grid information
   - PVFor: Output coefficients

2. **Modifies** PVFor sheet:
   - Multiplies coefficients by capacity values
   - Creates backup before modification

3. **Executes** `Main.m`:
   - Runs DPSA-DDDP dispatch optimization
   - Generates `Result/ResultWS.xlsx`

4. **Calculates** NPV:
   - Reads dispatch results
   - Applies economic parameters
   - Returns NPV in billion yuan

5. **Logs** evaluation:
   - Appends to CSV log
   - Tracks status and notes

## Performance

### Evaluation Speed

- **Subset-year** (3 years): ~1-2 minutes per evaluation
- **Full-horizon** (67 years): ~20-40 minutes per evaluation
- **Speedup**: 20x+ with subset-year approximation

### Typical Optimization Times

| Configuration | Evaluations | Mode | Time |
|--------------|-------------|------|------|
| Quick test | 50 | Subset-year | ~1-2 hours |
| Development | 100 | Subset-year | ~2-3 hours |
| Production | 500 | Subset-year | ~8-16 hours |
| Accurate | 100 | Full-horizon | ~30-60 hours |

### Computational Complexity

- **Greedy phase**: O(N × K) evaluations
  - N = number of grids
  - K = number of iterations
  
- **Local search**: O(N × M) evaluations
  - M = max_iter
  - Nelder-Mead: O((N+1) × M)

## Troubleshooting

### Common Issues

**"Cannot read grid bounds from InfoWPV"**
- InfoWPV sheet missing or invalid
- System uses defaults (0-10000 MW per grid)
- Check `Data/DataWS.xlsx` format

**"Dispatch optimization failed"**
- Verify `Main.m` runs standalone
- Check MATLAB version (R2019a+)
- Review data file format
- Check Result/ directory permissions

**"NPV calculation returns NaN"**
- Result file missing or incomplete
- Required columns not found
- Check dispatch completed successfully

**"No improvement in greedy phase"**
- Initial capacities may be optimal
- Try smaller step sizes
- Check capacity bounds
- Verify NPV calculation

## Documentation

- **README.md**: Comprehensive system documentation
- **QUICKSTART.md**: Quick start guide with examples
- **IMPLEMENTATION_NOTES.md**: Design decisions and technical details
- **example_usage.m**: Step-by-step walkthrough script
- **validate_installation.m**: Installation checker

## Key Benefits

1. **Efficiency**: Greedy approach explores search space in O(N×K) evaluations vs O(2^N) for exhaustive search
2. **Flexibility**: Configurable budgets, step sizes, and methods
3. **Robustness**: Handles evaluation failures gracefully with retry logic
4. **Transparency**: Complete logging of all evaluations with status tracking
5. **Resumability**: Append-mode logging enables analysis of partial results
6. **Scalability**: Subset-year approximation enables optimization on large datasets
7. **Validation**: Full-horizon validation ensures solution quality

## Limitations

1. **Local Optima**: Greedy may miss global optimum (mitigate with multiple runs)
2. **Evaluation Cost**: Each NPV calculation requires full dispatch run (~minutes)
3. **Single Objective**: Only optimizes NPV (future: multi-objective)
4. **Deterministic**: No uncertainty modeling (future: stochastic optimization)
5. **Sequential**: No parallel evaluation (future: parallel computing)

## Future Enhancements

Potential extensions documented in IMPLEMENTATION_NOTES.md:
- Parallel evaluation of candidate grids
- Adaptive step sizing from sensitivity analysis
- Multi-objective optimization (NPV + reliability)
- Surrogate models for fast evaluation
- Bayesian optimization with Gaussian processes
- GPU acceleration for ML surrogates

## Support

For questions or issues:
1. Run `validate_installation()` to check setup
2. Review error messages in console output
3. Check optimization_log.csv for evaluation status
4. Test with reduced evaluation budget first
5. Refer to documentation in optimization/

## Citation

If you use this optimization system in research, please cite:

```
Capacity Optimization System for DPSA-LC
Greedy plus Local-Search Method with Configurable Logging
Implementation: 2024
```

## License

Same license as the parent DPSA-LC project.

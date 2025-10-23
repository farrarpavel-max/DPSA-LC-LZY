# Implementation Notes

## Overview

This document describes the implementation of the greedy plus local-search capacity optimizer with configurable logging for the DPSA-LC project.

## Files Created

### Configuration
- **config.m** - Central configuration script capturing all optimization parameters
  - Evaluation budgets and termination criteria
  - Step size ladder (ΔMW increments)
  - Subset-year vs full-horizon settings
  - Retry/backoff parameters
  - Data paths and output locations
  - Local search method selection and parameters
  - Penalty coefficients for constraint handling

### Main Script
- **run_optimization.m** - Main optimization driver orchestrating the three-phase process
  - Phase 1: Greedy marginal-benefit build-up loop
  - Phase 2: Optional derivative-free refinement
  - Phase 3: Full-horizon validation for subset-year runs
  - Integrated logging and progress reporting
  - Plot generation for result visualization

### Utility Functions

#### Core Evaluation
- **utils/evaluate_capacity.m** - Reusable evaluation orchestration
  - Writes PVFor sheet with capacity-adjusted coefficients
  - Runs dispatch optimization (calls Main.m)
  - Computes NPV from results
  - Handles subset-year evaluation
  - Includes data backup/restore mechanism
  - Status tracking for each evaluation

#### Grid Management
- **utils/get_grid_bounds.m** - Fetches grid information from data file
  - Reads InfoWPV sheet for grid names and bounds
  - Falls back to defaults if sheet missing
  - Returns lower/upper capacity bounds per grid

#### Result Logging
- **utils/log_result.m** - CSV logging with append/resume support
  - Timestamp for each evaluation
  - Per-grid capacities with grid names
  - Total capacity across all grids
  - NPV value in billion yuan
  - Status (success, failed, infeasible, etc.)
  - Optional notes field
  - Creates header row on first write
  - Appends subsequent records

#### Local Refinement
- **utils/local_search.m** - Derivative-free optimization refinement
  - Coordinate descent implementation
  - Nelder-Mead simplex implementation
  - Bound projection for feasibility
  - Penalty handling for constraint violations
  - Configurable convergence criteria

#### Validation
- **utils/promote_to_full_horizon.m** - Subset-year to full-horizon promotion
  - Restores full data from backup
  - Re-evaluates on complete time horizon
  - Logs full-horizon NPV
  - Reports comparison metrics

### Documentation
- **README.md** - Comprehensive system documentation
- **QUICKSTART.md** - Quick start guide with examples
- **IMPLEMENTATION_NOTES.md** - This file
- **example_usage.m** - Demonstration script with step-by-step walkthrough
- **validate_installation.m** - Installation checker

## Key Design Decisions

### 1. Greedy Marginal-Benefit Approach

**Rationale**: Full combinatorial optimization infeasible due to:
- High dimensionality (N grids)
- Expensive objective function (minutes per evaluation)
- Non-convex search space

**Implementation**: 
- Start from lower bounds (or zero)
- At each iteration, test +ΔMW for each grid
- Select grid with best marginal NPV improvement
- Continue until no improvement or budget exhausted
- Use step size ladder to escape local plateaus

**Advantages**:
- Efficient exploration (O(N×K) evaluations)
- Guaranteed monotonic improvement
- Interpretable results (marginal contribution by grid)
- Natural handling of capacity constraints

### 2. Subset-Year Approximation

**Rationale**: Full 67-year evaluation too slow for iterative optimization

**Implementation**:
- Use first few years (e.g., [1,2,3]) for greedy search
- Assumes early years representative of full horizon
- Promote best candidate to full validation at end
- Configurable year selection

**Advantages**:
- 20x+ speedup (3 years vs 67 years)
- Enables larger evaluation budgets
- Still validates on full horizon at end

**Risks**:
- May miss inter-year dependencies
- Subset must be representative
- Mitigation: configurable year selection

### 3. Two-Method Local Search

**Coordinate Descent**:
- One-dimensional search along each coordinate
- Simple and robust
- Good for separable problems
- Lower computational cost

**Nelder-Mead**:
- Multi-dimensional simplex search
- Better for non-separable problems
- Requires N+1 function evaluations per iteration
- More sophisticated but slower

**Selection**: User-configurable via `local_search_method`

### 4. Penalty-Based Constraint Handling

**Approach**: Soft constraints via penalty functions

**Implementation**:
```matlab
penalty = 0;
if capacity < lower_bound
    penalty += K1 * (lower_bound - capacity)^2
if capacity > upper_bound
    penalty += K1 * (capacity - upper_bound)^2
if npv < 0
    penalty += K2 * abs(npv)

objective = npv - penalty
```

**Rationale**:
- Derivative-free methods need continuous objective
- Hard constraints create discontinuities
- Penalties guide search to feasible region
- Tunable penalty coefficients (K1, K2)

### 5. Append-Mode Logging

**Format**: CSV with fixed schema

**Schema**:
```
Timestamp, Grid1_MW, Grid2_MW, ..., Total_MW, NPV_billion_yuan, Status, Notes
```

**Features**:
- Append-only (no overwrite risk)
- Human-readable (Excel/Python compatible)
- Resume support (can restart from log)
- Status tracking for debugging

**Alternatives Considered**:
- MATLAB .mat files: not human-readable
- JSON: harder to import to Excel
- Database: overkill for single-user optimization

### 6. Three-Phase Architecture

**Phase 1: Greedy Build-up**
- Explores search space efficiently
- Provides good initial solution
- Majority of evaluation budget

**Phase 2: Local Refinement**
- Polishes greedy solution
- Small movements around optimum
- Optional (can disable)

**Phase 3: Full Validation**
- Validates subset-year approximation
- Provides true NPV estimate
- Only runs once (on best candidate)

**Rationale**: Separation of concerns enables:
- Independent testing of each phase
- Flexible configuration (can skip phases)
- Clear progress reporting
- Easy debugging

## Integration Points

### Data File (DataWS.xlsx)

**Read**:
- InfoWPV: grid names, bounds (optional)
- PVFor: output coefficients (baseline)
- Q: inflow data (for subset-year extraction)

**Write**:
- PVFor: capacity-adjusted coefficients (transient)

**Backup**: Original file backed up as DataWS.xlsx.backup

### Dispatch System (Main.m)

**Call**: Direct execution via `Main;` in MATLAB

**Input**: Reads DataWS.xlsx (modified PVFor)

**Output**: Writes ResultWS.xlsx

**Assumptions**:
- Main.m can be called repeatedly
- Operates on current working directory
- Generates ResultWS.xlsx in Result/

### NPV Calculation

**Adaptation**: Based on calculation_for_npv.m

**Inputs**:
- DataWS.xlsx (PVFor sheet)
- ResultWS.xlsx (逐年电量 sheet)
- Capacity vector

**Output**: NPV in billion yuan

**Economic Parameters** (hardcoded):
- Wind unit cost: 4760 k¥/MW
- Solar unit cost: 4480 k¥/MW
- Wind price: 0.35 ¥/kWh
- Solar price: 0.35 ¥/kWh
- Wind O&M: 25 ¥/MWh
- Solar O&M: 15 ¥/MWh
- Discount rate: 5%

## Error Handling

### Evaluation Failures

**Causes**:
- Dispatch infeasibility (constraint violations)
- File I/O errors (locked files, permissions)
- Invalid data format
- Numerical issues (NaN, Inf)

**Handling**:
- Return NaN NPV with error status
- Log failure with status code
- Continue optimization (skip failed candidate)
- Retry mechanism with exponential backoff

### Data Integrity

**Backup Strategy**:
- Create .backup on first evaluation
- Restore from backup before each evaluation
- Never modify backup file

**Validation**:
- Check file existence before read/write
- Validate sheet names and column headers
- Handle missing columns gracefully
- Verify data dimensions match expected

### Convergence Issues

**No Improvement**:
- Counter increments each iteration without gain
- Terminates after max_no_improvement_count
- Automatically reduces step size before terminating

**Budget Exhaustion**:
- Tracks evaluations across all phases
- Stops when budget reached
- Returns best solution found so far

## Performance Characteristics

### Computational Complexity

**Greedy Phase**: O(N × K)
- N = number of grids
- K = number of iterations
- Each iteration: N evaluations

**Local Search**: O(N × M)
- N = number of grids (for coordinate descent)
- M = max_iter
- Nelder-Mead: O((N+1) × M)

**Total**: Typically 100-1000 evaluations

### Memory Usage

**Data Structures**:
- Capacity vectors: O(N) per candidate
- Log file: O(E × N) for E evaluations
- Simplex (Nelder-Mead): O(N² + N)

**Estimates**:
- N=10 grids: ~KB per candidate
- E=1000 evaluations: ~MB log file
- No significant memory constraints

### Timing

**Per-Evaluation**:
- Subset-year (3 years): ~1-2 minutes
- Full-horizon (67 years): ~20-40 minutes
- Varies with DPSA-DDDP convergence

**Full Optimization**:
- Budget 100, subset-year: ~2-3 hours
- Budget 500, subset-year: ~8-16 hours
- Budget 100, full-horizon: ~30-60 hours

## Testing Strategy

### Unit Testing

**validate_installation.m**:
- Checks file existence
- Validates data structure
- Tests individual functions
- Verifies MATLAB version

**Recommended**:
- Create test data with 2-3 years
- Run with budget=10 for quick validation
- Verify log file format
- Check plot generation

### Integration Testing

**example_usage.m**:
- End-to-end workflow demonstration
- Reduced evaluation budget
- Checks all output files
- Verifies results loading

**Recommended**:
- Run full pipeline on test data
- Verify Main.m integration
- Check NPV calculation accuracy
- Test resume from log

### Validation Testing

**Convergence**:
- Verify monotonic NPV improvement in greedy
- Check local search finds improvement
- Validate termination conditions

**Optimality**:
- Compare with manual search on small problem
- Test sensitivity to initial conditions
- Verify bound enforcement

## Configuration Guidelines

### Quick Testing
```matlab
evaluation_budget = 20
step_sizes_MW = [100]
subset_years = [1]
local_search_enabled = false
```

### Development
```matlab
evaluation_budget = 100
step_sizes_MW = [100, 50]
subset_years = [1, 2, 3]
local_search_enabled = true
```

### Production
```matlab
evaluation_budget = 500-1000
step_sizes_MW = [100, 50, 20, 10]
subset_years = [1, 2, 3, 4, 5]
local_search_enabled = true
local_search_max_iter = 50-100
```

### Full-Horizon (Accurate but Slow)
```matlab
evaluation_budget = 50-100
step_sizes_MW = [100, 50]
use_subset_years = false
local_search_enabled = false
```

## Future Enhancements

### High Priority
1. **Parallel Evaluation**: Evaluate multiple grids simultaneously
2. **Adaptive Step Sizing**: Learn optimal step sizes from gradient estimates
3. **Warm Start**: Resume from previous optimization runs
4. **Surrogate Models**: Fast NPV approximation with occasional refinement

### Medium Priority
5. **Multi-Objective**: Optimize NPV + reliability + environmental metrics
6. **Sensitivity Analysis**: Output sensitivity to capacity changes
7. **Scenario Analysis**: Robust optimization under uncertainty
8. **Interactive Visualization**: Real-time plots during optimization

### Low Priority
9. **Genetic Algorithm**: Alternative global optimization method
10. **Bayesian Optimization**: Sample-efficient method with GP surrogate
11. **Export to Python**: Integration with pandas/sklearn ecosystem
12. **GPU Acceleration**: For surrogate model training

## Known Limitations

1. **NPV Calculation**: Hardcoded economic parameters
   - **Mitigation**: Document parameters clearly
   - **Future**: Load from config or data file

2. **Single Objective**: Only optimizes NPV
   - **Mitigation**: Add constraints for reliability
   - **Future**: Multi-objective optimization

3. **Deterministic**: No uncertainty modeling
   - **Mitigation**: Test on multiple inflow scenarios
   - **Future**: Stochastic optimization

4. **No Parallel Evaluation**: Sequential only
   - **Mitigation**: Run multiple optimizations overnight
   - **Future**: Parallel Computing Toolbox integration

5. **Local Optima**: Greedy may miss global optimum
   - **Mitigation**: Multiple restarts with different step sizes
   - **Future**: Global optimization methods

## Maintenance Notes

### Updating Economic Parameters

Edit `utils/evaluate_capacity.m`, function `calculate_npv_from_results`:

```matlab
% Lines to modify:
bw = 0.35 * 10^8;      % Wind electricity price
bs = 0.35 * 10^8;      % Solar electricity price
comw = 25.0 / 1000;    % Wind O&M cost
coms = 15.0 / 1000;    % Solar O&M cost
cinw = 4760 * 1000;    % Wind investment cost
cins = 4480 * 1000;    % Solar investment cost
dr = 0.05;             % Discount rate
```

### Adding New Grids

Update `Data/DataWS.xlsx`:
1. Add columns to InfoWPV sheet
2. Add columns to PVFor sheet
3. Update capacity bounds if needed

No code changes required - system auto-detects grid count.

### Changing Data File Structure

If sheet names or column headers change:
1. Update `utils/get_grid_bounds.m` for InfoWPV changes
2. Update `utils/evaluate_capacity.m` for PVFor/results changes
3. Test with `validate_installation.m`

### Version Control

Recommended git workflow:
1. Commit config.m changes separately
2. Never commit optimization_log.csv (add to .gitignore)
3. Commit best_capacity.mat for important runs
4. Tag releases with optimization results

## References

- Nelder, J. A., & Mead, R. (1965). A simplex method for function minimization. The Computer Journal, 7(4), 308-313.
- Wright, M. H. (1996). Direct search methods: Once scorned, now respectable. Numerical Analysis 1995, 191-208.
- Kolda, T. G., Lewis, R. M., & Torczon, V. (2003). Optimization by direct search: New perspectives on some classical and modern methods. SIAM Review, 45(3), 385-482.

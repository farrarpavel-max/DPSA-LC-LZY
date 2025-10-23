function cfg = config()
% Configuration for capacity optimization
% Defines evaluation budgets, step sizes, subset-year settings,
% retry parameters, and data paths for greedy + local search optimization

cfg = struct();

cfg.evaluation_budget = 500;
cfg.max_no_improvement_count = 20;

cfg.step_sizes_MW = [100, 50, 20, 10];

cfg.use_subset_years = true;
cfg.subset_years = [1, 2, 3];
cfg.full_horizon_threshold = 0.9;

cfg.max_retries = 3;
cfg.retry_delay = 5;
cfg.backoff_multiplier = 1.5;

cfg.data_file = fullfile(fileparts(fileparts(mfilename('fullpath'))), 'Data', 'DataWS.xlsx');
cfg.result_file = fullfile(fileparts(fileparts(mfilename('fullpath'))), 'Result', 'ResultWS.xlsx');
cfg.log_file = fullfile(fileparts(mfilename('fullpath')), 'optimization_log.csv');
cfg.best_config_file = fullfile(fileparts(mfilename('fullpath')), 'best_capacity.mat');

cfg.project_root = fileparts(fileparts(mfilename('fullpath')));

cfg.local_search_enabled = true;
cfg.local_search_method = 'coordinate_descent';
cfg.local_search_max_iter = 50;
cfg.local_search_step_factor = 0.5;
cfg.local_search_tolerance = 1e-4;

cfg.nelder_mead_alpha = 1.0;
cfg.nelder_mead_gamma = 2.0;
cfg.nelder_mead_rho = 0.5;
cfg.nelder_mead_sigma = 0.5;

cfg.penalty_coeff_bounds = 1e6;
cfg.penalty_coeff_negative_npv = 1e3;

cfg.parallel_enabled = false;

cfg.verbose = true;
cfg.plot_enabled = true;

end

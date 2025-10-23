function validate_installation()
% Validate optimization system installation and dependencies
% Checks for required files, data, and MATLAB features

fprintf('\n');
fprintf('============================================================\n');
fprintf('  Capacity Optimization System - Installation Validation\n');
fprintf('============================================================\n\n');

all_passed = true;

fprintf('1. Checking MATLAB version...\n');
matlab_version = version('-release');
year = str2double(matlab_version(1:4));
if year >= 2019
    fprintf('   [PASS] MATLAB %s (requires R2019a+)\n', matlab_version);
else
    fprintf('   [FAIL] MATLAB %s (requires R2019a+)\n', matlab_version);
    all_passed = false;
end

fprintf('\n2. Checking required files...\n');
script_dir = fileparts(mfilename('fullpath'));
required_files = {
    'config.m';
    'run_optimization.m';
    'utils/get_grid_bounds.m';
    'utils/evaluate_capacity.m';
    'utils/log_result.m';
    'utils/local_search.m';
    'utils/promote_to_full_horizon.m';
};

for i = 1:length(required_files)
    file_path = fullfile(script_dir, required_files{i});
    if exist(file_path, 'file')
        fprintf('   [PASS] %s\n', required_files{i});
    else
        fprintf('   [FAIL] %s not found\n', required_files{i});
        all_passed = false;
    end
end

fprintf('\n3. Checking project structure...\n');
project_root = fileparts(script_dir);
project_files = {
    'Main.m';
    'inputData.m';
    'DPSA_DDDP.m';
    'getResult.m';
    'organizeData.m';
    'outputData.m';
};

for i = 1:length(project_files)
    file_path = fullfile(project_root, project_files{i});
    if exist(file_path, 'file')
        fprintf('   [PASS] %s\n', project_files{i});
    else
        fprintf('   [FAIL] %s not found\n', project_files{i});
        all_passed = false;
    end
end

fprintf('\n4. Checking data files...\n');
data_dir = fullfile(project_root, 'Data');
if exist(data_dir, 'dir')
    fprintf('   [PASS] Data directory exists\n');
    
    data_file = fullfile(data_dir, 'DataWS.xlsx');
    if exist(data_file, 'file')
        fprintf('   [PASS] DataWS.xlsx exists\n');
        
        try
            sheets = sheetnames(data_file);
            required_sheets = {'InfoWPV', 'PVFor', 'InfoRes', 'Q'};
            for i = 1:length(required_sheets)
                if ismember(required_sheets{i}, sheets)
                    fprintf('   [PASS] Sheet "%s" exists\n', required_sheets{i});
                else
                    fprintf('   [WARN] Sheet "%s" not found\n', required_sheets{i});
                end
            end
        catch ME
            fprintf('   [WARN] Could not read sheets: %s\n', ME.message);
        end
    else
        fprintf('   [FAIL] DataWS.xlsx not found\n');
        all_passed = false;
    end
else
    fprintf('   [FAIL] Data directory not found\n');
    all_passed = false;
end

fprintf('\n5. Checking Result directory...\n');
result_dir = fullfile(project_root, 'Result');
if exist(result_dir, 'dir')
    fprintf('   [PASS] Result directory exists\n');
else
    fprintf('   [WARN] Result directory not found (will be created)\n');
end

fprintf('\n6. Testing configuration loading...\n');
try
    cfg = config();
    fprintf('   [PASS] Configuration loaded successfully\n');
    fprintf('   - Evaluation budget: %d\n', cfg.evaluation_budget);
    fprintf('   - Step sizes: [%s] MW\n', num2str(cfg.step_sizes_MW));
    fprintf('   - Local search: %s\n', cfg.local_search_method);
catch ME
    fprintf('   [FAIL] Configuration loading failed: %s\n', ME.message);
    all_passed = false;
end

fprintf('\n7. Testing utility functions...\n');
try
    if exist(data_file, 'file')
        [grid_names, lower_bounds, upper_bounds, num_grids] = get_grid_bounds(data_file);
        fprintf('   [PASS] get_grid_bounds() works\n');
        fprintf('   - Found %d grids\n', num_grids);
    else
        fprintf('   [SKIP] Cannot test get_grid_bounds() without data file\n');
    end
catch ME
    fprintf('   [FAIL] get_grid_bounds() failed: %s\n', ME.message);
    all_passed = false;
end

try
    test_log = fullfile(script_dir, 'test_log.csv');
    if exist(test_log, 'file')
        delete(test_log);
    end
    log_result(test_log, datestr(now), [100, 200], {'Grid1', 'Grid2'}, 1.234, 'test', 'validation');
    if exist(test_log, 'file')
        fprintf('   [PASS] log_result() works\n');
        delete(test_log);
    else
        fprintf('   [FAIL] log_result() did not create file\n');
        all_passed = false;
    end
catch ME
    fprintf('   [FAIL] log_result() failed: %s\n', ME.message);
    all_passed = false;
end

fprintf('\n8. Checking MATLAB toolboxes...\n');
try
    ver_info = ver;
    toolbox_names = {ver_info.Name};
    
    required_toolboxes = {'MATLAB', 'Optimization Toolbox'};
    optional_toolboxes = {'Parallel Computing Toolbox', 'Statistics and Machine Learning Toolbox'};
    
    for i = 1:length(required_toolboxes)
        if any(contains(toolbox_names, required_toolboxes{i}))
            fprintf('   [PASS] %s available\n', required_toolboxes{i});
        else
            fprintf('   [WARN] %s not found (may be required)\n', required_toolboxes{i});
        end
    end
    
    for i = 1:length(optional_toolboxes)
        if any(contains(toolbox_names, optional_toolboxes{i}))
            fprintf('   [INFO] %s available\n', optional_toolboxes{i});
        else
            fprintf('   [INFO] %s not available (optional)\n', optional_toolboxes{i});
        end
    end
catch ME
    fprintf('   [WARN] Could not check toolboxes: %s\n', ME.message);
end

fprintf('\n============================================================\n');
if all_passed
    fprintf('  Validation Result: ALL CHECKS PASSED\n');
    fprintf('  The optimization system is ready to use.\n');
    fprintf('\n  Run optimization with:\n');
    fprintf('    [best_capacities, best_npv] = run_optimization();\n');
else
    fprintf('  Validation Result: SOME CHECKS FAILED\n');
    fprintf('  Please address the issues above before running optimization.\n');
end
fprintf('============================================================\n\n');

end

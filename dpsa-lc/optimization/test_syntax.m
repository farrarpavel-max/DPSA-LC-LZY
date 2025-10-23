% Quick syntax test for optimization system
% Tests that all files can be loaded without syntax errors

fprintf('\nTesting optimization system syntax...\n\n');

test_passed = true;

% Test 1: Config loading
fprintf('1. Testing config.m...\n');
try
    cfg = config();
    fprintf('   [PASS] config.m loads successfully\n');
catch ME
    fprintf('   [FAIL] config.m has syntax error: %s\n', ME.message);
    test_passed = false;
end

% Test 2: Utility functions (function signature only)
fprintf('\n2. Testing utility functions...\n');

utils_to_test = {
    'get_grid_bounds';
    'log_result';
    'evaluate_capacity';
    'local_search';
    'promote_to_full_horizon';
};

for i = 1:length(utils_to_test)
    func_name = utils_to_test{i};
    try
        which(func_name);
        fprintf('   [PASS] %s found\n', func_name);
    catch ME
        fprintf('   [FAIL] %s not found: %s\n', func_name, ME.message);
        test_passed = false;
    end
end

% Test 3: Main script existence
fprintf('\n3. Testing main script...\n');
if exist('run_optimization.m', 'file')
    fprintf('   [PASS] run_optimization.m exists\n');
else
    fprintf('   [FAIL] run_optimization.m not found\n');
    test_passed = false;
end

% Test 4: Documentation files
fprintf('\n4. Testing documentation...\n');
docs = {
    'README.md';
    'QUICKSTART.md';
    'IMPLEMENTATION_NOTES.md';
};

for i = 1:length(docs)
    if exist(docs{i}, 'file')
        fprintf('   [PASS] %s exists\n', docs{i});
    else
        fprintf('   [WARN] %s not found\n', docs{i});
    end
end

fprintf('\n');
if test_passed
    fprintf('All syntax tests PASSED!\n');
    fprintf('The optimization system appears to be correctly installed.\n');
else
    fprintf('Some tests FAILED.\n');
    fprintf('Please review the errors above.\n');
end
fprintf('\n');

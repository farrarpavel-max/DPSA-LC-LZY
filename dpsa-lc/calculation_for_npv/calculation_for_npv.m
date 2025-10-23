function status = calculation_for_npv(varargin)
%CALCULATION_FOR_NPV Backwards-compatible wrapper around compute_npv.
%   STATUS = CALCULATION_FOR_NPV(WINDCAP, SOLARCAP) delegates to COMPUTE_NPV
%   with the supplied capacities and returns the resulting status struct.
%
%   STATUS = CALCULATION_FOR_NPV(WINDCAP, SOLARCAP, OPTIONS) forwards the
%   OPTIONS struct to COMPUTE_NPV, allowing callers to override data/result
%   file locations or other parameters.
%
%   CALCULATION_FOR_NPV() with no input arguments launches an interactive
%   prompt that mirrors the legacy behaviour. The computed NPV is displayed
%   in the command window and the STATUS struct is returned.
%
%   See also: COMPUTE_NPV

if nargin == 0
    fprintf('--- 计算NPV (交互模式) ---\n');
    windCap = localPromptCapacity('请输入风电装机容量 (MW): ');
    solarCap = localPromptCapacity('请输入光伏装机容量 (MW): ');
    status = compute_npv(windCap, solarCap);
    if status.success
        fprintf('净现值(NPV): %.6f 亿元\n', status.value);
    else
        fprintf('NPV计算失败: %s\n', status.message);
    end
    return;
end

if nargin < 2
    error('calculation_for_npv:InsufficientInputs', ...
        'Provide both wind and solar capacities, or call without arguments for interactive mode.');
end

windCapacity = varargin{1};
solarCapacity = varargin{2};

if nargin >= 3
    options = varargin{3};
    if ~isstruct(options)
        error('calculation_for_npv:InvalidOptions', 'OPTIONS must be provided as a struct.');
    end
else
    options = struct();
end

status = compute_npv(windCapacity, solarCapacity, options);

end

% -------------------------------------------------------------------------
function value = localPromptCapacity(prompt)
while true
    raw = input(prompt, 's');
    value = str2double(strtrim(raw));
    if ~isnan(value) && value > 0
        break;
    end
    fprintf('输入无效，请输入正数 (MW)。\n');
end
end

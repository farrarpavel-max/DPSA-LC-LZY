function [numYea, ninYea, stepT, T] = getStep(dataRes)
% 得到时间参数：年数、年内时段数、时段步长、总时段数
% Yuan 20230419

[numYea, ninYea] = size(dataRes.Q{1, 1});
ninYea = ninYea - 1;
T = numYea * ninYea;

% 时段步长（时段小时数）
switch ninYea
    case 12
        stepT = 24 * 30.4;      % 月尺度
    case 36
        stepT = 24 * 30.4 / 3;  % 旬尺度
    case 365
        stepT = 24;             % 日尺度
    case 366
        stepT = 24;             % 日尺度
    otherwise
        stepT = -1;             % 直接报错
end

end
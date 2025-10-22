%%  常规调度（简化运行策略）
%   2021.04.01 by Liu Zheyuan
clear, clc, close all

%% 初始化数据
fileName = "../Data/DataWS - Rule.xlsx";
[dataRes, dataWPV, dataPum, dataCha] = inputData(fileName);
numRes = size(dataRes, 1);
[numYea, ninYea, stepT, T] = getStep(dataRes);

% 保证供水
MMin = [1580; 2290; 2850; 2520; 6900];

ZPro = zeros(numRes, T + 1);    % 水位过程
V = zeros(numRes, T + 1);       % 库容过程
q = zeros(numRes, T);           % 出库过程
w = zeros(numRes, 1);           % 保证供水次数
p = zeros(numRes, 1);           % 保证率

%%  简化运行
for id = 1 : numRes
    % 参数初始化
    M = MMin(id, 1);
    ZV = dataRes.ZV{id, 1};
    ZNor = dataRes.ZNor(id);
    ZDea = dataRes.ZDea(id);
    ZMin = dataRes.ZMin{id, 1}';
    ZMax = dataRes.ZMax{id, 1}';
    V(id, 1) = interpol(ZV(:, 1), ZV(:, 2), dataRes.ZOri(id));

    % 变量边界
    if isempty(ZMin)
        ZMin = repmat(ZDea, 1, ninYea);
    end
    if isempty(ZMax)
        ZMax = repmat(ZNor, 1, ninYea);
    end
    VMin = interpol(ZV(:, 1), ZV(:, 2), ZMin);
    VMax = interpol(ZV(:, 1), ZV(:, 2), ZMax);

    % 入库流量
    Q = dataRes.Q{id, 1}{:, 2 : end}';
    if id == 1
        Q = Q(:)';
    else
        Q = Q(:)' + q(id - 1, :);
    end
    
    for t = 1 : T
        iCon = mod(t - 1, ninYea) + 1;
        
        X = Q(1, t);
        S = (V(id, t) - VMin(iCon)) * 10^8 / stepT / 3600;
        
        if X + S < M
            q(id, t) = max(X + S, 0);
            V(id, t + 1) = V(id, t) + (Q(1, t) - q(id, t)) * stepT * 3600 / 10^8;
        else
            q(id, t) = M;
            V(id, t + 1) = V(id, t) + (Q(1, t) - q(id, t)) * stepT * 3600 / 10^8;
            w(id, 1) = w(id, 1) + 1;
            if V(id, t + 1) > VMax(iCon)
                V(id, t + 1) = VMax(iCon);
                q(id, t) = (V(id, t) - V(id, t + 1)) * 10^8 / stepT / 3600 + Q(1, t);
            end
        end
    end

    p(id, 1) = w(id, 1) / (T + 1) * 100;
    ZPro(id, :) = interpol(ZV(:, 2), ZV(:, 1), V(id, :));
end

save('ZPro.mat', 'ZPro');

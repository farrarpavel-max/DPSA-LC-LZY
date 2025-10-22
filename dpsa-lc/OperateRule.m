clear, clc, close all

%% 准备数据 ===============================================================
fileName = "../Data/DataWD - Check.xlsx";
[dataRes, dataWPV, dataPum, dataCha] = inputData(fileName);
[numYea, ninYea, stepT, T] = getStep(dataRes);

PVFor = dataWPV.PVFor;
PV = PVFor{1, 1} + PVFor{2, 1}; 
% PV = [PVFor{1, 1} + PVFor{2, 1}; PVFor{3, 1} + PVFor{4, 1}; PVFor{5, 1} + PVFor{6, 1}; PVFor{7, 1}; PVFor{8, 1}]; 

numRes = size(dataRes, 1);
rule = cell(numRes, 1);
for id = 1 : numRes
    % rule{id, 1} = readtable("../Result/ResultRuleStatic.xlsx", "Sheet", "WD", "VariableNamingRule", "preserve");
    rule{id, 1} = readtable("../Result/ResultRuleDynamics.xlsx", "Sheet", 'WD', "VariableNamingRule", "preserve");
    % rule{id, 1} = readtable("../Result/ResultRuleStatic.xlsx", "Sheet", ['WS-', num2str(id)], "VariableNamingRule", "preserve");

    if size(rule{id, 1}, 1) ~= T
        rule{id, 1} = repmat(rule{id, 1}{:, :}, numYea, 1);
    else
        rule{id, 1} = rule{id, 1}{:, :};
    end
end

%% 调度运行 ===============================================================
% 可用能量计算：固定以死水位为下限，非时段水位下限
q = zeros(numRes, T);
ZPro = zeros(numRes, T + 1);
VPro = zeros(numRes, T + 1);

for id = 1 : numRes
    K = dataRes.K(id);
    ZV = dataRes.ZV{id, 1};
    zq = dataRes.zq{id, 1};
    HLos = dataRes.HLos(id);
    ZNor = dataRes.ZNor(id);
    ZDea = dataRes.ZDea(id);
    ZMin = dataRes.ZMin{id, 1}';
    ZMax = dataRes.ZMax{id, 1}';
    qMin = dataRes.qMin{id, 1}';
    qMax = dataRes.qMax{id, 1}';
    
    VDea = interpol(ZV(:, 1), ZV(:, 2), ZDea);
    VPro(id, 1) = interpol(ZV(:, 1), ZV(:, 2), dataRes.ZOri(id));

    % 变量边界
    if isempty(ZMin)
        ZMin = repmat(ZDea, 1, ninYea);
    end
    if isempty(ZMax)
        ZMax = repmat(ZNor, 1, ninYea);
    end
    VMin = interpol(ZV(:, 1), ZV(:, 2), ZMin);
    VMax = interpol(ZV(:, 1), ZV(:, 2), ZMax);
    if isempty(qMin)
        qMin = repmat(0, 1, ninYea);    %#ok
    end
    if isempty(qMax)
        qMax = repmat(Inf, 1, ninYea);  %#ok
    end

    % 入库流量
    Q = dataRes.Q{id, 1}{:, 2 : end}';
    if id == 1
        Q = Q(:)';
    else
        Q = Q(:)' + q(id - 1, :);
    end

    for t = 1 : T
        % 输入能量
        VTem = VDea + Q(1, t) * stepT * 3600 / 10^8;
        ZTem = interpol(ZV(:, 2), ZV(:, 1), VTem);
        Z = (ZTem + ZDea) / 2;
        z = interpol(zq(:, 1), zq(:, 2), Q(1, t));
        H = Z - z - HLos;
        IE = (K * Q(1, t) * H / 10^3 + PV(id, t)) * stepT / 10^5;

        % 存储能量
        ZTem = interpol(ZV(:, 2), ZV(:, 1), VPro(id, t));
        Z = (ZTem + ZDea) / 2;
        QTem = (VPro(id, t) - VDea) * 10^8 / stepT / 3600;
        z = interpol(zq(:, 1), zq(:, 2), QTem);
        H = Z - z - HLos;
        SE = K * QTem * H * stepT / 10^8;

        % 指导运行
        AE = IE + SE;
        iCon = mod(t - 1, ninYea) + 1;
        switch rule{id, 1}(t, 2)
            case 1
                VCal = rule{id, 1}(t, 3) * AE + rule{id, 1}(t, 4);
                VPro(id, t + 1) = max(min(VCal, VMax(iCon)), VMin(iCon));
                q(id, t) = (VPro(id, t) - VPro(id, t + 1)) * 10^8 / stepT / 3600 + Q(1, t);
            case 2
                qCal = rule{id, 1}(t, 3) * AE + rule{id, 1}(t, 4);
                q(id, t) = max(min(qCal, qMax(iCon)), qMin(iCon));
                VCal = VPro(id, t) + (Q(1, t) - q(id, t)) * stepT * 3600 / 10^8;
                VPro(id, t + 1) = max(min(VCal, VMax(iCon)), VMin(iCon));
                q(id, t) = (VPro(id, t) - VPro(id, t + 1)) * 10^8 / stepT / 3600 + Q(1, t);
            otherwise
                break
        end
    end

    % 水位过程
    ZPro(id, :) = interpol(ZV(:, 2), ZV(:, 1), VPro(id, :));
end

save('ZPro.mat', 'ZPro');
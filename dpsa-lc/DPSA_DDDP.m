function [result, dataRes, dataWPV, dataPum, dataCha] = DPSA_DDDP(dataRes, dataWPV, dataPum, dataCha, numApp, numDis, numPoi, stpPoi)
% 逐次逼近动态规划（Successive Approximation Dynamic Programming， DPSA）
% Yuan 20230302

% 数据准备
[numRes, ~] = size(dataRes);
[dataRes, dataWPV, dataPum, dataCha, Q, PVFor, ZMat, ZPro] = organizeData(dataRes, dataWPV, dataPum, dataCha, numApp, numPoi);

% 初始化结果信息（带惩罚总发电量、总发电量）
result = zeros(numApp, numRes, 2);

% 寻优计算
for ia = 1 : numApp
    for id = 1 : numRes
        [result(ia, id, 1), dataRes, ZPro] = DDDP(dataRes, dataCha, Q, PVFor, ZMat, ZPro, ia, id, numDis, numPoi, stpPoi(id));
    end
end

% 结果处理
[result, dataRes, dataWPV, dataPum, dataCha] = getResult(result, dataRes, dataWPV, dataPum, dataCha, Q, PVFor, numApp);

end

function [result, dataRes, ZPro] = DDDP(dataRes, dataCha, Q, PVFor, ZMat, ZPro, ia, id, numDis, numPoi, stpPoi)
% 离散微分动态规划（Discrete Differential Dynamic Program, DDDP）
% Yuan 20230302

% 对于需要调度的水库
if dataRes.nedOpe(id) == 1
    [numYea, ninYea, stepT, T] = getStep(dataRes);
    numSid = (numPoi - 1) / 2;      % 廊道一侧间距数

    % 水位上下限 1 * (T + 1)
    ZNor = dataRes.ZNor(id);
    ZDea = dataRes.ZDea(id);
    ZMin = dataRes.ZMin{id, 1}';
    ZMax = dataRes.ZMax{id, 1}';
    if isempty(ZMin)
        ZMin = repmat(ZDea, 1, T + 1);
    else
        ZMin = [ZMin(end), repmat(ZMin, 1, numYea)];
    end
    if isempty(ZMax)
        ZMax = repmat(ZNor, 1, T + 1);
    else
        ZMax = [ZMax(end), repmat(ZMax, 1, numYea)];
    end

    numTem = 0;                     % 微分次数
    ZMatTem = ZMat{id, 1};          % 离散矩阵
    while true
        numRow = size(ZMatTem, 1);      % 离散矩阵行数
        goal = zeros(numRow, T + 1);    % 目标函数矩阵
        next = zeros(numRow, T + 1);    % 最优位置矩阵
        path = zeros(2, T + 1);         % 最优轨迹(水位，位置）
        goaTems = zeros(numRow, 2);     % 目标函数容器

        tic
        % DP 一次寻优
        for j = 1 : T           % 1 - 804
            col = T - j + 1;    % 804 - 1

            % 搜寻该列所有结点
            for row = 1 : numRow
                if ZMatTem(row, col) < 0
                    continue
                end

                goaTems(:, :) = -Inf;
                numgoa = 0;
                % 搜寻当前结点
                for i = 1 : numRow
                    if ZMatTem(i, col + 1) < 0
                        continue
                    end

                    ZPro(id, col) = ZMatTem(row, col);
                    ZPro(id, col + 1) = ZMatTem(i, col + 1);
                    iCon = mod(col - 1, ninYea) + 1;

                    % 计算目标函数（考虑约束条件）
                    goaTem = getgoal(dataRes, dataCha, Q(:, col), PVFor(:, col), ZPro(:, col : col + 1), iCon, stepT);
                    if isnan(goaTem)
                        continue
                    end
                    
                    % 添加结点
                    goaTems(numgoa + 1, :) = [goaTem + goal(i, col + 1), i];
                    numgoa = numgoa + 1;
                end

                % 优化选择
                if numgoa > 0
                    [~, ig] = max(goaTems(1 : numgoa, 1));
                    goal(row, col) = goaTems(ig, 1);
                    next(row, col) = goaTems(ig, 2);
                else
                    ZMatTem(row, col) = -1;
                    continue
                end
            end
        end
        
        % 回代最优轨迹
        path(2, 1) = 1;     % 当前列最优行
        path(1, 1) = ZMatTem(1, 1);
        for j = 2 : T + 1
            path(2, j) = next(path(2, j - 1), j - 1);
            path(1, j) = ZMatTem(path(2, j), j);
        end
        toc

        % 判断微分次数
        numTem = numTem + 1;
        disp([ia, id, numTem]);
        if numTem >= numDis
            dataRes.Z{id, 1}(ia + 1, :) = path(1, :);
            ZPro(id, :) = path(1, :);
            result = goal(1, 1) / numYea;
            break
        else
            % 离散微分廊道
            if numTem >= 6
                stpPoi = stpPoi * 0.65;
            end
            
            ZMatTem = ones(numPoi, T + 1) * -1;
            ZMatTem(1, 1) = path(1, 1);
            ZMatTem(1, end) = path(1, end);
            for j = 2 : T
                ZMatTem(:, j) = (path(1, j) + numSid * stpPoi : -stpPoi : path(1, j) - numSid * stpPoi)';
                for i = 1 : numPoi
                    if ZMatTem(i, j) < ZMin(j) || ZMatTem(i, j) > ZMax(j)
                        ZMatTem(i, j) = -1;
                    end
                end
            end
        end
    end

% 对于无需调度的径流式水库
else
    dataRes.Z{id, 1}(ia + 1, :) = dataRes.Z{id, 1}(ia, :);
    result = 0;
end

end

function goal = getgoal(dataRes, dataCha, QT, PVForT, ZProT, iCon, stepT)
% 计算通道目标函数和（带惩罚）
% Yuan 20230302

[numRes, ~] = size(dataRes);
[numCha, ~] = size(dataCha);
PH = zeros(numRes, 1);          % 水电出力
PC = zeros(numCha, 1);          % 通道出力

% 计算下泄流量
q = QT;                         % 不同矩阵
for idd = 1 : numRes
    ZV = dataRes.ZV{idd, 1};
    qTem = (interpol(ZV(:, 1), ZV(:, 2), ZProT(idd, 1)) - interpol(ZV(:, 1), ZV(:, 2), ZProT(idd, 2))) * 10^8 / stepT / 3600;
    
    if idd == 1
        q(idd) = qTem + q(idd);
    else
        q(idd) = qTem + q(idd) + q(idd - 1); 
    end

    % 流量范围硬性约束
    ZD = dataRes.ZD{idd, 1};
    if q(idd) < 0 || q(idd) > interpol(ZD(:, 1), ZD(:, 2), (ZProT(idd, 1) + ZProT(idd, 2)) / 2)
        goal = NaN;
        return
    end
end

% 计算水库目标函数
for idd = 1 : numRes
    zq = dataRes.zq{idd, 1};

    % 尾水位
    [~, temp] = size(zq);
    if temp > 2
        z = interp2(zq(1, 2 : end), zq(2 : end, 1), zq(2 : end, 2 : end), (ZProT(idd + 1, 1) + ZProT(idd + 1, 2)) / 2, min(q(idd), zq(end, 1)));
    else
        z = interpol(zq(:, 1), zq(:, 2), q(idd));
    end

    HN = dataRes.HN{idd, 1};
    H = (ZProT(idd, 1) + ZProT(idd, 2)) / 2 - z - dataRes.HLos(idd);
    PH(idd) = min([dataRes.PMax(idd), interpol(HN(:, 1), HN(:, 2), H), dataRes.K(idd) * q(idd) * H / 10^3]);
end

% 计算通道目标函数
for icc = 1 : numCha
    PHPa = dataCha.PHPa{icc, 1};

    % 计算弃电后出力
    sumPH = sum(PH(dataCha.idResOri(icc) : dataCha.idResFin(icc)));
    sumPV = sum(PVForT(dataCha.idWPVOri(icc) : dataCha.idWPVFin(icc)));
    sumPV = sumPV * (1 - interpol(PHPa(:, 1), PHPa(:, 2), sumPH));

    PC(icc) = min(dataCha.PMax(icc), sumPH + sumPV);
end

% 计算目标函数
goal = sum(PC) * stepT / 10^5;

% 考虑约束条件（惩罚）
temp = max(dataRes.PMin - PH, 0);   % 最小出力约束
goal = goal - sum(temp) * 40 * stepT / 10^5 - length(temp(temp > 0)) * 10;
temp = max(dataRes.PFir - PH, 0);   % 保证出力约束
goal = goal - sum(temp) * 5 * stepT / 10^5;

for idd = 1 : numRes
    qMin = dataRes.qMin{idd, 1};
    qMax = dataRes.qMax{idd, 1};

    if ~isempty(qMin) && q(idd) < qMin(iCon)
        goal = goal - (qMin(iCon) - q(idd)) * 40 * stepT / 10^5 - 10;
    end
    if ~isempty(qMax) && q(idd) > qMax(iCon)
        goal = goal - (q(idd) - qMax(iCon)) * 40 * stepT / 10^5 - 20;
    end
end

end


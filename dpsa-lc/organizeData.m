function [dataRes, dataWPV, dataPum, dataCha, Q, PVFor, ZMat, ZPro] = organizeData(dataRes, dataWPV, dataPum, dataCha, numApp, numPoi)
% 整理数据
% Yuan 20230512

[numRes, ~] = size(dataRes);
[numWPV, ~] = size(dataWPV);
[numCha, ~] = size(dataCha);
[numPum, ~] = size(dataPum);
[numYea, ninYea, ~, T] = getStep(dataRes);

% 计算入流与区间入流
Q = zeros(numRes, T);
for id = 1 : numRes
    temp = dataRes.Q{id, 1}{:, 2 : ninYea + 1}';
    temp = temp(:)';
    Q(id, :) = temp;
end

% 计算光伏强迫出力过程
PVFor = zeros(numWPV, T);
for ip = 1 : numWPV
    PVFor(ip, :) = dataWPV.PVFor{ip, 1};
end

% 初始化离散矩阵
numPoi = numPoi * 4 + 1;
ZMat = cell(numRes, 1);
for id = 1 : numRes
    if dataRes.nedOpe(id) == 1
        ZNor = dataRes.ZNor(id);
        ZDea = dataRes.ZDea(id);
        ZOri = dataRes.ZOri(id);
        ZFin = dataRes.ZFin(id);
        ZMin = dataRes.ZMin{id, 1};
        ZMax = dataRes.ZMax{id, 1};

        stepZ = (ZNor - ZDea) / (numPoi - 1);
        ZTemp = repmat((ZNor : -stepZ : ZDea)', 1, ninYea);
        
        if ~isempty(ZMin)
            for j = 1 : ninYea
                for i = numPoi : -1 : 1
                    if ZTemp(i, j) < ZMin(j)
                        ZTemp(i, j) = -1;
                    elseif ZTemp(i, j) > ZMin(j)
                        ZTemp(i + 1, j) = ZMin(j);  % 水位下限 >= 死水位
                        break
                    else
                        break
                    end
                end
            end
        end
        if ~isempty(ZMax)
            for j = 1 : ninYea
                for i = 1 : numPoi
                    if ZTemp(i, j) > ZMax(j)
                        ZTemp(i, j) = -1;
                    elseif ZTemp(i, j) < ZMax(j)
                        ZTemp(i - 1, j) = ZMax(j);  % 水位上限 <= 正常蓄水位
                        break
                    else
                        break
                    end
                end
            end
        end
        
        ZMat{id, 1} = [ones(numPoi, 1) * -1, repmat(ZTemp, 1, numYea)];
        ZMat{id, 1}(1, 1) = ZOri;
        ZMat{id, 1}(1, end) = ZFin;
        ZMat{id, 1}(2 : end, end) = -1;
    end
end

% 初始化水位过程矩阵
ZPro = zeros(numRes, T + 1);
for id = 1 : numRes
    ZPro(id, :) = dataRes.ZOri(id);
end

% 初始化水库群运行信息（水库水位、下泄流量、弃水流量、净水头、水电出力）
% 默认初末水位相同
InfoRes = cell(numRes, 5);
for id = 1 : numRes
    InfoRes{id, 1} = zeros(numApp + 1, T + 1);
    InfoRes{id, 1}(1, :) = ZPro(id, :);
    
    for j = 2 : 5
        InfoRes{id, j} = zeros(numApp, T);
    end
end
dataRes.Z = InfoRes(:, 1);
dataRes.q = InfoRes(:, 2);
dataRes.qa = InfoRes(:, 3);
dataRes.H = InfoRes(:, 4);
dataRes.P = InfoRes(:, 5);

% 初始化光伏运行信息（光伏出力、光伏弃电）
InfoWPV = cell(numWPV, 2);
for ip = 1 : numWPV
    for j = 1 : 2
        InfoWPV{ip, j} = zeros(numApp, T);
    end
end
dataWPV.P = InfoWPV(:, 1);
dataWPV.Pa = InfoWPV(:, 2);

% 初始化抽蓄运行信息（充电出力、损失出力）
InfoPum = cell(numPum, 2);
for ip = 1 : numPum
    for j = 1 : 2
        InfoPum{ip, j} = zeros(numApp, T);
    end
end
dataPum.P = InfoPum(:, 1);
dataPum.Pa = InfoPum(:, 2);

% 初始化传输通道运行信息（通道出力）
InfoCha = cell(numCha, 1);
for ic = 1 : numCha
    InfoCha{ic, 1} = zeros(numApp, T);
end
dataCha.P = InfoCha(:, 1);

end
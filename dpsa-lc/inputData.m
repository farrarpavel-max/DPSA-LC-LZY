function [dataRes, dataWPV, dataPum, dataCha] = inputData(fileName)
% 按照一定格式导入excel数据
% Yuan 20230224

sheetNames = ["InfoRes", "ConTim", "ZV", "zq", "HN", "ZD", "Q", "InfoWPV", "PVFor", "InfoPum", "InfoCha", "PHPa"];
table = cell(1, length(sheetNames));
for j = 1 : length(sheetNames)
    table{j} = readtable(fileName, "Sheet", sheetNames(j), "VariableNamingRule", "preserve");
end

% 1.水库群基本信息
dataInfoRes = table{1};
[numRes, ~] = size(dataInfoRes);

% 2.时间序列约束条件
% strfind找位置，contains返回逻辑
dataTime = table{2};
[~, m] = size(dataTime); 
ZMin = cell(numRes, 1);
ZMax = cell(numRes, 1);
qMin = cell(numRes, 1);
qMax = cell(numRes, 1);

id = 0;
for j = 1 : m
    switch dataTime.Properties.VariableNames{j}(1 : 4)
        case 'ZMin'
            ZMin{id, 1} = dataTime.(j);
        case 'ZMax'
            ZMax{id, 1} = dataTime.(j);
        case 'qMin'
            qMin{id, 1} = dataTime.(j);
        case 'qMax'
            qMax{id, 1} = dataTime.(j);
        otherwise
            id = dataTime{1, j};
    end
end
dataInfoRes.ZMin = ZMin;
dataInfoRes.ZMax = ZMax;
dataInfoRes.qMin = qMin;
dataInfoRes.qMax = qMax;

% 3.库容曲线
dataZV = table{3};
[~, m] = size(dataZV);
ZV = cell(numRes, 1);

id = 1;
temp = [];
for j = 1 : m
    if isnan(dataZV{1, j})
        ZV{id, 1} = temp(all(~isnan(temp), 2), :); % 删去含有NaN的行
        id = id + 1;
        temp = [];
    else
        temp = [temp, dataZV.(j)]; %#ok<AGROW> 
    end
end
ZV{id, 1} = temp(all(~isnan(temp), 2), :);
dataInfoRes.ZV = ZV;

% 4.尾水位流量曲线
datazq = table{4};
[~, m] = size(datazq);
zq = cell(numRes, 1);

id = 1;
temp = [];
for j = 1 : m
    if isnan(datazq{2, j})
        zq{id, 1} = temp(all(~isnan(temp), 2), :); % 删去含有NaN的行
        id = id + 1;
        temp = [];
    else
        temp = [temp, datazq.(j)]; %#ok<AGROW> 
    end
end
zq{id, 1} = temp(all(~isnan(temp), 2), :);
dataInfoRes.zq = zq;

% 5.预想出力曲线
dataHN = table{5};
[~, m] = size(dataHN);
HN = cell(numRes, 1);

id = 1;
temp = [];
for j = 1 : m
    if isnan(dataHN{1, j})
        HN{id, 1} = temp(all(~isnan(temp), 2), :); % 删去含有NaN的行
        id = id + 1;
        temp = [];
    else
        temp = [temp, dataHN.(j)]; %#ok<AGROW> 
    end
end
HN{id, 1} = temp(all(~isnan(temp), 2), :);
dataInfoRes.HN = HN;

% 6.下泄能力曲线
dataZD = table{6};
[~, m] = size(dataZD);
ZD = cell(numRes, 1);

id = 1;
temp = [];
for j = 1 : m
    if isnan(dataZD{1, j})
        ZD{id, 1} = temp(all(~isnan(temp), 2), :); % 删去含有NaN的行
        id = id + 1;
        temp = [];
    else
        temp = [temp, dataZD.(j)]; %#ok<AGROW> 
    end
end
ZD{id, 1} = temp(all(~isnan(temp), 2), :);
dataInfoRes.ZD = ZD;

% 7.径流
dataQ = table{7};
[n, ~] = size(dataQ);
Q = cell(numRes, 1);
numCon = (n - (numRes - 1) * 6) / numRes;

for i = 1 : numRes
    Q{i, 1} = dataQ((i - 1) * (6 + numCon) + 1 : (i - 1) * (6 + numCon) + numCon, :);
end
dataInfoRes.Q = Q;

% 8.风光信息
dataInfoWPV = table{8};
[numWPV, ~] = size(dataInfoWPV);

% 9.风光出力
dataPVFor = table{9};
PVFor = cell(numWPV, 1);

for i = 1 : numWPV
    PVFor{i, 1} = dataPVFor.(i)';
end
dataInfoWPV.PVFor = PVFor;

% 10.抽蓄信息
dataInfoPum = table{10};

% 11.传输通道
dataInfoCha = table{11};
[numCha, ~] = size(dataInfoCha);

% 12.弃电曲线
dataPHPa = table{12};
[~, m] = size(dataPHPa);
PHPa = cell(numCha, 1);

id = 1;
temp = [];
for j = 1 : m
    if isnan(dataPHPa{1, j})
        PHPa{id, 1} = temp(all(~isnan(temp), 2), :); % 删去含有NaN的行
        id = id + 1;
        temp = [];
    else
        temp = [temp, dataPHPa.(j)]; %#ok<AGROW> 
    end
end
PHPa{id, 1} = temp(all(~isnan(temp), 2), :);
dataInfoCha.PHPa = PHPa;

% end
dataRes = dataInfoRes;
dataWPV = dataInfoWPV;
dataPum = dataInfoPum;
dataCha = dataInfoCha;

end
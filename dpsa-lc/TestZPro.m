clear, clc, close all

%% 准备数据 ===============================================================
fileName = "../Data/DataWD - Check.xlsx";
[dataRes, dataWPV, dataPum, dataCha] = inputData(fileName);

numApp = 1;
numPoi = 5;
numRes = size(dataRes, 1);
[dataRes, dataWPV, dataPum, dataCha, Q, PVFor, ~, ~] = organizeData(dataRes, dataWPV, dataPum, dataCha, numApp, numPoi);
result = zeros(numApp, numRes, 2);

% 水位过程
load('ZPro.mat');
% ZPro = xlsread("../Result/RessopWD - Check.xlsx", '月初库容', 'C2:C494');
for id = 1 : numRes
    dataRes.Z{id, 1}(end, :) = ZPro(id, :);
end

%% 计算结果 ===============================================================
[result, dataRes, dataWPV, dataPum, dataCha] = getResult(result, dataRes, dataWPV, dataPum, dataCha, Q, PVFor, numApp);

%% 导出结果 ===============================================================
saveName = "Result.xlsx";
isRight = outputData(dataRes, dataWPV, dataPum, dataCha, saveName, 'timeOri', 2010);

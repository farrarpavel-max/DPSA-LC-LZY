clear, clc, close all

%% 导入数据 ===============================================================
% readtable()、readmatrix()、readcell()，R2019a版本开始不推荐使用xlsread()
fileName = "Data/DataWS.xlsx";
[dataRes, dataWPV, dataPum, dataCha] = inputData(fileName);

%% 循环寻优 ===============================================================
% DPSA-DDDP
numApp = 6;                 % DPSA 逐次逼近次数
numDis = 15;                % DDDP 离散微分次数
numPoi = 5;                 % 离散点数，3 以上的奇数
stpPoi = [2 2 2 1 2];       % 初始离散点距，水位间距, m
[result, dataRes, dataWPV, dataPum, dataCha] = DPSA_DDDP(dataRes, dataWPV, dataPum, dataCha, numApp, numDis, numPoi, stpPoi);

%% 导出数据 ===============================================================
% writetable()、writematrix()、writecell() 
saveName = "Result/ResultWS.xlsx";
isRight = outputData(dataRes, dataWPV, dataPum, dataCha, saveName);
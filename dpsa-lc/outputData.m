function isRight = outputData(dataRes, dataWPV, dataPum, dataCha, saveName, varargin)
% 按照一定格式导出数据到 excel 文件
% Yuan 20230424

% 参数解析
inPar = inputParser;
addParameter(inPar, 'timeOri', 1980);
addParameter(inPar, 'times', 1 : 12);
addParameter(inPar, 'nameTime', [{'Year'}, {'Month'}]);
addParameter(inPar, 'p', 0.95);
addParameter(inPar, 'timesFlo', 6 : 11);
parse(inPar, varargin{:});

timeOri = inPar.Results.timeOri;
times = inPar.Results.times;
nameTime = inPar.Results.nameTime;
p = inPar.Results.p;
timesFlo = inPar.Results.timesFlo;

% 数量与名称
[numRes, ~] = size(dataRes);
[numWPV, ~] = size(dataWPV);
[numCha, ~] = size(dataCha);
[numYea, ninYea, stepT, T] = getStep(dataRes);
nameRes = dataRes.name;
nameWPV = dataWPV.name;
nameCha = dataCha.name;

% 日期
time = zeros(T, 2);
for i = 1 : T
    time(i, 1) = timeOri + floor((i - 1 + times(1) - 1) / ninYea);
    time(i, 2) = times(mod(i - 1, ninYea) + 1);
end

mome = time;
mome(T + 1, 1) = timeOri + floor((T + times(1) - 1) / ninYea);
mome(T + 1, 2) = times(mod(T, ninYea) + 1);

% 时初水位
Z = zeros(T + 1, numRes);
for id = 1 : numRes
    Z(:, id) = dataRes.Z{id, 1}(end, :)';
end

tableZ = array2table([mome, Z]);
tableZ.Properties.VariableNames = [nameTime, nameRes'];

% 出库流量
q = zeros(T, numRes);
for id = 1 : numRes
    q(:, id) = dataRes.q{id, 1}(end, :)';
end

tableq = array2table([time, q]);
tableq.Properties.VariableNames = [nameTime, nameRes'];

% 弃水流量
qa = zeros(T, numRes);
for id = 1 : numRes
    qa(:, id) = dataRes.qa{id, 1}(end, :)';
end

tableqa = array2table([time, qa]);
tableqa.Properties.VariableNames = [nameTime, nameRes'];

% 水电水头
H = zeros(T, numRes);
for id = 1 : numRes
    H(:, id) = dataRes.H{id, 1}(end, :)';
end

tableH = array2table([time, H]);
tableH.Properties.VariableNames = [nameTime, nameRes'];

% 电站出力
P = zeros(T, numRes + numWPV);
for id = 1 : numRes
    P(:, id) = dataRes.P{id, 1}(end, :)';
end
for ip = 1 : numWPV
    P(:, ip + numRes) = dataWPV.P{ip, 1}(end, :)';
end

tableP = array2table([time, P]);
tableP.Properties.VariableNames = [nameTime, nameRes', nameWPV'];

% 逐年电量（水电上网、光伏发电、光伏弃电、抽蓄充电、抽蓄折损、光伏上网、通道发电、通道损失、通道上网）
nameEoa = cell(1, 9 * numCha + 3);
for ic = 1 : numCha
    nameEoa{9 * (ic - 1) + 1} = [nameCha{ic, 1}, '水电上网'];
    nameEoa{9 * (ic - 1) + 2} = [nameCha{ic, 1}, '风光发电'];
    nameEoa{9 * (ic - 1) + 3} = [nameCha{ic, 1}, '风光弃电'];
    nameEoa{9 * (ic - 1) + 4} = [nameCha{ic, 1}, '抽蓄充电'];
    nameEoa{9 * (ic - 1) + 5} = [nameCha{ic, 1}, '抽蓄折损'];
    nameEoa{9 * (ic - 1) + 6} = [nameCha{ic, 1}, '其他上网'];
    nameEoa{9 * (ic - 1) + 7} = [nameCha{ic, 1}, '发电'];
    nameEoa{9 * (ic - 1) + 8} = [nameCha{ic, 1}, '损失'];
    nameEoa{9 * (ic - 1) + 9} = [nameCha{ic, 1}, '上网'];
end
nameEoa{end - 2} = '总发电';
nameEoa{end - 1} = '总损失';
nameEoa{end - 0} = '总上网';

E = zeros(numYea, 9 * numCha + 3);
for ic = 1 : numCha
    rR = dataCha.idResOri(ic) : dataCha.idResFin(ic);
    rW = dataCha.idWPVOri(ic) : dataCha.idWPVFin(ic);
    rP = dataCha.idPumOri(ic) : dataCha.idPumFin(ic);
    bc = 9 * (ic - 1);

    for iy = 1 : numYea
        it = ninYea * (iy - 1) + 1 : ninYea * iy;
        
        for id = rR
            E(iy, bc + 1) = E(iy, bc + 1) + sum(dataRes.P{id, 1}(end, it));
        end
        for iw = rW
            E(iy, bc + 2) = E(iy, bc + 2) + sum(dataWPV.PVFor{iw, 1}(end, it));
            E(iy, bc + 6) = E(iy, bc + 6) + sum(dataWPV.P{iw, 1}(end, it));
            E(iy, bc + 8) = E(iy, bc + 8) + sum(dataWPV.Pa{iw, 1}(end, it));
        end
        for ip = rP
            E(iy, bc + 4) = E(iy, bc + 4) + sum(dataPum.P{ip, 1}(end, it));
            E(iy, bc + 5) = E(iy, bc + 5) + sum(dataPum.Pa{ip, 1}(end, it));
        end
    end

    E(:, bc + 3) = E(:, bc + 8) - E(:, bc + 5);
    E(:, bc + 7) = E(:, bc + 1) + E(:, bc + 2);
    E(:, bc + 9) = E(:, bc + 1) + E(:, bc + 6);
    E(:, end - 2) = E(:, end - 2) + E(:, bc + 7);
    E(:, end - 1) = E(:, end - 1) + E(:, bc + 8);
    E(:, end - 0) = E(:, end - 0) + E(:, bc + 9);
end
E = E * stepT / 10^5;

tableE = array2table([(timeOri : timeOri + numYea - 1)', E]);
tableE.Properties.VariableNames = [{'Year'}, nameEoa];

% 出力统计（保证出力、汛期发电量、枯期发电量）
St = zeros(3, numRes + numWPV);
PM = sort(P, 1, "descend");
ps = zeros(T, 1);
for i = 1 : T
    ps(i, 1) = i / (T + 1); 
end

for id = 1 : numRes + numWPV
    % 保证出力
    St(1, id) = interpol(ps, PM(:, id), p);
end

for i = 1 : T
    % 汛期发电量、枯期发电量
    if ismember(tableP{i, 2}, timesFlo)
        row = 2;
    else
        row = 3;
    end

    for id = 1 : numRes + numWPV
        St(row, id) = St(row, id) + tableP{i, id + 2};
    end
end
St(2 : 3, :) = St(2 : 3, :) * stepT / 10^5 / numYea;

tableS = array2table(St);
tableS.Properties.RowNames = ["保证出力"; "汛期年均上网电量"; "枯期年均上网电量"];
tableS.Properties.VariableNames = [nameRes', nameWPV'];

% 写入excel
writetable(tableZ, saveName, "Sheet", "月初水位", "AutoFitWidth", false);
writetable(tableq, saveName, "Sheet", "出库流量", "AutoFitWidth", false);
writetable(tableqa,saveName, "Sheet", "弃水流量", "AutoFitWidth", false);
writetable(tableH, saveName, "Sheet", "电站水头", "AutoFitWidth", false);
writetable(tableP, saveName, "Sheet", "电站出力", "AutoFitWidth", false);
writetable(tableE, saveName, "Sheet", "逐年电量", "AutoFitWidth", false);
writetable(tableS, saveName, "Sheet", "出力统计", "WriteRowNames", true, "AutoFitWidth", false);

% 是否正确运行
isRight = 0;

end
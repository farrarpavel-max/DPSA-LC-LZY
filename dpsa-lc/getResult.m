function [result, dataRes, dataWPV, dataPum, dataCha] = getResult(result, dataRes, dataWPV, dataPum, dataCha, Q, PVFor, numApp)
% 整理结果
% Yuan 20230303

[numRes, ~] = size(dataRes);
[numWPV, ~] = size(dataWPV);
[numPum, ~] = size(dataPum);
[numCha, ~] = size(dataCha);
[numYea, ~, stepT, T] = getStep(dataRes);

Z = zeros(numRes, T + 1);       % 水位过程
q = zeros(numRes, T);           % 下泄流量
qa = zeros(numRes, T);          % 弃水流量
H = zeros(numRes, T);           % 净水头
PH = zeros(numRes, T);          % 水电出力（水电上网）
PV = zeros(numWPV, T);          % 光伏出力（光伏上网+抽蓄上网）
Pa = zeros(numWPV, T);          % 光伏弃电（直接弃电+抽蓄折损）
PP = zeros(numPum, T);          % 抽蓄充电
Pd = zeros(numPum, T);          % 抽蓄折损
PC = zeros(numCha, T);          % 通道出力
PaCoe = zeros(numWPV, 1);       % 弃电比例

for ia = 1 : numApp
    % 水位过程与下泄流量
    for id = 1 : numRes
        Z(id, :) = dataRes.Z{id, 1}(ia + 1, :);

        ZV = dataRes.ZV{id, 1};
        for j = 1 : T
            qTem = (interpol(ZV(:, 1), ZV(:, 2), Z(id, j)) - interpol(ZV(:, 1), ZV(:, 2), Z(id, j + 1))) * 10^8 / stepT / 3600;

            if id == 1
                q(id, j) = qTem + Q(id, j);
            else
                q(id, j) = qTem + Q(id, j) + q(id - 1, j); 
            end
        end
    end
    
    % 水电出力
    for id = 1 : numRes
        zq = dataRes.zq{id, 1};
        HN = dataRes.HN{id, 1};
        [~, temp] = size(zq);

        for j = 1 : T
            % 尾水位
            if temp > 2
                z = interp2(zq(1, 2 : end), zq(2 : end, 1), zq(2 : end, 2 : end), (Z(id + 1, j) + Z(id + 1, j + 1)) / 2, min(q(id, j), zq(end, 1)));
            else
                z = interpol(zq(:, 1), zq(:, 2), q(id, j));
            end

            H(id, j) = (Z(id, j) + Z(id, j + 1)) / 2 - z - dataRes.HLos(id);
            PH(id, j) = dataRes.K(id) * q(id, j) * H(id, j) / 10^3;
            PLim = min(dataRes.PMax(id), interpol(HN(:, 1), HN(:, 2), H(id, j)));

            if PH(id, j) > PLim
                PH(id, j) = PLim;
                qa(id, j) = q(id, j) - PH(id, j) * 10^3 / dataRes.K(id) / H(id, j);
            else
                qa(id, j) = 0;
            end
        end
    end

    % 通道与光伏、抽蓄出力
    for ic = 1 : numCha
        PHPa = dataCha.PHPa{ic, 1};
        rW = dataCha.idWPVOri(ic) : dataCha.idWPVFin(ic);
        rP = dataCha.idPumOri(ic) : dataCha.idPumFin(ic);
        Co = dataPum.CoCoe(rP);
        St = dataPum.StCoe(rP);
        DT = St .* (1 - Co);
        Da = DT / sum(DT);

        for j = 1 : T
            sumPH = sum(PH(dataCha.idResOri(ic) : dataCha.idResFin(ic), j));
            sumPV = sum(PVFor(rW, j));
            PaCoe(rW, 1) = PVFor(rW, j) / sumPV;
            PaCoe(isnan(PaCoe)) = 0;
            sumPa = sumPV * interpol(PHPa(:, 1), PHPa(:, 2), sumPH);
            sumPV = sumPV - sumPa;
            PC(ic, j) = sumPH + sumPV;

            % 通道容量限制
            if PC(ic, j) > dataCha.PMax(ic)
                sumPa = sumPa + (PC(ic, j) - dataCha.PMax(ic));
                PC(ic, j) = dataCha.PMax(ic);
            end

            for ip = rW
                Pa(ip, j) = sumPa * PaCoe(ip);
                PV(ip, j) = PVFor(ip, j) - Pa(ip, j);
            end

            % 抽蓄损失
            sumPd = sumPa / interpol(PHPa(:, 1), PHPa(:, 2), sumPH) * interpol(PHPa(:, 1), PHPa(:, 3), sumPH);
            sumPd(isnan(sumPd)) = 0;
            for i = 1 : length(rP)
                ip = rP(i);
                Pd(ip, j) = sumPd * Da(i);
                PP(ip, j) = Pd(ip, j) / (1 - Co(i));
            end
        end
    end
    
    % 返回结果
    for id = 1 : numRes
        dataRes.q{id, 1}(ia, :) = q(id, :);
        dataRes.qa{id, 1}(ia, :) = qa(id, :);
        dataRes.H{id, 1}(ia, :) = H(id, :);
        dataRes.P{id, 1}(ia, :) = PH(id, :);
    end
    for ip = 1 : numWPV
        dataWPV.P{ip, 1}(ia, :) = PV(ip, :);
        dataWPV.Pa{ip, 1}(ia, :) = Pa(ip, :);
    end
    for ip = 1 : numPum
        dataPum.P{ip, 1}(ia, :) = PP(ip, :);
        dataPum.Pa{ip, 1}(ia, :) = Pd(ip, :);
    end
    for ic = 1 : numCha
        dataCha.P{ic, 1}(ia, :) = PC(ic, :);
    end

    % 计算电量
    result(ia, 1, 2) = sum(PC(:)) * stepT / 10^5 / numYea;
end

end


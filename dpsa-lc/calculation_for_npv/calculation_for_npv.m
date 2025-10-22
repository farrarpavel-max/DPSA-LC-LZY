%% 计算NPV的主函数
function calculation_for_npv()
    % 获取当前脚本所在的目录 (dpsa-lc/calculation_for_npv)
    script_dir = fileparts(mfilename('fullpath'));
    % 获取项目根目录 (dpsa-lc)
    project_root = fileparts(script_dir);

    % 构建文件路径
    data_file = fullfile(project_root, 'Data', 'DataWS.xlsx');
    result_file = fullfile(project_root, 'Result', 'ResultWS.xlsx');
    output_file = fullfile(project_root, 'npv_result.xlsx');

    if ~exist(data_file, 'file')
        fprintf('数据文件不存在: %s\n', data_file);
    elseif ~exist(result_file, 'file')
        fprintf('结果文件不存在: %s\n', result_file);
    else
        fprintf('请输入装机容量参数（单位：MW）\n');
        wind_cap = get_valid_capacity('请输入风电装机容量（单位：MW）: ');
        solar_cap = get_valid_capacity('请输入光伏装机容量（单位：MW）: ');

        npv_value = calculate_single_npv(data_file, result_file, wind_cap, solar_cap);
        
        % 检查npv_value的有效性
        if ~isempty(npv_value)
            fprintf('计算完成，NPV值为: %.6f 亿元\n', npv_value);
        else
            fprintf('计算失败，未能获得有效的NPV值\n');
        end
    end
end

%% 获取有效的装机容量输入
function value = get_valid_capacity(prompt)
    while true
        input_str = input(prompt, 's');
        value = str2double(input_str);
        if isnan(value)
            fprintf('输入无效，请输入数字（单位：MW）！\n');
        elseif value <= 0
            fprintf('装机容量必须为正数（单位：MW），请重新输入！\n');
        else
            break;
        end
    end
end

%% 计算单个NPV值
function total_npv = calculate_single_npv(data_path, result_path, wind_capacity, solar_capacity)
    try
        fprintf('风电装机容量: %.2f MW\n', wind_capacity);
        fprintf('光伏装机容量: %.2f MW\n', solar_capacity);

        % 读取数据文件
        fprintf('\n读取数据文件: %s\n', data_path);
        [~, ~, raw_data] = xlsread(data_path, 'PVFor');
        % 找到P1和P2列的索引
        headers = raw_data(1,:);
        p1_idx = find(strcmp(headers, 'P1'));
        p2_idx = find(strcmp(headers, 'P2'));
        % 提取数据
        data_values = raw_data(2:end,:);
        month_wcl = cell2mat(data_values(:,p1_idx));
        month_scl = cell2mat(data_values(:,p2_idx));

        % 读取结果文件
        fprintf('读取结果文件: %s\n', result_path);
        [~, ~, raw_result] = xlsread(result_path, '逐年电量');
        % 找到总损失和乌通其他上网列的索引
        headers = raw_result(1,:);
        total_lost_idx = find(strcmp(headers, '总损失'));
        ws_sw_idx = find(strcmp(headers, '乌通其他上网'));
        % 提取数据
        result_values = raw_result(2:end,:);
        year_total_lost = cell2mat(result_values(:,total_lost_idx));
        year_ws_sw = cell2mat(result_values(:,ws_sw_idx));

        % 将月数据转换为年平均数据
        year_wcl = convert_monthly_to_annual_average(month_wcl);
        year_scl = convert_monthly_to_annual_average(month_scl);

        % 计算各项电量数据
        dt = 8755.2;
        year_wsw = zeros(length(year_total_lost), 1);
        year_ssw = zeros(length(year_total_lost), 1);
        year_w_lost = zeros(length(year_total_lost), 1);
        year_s_lost = zeros(length(year_total_lost), 1);

        for i = 1:length(year_total_lost)
            total_output = year_wcl(i) + year_scl(i);
            if total_output == 0
                w_lost = 0.0;
                s_lost = 0.0;
            else
                w_lost = (year_wcl(i) / total_output) * year_total_lost(i);
                s_lost = (year_scl(i) / total_output) * year_total_lost(i);
            end

            year_wsw(i) = (year_wcl(i) * dt / 100000) - w_lost;
            year_ssw(i) = (year_scl(i) * dt / 100000) - s_lost;
            year_w_lost(i) = w_lost;
            year_s_lost(i) = s_lost;
        end

        % 验证计算结果
        total_error = sum(year_wsw + year_ssw - year_ws_sw);
        if abs(total_error) < 0.001
            fprintf('计算正确（风光上网电量总和与总上网电量一致，单位均为万kWh）\n');
        else
            fprintf('计算误差: %.6f 万kWh（风光上网电量总和与总上网电量不匹配）\n', total_error);
        end

        % 打印电量数据详情
        fprintf('\n%s\n', repmat('=', 1, 70));
        fprintf('风光电站电量数据详情（单位：万kWh）\n');
        fprintf('%s\n', repmat('=', 1, 70));
        fprintf('%-6s %-18s %-18s %-18s %-18s\n', '年份', '风电上网电量', '光伏上网电量', '风电损失电量', '光伏损失电量');
        fprintf('%s\n', repmat('-', 1, 90));
        
        for i = 1:length(year_wsw)
            fprintf('%-6d %-18.4f %-18.4f %-18.4f %-18.4f\n', ...
                i, year_wsw(i), year_ssw(i), year_w_lost(i), year_s_lost(i));
        end
        
        fprintf('\n%s\n', repmat('-', 1, 90));
        fprintf('%-6s %-18.4f %-18.4f %-18.4f %-18.4f\n', ...
            '总计', sum(year_wsw), sum(year_ssw), sum(year_w_lost), sum(year_s_lost));
        fprintf('%s\n\n', repmat('=', 1, 70));

        % 计算NPV
        years = length(year_wsw);
        pw = year_wsw + year_w_lost;
        ps = year_ssw + year_s_lost;

        % 设置经济参数
        bw = 0.35 * 10^8;
        bs = 0.35 * 10^8;
        comw = 25.0 / 1000;
        coms = 15.0 / 1000;
        cinw = 4760 * 1000;
        cins = 4480 * 1000;
        dr = 0.05;

        nrw = zeros(years, 1);
        nrs = zeros(years, 1);
        nw = 0.0;
        ns = 0.0;

        for y = 1:years
            cost_wind = comw * pw(y) * 10^8;
            cost_solar = coms * ps(y) * 10^8;
            nrw(y) = bw * (pw(y) - year_w_lost(y)) - cost_wind;
            nrs(y) = bs * (ps(y) - year_s_lost(y)) - cost_solar;
            % 修正贴现率计算，与Python保持一致
            % Python中y从0开始，MATLAB从1开始，所以这里要减1
            nw = nw + 1 / (1 + dr)^((y-1) - 1);
            ns = ns + 1 / (1 + dr)^((y-1) - 1);
        end

        if ~isempty(nrw)
            avg_nrw = mean(nrw);
        else
            avg_nrw = 0;
        end
        
        if ~isempty(nrs)
            avg_nrs = mean(nrs);
        else
            avg_nrs = 0;
        end
        
        total_npv = (nw * avg_nrw + ns * avg_nrs - cinw * wind_capacity - cins * solar_capacity) / 10^8;

        fprintf('净现值(NPV): %.6f 亿元\n', total_npv);
        
    catch e
        fprintf('计算过程中发生错误: %s\n', e.message);
        total_npv = [];
    end
end

%% 将月数据转换为年平均数据
function annual_averages = convert_monthly_to_annual_average(monthly_data)
    if mod(length(monthly_data), 12) ~= 0
        error('月数据长度必须是12的整数倍（需匹配完整年份）');
    end
    
    year_count = length(monthly_data) / 12;
    annual_averages = zeros(year_count, 1);
    
    for i = 1:year_count
        start_idx = (i-1) * 12 + 1;
        end_idx = start_idx + 11;
        % 使用sum而不是mean，与Python代码保持一致
        annual_averages(i) = sum(monthly_data(start_idx:end_idx)) / 12;
    end
end
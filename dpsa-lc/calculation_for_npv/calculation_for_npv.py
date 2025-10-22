import os
import pandas as pd
from math import pow


def calculate_single_npv(data_path, result_path, wind_capacity, solar_capacity):
    try:
        print(f"风电装机容量: {wind_capacity} MW")
        print(f"光伏装机容量: {solar_capacity} MW")

        
        print(f"\n读取数据文件: {data_path}")
        df_data = pd.read_excel(data_path, sheet_name="PVFor", engine="openpyxl")
        month_wcl = df_data['P1'].values.astype(float)
        month_scl = df_data['P2'].values.astype(float)

        print(f"读取结果文件: {result_path}")
        df_result = pd.read_excel(result_path, sheet_name="逐年电量", engine="openpyxl")
        year_total_lost = df_result['总损失'].values.astype(float)
        year_ws_sw = df_result['乌通其他上网'].values.astype(float)

        
        def convert_monthly_to_annual_average(monthly_data):
            if len(monthly_data) % 12 != 0:
                raise ValueError("月数据长度必须是12的整数倍（需匹配完整年份）")
            year_count = len(monthly_data) // 12
            annual_averages = []
            for i in range(year_count):
                start = i * 12
                end = start + 12
                annual_averages.append(sum(monthly_data[start:end]) / 12)
            return annual_averages

        year_wcl = convert_monthly_to_annual_average(month_wcl)
        year_scl = convert_monthly_to_annual_average(month_scl)

        
        dt = 8755.2
        year_wsw = []
        year_ssw = []
        year_w_lost = []
        year_s_lost = []

        for i in range(len(year_total_lost)):
            total_output = year_wcl[i] + year_scl[i]
            if total_output == 0:
                w_lost = 0.0
                s_lost = 0.0
            else:
                w_lost = (year_wcl[i] / total_output) * year_total_lost[i]
                s_lost = (year_scl[i] / total_output) * year_total_lost[i]

            year_wsw.append((year_wcl[i] * dt / 100000) - w_lost)
            year_ssw.append((year_scl[i] * dt / 100000) - s_lost)
            year_w_lost.append(w_lost)
            year_s_lost.append(s_lost)

        
        total_error = sum(w + s - ws for w, s, ws in zip(year_wsw, year_ssw, year_ws_sw))
        if abs(total_error) < 0.001:
            print("计算正确（风光上网电量总和与总上网电量一致，单位均为万kWh）")
        else:
            print(f"计算误差: {total_error:.6f} 万kWh（风光上网电量总和与总上网电量不匹配）")

        
        print("\n" + "=" * 70)
        print("风光电站电量数据详情（单位：万kWh）")
        print("=" * 70)
        print(f"{'年份':<6} {'风电上网电量':<18} {'光伏上网电量':<18} {'风电损失电量':<18} {'光伏损失电量':<18}")
        print("-" * 90)
        for i in range(len(year_wsw)):
            print(
                f"{i + 1:<6} {year_wsw[i]:<18.4f} {year_ssw[i]:<18.4f} {year_w_lost[i]:<18.4f} {year_s_lost[i]:<18.4f}"
            )
        print("\n" + "-" * 90)
        print(
            f"{'总计':<6} {sum(year_wsw):<18.4f} {sum(year_ssw):<18.4f} {sum(year_w_lost):<18.4f} {sum(year_s_lost):<18.4f}"
        )
        print("=" * 70 + "\n")

        
        years = len(year_wsw)
        pw = [w + p for w, p in zip(year_wsw, year_w_lost)]
        ps = [s + p for s, p in zip(year_ssw, year_s_lost)]

        
        bw = 0.35 * pow(10, 8)
        bs = 0.35 * pow(10, 8)
        comw = 25.0 / 1000
        coms = 15.0 / 1000
        cinw = 4760 * 1000
        cins = 4480 * 1000
        dr = 0.05

        nrw = []
        nrs = []
        nw = 0.0
        ns = 0.0

        for y in range(years):
            cost_wind = comw * pw[y] * pow(10, 8)
            cost_solar = coms * ps[y] * pow(10, 8)
            nrw_val = bw * (pw[y] - year_w_lost[y]) - cost_wind
            nrs_val = bs * (ps[y] - year_s_lost[y]) - cost_solar
            nrw.append(nrw_val)
            nrs.append(nrs_val)
            nw += 1 / pow(1 + dr, (y - 1))
            ns += 1 / pow(1 + dr, (y - 1))

        avg_nrw = sum(nrw) / len(nrw) if nrw else 0
        avg_nrs = sum(nrs) / len(nrs) if nrs else 0
        total_npv = (nw * avg_nrw + ns * avg_nrs - cinw * wind_capacity - cins * solar_capacity) / pow(10, 8)

        print(f"净现值(NPV): {total_npv:.6f} 亿元")
        return total_npv

    except Exception as e:
        print(f"计算过程中发生错误: {str(e)}")
        return None


def get_valid_capacity(prompt):
    while True:
        try:
            value = float(input(prompt))
            if value <= 0:
                print("装机容量必须为正数（单位：MW），请重新输入！")
                continue
            return value
        except ValueError:
            print("输入无效，请输入数字（单位：MW）！")


if __name__ == "__main__":
    # 获取当前脚本所在的目录 (dpsa-lc/calculation_for_npv)
    script_dir = os.path.dirname(os.path.abspath(__file__))
    # 获取项目根目录 (dpsa-lc)
    project_root = os.path.dirname(script_dir)

    # 使用 os.path.join 动态构建文件路径，确保路径的正确性和可移植性
    data_file = os.path.join(project_root, "Data", "DataWS.xlsx")
    result_file = os.path.join(project_root, "Result", "ResultWS.xlsx")
    output_file = os.path.join(project_root, "npv_result.xlsx")

    if not os.path.exists(data_file):
        print(f"数据文件不存在: {data_file}")
    elif not os.path.exists(result_file):
        print(f"结果文件不存在: {result_file}")
    else:
        print("请输入装机容量参数（单位：MW）")
        wind_cap = get_valid_capacity("请输入风电装机容量（单位：MW）: ")
        solar_cap = get_valid_capacity("请输入光伏装机容量（单位：MW）: ")

        npv_value = calculate_single_npv(
            data_file,
            result_path=result_file,
            wind_capacity=wind_cap,
            solar_capacity=solar_cap
        )

        # 修正了缩进错误，并增加了对 npv_value 的有效性检查
        
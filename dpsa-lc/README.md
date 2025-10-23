# 水风光蓄互补系统中长期调度模型 DPSA-DDDP

## 分支说明

- **WS**：豪华版（约束条件完整，月、旬、日尺度调度）

## 更新历史

- 2024.12：约束条件补充，包括inputData、organizeData、DPSA-DDDP、getResult、outputData
- 2025.03：弃电比例修正，包括getResult

## Automated capacity optimization workflow

The automated capacity optimization workflow is driven by `run_optimization.m`, which orchestrates the DPSA-DDDP solver (`Main.m` and `DPSA_DDDP.m`) to iterate on installed capacity and dispatch assumptions.

### Prerequisites

- MATLAB R2019a 或更新版本。自动化依赖于 `readtable`、`writetable` 等在 R2019a 之后才推荐的接口。
- 可以读写 Excel 工作簿的权限。开始运行前请关闭 `Data/DataWS.xlsx` 与 `Result/ResultWS.xlsx`，以避免文件被锁定。
- （可选）若需要在运行中查看中间结果，可在 Windows + Excel 环境下观察日志，但不要在 MATLAB 运行时修改工作簿。

### Repository layout and key files

- `run_optimization.m` – 自动化入口脚本，包含一个 `%% USER CONFIGURATION` 区域用于配置场景与求解参数。
- `Main.m` – 单次求解的驱动程序，由自动化脚本调用。
- `Data/DataWS.xlsx` – 输入数据工作簿。自动化会用最新的候选容量和约束写回部分工作表。
- `Result/ResultWS.xlsx` – 每次运行结束都会由 `outputData.m` 重写。经济性分析与报表脚本依赖该固定文件名。
- `logs/` – 运行时创建。保存文本日志 (`*.log`) 与序列化的检查点 (`*.mat`)，用于断点续算。

### Configure the run

1. 准备场景工作簿（如需保留基线，先复制 `Data/DataWS.xlsx`）。确保 `inputData.m` 期望的 12 个工作表均已填充：`InfoRes`、`ConTim`、`ZV`、`zq`、`HN`、`ZD`、`Q`、`InfoWPV`、`PVFor`、`InfoPum`、`InfoCha`、`PHPa`，风光出力需以容量系数形式填写。
2. 打开 `run_optimization.m`，在顶部的配置区块调整参数，例如：

    ```matlab
    config.scenarioWorkbook = fullfile("Data", "DataWS.xlsx");
    config.resultWorkbook   = fullfile("Result", "ResultWS.xlsx");
    config.logFolder        = "logs";
    config.numApp           = 6;  % DPSA 外层迭代次数
    config.numDis           = 15; % 每个水库的 DDDP 微分次数上限
    config.numPoi           = 5;  % 每列离散点数（奇数且 ≥ 3）
    config.stpPoi           = [2 2 2 1 2]; % 初始水位网格间距（米）
    config.evaluationCap    = 120; % （可选）整体评估次数上限
    config.resumeFromLog    = true;
    ```
3. 如需切换场景或调优求解行为：
   - 将 `config.scenarioWorkbook` 指向新的 Excel；
   - 根据库容特征修改 `config.stpPoi` 或 `config.numPoi`；
   - 通过调低 `config.numApp`/`config.numDis` 或 `config.evaluationCap` 缩短试算时间。

保存脚本后，即可按照新的配置运行。

### Running `run_optimization.m`

1. 打开 MATLAB（R2019a+），将当前路径切换到仓库根目录 `dpsa-lc`，或使用 `addpath(genpath('…/dpsa-lc'))`。
2. 直接在命令行执行 `run_optimization` 使用脚本内默认配置；若需覆盖参数，可先构造结构体再调用，例如 `run_optimization(config)`。
3. 运行过程中的进度会打印在命令行，并同时追加到 `logs/optimization-YYYYMMDD-HHMMSS.log`。

### Outputs and persistence

- **日志文件** – 每次运行生成 `logs/optimization-<timestamp>.log`（文本）与同名 `.mat` 检查点。检查点保存最新的 `dataRes`、`dataWPV`、`dataPum`、`dataCha` 结构及迭代状态。
- **Data/DataWS.xlsx** – 会被最新的候选容量和状态更新。建议在版本控制中保留一份干净副本。
- **Result/ResultWS.xlsx** – 由 `outputData.m` 重写。下游经济性评估、报表与 Python 后处理均依赖该文件，请勿改名。
- **命令行摘要** – 运行结束会输出目标值、约束惩罚与耗时，便于快速核对。

### Tuning step sizes and evaluation caps

- `config.stpPoi` 控制 DDDP 初始网格的水位间距；数值越大，收敛越快但越粗糙。在 `DPSA_DDDP.m` 中，当微分次数 ≥ 6 时会自动缩小至 `0.65` 倍。
- `config.numPoi` 必须保持为奇数（≥3），决定每个时段评估的水位点数量。
- `config.numDis` 限制单个水库的微分次数（`numTem`），防止在离散廊道中过度迭代。
- `config.numApp` 设置 DPSA 外层迭代次数。`numApp × numDis × 水库数量` 大致决定了总体评估次数。
- 如需施加硬性的评估次数上限，可设置 `config.evaluationCap`；达到上限时脚本会写出检查点并优雅退出，避免丢失进度。

### Resume-from-log

当 `config.resumeFromLog` 设为 `true` 时（推荐），脚本会在启动前搜索 `logs/` 中与场景路径匹配的最新检查点：

1. 若找到 `.mat` 检查点，则加载其中的 `dataRes`/`dataWPV`/`dataPum`/`dataCha` 与迭代计数，作为新的起点。
2. 已完成的 DPSA 外层迭代与 DDDP 微分会被跳过，仅继续后续未完成的求解。
3. 若需从头开始，请删除对应的检查点文件或将 `config.resumeFromLog` 设为 `false` 再运行。

`.log` 文档与检查点文件同名，可用来核对断点位置。

### Assumptions and caveats

- MATLAB 版本必须 ≥ R2019a，否则无法使用 `"VariableNamingRule","preserve"` 等参数读取 Excel。
- 场景工作簿需保持既定的工作表名称与列标题，避免 `readtable` 读取失败。
- 风光容量因子 (`PVFor`) 不应包含空白或 `NaN`。若数据缺失，请补零或插值；自动化会在日志中警告并按零处理，可能导致发电量被低估。
- 手工脚本 `Main.m`、`OperateRule.m`、`AnalogComputation.m` 会修改同一份 Excel。与自动化流程并行运行会相互覆盖，请使用副本或分支工作簿。

### Troubleshooting

- **调度长时间无响应（dispatch waits）** – 检查最新日志是否重复同一列微分。可尝试增大 `config.stpPoi`、降低 `config.numPoi` 或 `config.numDis`，以减轻每轮计算量。若约束过紧导致不可行，请核对 `ConTim` 中的最小/最大流量限制。
- **Excel 文件被占用** – MATLAB 写入时需要独占访问。请关闭相关工作簿，停用 OneDrive/同步工具的实时锁定，或将 `config.scenarioWorkbook` 指向新的副本后再运行。
- **恢复到错误的场景** – 在启动新场景之前清理 `logs/*.mat`，或将旧检查点移至归档目录，避免自动加载到历史状态。

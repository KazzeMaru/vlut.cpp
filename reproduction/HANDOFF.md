# Vec-LUT 系统实现交接说明

交付对象：负责微创新开发与后续实验的组员。日期：2026-12-09。

## 1. 交付目标与来源

本交付提供作者公开系统的 CPU 可运行基线、一键复现脚本和真实模型运行记录。核心算法沿用论文实现，小组当前新增的是运行与验收工具、环境记录和交接材料。

- 论文：*Vec-LUT: Vector Table Lookup for Parallel Ultra-Low-Bit LLM Inference on Edge Devices*，ACM MobiSys 2026。
- [论文原文](https://arxiv.org/html/2512.06443v2)摘要末尾链接到 [作者仓库](https://github.com/OpenBitSys/vlut.cpp)，仓库 README 反向引用同名论文，DOI 为 `10.1145/3745756.3809200`。
- [个人 fork](https://github.com/KazzeMaru/vlut.cpp)，来源提交 `1b49f5b6a81dd60155f2b0d799af9371bfa3667c`。
- 开发基线分支 `codex/system-baseline`；本次交接固定标签 `system-handoff-v2`。
- 代码保留 MIT LICENSE，模型按其原发布仓库许可使用。权重不随 Git 提交。

## 2. 接收方首次运行

在 Ubuntu 24.04 或 Windows 的 Ubuntu WSL2 终端中执行。建议克隆到 Linux 家目录，不要复用其他 CPU 上编译出的二进制。

```bash
sudo apt-get update
sudo apt-get install -y git build-essential cmake curl python3 coreutils
cd ~
git clone https://github.com/KazzeMaru/vlut.cpp.git
cd vlut.cpp
git switch -c feature/micro-innovation system-handoff-v2
bash reproduction/run.sh
```

`run.sh` 会下载权重、校验 SHA256、执行 Release 编译、运行单路生成和四路并行生成，并生成三项 CPU 基准结果。首次需要联网下载约 629 MiB；编译和文件加载可能需要数分钟。后续模型已在本地时可离线执行。

构建完成后，课堂演示可单独运行下面的命令，输出直接显示在终端：

```bash
./build/bin/llama-cli \
  -m models/falcon3-1b/ggml-model-I2_V_4.gguf \
  -p "Once upon a time" -n 32 -t 4 -c 512 -ngl 0 \
  --temp 0 --seed 42 --no-conversation
```

运行目录自动使用时间戳，例如 `reproduction/results/20261209-150000/`。可以指定目录，但必须是不存在的新目录，以避免旧的 PASS 文件掩盖新一次失败。

```bash
THREADS=4 RESULTS_DIR=reproduction/results/my-baseline bash reproduction/run.sh
# 仅当没有修改源码且已经构建成功时，允许跳过构建
SKIP_BUILD=1 bash reproduction/run.sh
```

Windows 当前交付目录：`C:\Users\31794\Documents\ChatGPT\普适计算\vlut.cpp`。在 PowerShell 中可执行：

```powershell
wsl -d Ubuntu-24.04 --cd /mnt/c/Users/31794/Documents/ChatGPT/普适计算/vlut.cpp bash reproduction/run.sh
```

## 3. 交付配置

| 项目 | 验收配置 |
| --- | --- |
| 操作系统 | Ubuntu 24.04 WSL2 |
| CPU | Intel Core Ultra 9 275HX；运行使用 4 线程 |
| WSL 内存 | 约 7.5 GiB，另有约 2 GiB swap |
| 编译器 | GCC/G++ 13.3.0，CMake 3.28.3 |
| 构建 | Release、CPU、LLAMA_CURL=OFF |
| Vec-LUT 参数 | TABLE_ENTRY_SIZE=32，WEIGHT_UNROLL_BLOCK=16 |
| 模型 | Falcon3-1B-Instruct-1.58bit，I2_V_4 |
| 权重来源 | `XXXXyu/Falcon3-1B-Instruct-1.58bit-vlut-gguf` |
| SHA256 | `6eb67473189b8b6d1a02cdc723b2f284b0e247eba27619c46117fd2d592c6b94` |

模型原名中的 1B 与加载器报告的 1.67B 参数数不同，实验报告应同时保留原模型名和统计口径。加载日志包含 126 个 `i2_v_4`、163 个 F32、1 个 Q4_K 和 1 个 Q6_K 张量。

## 4. 验收证据与判断标准

最新完整验收结果见 [ACCEPTANCE.md](ACCEPTANCE.md)。第一轮记录保留在 [evidence/20261209](evidence/20261209)。接收方应在自己的机器上重新运行，并保留独立记录。

| 输出文件 | 如何判断 |
| --- | --- |
| `model-checksum.txt` | 模型哈希匹配，显示 OK |
| `configure.log` / `build.log` | 配置和编译完成，无构建失败；跳过构建时会明确记录 |
| `generation.log` | 模型加载、实际文本输出及生成计时均存在 |
| `batched.log` | `n_parallel = 4`，且 `decoded` token 数大于 0 |
| `benchmark.json` | pp32、pp128、tg16 三项，GPU layers=0，每项三个正且有限的吞吐样本 |
| `validation.txt` / `status.txt` | 检查通过，状态为 PASS |
| `environment.txt` | 保存提交号、工作区状态、CPU、内存和工具版本 |

脚本任一步非零退出都会停止。可重新检查已有结果：

```bash
python3 reproduction/validate_results.py reproduction/results/你的运行目录
```

这里确认的是构建、权重完整性、模型执行和结果文件符合验收要求。尚未完成全量数值等价测试、任务准确率测试，也未对齐论文所有设备与基线。示例生成曾出现事实性错误，因此不能把“成功生成文本”解释为“模型回答正确”。

## 5. 系统路径与修改入口

推理入口构建计算图，ggml CPU 后端按权重类型选择矩阵乘法路径。`type_traits_vlut[GGML_TYPE_I2_V_4]` 将该格式映射到 `ggml_gemm_i2v4_i8v_lut`，在该路径中处理激活、分块查表和输出累加。当前源码的 `gemm_lim=0`，符合条件的多 token 与单 token 投影均可进入此路径。这里的路径判断依据源码分派规则和实际模型类型记录，没有额外加入动态调用计数探针。

| 入口 | 用途 |
| --- | --- |
| `ggml/src/ggml-cpu/ggml-cpu.c` | `type_traits_vlut`、`vlut_mulmat`、CPU 算子分派 |
| `ggml/src/ggml-cpu/ggml-cpu-quants-vlut.c` | Vec-LUT I1/I2 内核、SIMD 累加 |
| `ggml/src/ggml-quants-vlut.c` | 权重编码与格式 |
| `cmake/vlut.cmake` | 查表块和展开参数 |
| `tests/test-vlut-gemm.cpp` | perf/search 内核性能与配置搜索；OK 不等于数值正确性证明 |
| `examples/llama-bench/llama-bench.cpp` | Prefill/Decode 性能测试 |
| `reproduction/run.sh` | 统一构建、运行、采样入口 |
| `reproduction/validate_results.py` | 验收结果检查 |

## 6. 微创新开发时的约定

保留 `system-handoff-v2` 作为不变对照，在自己的 feature 分支开发。每次比较固定模型哈希、线程数、输入长度、CPU 核绑定和电源状态。先在同一机器测基线，再测改动。WSL 的调度、挂载目录 I/O 和后台程序会影响性能，不能把两台机器的吞吐差直接归因于创新。

修改计算内核后，应增加针对改动的数值检查，再运行功能与性能测试。对于分块相关改动，应覆盖块边界附近长度，例如 31/32/33、63/64/65，以及单 token 和并行 token。当前一键基准只覆盖 32/128 输入和 16 输出，是系统交付检查，不足以评价动态分块方案。

若调整 `TABLE_ENTRY_SIZE`，应单独建目录，例如 `build-tile16`，避免配置相互覆盖。`reproduction/run.sh` 会明确重设默认 32/16，因此微创新实验应单独准备脚本与结果目录。

## 7. 常见问题

| 现象 | 处理方式 |
| --- | --- |
| 模型下载失败 | 检查 WSL 网络与代理，重新运行；脚本不会把 `.part` 当成完整模型 |
| SHA256 不一致 | 重新下载原指定文件，确认上游版本；不要关闭校验 |
| `file type = unknown, may not work` | 上游通用格式描述未覆盖该类型；本次可枚举 i2_v_4 并运行成功。仍需检查是否继续完成生成，不能只凭警告判断成败 |
| 并行日志的通用 eval 计时为 inf | 使用该程序的 `decoded ... speed` 行读取并行总吞吐；独立基准 JSON 必须是有限数值 |
| `File exists` | RESULTS_DIR 已存在，换一个新目录，保留旧证据 |
| 缺少命令或编译器 | 安装上文列出的 Ubuntu 依赖 |
| Windows 与 WSL 行尾或文件权限造成大量 Git 改动 | 先核查实际 diff；不要批量提交这些变化。交付 shell 脚本通过 `.gitattributes` 固定 LF |
| 超时、内存不足或 illegal instruction | 保存日志，检查可用内存及 CPU 支持；在目标机器重新编译。超时不计为通过 |

交接时发送固定标签链接、本说明及验收报告即可。接收方确认在自己机器得到 PASS 后，再开始微创新开发；不需要传送本机 build 目录或将大模型权重提交 Git。

# Vec-LUT 系统实现与交接

最新交付入口：[下游交付说明](HANDOFF.md)、[本地验收报告](ACCEPTANCE.md)。固定交接标签为 `system-handoff-v2`；下文 `system-baseline-v1.1` 保留第一轮验收记录。

## 论文与代码来源

- 论文：**Vec-LUT: Vector Table Lookup for Parallel Ultra-Low-Bit LLM Inference on Edge Devices**。
- 会议：ACM MobiSys 2026。DOI：https://doi.org/10.1145/3745756.3809200
- 原文：https://arxiv.org/html/2512.06443v2 ，摘要末尾直接给出作者代码地址。
- 作者仓库：https://github.com/OpenBitSys/vlut.cpp ，README 反向引用同名论文及 DOI。
- 本组 fork：https://github.com/KazzeMaru/vlut.cpp 。代码保留原 MIT LICENSE。
- 固定上游提交：`1b49f5b6a81dd60155f2b0d799af9371bfa3667c`。
- 系统基线分支：`codex/system-baseline`。组员应从该分支另建微创新分支。

本部分交付作者系统的可运行基线、运行脚本、原始记录和开发入口。微创新及论文加速比的完整复现需要后续独立验证。

## 环境与一键运行

已使用 Windows 的 Ubuntu 24.04 WSL2、Intel Core Ultra 9 275HX、GCC 13.3.0 编译。WSL 可用内存约 7.5 GiB。计算使用 CPU，默认 4 线程。Linux/WSL 环境需要 `git`、`build-essential`、`cmake`、`curl`、`coreutils`、`python3`。

```bash
# 在 Ubuntu/WSL 终端执行；缺少依赖时先执行下面一行
sudo apt-get update && sudo apt-get install -y git build-essential cmake curl python3
git clone -b codex/system-baseline https://github.com/KazzeMaru/vlut.cpp.git
cd vlut.cpp
bash reproduction/run.sh
```

脚本校验模型 SHA256、编译 CPU 程序、生成 32 token、运行四路并行生成，并重复三次测量 32/128 token Prefill 与 16 token Decode。任何步骤失败都会停止，不输出 PASS。结果保存在带时间戳的目录。首次下载约 629 MiB，编译和模型加载需要数分钟。

已编译且源码未改动时，可用 `SKIP_BUILD=1 bash reproduction/run.sh` 重跑功能与性能检查。改过内核后必须重新构建。

模型为作者预转换的 Falcon3-1B-Instruct-1.58bit，格式 `I2_V_4`。模型名称中的 1B 与加载器统计的 1.67B 参数数不同，记录时保留模型原名和日志统计，不改写数据。SHA256：`6eb67473189b8b6d1a02cdc723b2f284b0e247eba27619c46117fd2d592c6b94`。权重不提交 Git；脚本从作者 Hugging Face 仓库下载并校验。若上游文件发生变化，校验失败时应检查版本，不能直接绕过。

Windows 当前本地目录是 `C:\Users\31794\Documents\ChatGPT\普适计算\vlut.cpp`。在 WSL 中可通过 `/mnt/c/Users/31794/Documents/ChatGPT/普适计算/vlut.cpp` 访问。将来建议在 WSL 的 Linux 文件系统 clone，以减少跨文件系统构建和加载开销。不要把本机编译出的程序直接复制到不同指令集的 CPU 上使用，应重新构建。

## 交接验收与范围

2026-12-09 已完成本机功能验收。原始记录见 [evidence/20261209](evidence/20261209)。首先完成完整编译，随后以 `SKIP_BUILD=1` 执行定稿后的推理和基准脚本，结果校验通过。基准使用 4 CPU 线程、GPU layers=0，每项 3 次。未固定物理 P 核，WSL 和其他进程会影响性能，因此以下仅作为当前机器的功能基线。

| 检查 | 实测结果 |
| --- | --- |
| 单路生成 | 成功生成 32 token，加载 126 个 i2_v_4 张量 |
| 四路并行生成 | 共解码 108 token，约 37.69 token/s（四路总吞吐） |
| Prefill 32 token | 141.59 ± 5.87 token/s |
| Prefill 128 token | 163.96 ± 22.94 token/s |
| Decode 16 token | 14.30 ± 0.53 token/s |

表中 ± 为 `llama-bench` 输出的标准差。固定交接标签：`system-baseline-v1.1`。日志里的 `file type = unknown, may not work` 来自上游通用格式描述；本次仍正确枚举了 i2_v_4 权重并完成执行。批量程序的通用单 token eval 计时可能显示 inf，四路吞吐应读取其 `decoded ... speed` 行。以上均不表示已经完成准确率或数值等价验证。

1. `status.txt` 必须显示 PASS；查看原始 `generation.log` 和 `batched.log`，确认实际产生输出。
2. 加载日志应出现 `i2_v_4` 张量，运行配置必须为 CPU。源代码为该类型分派到 `ggml_gemm_i2v4_i8v_lut`。
3. `benchmark.json` 是本机基线数据，不是论文加速比，也不能单独证明数值正确性或任务准确率。
4. 本次使用预转换权重，未重新训练或转换模型。示例文本可能包含事实错误；“跑通”仅说明加载与推理执行成功。
5. 上游 `test-vlut-gemm` 提供 perf/search 模式，其打印的 OK 不能当成完整数值正确性证明。微创新若修改内核，应增加针对该改动的整数参考或误差检查。

## 下一位组员的开发入口

| 文件 | 作用 |
| --- | --- |
| `ggml/src/ggml-cpu/ggml-cpu.c` | 类型识别、CPU 矩阵乘法分派、激活处理 |
| `ggml/src/ggml-cpu/ggml-cpu-quants-vlut.c` | Vec-LUT 建表、SIMD 查表累加及 I1/I2 内核 |
| `ggml/src/ggml-quants-vlut.c` | 三值权重编码和数据格式 |
| `cmake/vlut.cmake` | TABLE_ENTRY_SIZE、WEIGHT_UNROLL_BLOCK 等编译参数 |
| `tests/test-vlut-gemm.cpp` | 内核性能测试和配置搜索 |
| `examples/llama-bench/llama-bench.cpp` | 端到端 Prefill/Decode 性能测试 |

```bash
git switch codex/system-baseline
git switch -c feature/adaptive-tiling
```

后续比较应固定模型哈希、线程数、CPU 配置和输入长度。保留基线原始结果，改动后输出到新目录。动态分块是候选方案，原实现已经包含分块、流式查表和分级累加；需要检查现有参数及尾块处理后再确定具体新增机制。

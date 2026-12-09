# 本地运行验收报告

验收日期：2026-12-09。结论：**完整构建与功能运行验收通过，脚本退出码为 0。**

本次在本机 Ubuntu 24.04 WSL2 中直接执行 `reproduction/run.sh`，未设置 SKIP_BUILD。验收开始时提交为 `621ad0c`，核心计算代码沿用上游 `1b49f5b6a81dd60155f2b0d799af9371bfa3667c`。随后补充的文档和日志不改变计算实现。

```bash
RESULTS_DIR=reproduction/results/acceptance-20261209-final bash reproduction/run.sh
```

## 验收项目

| 项目 | 结果与证据 |
| --- | --- |
| 模型完整性 | SHA256 校验通过，见 [model-checksum.txt](evidence/acceptance-20261209-final/model-checksum.txt) |
| 配置与编译 | Release CPU 构建成功，llama-cli、llama-batched、llama-bench、test-vlut-gemm 四个目标均构建完成 |
| 单路模型执行 | 完成 32 token 生成；日志包含 126 个 i2_v_4 张量和实际输出 |
| 输出回归 | 相同提示词、种子 42、温度 0 下，与第一轮基线的生成文本完全一致 |
| 四路并行生成 | 4 路生成执行成功，共解码 108 token；总吞吐 40.17 token/s |
| 性能结果 | pp32、pp128、tg16 三项齐全，每项 3 个正且有限的采样值，GPU layers=0 |
| 自动验收 | validate_results.py 通过，status.txt 为 PASS，完整脚本退出码为 0 |

## 本机性能记录

环境：Intel Core Ultra 9 275HX，4 线程；模型 Falcon3-1B-Instruct-1.58bit / I2_V_4。以下为 llama-bench 的均值与标准差。

| 工作负载 | 吞吐（token/s） |
| --- | --- |
| Prefill，32 token | 205.85 ± 18.32 |
| Prefill，128 token | 291.39 ± 11.08 |
| 单序列 Decode，16 token | 14.34 ± 0.14 |

本次与第一轮 Prefill 吞吐有明显差异，但核心代码没有优化改动，不能将该差异解释为加速成果。测试未固定物理 P 核、功耗状态和后台负载，尚不能确定差异的具体来源。后续微创新实验应先控制运行条件并交替重复运行基线和改动版本。

## 验收边界

- 已确认：构建完成、权重哈希匹配、模型加载、真实单路/并行推理、固定输入输出回归、有效基准采样。
- 尚未覆盖：全部 I1/I2 模型组合、各 CPU 平台、任意上下文长度、全量数值等价、任务准确率、论文加速比。
- 示例生成包含事实性错误。输出回归一致仅说明行为可复现，不代表答案正确。
- 上游日志仍出现通用格式描述 `unknown, may not work`；本次后续执行完成并通过验收。并行程序通用 eval 项可能显示 inf，采用其 `decoded ... speed` 行读取并行总吞吐；独立 benchmark.json 的采样均为有限值。
- 核心计算程序未增加动态调用探针。Vec-LUT 路径依据模型的 I2_V_4 张量类型以及对应 CPU 分派源码确认。

完整证据：[本次验收目录](evidence/acceptance-20261209-final)。使用与开发步骤：[下游交接说明](HANDOFF.md)。

#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
model=models/falcon3-1b/ggml-model-I2_V_4.gguf
sha=6eb67473189b8b6d1a02cdc723b2f284b0e247eba27619c46117fd2d592c6b94
revision=main
url="https://huggingface.co/XXXXyu/Falcon3-1B-Instruct-1.58bit-vlut-gguf/resolve/${revision}/ggml-model-I2_V_4.gguf"
threads=${THREADS:-4}
out=${RESULTS_DIR:-reproduction/results/$(date +%Y%m%d-%H%M%S)}
mkdir -p "$(dirname "$model")" "$(dirname "$out")"
# Each run gets a new evidence directory; an old PASS must never survive a failed rerun.
mkdir "$out"
for tool in cmake g++ curl sha256sum timeout python3; do command -v "$tool" >/dev/null || { echo "Missing dependency: $tool" >&2; exit 1; }; done
if [[ ! -f "$model" ]]; then
    curl -fL --retry 3 -o "$model.part" "$url"
    echo "$sha  $model.part" | sha256sum -c -
    mv "$model.part" "$model"
fi
echo "$sha  $model" | sha256sum -c - | tee "$out/model-checksum.txt"
{
    date -Iseconds
    git rev-parse HEAD
    git -c core.filemode=false -c core.autocrlf=true status --short
    uname -a
    lscpu
    free -h
    cmake --version
    g++ --version
    printf 'THREADS=%s\n' "$threads"
} > "$out/environment.txt"
if [[ ${SKIP_BUILD:-0} != 1 ]]; then
    cmake -S . -B build -DCMAKE_BUILD_TYPE=Release -DLLAMA_CURL=OFF -DTABLE_ENTRY_SIZE=32 -DWEIGHT_UNROLL_BLOCK=16 2>&1 | tee "$out/configure.log"
    cmake --build build --target llama-cli llama-bench llama-batched test-vlut-gemm -j "${BUILD_JOBS:-4}" 2>&1 | tee "$out/build.log"
else
    for binary in llama-cli llama-bench llama-batched; do
        [[ -x build/bin/$binary ]] || { echo "Missing executable: $binary" >&2; exit 1; }
    done
    echo 'SKIP_BUILD=1: using existing build' > "$out/build.log"
fi
timeout 300 build/bin/llama-cli -m "$model" -p "The capital of France is" -n 32 -t "$threads" -c 512 -ngl 0 --temp 0 --seed 42 --no-conversation > "$out/generation.log" 2>&1
timeout 300 build/bin/llama-batched -m "$model" -p "Once upon a time" -np 4 -n 32 -t "$threads" -c 512 -ngl 0 --seed 42 > "$out/batched.log" 2>&1
timeout 300 build/bin/llama-bench -m "$model" -t "$threads" -p 32,128 -n 16 -r 3 -ngl 0 -o json > "$out/benchmark.json" 2> "$out/benchmark.stderr.log"
python3 reproduction/validate_results.py "$out" | tee "$out/validation.txt"
echo "PASS: generation, four parallel sequences, and prefill/decode benchmark exited successfully. Results: $out" | tee "$out/status.txt"

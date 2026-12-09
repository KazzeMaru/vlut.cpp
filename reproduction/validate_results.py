"""Validate that the smoke run produced real model and benchmark evidence."""
import json
import math
import pathlib
import re
import sys

folder = pathlib.Path(sys.argv[1])
generation = (folder / 'generation.log').read_text(errors='replace')
batched = (folder / 'batched.log').read_text(errors='replace')
if 'i2_v_4' not in generation.lower() or 'eval time' not in generation:
    raise SystemExit('Missing I2_V_4 loading or generation timing evidence')
if 'n_parallel = 4' not in batched or not re.search(r'decoded [1-9][0-9]* tokens', batched):
    raise SystemExit('Missing four-way parallel decoding evidence')
rows = json.loads((folder / 'benchmark.json').read_text())
if len(rows) != 3 or {(r['n_prompt'], r['n_gen']) for r in rows} != {(32, 0), (128, 0), (0, 16)}:
    raise SystemExit('Unexpected or incomplete benchmark workloads')
for r in rows:
    if r['n_gpu_layers'] != 0:
        raise SystemExit('Expected a CPU-only benchmark')
    samples = r.get('samples_ts', [])
    if len(samples) != 3 or any(not math.isfinite(s) or s <= 0 for s in samples):
        raise SystemExit('Expected three valid timing samples per workload')
    if not math.isfinite(r['avg_ts']) or r['avg_ts'] <= 0:
        raise SystemExit('Invalid benchmark throughput')
    print(f"pp={r['n_prompt']} tg={r['n_gen']}: {r['avg_ts']:.2f} tokens/s")
print('PASS: logs and benchmark workloads validated (functional smoke check only).')

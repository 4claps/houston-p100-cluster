#!/bin/bash
# houston: Qwen4-35B-A3B UD-Q4_K_XL on the 4 M10 dies (nvidia_rs, CUDA order 2..5), llama.cpp tuned M10 build,
# 262K context, layer split; llama.cpp fit puts what does not fit in VRAM (experts) in RAM.
# Same container pattern as /data/qwen4-nvl/serve-rs.sh (privileged, nvrs-ns.sh maps the nvidia_rs devices).
set -e; R=/data/nvdriver-p100/combined; NV=$R/target/nv178
M=/data/models/qwen4/Qwen4-35B-A3B-UD-Q4_K_XL-00001-of-00002.gguf
PORT=${PORT:-8090}
docker rm -f qwen4-m10 >/dev/null 2>&1 || true
docker run -d --name qwen4-m10 --restart unless-stopped --network host --privileged --ulimit memlock=-1 \
 --memory 20g --memory-swap 20g --oom-score-adj 1000 --security-opt label=disable \
 -e CUDA_DEVICE_ORDER=PCI_BUS_ID -e CUDA_VISIBLE_DEVICES=2,3,4,5 \
 -v /data/m10:/data/m10:ro -v /data/models:/data/models:ro -v $R/tools/host:$R/tools/host:ro -v $NV:$NV:ro \
 --entrypoint /bin/bash p100-llamacpp-test:latest \
 -c "mkdir -p /dev/char && exec $R/tools/host/nvrs-ns.sh /data/m10/llama.cpp-tune/build-best/bin/llama-server --host 0.0.0.0 --port $PORT \
  -m $M --override-kv tokenizer.ggml.pre=str:qwen35 --alias qwen4-m10 -fa on -c 262144 -sm layer --jinja --cache-ram 0 -np 1"

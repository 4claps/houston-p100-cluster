#!/bin/bash
# houston: Qwen4-35B-A3B on q4e @335f1ec, 512K context, :8080, on nvidia_rs (p100-rs.service).
# Same as serve.sh but the GPUs come from nvidia_rs: privileged container, nvrs-ns.sh inside it
# maps /dev/nvidia*, /proc/driver/nvidia and libcuda 580.178.04 onto the nvidia_rs devices.
# libcuda needs /dev/char (it links /dev/char/195:255 to nvidiactl) or it finds no device.
# Back to the stock-driver container: bash /data/qwen4-nvl/serve.sh (needs the stock driver).
set -e; D=/data/qwen4-nvl; IMG=localhost/ink2-p100:0bf52fd; R=/data/nvdriver-m10/nvdriver
docker rm -f qwen4 >/dev/null 2>&1 || true
docker run -d --name qwen4 --restart unless-stopped --network host --privileged --ulimit memlock=-1 --memory 37g --memory-swap 37g --ipc host --security-opt label=disable -e CUDA_DEVICE_ORDER=PCI_BUS_ID -e CUDA_VISIBLE_DEVICES=0,1 \
 -v $D:$D -v $R/tools/host:$R/tools/host:ro -v $R/target/nv178:$R/target/nv178:ro -w $D/Scream-P100 --entrypoint /bin/bash $IMG \
 -c "mkdir -p /dev/char && exec $R/tools/host/nvrs-ns.sh bash run.sh $D/data --config $D/data/profile-512k.json --host 0.0.0.0"

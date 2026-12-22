#!/bin/bash
# houston: Qwen4-35B-A3B on q4e @335f1ec, 512K context, four chats, :8080.
set -e; D=/data/qwen4-nvl; IMG=localhost/ink2-p100:0bf52fd
python3 - <<'P'
import json
c=json.load(open('/data/qwen4-nvl/data/profile.json'));a=c['args'];a[a.index('--max-context')+1]='524288'
c['env']['Q4E_PARK_MIB']='1000'
json.dump(c,open('/data/qwen4-nvl/data/profile-512k.json','w'),indent=1)
print('ctx',a[a.index('--max-context')+1],'batch',a[a.index('--batch')+1],c['env'])
P
# memory-swap = memory: no swap, else the PLE tables land in zram during load and writing slows
docker rm -f qwen4 >/dev/null 2>&1 || true
docker run -d --name qwen4 --restart unless-stopped --network host --gpus all --ulimit memlock=-1 --memory 37g --memory-swap 37g --ipc host --security-opt label=disable \
 -v $D:$D -w $D/Scream-P100 $IMG bash run.sh $D/data --config $D/data/profile-512k.json --host 0.0.0.0

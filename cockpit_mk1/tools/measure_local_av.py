"""One fixed, streaming local workload. Does not modify the model or context settings."""
import json
from pathlib import Path
import sys
import time
import urllib.request

prompt = "List 15 numbered ways to check runtime performance of a Godot cockpit HUD. One compact sentence each."
params = dict(model="qwen4-35b-a3b", temperature=0, max_tokens=384, stream=True,
              stream_options={"include_usage": True}, messages=[dict(role="user", content=prompt)])
req = urllib.request.Request("http://127.0.0.1:1234/v1/chat/completions",
                             json.dumps(params).encode(), {"Content-Type":"application/json"})
start = time.perf_counter()
first = None
usage = {}
chunks = 0
with urllib.request.urlopen(req,timeout=150) as response:
    for line in response:
        if not line.startswith(b'data: ') or b'[DONE]' in line:
            continue
        row = json.loads(line[6:])
        if row.get('usage'):
            usage = row['usage']
        for choice in row.get("choices",[]):
            d = choice['delta']
            if any(d.get(k) for k in ('content','reasoning','reasoning_content')):
                chunks += 1
                if first is None:
                    first = time.perf_counter()-start
elapsed = time.perf_counter()-start
tokens = usage.get('completion_tokens')
data = dict(request=params, ttft_s=first, elapsed_s=elapsed, chunks=chunks, usage=usage,
            tokens_s=(tokens-1)/(elapsed-first) if tokens and first else None)
print(data)
assert sys.argv[1] in ['alone','concurrent']
(Path(__file__).resolve().parents[1]/'docs/av'/('llm-'+sys.argv[1]+'.json')).write_text(json.dumps(data,indent=2))

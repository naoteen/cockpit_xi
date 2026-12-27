"""Summarize the saved preview runs. CPU is process CPU seconds per wall second."""
import csv
import json
from pathlib import Path
from statistics import mean

DIR = Path(__file__).resolve().parents[1] / "docs/av"
summary = {}
for file in sorted(DIR.glob("*-facility.csv")):
    metadata = json.loads(file.with_name(file.stem+"-frames.json").read_text())
    with file.open(encoding="utf-8-sig") as data:
        rows = [{k: float(v) if v else None for k,v in row.items()} for row in csv.DictReader(data)]
    rows = [r for r in rows if 5 <= r['t'] <= metadata['sample_s']+5 and r['ram_mib']]
    result = dict(fps=metadata['fps'], **metadata['frame_ms'], samples=len(rows))
    result['cores'] = (rows[-1]['cpu_seconds']-rows[0]['cpu_seconds'])/(rows[-1]['t']-rows[0]['t'])
    result['gpu_mean_percent'] = mean(r['gpu_percent'] for r in rows)
    for key in ['ram_mib','dedicated_mib','shared_mib','gpu_mib']:
        result[key] = max((r[key] for r in rows if r[key] is not None),default=None)
    label = file.name.split('-')[0]
    summary[label] = {k:round(v,3) if v is not None else None for k,v in result.items()}
    print(label,summary[label])
(DIR / 'summary.json').write_text(json.dumps(summary,indent=2)+'\n')

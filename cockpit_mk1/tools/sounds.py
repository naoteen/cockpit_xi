"""Reproducible offline TERN equipment effects. No input recordings or third-party packages."""
from array import array
from hashlib import sha256
from math import cos, exp, log10, pi, sin, sqrt, tanh, tau
from pathlib import Path
from random import Random
import argparse
import io
import json
import sys
import wave

ROOT = Path(__file__).resolve().parents[1] / 'apps/cockpit_mk1'
PROFILE = json.loads((ROOT / 'config/audio_profile.json').read_text(encoding='utf8'))
RATE = PROFILE['rate']
OUT = ROOT / 'assets/audio'


def band_noise(n, spec, rng):
    low, high, strength = spec
    fast, slow = (1 - exp(-tau * f / RATE) for f in (high, low))
    x = y = 0
    buf = []
    cross = min(n // 4, RATE // 10)
    for i in range(n + cross):
        x += fast * (rng.uniform(-1, 1) - x)
        y += slow * (x - y)
        buf.append(x - y)
    for i in range(cross):
        a = i * pi / (2 * cross)
        buf[i] = cos(a) * buf[n+i] + sin(a) * buf[i]
    gain = strength / max(map(abs, buf))
    return [v * gain for v in buf[:n]]


def fade(x):
    return 0.5 - 0.5*cos(pi*min(1, x))


def machine_layer(spec, count, rng):
    raw = band_noise(count, spec['noise'], rng)
    if 'air' in spec:
        air = band_noise(count, spec['air'], rng)
        raw = [x+y for x,y in zip(raw, air)]
    for i in range(count):
        t = i / RATE
        raw[i] += sum(a*sin(tau*t*(f+.5*t*spec.get('sweep', 0)))
                      for f,a in spec.get('partials', []))
        raw[i] *= exp(-spec.get('decay', 0)*t)
    return raw


def render(cue, seed):
    duration = cue['duration']
    count = round(RATE * duration)
    rng = Random(seed)
    if 'layers' in cue:
        # Separate pressure transient, receiver movement and reflected cabin tail.
        raw = [0.] * count
        for layer in cue['layers']:
            start = round(RATE * layer['delay'])
            for i, x in enumerate(machine_layer(layer, count-start, rng)):
                raw[start+i] += x * fade(i/24)
    elif 'hz' in cue:
        step = round(RATE * cue.get('step', duration))
        raw = [0.] * (step * (len(cue['hz'])-1) + count)
        for j, hz in enumerate(cue['hz']):
            harmonics = cue.get('harmonics', [1, 0, .08])
            for i in range(count):
                t = i / RATE
                phase = tau * t * (hz + .5*(cue.get('end', hz)-hz)*t/duration)
                raw[j*step+i] = sum(a*sin(k*phase) for k, a in enumerate(harmonics, 1)
                                      if a and k*hz < RATE/2)
                # The lower component and its slightly displaced neighbour beat together.
                raw[j*step+i] += cue.get('body', 0)*sin(phase*.5)
                raw[j*step+i] += cue.get('roughness', 0)*sin(phase*.536)
                raw[j*step+i] *= fade(i/200) * fade((count-1-i)/(2400 if duration>.4 else 270))
    else:
        raw = machine_layer(cue, count, rng)
    # Soft saturation thickens low, sustained vibrations without raising peak levels.
    if 'drive' in cue:
        level = cue['drive']/max(map(abs,raw))
        raw = [tanh(x*level) for x in raw]
    attack = 24 if 'layers' in cue else 120
    if 'am' in cue:
        raw = [x*(1+.13*sin(tau*i*cue['am']/RATE)) for i,x in enumerate(raw)]
    weights = ([1.]*len(raw) if cue.get('loop') else
               [fade(i/attack)*fade((len(raw)-1-i)/min(2400,count//4)) for i in range(len(raw))])
    dc = sum(x*w for x,w in zip(raw, weights))/sum(weights)
    raw = [(x-dc)*w for x,w in zip(raw, weights)]
    gain = 32767*10**(cue['peak']/20)/max(map(abs,raw))
    return array('h', (round(x*gain) for x in raw))


def db(x):
    return round(20*log10(x/32768), 3)


def generate(check):
    assert RATE == 48000
    OUT.mkdir(exist_ok=True)
    rows = {}
    for name, spec in PROFILE['cues'].items():
        seed = PROFILE['seed'] + sum(name.encode())
        pcm = render(spec, seed)
        peak = db(max(map(abs,pcm)))
        rms = db(sqrt(sum(v*v for v in pcm)/len(pcm)))
        assert peak <= -6
        step = pcm[0]-pcm[-1]
        slope = abs(step-(pcm[1]-pcm[0]))
        worst = max(abs(a-b) for a,b in zip(pcm,pcm[1:]))
        if spec.get('loop'):
            assert abs(step) <= worst and slope <= worst
        else:
            assert pcm[0] == pcm[-1] == 0
        if sys.byteorder == 'big':
            pcm.byteswap()
        output = io.BytesIO()
        with wave.open(output, 'wb') as wav:
            wav.setparams((1,2,RATE,0,'NONE','PCM'))
            wav.writeframes(pcm.tobytes())
        data = output.getvalue()
        file = OUT / (name+'.wav')
        if check:
            assert file.read_bytes() == data, name
        else:
            file.write_bytes(data)
        rows[name] = dict(path=file.relative_to(ROOT).as_posix(), seed=seed, params=spec,
                          seconds=len(pcm)/RATE, peak_dbfs=peak, rms_dbfs=rms,
                          loop=spec.get('loop',False), boundary_delta=step,
                          slope_delta=slope, max_delta=worst, sha256=sha256(data).hexdigest())
    manifest = dict(source='original procedural synthesis; reference characteristics R01-R06',
                    format='PCM16 mono', rate=RATE, cues=rows)
    meta = OUT / 'manifest.json'
    body = (json.dumps(manifest,indent=2)+'\n').encode()
    if check:
        assert meta.read_bytes() == body
    else:
        meta.write_bytes(body)
    print('Verified' if check else 'Generated', len(rows), 'cues, PCM16 mono at',RATE)


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('--check', action='store_true')
    generate(parser.parse_args().check)

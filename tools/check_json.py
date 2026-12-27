#!/usr/bin/env python3
"""Run the actual Lean JSON structural gate; never silently bypass missing Lean."""
from __future__ import annotations

import argparse
import copy
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]


def lean_binary(override: str | None = None) -> str:
    candidate = override or os.environ.get('LEAN_BIN') or shutil.which('lean')
    if not candidate:
        raise RuntimeError('Lean unavailable: set LEAN_BIN to a Lean 4.19 executable')
    resolved = shutil.which(candidate)
    if not resolved:
        raise RuntimeError(f'Lean executable unavailable: {candidate}')
    return resolved


def check(path: Path, lean: str) -> subprocess.CompletedProcess[str]:
    return subprocess.run(
        [lean, '--run', str(ROOT / 'tools/JsonGate.lean'), str(path.resolve())],
        cwd=ROOT, capture_output=True, text=True, timeout=60,
    )


def self_test(lean: str) -> int:
    fixture = {
        'schema': 'camera-cut-editor/1', 'map_id': 'coast', 'map_revision': 'test',
        'targets': [{'id': 't1', 'point': [0, 1, 0], 'direction': [0, 1]}],
        'cuts': [{'id': 'c1', 'target_id': 't1', 'camera': [0, 3, -4],
                  'look_at': [0, 1, 0], 'fov': 50, 'duration': 2, 'preset': 'medium'}],
    }
    cases: list[tuple[str, object, bool]] = [('valid', fixture, True)]

    def changed(name, mutate):
        doc = copy.deepcopy(fixture)
        mutate(doc)
        cases.append((name, doc, False))

    changed('duplicate-target', lambda d: d['targets'].append(copy.deepcopy(d['targets'][0])))
    changed('duplicate-cut', lambda d: d['cuts'].append(copy.deepcopy(d['cuts'][0])))
    shared_id = copy.deepcopy(fixture)
    shared_id['cuts'][0]['id'] = 't1'
    cases.append(('valid-per-namespace-id', shared_id, True))
    changed('missing-reference', lambda d: d['cuts'][0].update(target_id='absent'))
    changed('empty-id', lambda d: d['targets'][0].update(id=''))
    focus_only = copy.deepcopy(fixture)
    focus_only['targets'][0].update(direction=[0,-1], focus_only=True)
    cases.append(('valid-focus-only', focus_only, True))
    changed('focus-only-bad-flag', lambda d: d['targets'][0].update(focus_only=1))
    changed('focus-only-bad-direction', lambda d: d['targets'][0].update(focus_only=True))
    changed('zero-direction', lambda d: d['targets'][0].update(direction=[0, 0]))
    changed('tiny-direction', lambda d: d['targets'][0].update(direction=[.001, .001]))
    changed('look-at-mismatch', lambda d: d['cuts'][0].update(look_at=[0, 1.001, 0]))
    changed('bad-vector-size', lambda d: d['targets'][0].update(point=[1, 2]))
    changed('string-coordinate', lambda d: d['targets'][0].update(point=['1', 2, 3]))
    changed('coordinate-bound', lambda d: d['cuts'][0].update(camera=[100001, 0, 0]))
    changed('zero-duration', lambda d: d['cuts'][0].update(duration=0))
    changed('negative-duration', lambda d: d['cuts'][0].update(duration=-1))
    changed('long-duration', lambda d: d['cuts'][0].update(duration=601))
    changed('wide-fov', lambda d: d['cuts'][0].update(fov=101))
    changed('narrow-fov', lambda d: d['cuts'][0].update(fov=14))
    changed('empty-map', lambda d: d.update(map_id=''))
    changed('empty-revision', lambda d: d.update(map_revision=''))
    changed('wrong-schema', lambda d: d.update(schema='other/1'))
    changed('missing-cuts', lambda d: d.pop('cuts'))
    changed('nonfinite-number', lambda d: d['cuts'][0].update(duration=float('nan')))
    empty_preset = copy.deepcopy(fixture)
    empty_preset['cuts'][0]['preset'] = ''
    cases.append(('valid-empty-preset', empty_preset, True))
    boundary = copy.deepcopy(fixture)
    boundary['cuts'][0].update(duration=600, fov=100)
    cases.append(('valid-upper-boundary', boundary, True))
    boundary = copy.deepcopy(fixture)
    boundary['cuts'][0].update(duration=.001, fov=15)
    cases.append(('valid-lower-boundary', boundary, True))
    cases.extend([('precision-fov', json.dumps(fixture).replace('"fov": 50', '"fov": 100.0000000000000000001'), False), ('underflow-duration', json.dumps(fixture).replace('"duration": 2', '"duration": 1e-999'), False), ('precision-duration', json.dumps(fixture).replace('"duration": 2', '"duration": 600.0000000000000000001'), False), ('malformed', '{"targets":', False), ('overflow', json.dumps(fixture).replace('"duration": 2', '"duration": 1e999'), False)])
    failures = []
    with tempfile.TemporaryDirectory(prefix='cut-editor-lean-', dir=ROOT / 'artifacts') as directory:
        for name, doc, expected in cases:
            path = Path(directory) / f'{name}.json'
            path.write_text(doc if isinstance(doc, str) else json.dumps(doc), encoding='utf-8')
            result = check(path, lean)
            passed = result.returncode == 0
            if passed != expected:
                failures.append({'case': name, 'code': result.returncode, 'stdout': result.stdout, 'stderr': result.stderr})
    report = {'gate': 'Lean 4 JSON parser + executable structural checks',
              'cases': len(cases), 'passed': len(cases) - len(failures), 'failures': failures}
    print(json.dumps(report, ensure_ascii=False, indent=2))
    return 1 if failures else 0


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('json_file', nargs='?', type=Path)
    parser.add_argument('--lean', help='Lean binary (otherwise LEAN_BIN, PATH)')
    parser.add_argument('--self-test', action='store_true')
    args = parser.parse_args()
    try:
        lean = lean_binary(args.lean)
        if args.self_test:
            (ROOT / 'artifacts').mkdir(exist_ok=True)
            return self_test(lean)
        if args.json_file is None:
            parser.error('provide JSON file or --self-test')
        result = check(args.json_file, lean)
        sys.stdout.write(result.stdout)
        sys.stderr.write(result.stderr)
        return result.returncode
    except (RuntimeError, OSError, subprocess.TimeoutExpired) as error:
        print(f'STRUCTURE_GATE_UNAVAILABLE: {error}', file=sys.stderr)
        return 2


if __name__ == '__main__':
    raise SystemExit(main())

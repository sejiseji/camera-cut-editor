#!/usr/bin/env python3
"""Local bridge: verify the trusted helper before executing generated Lean checks.

Tickets bind immutable bundle bytes; they are verification receipts, not signatures.
Callers must obtain them from this trusted process and retain the returned SHA256.
"""
from __future__ import annotations
import argparse
import hashlib
import types
import json
from pathlib import Path
import os
import sys
import tempfile

TICKET_SCHEMA = 'kamito-scene-verification/1'


def sha(data):
    return hashlib.sha256(data).hexdigest()


def trusted_helper(path, expected_hash):
    path = Path(path)
    body = path.read_bytes()
    if len(expected_hash) != 64 or sha(body) != expected_hash:
        raise ValueError('export helper SHA256 mismatch')
    module = types.ModuleType('cut_editor_verified_export')
    module.__file__ = str(path.resolve())
    # Execute the exact bytes hashed above, never reopen a mutable helper path.
    exec(compile(body, str(path), 'exec'), module.__dict__)
    return module


def verify(directory, map_id, revision, helper_path, helper_hash, lean=None):
    helper = trusted_helper(helper_path, helper_hash)
    # This reconstructs the generated Lean from actual JSON and compiles it.
    verified = helper.verify_scene(directory, map_id, revision, lean)
    directory = Path(directory)
    body = (directory / 'scene.json').read_bytes()
    if sha(body) != verified['scene_sha256']:
        raise ValueError('scene changed during verification')
    expected = helper.expected_files(helper.decode(body), map_id, revision)
    for name, content in expected.items():
        if (directory / name).read_bytes() != content:
            raise ValueError('bundle changed during verification: ' + name)
    receipt = {'schema': TICKET_SCHEMA, 'verified': True, **verified,
               'helper_sha256': helper_hash,
               'lean_sha256': sha(expected['Scene.lean']),
               'manifest_sha256': sha(expected['manifest.json'])}
    return receipt


def main(argv=None):
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--helper', type=Path, default=Path(__file__).with_name('export_scene.py'))
    p.add_argument('--helper-sha256', required=True)
    p.add_argument('--lean')
    sub = p.add_subparsers(dest='command', required=True)
    for name in ('export', 'verify'):
        c = sub.add_parser(name)
        if name == 'export':
            c.add_argument('input', type=Path)
        c.add_argument('directory', type=Path)
        c.add_argument('--map-id', required=True)
        c.add_argument('--map-revision', required=True)
        c.add_argument('--ticket', type=Path)
    a = p.parse_args(argv)
    try:
        if a.command == 'export':
            helper = trusted_helper(a.helper, a.helper_sha256)
            helper.export_scene(a.input, a.directory, a.map_id, a.map_revision, a.lean)
        ticket = verify(a.directory, a.map_id, a.map_revision, a.helper, a.helper_sha256, a.lean)
        body = (json.dumps(ticket, ensure_ascii=False, sort_keys=True) + '\n').encode()
        if a.ticket:
            # Complete all verification before replacing a previous receipt.
            with tempfile.NamedTemporaryFile(dir=a.ticket.parent, prefix='.ticket-', delete=False) as f:
                temporary = Path(f.name)
                f.write(body)
                f.flush()
                os.fsync(f.fileno())
            os.replace(temporary, a.ticket)
        sys.stdout.buffer.write(body)
        return 0
    except (OSError, ValueError, RuntimeError, RecursionError) as error:
        print('RUNTIME_BRIDGE_REJECTED: ' + str(error), file=sys.stderr)
        return 1


if __name__ == '__main__':
    raise SystemExit(main())

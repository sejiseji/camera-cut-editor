# Local AI command interface / ローカルAI操作

The command line uses the same Godot map, candidate solver and scene validators as the editor. It accepts a bounded JSON batch, not arbitrary script instructions, and does not connect to an AI provider or upload map data.

エディタと同じ実地形・候補生成・文書検査を利用します。AIへの接続は不要で、JSONコマンドをローカルで処理します。入力したゲームデータを外部送信しません。

## Example

Run the sample setup and Godot import first. Save this as `commands.json`:

```json
{
  "schema": "kamito-cut-commands/1",
  "commands": [
    {"op": "map.info"},
    {"op": "target.add", "point": [-1.5, 12], "direction": [0, 1], "as": "focus"},
    {"op": "candidate.list", "target": "$focus"},
    {"op": "cut.add", "target": "$focus", "candidate": "first-valid", "as": "shot"},
    {"op": "cut.duration", "cut": "$shot", "seconds": 1.5}
  ]
}
```

```sh
python3 tools/cutctl.py --schema
python3 tools/cutctl.py commands.json --godot /path/to/godot --lean /path/to/lean --output scene.json
```

The first command prints the full JSON Schema; the second creates a new, verified scene JSON from the sample map. Supply `--input existing.json` to edit a saved scene, or `--bundle new-folder` for a verified playback bundle. Output does not replace existing files unless `--overwrite` is explicitly set for an output file. The input and request cannot be overwritten. A failed batch does not partially commit scene changes.

`point` uses map XZ coordinates in meters for the bundled sample. For a different map, read `map.info` first and pin both `expected_map_id` and `expected_map_revision`. Do not infer coordinates from screenshots. Commands requiring geometry are rejected if the actual pose is unsafe. The camera's visual composition is still a human judgment. Region/tracking authoring uses the editor and the separately verified gameplay export; this command API does not promise full GUI automation.

異なる地形を使う場合は、先に `map.info` で地形識別情報を取得してください。画面上の座標を推測して入力せず、地形のIDとrevisionを両方固定することを推奨します。

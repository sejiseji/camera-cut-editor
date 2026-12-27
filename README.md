# Camera Cut Editor

[Six-language quick start](QUICKSTART.md) · 日本語 / English / 简体中文 / Português (Brasil) / Español / Русский

A local camera-design tool for Godot 3D games. Design a shot from an overhead map, choose a composition from rendered thumbnails, adjust the camera and actors, and author camera movement without repeatedly editing the game itself.

[日本語](README.ja.md)

![Camera Cut Editor displaying the included sample courtyard](docs/images/sample-editor.png)

Actual editor view using the included primitive courtyard; no private game assets.

## Two workflows

- **Gameplay cameras:** fixed cameras and player-relative cameras selected by map regions. Player input controls motion; a timer does not drag the camera away from the player.
- **Cinematic cameras:** timed paths, intermediate shots, adjustable speed and holds. Intended for short films, trailers and cutscenes.

The scene preview uses a local Godot world. Candidate validation checks support, camera obstruction and subject visibility; this is not a mathematical proof of the artistic quality or every possible scene state.

## Quick start

The initial release includes source code and an original sample made from built-in primitives. Godot 4.8 and Python 3.10+ are required; Lean 4.19 is required for verified exports. Optional recording uses FFmpeg or the macOS Swift/AVFoundation fallback. See [external tools](THIRD_PARTY_NOTICES.md).

Run `python3 tools/doctor.py` to check prerequisites.

1. Run `python3 tools/setup.py --sample` from a fresh source folder.
2. Import/open `runtime/project.godot` in Godot 4.8 and run it.
3. Click the map to add a focus point or drag to set a viewing direction. Choose a candidate and add it to the timeline.
4. For the verified demo write-back steps, see [sample guide](examples/portable-demo/README.ja.md).

### Configure a gameplay camera
1. Choose gameplay region mode (ゲーム内領域). If there is no static camera, click 画角を登録, deliberately set a map focus, select a rendered candidate, and choose 画角登録して領域へ. Adoption returns to region editing; no rectangle is created automatically.
2. In the switch-region tab (切替領域), choose the adopted shot, select the rectangle tool (矩形), and drag on the map. Set the condition to within (内側). For an existing entry/exit region, select the region here and change its condition to within.
3. In the fixed/follow workspace (固定／追従), click the region on the map and choose fixed (固定) or follow (追従). For follow, choose the baseline tool (基準点) and click a point inside the region. Choose the gaze, apply (設定), then use the test tool (試す) to drag the test player on the map.
4. Save the three editable JSON documents separately: cuts (カット文書保存), regions (領域保存), then tracking (追従保存). Load in the same order. Export verified gameplay camera data using ゲーム内カメラ出力; this creates a separate output folder and does not change the original game. Gameplay export requires static shots, rectangular within-regions, and a fixed or follow setting for every region; curves, entry/exit triggers and timed paths remain available for other authoring workflows.

## Integrate with your game

A game-specific adapter must supply the map geometry, ground support, obstructing objects, map revision and player/camera callbacks. The included generic runtime kit handles fixed and relative regions; it does not replace your game's input, visibility, audio or renderer. Write-back is explicit, map-revision checked, and must be tested on a disposable copy first.

The editor does not upload game data. "Copy for AI" creates a local JSON representation of the selected camera definitions; only paste it into a service if you intend to share the relevant map coordinates and settings.

## Status

Initial public release (source-only), under the [MIT License](LICENSE). Desktop compatibility and features are listed only where tested. External software and private game assets are not included.

The file-format schema identifiers retain historical names for compatibility; no private project content is included. Run `python3 tools/test_demo.py --godot PATH --lean PATH` for the disposable demo round-trip test.

- [Local AI command interface / AI操作](docs/AI_COMMANDS.md)
- [Godot integration / ゲームへの接続](runtime_kit/README.md)

## Verified scope

- The source-only sample runs without an existing game. Game-specific effects, music, character assets and legacy camera-rule import are intentionally disabled in that sample.
- The static-scene adapter has also been tested against the existing [Kenney Starter Kit 3D Platformer map](examples/kenney-platformer-adapter/README.ja.md), using the original player controller and a thin camera connection. The third-party project and its assets are **not included**.
- Current static geometry takes the topmost supported surface for XZ ground queries and requires ground support under the camera. Airborne cameras, multiple floors at matching XZ, moving platforms, arbitrary dynamic obstacles and arbitrary games without a trusted adapter are not covered.
- Tested on macOS with Godot 4.8. Windows/Linux native UI and recording are not verified.

## Performance notes

The optional PNG thumbnail disk cache uses a bounded background queue. The current preview and texture stay on the editor thread; when the queue is full, only disk-cache writes are skipped. Gameplay region selection caches immutable rectangle bounds and safely skips empty, exterior states, preserving priority and dwell semantics. No additional Rust extension is required. The included tests compare exact PNG bytes and region state transitions; these are not a guarantee of whole-window frame rate.

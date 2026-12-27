# Integrating gameplay cameras into Godot

Use the demo's `Main.gd` and `DemoGeometry.gd` as an integration example. The source-only runtime kit contains the shared camera-region selector, composition math, and optional sprite-projection helper. Its runtime does **not** load your own game's scripts or assets by itself.

Your game needs a trusted map adapter with:
- `ground_at(flat: Vector2)` returning an actual supported world point or a rejection;
- `validate(eye, subject, fov, optical_aim, aspect)` checking support, camera/near-plane obstruction and framed subject visibility;
- consistent map ID and map revision in editor and game, derived from the map geometry;
- a trusted `GameplayCameraMapProbe.gd` that outputs exactly one `GAMEPLAY_MAP` JSON result after loading the actual map in a disposable copy.

The verified gameplay bundle consists of `gameplay.json`, `Gameplay.lean`, and `manifest.json`. Configure the runtime with the map adapter, actual revision, and clip settings. In each physics tick, restore the stock camera, update the game's original camera, then call the region selector with the actual player foot point and target height. The game remains responsible for input, collisions, foreground occlusion, transparency, player rendering and game audio.

The portable write-back command is explicit and only designed for trusted, already integrated projects. It checks bundle structure, Lean certificate and file digests, fresh imports a disposable copy of the target project and requires a matching actual map revision. It writes only the three bundle files under `camera/gameplay/` and preserves an existing matching bundle folder as a backup. Do not run it on untrusted scripts or unknown Godot projects. Do not bypass the map check.

Fully time-driven cinematic paths are not exported as gameplay regions. They are distinct from fixed and player-relative camera logic. A camera candidate that fails actual ground/obstruction/visibility checks is not automatically enabled.

## 日本語

自作ゲームには、実地形を読み込むアダプタとプレイヤー・既存カメラの接続が必要です。ゲームの描画・入力・透過・音の実装を変更する汎用プログラムではありません。検証済み領域をゲームに戻す前に必ず地形一致を確認し、実行できるのは自分で信頼できるプロジェクトだけにしてください。[実動作例](../examples/portable-demo/README.ja.md) を出発点にしてください。

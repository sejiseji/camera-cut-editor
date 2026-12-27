# 素材不要のGodot導入テスト
Godot 4.8、Python 3.10以上、ゲーム用出力時はLean 4（LEAN_BIN指定可）が必要。自作プリミティブ5形状と自作カプセル主人公だけの別プロジェクト。既存ゲームを起動・変更せずに試せます。

## 1. エディタを使う
新規展開先で `python3 tools/setup.py --sample`。生成先 `runtime/` の project.godot をGodotで開く。既存runtimeを上書きしない。圧縮配布でGit履歴がない場合は新規runtimeだけ作成可能。

無音のテストは次の通り（GODOTとLEAN_BINを自環境の実行ファイルに設定）。
```sh
"$GODOT" --headless --editor --import --audio-driver Dummy --path runtime
mkdir /tmp/portable-demo-output
DEMO_OUT=/tmp/portable-demo-output LEAN_BIN="$LEAN_BIN" "$GODOT" --headless --audio-driver Dummy --path runtime --script res://editor/DemoEditorTest.gd
```
同じEditorシーンを起動し、候補生成→採用→2矩形作成→固定/焦点・相対/人物のフォーム設定→実UIのゲーム用出力（Lean認証）を通す。操作メソッドを呼ぶ自動テストであり、実ポインターによる人の操作を録画したものではない。

## 2. 別ゲームへ書き戻す
```sh
DEMO_BUNDLE='前段のDEMO_BUNDLEに表示された実パス'
DEMO_MAP='前段のDEMO_MAPに表示された64桁署名'
python3 examples/portable-demo/install_game.py /tmp/portable-demo-game
python3 tools/export_gameplay.py --godot "$GODOT" --lean "$LEAN_BIN" apply "$DEMO_BUNDLE" /tmp/portable-demo-game --map-id example/primitive-courtyard --map-revision "$DEMO_MAP" --profile portable
"$GODOT" --headless --editor --import --audio-driver Dummy --path /tmp/portable-demo-game
"$GODOT" --headless --audio-driver Dummy --path /tmp/portable-demo-game --script res://DemoPlayTest.gd
```
DEMO_BUNDLE、DEMO_MAPは前段実出力の行を使用。別ゲームを普通に起動した場合はWASDで移動、x≒-3～0の矩形は固定、x≒0～3はプレイヤー追従、外はゲーム本来のカメラ。自動検査もInputEventKeyを実入力に注入し、実CharacterBody3Dの物理移動とカメラを600tick検査する。説明用固定JSONではなく同UIの実出力を使用。

## 3. 自作ゲームへの対応範囲
- `DemoGeometry.gd` が同一ソースでエディタとゲームの地形・検査を構築。地面支持、障害物、近接面、5本の視線、画角、歩行可能性を検査する。map revisionは実構築5形状のID、位置、寸法、collision layerから算出。色や照明は地形署名には含めない。
- 任意のゲームは地形をエディタ用に読み込むアダプタ、地面・視線・歩行判定、マップ署名の再現、既存ゲームの1tick接続が必要。 `runtime_kit/generic` はゲーム固有Mainを読み込まない。
- portable writebackはゲーム作者が信頼済みの `GameplayCameraMapProbe.gd` と汎用ランタイムを事前導入したディレクトリだけ。スクリプト実行を伴うため未知のプロジェクトや出所不明のprobeは指定しない。CLIは別コピーでfresh import後の地形署名と実bundleを完全照合し、書込は `camera/gameplay/` 3ファイルだけ。既存フォルダは元通り残るよう退避する。
- プロファイルは `examples/portable-demo/profile`。素材固有演出、ゲーム音、実キャラのロードや既存カメラ定義の取込を行わない。UIでは未対応を明示し、色影の配置と共通の静止/動線/領域/追従編集を使う。対象ゲーム固有の機能は公開サンプルに含めません。
- 3Dモデル・物理動作はこのプリミティブゲームで実証済み。別ゲーム固有の景観演出や2Dキャラ姿勢補正、動的地形、自動任意マップ読込、Windows/LinuxのGUI実機は未確認。全連続経路の数学的保証ではなく有限サンプル検査。

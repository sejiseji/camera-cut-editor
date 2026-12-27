# 公開Godotマップへの往復検証（Kenney Starter Kit 3D Platformer）
対象: [公式GitHub](https://github.com/KenneyNL/Starter-Kit-3D-Platformer) commit `3fa8a04b1c01ab23db43123d4ce814a34c3fc7f0`。元コードMIT、公式READMEのモデル・スプライト・効果音CC0。フォント等は別途上流の条件確認。ここには元モデル・元コード・元map.tscn・元ゲーム音を配布しない。上流コードを取得して利用する場合、そのライセンスを維持すること。検査実行した上流9スクリプトに外部通信・ファイル書込みはなく、ゲーム内部のアニメーション、操作、コイン、落下、再起動、音の機能を確認してから実行した。

## 取り込みアダプタ
`runtime_kit/generic/StaticSceneGeometry.gd` はGodot Node3Dの信頼済み静的ルートからスクリプトの無いStaticBody3Dの実shape owner、shapeリソース、ワールド変換とcollision layerを取り込み、camera専用support/obstacle層22/21に複製する。元の衝突マスクやshapeは変更しない。Box, Sphere, Capsule, Cylinder, Convex/Concave, HeightMapのshape dataをハッシュ化し、非対応shapeなら認証失敗。スクリプトのある枝は安全に静的地形とみなせないため除外。プロジェクト側が予約した層を使用する。他のレイヤーを勝手に変更しない。

`PlatformerGeometry.gd` は薄い上流専用アダプタ。既存 `scenes/main.tscn` の World をオフツリーで切り出して、元GLB実配置、既存Collider、Sun/Environmentをエディタに表示する。元Main/Player/Viewや動的シーンをツリーへ追加しないため通常の _ready/_process は起動しない。PackedSceneのinstantiate時にはスクリプトの初期化が起こり得るので、監査済みの固定commitだけに限定し、未監査シーンは読み込まない。実ゲームでは既に生成されたWorldを同じ汎用モジュールへ登録する。元mapを想像で作り直していない。地形署名は `9f9a7168b7e48434d98b5a429932ac092f1dc6500bffe39481a9e8f16c5792d0` (12実静的形状)。

## 再現（隔離した新規コピーのみ）
1. 上記commitの上流ゲームプロジェクト2コピーを作り、GODOT 4.8で確認。未知・未監査スクリプトは実行しない。
2. それぞれに汎用runtime_kit/generic/*.gd とこのフォルダの `PlatformerGeometry.gd`、`GameplayCameraMapProbe.gd` をres://直下へ配置。
3. エディタ側は既存 `editor/` + `tools/` をコピーし、portable-demo/profile の中立8ファイルで固有実装を差し替える。既存カメラ固有5ファイルは不要。このフォルダの `MapAdapter.gd` を優先して editor/MapAdapter.gd に配置し、`PlatformerEditorTest.gd` をeditor/に置く。project.godotのrun/main_sceneをres://editor/Editor.tscnへ変更。元ゲームに同変更を加えない。
4. ゲーム側の上流view.gdへ厳密SHA一致版だけ `python3 examples/kenney-platformer-adapter/view_integration.py GAME_COPY` で接続。元ファイルは .gd.original に退避。Main、Playerの移動やcollision、元spawn、元Worldは変更しない。実ゲームのテストはDummy音声。今回の隔離コピーのみAudio.playをno-opに、walking streamをnullにし、その他音素材を再生しない。
5. Godotで両コピーをfresh headless importし、`DEMO_OUT=/tmp/new-output LEAN_BIN=... "$GODOT" --headless --audio-driver Dummy --path EDITOR_COPY --script res://editor/PlatformerEditorTest.gd` (出力フォルダは新規作成)。共通UIの候補生成・採用、元5m島の2矩形と固定/追従フォーム、Lean bundleを実際に出力する。
6. 前段出力のパスを `DEMO_BUNDLE`、64桁地形署名を `DEMO_MAP` の環境変数に設定してから、`python3 tools/export_gameplay.py --godot "$GODOT" --lean "$LEAN_BIN" apply "$DEMO_BUNDLE" GAME_COPY --map-id kenney/3d-platformer --map-revision "$DEMO_MAP" --profile portable`。fresh source-only probeで同じ署名が必要。元カメラを壊さずcamera/gameplayの3ファイルのみ書込。上流未知版を強制適用しない。
7. `PlatformerPlayTest.gd` をゲームコピーへ置き、`"$GODOT" --headless --audio-driver Dummy --path GAME_COPY --script res://PlatformerPlayTest.gd`。実ゲームの既存プレイヤーをテスト開始時だけ島に置き、D+S、A+Wの実physical key eventを注入。元View回転を使う移動で領域内を通る。元spawnは変更しない。

実結果: Editor操作/Lean出力8/8、真正bundle書込成功、元Main起動で同署名と12static shapes、core.ready=true。物理入力78tickで通常20・固定31・追従27、接地・期待eye・領域内連続性全合格、invalid=0、終点誤差1.56cm。小規模サンプルの有限実証。ゲーム全体の網羅検査ではない。

## 対応限界
現仕様は各XZの最上面支持、カメラ直下支持と周囲4点、0.5–10m高さ、近接面、視線、画角を検査する。足場のない空中へカメラを置く既存プラットフォーマー画角はカット候補から除外される。動的・落下・移動足場、ジャンプ中の自由カメラ追従、重層マップでの同じXZ上下階選択、任意のゲーム固有3D物理、透明化、動的障害物の遮蔽検査は未対応。今回の接続は接地時のみ矩形カメラ、空中で元カメラへ戻し、脚本化された動的シーンを静的保証としない。手動で世界の代表範囲を設定するUIが必要な別マップもある。ユーザー自身のmap geometry、player/camera hooks、適切なlayer予約、ground/LOS/身体寸法のcallbackが前提。

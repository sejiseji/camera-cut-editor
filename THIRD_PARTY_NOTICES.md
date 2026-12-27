# External tools / 外部ツール

The initial distribution is source code only. Users install these tools separately. The project does not redistribute their executable files, engine export templates, codecs, or bundled third-party libraries.

初回配布はソースコードのみです。以下のツールは利用者自身が別途インストールします。実行ファイル、エンジンのエクスポートテンプレート、コーデック、依存ライブラリのバイナリは同梱しません。

| Tool | Role | Upstream license information |
| --- | --- | --- |
| Godot Engine 4.8 | Map and camera editor, sample game | [MIT and third-party notices](https://godotengine.org/license/) |
| Python 3 | Setup, CLI, and export helpers | [Python license](https://docs.python.org/3/license.html) |
| Lean 4.19 | Structural validation for verified exports | [Apache-2.0 (Lean source)](https://github.com/leanprover/lean4/blob/v4.19.0/LICENSE) |
| FFmpeg (optional) | Local MP4 encoding as a separate process | [LGPL/GPL depending on build configuration](https://ffmpeg.org/legal.html) |
| Apple Swift/AVFoundation (optional, macOS) | Alternative local MP4 encoder | [Apple developer documentation](https://developer.apple.com/av-foundation/) |

The optional native boundary accelerator is not required: the GDScript implementation remains available. A distribution that includes Rust dependencies, Godot binaries, or codecs needs a separate dependency and licensing review. No patent clearance or guarantee of compatibility with any other project's license is implied.

本体のソースコードは[MITライセンス](LICENSE)です。この一覧は外部ツールの情報であり、それらの再配布を許諾するものではありません。

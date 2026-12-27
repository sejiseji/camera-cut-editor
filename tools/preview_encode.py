#!/usr/bin/env python3
"""Local, silent preview encoder. Inputs are our own bounded JPEG capture slots."""
import argparse
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

FPS = 20
WIDTH, HEIGHT = 640, 360
MAX_FRAMES = 1200

def ffmpeg_path():
    explicit = os.environ.get("KAMITO_PREVIEW_FFMPEG")
    if explicit:
        p = Path(explicit).expanduser()
        return str(p) if p.is_file() and os.access(p, os.X_OK) else None
    return shutil.which("ffmpeg") or next((p for p in ("/opt/homebrew/bin/ffmpeg", "/usr/local/bin/ffmpeg") if os.access(p, os.X_OK)), None)

def fill_slots(folder: Path, sequence: Path, total: int):
    if not 1 <= total <= MAX_FRAMES:
        raise ValueError("録画フレーム数が範囲外です")
    available = {}
    for p in folder.glob("frame_*.jpg"):
        if p.is_symlink() or not p.is_file() or p.stat().st_size == 0:
            raise ValueError("録画フレームが不正です")
        stem = p.stem.removeprefix("frame_")
        if not stem.isdigit() or len(stem) != 6:
            raise ValueError("録画フレーム番号が不正です")
        index = int(stem)
        if not 0 <= index < total:
            raise ValueError("録画フレーム番号が範囲外です")
        available[index] = p
    if not available:
        raise ValueError("有効なフレームがありません")
    original_count = len(available)
    last = available[min(available)]
    # Stopped render/encoder backpressure never speeds up the video clock:
    # fill missed slots with the latest actual image (or first image at start).
    for i in range(total):
        if i in available:
            last = available[i]
        new = sequence / f"frame_{i:06d}.jpg"
        try:
            os.link(last, new)
        except OSError:
            shutil.copyfile(last, new)
    return original_count

def run(args):
    return subprocess.run(args, check=True, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, timeout=180)

def encode(folder: Path, output: Path, total: int):
    if not folder.is_dir() or not output.is_absolute() or output.suffix.lower() != ".mp4" or not output.parent.is_dir():
        raise ValueError("保存先は存在するフォルダ内のMP4ファイルにしてください")
    if output.exists() or output.is_symlink():
        raise FileExistsError("既存ファイルは上書きしません。新しい名前を選択してください")
    ffmpeg = ffmpeg_path()
    # Render privately within the destination directory, then publish without
    # overwriting even if a file appears while encoding.
    with tempfile.TemporaryDirectory(prefix=".kamito-preview-", dir=output.parent) as td:
        rendered = Path(td) / "preview.mp4"
        sequence = Path(td) / "frames"
        sequence.mkdir()
        captured = fill_slots(folder, sequence, total)
        if ffmpeg:
            run([ffmpeg, "-nostdin", "-hide_banner", "-loglevel", "error", "-n",
                 "-framerate", str(FPS), "-i", str(sequence / "frame_%06d.jpg"),
                 "-frames:v", str(total), "-an", "-c:v", "libx264",
                 "-vf", "scale=in_color_matrix=bt601:out_color_matrix=bt709:out_range=tv",
                 "-pix_fmt", "yuv420p", "-colorspace", "bt709", "-color_primaries", "bt709",
                 "-color_trc", "iec61966-2-1", "-movflags", "+faststart", str(rendered)])
            backend = "FFmpeg"
        elif sys.platform == "darwin" and shutil.which("swiftc"):
            source = Path(__file__).with_name("EncodePreview.swift")
            helper = Path(td) / "encode"
            run([shutil.which("swiftc"), "-O", str(source), "-o", str(helper)])
            run([str(helper), str(sequence), str(rendered), str(total)])
            backend = "AVFoundation"
        else:
            raise RuntimeError("FFmpegが見つかりません。FFmpegをインストールして再試行してください")
        if not rendered.is_file() or rendered.stat().st_size < 1024:
            raise RuntimeError("MP4が生成されませんでした")
        try:
            os.link(rendered, output)
        except FileExistsError:
            raise FileExistsError("既存ファイルは上書きしません")
        except OSError:
            # Non-hardlink filesystem: exclusive create protects existing data.
            created = False
            try:
                with output.open("xb") as dest:
                    created = True
                    with rendered.open("rb") as source:
                        shutil.copyfileobj(source, dest)
            except Exception:
                if created:
                    output.unlink(missing_ok=True)
                raise
    print(f"MP4保存完了: {total/FPS:.2f}秒 / {FPS}fps / {WIDTH}×{HEIGHT} / 無音 / {backend} / 捕捉{captured}・保持{total-captured}フレーム")

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("folder", type=Path)
    ap.add_argument("output", type=Path)
    ap.add_argument("frames", type=int)
    a = ap.parse_args()
    try:
        encode(a.folder, a.output, a.frames)
        return 0
    except subprocess.CalledProcessError as exc:
        print("MP4生成に失敗しました: " + (exc.stderr or str(exc))[-1200:], file=sys.stderr)
    except (OSError, ValueError, RuntimeError, subprocess.TimeoutExpired) as exc:
        print(str(exc), file=sys.stderr)
    return 1

if __name__ == "__main__":
    sys.exit(main())

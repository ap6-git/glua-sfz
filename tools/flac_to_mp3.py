#!/usr/bin/env python3
"""Recursively convert FLAC samples to Workshop-ready 44.1 kHz MP3 files."""

from __future__ import annotations

import argparse
import shutil
import subprocess
import sys
from pathlib import Path


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Convert every .flac file under a folder to a matching .mp3 file."
    )
    parser.add_argument("input_directory", type=Path, help="Folder containing FLAC samples")
    parser.add_argument(
        "output_directory",
        type=Path,
        nargs="?",
        help="Destination root (defaults to <input-folder>_mp3 beside the input folder)",
    )
    parser.add_argument(
        "--bitrate",
        default="192k",
        help="MP3 CBR bitrate (default: 192k; examples: 160k, 192k, 256k)",
    )
    parser.add_argument("--overwrite", action="store_true", help="Replace existing MP3 files")
    args = parser.parse_args()

    input_root = args.input_directory.expanduser().resolve()
    if not input_root.is_dir():
        parser.error(f"Input directory does not exist: {input_root}")

    ffmpeg = shutil.which("ffmpeg")
    if not ffmpeg:
        print("ERROR: ffmpeg was not found. Install FFmpeg and ensure ffmpeg is on PATH.", file=sys.stderr)
        return 2

    output_root = (
        args.output_directory.expanduser().resolve()
        if args.output_directory
        else input_root.with_name(input_root.name + "_mp3")
    )

    sources = sorted(
        path for path in input_root.rglob("*")
        if path.is_file() and path.suffix.lower() == ".flac"
    )
    if not sources:
        print(f"No FLAC files found under: {input_root}")
        return 0

    print(f"Converting {len(sources)} FLAC file(s) to 44.1 kHz MP3 at {args.bitrate}.")
    succeeded = 0
    skipped = 0
    failed = 0

    for source in sources:
        relative = source.relative_to(input_root).with_suffix(".mp3")
        destination = output_root / relative
        destination.parent.mkdir(parents=True, exist_ok=True)

        if destination.exists() and not args.overwrite:
            print(f"SKIP  {relative} (already exists; pass --overwrite to replace)")
            skipped += 1
            continue

        command = [
            ffmpeg,
            "-hide_banner",
            "-loglevel", "error",
            "-nostdin",
            "-y" if args.overwrite else "-n",
            "-i", str(source),
            "-map", "0:a:0",
            "-vn",
            "-ar", "44100",
            "-c:a", "libmp3lame",
            "-b:a", args.bitrate,
            "-map_metadata", "0",
            "-id3v2_version", "3",
            str(destination),
        ]
        result = subprocess.run(command, check=False)
        if result.returncode == 0 and destination.is_file() and destination.stat().st_size > 0:
            print(f"OK    {relative}")
            succeeded += 1
        else:
            print(f"FAIL  {source}", file=sys.stderr)
            failed += 1
            if destination.exists() and destination.stat().st_size == 0:
                destination.unlink()

    print(f"Finished: {succeeded} converted, {skipped} skipped, {failed} failed.")
    print(f"Output: {output_root}")
    return 1 if failed else 0


if __name__ == "__main__":
    raise SystemExit(main())

#!/usr/bin/env bash
set -euo pipefail

if [[ $# -ne 2 ]]; then
    echo "Usage: $0 INPUT_DIRECTORY OUTPUT_DIRECTORY" >&2
    exit 2
fi

input_dir="$(realpath "$1")"
output_dir="$2"
mkdir -p "$output_dir"

if ! command -v ffmpeg >/dev/null 2>&1; then
    echo "ffmpeg is required but was not found in PATH." >&2
    exit 1
fi

converted=0
while IFS= read -r -d '' source_file; do
    relative_path="${source_file#"$input_dir"/}"
    destination_file="$output_dir/${relative_path%.*}.wav"
    mkdir -p "$(dirname "$destination_file")"

    ffmpeg -hide_banner -loglevel error -nostdin -y \
        -i "$source_file" \
        -ar 44100 -acodec pcm_s16le \
        "$destination_file"

    ((converted += 1))
done < <(find "$input_dir" -type f -iname '*.flac' -print0)

echo "Converted $converted FLAC file(s) to 44.1 kHz 16-bit PCM WAV."

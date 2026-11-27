#!/usr/bin/env bash
set -euo pipefail

if [[ $# -ne 2 ]]; then
    echo "Usage: $0 INPUT_SOUNDFONT_DIRECTORY OUTPUT_SOUNDFONT_DIRECTORY" >&2
    exit 2
fi

input_dir="$(realpath "$1")"
output_arg="$2"
mkdir -p "$output_arg"
output_dir="$(realpath "$output_arg")"

case "$output_dir/" in
    "$input_dir/"*)
        echo "Output directory must not be inside the input directory." >&2
        exit 2
        ;;
esac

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
        -i "$source_file" -map 0:a:0 -vn -map_metadata -1 \
        -ac 1 -ar 44100 -c:a pcm_s16le \
        "$destination_file"

    ((converted += 1))
done < <(find "$input_dir" -type f \( -iname '*.wav' -o -iname '*.flac' \) -print0)

echo "Converted $converted audio file(s) to mono, 44.1 kHz, 16-bit PCM WAV in: $output_dir"

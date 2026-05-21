#!/usr/bin/env bash
# list_target_files.sh
# 指定フォルダ内のファイルを CSV(CP932) で出力する。
#
# 使い方:
#   ./list_target_files.sh <target_dir> [output_csv] [placeholder]
#     target_dir  : 探索対象フォルダ (必須)
#     output_csv  : 出力 CSV ファイル名 (省略時: files.csv)
#     placeholder : 検索プレースホルダ文字列 (省略時: AAAA)
#
# 対象ファイル:
#   - ファイル名に <placeholder> を含むもの
#   - ファイル名に [A-Z][0-9]-[A-Z][0-9][0-9]_ を含むもの
# 除外:
#   - パス中に "old" (大小区別なし) のディレクトリを含むもの
#
# CSV 仕様:
#   - パスは / で分割して各列に展開する
#     例: /Users/foo/bar/baz.txt -> Users,foo,bar,baz.txt
#   - ファイル名は CSV 上だけ最初のマッチ位置から表示する
#     例: prefix_AAAA_suffix.txt -> AAAA_suffix.txt
#   - ファイル名列を揃えるため、階層が浅い行はディレクトリ列とファイル名列の間に
#     空セルを挟む (全行で最大階層に揃える)
#   - 文字コードは CP932、改行は CRLF (Windows 想定)

set -euo pipefail

TARGET_DIR="${1:-}"
OUTPUT_FILE="${2:-files.csv}"
PLACEHOLDER="${3:-AAAA}"

if [ -z "$TARGET_DIR" ]; then
    echo "Usage: $0 <target_dir> [output_csv] [placeholder]" >&2
    exit 1
fi

if [ ! -d "$TARGET_DIR" ]; then
    echo "Error: directory not found: $TARGET_DIR" >&2
    exit 1
fi

REGEX_PATTERN='[A-Z][0-9]-[A-Z][0-9][0-9]_'

# CSV のフィールドエスケープ (RFC 4180 準拠)
csv_escape() {
    local s="$1"
    if [[ "$s" == *,* || "$s" == *\"* || "$s" == *$'\n'* || "$s" == *$'\r'* ]]; then
        s="${s//\"/\"\"}"
        printf '"%s"' "$s"
    else
        printf '%s' "$s"
    fi
}

TMP_FILE="$(mktemp)"
trap 'rm -f "$TMP_FILE"' EXIT

# 1パス目: 対象ファイルを抽出し、ディレクトリ列(CSV化済) と ファイル名列(CSV化済) を
# 別々の配列に貯める。各行のディレクトリ列数も記録して最大値を求める。
declare -a row_dir_csv=()
declare -a row_name_csv=()
declare -a row_dir_count=()
max_depth=0

while IFS= read -r -d '' filepath; do
    filename="$(basename "$filepath")"
    dirpath="$(dirname "$filepath")"

    display_name=""

    if [[ "$filename" == *"${PLACEHOLDER}"* ]]; then
        # placeholder より前の部分を取り除く (最初の出現位置で切る)
        prefix="${filename%%${PLACEHOLDER}*}"
        display_name="${filename:${#prefix}}"
    elif [[ "$filename" =~ $REGEX_PATTERN ]]; then
        match="${BASH_REMATCH[0]}"
        prefix="${filename%%${match}*}"
        display_name="${filename:${#prefix}}"
    else
        continue
    fi

    # 先頭の / を取り除いてから / で列に分割
    rel="${dirpath#/}"
    IFS='/' read -r -a parts <<< "$rel"

    dir_csv=""
    for p in "${parts[@]}"; do
        if [ -z "$dir_csv" ]; then
            dir_csv="$(csv_escape "$p")"
        else
            dir_csv="${dir_csv},$(csv_escape "$p")"
        fi
    done

    row_dir_csv+=("$dir_csv")
    row_name_csv+=("$(csv_escape "$display_name")")
    row_dir_count+=("${#parts[@]}")

    if (( ${#parts[@]} > max_depth )); then
        max_depth=${#parts[@]}
    fi
done < <(find "$TARGET_DIR" -type d -iname 'old' -prune -o -type f -print0)

# 2パス目: ディレクトリ列を最大階層に合わせて空セルでパディングし、
# 末尾にファイル名列を追加して出力する。
for i in "${!row_dir_csv[@]}"; do
    pad=$(( max_depth - row_dir_count[i] ))
    padding=""
    for (( j=0; j<pad; j++ )); do
        padding="${padding},"
    done
    printf '%s%s,%s\r\n' "${row_dir_csv[i]}" "$padding" "${row_name_csv[i]}" >> "$TMP_FILE"
done

# UTF-8 -> CP932 変換
iconv -f UTF-8 -t CP932 "$TMP_FILE" > "$OUTPUT_FILE"

echo "Output written: $OUTPUT_FILE"

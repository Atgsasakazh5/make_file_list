# list_target_files.sh

指定フォルダ内のファイルを再帰的に走査し、命名規則に合致するファイルのみを CSV (CP932) に出力するスクリプトです。

## 動作環境

- Windows: Git Bash (MSYS2 / MinGW)
- macOS: bash / zsh (開発・検証用)

`find` / `iconv` / `bash` が使える環境であれば動作します。

## 使い方

```bash
./list_target_files.sh <target_dir> [output_csv] [placeholder]
```

| 引数 | 必須 | 説明 | デフォルト |
|---|---|---|---|
| `target_dir` | ◯ | 探索対象フォルダ | - |
| `output_csv` | - | 出力する CSV ファイル名 | `files.csv` |
| `placeholder` | - | 検索プレースホルダ文字列 | `AAAA` |

### 実行例

**Windows (Git Bash)**
```bash
./list_target_files.sh /c/work/target
./list_target_files.sh /c/work/target result.csv
./list_target_files.sh /c/work/target result.csv BBBB
```

**Mac**
```bash
./list_target_files.sh /Users/yourname/Desktop/work
./list_target_files.sh ./relative/path result.csv
```

実行後、カレントディレクトリに CSV が生成されます。

```
Output written: files.csv
```

## 仕様

### 対象ファイル

以下のいずれかを満たすファイルが CSV に出力されます。

1. ファイル名に **プレースホルダ文字列**(デフォルト `AAAA`)を含む
2. ファイル名に **`[A-Z][0-9]-[A-Z][0-9][0-9]_`** に合致する箇所を含む
   - 例: `A1-B23_`, `C9-Z00_` など

### 除外ファイル

- パス上に `old` (大文字小文字を区別しない) ディレクトリを含むファイル
  - 例: `target/old/foo.txt`, `target/sub/Old/bar.txt` などはすべて除外
- 上記の命名規則のいずれにも合致しないファイル

### CSV の出力フォーマット

#### パスの展開

ファイルのフルパスを `/` で分割し、各要素を CSV の列として展開します。先頭の `/` は除去します。

```
/Users/sasakikazuki/Desktop/work/sample.txt
↓
Users,sasakikazuki,Desktop,work,sample.txt
```

Windows (Git Bash) では `/c/work/sample.txt` のような形式になるため、CSV では `c,work,sample.txt` のようにドライブレターも 1 列目に入ります。

#### ファイル名の並び替え

CSV 上のファイル名表記のみ、マッチ位置から始まるように整形します。**実ファイルのリネームは行いません。**

- プレースホルダを含む場合: 最初の出現位置より前を削除
  ```
  prefix_AAAA_suffix.txt  →  AAAA_suffix.txt
  ```
- プレースホルダを含まず正規表現に合致する場合: マッチ位置より前を削除
  ```
  foo_A1-B23_data.csv  →  A1-B23_data.csv
  ```

#### ファイル名列の揃え

全行で **ファイル名が同じ列に来るように**、階層が浅い行はディレクトリ列とファイル名列の間に空セルを挟みます。最大階層に揃えるため、すべての行の列数は同じになります。

例 (最大階層が `testdir/sub/deep/...` の 3 階層の場合):
```
testdir,sub,deep,AAAA_file.txt
testdir,sub,,AAAA_after.md
testdir,sub,,C9-Z00_report.xlsx
testdir,,,AAAA_suffix.txt
testdir,,,A1-B23_data.csv
```

→ Excel で開くと一番右の列にファイル名が縦に揃って並びます。

#### 文字コード・改行

- 文字コード: **CP932** (Shift_JIS、Windows の Excel で文字化けしない)
- 改行コード: **CRLF** (Windows 標準)

#### CSV エスケープ

ファイル名やパスに `,` `"` 改行を含む場合は RFC 4180 に従ってダブルクォートで括ります。

## 出力例

以下のようなフォルダ構成のとき:

```
work/
├── prefix_AAAA_suffix.txt
├── AAAA_top.txt
├── foo_A1-B23_data.csv
├── no_match.txt              ← 対象外
├── sub/
│   ├── before_AAAA_after.md
│   ├── C9-Z00_report.xlsx
│   └── random.dat            ← 対象外
└── old/
    └── skipped_AAAA.txt      ← oldフォルダなので対象外
```

`./list_target_files.sh ./work` を実行すると次のような CSV が生成されます (改行は CRLF, 文字コードは CP932)。最大階層 (この例では `work/sub/...` の 2 階層) に合わせて空セルが挟まり、ファイル名列が右端に揃います:

```
work,,AAAA_top.txt
work,,AAAA_suffix.txt
work,,A1-B23_data.csv
work,sub,AAAA_after.md
work,sub,C9-Z00_report.xlsx
```

## 動作の流れ

1. `find` で `old` ディレクトリ配下を除外しつつ全ファイルを列挙
2. 各ファイル名がプレースホルダ or 正規表現にマッチするか判定
3. マッチしたファイルについて、ファイル名を「マッチ位置から始まる形」に整形
4. パスを `/` で分割し、ディレクトリ列とファイル名列を内部配列に蓄積 (最大階層も記録)
5. 最大階層に合わせて空セルでパディングしながら、UTF-8 で一時ファイルへ書き出し
6. `iconv` で CP932 に変換して最終出力

## トラブルシューティング

| 症状 | 対処 |
|---|---|
| `command not found: iconv` | Git Bash 標準で含まれます。WSL の場合は `sudo apt install libc-bin` などで導入 |
| 出力が空 | 対象フォルダ内に命名規則に合致するファイルがない可能性。`find <dir> -type f` で確認 |
| 一部の文字が `?` や欠落になる | CP932 で表現できない文字 (絵文字、ハングル等)。`iconv -f UTF-8 -t CP932//IGNORE` などへの変更を検討 |
| Excel で開くと文字化け | 出力ファイルが CP932 で保存されているか確認。テキストエディタで開いて文字コード表示を確認 |

## ライセンス

社内利用想定。自由に改変してください。

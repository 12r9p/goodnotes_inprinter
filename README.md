# GoodNotes Inprinter

Finder の右クリックメニュー（クイックアクション）やプレビュー.app の共有メニューから PDF を渡すだけで、**A3 9枚（3×3）** または **A3 16枚（4×4）** に N-up 製版し、**ダウンロードフォルダへの保存** または **macOS 共有メニュー** での送信ができる macOS 常駐ツールです。

## 主な機能

- **Finder 右クリックメニュー連携**: PDF を右クリック →「クイックアクション」→「A3製版 (GoodNotes Inprinter)」から即起動
- **プレビュー.app 共有メニュー連携**: プレビュー.app で開いている PDF の「共有」ボタン →「A3製版 (GoodNotes Inprinter)」から即起動（Share Extension）
- **A3 9面付け / 16面付け（N-up）**: 複数ページの PDF を順に 3×3 または 4×4 で配置（10ページ目／17ページ目以降は自動で次シートへ）
- **元の縦横比・向きを継承**: 入力 PDF が縦なら A3 縦、横なら A3 横で出力し、各ページの縦横比を維持したまま配置（枠線なし）
- **2種類の出力方法**:
  - ダウンロードフォルダ (`~/Downloads`) に保存（例: `note_A3_9up.pdf`）
  - macOS 共有メニューを開く（AirDrop・メール・プリントなど）
- **ログイン時の自動起動**: メニューバーからワンクリックでオン／オフ可能（`SMAppService`）
- **GitHub Releases 経由のワンクリック更新**: メニューバーの「アップデートを確認…」から最新 Release を確認し、新版があれば自動でダウンロード・差し替え・再起動

## インストール

### 1. リリースからインストール
[GitHub Releases](https://github.com/12r9p/goodnotes_inprinter/releases/latest) から `GoodNotesInprinter.app.zip` をダウンロードして解凍し、`GoodNotes Inprinter.app` を `/Applications` へ移動して起動してください。
初回起動時に Finder 右クリックメニュー（クイックアクション）が自動登録されます。

### 2. ローカルでビルドしてインストール
```bash
chmod +x scripts/build_app.sh scripts/install.sh
./scripts/install.sh 1.0.0
```

## 余白の調整（コード側）

余白・セル間隔は [Sources/ImpositionCore/Config.swift](Sources/ImpositionCore/Config.swift) の `ImpositionConfig` で調整できます。

```swift
public enum ImpositionConfig {
    /// 用紙外側の余白 (mm)
    public static let outerMarginMM: CGFloat = 5.0

    /// 各ページ（セル）同士の間隔 (mm)
    public static let cellSpacingMM: CGFloat = 2.0
}
```

## GitHub 経由でのリリース・更新手順

コードを変更したあと、タグを push するだけで GitHub Actions が自動的に `.app` をビルドし、GitHub Release を作成します。

```bash
git add .
git commit -m "余白を調整"
git tag v1.0.1
git push origin main --tags
```

Release が公開されると、アプリ側のメニューバー「**アップデートを確認…**」を押すだけで最新版へ自動更新されます。

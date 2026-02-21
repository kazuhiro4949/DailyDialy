# バグレポート: バックグラウンド復帰時にエディタースクロール位置が先頭に戻る問題

## 現象

バックグラウンドから復帰すると、エディターのスクロール位置が強制的に先頭（最上部）にリセットされる。

## 原因

複数の処理が連鎖して発生する。

### 連鎖の全体像

```
scenePhase → .active
    └─ moveToToday()
          ├─ selectToday()
          │     ├─ selectedDate が更新される
          │     │     └─ onChange(of: selectedDate) → applyNavigationTitleColor()  ← (A)
          │     └─ refreshFiles() → selectedFileURL が更新される
          │           └─ onChange(of: selectedFileURL) → loadSelectedFile()
          │                 └─ editorText が更新される
          │                       └─ updateUIView: uiView.text = text  ← (B)
          └─ applyNavigationTitleColor()  ← (A) と同じ処理
```

---

### 根本原因 A：`navigationRefreshToken` による NavigationStack の全破棄・再生成

**ContentView.swift 318-320行：**
```swift
private func applyNavigationTitleColor() {
    // ... UINavigationBar.appearance() の設定 ...
    DispatchQueue.main.async {
        navigationRefreshToken = UUID()  // ← 毎回新しい UUID を生成
    }
}
```

**ContentView.swift 263行：**
```swift
NavigationStack { ... }
    .id(navigationRefreshToken)  // ← UUID が変わるたびに View 全体を再生成
```

`.id()` に異なる値が渡されると SwiftUI はその View を破棄して作り直します。
`navigationRefreshToken` が変わるたびに `NavigationStack` 配下の `EditorTextView` ごと
作り直されるため、`makeUIView` から新しい `UITextView` が生成され、スクロール位置は 0 になります。

`applyNavigationTitleColor()` は以下の複数箇所から呼ばれており、バックグラウンド復帰時には
必ず 1 回以上実行されます：

| 呼び出し元 | タイミング |
|---|---|
| `moveToToday()` | `scenePhase == .active` のたびに直接呼ぶ |
| `onChange(of: selectedDate)` | `selectToday()` で `selectedDate` が変化するたびに呼ぶ |
| `onChange(of: editorTextColor)` 等 | 設定変更時 |

---

### 根本原因 B：`uiView.text = text` によるスクロールリセット

**EditorTextView.swift 34-36行：**
```swift
func updateUIView(_ uiView: UITextView, context: Context) {
    if uiView.text != text {
        uiView.text = text  // ← UITextView の .text を直接セットするとスクロール位置が 0 にリセットされる
    }
    ...
}
```

`UITextView` は `.text` プロパティに代入すると `contentOffset` を `(0, 0)` にリセットする
UIKit の仕様があります。バックグラウンド復帰時に `loadSelectedFile()` が実行されて
`editorText` が更新されると、この処理が走ります。

ただし、原因 A の View 全破棄が先に起きるため、実質的な主犯は **原因 A** です。

---

## まとめ

| # | 原因 | 場所 | 影響 |
|---|------|------|------|
| A（主） | `navigationRefreshToken = UUID()` で NavigationStack 全体を再生成 | `applyNavigationTitleColor()` / `.id(navigationRefreshToken)` | EditorTextView が毎回作り直されスクロール位置が消える |
| B（副） | `uiView.text = text` が UITextView のスクロール位置をリセット | `EditorTextView.updateUIView` | テキスト更新のたびにスクロール位置が 0 に戻る |

---

## 修正の方向性

### 原因 A の修正

`navigationRefreshToken` の用途はナビゲーションバーの色更新のみです。
ナビゲーションバーの `UIAppearance` はグローバルに適用されるため、
View を再生成しなくても反映されます（`setNeedsDisplay` や `layoutIfNeeded` で十分）。
`.id(navigationRefreshToken)` を削除し、`navigationRefreshToken` の仕組みを廃止することで
View の不要な再生成を防げます。

### 原因 B の修正

`uiView.text = text` の代わりに `textStorage` 経由で差分更新するか、
セット後に `contentOffset` を復元する処理を追加します：

```swift
if uiView.text != text {
    let offset = uiView.contentOffset  // セット前に保存
    uiView.text = text
    uiView.contentOffset = offset      // セット後に復元
}
```

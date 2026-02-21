# バグレポート: 前日から本日に進めない問題

## 現象

**再現手順:**
1. 日付が変わってアプリを開く
2. 本日の日付が開く
3. 前日に戻る（← ボタン）
4. 本日に進む（→ ボタン）→ **進むことができない**

## 原因

`DiaryState.swift` の `goToNextDay` メソッド（105-117行目）における日付比較のロジックに問題があります。

### 問題のコード

```swift
func goToNextDay(spaceURL: URL?, accessURL: URL? = nil) {
    guard let next = Calendar.current.date(byAdding: .day, value: 1, to: selectedDate) else {
        return
    }
    let today = Calendar.current.startOfDay(for: Date())
    guard next <= today else {  // ← ここが問題
        return
    }
    selectedDate = next
    ...
}
```

### なぜ発生するか

1. **`next` の計算**: `date(byAdding: .day, value: 1, to: selectedDate)` は `selectedDate` の**時刻をそのまま保持**して1日加算します。
2. **`today` の値**: `startOfDay(for: Date())` は本日の**0時00分**を返します。

**具体例（2月21日 10:00 にアプリを開いた場合）:**

| ステップ | selectedDate | 説明 |
|---------|--------------|------|
| 1. アプリ起動 | 2/21 10:00 | 本日の現在時刻 |
| 2. 前日に戻る | 2/20 10:00 | 1日減算（時刻は同じ） |
| 3. 翌日に進む | - | next = 2/21 10:00 | today = 2/21 00:00 |

比較: `next <= today` → `2/21 10:00 <= 2/21 00:00` → **false**

`next` が今日の10時、`today` が今日の0時なので、`next > today` となりガードが発動し、関数が早期リターンして日付が更新されません。

### 比較の不整合

- **ContentView.swift** の「翌日」ボタンの `disabled` 条件（259行目）では、`startOfDay` を使って日付のみで比較しています:
  ```swift
  .disabled(Calendar.current.startOfDay(for: diaryState.selectedDate) >= Calendar.current.startOfDay(for: Date()))
  ```
  このため、前日にいる間はボタンは有効に見えます。

- 一方、`goToNextDay` 内では時刻付きの `next` と 0時の `today` を比較しているため、ロジックが食い違っています。

## 修正案

`goToNextDay` 内の比較を、**日付（日単位）で行う**ように変更します。

```swift
func goToNextDay(spaceURL: URL?, accessURL: URL? = nil) {
    guard let next = Calendar.current.date(byAdding: .day, value: 1, to: selectedDate) else {
        return
    }
    let todayStart = Calendar.current.startOfDay(for: Date())
    let nextStart = Calendar.current.startOfDay(for: next)
    guard nextStart <= todayStart else {
        return
    }
    selectedDate = next
    persistSelectedDate()
    refreshFiles(in: spaceURL, accessURL: accessURL, createIfMissing: false)
}
```

`next` と `today` の両方を `startOfDay` で正規化することで、日付のみで比較され、前日から本日へ正しく進めるようになります。

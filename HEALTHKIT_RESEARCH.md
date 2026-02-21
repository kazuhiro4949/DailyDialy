# HealthKit による日付指定データ取得の調査レポート

## 結論：**可能です**

エディターで開いている日付のヘルスケアデータを、HealthKit を使って直接取得できます。

---

## 実装方法

### 1. 日付範囲の指定

```swift
let selectedDate = diaryState.selectedDate  // エディターで開いている日付
let startDate = Calendar.current.startOfDay(for: selectedDate)
let endDate = Calendar.current.date(byAdding: .day, value: 1, to: startDate)!

let predicate = HKQuery.predicateForSamples(withStart: startDate, end: endDate, options: .strictStartDate)
```

### 2. 歩数取得の例（HKSampleQuery）

```swift
let stepType = HKQuantityType.quantityType(forIdentifier: .stepCount)!
let query = HKSampleQuery(
    sampleType: stepType,
    predicate: predicate,
    limit: HKObjectQueryNoLimit,
    sortDescriptors: [NSSortDescriptor(key: HKSampleSortIdentifierEndDate, ascending: true)],
    resultsHandler: { _, results, error in
        if let samples = results as? [HKQuantitySample] {
            for sample in samples {
                let steps = sample.quantity.doubleValue(for: HKUnit.count())
                print("\(sample.endDate): \(steps) 歩")
            }
        }
    }
)
healthStore.execute(query)
```

### 3. 日単位の集計（HKStatisticsQuery）

```swift
let stepType = HKQuantityType.quantityType(forIdentifier: .stepCount)!
let query = HKStatisticsQuery(
    quantityType: stepType,
    quantitySamplePredicate: predicate,
    options: .cumulativeSum
) { _, result, error in
    guard let result = result, let sum = result.sumQuantity() else { return }
    let steps = sum.doubleValue(for: HKUnit.count())
    print("合計歩数: \(steps)")
}
healthStore.execute(query)
```

---

## 取得可能な主なデータ

| カテゴリ | データ型 | 識別子例 |
|---------|---------|----------|
| アクティビティ | HKQuantityType | `.stepCount`（歩数）, `.distanceWalkingRunning`（歩行距離） |
| 心臓 | HKQuantityType | `.heartRate`（心拍数） |
| 睡眠 | HKCategoryType | `.sleepAnalysis`（睡眠分析） |
| 身体 | HKQuantityType | `.bodyMass`（体重）, `.height`（身長） |
| ワークアウト | HKWorkoutType | 運動の種類・継続時間・距離など |

---

## 必要な設定

### 1. Xcode Capability

- `Signing & Capabilities` → `+ Capability` → `HealthKit` を追加

### 2. Info.plist

```xml
<key>NSHealthShareUsageDescription</key>
<string>日記にその日の歩数や睡眠データを表示するために使用します</string>
<key>NSHealthUpdateUsageDescription</key>
<string>日記アプリでは使用しません（読み取りのみ）</string>
```

※ 読み取りのみでも両方のキーが必要です（App Store 審査のため）。

### 3. 権限リクエスト

```swift
guard HKHealthStore.isHealthDataAvailable() else { return }

let typesToRead: Set<HKObjectType> = [
    HKQuantityType.quantityType(forIdentifier: .stepCount)!,
    HKQuantityType.quantityType(forIdentifier: .heartRate)!,
    HKCategoryType.categoryType(forIdentifier: .sleepAnalysis)!
]

healthStore.requestAuthorization(toShare: nil, read: typesToRead) { success, error in
    guard success else { return }
    // 読み取り開始
}
```

---

## デバイス対応

- **iPhone**: フルサポート
- **iPad**: iPadOS 18 以降でヘルスケアアプリが利用可能。`HKHealthStore.isHealthDataAvailable()` で事前に利用可否を確認する必要があります。

---

## 参考リンク

- [HealthKit Framework - Apple Developer](https://developer.apple.com/documentation/healthkit)
- [HealthKitを使ってAppleデバイス向け健康管理アプリ開発を始める方法](https://techblog.technology-doctor.com/entry/2024/10/25/131137)
- [【iOS】HealthKitでの１ヶ月間の歩数を取得する](https://zenn.dev/muranaka/articles/1_824dac56154f51)

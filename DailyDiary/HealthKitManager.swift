//
//  HealthKitManager.swift
//  DailyDiary
//

import Foundation
import HealthKit

enum HealthKitError: Error {
    case unavailable
    case noData

    var message: String {
        switch self {
        case .unavailable: return "ヘルスケアデータは利用できません"
        case .noData: return "ヘルスケアデータがありません"
        }
    }
}

@MainActor
final class HealthKitManager {
    static let shared = HealthKitManager()
    private let store = HKHealthStore()

    private init() {}

    var isAvailable: Bool {
        HKHealthStore.isHealthDataAvailable()
    }

    func requestAuthorization() async throws {
        guard isAvailable else { return }

        let typesToRead: Set<HKObjectType> = [
            HKQuantityType.quantityType(forIdentifier: .stepCount)!,
            HKQuantityType.quantityType(forIdentifier: .heartRate)!,
            HKCategoryType.categoryType(forIdentifier: .sleepAnalysis)!,
        ]

        try await store.requestAuthorization(toShare: [], read: typesToRead)
    }

    func fetchHealthData(for date: Date) async -> Result<[String], HealthKitError> {
        guard isAvailable else {
            return .failure(.unavailable)
        }

        let startDate = Calendar.current.startOfDay(for: date)
        guard let endDate = Calendar.current.date(byAdding: .day, value: 1, to: startDate) else {
            return .failure(.noData)
        }
        let predicate = HKQuery.predicateForSamples(withStart: startDate, end: endDate, options: .strictStartDate)

        var lines: [String] = []

        // 歩数
        if let steps = await fetchStepCount(predicate: predicate) {
            let formatter = NumberFormatter()
            formatter.numberStyle = .decimal
            let formatted = formatter.string(from: NSNumber(value: steps)) ?? "\(Int(steps))"
            lines.append("🚶 歩数: \(formatted)")
        }

        // 心拍数（平均）
        if let heartRate = await fetchAverageHeartRate(predicate: predicate) {
            lines.append("❤️ 心拍数: \(Int(heartRate)) bpm（平均）")
        }

        // 睡眠
        if let sleep = await fetchSleepDuration(predicate: predicate) {
            let hours = Int(sleep) / 3600
            let minutes = (Int(sleep) % 3600) / 60
            if hours > 0 || minutes > 0 {
                lines.append("🛏️ 睡眠: \(hours)時間\(minutes)分")
            }
        }

        if lines.isEmpty {
            return .failure(.noData)
        }

        return .success(lines)
    }

    private func fetchStepCount(predicate: NSPredicate) async -> Double? {
        guard let stepType = HKQuantityType.quantityType(forIdentifier: .stepCount) else { return nil }

        return await withCheckedContinuation { continuation in
            let query = HKStatisticsQuery(
                quantityType: stepType,
                quantitySamplePredicate: predicate,
                options: .cumulativeSum
            ) { _, result, _ in
                let sum = result?.sumQuantity()?.doubleValue(for: HKUnit.count())
                continuation.resume(returning: sum)
            }
            store.execute(query)
        }
    }

    private func fetchAverageHeartRate(predicate: NSPredicate) async -> Double? {
        guard let heartType = HKQuantityType.quantityType(forIdentifier: .heartRate) else { return nil }

        return await withCheckedContinuation { continuation in
            let query = HKSampleQuery(
                sampleType: heartType,
                predicate: predicate,
                limit: HKObjectQueryNoLimit,
                sortDescriptors: [NSSortDescriptor(key: HKSampleSortIdentifierEndDate, ascending: true)],
                resultsHandler: { _, samples, _ in
                    guard let samples = samples as? [HKQuantitySample], !samples.isEmpty else {
                        continuation.resume(returning: nil)
                        return
                    }
                    let bpmUnit = HKUnit(from: "count/min")
                    let sum = samples.reduce(0.0) { $0 + $1.quantity.doubleValue(for: bpmUnit) }
                    let avg = sum / Double(samples.count)
                    continuation.resume(returning: avg)
                }
            )
            store.execute(query)
        }
    }

    private func fetchSleepDuration(predicate: NSPredicate) async -> TimeInterval? {
        guard let sleepType = HKCategoryType.categoryType(forIdentifier: .sleepAnalysis) else { return nil }

        return await withCheckedContinuation { continuation in
            let query = HKSampleQuery(
                sampleType: sleepType,
                predicate: predicate,
                limit: HKObjectQueryNoLimit,
                sortDescriptors: [NSSortDescriptor(key: HKSampleSortIdentifierEndDate, ascending: true)],
                resultsHandler: { _, samples, _ in
                    guard let samples = samples as? [HKCategorySample] else {
                        continuation.resume(returning: nil)
                        return
                    }
                    var total: TimeInterval = 0
                    for sample in samples {
                        if sample.value == HKCategoryValueSleepAnalysis.asleepUnspecified.rawValue
                            || sample.value == HKCategoryValueSleepAnalysis.asleepCore.rawValue
                            || sample.value == HKCategoryValueSleepAnalysis.asleepDeep.rawValue
                            || sample.value == HKCategoryValueSleepAnalysis.asleepREM.rawValue {
                            total += sample.endDate.timeIntervalSince(sample.startDate)
                        }
                    }
                    continuation.resume(returning: total > 0 ? total : nil)
                }
            )
            store.execute(query)
        }
    }
}

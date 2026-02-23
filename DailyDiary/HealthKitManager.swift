//
//  HealthKitManager.swift
//  DailyDiary
//

import Foundation
import HealthKit

enum HealthKitError: Error {
    case unavailable
    case noData
    case noTypesSelected

    var message: String {
        switch self {
        case .unavailable: return "ヘルスケアデータは利用できません"
        case .noData: return "ヘルスケアデータがありません"
        case .noTypesSelected: return "表示するデータを設定で選択してください"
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

        var typesToRead: Set<HKObjectType> = [
            HKQuantityType.quantityType(forIdentifier: .stepCount)!,
            HKQuantityType.quantityType(forIdentifier: .distanceWalkingRunning)!,
            HKQuantityType.quantityType(forIdentifier: .heartRate)!,
            HKCategoryType.categoryType(forIdentifier: .sleepAnalysis)!,
            HKQuantityType.quantityType(forIdentifier: .bodyMass)!,
            HKQuantityType.quantityType(forIdentifier: .height)!,
            HKObjectType.workoutType(),
        ]

        try await store.requestAuthorization(toShare: [], read: typesToRead)
    }

    func fetchHealthData(settings: HealthKitDataSettings, for date: Date) async -> Result<[String], HealthKitError> {
        guard isAvailable else {
            return .failure(.unavailable)
        }

        let hasAnyEnabled = settings.stepCount || settings.walkingDistance || settings.heartRate
            || settings.sleepAnalysis || settings.bodyMass || settings.height || settings.workouts
        guard hasAnyEnabled else {
            return .failure(.noTypesSelected)
        }

        let startDate = Calendar.current.startOfDay(for: date)
        guard let endDate = Calendar.current.date(byAdding: .day, value: 1, to: startDate) else {
            return .failure(.noData)
        }
        let dayPredicate = HKQuery.predicateForSamples(withStart: startDate, end: endDate, options: .strictStartDate)

        var lines: [String] = []

        // 歩数
        if settings.stepCount, let steps = await fetchStepCount(predicate: dayPredicate), steps > 0 {
            let formatter = NumberFormatter()
            formatter.numberStyle = .decimal
            let formatted = formatter.string(from: NSNumber(value: steps)) ?? "\(Int(steps))"
            lines.append("🚶 歩数: \(formatted)")
        }

        // 歩行距離
        if settings.walkingDistance, let meters = await fetchWalkingDistance(predicate: dayPredicate), meters > 0 {
            let km = meters / 1000
            lines.append("📍 歩行距離: \(String(format: "%.2f", km)) km")
        }

        // 心拍数（平均）
        if settings.heartRate, let heartRate = await fetchAverageHeartRate(predicate: dayPredicate), heartRate > 0 {
            lines.append("❤️ 心拍数: \(Int(heartRate)) bpm（平均）")
        }

        // 睡眠
        if settings.sleepAnalysis, let sleepData = await fetchSleepDuration(predicate: dayPredicate), sleepData.duration > 0 {
            let hours = Int(sleepData.duration) / 3600
            let minutes = (Int(sleepData.duration) % 3600) / 60
            let formatter = DateFormatter()
            formatter.dateFormat = "H:mm"
            let bedtimeStr = formatter.string(from: sleepData.bedtime)
            let wakeTimeStr = formatter.string(from: sleepData.wakeTime)
            lines.append("🛏️ 睡眠: \(hours)時間\(minutes)分 就寝\(bedtimeStr) 起床\(wakeTimeStr)（\(sleepData.sourceName)）")
        }

        // 体重
        if settings.bodyMass, let kg = await fetchMostRecentBodyMass(asOf: endDate), kg > 0 {
            lines.append("⚖️ 体重: \(String(format: "%.1f", kg)) kg")
        }

        // 身長
        if settings.height, let cm = await fetchMostRecentHeight(asOf: endDate), cm > 0 {
            lines.append("📏 身長: \(String(format: "%.1f", cm)) cm")
        }

        // ワークアウト
        if settings.workouts, let workoutLines = await fetchWorkouts(predicate: dayPredicate), !workoutLines.isEmpty {
            lines.append(contentsOf: workoutLines)
        }

        guard !lines.isEmpty else {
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

    private func fetchWalkingDistance(predicate: NSPredicate) async -> Double? {
        guard let distanceType = HKQuantityType.quantityType(forIdentifier: .distanceWalkingRunning) else { return nil }

        return await withCheckedContinuation { continuation in
            let query = HKStatisticsQuery(
                quantityType: distanceType,
                quantitySamplePredicate: predicate,
                options: .cumulativeSum
            ) { _, result, _ in
                let sum = result?.sumQuantity()?.doubleValue(for: .meter())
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

    private struct SleepData {
        let duration: TimeInterval
        let sourceName: String
        let bedtime: Date
        let wakeTime: Date
    }

    private func fetchSleepDuration(predicate: NSPredicate) async -> SleepData? {
        guard let sleepType = HKCategoryType.categoryType(forIdentifier: .sleepAnalysis) else { return nil }

        return await withCheckedContinuation { continuation in
            let query = HKSampleQuery(
                sampleType: sleepType,
                predicate: predicate,
                limit: HKObjectQueryNoLimit,
                sortDescriptors: [NSSortDescriptor(key: HKSampleSortIdentifierEndDate, ascending: true)],
                resultsHandler: { _, samples, _ in
                    guard let samples = samples as? [HKCategorySample], !samples.isEmpty else {
                        continuation.resume(returning: nil)
                        return
                    }

                    let samplesBySource = Dictionary(grouping: samples) { $0.sourceRevision.source }
                    let sortedSources = samplesBySource.keys.sorted { source1, source2 in
                        let isWatch1 = Self.isAppleWatch(source: source1)
                        let isWatch2 = Self.isAppleWatch(source: source2)
                        if isWatch1 && !isWatch2 { return true }
                        if !isWatch1 && isWatch2 { return false }
                        return source1.name.localizedCompare(source2.name) == .orderedAscending
                    }

                    guard let preferredSource = sortedSources.first,
                          let preferredSamples = samplesBySource[preferredSource] else {
                        continuation.resume(returning: nil)
                        return
                    }

                    let asleepSamples = preferredSamples.filter { sample in
                        sample.value == HKCategoryValueSleepAnalysis.asleepUnspecified.rawValue
                            || sample.value == HKCategoryValueSleepAnalysis.asleepCore.rawValue
                            || sample.value == HKCategoryValueSleepAnalysis.asleepDeep.rawValue
                            || sample.value == HKCategoryValueSleepAnalysis.asleepREM.rawValue
                    }

                    guard !asleepSamples.isEmpty else {
                        continuation.resume(returning: nil)
                        return
                    }

                    let total = asleepSamples.reduce(TimeInterval(0)) { sum, sample in
                        sum + sample.endDate.timeIntervalSince(sample.startDate)
                    }
                    let bedtime = asleepSamples.map(\.startDate).min()!
                    let wakeTime = asleepSamples.map(\.endDate).max()!

                    continuation.resume(returning: total > 0 ? SleepData(duration: total, sourceName: preferredSource.name, bedtime: bedtime, wakeTime: wakeTime) : nil)
                }
            )
            store.execute(query)
        }
    }

    private func fetchMostRecentBodyMass(asOf endDate: Date) async -> Double? {
        guard let bodyMassType = HKQuantityType.quantityType(forIdentifier: .bodyMass) else { return nil }
        let predicate = HKQuery.predicateForSamples(withStart: nil, end: endDate, options: .strictEndDate)

        return await withCheckedContinuation { continuation in
            let sortDescriptor = NSSortDescriptor(key: HKSampleSortIdentifierEndDate, ascending: false)
            let query = HKSampleQuery(
                sampleType: bodyMassType,
                predicate: predicate,
                limit: 1,
                sortDescriptors: [sortDescriptor],
                resultsHandler: { _, samples, _ in
                    guard let sample = samples?.first as? HKQuantitySample else {
                        continuation.resume(returning: nil)
                        return
                    }
                    let kg = sample.quantity.doubleValue(for: .gramUnit(with: .kilo))
                    continuation.resume(returning: kg)
                }
            )
            store.execute(query)
        }
    }

    private func fetchMostRecentHeight(asOf endDate: Date) async -> Double? {
        guard let heightType = HKQuantityType.quantityType(forIdentifier: .height) else { return nil }
        let predicate = HKQuery.predicateForSamples(withStart: nil, end: endDate, options: .strictEndDate)

        return await withCheckedContinuation { continuation in
            let sortDescriptor = NSSortDescriptor(key: HKSampleSortIdentifierEndDate, ascending: false)
            let query = HKSampleQuery(
                sampleType: heightType,
                predicate: predicate,
                limit: 1,
                sortDescriptors: [sortDescriptor],
                resultsHandler: { _, samples, _ in
                    guard let sample = samples?.first as? HKQuantitySample else {
                        continuation.resume(returning: nil)
                        return
                    }
                    let cm = sample.quantity.doubleValue(for: .meterUnit(with: .centi))
                    continuation.resume(returning: cm)
                }
            )
            store.execute(query)
        }
    }

    private func fetchWorkouts(predicate: NSPredicate) async -> [String]? {
        let workoutType = HKObjectType.workoutType()

        return await withCheckedContinuation { continuation in
            let query = HKSampleQuery(
                sampleType: workoutType,
                predicate: predicate,
                limit: HKObjectQueryNoLimit,
                sortDescriptors: [NSSortDescriptor(key: HKSampleSortIdentifierStartDate, ascending: true)],
                resultsHandler: { _, samples, _ in
                    guard let workouts = samples as? [HKWorkout], !workouts.isEmpty else {
                        continuation.resume(returning: nil)
                        return
                    }
                    let formatter = DateFormatter()
                    formatter.dateFormat = "H:mm"
                    let lines = workouts.map { workout in
                        let typeName = workout.workoutActivityType.displayName
                        let durationMin = Int(workout.duration / 60)
                        var parts: [String] = ["🏃 \(typeName) \(durationMin)分"]
                        if workout.totalDistance?.doubleValue(for: .meter()) ?? 0 > 0 {
                            let km = workout.totalDistance!.doubleValue(for: .meter()) / 1000
                            parts.append(String(format: "%.2f km", km))
                        }
                        return parts.joined(separator: " ")
                    }
                    continuation.resume(returning: lines)
                }
            )
            store.execute(query)
        }
    }

    private static func isAppleWatch(source: HKSource) -> Bool {
        source.name.localizedCaseInsensitiveContains("Apple Watch")
            || source.bundleIdentifier.localizedCaseInsensitiveContains("watch")
    }
}

private extension HKWorkoutActivityType {
    var displayName: String {
        switch self {
        case .running: return "ランニング"
        case .walking: return "ウォーキング"
        case .cycling: return "サイクリング"
        case .swimming: return "水泳"
        case .yoga: return "ヨガ"
        case .functionalStrengthTraining: return "筋トレ"
        case .traditionalStrengthTraining: return "筋トレ"
        case .highIntensityIntervalTraining: return "HIIT"
        case .elliptical: return "エリプティカル"
        case .rowing: return "ローイング"
        case .stairClimbing: return "階段"
        case .dance: return "ダンス"
        case .hiking: return "ハイキング"
        case .coreTraining: return "筋トレ"
        case .crossTraining: return "クロストレーニング"
        case .mixedCardio: return "有酸素運動"
        case .other: return "その他"
        @unknown default: return "ワークアウト"
        }
    }
}

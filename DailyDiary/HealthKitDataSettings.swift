//
//  HealthKitDataSettings.swift
//  DailyDiary
//

import Foundation

struct HealthKitDataSettings {
    var stepCount: Bool
    var walkingDistance: Bool
    var heartRate: Bool
    var sleepAnalysis: Bool
    var bodyMass: Bool
    var height: Bool
    var workouts: Bool
}

enum HealthKitSettingsKeys {
    static let stepCount = "HealthKit.stepCount"
    static let walkingDistance = "HealthKit.walkingDistance"
    static let heartRate = "HealthKit.heartRate"
    static let sleepAnalysis = "HealthKit.sleepAnalysis"
    static let bodyMass = "HealthKit.bodyMass"
    static let height = "HealthKit.height"
    static let workouts = "HealthKit.workouts"
}

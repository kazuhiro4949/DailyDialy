//
//  DiaryFileManager.swift
//  DailyDiary
//
//  Created by kazuhiro on 2026/01/24.
//

import Foundation

enum DiaryFileManager {
    static func createNextDiaryFile(for date: Date, in spaceURL: URL) -> URL? {
        withAccess(to: spaceURL) {
            let dayFolderURL = try ensureDayFolder(for: date, in: spaceURL)
            let nextURL = nextDiaryFileURL(for: date, in: dayFolderURL)
            if !FileManager.default.fileExists(atPath: nextURL.path) {
                FileManager.default.createFile(atPath: nextURL.path, contents: Data(), attributes: nil)
            }
            return nextURL
        }
    }

    static func listDiaryFiles(for date: Date, in spaceURL: URL) -> [URL] {
        let baseName = dateBaseName(for: date)
        return withAccess(to: spaceURL) {
            let dayFolderURL = dayFolderURL(for: date, in: spaceURL)
            let contents = try FileManager.default.contentsOfDirectory(
                at: dayFolderURL,
                includingPropertiesForKeys: nil
            )
            return contents
                .filter { isDiaryFile($0.lastPathComponent, baseName: baseName) }
                .sorted { $0.lastPathComponent < $1.lastPathComponent }
        } ?? []
    }

    private static func ensureDayFolder(for date: Date, in spaceURL: URL) throws -> URL {
        let dayFolderURL = dayFolderURL(for: date, in: spaceURL)
        try FileManager.default.createDirectory(at: dayFolderURL, withIntermediateDirectories: true)
        return dayFolderURL
    }

    private static func dayFolderURL(for date: Date, in spaceURL: URL) -> URL {
        let (year, month, day) = dateComponents(for: date)
        return spaceURL
            .appendingPathComponent(year, isDirectory: true)
            .appendingPathComponent(month, isDirectory: true)
            .appendingPathComponent(day, isDirectory: true)
    }

    private static func nextDiaryFileURL(for date: Date, in dayFolderURL: URL) -> URL {
        let baseName = dateBaseName(for: date)
        let maxIndex = existingMaxIndex(in: dayFolderURL, baseName: baseName)
        let fileName: String
        if maxIndex == 0 {
            fileName = "\(baseName).txt"
        } else {
            fileName = "\(baseName)_\(maxIndex + 1).txt"
        }
        return dayFolderURL.appendingPathComponent(fileName)
    }

    private static func existingMaxIndex(in dayFolderURL: URL, baseName: String) -> Int {
        guard let contents = try? FileManager.default.contentsOfDirectory(
            at: dayFolderURL,
            includingPropertiesForKeys: nil
        ) else {
            return 0
        }
        var maxIndex = 0
        for fileURL in contents {
            let name = fileURL.lastPathComponent
            guard let index = diaryIndexIfMatch(name, baseName: baseName) else {
                continue
            }
            maxIndex = max(maxIndex, index)
        }
        return maxIndex
    }

    private static func diaryIndexIfMatch(_ fileName: String, baseName: String) -> Int? {
        guard fileName.hasPrefix(baseName) else {
            return nil
        }
        guard fileName.hasSuffix(".txt") else {
            return nil
        }
        let withoutExt = String(fileName.dropLast(4))
        if withoutExt == baseName {
            return 1
        }
        let suffix = withoutExt.dropFirst(baseName.count)
        guard suffix.hasPrefix("_") else {
            return nil
        }
        let numberString = suffix.dropFirst()
        guard let number = Int(numberString), number >= 2 else {
            return nil
        }
        return number
    }

    private static func isDiaryFile(_ fileName: String, baseName: String) -> Bool {
        diaryIndexIfMatch(fileName, baseName: baseName) != nil
    }

    private static func dateBaseName(for date: Date) -> String {
        let (year, month, day) = dateComponents(for: date)
        return "\(year)-\(month)-\(day)"
    }

    private static func dateComponents(for date: Date) -> (String, String, String) {
        let calendar = Calendar.current
        let components = calendar.dateComponents([.year, .month, .day], from: date)
        let year = String(format: "%04d", components.year ?? 0)
        let month = String(format: "%02d", components.month ?? 0)
        let day = String(format: "%02d", components.day ?? 0)
        return (year, month, day)
    }

    private static func withAccess<T>(to url: URL, _ block: () throws -> T) -> T? {
        let didStart = url.startAccessingSecurityScopedResource()
        defer {
            if didStart {
                url.stopAccessingSecurityScopedResource()
            }
        }
        do {
            return try block()
        } catch {
            return nil
        }
    }
}

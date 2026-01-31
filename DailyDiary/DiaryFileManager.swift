//
//  DiaryFileManager.swift
//  DailyDiary
//
//  Created by kazuhiro on 2026/01/24.
//

import Foundation

enum DiaryFileManager {
    static func createNextDiaryFile(for date: Date, in spaceURL: URL, accessURL: URL? = nil) -> URL? {
        withAccess(to: accessURL ?? spaceURL) {
            let fileURL = try ensureDayFile(for: date, in: spaceURL)
            if !FileManager.default.fileExists(atPath: fileURL.path) {
                FileManager.default.createFile(atPath: fileURL.path, contents: Data(), attributes: nil)
            }
            return fileURL
        }
    }

    static func listDiaryFiles(for date: Date, in spaceURL: URL, accessURL: URL? = nil) -> [URL] {
        return withAccess(to: accessURL ?? spaceURL) {
            let fileURL = dayFileURL(for: date, in: spaceURL)
            return FileManager.default.fileExists(atPath: fileURL.path) ? [fileURL] : []
        } ?? []
    }

    private static func ensureDayFile(for date: Date, in spaceURL: URL) throws -> URL {
        let monthFolderURL = monthFolderURL(for: date, in: spaceURL)
        try FileManager.default.createDirectory(at: monthFolderURL, withIntermediateDirectories: true)
        return dayFileURL(for: date, in: spaceURL)
    }

    private static func monthFolderURL(for date: Date, in spaceURL: URL) -> URL {
        let (year, month, _) = dateComponents(for: date)
        return spaceURL
            .appendingPathComponent(year, isDirectory: true)
            .appendingPathComponent(month, isDirectory: true)
    }

    private static func dayFileURL(for date: Date, in spaceURL: URL) -> URL {
        let baseName = dateBaseName(for: date)
        let fileName = "\(baseName).txt"
        return monthFolderURL(for: date, in: spaceURL)
            .appendingPathComponent(fileName)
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

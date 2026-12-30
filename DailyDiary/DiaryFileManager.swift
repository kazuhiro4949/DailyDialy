//
//  DiaryFileManager.swift
//  DailyDiary
//
//  Created by kazuhiro on 2026/01/24.
//

import Foundation

/// 日記が書かれている1日分のファイル。更新日時が変われば別の値になり、プレビューを読み直せる。
nonisolated struct DiaryEntry: Identifiable, Hashable, Sendable {
    let date: Date
    let url: URL
    let modifiedAt: Date?
    var id: Date { date }
}

nonisolated enum DiaryFileManager {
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

    /// 日記がある日を新しい順に返す。空のファイルと、日記の保存形式ではないファイルは含めない。
    /// 本文は読まないので、日記が多くても軽い。
    static func listAllEntries(in spaceURL: URL, accessURL: URL? = nil) -> [DiaryEntry] {
        withAccess(to: accessURL ?? spaceURL) {
            let years = subfolders(of: spaceURL, nameLength: 4)
            let months = years.flatMap { subfolders(of: $0, nameLength: 2) }
            return months.flatMap(entries(inMonthFolder:)).sorted { $0.date > $1.date }
        } ?? []
    }

    /// 一覧に出す本文の冒頭。空行は除く。読めなければnil。
    static func preview(of fileURL: URL, accessURL: URL? = nil) -> String? {
        withAccess(to: accessURL ?? fileURL) {
            let handle = try FileHandle(forReadingFrom: fileURL)
            defer { try? handle.close() }
            let data = try handle.read(upToCount: 4096) ?? Data()
            return previewText(from: String(decoding: data, as: UTF8.self))
        }
    }

    static func previewText(from text: String) -> String {
        text.prefix(1000)
            .split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .prefix(3)
            .joined(separator: "\n")
    }

    private static func subfolders(of folder: URL, nameLength: Int) -> [URL] {
        let contents = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        return contents.filter { $0.lastPathComponent.count == nameLength && Int($0.lastPathComponent) != nil }
    }

    private static func entries(inMonthFolder folder: URL) -> [DiaryEntry] {
        let keys: Set<URLResourceKey> = [.fileSizeKey, .contentModificationDateKey]
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: Array(keys))) ?? []
        return files.compactMap { file in
            let parts = file.deletingPathExtension().lastPathComponent.split(separator: "-").compactMap { Int($0) }
            guard file.pathExtension == "txt", parts.count == 3,
                  let date = Calendar.current.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2])),
                  // 存在しない日付や別の月のフォルダなど、カレンダーから開けないファイルを除く。
                  file.lastPathComponent == "\(dateBaseName(for: date)).txt",
                  folder.lastPathComponent == dateComponents(for: date).1,
                  folder.deletingLastPathComponent().lastPathComponent == dateComponents(for: date).0
            else {
                return nil
            }
            let values = try? file.resourceValues(forKeys: keys)
            guard values?.fileSize != 0 else {
                return nil
            }
            return DiaryEntry(date: Calendar.current.startOfDay(for: date), url: file, modifiedAt: values?.contentModificationDate)
        }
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

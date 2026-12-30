//
//  DiaryListView.swift
//  DailyDiary
//

import SwiftUI

/// カレンダー画面で、カレンダーとリストのどちらを出すか。次に開いたときも同じ表示にする。
enum CalendarDisplayMode: String {
    case calendar, list

    static let storageKey = "CalendarDisplayMode"
}

/// 日記を書いた日だけを、本文の冒頭とともに新しい順に並べる。
struct DiaryListView: View {
    let spaceURL: URL?
    let accessURL: URL?
    let contentKey: CalendarContentKey
    /// 開いている日記の、入力中の本文。保存を待たずにプレビューへ反映する。
    let openText: String?
    let onSelect: (Date) -> Void

    @Environment(\.scenePhase) private var scenePhase
    /// 読み込みが終わるまではnil。
    @State private var months: [DiaryMonth]?
    /// 読み込み済みのプレビュー。読めなかった日記はnilを入れておく。
    @State private var previews: [DiaryEntry: String?] = [:]

    var body: some View {
        Group {
            if let months {
                if months.isEmpty {
                    ContentUnavailableView("日記がありません", systemImage: "book.closed")
                } else {
                    list(months)
                }
            } else {
                Color.clear
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task(id: LoadKey(content: contentKey, isActive: scenePhase != .background)) {
            await load()
        }
    }

    private func list(_ months: [DiaryMonth]) -> some View {
        ScrollViewReader { proxy in
            List {
                ForEach(months) { month in
                    Section(DiaryDateText.month(month.start)) {
                        ForEach(month.entries) { entry in
                            row(entry)
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .onAppear {
                // 選択中の日に日記がなければ、その直前の日記を見せる。
                let entries = months.flatMap(\.entries)
                if let target = entries.first(where: { $0.date <= contentKey.date }) ?? entries.last {
                    proxy.scrollTo(target.id, anchor: .center)
                }
            }
            .onChange(of: contentKey.date) { _, date in
                withAnimation { proxy.scrollTo(date) }
            }
        }
    }

    private func row(_ entry: DiaryEntry) -> some View {
        let isSelected = entry.date == contentKey.date
        let liveText = isSelected ? openText.map(DiaryFileManager.previewText(from:)) : nil
        return DiaryListRow(
            date: entry.date,
            preview: liveText ?? previews[entry].map { $0 ?? "本文を読み込めませんでした" } ?? "",
            isSelected: isSelected
        ) {
            onSelect(entry.date)
        }
        .task(id: entry) {
            await loadPreview(of: entry)
        }
    }

    private func load() async {
        guard let spaceURL else {
            months = []
            return
        }
        let accessURL = accessURL
        let entries = await Task.detached {
            DiaryFileManager.listAllEntries(in: spaceURL, accessURL: accessURL)
        }.value
        guard !Task.isCancelled else {
            return
        }
        months = DiaryMonth.group(entries)
    }

    /// iCloudからの取得を待つことがあるため、表示した行の分だけ、画面を止めずに読む。
    private func loadPreview(of entry: DiaryEntry) async {
        // 読めなかった日記は、次に表示したときに読み直す。
        if case .some(.some) = previews[entry] {
            return
        }
        let accessURL = accessURL
        let preview = await Task.detached {
            DiaryFileManager.preview(of: entry.url, accessURL: accessURL)
        }.value
        previews.updateValue(preview, forKey: entry)
    }

    private struct LoadKey: Equatable {
        let content: CalendarContentKey
        let isActive: Bool
    }
}

struct DiaryMonth: Identifiable, Equatable {
    let start: Date
    var entries: [DiaryEntry]
    var id: Date { start }

    /// 新しい順に並んだ日記を、並びを保ったまま月ごとに区切る。
    static func group(_ entries: [DiaryEntry]) -> [DiaryMonth] {
        var months: [DiaryMonth] = []
        for entry in entries {
            let start = Calendar.current.dateInterval(of: .month, for: entry.date)?.start ?? entry.date
            if months.last?.start == start {
                months[months.count - 1].entries.append(entry)
            } else {
                months.append(DiaryMonth(start: start, entries: [entry]))
            }
        }
        return months
    }
}

private struct DiaryListRow: View {
    let date: Date
    let preview: String
    let isSelected: Bool
    let onTap: () -> Void
    @ScaledMetric(relativeTo: .title2) private var dayWidth: CGFloat = 36

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 14) {
                VStack(spacing: 0) {
                    Text(verbatim: "\(Calendar.current.component(.day, from: date))")
                        .font(.title2.weight(.semibold))
                        .monospacedDigit()
                    Text(DiaryDateText.weekday(date))
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(weekdayColor)
                }
                .lineLimit(1)
                .frame(width: dayWidth)
                // 読み込みの前後や短い日記でも、行の高さを変えない。
                ZStack(alignment: .leading) {
                    Text(verbatim: " ").lineLimit(2, reservesSpace: true).hidden()
                    Text(verbatim: preview).lineLimit(2)
                }
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .contentShape(.rect)
        }
        .foregroundStyle(.primary)
        .listRowBackground(isSelected ? Color.blue.opacity(0.14) : nil)
        .accessibilityLabel(DiaryDateText.full(date))
        .accessibilityValue(preview)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("diary-entry")
    }

    private var weekdayColor: Color {
        switch Calendar.current.component(.weekday, from: date) {
        case 1: .red
        case 7: .blue
        default: .secondary
        }
    }
}

private enum DiaryDateText {
    private static let monthFormatter = formatter("yMMMM")
    private static let weekdayFormatter = formatter("EEE")
    private static let fullFormatter = formatter("yMMMMdEEEE")

    static func month(_ date: Date) -> String { monthFormatter.string(from: date) }
    static func weekday(_ date: Date) -> String { weekdayFormatter.string(from: date) }
    static func full(_ date: Date) -> String { fullFormatter.string(from: date) }

    private static func formatter(_ template: String) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = preferredDateLocale()
        formatter.calendar = Calendar.autoupdatingCurrent
        formatter.setLocalizedDateFormatFromTemplate(template)
        return formatter
    }
}

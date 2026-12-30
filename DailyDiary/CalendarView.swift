//
//  CalendarView.swift
//  DailyDiary
//
//  Created by kazuhiro on 2026/01/24.
//

import SwiftUI
import UIKit

struct CalendarView: UIViewRepresentable {
    @Binding var selectedDate: Date
    let maxDate: Date
    let isEnabled: Bool
    let contentKey: CalendarContentKey
    let diaryCountProvider: (Date) -> Int
    let onSelect: (Date) -> Void

    func makeUIView(context: Context) -> UICalendarView {
        let view = MonthKeepingCalendarView()
        view.delegate = context.coordinator
        view.selectionBehavior = UICalendarSelectionSingleDate(delegate: context.coordinator)
        view.availableDateRange = DateInterval(start: .distantPast, end: maxDate)
        view.locale = preferredCalendarLocale()
        view.isUserInteractionEnabled = isEnabled
        return view
    }

    func updateUIView(_ uiView: UICalendarView, context: Context) {
        uiView.availableDateRange = DateInterval(start: .distantPast, end: maxDate)
        uiView.locale = preferredCalendarLocale()
        uiView.isUserInteractionEnabled = isEnabled
        context.coordinator.diaryCountProvider = diaryCountProvider
        let selection = uiView.selectionBehavior as? UICalendarSelectionSingleDate
        let components = Calendar.current.dateComponents([.year, .month, .day], from: selectedDate)
        let current = selection?.selectedDate
        if current?.year != components.year || current?.month != components.month || current?.day != components.day {
            selection?.setSelected(components, animated: true)
        }
        let previousKey = context.coordinator.contentKey
        guard previousKey != contentKey else { return }
        context.coordinator.contentKey = contentKey
        // 横並びのまま前日・翌日で月をまたいだとき、表示中の月も追従させる。
        let visible = uiView.visibleDateComponents
        if let previousKey, previousKey.date != contentKey.date,
           visible.year != components.year || visible.month != components.month {
            uiView.setVisibleDateComponents(components, animated: true)
        }
        reloadDecorations(for: uiView)
    }

    /// 与えられた幅に必ず収める。UICalendarViewの既定の幅に任せると、狭い画面で左右が切れる。
    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UICalendarView, context: Context) -> CGSize? {
        guard let width = proposal.width, width > 0, width.isFinite else { return nil }
        let height = uiView.systemLayoutSizeFitting(
            CGSize(width: width, height: UIView.layoutFittingCompressedSize.height),
            withHorizontalFittingPriority: .required,
            verticalFittingPriority: .fittingSizeLevel
        ).height
        return CGSize(width: width, height: height > 0 ? height : 360)
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(selectedDate: $selectedDate, maxDate: maxDate, diaryCountProvider: diaryCountProvider, onSelect: onSelect)
    }

    final class Coordinator: NSObject, UICalendarSelectionSingleDateDelegate, UICalendarViewDelegate {
        @Binding var selectedDate: Date
        let maxDate: Date
        var diaryCountProvider: (Date) -> Int
        let onSelect: (Date) -> Void
        var contentKey: CalendarContentKey?

        init(selectedDate: Binding<Date>, maxDate: Date, diaryCountProvider: @escaping (Date) -> Int, onSelect: @escaping (Date) -> Void) {
            _selectedDate = selectedDate
            self.maxDate = maxDate
            self.diaryCountProvider = diaryCountProvider
            self.onSelect = onSelect
        }

        func dateSelection(_ selection: UICalendarSelectionSingleDate, canSelectDate dateComponents: DateComponents?) -> Bool {
            guard let dateComponents, let date = Calendar.current.date(from: dateComponents) else {
                return false
            }
            return date <= maxDate.startOfDay
        }

        func dateSelection(_ selection: UICalendarSelectionSingleDate, didSelectDate dateComponents: DateComponents?) {
            guard let dateComponents, let date = Calendar.current.date(from: dateComponents) else {
                return
            }
            selectedDate = date
            onSelect(date)
        }

        func calendarView(_ calendarView: UICalendarView, decorationFor dateComponents: DateComponents) -> UICalendarView.Decoration? {
            guard let date = Calendar.current.date(from: dateComponents) else {
                return nil
            }
            let count = diaryCountProvider(date)
            guard count > 0 else {
                return nil
            }
            let color: UIColor
            if count >= 5 {
                color = UIColor.systemIndigo
            } else if count >= 2 {
                color = UIColor.systemBlue
            } else {
                color = UIColor.systemCyan
            }
            return .default(color: color, size: .small)
        }
    }

    private func reloadDecorations(for calendarView: UICalendarView) {
        guard let visibleDate = calendarView.visibleDateComponents.date else {
            return
        }
        let calendar = Calendar.current
        guard let monthInterval = calendar.dateInterval(of: .month, for: visibleDate) else {
            return
        }
        var componentsList: [DateComponents] = []
        var current = monthInterval.start
        while current < monthInterval.end {
            componentsList.append(calendar.dateComponents([.year, .month, .day], from: current))
            guard let next = calendar.date(byAdding: .day, value: 1, to: current) else {
                break
            }
            current = next
        }
        calendarView.reloadDecorations(forDateComponents: componentsList, animated: false)
    }
}

/// 幅が変わっても、表示中の月を保つカレンダー。
/// iOS 27.3のUICalendarViewは、サイドバーが開く間など幅が続けて変わると、表示月が何か月も前へずれたまま戻らない。
private final class MonthKeepingCalendarView: UICalendarView {
    private var laidOutWidth: CGFloat = 0
    private var monthToKeep: DateComponents?
    private var restoration: DispatchWorkItem?

    override func layoutSubviews() {
        // スワイプや月の選択による移動は幅が変わらないので、そのまま通す。
        if bounds.width != laidOutWidth {
            laidOutWidth = bounds.width
            keepMonthUntilWidthSettles()
        }
        super.layoutSubviews()
    }

    /// 幅が変わっている間に戻すと、またずれる。変わらなくなってから、ずれる前の月に戻す。
    private func keepMonthUntilWidthSettles() {
        monthToKeep = monthToKeep ?? visibleDateComponents
        restoration?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self, let month = monthToKeep else {
                return
            }
            monthToKeep = nil
            let current = visibleDateComponents
            if month.year != current.year || month.month != current.month {
                setVisibleDateComponents(month, animated: false)
            }
        }
        restoration = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1, execute: work)
    }
}

private func preferredCalendarLocale() -> Locale {
    let language = Locale.preferredLanguages.first ?? ""
    if language.hasPrefix("ja") {
        return Locale(identifier: "ja_JP")
    }
    return Locale.autoupdatingCurrent
}

private extension Date {
    var startOfDay: Date {
        Calendar.current.startOfDay(for: self)
    }
}

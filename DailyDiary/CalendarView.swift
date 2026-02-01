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
    let refreshToken: UUID
    @Binding var intrinsicHeight: CGFloat
    let diaryCountProvider: (Date) -> Int
    let onSelect: (Date) -> Void

    func makeUIView(context: Context) -> UICalendarView {
        let view = UICalendarView()
        view.delegate = context.coordinator
        view.selectionBehavior = UICalendarSelectionSingleDate(delegate: context.coordinator)
        view.availableDateRange = DateInterval(start: .distantPast, end: maxDate)
        view.locale = preferredCalendarLocale()
        view.isUserInteractionEnabled = isEnabled
        return view
    }

    func updateUIView(_ uiView: UICalendarView, context: Context) {
        _ = refreshToken
        uiView.availableDateRange = DateInterval(start: .distantPast, end: maxDate)
        uiView.locale = preferredCalendarLocale()
        uiView.isUserInteractionEnabled = isEnabled
        context.coordinator.diaryCountProvider = diaryCountProvider
        let selection = uiView.selectionBehavior as? UICalendarSelectionSingleDate
        let components = Calendar.current.dateComponents([.year, .month, .day], from: selectedDate)
        selection?.setSelected(components, animated: true)
        updateIntrinsicHeight(uiView)
        reloadDecorations(for: uiView)
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(selectedDate: $selectedDate, maxDate: maxDate, diaryCountProvider: diaryCountProvider, onSelect: onSelect)
    }

    final class Coordinator: NSObject, UICalendarSelectionSingleDateDelegate, UICalendarViewDelegate {
        @Binding var selectedDate: Date
        let maxDate: Date
        var diaryCountProvider: (Date) -> Int
        let onSelect: (Date) -> Void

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

    private func updateIntrinsicHeight(_ calendarView: UICalendarView) {
        let height = calendarView.intrinsicContentSize.height
        if height > 0, height != intrinsicHeight {
            DispatchQueue.main.async {
                intrinsicHeight = height
            }
        }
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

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
    let onSelect: (Date) -> Void

    func makeUIView(context: Context) -> UICalendarView {
        let view = UICalendarView()
        view.selectionBehavior = UICalendarSelectionSingleDate(delegate: context.coordinator)
        view.availableDateRange = DateInterval(start: .distantPast, end: maxDate)
        return view
    }

    func updateUIView(_ uiView: UICalendarView, context: Context) {
        uiView.availableDateRange = DateInterval(start: .distantPast, end: maxDate)
        let selection = uiView.selectionBehavior as? UICalendarSelectionSingleDate
        let components = Calendar.current.dateComponents([.year, .month, .day], from: selectedDate)
        selection?.setSelected(components, animated: true)
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(selectedDate: $selectedDate, maxDate: maxDate, onSelect: onSelect)
    }

    final class Coordinator: NSObject, UICalendarSelectionSingleDateDelegate {
        @Binding var selectedDate: Date
        let maxDate: Date
        let onSelect: (Date) -> Void

        init(selectedDate: Binding<Date>, maxDate: Date, onSelect: @escaping (Date) -> Void) {
            _selectedDate = selectedDate
            self.maxDate = maxDate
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
    }
}

private extension Date {
    var startOfDay: Date {
        Calendar.current.startOfDay(for: self)
    }
}

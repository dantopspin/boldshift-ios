//
//  HorizontalCalendar.swift
//  HCalendarView
//
//  Created by Balaji Venkatesh on 03/07/26.
//

import SwiftUI

/// Model
struct Day: Identifiable {
    var id: String = UUID().uuidString
    var value: Int
    var weekdaySymbol: String
    var date: Date
}

struct Week: Identifiable {
    var id: String = UUID().uuidString
    var days: [Day]
    
    static func load(from date: Date, value: Int) -> Self {
        var days: [Day] = []
        let calendar = Calendar.current
        let weekdaySymbols = calendar.shortWeekdaySymbols
        
        let modifiedWeekDate = calendar.date(byAdding: .weekOfMonth, value: value, to: date) ?? .now
        
        if let interval = calendar.dateInterval(of: .weekOfMonth, for: modifiedWeekDate) {
            let startOfWeek = interval.start
            for index in 0..<7 {
                if let date = calendar.date(byAdding: .day, value: index, to: startOfWeek) {
                    let value = calendar.component(.day, from: date)
                    let symbolIndex = calendar.component(.weekday, from: date) - 1
                    
                    days.append(.init(
                        value: value,
                        weekdaySymbol: weekdaySymbols[symbolIndex],
                        date: date
                    ))
                }
            }
        }
        
        return .init(days: days)
    }
}

struct HorizontalCalendar<Content: View>: View {
    var updatesDateOnScroll: Bool
    @Binding var date: Date
    var content: (Day) -> Content
    
    init(
        updatesDateOnScroll: Bool = true,
        date: Binding<Date>,
        @ContentBuilder content: @escaping (Day) -> Content
    ) {
        self.updatesDateOnScroll = updatesDateOnScroll
        self._date = date
        self.content = content
        
        /// Loading Initial Week Content
        /// Previous, Current & Next Week!
        let weeks: [Week] = (-1...1).compactMap {
            Week.load(from: date.wrappedValue, value: $0)
        }
        self.weeks = weeks
    }
    
    /// View Properties
    @State private var weeks: [Week]
    @State private var scrollPosition: ScrollPosition = .init()
    @State private var containerSize: CGSize = .zero
    @State private var isLocked: Bool = false
    @State private var lockedID: String?
    /// Since the view always starts at center!
    @State private var weekIndex: Int = 1
    private let calendar = Calendar.current
    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 0) {
                ForEach(weeks) { week in
                    HStack(spacing: 0) {
                        ForEach(week.days) { day in
                            content(day)
                                .frame(maxWidth: .infinity)
                        }
                    }
                    .containerRelativeFrame(.horizontal)
                    .visualEffect { [isLocked, lockedID] content, proxy in
                        let minX = proxy.frame(in: .scrollView(axis: .horizontal)).minX
                        
                        return content
                            .opacity(isLocked ? (lockedID == week.id ? 1 : 0) : 1)
                            .offset(x: isLocked ? -minX : 0)
                    }
                }
            }
        }
        .scrollIndicators(.hidden)
        .scrollTargetBehavior(.paging)
        .scrollPosition($scrollPosition)
        .defaultScrollAnchor(.center, for: .initialOffset)
        .onGeometryChange(for: CGSize.self) {
            $0.size
        } action: { newValue in
            containerSize = newValue
        }
        .onScrollGeometryChange(for: CGFloat.self) {
            $0.contentOffset.x + $0.contentInsets.leading
        } action: { oldValue, newValue in
            guard containerSize.width != .zero else { return }
            weekIndex = Int((newValue / containerSize.width).rounded())
            
            let addPreviousWeeks = newValue < 0
            let addNextWeeks = newValue > (containerSize.width * 2)
            
            if (addPreviousWeeks || addNextWeeks) && !isLocked {
                guard let firstWeekDate = weeks.first?.days.first?.date else { return }
                guard let lastWeekDate = weeks.last?.days.first?.date else { return }
                
                let previousTwoWeeks: [Week] = [
                    .load(from: firstWeekDate, value: -2),
                    .load(from: firstWeekDate, value: -1)
                ]
                
                let nextTwoWeeks: [Week] = [
                    .load(from: lastWeekDate, value: 1),
                    .load(from: lastWeekDate, value: 2)
                ]
                
                if addPreviousWeeks {
                    lockedID = weeks.first?.id
                } else {
                    lockedID = weeks.last?.id
                }
                isLocked = true
                
                /// Inserting New Data and Eliminating Old data (Thus keeping same array count: 3)
                if addPreviousWeeks {
                    weeks.insert(contentsOf: previousTwoWeeks, at: 0)
                    weeks.removeLast(2)
                } else {
                    weeks.append(contentsOf: nextTwoWeeks)
                    weeks.removeFirst(2)
                }
            } else {
                if isLocked {
                    var transaction = Transaction()
                    transaction.scrollPositionUpdatePreservesVelocity = true
                    withTransaction(transaction) {
                        if addPreviousWeeks {
                            scrollPosition.scrollTo(x: containerSize.width * 2)
                        } else {
                            scrollPosition.scrollTo(x: -containerSize.width * 2)
                        }
                    }
                    
                    /// Using Dispatch Queue to avoid any flickers in setting scroll Positions
                    DispatchQueue.main.async {
                        isLocked = false
                        lockedID = nil
                    }
                }
            }
        }
        .onAppear {
            if weeks.indices.contains(1) {
                scrollPosition.scrollTo(id: weeks[1].id)
            }
        }
        .onChange(of: weekIndex) { oldValue, newValue in
            if updatesDateOnScroll && weeks.indices.contains(newValue) {
                let symbolIndex = calendar.component(.weekday, from: date) - 1
                date = weeks[newValue].days[symbolIndex].date
            }
        }
    }
}

#Preview {
    ContentView()
}

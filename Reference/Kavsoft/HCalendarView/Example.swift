//
//  ContentView.swift
//  HCalendarView
//
//  Created by Balaji Venkatesh on 03/07/26.
//

import SwiftUI

struct ContentView: View {
    @State private var selection: Date = .now
    var body: some View {
        NavigationStack {
            VStack(spacing: 10) {
                HorizontalCalendar(date: $selection) { day in
                    /// Customize the date label, according to your own needs!
                    CalendarLabel(day: day, date: $selection)
                }
                .padding(.top, 10)
                .padding(.bottom, 10)
                .overlay(alignment: .bottom) {
                    Divider()
                }
                
                VStack(alignment: .leading, spacing: 8) {
                    Text("Usage")
                        .font(.caption)
                        .foregroundStyle(.gray)
                    
                    Text(
                        """
                        **HorizontalCalendar(selection) {**
                          /// Label
                        **}**
                        """
                    )
                    .monospaced()
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(15)
                    .background(.regularMaterial, in: .rect(cornerRadius: 20))
                }
                .padding(15)
                .padding(.top, 5)
                
                Spacer(minLength: 0)
            }
            .navigationTitle(selection.formatted(.dateTime.month(.wide)))
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Style", systemImage: "calendar.day.timeline.left") {
                        
                    }
                }
                
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Search", systemImage: "magnifyingglass") {
                        
                    }
                }
                
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Add", systemImage: "plus") {
                        
                    }
                }
            }
            .toolbarTitleDisplayMode(.inlineLarge)
        }
    }
}

struct CalendarLabel: View {
    var day: Day
    @Binding var date: Date
    
    private let calendar = Calendar.current
    @Environment(\.colorScheme) private var colorScheme
    var body: some View {
        let isSelected = calendar.isDate(date, inSameDayAs: day.date)
        let isCurrentMonth = calendar.isDate(date, equalTo: day.date, toGranularity: .month)
        
        VStack(spacing: 8) {
            Text(day.weekdaySymbol)
                .font(.caption)
                .foregroundStyle(.gray)
            
            let foreground = colorScheme == .dark ? Color.black : Color.white
            Text("\(day.value)")
                .fontWeight(.medium)
                .foregroundStyle(isSelected ? foreground : (!isCurrentMonth ? Color.gray : Color.primary))
                .frame(width: 35, height: 35)
                .background {
                    if isSelected {
                        Circle()
                            .fill(Color.primary)
                            .transition(.scale(scale: 0.5).combined(with: .opacity))
                    }
                }
                .contentShape(.rect)
                .onTapGesture {
                    date = day.date
                }
        }
        .animation(.smooth(duration: 0.3, extraBounce: 0), value: date)
    }
}

#Preview {
    ContentView()
}

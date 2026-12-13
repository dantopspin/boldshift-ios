//
//  LatteOrderView.swift
//  OrderLatte
//
//  Created by Balaji Venkatesh on 15/06/25.
//

import SwiftUI
import AppIntents

enum LatteOrderPage: String {
    case page1 = "Updating Milk Percentage"
    case page2 = "Updating Latte Count"
    case page3 = "Order Finished"
}

/// Latte Order View
struct LatteOrderView: View {
    var choice: LocalizedStringResource
    var count: Int
    var milkPercentage: Int
    
    var page: LatteOrderPage
    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(spacing: 15) {
                Image(.latte)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 80, height: 80)
                
                VStack(alignment: .leading, spacing: 4) {
                    Text("Caffe Latte")
                        .font(.title3)
                        .fontWeight(.semibold)
                    
                    Group {
                        Text(choice)
                        
                        if page == .page2 {
                            Text("\(milkPercentage)% Milk")
                        }
                        
                        if page == .page3 {
                            /// Displyaing Final Information
                            HStack(spacing: 0) {
                                Text("\(milkPercentage)% Milk")
                                
                                Text(" | \(count) Shots")
                            }
                        }
                    }
                    .font(.callout)
                    .fontWeight(.medium)
                    .foregroundStyle(.secondary)
                }
                .foregroundStyle(Color.white)
            }
            
            /// Displaying Order placed View
            if page == .page3 {
                Label("Order Placed", systemImage: "checkmark")
                    .frame(height: 40)
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .background(.ultraThinMaterial, in: .capsule)
            } else {
                HStack(spacing: 8) {
                    Group {
                        if page == .page2 {
                            Text("\(count) Shots")
                        }
                        
                        if page == .page1 {
                            Text("\(milkPercentage)% Milk")
                        }
                    }
                    .font(.title3)
                    .fontWeight(.semibold)
                    .lineLimit(1)
                    
                    Spacer(minLength: 0)
                    
                    ActionButton(false)
                    ActionButton(true)
                }
                .foregroundStyle(.white)
            }
        }
        .padding(15)
        .background {
            LinearGradient(colors: [.yellow, .orange], startPoint: .leading, endPoint: .trailing)
                .clipShape(.containerRelative)
        }
        .contentTransition(.numericText())
    }
    
    @ViewBuilder
    func ActionButton(_ isIncremeant: Bool) -> some View {
        Button(intent: LatteActionIntent(isUpdatingPercentage: page == .page1, isIncremental: isIncremeant)) {
            Image(systemName: isIncremeant ? "plus" : "minus")
                .font(.title2)
                .fontWeight(.bold)
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .frame(maxWidth: 90)
                .frame(height: 40)
                .background {
                    UnevenRoundedRectangle(
                        topLeadingRadius: isIncremeant ? 10 : 30,
                        bottomLeadingRadius: isIncremeant ? 10 : 30,
                        bottomTrailingRadius: isIncremeant ? 30 : 10,
                        topTrailingRadius: isIncremeant ? 30 : 10,
                        style: .continuous
                    )
                    .fill(.ultraThinMaterial)
                }
        }
        .buttonStyle(.plain)
    }
}

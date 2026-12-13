//
//  LatteOrderManager.swift
//  OrderLatte
//
//  Created by Balaji Venkatesh on 15/06/25.
//

import SwiftUI

class LatteOrderManager {
    var choice: LocalizedStringResource = ""
    var count: Int = 1
    var milkPercentage: Int = 20
    
    func orderLatte() async throws {
        /// YOUR CODE HERE
        /// This is a dummy delay for tutorial purpose!
        try? await Task.sleep(for: .seconds(1))
        print("Orderer Latte with \(count) cup(s), \(milkPercentage)% milk")
    }
    
    func reset() {
        choice = ""
        count = 1
        milkPercentage = 20
    }
}

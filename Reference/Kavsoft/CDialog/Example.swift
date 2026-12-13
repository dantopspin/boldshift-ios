//
//  ContentView.swift
//  CDialog
//
//  Created by Balaji Venkatesh on 25/11/26.
//

import SwiftUI

struct ContentView: View {
    @State private var showDialog: Bool = false
    @State private var config: ConfirmationConfig = .init()
    var body: some View {
        NavigationStack {
            List {
                Section("Usage") {
                    Text(
                    """
                    .**confirmationDialog(...)** {
                      // Action
                    }
                    """
                    )
                    .monospaced()
                }
                
                HStack(spacing: 12) {
                    Button("Dialog 1") {
                        loadConfig(style: .delete)
                        showDialog.toggle()
                    }
                    .buttonStyle(.glassProminent)
                    .tint(.red)
                    
                    Button("Dialog 2") {
                        loadConfig(style: .reset)
                        showDialog.toggle()
                    }
                    .buttonStyle(.glassProminent)
                    .tint(.orange)
                }
            }
            .listSectionSpacing(12)
            .navigationTitle("Confirmation Dialog")
        }
        .confirmationDialog(config: config, isPresented: $showDialog) {
            /// SOME TASK!
            try? await Task.sleep(for: .seconds(1.5))
        }
    }
    
    func loadConfig(style: ConfirmationStyle) {
        config.tint = style.tint
        config.symbol = style.symbol
        config.title = style.title
        config.description = style.description
        config.buttonText = style.buttonText
        config.processingButtonText = style.processingButtonText
        config.completedButtonText = style.completedButtonText
        config.buttonTextColor = style.buttonTextColor
        config.buttonProgressTint = style.buttonProgressTint
        config.cautionText = style.cautionText
    }
}

enum ConfirmationStyle {
    case delete
    case reset

    var tint: Color {
        switch self {
        case .delete: return .red
        case .reset: return Color(red: 0.90, green: 0.45, blue: 0.0)
        }
    }

    var symbol: String {
        switch self {
        case .delete: return "trash"
        case .reset: return "exclamationmark.triangle.fill"
        }
    }

    var title: String {
        switch self {
        case .delete: return "Delete Account?"
        case .reset: return "Reset Settings?"
        }
    }

    var description: String {
        switch self {
        case .delete:
            return "Your account and data will be deleted.\nThis action can't be undone."
        case .reset:
            return "All settings will return to their defaults.\nYour account and content stay safe."
        }
    }

    var buttonText: String {
        switch self {
        case .delete: return "Hold to Delete"
        case .reset: return "Hold to Reset"
        }
    }

    var processingButtonText: String {
        switch self {
        case .delete: return "Deleting..."
        case .reset: return "Resetting..."
        }
    }

    var completedButtonText: String {
        switch self {
        case .delete: return "Deleted"
        case .reset: return "Reset Complete"
        }
    }

    var buttonTextColor: Color {
        switch self {
        case .delete: return .white
        case .reset: return .white
        }
    }

    var buttonProgressTint: Color {
        switch self {
        case .delete: return .black
        case .reset: return Color(red: 0.55, green: 0.25, blue: 0.0)
        }
    }

    var cautionText: String? {
        switch self {
        case .delete: return "Caution: This action cannot be undone."
        case .reset: return "Warning: Your preferences will be restored to default."
        }
    }
}

#Preview {
    ContentView()
}

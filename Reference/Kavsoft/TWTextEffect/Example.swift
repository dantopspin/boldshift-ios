//
//  ContentView.swift
//  TWTextEffect
//
//  Created by Balaji Venkatesh on 31/08/26.
//

import SwiftUI

struct ContentView: View {
    @State private var showOnboarding: Bool = false
    @State private var onBoardingConfig: TypeWriterConfig = .init(
        font: .system(size: 30, weight: .bold, design: .rounded),
        typingIndicatorSize: .init(width: 22, height: 3.0),
        initialDelay: 0.55
    )
    var body: some View {
        NavigationStack {
            List {
                Section("Usage") {
                    Text(
                    """
                    **TypeWriterTextView(**
                      config: onBoardingConfig,
                      texts: texts
                    **)**
                    """
                    )
                    .monospaced()
                }
                
                Section("Typing Pause Intensity") {
                    Picker("", selection: $onBoardingConfig.typingPauseIntensity) {
                        Text("None")
                            .tag(TypeWriterConfig.PauseIntensity.none)
                        
                        Text("Medium")
                            .tag(TypeWriterConfig.PauseIntensity.medium)
                        
                        Text("Full")
                            .tag(TypeWriterConfig.PauseIntensity.full)
                    }
                    .pickerStyle(.segmented)
                }
                
                Section("Typing Duration") {
                    Slider(value: $onBoardingConfig.typingDuration, in: 0.45...1.2)
                        .onChange(of: onBoardingConfig.typingDuration) { oldValue, newValue in
                            onBoardingConfig.dismissDuration = newValue / 2
                        }
                }
                
                Toggle("Enable Fading", isOn: $onBoardingConfig.enableTextFading)
                
                Button("Open OnBoarding View") {
                    showOnboarding.toggle()
                }
            }
            .navigationTitle("TypeWriter Text Effect")
            .toolbarTitleDisplayMode(.inline)
        }
        .fullScreenCover(isPresented: $showOnboarding) {
            OnBoardingView(onBoardingConfig: $onBoardingConfig)
        }
    }
}

struct OnBoardingView: View {
    @Binding var onBoardingConfig: TypeWriterConfig
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        let texts = [
            "Welcome to Apple",
            "Discover iPhone",
            "Explore Mac",
            "Experience Airpods",
            "Meet Apple Watch"
        ]
        
        VStack(spacing: 15) {
            TypeWriterTextView(
                config: onBoardingConfig,
                texts: texts
            )
            .frame(maxHeight: .infinity)
            
            VStack(spacing: 15) {
                Button(action: {
                    
                }, label: {
                    Text("Continue")
                        .padding(.vertical, 4)
                })
                .buttonStyle(.glassProminent)
                .buttonSizing(.flexible)
                
                Text("By clicking continue you agree to our Terms of Service\nand Privacy Policy.")
                    .font(.caption2)
                    .foregroundStyle(.gray)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: 350)
        }
        .frame(maxWidth: .infinity)
        .padding(15)
        .overlay(alignment: .topTrailing) {
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.title3)
                    .frame(width: 20, height: 30)
            }
            .buttonStyle(.glass)
            .padding(.horizontal, 10)
        }
        .fontDesign(.rounded)
    }
}

#Preview {
    ContentView()
}

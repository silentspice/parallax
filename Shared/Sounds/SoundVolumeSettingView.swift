//
//  SoundVolumeSettingView.swift
//  Parallax
//
//  The Sound Volume row (SSS-360), in Preferences on macOS and Settings on
//  iPad and Apple TV. One volume for every game sound, 0 (off) to 100%.
//  The device's mute switch and volume still apply on top of it.
//

import SwiftUI

struct SoundVolumeSettingView: View {
    @AppStorage(SoundVolume.storageKey) private var percent = SoundVolume.defaultPercent

    /// The Apple TV has no slider, so it steps.
    static let step = 10

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Sound Volume")
                    .font(.headline)
                Spacer()
                Text(SoundVolume.label(percent: percent))
                    .monospacedDigit()
                    .foregroundColor(.secondary)
            }
            control
            Text("How loud the game's sounds are. Your device's mute switch and volume still apply.")
                .font(.footnote)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .onAppear {
            // Carries an old "sound off" over into the setting.
            percent = SoundVolume.percent(in: .standard)
        }
    }

    @ViewBuilder
    private var control: some View {
        #if os(tvOS)
        HStack(spacing: 30) {
            Button("Quieter") { percent = SoundVolume.clamped(percent - Self.step) }
                .disabled(percent <= SoundVolume.range.lowerBound)
            Button("Louder") { percent = SoundVolume.clamped(percent + Self.step) }
                .disabled(percent >= SoundVolume.range.upperBound)
        }
        #else
        Slider(value: Binding(get: { Double(percent) },
                              set: { percent = SoundVolume.clamped(Int($0.rounded())) }),
               in: Double(SoundVolume.range.lowerBound)...Double(SoundVolume.range.upperBound),
               step: 5) {
            Text("Sound Volume")
        } minimumValueLabel: {
            Image(systemName: "speaker.slash.fill").accessibilityLabel("Off")
        } maximumValueLabel: {
            Image(systemName: "speaker.wave.3.fill").accessibilityLabel("Full")
        }
        .labelsHidden()
        .tint(BrandColors.cyan)
        .accessibilityValue(SoundVolume.label(percent: percent))
        #endif
    }
}

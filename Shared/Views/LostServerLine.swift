//
//  LostServerLine.swift
//  Parallax
//
//  On the server list after the app left a server on its own: why it left
//  (SSS-311), and under it what the server said last, if it said
//  something just before. Shows nothing otherwise.
//

import SwiftUI

struct LostServerLine: View {
    @EnvironmentObject var connectionManager: ServerConnectionManager

    var body: some View {
        if let lost = connectionManager.lostServer {
            VStack(alignment: .leading, spacing: 2) {
                Label(lost.message, systemImage: "exclamationmark.triangle")
                    .font(.callout)
                    .foregroundColor(.yellow)
                    .accessibilityIdentifier("lostServerLine")
                if let lastWords = connectionManager.lostServerLastWords {
                    Text("The server said: \(lastWords)")
                        .font(.footnote)
                        .foregroundColor(.secondary)
                        .accessibilityIdentifier("lostServerLastWords")
                }
            }
        }
    }
}

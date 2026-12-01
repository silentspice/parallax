//
//  MessagesView.swift
//  ParallaxiPad
//
//  Created by Darrell Root on 6/10/20.
//  Copyright © 2020 Darrell Root. All rights reserved.
//

import SwiftUI
import Combine
import NetrekProtocol

struct MessagesView: View {
    @ObservedObject var universe: Universe
    // Muted players and, with the switch off, all other players' chat are
    // left out (SSS-285).
    @ObservedObject private var chatSafety = ChatSafety.shared

    var body: some View {
        VStack(alignment: .leading) {
            ForEach(chatSafety.visibleMessages(last: 15)) { message in
                #if os(iOS)
                Text(message.text)
                    .font(.headline)
                    .chatMessageMenu(message)
                #else
                Text(message.text)
                    .font(.headline)
                #endif
            }
        }
    }
}

/*struct MessagesView_Previews: PreviewProvider {
    static var previews: some View {
        MessagesView()
    }
}*/

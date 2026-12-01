//
//  Globals.swift
//  Netrek
//
//  Created by Darrell Root on 3/1/19.
//  Copyright © 2019 Network Mom LLC. All rights reserved.
//

import Foundation

// The protocol constants (PACKET_SIZES, name length, socket versions) live
// in the NetrekProtocol package.

let UPDATE_RATE = 20  // number of attempts to update per second

let WELLKNOWNSERVERS = [
    "localhost",
    "pickled.netrek.org",
    "continuum.us.netrek.org"
]
let WELLKNOWNPORT = 2592

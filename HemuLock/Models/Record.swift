//
//  Record.swift
//  HemuLock
//
//  Created by hades on 2024/1/20.
//

import Foundation

struct Record: Identifiable {
    var id: Int
    var event: String
    var isNotify: Bool
    var time: Date = Date()
}

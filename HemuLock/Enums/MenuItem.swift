//
//  MenuItem.swift
//  HemuLock
//
//  Created by hades on 2024/1/22.
//

import Foundation

enum MenuItem: Int, CaseIterable {
    case appInfo = 1001
    case event = 1002
    case notify = 1003
    case notifyTest = 1004

    case setScript = 1005
    case setDoNotDisturb = 1006
    case setLaunchAtLogin = 1007
    case setEventRecord = 1008
    
    case eventRecord = 1009
    case features = 1010
    case keepAwake = 1012
    case cancelKeepAwake = 1013
    case keepAwakeStatus = 1014
    case autoLock = 1015
    case selectDevice = 1016
    case access = 1017

    var tag: Int {
        return rawValue
    }
}

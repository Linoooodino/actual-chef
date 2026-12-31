//
//  ChefWidgetBundle.swift
//  ChefWidget
//
//  Created by Lino Kaethner on 31.12.26.
//

import WidgetKit
import SwiftUI

@main
struct ChefWidgetBundle: WidgetBundle {
    var body: some Widget {
        ChefWidget()
        CookTimerLiveActivity()
    }
}

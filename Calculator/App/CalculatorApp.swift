import SwiftUI
import UIKit

@main struct CalculatorApp: App {
    var body: some Scene {
        WindowGroup {
            if UIDevice.current.userInterfaceIdiom == .pad { PadRoot() } else { PhoneRoot() }
        }
    }
}

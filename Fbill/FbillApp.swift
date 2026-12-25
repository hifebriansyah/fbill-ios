import SwiftUI

@main
struct FbillApp: App {
    @State private var model = AppModel()

    var body: some Scene {
        WindowGroup { Root(model: model).preferredColorScheme(.light).tint(.accentRed) } // like the website, which has one theme only
    }
}

import Foundation

extension Notebook {
    func finishHomeSetup() async {}
    func permitsFixture(_ url: URL) -> Bool {
        FixtureAccess.allows(url,roots:[Bundle.main.bundleURL,root])
    }
}

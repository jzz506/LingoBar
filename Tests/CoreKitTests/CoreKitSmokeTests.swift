import CoreKit
import Testing

@Test
func coreKitExposesApplicationMetadata() {
    #expect(LingoBarCore.applicationName == "LingoBar")
    #expect(LingoBarCore.bundleIdentifier == "com.lingobar.LingoBar")
    #expect(LingoBarCore.minimumSystemVersion == "14.0")
    #expect(LingoBarCore.marketingVersion == "0.1.0")
    #expect(LingoBarCore.buildVersion == "1")
}

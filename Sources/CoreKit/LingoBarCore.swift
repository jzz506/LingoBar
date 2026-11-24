/// Stable, UI-independent metadata shared by the application and its tests.
///
/// This namespace is deliberately small. Models, persistence, logging, and
/// provider code belong to later P0 tasks, not to the application skeleton.
public enum LingoBarCore: Sendable {
    public static let applicationName = "LingoBar"

    /// Provisional identifier. Confirm before signing or distributing a build.
    public static let bundleIdentifier = "com.lingobar.LingoBar"

    public static let marketingVersion = "0.1.0"
    public static let buildVersion = "1"
    public static let minimumSystemVersion = "14.0"
}

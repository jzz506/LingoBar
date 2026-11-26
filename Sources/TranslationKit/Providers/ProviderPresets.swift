import CoreKit
import Foundation

/// First-run, non-secret provider presets. No remote paid provider is enabled
/// or contacted automatically; local presets stay disabled until the user picks
/// an installed model.
public enum ProviderPresets {
    public static func firstRun() -> [ProviderConfig] {
        [
            ProviderConfig(
                id: "mock",
                kind: .translation,
                name: "Mock",
                baseURL: nil,
                model: nil,
                options: ["providerType": "mock"],
                isEnabled: true,
                sortOrder: 0
            ),
            ProviderConfig(
                id: LocalProviderService.ollama.rawValue,
                kind: .translation,
                name: LocalProviderService.ollama.displayName,
                baseURL: LocalProviderService.ollama.defaultBaseURL,
                model: nil,
                options: ["providerType": LocalProviderService.ollama.rawValue],
                isEnabled: false,
                sortOrder: 10
            ),
            ProviderConfig(
                id: LocalProviderService.lmstudio.rawValue,
                kind: .translation,
                name: LocalProviderService.lmstudio.displayName,
                baseURL: LocalProviderService.lmstudio.defaultBaseURL,
                model: nil,
                options: ["providerType": LocalProviderService.lmstudio.rawValue],
                isEnabled: false,
                sortOrder: 20
            ),
            ProviderConfig(
                id: AlibabaModelStudioProvider.providerID,
                kind: .translation,
                name: "Alibaba Cloud Model Studio",
                baseURL: AlibabaModelStudioRegion.singapore.baseURL(workspaceID: nil),
                model: nil,
                options: [
                    "providerType": AlibabaModelStudioProvider.providerID,
                    "region": AlibabaModelStudioRegion.singapore.rawValue
                ],
                isEnabled: false,
                sortOrder: 30
            ),
            ProviderConfig(
                id: CommandCodeProvider.providerID,
                kind: .translation,
                name: "Command Code",
                baseURL: CommandCodeProvider.defaultBaseURL,
                model: nil,
                options: [
                    "providerType": CommandCodeProvider.providerID,
                    "apiFormat": ProviderAPIFormat.automatic.rawValue
                ],
                isEnabled: false,
                sortOrder: 40
            )
        ]
    }
}
protocol TranslationEngine {
    func translate(
        _ text: String,
        from sourceLanguage: String?,
        to targetLanguage: String
    ) async throws -> String
}

enum TranslationEngineKind {
    case google
    case onDevice
    case onDeviceWithDownload
}

let translationTimeLimit = 15.0

extension TranslationEngineKind {
    func toEngine() -> any TranslationEngine {
        switch self {
        case .google:
            GoogleTranslationEngine()
        case .onDevice:
            OnDeviceTranslationEngine(timeLimit: translationTimeLimit)
        case .onDeviceWithDownload:
            // Apple's download sheet waits for the user, so a limit here would put an error over it.
            OnDeviceTranslationEngine(timeLimit: nil)
        }
    }
}

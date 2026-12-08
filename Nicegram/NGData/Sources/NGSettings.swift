import FeatPremium
import FeatBilling
import Foundation
import NGAppCache

@propertyWrapper
public struct NGStorage<T: Codable> {
    private let key: String
    private let defaultValue: T

    public init(key: String, defaultValue: T) {
        self.key = "ng:" + key
        self.defaultValue = defaultValue
    }

    public var wrappedValue: T {
        get {
            if #available(iOS 13.1, *) {
                // Read value from UserDefaults
                guard let data = UserDefaults.standard.object(forKey: key) as? Data else {
                    // Return defaultValue when no data in UserDefaults
                    return defaultValue
                }

                // Convert data to the desire data type
                let value = try? JSONDecoder().decode(T.self, from: data)
                return value ?? defaultValue
            } else {
                // Fixes for old iOS
                return UserDefaults.standard.object(forKey: key) as? T ?? defaultValue
            }
        }
        set {
            if #available(iOS 13.1, *) {
                // Convert newValue to data
                let data = try? JSONEncoder().encode(newValue)
                
                // Set value to UserDefaults
                UserDefaults.standard.set(data, forKey: key)
            } else {
                // Fixes for old iOS
                UserDefaults.standard.set(newValue, forKey: key)
            }
        }
    }
}

public struct NGSettings {
    @NGStorage(key: "ignoreTranslate", defaultValue: [])
    public static var ignoreTranslate: [String]
    
    @NGStorage(key: "lastFolder", defaultValue: -1)
    public static var lastFolder: Int32
    
    @NGStorage(key: "oneTapTr", defaultValue: true)
    public static var oneTapTr: Bool
    
    @NGStorage(key: "rememberFolderOnExit", defaultValue: false)
    public static var rememberFolderOnExit: Bool
    
    @NGStorage(key: "useIgnoreLanguages", defaultValue: false)
    public static var useIgnoreLanguages: Bool
    
    // MARK: App Settings
    @NGStorage(key: "fixNotifications", defaultValue: false)
    public static var fixNotifications: Bool
    
    @NGStorage(key: "hideNotifyAccount", defaultValue: false)
    public static var hideNotifyAccount: Bool
    
    @NGStorage(key: "hidePhoneSettings", defaultValue: false)
    public static var hidePhoneSettings: Bool
    
    @NGStorage(key: "recordAllCalls", defaultValue: false)
    public static var recordAllCalls: Bool
    
    @NGStorage(key: "sendWithEnter", defaultValue: false)
    public static var sendWithEnter: Bool
    
    @NGStorage(key: "shareChannelsInfo", defaultValue: false)
    public static var shareChannelsInfo: Bool
    
    @NGStorage(key: "shouldDownloadVideo", defaultValue: false)
    public static var shouldDownloadVideo: Bool
    
    @NGStorage(key: "showContactsTab", defaultValue: true)
    public static var showContactsTab: Bool

    /// Applies only when the server's gate (`isNewsFeedEnabled`) offers News to the account; the tab toggles are independent.
    @NGStorage(key: "showNewsTab", defaultValue: true)
    public static var showNewsTab: Bool
    
    @NGStorage(key: "showGmodIcon", defaultValue: true)
    public static var showGmodIcon: Bool
    
    @NGStorage(key: "showNicegramButtonInChat", defaultValue: true)
    public static var showNicegramButtonInChat: Bool
    
    @NGStorage(key: "showProfileId", defaultValue: true)
    public static var showProfileId: Bool
    
    @NGStorage(key: "showRegDate", defaultValue: true)
    public static var showRegDate: Bool
    
    @NGStorage(key: "useRearCamTelescopy", defaultValue: false)
    public static var useRearCamTelescopy: Bool
}

public struct NGWebSettings {
    // MARK: Remote Settings
    @NGStorage(key: "syncPins", defaultValue: false)
    static var syncPins: Bool
    
    @NGStorage(key: "restricted", defaultValue: [])
    static var resticted: [Int64]
    
    @NGStorage(key: "RR", defaultValue: [])
    static var RR: [String]
    
    @NGStorage(key: "allowed", defaultValue: [])
    static var allowed: [Int64]
      
}


public struct NGSharedSettings {
    let UD = UserDefaults(suiteName: "group.\(Bundle.main.bundleIdentifier!)")

    public init() {}
}

public var VarNGSharedSettings = NGSharedSettings()

public func checkPremium(completion: @escaping (Bool) -> Void) {
    Task { @MainActor in
        let subscriptionStatusesRefresher = BillingContainer.shared.subscriptionStatusesRefresher()
        await subscriptionStatusesRefresher.refresh()
        
        completion(isPremium())
    }
}

public func isPremium() -> Bool {
    PremiumContainer.shared.getPremiumStatusUseCase()().premium.activeLocally
}

public func isPremiumPlus() -> Bool {
    PremiumContainer.shared.getPremiumStatusUseCase()().premiumPlus.activeLocally
}

public func usetrButton() -> [(Bool, [String])] {
    var ignoredLangs = NGSettings.ignoreTranslate
    if !NGSettings.useIgnoreLanguages {
        ignoredLangs = []
    }
    return [(NGSettings.oneTapTr, ignoredLangs)]
}

public class SystemNGSettings {
    let UD = UserDefaults.standard
    
    public init() {}
    
    public var dbReset: Bool {
        get {
            return UD.bool(forKey: "ng_db_reset")
        }
        set {
            UD.set(newValue, forKey: "ng_db_reset")
        }
    }
    
    public var isDoubleBottomOn: Bool {
        get {
            return UD.bool(forKey: "isDoubleBottomOn")
        }
        set {
            UD.set(newValue, forKey: "isDoubleBottomOn")
        }
    }
    
    public var inDoubleBottom: Bool {
        get {
            return UD.bool(forKey: "inDoubleBottom")
        }
        set {
            UD.set(newValue, forKey: "inDoubleBottom")
        }
    }
}

public var VarSystemNGSettings = SystemNGSettings()

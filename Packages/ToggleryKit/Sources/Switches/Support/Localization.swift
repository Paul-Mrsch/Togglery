import Foundation

/// Every text of the app goes through this table. The key is the English text itself.
public func L(_ key: String) -> String {
    Bundle.module.localizedString(forKey: key, value: key, table: nil)
}

public func L(_ key: String, _ arguments: any CVarArg...) -> String {
    String(format: L(key), locale: .current, arguments: arguments)
}

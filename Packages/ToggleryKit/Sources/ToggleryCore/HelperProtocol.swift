import Foundation

/// The only things the administrator helper can do. It takes no path, command or text from the app.
@objc public protocol HelperProtocol {
    func setLowPowerMode(_ on: Bool, reply: @escaping @Sendable (Bool) -> Void)
}

public enum HelperInfo {
    public static let machService = "com.pmareschi.togglery.helper"
    public static let plistName = "com.pmareschi.togglery.helper.plist"
    public static let appIdentifier = "com.pmareschi.togglery"

    /// Code signature required on the other side: this identifier, signed by the same Apple team.
    public static func requirement(identifier: String, team: String) -> String {
        "anchor apple generic and identifier \"\(identifier)\" and certificate leaf[subject.OU] = \"\(team)\""
    }

    /// The Apple team that signed the running program.
    public static var currentTeam: String? {
        var code: SecCode?
        var staticCode: SecStaticCode?
        var info: CFDictionary?
        guard SecCodeCopySelf([], &code) == errSecSuccess, let code,
              SecCodeCopyStaticCode(code, [], &staticCode) == errSecSuccess, let staticCode,
              SecCodeCopySigningInformation(staticCode, SecCSFlags(rawValue: kSecCSSigningInformation), &info) == errSecSuccess
        else { return nil }
        return (info as? [String: Any])?[kSecCodeInfoTeamIdentifier as String] as? String
    }
}

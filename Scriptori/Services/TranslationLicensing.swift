import Foundation
import ScriptoriKit
import StoreKit

/// The King James Version is under Crown copyright in the United Kingdom, and the app has no
/// licence to publish it there. A reader counts as in the UK if any sign says so: the App Store
/// account's country (where they download and pay, so a UK card), the device's region, or a UK
/// time zone. The Crown Dependencies (Jersey, Guernsey, the Isle of Man) are treated the same.
///
/// A reader in the UK is never shown the KJV: it is left out of every version picker, and a
/// saved KJV choice reads in `fallback` instead. The saved choice itself is left alone, so a
/// reader who was only travelling gets it back once they're no longer in the UK.
enum TranslationLicensing {
    /// What a UK reader reads instead of the KJV: the closest of the others to it.
    static let fallback: BibleTranslation = .asv

    /// ISO 3166-1 alpha-3, as `Storefront.countryCode` gives it.
    private static let restrictedStorefronts: Set<String> = ["GBR", "JEY", "GGY", "IMN"]
    /// ISO 3166-1 alpha-2, as `Locale.Region` gives it.
    private static let restrictedRegions: Set<String> = ["GB", "UK", "JE", "GG", "IM"]
    private static let restrictedTimeZones: Set<String> = ["Europe/London", "Europe/Jersey", "Europe/Guernsey", "Europe/Isle_of_Man", "Europe/Belfast", "GB", "GB-Eire"]

    /// Whether the KJV must be hidden. `storefrontCountry` is the App Store's country code, if known.
    static func isKJVRestricted(storefrontCountry: String?) -> Bool {
        if let country = storefrontCountry?.uppercased(), restrictedStorefronts.contains(country) { return true }
        if let region = Locale.current.region?.identifier.uppercased(), restrictedRegions.contains(region) { return true }
        if restrictedTimeZones.contains(TimeZone.current.identifier) { return true }
        return false
    }

    /// The versions a reader may pick.
    static func available(kjvRestricted: Bool) -> [BibleTranslation] {
        kjvRestricted ? BibleTranslation.allCases.filter { $0 != .kjv } : BibleTranslation.allCases
    }

    /// What `choice` is read in: itself, unless it's the KJV and the reader is in the UK.
    static func resolve(_ choice: BibleTranslation, kjvRestricted: Bool) -> BibleTranslation {
        kjvRestricted && choice == .kjv ? fallback : choice
    }

    /// The App Store account's country, or `nil` if the store can't say yet.
    static func currentStorefrontCountry() async -> String? {
        await Storefront.current?.countryCode
    }
}

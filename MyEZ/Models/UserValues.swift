//
//  UserValues.swift
//  MyEZ
//
//  Created by Javier Gomez on 10/15/17.
//  Copyright © 2017 JDev. All rights reserved.
//

import Foundation
import Firebase

struct UserValues {
    var name: String
    var userId: String
    var email: String
    var zipCode: String
    var website: String
    var companyName: String
    var phone: String
    var businessType: String
    var about: String
    var profileImageUrl: String
    var typeUser: String
    var weight: Int
    var subscribed: Bool
    var showWalk: Bool
}

struct AppUser: Codable {
    let uid: Int
    let name: String
    let email: String
    let typeUser: String
    let ownwedWeight: Int
    var completedSigningUp: Bool
    var profileImageUrl: String?
}

// FIXME: Global mutable state shared across AuthService, ProfileViewModel, and view controllers.
// This makes thread safety, testability, and state tracking unpredictable.
// Should be owned by a single source of truth (e.g. a UserSession / AppState object) and
// injected where needed rather than mutated as a global variable.
var userInformation = UserValues(name: "", userId: "", email: "", zipCode: "", website: "", companyName: "", phone: "", businessType: "", about: "", profileImageUrl: "", typeUser: "", weight: 0, subscribed: false, showWalk: true)

struct UnitInfo {
    var skuUnit: String
    var imageUnit: NSData
    
    init(model: String, imageUnit: NSData) {
        self.skuUnit = model
        self.imageUnit = imageUnit
    }
}

// FIXME: Global mutable state — same problem as `userInformation` above.
var userUnits = [String:UnitInfo]()


struct UserExtraInfo {
    var completedSigningUp: Bool
    var myez = [String]()
}

// FIXME: Global mutable state — same problem as `userInformation` above.
var extraInfo = UserExtraInfo(completedSigningUp: false, myez : [""])


func checkTypeUser(weightUnits: Int) -> String {
    switch weightUnits {
    case 0..<1000:
        return "minimumweight"
    case 1000..<2000:
        return "flyweight"
    case 2000..<4000:
        return "bantamweight"
    case 4000..<6000:
        return "featherweight"
    case 6000..<9000:
        return "lightweight"
    case 9000..<13000:
        return "middleweight"
    default:
        return "heavyweight"
    }
}

// MARK: - Leaderboard display name

/// The name shown beside a score on the monthly leaderboard.
///
/// This lives in one place on purpose. The leaderboard row is created by an
/// `increment` on `score` alone, so unless something writes `display` the row renders
/// as "—". It is also keyed by month, so a value written in one month says nothing
/// about the next — every writer has to refresh it, not just set it once.
enum LeaderboardDisplay {

    /// `yyyy-MM`, the key the `leaderboards` node is bucketed by.
    static var currentMonthKey: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM"
        return formatter.string(from: Date())
    }

    /// Company name, else the person's name, else the zip code. "EZ Member" if all three
    /// are blank, so a row never renders empty.
    static func value(company: String, name: String, zipCode: String) -> String {
        for candidate in [company, name, zipCode] {
            let trimmed = candidate.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty { return trimmed }
        }
        return "EZ Member"
    }

    /// Reads the profile and refreshes this month's `display`. Call it wherever points are
    /// awarded. The profile is read rather than taken from `userInformation` because that
    /// global only carries the company and zip after a fresh sign-in or a visit to Profile —
    /// on a relaunch with a restored session it would hand back a worse fallback and
    /// overwrite a good value.
    static func sync(uid: String, db: DatabaseReference) {
        guard !uid.isEmpty else { return }
        db.child("users").child(uid).observeSingleEvent(of: .value) { snapshot in
            let profile = snapshot.value as? [String: Any] ?? [:]
            let display = value(company: string(in: profile, keys: ["company_name", "companyName"]),
                                name: string(in: profile, keys: ["name", "fullName"]),
                                zipCode: string(in: profile, keys: ["zipCode", "zipcode", "zip_code", "zip"]))
            db.child("leaderboards").child(currentMonthKey).child(uid).child("display")
                .setValue(display)
            print("✅ Leaderboard display -> \(display)")
        }
    }

    /// Firebase key spellings are inconsistent; read through the aliases.
    private static func string(in dict: [String: Any], keys: [String]) -> String {
        for key in keys {
            if let value = dict[key] as? String { return value }
        }
        return ""
    }
}


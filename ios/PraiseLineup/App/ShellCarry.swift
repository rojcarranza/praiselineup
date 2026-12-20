import SwiftUI

/// What the shell keeps when it changes shape, and what it drops when the ground under a page goes (PLS-492 shell-place).
/// The iPhone shell keeps Sunday pages and Settings in one `NavigationPath`, the iPad shell keeps them in two arrays. A size class change
/// swaps one shell for the other, so these rules read the phone's stack, rebuild it, and map one onto the other. They are pure: the
/// root view holds the values and applies the answers. Only the single-group (church or band) layout reads these stacks: the several-groups
/// Lineup tab and the Just me Practice keep their own pages, which are not carried.
enum ShellCarry {
    /// The pages a phone's Sunday stack holds, bottom first: the Sunday routes, then Settings with its own routes (`.root` first).
    struct Stack: Equatable {
        var sunday: [SundayRoute] = []
        var settings: [SettingsRoute] = []
    }

    /// Reads a phone stack back. A path that holds anything else, or that cannot be read, answers nil and nothing is carried.
    /// `NavigationPath.codable` lists the pushed values from the top down as pairs of a type name and the value's JSON.
    static func stack(of path: NavigationPath) -> Stack? {
        guard !path.isEmpty else { return Stack() }
        guard let codable = path.codable, let data = try? JSONEncoder().encode(codable),
            let items = try? JSONDecoder().decode([String].self, from: data), items.count == path.count * 2
        else { return nil }
        var stack = Stack()
        let decoder = JSONDecoder()
        for pair in stride(from: items.count - 2, through: 0, by: -2) {
            let type = items[pair]
            let json = Data(items[pair + 1].utf8)
            if type == String(reflecting: SundayRoute.self), let route = try? decoder.decode(SundayRoute.self, from: json) {
                stack.sunday.append(route)
            } else if type == String(reflecting: SettingsRoute.self), let route = try? decoder.decode(SettingsRoute.self, from: json) {
                stack.settings.append(route)
            } else {
                return nil
            }
        }
        return stack
    }

    static func path(of stack: Stack) -> NavigationPath {
        var path = NavigationPath()
        for route in stack.sunday { path.append(route) }
        for route in stack.settings { path.append(route) }
        return path
    }

    struct Place: Equatable {
        var section: AppSection
        var settingsPath: [SettingsRoute]
        var sundayPath: [SundayRoute]
        var libraryPath: [LibraryRoute] = []
        var phoneStack = Stack()
    }

    private static func isSong(_ route: SundayRoute) -> Bool { if case .song = route { true } else { false } }

    /// The iPhone became an iPad layout: Settings, open in the phone's stack while the person is on Sunday, opens as the Settings section
    /// with its pages; on another tab the tab stays. The Sunday pages go to the iPad's column, with one song at the front as that layout shows it.
    static func toPad(_ stack: Stack, section: AppSection, settingsPath: [SettingsRoute]) -> Place {
        let songs = stack.sunday.filter(isSong).prefix(1)
        let place = Place(section: section, settingsPath: settingsPath, sundayPath: Array(songs) + stack.sunday.filter { !isSong($0) })
        guard section == .sunday, !stack.settings.isEmpty else { return place }
        return Place(section: .settings, settingsPath: Array(stack.settings.drop { $0 == .root }), sundayPath: place.sundayPath)
    }

    /// The iPad layout became an iPhone: the Settings section opens from Sunday with its pages pushed, and the Sunday pages that stand
    /// alone (the schedule, a date, an event) come across. The song the iPad chose for its detail column does not: the iPad picks the first
    /// one itself, so carrying it would put a chart on the phone nobody opened.
    static func toPhone(section: AppSection, settingsPath: [SettingsRoute], sundayPath: [SundayRoute]) -> (section: AppSection, stack: Stack) {
        var stack = Stack(sunday: sundayPath.filter { !isSong($0) })
        guard section == .settings else { return (section, stack) }
        stack.settings = [.root] + settingsPath
        return (.sunday, stack)
    }

    /// A launch on an iPhone with `-plRoute` set to a Settings page opens it from Sunday: Settings is behind the avatar there.
    static func launchOnPhone(section: AppSection, settingsPath: [SettingsRoute]) -> (section: AppSection, stack: Stack)? {
        guard section == .settings else { return nil }
        return (.sunday, Stack(settings: [.root] + settingsPath))
    }

    /// Routes to a song the open group no longer has are dropped; the page would say Song not found.
    static func pruned(_ routes: [SundayRoute], songExists: (String) -> Bool) -> [SundayRoute] {
        routes.filter { if case .song(let id, _) = $0 { songExists(id) } else { true } }
    }

    static func pruned(_ routes: [LibraryRoute], songExists: (String) -> Bool) -> [LibraryRoute] {
        routes.filter { if case .song(let id) = $0 { songExists(id) } else { true } }
    }

    static func pruned(_ stack: Stack, songExists: (String) -> Bool) -> Stack {
        Stack(sunday: pruned(stack.sunday, songExists: songExists), settings: stack.settings)
    }

    /// Where the app stands after sign-out: Sunday, with no page open in either shell, so the next sign-in does not open on Settings or on
    /// a song of a group that is gone.
    static func signedOut(_ place: Place) -> Place {
        Place(section: .sunday, settingsPath: [], sundayPath: [])
    }
}

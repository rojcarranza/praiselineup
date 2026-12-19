import Foundation

/// The steps of the Getting started card on a group's home page (PLS-442): five for a leader, four for a member.
enum GroupGuideStep: String, CaseIterable, Identifiable {
    // A leader's.
    case invite, addSongs, choosePlayers, planDate, buildSetlist, publish
    // A member's.
    case seeSchedule, openSong, markReady, playStage
    var id: String { rawValue }

    /// Steps that need the group's setlist to be there before a member can do them.
    var needsSetlist: Bool { self == .openSong || self == .markReady || self == .playStage }
}

extension ChurchState {
    /// Where the open group's card state is kept: by the group's id, so it stays with the group while another group is open. The sample
    /// group (no signed-in church) keeps one under "sample".
    var guideKey: String { account?.church?.id.uuidString ?? "sample" }
}

extension ChurchStore {
    private var guideState: GettingStartedState? { state.groupGuide?[state.guideKey] }

    /// Whether this group's card applies to this person: they started or joined the group after it shipped, or turned it on in Settings.
    /// A group they were already in has no entry, so it shows nothing until Settings turns it on.
    private var guideEnrolled: Bool {
        guideState?.enrolled == true || LaunchState.current.flag("guide") == true
    }

    /// A group's home page, not Just me or first run. The sample group counts only when a test launch turns its card on (`guide=1`, which also turns it on for a group of the sample band).
    private var inGroup: Bool { !isJustMe && (state.account?.church != nil || LaunchState.current.flag("guide") == true) }

    /// The card's steps for this person in this group, in order.
    var groupGuideSteps: [GroupGuideStep] {
        guard isLeader else { return [.seeSchedule, .openSong, .markReady, .playStage] }
        return [.invite, .addSongs, words.isBand ? .planDate : .choosePlayers, .buildSetlist, .publish]
    }

    /// Whether the group has a setlist a member can see: the next date's has songs.
    var groupHasSetlist: Bool { !lineup.isEmpty }

    func isGroupStepDone(_ step: GroupGuideStep) -> Bool {
        // The sample group (a test launch) has its sample schedule; a group on the server has the dates it holds.
        let services = state.account?.church == nil ? state.serviceList() : state.services ?? []
        switch step {
        case .invite: return (state.account?.members.count ?? people.count) >= 2
        case .addSongs: return state.customSongs.contains { $0.own != true && !$0.starter }
        case .choosePlayers: return services.contains { !$0.assignments.isEmpty }
        case .planDate: return !services.isEmpty
        case .buildSetlist: return services.contains { !state.lineup(for: $0.id).entries.isEmpty }
        case .publish: return services.contains { $0.lineup.teamSees }
        case .seeSchedule: return guideState?.openedSchedule == true
        case .openSong: return guideState?.openedSong == true
        case .markReady: return state.serviceList().first.map { state.readyMarks.hasAny(on: $0.id) } ?? false
        case .playStage: return guideState?.playedStage == true
        }
    }

    var groupGuideDoneCount: Int { groupGuideSteps.filter(isGroupStepDone).count }

    private var groupGuideHasStepsLeft: Bool { groupGuideDoneCount < groupGuideSteps.count }

    /// The card shows on a group's home page for a person who started or joined the group after it shipped, until they hide it or finish; a finished card stays gone (`GettingStartedState.finished`).
    var showsGroupGuide: Bool { inGroup && guideEnrolled && guideState?.hidden != true && guideState?.finished != true && groupGuideHasStepsLeft }

    /// Settings offers the card for a group whose card is not showing and has steps left: hidden, or a group from before it shipped.
    var groupGuideOffered: Bool {
        inGroup && !showsGroupGuide && guideState?.finished != true && groupGuideHasStepsLeft && (state.account?.church != nil || guideEnrolled)
    }

    /// Notes that a card whose steps all read done is finished, for good (`GettingStartedState.finished`). The one writer of `finished`: `mutate` calls it
    /// after every change and the store calls it when it loads, so a person who finished before this was kept is noted on first read. A card is noted
    /// only in the context it shows in: Just me's, or the open group's once the person's card is on.
    func settleGuides() {
        if isJustMe {
            guard state.guide?.finished != true, guideDoneCount == guideSteps.count else { return }
            markGuideFinished(group: nil)
        } else if inGroup, guideEnrolled, guideState?.finished != true, !groupGuideHasStepsLeft {
            markGuideFinished(group: state.guideKey)
        }
    }

    func hideGroupGuide() { mutateGroupGuide { $0.hidden = true } }
    func showGroupGuide() {
        mutateGroupGuide {
            $0.hidden = nil
            $0.enrolled = true
        }
    }

    /// A person started or joined a group: its card is on for them.
    func enrollGuide(group id: UUID) {
        mutate { state in
            var all = state.groupGuide ?? [:]
            var g = all[id.uuidString] ?? GettingStartedState()
            guard g.enrolled == nil else { return }
            g.enrolled = true
            all[id.uuidString] = g
            state.groupGuide = all
        }
    }

    /// A step the app notes when it happens. Only a group with its card on notes.
    func noteGroupGuide(_ change: (inout GettingStartedState) -> Void) {
        guard inGroup, guideEnrolled else { return }
        var g = guideState ?? GettingStartedState()
        let before = g
        change(&g)
        guard g != before else { return }
        mutate {
            var all = $0.groupGuide ?? [:]
            all[$0.guideKey] = g
            $0.groupGuide = all
        }
    }

    func noteScheduleOpened() { noteGroupGuide { $0.openedSchedule = true } }

    private func mutateGroupGuide(_ change: (inout GettingStartedState) -> Void) {
        mutate { state in
            var all = state.groupGuide ?? [:]
            var g = all[state.guideKey] ?? GettingStartedState()
            change(&g)
            all[state.guideKey] = g
            state.groupGuide = all
        }
    }
}

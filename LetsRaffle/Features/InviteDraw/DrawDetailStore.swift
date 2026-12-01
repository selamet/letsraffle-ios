import Foundation
import Observation

/// Loads an invite draw and performs organizer actions on it.
@MainActor
@Observable
final class DrawDetailStore {
    enum Phase: Equatable { case loading, loaded, failed(String) }

    let inviteCode: String
    private(set) var draw: DrawDetail?
    private(set) var phase: Phase = .loading
    var actionError: String?
    var isWorking = false
    var isSavingExclusion = false

    private let api: APIClient

    init(inviteCode: String, api: APIClient) {
        self.inviteCode = inviteCode
        self.api = api
    }

    static let minimumParticipants = 3

    var inviteURL: URL { AppConfig.inviteURL(for: inviteCode) }

    /// The backend treats the earliest participant as the organizer; it can't be removed.
    var organizerId: Int? {
        draw?.participants.min { $0.createdAt < $1.createdAt }?.id
    }

    var canExecute: Bool {
        guard let draw else { return false }
        return draw.status != .completed && draw.status != .inProgress
            && draw.participants.count >= Self.minimumParticipants && exclusionsFeasible
    }

    var exclusions: [DrawExclusion] { draw?.exclusions ?? [] }

    /// False while the "keep apart" pairs leave no possible draw.
    var exclusionsFeasible: Bool { draw?.exclusionsFeasible ?? true }

    func addExclusion(_ a: Int, _ b: Int, _ t: Strings) async {
        guard let draw else { return }
        isSavingExclusion = true
        defer { isSavingExclusion = false }
        do {
            _ = try await api.send(API.addExclusion(drawId: draw.id, participantIds: [a, b]))
            await load(t)
        } catch {
            actionError = error.userMessage(t)
        }
    }

    func removeExclusion(_ id: Int, _ t: Strings) async {
        guard let draw else { return }
        isSavingExclusion = true
        defer { isSavingExclusion = false }
        do {
            _ = try await api.send(API.deleteExclusion(drawId: draw.id, exclusionId: id))
            await load(t)
        } catch {
            actionError = error.userMessage(t)
        }
    }

    var isEditable: Bool {
        guard let draw else { return false }
        return draw.status == .active
    }

    func load(_ t: Strings) async {
        #if DEBUG
        // Visual QA without a backend: `-detailDemo YES`
        if UserDefaults.standard.bool(forKey: "detailDemo") {
            draw = DrawDetail(id: 7, drawType: .dynamic, status: .active, inviteCode: inviteCode, requireAddress: false,
                              requirePhone: false, drawDate: UserDefaults.standard.bool(forKey: "confirmDemoScheduled") ? .now.addingTimeInterval(86_400) : nil,
                              createdAt: .now, language: "TR", participants: Self.demoParticipants(UserDefaults.standard.integer(forKey: "confirmDemo")),
                              exclusions: UserDefaults.standard.bool(forKey: "exclusionsDemo") ? [DrawExclusion(id: 1, participantIds: [1, 2])] : nil,
                              exclusionsFeasible: true)
            phase = .loaded
            return
        }
        #endif
        do {
            draw = try await api.send(API.drawDetail(inviteCode: inviteCode))
            phase = .loaded
        } catch is CancellationError {
        } catch {
            if draw == nil { phase = .failed(error.userMessage(t)) } else { actionError = error.userMessage(t) }
        }
    }

    func remove(_ participant: Participant, _ t: Strings) async {
        guard let draw, participant.id != organizerId else { return }
        // Optimistic removal; reload on failure.
        self.draw = draw.removing(participant.id)
        do {
            _ = try await api.send(API.deleteParticipant(drawId: draw.id, participantId: participant.id))
            // Their pairs went with them; refresh whether the draw can still run.
            if draw.exclusions?.contains(where: { $0.participantIds.contains(participant.id) }) == true { await load(t) }
        } catch {
            actionError = error.userMessage(t)
            self.draw = draw
        }
    }

    func updateSchedule(_ date: Date?, _ t: Strings) async -> Bool {
        guard let draw else { return false }
        isWorking = true
        defer { isWorking = false }
        do {
            _ = try await api.send(API.updateSchedule(drawId: draw.id, date: date.map { InviteDraft.exactHour($0) }))
            await load(t)
            return true
        } catch {
            actionError = error.userMessage(t)
            return false
        }
    }

    #if DEBUG
    private static func demoParticipants(_ count: Int) -> [Participant] {
        let names = [("Ayşe", "Yılmaz"), ("Mehmet", "Demir"), ("Zeynep", "Kaya"), ("Can", "Öztürk"), ("Elif", "Şahin"), ("Burak", "Çelik"), ("Selin", "Arslan")]
        return (0..<min(count, names.count)).map { i in
            Participant(id: i + 1, firstName: names[i].0, lastName: names[i].1, email: "demo\(i)@letsraffle.co", address: nil, phone: nil, createdAt: .now)
        }
    }
    #endif

    func execute(_ t: Strings) async -> Bool {
        guard let draw, canExecute else { return false }
        isWorking = true
        defer { isWorking = false }
        do {
            _ = try await api.send(API.executeDraw(drawId: draw.id))
            await load(t)
            return true
        } catch {
            actionError = error.userMessage(t)
            return false
        }
    }
}

private extension DrawDetail {
    func removing(_ participantId: Int) -> DrawDetail {
        DrawDetail(
            id: id, drawType: drawType, status: status, inviteCode: inviteCode,
            requireAddress: requireAddress, requirePhone: requirePhone, drawDate: drawDate,
            createdAt: createdAt, language: language,
            participants: participants.filter { $0.id != participantId },
            exclusions: exclusions?.filter { !$0.participantIds.contains(participantId) },
            exclusionsFeasible: exclusionsFeasible
        )
    }
}

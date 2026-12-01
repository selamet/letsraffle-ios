import Foundation
import Observation

/// Local state for a manual draw before it is submitted.
@MainActor
@Observable
final class ManualDrawModel {
    static let minimumParticipants = 3

    var participants: [ParticipantInput] = []
    var isSubmitting = false
    var submitError: String?
    var completedDrawId: Int?
    /// Pairs of participants who must not draw each other.
    private(set) var exclusions: [ExclusionPair] = []

    struct ExclusionPair: Hashable {
        let a: UUID
        let b: UUID

        init(_ a: UUID, _ b: UUID) {
            (self.a, self.b) = a.uuidString < b.uuidString ? (a, b) : (b, a)
        }

        var key: String { "\(a.uuidString)|\(b.uuidString)" }
    }

    var canRun: Bool {
        participants.count >= Self.minimumParticipants && !isSubmitting && exclusionsFeasible
    }

    /// Pairs whose two people are both still in the list.
    var activeExclusions: [ExclusionPair] {
        let ids = Set(participants.map(\.id))
        return exclusions.filter { ids.contains($0.a) && ids.contains($0.b) }
    }

    var exclusionsFeasible: Bool {
        guard participants.count >= Self.minimumParticipants, !activeExclusions.isEmpty else { return true }
        return ExclusionMath.isPossible(count: participants.count, pairs: indexPairs)
    }

    private var indexPairs: [(Int, Int)] {
        let index = Dictionary(uniqueKeysWithValues: participants.enumerated().map { ($1.id, $0) })
        return activeExclusions.compactMap { pair in
            guard let a = index[pair.a], let b = index[pair.b] else { return nil }
            return (a, b)
        }
    }

    func addExclusion(_ a: UUID, _ b: UUID) {
        guard a != b else { return }
        let pair = ExclusionPair(a, b)
        if !exclusions.contains(pair) { exclusions.append(pair) }
    }

    func removeExclusion(key: String) {
        exclusions.removeAll { $0.key == key }
    }

    /// Returns a validation error message for the add/edit sheet, if any.
    /// Address and phone are always optional here: the organizer fills in what they know.
    func error(for candidate: ParticipantInput, editing id: UUID?, _ t: Strings) -> [ParticipantField: String] {
        var errors: [ParticipantField: String] = [:]
        if let e = Validation.requiredError(candidate.firstName, t) { errors[.firstName] = e }
        if let e = Validation.requiredError(candidate.lastName, t) { errors[.lastName] = e }
        if let e = Validation.emailError(candidate.email, t) {
            errors[.email] = e
        } else if participants.contains(where: { $0.id != id && $0.email.lowercased() == candidate.email.trimmed.lowercased() }) {
            errors[.email] = t.duplicateEmail
        }
        return errors
    }

    func upsert(_ candidate: ParticipantInput) {
        var clean = candidate
        clean.firstName = candidate.firstName.trimmed
        clean.lastName = candidate.lastName.trimmed
        clean.email = candidate.email.trimmed.lowercased()
        clean.address = candidate.address?.trimmed.nilIfEmpty
        clean.phone = candidate.phone?.trimmed.nilIfEmpty
        if let index = participants.firstIndex(where: { $0.id == candidate.id }) {
            participants[index] = clean
        } else {
            participants.append(clean)
        }
    }

    func remove(_ id: UUID) {
        participants.removeAll { $0.id == id }
        exclusions.removeAll { $0.a == id || $0.b == id }
    }

    func makeRequest(language: AppLanguage) -> ManualDrawRequest {
        ManualDrawRequest(
            addressRequired: false,
            phoneNumberRequired: false,
            language: language.rawValue,
            participants: participants,
            exclusions: indexPairs.map { [$0.0, $0.1] }
        )
    }

    func submit(api: APIClient, language: AppLanguage, _ t: Strings) async {
        guard canRun else { return }
        isSubmitting = true
        submitError = nil
        defer { isSubmitting = false }
        do {
            let response = try await api.send(API.createManualDraw(makeRequest(language: language)))
            completedDrawId = response.drawId
        } catch {
            submitError = error.userMessage(t)
        }
    }
}

enum ParticipantField: Hashable {
    case firstName, lastName, email, address, phone
}

extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}

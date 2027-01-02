import ClassApp
import Observation
import TriageKit
import UIKit

/// Shares and prints messages and moments, with the sheets of the system. `SharingSheets` shows what it asks for.
@Observable
final class SharingModel: SharePreparing {
    /// Something is being loaded for sharing or printing.
    private(set) var isWorking = false
    /// What the share sheet of the system offers. Nil closes it.
    var shared: Shareable?
    /// Why nothing was shared.
    var failure: SharingFailure?
    /// Whether the app asks if a message can go on without images that could not be loaded.
    private(set) var isAskingWithoutImages = false

    @ObservationIgnored let services: TriageServices
    @ObservationIgnored private var answer: CheckedContinuation<Bool, Never>?
    @ObservationIgnored private var task: Task<Void, Never>?

    init(services: TriageServices) { self.services = services }

    // MARK: - Commands

    func share(_ message: ListedMessage, as form: ShareForm) {
        run { [self] in
            switch form {
            case .text: return try await prepareText(of: message)
            case .attachments: return try await prepareAttachments(of: message)
            case .picture, .pdf:
                let document = try await document(of: message)
                guard await goesOnWithoutImages(document) else { return nil }
                return try await form == .pdf ? preparePDF(of: document) : preparePictures(of: document)
            }
        }
    }

    func share(_ files: [RemoteFile], of moment: Moment) {
        run { [self] in try await prepare(files, title: moment.entity?.fullname ?? "") }
    }

    func copyText(of message: ListedMessage, to pasteboard: UIPasteboard = .general) {
        run { [self] in
            if let text = try await prepareText(of: message).text, !Task.isCancelled { pasteboard.string = text }
            return nil
        }
    }

    func print(_ message: ListedMessage) {
        run { [self] in
            let document = try await document(of: message)
            if await goesOnWithoutImages(document), !Task.isCancelled { MessagePrinting.present(document) }
            return nil
        }
    }

    /// Waits until something is shared, or could not be.
    func waitUntilDone() async { await task?.value }

    /// Ends everything, such as at logout. What is being prepared then shows nothing later.
    func cancel() {
        task?.cancel()
        goOnWithoutImages(false)
        shared = nil
        failure = nil
    }

    /// Does the work, and opens the share sheet with its result.
    private func run(_ work: @escaping () async throws -> Shareable?) {
        if isWorking { return }
        isWorking = true
        task = Task {
            defer { isWorking = false }
            do {
                let result = try await work()
                if !Task.isCancelled { shared = result }
            } catch {
                if !Task.isCancelled { failure = SharingFailure(error) }
            }
        }
    }

    // MARK: - The question

    private func goesOnWithoutImages(_ document: MessageDocument) async -> Bool {
        guard document.lacksImages else { return true }
        return await withCheckedContinuation { continuation in
            answer = continuation
            isAskingWithoutImages = true
        }
    }

    /// The person answered the question about the missing images, or left it.
    func goOnWithoutImages(_ goesOn: Bool) {
        isAskingWithoutImages = false
        answer?.resume(returning: goesOn)
        answer = nil
    }
}

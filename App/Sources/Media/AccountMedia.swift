import Foundation

extension StudioLibrary {
    func attach(_ pick: PickedMedia, commit: (Attachment) -> Bool) async -> Bool {
        guard let owner = actorID else { return false }
        do {
            let item = try await Task.detached(priority: .userInitiated) {
                try MediaCabinet.save(pick, owner: owner)
            }.value
            guard owner == actorID, !Task.isCancelled, commit(item) else {
                MediaCabinet.discard(item)
                return false
            }
            return true
        } catch {
            if actorID == owner { notice = error.localizedDescription }
            return false
        }
    }
}

import Foundation

extension AppModel {
    func sceneBecameActive() {
        guard phase == .loggedIn else { return }
        startPolling()
        Task { @MainActor [weak self] in
            await self?.refreshOwnProfile()
        }
    }

    func sceneEnteredBackground() {
        stopPolling()
        persistSnapshot()
        BackgroundRefreshManager.shared.schedule(
            enabled: settings.backgroundRefreshEnabled && phase == .loggedIn
        )
    }
}


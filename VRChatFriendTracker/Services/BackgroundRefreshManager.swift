import BackgroundTasks
import Foundation

@MainActor
final class BackgroundRefreshManager {
    static let shared = BackgroundRefreshManager()
    static let taskIdentifier = "com.vrc.friendtracker.ios.refresh"

    private weak var model: AppModel?
    private var registered = false

    private init() {}

    func register(model: AppModel) {
        self.model = model
        guard !isRunningTests, !registered else { return }
        registered = BGTaskScheduler.shared.register(
            forTaskWithIdentifier: Self.taskIdentifier,
            using: nil
        ) { [weak self] task in
            guard let refreshTask = task as? BGAppRefreshTask else {
                task.setTaskCompleted(success: false)
                return
            }
            Task { @MainActor in
                self?.handle(refreshTask)
            }
        }
    }

    func schedule(enabled: Bool) {
        guard !isRunningTests, registered else { return }
        BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: Self.taskIdentifier)
        guard enabled else { return }
        let request = BGAppRefreshTaskRequest(identifier: Self.taskIdentifier)
        request.earliestBeginDate = Date(timeIntervalSinceNow: 15 * 60)
        do {
            try BGTaskScheduler.shared.submit(request)
        } catch {
            model?.logDiagnostic("BG", "后台刷新调度失败：\(error.localizedDescription)")
        }
    }

    private func handle(_ task: BGAppRefreshTask) {
        schedule(enabled: model?.settings.backgroundRefreshEnabled == true)
        let work = Task { @MainActor in
            let success = await model?.performBackgroundRefresh() ?? false
            if !Task.isCancelled {
                task.setTaskCompleted(success: success)
            }
        }
        task.expirationHandler = {
            work.cancel()
            task.setTaskCompleted(success: false)
        }
    }

    private var isRunningTests: Bool {
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
    }
}

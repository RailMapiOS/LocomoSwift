import LocomoSwift
import Vapor

@main
enum Entrypoint {
    static func main() async throws {
        let app = try await Application.make(.detect())
        // Any other preset works, or your own `DataSource`.
        let schedule = Schedule(source: .sncfTER)
        routes(app, schedule: schedule)

        // Load the schedule now, so that the first request does not wait for it.
        Task {
            do {
                let stations = try await schedule.current().stations.count
                app.logger.info("The schedule is ready: \(stations) stations.")
            } catch {
                app.logger.error("The schedule cannot be loaded, the next request tries again: \(error)")
            }
        }

        do {
            try await app.execute()
        } catch {
            try? await app.asyncShutdown()
            throw error
        }
        try await app.asyncShutdown()
    }
}

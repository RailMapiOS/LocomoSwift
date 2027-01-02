import Foundation
import LocomoSwift
import MCP

@main
enum Entrypoint {
    /// The networks to choose from. Any other preset works, or your own `DataSource`.
    static let sources: [DataSource] = [
        .tisseoToulouse, .sncfTER, .starRennes, .naolibNantes, .ileviaLille, .tamMontpellier, .bibusBrest,
    ]

    static func main() async throws {
        let name = CommandLine.arguments.dropFirst().first ?? "tisseo-toulouse"
        guard let source = sources.first(where: { $0.identifier == name }) else {
            log("Unknown network \(name). Choose one of: \(sources.map(\.identifier).joined(separator: ", ")).")
            exit(1)
        }
        let schedule = Schedule(source: source)

        // Load the schedule now, so that the first question waits less for it.
        Task {
            do {
                let stations = try await schedule.current().stations.count
                log("The schedule of \(source.displayName) is ready: \(stations) stations.")
            } catch {
                log("The schedule cannot be loaded, the next question tries again: \(error)")
            }
        }

        let server = await makeServer(network: source.displayName, schedule: schedule)
        try await server.start(transport: StdioTransport())
        // Returns when the client closes the standard input.
        try await server.waitUntilFinished()
    }

    /// The standard output carries the protocol: a `print` would break it.
    private static func log(_ message: String) {
        FileHandle.standardError.write(Data("\(message)\n".utf8))
    }
}

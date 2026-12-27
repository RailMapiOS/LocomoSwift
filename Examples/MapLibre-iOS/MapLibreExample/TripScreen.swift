import SwiftUI

struct TripScreen: View {
    private enum Phase {
        case loading
        case loaded(EurostarTrip)
        case failed(String)
    }

    @State private var phase = Phase.loading

    var body: some View {
        switch phase {
        case .loading:
            ProgressView("Loading the Eurostar schedule…")
                .task { await load() }
        case .loaded(let trip):
            TripMap(trip: trip)
                .ignoresSafeArea()
                .overlay(alignment: .bottom) { summary(of: trip) }
        case .failed(let message):
            ContentUnavailableView {
                Label("Trip Unavailable", systemImage: "tram")
            } description: {
                Text(message)
            } actions: {
                Button("Try Again") { phase = .loading }
            }
        }
    }

    private func load() async {
        do {
            phase = .loaded(try await EurostarTrip.load(to: "Dortmund Hbf"))
        } catch {
            phase = .failed(error.localizedDescription)
        }
    }

    private func summary(of trip: EurostarTrip) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("\(trip.stations.first?.name ?? "?") → \(trip.stations.last?.name ?? "?")")
                .font(.headline)
            Text("Train \(trip.trainNumber) · \(trip.stations.count) stations · \(trip.line.count) points")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(.regularMaterial, in: .rect(cornerRadius: 16))
        .padding(.horizontal)
        .padding(.bottom, 48) // keeps the logo and the credits of the map visible
    }
}

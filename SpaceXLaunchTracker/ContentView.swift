//
//  ContentView.swift
//  SpaceXLaunchTracker
//
//  Created by gülçin çetin on 24.09.2025.
//
import SwiftUI

// MARK: - Models
struct Launch: Codable, Identifiable, Hashable {
    let id: String
    let name: String
    let dateUTC: Date
    let details: String?
    let links: Links?

    enum CodingKeys: String, CodingKey {
        case id, name, details, links
        case dateUTC = "date_utc"
    }
}

struct Links: Codable, Hashable {
    let patch: Patch?
    let webcast: String?
    let article: String?
}

struct Patch: Codable, Hashable {
    let small: String?
    let large: String?
}

// MARK: - ContentView
struct ContentView: View {
    @State private var launches = [Launch]()
    @State private var isLoading = false
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            Group {
                if isLoading && launches.isEmpty {
                    ProgressView("Loading launches…")
                        .padding()
                } else if let error = errorMessage, launches.isEmpty {
                    VStack(spacing: 12) {
                        Text("Error")
                            .font(.headline)
                        Text(error)
                            .font(.caption)
                            .multilineTextAlignment(.center)
                        Button("Retry") {
                            Task { await loadData(force: true) }
                        }
                    }
                    .padding()
                } else {
                    List(launches) { launch in
                        NavigationLink(value: launch) {
                            HStack(alignment: .top, spacing: 12) {
                                if let urlString = launch.links?.patch?.small,
                                   let url = URL(string: urlString) {
                                    AsyncImage(url: url) { phase in
                                        switch phase {
                                        case .empty:
                                            ProgressView()
                                                .frame(width: 50, height: 50)
                                        case .success(let image):
                                            image
                                                .resizable()
                                                .aspectRatio(contentMode: .fit)
                                                .frame(width: 50, height: 50)
                                                .cornerRadius(6)
                                        case .failure:
                                            Image(systemName: "photo")
                                                .frame(width: 50, height: 50)
                                        @unknown default:
                                            EmptyView()
                                        }
                                    }
                                }
                                VStack(alignment: .leading) {
                                    Text(launch.name)
                                        .font(.headline)
                                    Text(launch.dateUTC.formatted(date: .abbreviated, time: .shortened))
                                        .font(.subheadline)
                                }
                            }
                            .padding(.vertical, 6)
                        }
                    }
                    .listStyle(.insetGrouped)
                    .navigationDestination(for: Launch.self) { launch in
                        LaunchDetailView(launch: launch)
                    }
                }
            }
            .navigationTitle("SpaceX Launches")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        Task { await loadData(force: true) }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                }
            }
            .task { await loadData() }
        }
    }

    // MARK: - Networking
    @MainActor
    func loadData(force: Bool = false) async {
        if !launches.isEmpty && !force { return }
        isLoading = true
        errorMessage = nil

        guard let url = URL(string: "https://api.spacexdata.com/v4/launches/upcoming") else {
            errorMessage = "Invalid URL"
            isLoading = false
            return
        }

        // Decoder with ISO8601 + fractional-seconds support
        let decoder = JSONDecoder()
        let isoFormatter = ISO8601DateFormatter()
        isoFormatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]

        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let dateStr = try container.decode(String.self)
            if let date = isoFormatter.date(from: dateStr) {
                return date
            }
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Invalid date: \(dateStr)")
        }

        do {
            let (data, response) = try await URLSession.shared.data(from: url)

            if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                errorMessage = "Server returned status code \(http.statusCode)"
                print("HTTP error: \(http.statusCode)")
                isLoading = false
                return
            }

            let decoded = try decoder.decode([Launch].self, from: data)
            launches = decoded.sorted { $0.dateUTC < $1.dateUTC }
            print("Decoded \(launches.count) launches")
            if launches.isEmpty {
                print("Empty launches array — response JSON:\n\(String(data: data, encoding: .utf8) ?? "n/a")")
            }
        } catch {
            errorMessage = "Failed to load: \(error.localizedDescription)"
            print("Load error:", error)
        }

        isLoading = false
    }
}

// MARK: - Detail view
struct LaunchDetailView: View {
    let launch: Launch

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if let urlString = launch.links?.patch?.large, let url = URL(string: urlString) {
                    AsyncImage(url: url) { phase in
                        switch phase {
                        case .empty:
                            ProgressView().frame(maxWidth: .infinity)
                        case .success(let image):
                            image.resizable().aspectRatio(contentMode: .fit).frame(maxWidth: .infinity)
                        case .failure:
                            Image(systemName: "photo").frame(maxWidth: .infinity)
                        @unknown default:
                            EmptyView()
                        }
                    }
                    .cornerRadius(8)
                }

                Text(launch.name).font(.title2).bold()
                Text(launch.dateUTC.formatted(date: .long, time: .shortened))
                    .font(.subheadline)

                if let details = launch.details {
                    Text(details)
                } else {
                    Text("No details available").foregroundStyle(.secondary)
                }

                HStack {
                    if let webcast = launch.links?.webcast, let url = URL(string: webcast) {
                        Link("Watch Webcast", destination: url)
                    }
                    if let article = launch.links?.article, let url = URL(string: article) {
                        Spacer()
                        Link("Read Article", destination: url)
                    }
                }

                Spacer()
            }
            .padding()
        }
        .navigationTitle("Launch")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// Xcode preview: preview may not load network data — run in Simulator/device to test fetching.
#Preview {
    ContentView()
}

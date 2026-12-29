import SwiftUI
import HomewayCore

/// Caregiver setup (spec screens C2 to C7, simplified for v0).
struct SetupView: View {
    @EnvironmentObject private var store: ProfileStore
    @EnvironmentObject private var session: PhoneSession
    @StateObject private var locator = LocationFetcher()

    @State private var wearerName = ""
    @State private var caregiverName = ""
    @State private var caregiverPhone = ""
    @State private var level: SupportLevel = .middle
    @State private var home: Coordinate?
    @State private var innerRadius = 200.0
    @State private var outerRadius = 500.0
    @State private var lateTime = Calendar.current.date(from: DateComponents(hour: 17, minute: 30)) ?? Date()
    @State private var statusMessage: String?

    var body: some View {
        Form {
            Section("Person being supported") {
                TextField("Preferred name", text: $wearerName)
                    .textContentType(.givenName)
            }

            Section("Caregiver") {
                TextField("Your name", text: $caregiverName)
                    .textContentType(.name)
                TextField("Phone number", text: $caregiverPhone)
                    .textContentType(.telephoneNumber)
                    .keyboardType(.phonePad)
            }

            Section {
                Picker("Support level", selection: levelBinding) {
                    ForEach(SupportLevel.allCases) { Text($0.displayName).tag($0) }
                }
                Text(level.summary)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } header: {
                Text("Support level")
            } footer: {
                Text("Choose with the person's care team if you can. HomeWay does not diagnose or detect a stage.")
            }

            Section("Home and safe zones") {
                Button("Use my current location as home") { locator.requestOnce() }
                if let home {
                    Text(String(format: "Home set: %.5f, %.5f", home.latitude, home.longitude))
                        .font(.footnote)
                    if let accuracy = locator.accuracy {
                        Text("Accuracy about \(Int(accuracy)) m. Stand at the front door for the best result.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
                if let message = locator.message {
                    Text(message).font(.footnote).foregroundStyle(.red)
                }
                Stepper(value: $innerRadius, in: 25...1000, step: 25) {
                    Text("Inner zone: \(Int(innerRadius)) m")
                }
                Stepper(value: $outerRadius, in: 50...3000, step: 50) {
                    Text("Outer zone: \(Int(outerRadius)) m")
                }
            }

            Section("When is it \"late\"?") {
                DatePicker("Late from", selection: $lateTime, displayedComponents: .hourAndMinute)
            }

            Section("Watch") {
                Label(
                    session.isWatchReachable ? "Watch connected" : "Watch not reachable right now",
                    systemImage: session.isWatchReachable ? "applewatch.radiowaves.left.and.right" : "applewatch.slash"
                )
                if let alert = session.lastAlertText {
                    Text("Last alert: \(alert)").font(.footnote)
                }
            }

            Section {
                Button("Save and send to watch") { save() }
                    .disabled(home == nil)
                if let statusMessage {
                    Text(statusMessage).font(.footnote).foregroundStyle(.secondary)
                }
            }
        }
        .navigationTitle("HomeWay setup")
        .onAppear(perform: loadFromStore)
        .onChange(of: locator.coordinate) { _, newValue in
            if let newValue { home = newValue }
        }
    }

    /// Changing the level resets the zone sizes to that level's starting points.
    private var levelBinding: Binding<SupportLevel> {
        Binding(
            get: { level },
            set: { newLevel in
                level = newLevel
                let defaults = ZoneConfig.defaults(home: home ?? Coordinate(latitude: 0, longitude: 0), level: newLevel)
                innerRadius = defaults.innerRadius
                outerRadius = defaults.outerRadius
            }
        )
    }

    private func loadFromStore() {
        guard let profile = store.profile else { return }
        wearerName = profile.wearerName
        caregiverName = profile.caregiverName
        caregiverPhone = profile.caregiverPhone
        level = profile.level
        home = profile.zones.home
        innerRadius = profile.zones.innerRadius
        outerRadius = profile.zones.outerRadius
        let minutes = profile.lateMinutesSinceMidnight
        lateTime = Calendar.current.date(from: DateComponents(hour: minutes / 60, minute: minutes % 60)) ?? lateTime
    }

    private func save() {
        guard let home else { return }
        let parts = Calendar.current.dateComponents([.hour, .minute], from: lateTime)
        let lateMinutes = (parts.hour ?? 17) * 60 + (parts.minute ?? 30)
        let zones = ZoneConfig(
            home: home,
            innerRadius: innerRadius,
            outerRadius: max(outerRadius, innerRadius + 50)
        )
        let profile = WearerProfile(
            wearerName: wearerName.trimmingCharacters(in: .whitespaces),
            caregiverName: caregiverName.trimmingCharacters(in: .whitespaces),
            caregiverPhone: caregiverPhone.trimmingCharacters(in: .whitespaces),
            level: level,
            zones: zones,
            lateMinutesSinceMidnight: lateMinutes
        )
        store.save(profile)
        session.send(profile)
        statusMessage = "Saved. The watch will receive it when it next connects."
    }
}

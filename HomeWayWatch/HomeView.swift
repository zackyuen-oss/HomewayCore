import SwiftUI
import HomewayCore

/// Watch screens W1 to W5 from the spec, kept deliberately simple.
/// Level C shows one full-screen message and no buttons.
struct HomeView: View {
    @ObservedObject var model: WatchModel
    @ObservedObject var guidance: GuidanceController

    init(model: WatchModel) {
        self.model = model
        self.guidance = model.guidance
    }

    var body: some View {
        if let profile = model.profile {
            if profile.level == .advanced {
                advancedView(profile)
            } else {
                standardView(profile)
            }
        } else {
            Text("Open HomeWay on your iPhone to set up.")
                .multilineTextAlignment(.center)
                .padding()
        }
    }

    // Levels A and B

    private func standardView(_ profile: WearerProfile) -> some View {
        ScrollView {
            VStack(spacing: 10) {
                if guidance.isActive {
                    Text(guidance.currentInstruction ?? "")
                        .font(.title3.bold())
                        .multilineTextAlignment(.center)
                    if let remaining = guidance.remainingText {
                        Text(remaining).font(.footnote).foregroundStyle(.secondary)
                    }
                    Button("Stop") { model.stopGuidance() }
                        .tint(.gray)
                } else if let message = model.message {
                    Text(message)
                        .font(.title3.bold())
                        .multilineTextAlignment(.center)
                    if model.awaitingResponse {
                        Button("Yes, take me home") { model.takeMeHome() }
                            .tint(.green)
                        Button("No, I'm fine") { model.imFine() }
                            .tint(.gray)
                    }
                } else {
                    Text(model.statusText).font(.footnote).foregroundStyle(.secondary)
                    Button {
                        model.takeMeHome()
                    } label: {
                        Text("Take me home")
                            .font(.title3.bold())
                            .frame(maxWidth: .infinity, minHeight: 60)
                    }
                    .tint(.green)
                }

                if !profile.caregiverPhone.isEmpty, let url = URL(string: "tel:\(phoneDigits(profile.caregiverPhone))") {
                    Link(destination: url) {
                        Label(callLabel(profile), systemImage: "phone.fill")
                    }
                    .tint(.blue)
                }

                Button("Help") { model.requestHelp() }
                    .tint(.red)
            }
            .padding(.horizontal, 4)
        }
    }

    // Level C

    private func advancedView(_ profile: WearerProfile) -> some View {
        VStack {
            Text(guidance.currentInstruction ?? model.message ?? "You're at home.")
                .font(.title2.bold())
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.6)
        }
        .padding()
    }

    private func callLabel(_ profile: WearerProfile) -> String {
        profile.caregiverName.isEmpty ? "Call family" : "Call \(profile.caregiverName)"
    }

    private func phoneDigits(_ raw: String) -> String {
        raw.filter { $0.isNumber || $0 == "+" }
    }
}

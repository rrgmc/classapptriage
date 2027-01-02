import SwiftUI
import UIKit

/// The way to *About*, in the settings.
struct AboutSection: View {
    var body: some View {
        Section { NavigationLink { AboutScreen() } label: { Text(.About.title) } }
    }
}

/// The name and version of the app, that it is unofficial, and who made it, with links to the privacy policy, the source
/// code and the licenses.
struct AboutScreen: View {
    var body: some View {
        Form {
            header
            Section {
                LabeledContent { Text(verbatim: "Rangel Reale") } label: { Text(.About.author) }
                LabeledContent { Text(.About.licenseOfTheApp) } label: { Text(.About.license) }
            }
            Section {
                WebLink(.About.privacyPolicy, destination: PrivacyPolicy.url)
                WebLink(.About.sourceCode, destination: ProjectPage.url)
                NavigationLink { LicensesScreen() } label: { Text(.About.licenses) }
            }
        }
        .navigationTitle(Text(.About.title))
        .toolbarTitleDisplayMode(.inline)
    }

    private var header: some View {
        Section {
            VStack(spacing: 8) {
                AppIcon()
                Text(.App.appName)
                    .font(.title2.bold())
                    .accessibilityAddTraits(.isHeader)
                Text(.About.version(version: AppModel.version))
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
                Text(.App.unofficial)
                    .font(.subheadline)
                    .padding(.top, 4)
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
        }
        .listRowBackground(Color.clear)
    }
}

/// The icon as it is on the Home Screen without a look of its own. VoiceOver skips it.
struct AppIcon: View {
    /// The name that the system gives the icon in the app.
    static let file = "AppIcon60x60"
    @ScaledMetric(relativeTo: .title2) private var size = 76

    var body: some View {
        if let icon = UIImage(named: Self.file) {
            Image(uiImage: icon)
                .resizable()
                .frame(width: size, height: size)
                .clipShape(.rect(cornerRadius: size * 0.225, style: .continuous))
                .accessibilityHidden(true)
        }
    }
}

/// A row that opens a page in the browser.
private struct WebLink: View {
    private let title: LocalizedStringResource
    private let destination: URL

    init(_ title: LocalizedStringResource, destination: URL) {
        self.title = title
        self.destination = destination
    }

    var body: some View {
        Link(destination: destination) {
            HStack {
                Text(title).foregroundStyle(Color.primary)
                Spacer()
                Image(systemName: "arrow.up.right")
                    .imageScale(.small)
                    .foregroundStyle(Color.secondary)
                    .accessibilityHidden(true)
            }
        }
    }
}

private struct LicensesScreen: View {
    var body: some View {
        LicensesList(isFlowing: true)
            .navigationTitle(Text(.About.licenses))
            .toolbarTitleDisplayMode(.inline)
    }
}

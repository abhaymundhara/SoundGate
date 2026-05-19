import SwiftUI

struct DriverInstallView: View {
    let status: DriverStatus
    private let installerService = DriverInstallerService()

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: status.isRunning ? "checkmark.seal.fill" : "externaldrive.badge.plus")
                    .font(.title2)
                    .foregroundStyle(status.isRunning ? .green : .orange)
                    .frame(width: 30)

                VStack(alignment: .leading, spacing: 4) {
                    Text(status.isRunning ? "Driver Online" : (status.isInstalled ? "Driver Installed" : "Driver Required"))
                        .font(.headline)
                    Text(status.message)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer()
            }

            HStack(spacing: 10) {
                Button {
                    installerService.revealDriverLocation()
                } label: {
                    Label(installerService.hasInstaller ? "Open Installer" : "Show Driver Folder", systemImage: installerService.hasInstaller ? "shippingbox.fill" : "folder")
                }
                .buttonStyle(.borderedProminent)

                Text(installerService.hasInstaller ? "Run the package and approve the system extension in System Settings." : "No packaged driver is present yet. Build output belongs in DriverKit/SoundGateDriver.pkg.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
        }
        .padding(16)
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 8))
    }
}

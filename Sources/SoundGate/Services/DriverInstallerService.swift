import AppKit
import Foundation

struct DriverInstallerService {
    let bundleURL: URL

    init(bundleURL: URL = DriverInstallerService.defaultBundleURL()) {
        self.bundleURL = bundleURL
    }

    var installerURL: URL {
        bundleURL.appendingPathComponent("SoundGateDriver.pkg")
    }

    var hasInstaller: Bool {
        FileManager.default.fileExists(atPath: installerURL.path)
    }

    func revealDriverLocation() {
        try? FileManager.default.createDirectory(at: bundleURL, withIntermediateDirectories: true)

        if hasInstaller {
            NSWorkspace.shared.activateFileViewerSelecting([installerURL])
        } else {
            NSWorkspace.shared.open(bundleURL)
        }
    }

    private static func defaultBundleURL() -> URL {
        if let resourceURL = Bundle.main.resourceURL {
            return resourceURL.appendingPathComponent("DriverKit", isDirectory: true)
        }

        return URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
            .appendingPathComponent("DriverKit", isDirectory: true)
    }
}

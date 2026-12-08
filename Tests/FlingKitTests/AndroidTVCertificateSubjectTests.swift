import XCTest
import Security
@testable import FlingKit

/// Issue #6: the TV keeps one pairing per certificate subject, so a subject
/// shared by every install let one Fling evict another's pairing.
final class AndroidTVCertificateSubjectTests: XCTestCase {

    private var directory: URL!

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("fling-atv-subject-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    private func installIdentity(certificateBase64: String) throws {
        let der = try XCTUnwrap(Data(base64Encoded: certificateBase64, options: .ignoreUnknownCharacters))
        try der.write(to: directory.appendingPathComponent("atv-client-cert.der"))
        try Data().write(to: directory.appendingPathComponent("atv-identity.p12"))
    }

    func test_subject_is_unique_per_install() {
        let a = ATVCertificateStore.uniqueSubjectName(clientName: "Fling", id: UUID())
        let b = ATVCertificateStore.uniqueSubjectName(clientName: "Fling", id: UUID())
        XCTAssertNotEqual(a, b)
        XCTAssertTrue(a.hasPrefix("Fling "))
        XCTAssertNotEqual(a, "Fling")
    }

    func test_generation_asks_openssl_for_a_unique_subject() {
        let runner = FakeRunner()
        let store = ATVCertificateStore(directory: directory, runner: runner)
        // FakeRunner writes no files, so generation stops after the first call.
        XCTAssertThrowsError(try store.loadIdentity())
        let args = runner.calls.first?.args ?? []
        let subject = args.firstIndex(of: "-subj").map { args[$0 + 1] }
        XCTAssertNotNil(subject)
        XCTAssertNotEqual(subject, "/CN=Fling")
        XCTAssertTrue(subject?.hasPrefix("/CN=Fling ") ?? false)
    }

    func test_shared_subject_identity_is_retired_with_its_paired_hosts() throws {
        try installIdentity(certificateBase64: Self.sharedSubjectCertificate)
        let store = ATVCertificateStore(directory: directory)
        store.recordPairedHost("192.0.2.10")
        XCTAssertTrue(store.hasSharedSubjectIdentity)

        XCTAssertTrue(store.retireSharedSubjectIdentity())

        XCTAssertFalse(store.identityExists)
        XCTAssertEqual(store.pairedHosts(), [])
        XCTAssertFalse(store.retireSharedSubjectIdentity())
    }

    func test_unique_subject_identity_is_kept() throws {
        try installIdentity(certificateBase64: Self.uniqueSubjectCertificate)
        let store = ATVCertificateStore(directory: directory)
        store.recordPairedHost("192.0.2.10")

        XCTAssertFalse(store.hasSharedSubjectIdentity)
        XCTAssertFalse(store.retireSharedSubjectIdentity())

        XCTAssertTrue(store.identityExists)
        XCTAssertEqual(store.pairedHosts(), ["192.0.2.10"])
    }

    /// #25: a keychain copy of the key asked for the Mac password after
    /// every update; macOS 15+ keeps the identity in memory instead.
    func test_identity_import_stays_out_of_the_keychain_where_possible() {
        let options = ATVCertificateStore.importOptions()
        XCTAssertNotNil(options[kSecImportExportPassphrase as String])
        if #available(macOS 15.0, *) {
            XCTAssertEqual(options[kSecImportToMemoryOnly as String] as? Bool, true)
        } else {
            XCTAssertEqual(options.count, 1)    // passphrase only: keychain import
        }
    }

    func test_no_identity_is_not_retired() {
        let store = ATVCertificateStore(directory: directory)
        XCTAssertFalse(store.retireSharedSubjectIdentity())
    }

    /// Self-signed, CN=Fling: what every install generated before this fix.
    static let sharedSubjectCertificate = """
        MIICnDCCAYQCCQC2HDVCzW5sQzANBgkqhkiG9w0BAQsFADAQMQ4wDAYDVQQDDAVG
        bGluZzAeFw0yNjEyMDgwMTM0MjFaFw0zNjEyMDUwMTM0MjFaMBAxDjAMBgNVBAMM
        BUZsaW5nMIIBIjANBgkqhkiG9w0BAQEFAAOCAQ8AMIIBCgKCAQEAq8tJCBy9OxR2
        YtRKxebXfh9DAXog7A6/27fqFr9n987n5rJfQxx7EvNV/aagqRGB93TAb5YAEbiz
        q4AYWlqSimXK0KnAQOqR9crqJUL+7gNInQ2VaEGJTKChzvdJktBDV6s2i4tWZdc/
        1hZO5k1LEM2tPNfwe8XCpUt8HwdexfEIEvW4GOQty3L04AHhx8Jyu7YHX+k5+pLr
        mbCieqSGDCsWP8G1ADHwgNxtkUnFH1BeIo5Ea3ea6u53yzb2OT+KbXV+5Zf19FqH
        7juS5cr6Ysb74K1+MCucf+EmVDcuS6zm+bKxJMdFUa60kJiG4PlEe9jBXfoaxleK
        Z5Od+PvHtwIDAQABMA0GCSqGSIb3DQEBCwUAA4IBAQBkXd70i3tOTxzZ/fZLHJ4F
        2+Tov3CY3jo5Kj58sPXQH7VhsUveSWRuTsi/AwW9eV/695tftRqHl8OW73z6bePI
        tj1WS4NVwi3Kc8O13N00surNOdon3CVUReecdHmNwH1Qnq98l43tLfq9jdeDVAVQ
        lV+D1tPXj6tXAEFEl5exEkUz09GOxN4zBB2tImXQsN1Qk9jWzQILOhCPtvS+jXAQ
        3LJqbdeOGZuVq/vnkunfeKfUXYEA7/PY22PBIOguYGCc0vkFfEJlKdVKiaiEyltL
        hYy8vAEbXD8cIfCykxgjeS46N37d8qi6KWSUh1OKtgS1pP2tNu1GsQqfJSrPXuI/
        """

    /// Self-signed, CN=Fling 1A2B3C4D.
    static let uniqueSubjectCertificate = """
        MIICrjCCAZYCCQCQFXprjHnSsDANBgkqhkiG9w0BAQsFADAZMRcwFQYDVQQDDA5G
        bGluZyAxQTJCM0M0RDAeFw0yNjEyMDgwMTM0MzhaFw0zNjEyMDUwMTM0MzhaMBkx
        FzAVBgNVBAMMDkZsaW5nIDFBMkIzQzREMIIBIjANBgkqhkiG9w0BAQEFAAOCAQ8A
        MIIBCgKCAQEAneQODJ1g4JG9J7jUw22dk/cumAoh98TTZDHgo/nE6wcPnxL1DSxt
        CAbCqZsUMveu/x86BMWISTTfI9YxAAF3zkRErX+3iPCMJ5jnnUbxvWUYV80Gblj5
        fYJzHUl8gvL+cC+DaWuQ8xK+H7Tpu6AcUCkwwNz29+niwd/GW0FIKE1qYWdEGQng
        kY9+AhzyAMDOOUMyGNpe6ojkNV+lSUOmJu35BbPrQFB0ccB32bd3jjNneuew1IHI
        nK9bsm5NqLWJX0/2WDsL31lOr2ICkg925gDshNeOPFFwY/1L+dR79kl0H+UQIqnJ
        E3wVPt+6EW3do306TcDWcfpBC3BDKWvGSwIDAQABMA0GCSqGSIb3DQEBCwUAA4IB
        AQAtBCBVg++2BlL0KpRqz5nsAma3GYJFN8z5+Nb64OCf118/XYtET81YDze/9041
        WktvrIuS/uoyI+/X4R1tCLG20Qh4CI+rLVl7E3yqiBGdKcSJQ3REEKLrSEvLQo1P
        A00F/hWVfIZr6rIziVZ8T/X/X2tPitMx+Q14mvYbyBK+zXUhT6lThYyBf3mZNd7m
        OPP4C2tFzU4nBXp/N3I5gd816THy1qWQYo4Aw4VQOVABeWXseUzwQmg1vgePis5d
        n08QMn9rHU0SJrUtKuxK5Gl6DGxqmsqGIkwO/+lr23BJckFnWYg99vTQNqZ6aclg
        2vRVPWtQKmjX0dL9r9micjL7
        """
}

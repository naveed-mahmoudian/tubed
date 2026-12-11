import Foundation
import Testing
@testable import TubedCore

@Suite struct AppReleaseTests {
    @Test(arguments: [
        ("1.0.1", "1.1", true),
        ("v1.0.1", "v1.1", true),
        ("1.1", "1.1.0", false),
        ("1.1.0", "1.1", false),
        ("1.9", "1.10", true),
        ("1.10", "1.9", false),
        ("2.0", "1.99.99", false),
        ("1.0", "1.0.1", true),
    ])
    func compares(current: String, latest: String, isNewer: Bool) throws {
        let a = try #require(AppVersion(current))
        let b = try #require(AppVersion(latest))
        #expect((a < b) == isNewer)
    }

    @Test func equalIgnoringTrailingZeros() {
        #expect(AppVersion("1.1") == AppVersion("v1.1.0"))
        #expect(AppVersion("1.2-beta")?.description == "1.2")
        #expect(AppVersion("1.0.0")?.description == "1.0")
        #expect(AppVersion("v2")?.description == "2.0")
        #expect(AppVersion("1.0.1")?.description == "1.0.1")
    }

    @Test(arguments: ["", "v", "latest", "1..2", "1.a", "-1", "1.2.3.4.5", "１.２"])
    func rejectsJunk(_ s: String) {
        #expect(AppVersion(s) == nil)
    }

    private static let json = """
    {
      "tag_name": "v1.1",
      "name": "Tubed 1.1",
      "html_url": "https://github.com/example/tubed/releases/tag/v1.1",
      "draft": false,
      "prerelease": false,
      "body": "## What's new\\n- In-app updates\\n\\n## Which file do I download?\\n| a | b |\\n\\n## Install or update\\n1. step\\n\\n## Checksums (SHA-256)\\n```\\nabc  x.zip\\n```",
      "assets": [
        {"name": "Tubed-1.1-AppleSilicon.zip", "size": 1500000,
         "browser_download_url": "https://github.com/example/tubed/releases/download/v1.1/Tubed-1.1-AppleSilicon.zip",
         "digest": "sha256:CC18E42711251F3335AEE88E06F7F49A0E750E995F64E7644F3716E76BFE9468"},
        {"name": "Tubed-1.1-Intel.zip", "size": 1600000,
         "browser_download_url": "https://github.com/example/tubed/releases/download/v1.1/Tubed-1.1-Intel.zip",
         "digest": null}
      ]
    }
    """

    @Test func decodesRelease() throws {
        let r = try JSONDecoder().decode(AppRelease.self, from: Data(Self.json.utf8))
        #expect(r.version == AppVersion("1.1"))
        #expect(r.assets.count == 2)

        let arm = try #require(r.asset(appleSilicon: true))
        #expect(arm.name == "Tubed-1.1-AppleSilicon.zip")
        #expect(arm.sha256 == "cc18e42711251f3335aee88e06f7f49a0e750e995f64e7644f3716e76bfe9468")

        let intel = try #require(r.asset(appleSilicon: false))
        #expect(intel.name == "Tubed-1.1-Intel.zip")
        #expect(intel.sha256 == nil)
    }

    @Test func notesDropBoilerplate() throws {
        let r = try JSONDecoder().decode(AppRelease.self, from: Data(Self.json.utf8))
        #expect(r.displayNotes == "## What's new\n- In-app updates")
    }

    @Test func universalFallbackAndMalformedDigest() {
        let url = URL(string: "https://example.com/x.zip")!
        let r = AppRelease(tag: "v2", name: nil, notes: nil, pageURL: url, assets: [
            .init(name: "Tubed.zip", size: 1, downloadURL: url, digest: "sha256:1234"),
        ])
        #expect(r.asset(appleSilicon: true)?.name == "Tubed.zip")
        #expect(r.asset(appleSilicon: false)?.name == "Tubed.zip")
        #expect(r.asset(appleSilicon: true)?.sha256 == nil)
        #expect(r.displayNotes == "")
    }
}

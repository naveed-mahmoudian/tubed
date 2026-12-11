import Foundation
import Testing
@testable import TubedCore

@Suite struct FileNamingTests {
    // MARK: sanitize

    @Test(arguments: [
        ("My Video", "My Video"),
        ("  padded name  ", "padded name"),
        ("AC/DC Live", "AC-DC Live"),
        ("Part 1: The Start", "Part 1- The Start"),
        (".hidden", "hidden"),
        ("...dots", "dots"),
        ("ends with dot.", "ends with dot"),
        ("tab\tand\nnewline", "tabandnewline"),
        ("100% real", "100% real"),
        ("emoji 🎬 ok", "emoji 🎬 ok"),
    ])
    func sanitizes(raw: String, expected: String) {
        #expect(FileNaming.sanitize(raw) == expected)
    }

    @Test(arguments: ["", "   ", "...", "\n\t", "/"])
    func emptyMeansDefault(raw: String) {
        // "/" becomes "-", which is a valid name; everything else is empty.
        if raw == "/" {
            #expect(FileNaming.sanitize(raw) == "-")
        } else {
            #expect(FileNaming.sanitize(raw) == nil)
        }
    }

    @Test func truncatesLongNamesByBytes() throws {
        let long = String(repeating: "é", count: 300) // 2 bytes each
        let s = try #require(FileNaming.sanitize(long))
        #expect(s.utf8.count <= 200)
        #expect(s.allSatisfy { $0 == "é" })
    }

    // MARK: templates

    @Test func literalTemplateEscapesPercent() {
        #expect(FileNaming.literalTemplate(name: "100% Real") == "100%% Real.%(ext)s")
        #expect(FileNaming.literalTemplate(name: "Song", folder: "My %d Channel") == "My %%d Channel/Song.%(ext)s")
        #expect(FileNaming.literalTemplate(name: "Song", folder: "") == "Song.%(ext)s")
    }

    @Test func literalTemplateRendersBackToTheName() {
        let t = FileNaming.literalTemplate(name: "Weird %(title)s name")
        #expect(FileNaming.render(t) == "Weird %(title)s name.mp4")
    }

    @Test func splitsSuggestedFilename() {
        let a = FileNaming.split(suggested: "Me at the zoo [jNQXAC9IVRw].webm")
        #expect(a.folder == nil)
        #expect(a.name == "Me at the zoo [jNQXAC9IVRw]")
        let b = FileNaming.split(suggested: "jawed/Me at the zoo.webm")
        #expect(b.folder == "jawed")
        #expect(b.name == "Me at the zoo")
        let c = FileNaming.split(suggested: "v1.2 release notes.mp4")
        #expect(c.name == "v1.2 release notes")
    }

    @Test func finalExtensions() {
        #expect(FileNaming.finalExtension(for: DownloadOptions(kind: .video, container: .mkv)) == "mkv")
        #expect(FileNaming.finalExtension(for: DownloadOptions(kind: .audio, audioFormat: .m4a)) == "m4a")
        #expect(FileNaming.finalExtension(for: DownloadOptions(kind: .audio, audioFormat: .original)) == nil)
    }

    // MARK: presets & preview

    @Test func defaultTemplateIsAPreset() {
        #expect(FileNaming.preset(for: ExtraOptions.defaultTemplate)?.label == "Title [Video ID]")
        #expect(FileNaming.preset(for: "%(id)s.%(ext)s") == nil)
    }

    @Test func presetsRender() {
        let rendered = Dictionary(uniqueKeysWithValues: FileNaming.presets.map { ($0.label, FileNaming.render($0.template)) })
        #expect(rendered["Title"] == "Me at the zoo.mp4")
        #expect(rendered["Title [Video ID]"] == "Me at the zoo [jNQXAC9IVRw].mp4")
        #expect(rendered["Channel - Title"] == "jawed - Me at the zoo.mp4")
        #expect(rendered["Upload Date - Title"] == "2005-04-24 - Me at the zoo.mp4")
        #expect(rendered["Channel Folder / Title"] == "jawed/Me at the zoo.mp4")
        #expect(FileNaming.presets.allSatisfy { FileNaming.problems(in: $0.template).isEmpty })
    }

    @Test func renderHandlesAlternativesDefaultsAndUnknowns() {
        let v = ["title": "T", "uploader": "U", "ext": "mp3"]
        #expect(FileNaming.render("%(channel,uploader)s.%(ext)s", values: v) == "U.mp3")
        #expect(FileNaming.render("%(album|No Album)s", values: v) == "No Album")
        #expect(FileNaming.render("%(album)s", values: v) == "NA")
        #expect(FileNaming.render("%(title)s 100%%", values: v) == "T 100%")
        #expect(FileNaming.render("%(title)10s|%(title)d", values: v) == "T|T")
        #expect(FileNaming.render("%(upload_date>%y.%m)s", values: ["upload_date": "20240131"]) == "24.01")
        #expect(FileNaming.render("%(title)s", values: ["title": "A/B"]) == "A⧸B")
        #expect(FileNaming.render("50% off %(", values: v) == "50% off %(")
    }

    @Test func customTemplateProblems() {
        #expect(!FileNaming.problems(in: "").isEmpty)
        #expect(FileNaming.problems(in: "%(title)s").contains { $0.contains("%(ext)s") })
        #expect(FileNaming.problems(in: "/abs/%(title)s.%(ext)s").contains { $0.contains("relative") })
        #expect(FileNaming.problems(in: "%(title)s.%(ext)s").isEmpty)
    }
}

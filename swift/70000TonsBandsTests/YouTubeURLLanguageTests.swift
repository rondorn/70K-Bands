//
//  YouTubeURLLanguageTests.swift
//  70K BandsTests
//

import XCTest

final class YouTubeURLLanguageTests: XCTestCase {

    func testChannelURLWithoutQueryUsesQuestionMark() {
        XCTAssertEqual(
            youtubeURL("https://www.youtube.com/user/SireniaOfficial", addingLanguage: "de"),
            "https://www.youtube.com/user/SireniaOfficial?hl=de"
        )
        XCTAssertEqual(
            youtubeURL("https://www.youtube.com/@SireniaOfficial", addingLanguage: "fr-FR"),
            "https://www.youtube.com/@SireniaOfficial?hl=fr"
        )
        XCTAssertEqual(
            youtubeURL("https://www.youtube.com/channel/UCxxxxxxxx", addingLanguage: "pt"),
            "https://www.youtube.com/channel/UCxxxxxxxx?hl=pt"
        )
    }

    func testSearchURLKeepsExistingQuerySeparator() {
        XCTAssertEqual(
            youtubeURL(
                "https://www.youtube.com/results?search_query=official+music+video+Sirenia",
                addingLanguage: "de-DE"
            ),
            "https://www.youtube.com/results?search_query=official+music+video+Sirenia&hl=de"
        )
    }

    func testEnglishLeavesURLUnchanged() {
        let channel = "https://www.youtube.com/user/SireniaOfficial"
        XCTAssertEqual(youtubeURL(channel, addingLanguage: "en"), channel)
        XCTAssertEqual(youtubeURL(channel, addingLanguage: "en-US"), channel)
    }

    func testDoesNotAppendLanguageTwice() {
        XCTAssertEqual(
            youtubeURL("https://www.youtube.com/user/SireniaOfficial?hl=de", addingLanguage: "fr"),
            "https://www.youtube.com/user/SireniaOfficial?hl=de"
        )
    }
}

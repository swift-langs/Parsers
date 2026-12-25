import Parsers
import TestFlows

extension ParserTestSuite {
    static let prebuiltBylineSuite = TestSuite(
        "prebuilt.byline",
        title: "Bylines split into people and organizations",
        tags: [
            "parsers",
            "prebuilt",
            "byline",
        ]
    ) {
        Test("given-first names with commas and an ampersand") {
            let byline = try Prebuilt.Byline("Peter F. Cook, Mark Spivak & Gregory S. Berns")

            try Expect.equal(byline.familyNames, ["Cook", "Spivak", "Berns"], "byline.given-first.families")
            try Expect.equal(byline.people.first?.given, ["Peter", "F."], "byline.given-first.given")
            try Expect.true(!byline.truncated, "byline.given-first.not-truncated")
        }

        Test("particles stay with the family name") {
            let byline = try Prebuilt.Byline(
                "Marike J. Kooistra, Willem van der Does, Rianne A. de Kleine, Sara De Witte, Joseph E. Le Doux"
            )

            try Expect.equal(
                byline.familyNames,
                ["Kooistra", "van der Does", "de Kleine", "De Witte", "Le Doux"],
                "byline.particles.families"
            )
            try Expect.equal(byline.people[1].particle, "van der", "byline.particles.particle")
            try Expect.equal(byline.people[1].family, "Does", "byline.particles.family")
            try Expect.equal(byline.people[1].components?.infix, "van der", "byline.particles.components")
        }

        Test("APA family-first lists with initials") {
            let byline = try Prebuilt.Byline("Craske, M. G., Treanor, M., Conway, C. C., & Vervliet, B.")

            try Expect.equal(byline.familyNames, ["Craske", "Treanor", "Conway", "Vervliet"], "byline.apa.families")
            try Expect.equal(byline.people[2].given, ["C.", "C."], "byline.apa.given")
        }

        Test("semicolon-separated family-first lists, particle before or after") {
            let before = try Prebuilt.Byline("van der Borg, Joanne A. M.; Schilder, Matthijs B. H.")
            try Expect.equal(before.familyNames, ["van der Borg", "Schilder"], "byline.semicolon.before")
            try Expect.equal(before.people[0].givenName, "Joanne A. M.", "byline.semicolon.given")

            let after = try Prebuilt.Byline("Borg, J. A. M. van der; Vinke, C. M.")
            try Expect.equal(after.familyNames, ["van der Borg", "Vinke"], "byline.semicolon.after")
        }

        Test("organizations, acronyms and mononyms") {
            let byline = try Prebuilt.Byline("Vanessa Wilkins, The Dog Aging Project Consortium, AVMA")

            try Expect.equal(byline.contributors[1].organization, "The Dog Aging Project Consortium", "byline.organization")
            try Expect.equal(byline.contributors[2].organization, "AVMA", "byline.acronym")

            let mononym = try Prebuilt.Byline("Plato")
            try Expect.equal(mononym.people.first?.family, "Plato", "byline.mononym")
        }

        Test("bylines, conjunctions, editors, suffixes and et al.") {
            let news = try Prebuilt.Byline("By Jane Doe and John Roe")
            try Expect.equal(news.familyNames, ["Doe", "Roe"], "byline.news")

            let dutch = try Prebuilt.Byline("Jan Jansen en Piet de Vries")
            try Expect.equal(dutch.familyNames, ["Jansen", "de Vries"], "byline.dutch")

            let oxford = try Prebuilt.Byline("Ann Lee, Bob Ray, and Cat Fox")
            try Expect.equal(oxford.familyNames, ["Lee", "Ray", "Fox"], "byline.oxford")

            let editor = try Prebuilt.Byline("Knud Illeris (ed.)")
            try Expect.equal(editor.contributors.first?.role, .editor, "byline.editor")
            try Expect.equal(editor.familyNames, ["Illeris"], "byline.editor.family")

            let suffix = try Prebuilt.Byline("Martin Luther King Jr.")
            try Expect.equal(suffix.people.first?.suffix, "Jr.", "byline.suffix")
            try Expect.equal(suffix.people.first?.family, "King", "byline.suffix.family")

            let etAl = try Prebuilt.Byline("Craske et al.")
            try Expect.true(etAl.truncated, "byline.et-al")
            try Expect.equal(etAl.familyNames, ["Craske"], "byline.et-al.family")
        }

        Test("an empty byline throws") {
            try Expect.throwsError("byline.empty") {
                _ = try Prebuilt.Byline("  ,  ")
            }
        }
    }
}

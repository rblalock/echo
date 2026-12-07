import Testing

@testable import EchoApp

struct CodeCheckTests {
  @Test("a team is ten capital letters or digits, so nothing else can reach the signing requirement")
  func team() {
    #expect(CodeCheck(team: "A474HM679A") != nil)
    for team in ["A474HM679", "a474hm679a", "A474HM67\"A", "A474HM679A ", nil] {
      #expect(CodeCheck(team: team) == nil)
    }
  }
}

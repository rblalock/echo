import EchoLink
import Testing

struct RoomTests {
  @Test("room is weighed without overflowing, whatever the numbers")
  func overflow() {
    #expect(!Room.fits(.max, in: .max))
    #expect(Room.fits(UInt64(Int64.max) - Room.spare - 1, in: .max))
    #expect(!Room.fits(0, in: -1))
    #expect(!Room.fits(0, in: 0))
  }
}

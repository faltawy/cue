import Testing

@testable import CueNative

@Test func aColumnGivesWayWhenTheWindowIsNarrow() {
  #expect(Column.coach.fitting(500, in: 1_000) == 500)
  #expect(Column.coach.fitting(500, in: 400) == 400)
  #expect(Column.coach.fitting(500, in: 100) == Column.coach.limits.lowerBound)
  #expect(Column.coach.fitting(5_000, in: 9_000) == Column.coach.limits.upperBound)
}

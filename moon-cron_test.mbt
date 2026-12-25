///|
test "parse basic" {
  let cron = @moon-cron.parse("38 9 * * *").unwrap()
  assert_eq(cron.minutes, [38])
  assert_eq(cron.hours, [9])
  assert_eq(cron.days.length(), 31)
  assert_eq(cron.describe(), "每天 09:38")
}

///|
test "parse list range step" {
  let cron = @moon-cron.parse("*/15 9-17/2 1,15 * 1-5").unwrap()
  assert_eq(cron.minutes, [0, 15, 30, 45])
  assert_eq(cron.hours, [9, 11, 13, 15, 17])
  assert_eq(cron.days, [1, 15])
  assert_eq(cron.weekdays, [1, 2, 3, 4, 5])
}

///|
test "weekday 7 is sunday" {
  let cron = @moon-cron.parse("0 0 * * 7").unwrap()
  assert_eq(cron.weekdays, [0])
}

///|
test "parse errors" {
  assert_true(@moon-cron.parse("38 9 * *") is Err(_))
  assert_true(@moon-cron.parse("60 9 * * *") is Err(_))
  assert_true(@moon-cron.parse("38 24 * * *") is Err(_))
  assert_true(@moon-cron.parse("38 9 0 * *") is Err(_))
  assert_true(@moon-cron.parse("38 9 * 13 *") is Err(_))
  assert_true(@moon-cron.parse("38 9 * * 8") is Err(_))
  assert_true(@moon-cron.parse("*/0 9 * * *") is Err(_))
  assert_true(@moon-cron.parse("5-1 9 * * *") is Err(_))
  assert_true(@moon-cron.parse("a 9 * * *") is Err(_))
  assert_true(@moon-cron.parse("1,,2 9 * * *") is Err(_))
}

///|
test "next same day and next day" {
  let cron = @moon-cron.parse("38 9 * * *").unwrap()
  let t1 = cron
    .next_after({ year: 2026, month: 12, day: 25, hour: 8, minute: 0, })
    .unwrap()
  assert_eq(t1.to_string(), "2026-12-25 09:38")
  let t2 = cron.next_after(t1).unwrap()
  assert_eq(t2.to_string(), "2026-12-26 09:38")
}

///|
test "next across month and year" {
  let cron = @moon-cron.parse("0 0 1 1 *").unwrap()
  let t = cron
    .next_after({ year: 2026, month: 12, day: 25, hour: 21, minute: 0, })
    .unwrap()
  assert_eq(t.to_string(), "2027-01-01 00:00")
}

///|
test "leap day" {
  let cron = @moon-cron.parse("0 12 29 2 *").unwrap()
  let t = cron
    .next_after({ year: 2027, month: 3, day: 1, hour: 0, minute: 0, })
    .unwrap()
  assert_eq(t.to_string(), "2028-02-29 12:00")
}

///|
test "monthly 31 skips short months" {
  let cron = @moon-cron.parse("0 0 31 * *").unwrap()
  let t = cron
    .next_after({ year: 2027, month: 1, day: 31, hour: 0, minute: 0, })
    .unwrap()
  assert_eq(t.to_string(), "2027-03-31 00:00")
}

///|
test "dom dow or semantics" {
  // 每月1日或周一 00:00；2026-12-25 是周五，下一次是周一 12-28
  let cron = @moon-cron.parse("0 0 1 * 1").unwrap()
  let t = cron
    .next_after({ year: 2026, month: 12, day: 25, hour: 0, minute: 0, })
    .unwrap()
  assert_eq(t.to_string(), "2026-12-28 00:00")
}

///|
test "impossible date returns none" {
  let cron = @moon-cron.parse("0 0 30 2 *").unwrap()
  let t = cron.next_after({ year: 2026, month: 1, day: 1, hour: 0, minute: 0, })
  assert_true(t is None)
}

///|
test "next_n" {
  let cron = @moon-cron.parse("0 9 * * 1").unwrap()
  let ts = cron.next_n(
    { year: 2026, month: 12, day: 25, hour: 0, minute: 0, },
    3,
  )
  assert_eq(ts.length(), 3)
  assert_eq(ts[0].to_string(), "2026-12-28 09:00")
  assert_eq(ts[1].to_string(), "2027-01-04 09:00")
  assert_eq(ts[2].to_string(), "2027-01-11 09:00")
}

///|
test "weekday calculation" {
  assert_eq(@moon-cron.weekday_of(2026, 12, 25), 5) // 周五
  assert_eq(@moon-cron.weekday_of(1970, 1, 1), 4) // 周四
  assert_eq(@moon-cron.weekday_of(2028, 2, 29), 2) // 周二
}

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

///|
test "whitespace and leading zeros" {
  // 连续空格、制表符、前导零都应容错
  let cron = @moon-cron.parse("  05\t09  * * *  ").unwrap()
  assert_eq(cron.minutes, [5])
  assert_eq(cron.hours, [9])
  assert_eq(cron.describe(), "每天 09:05")
}

///|
test "list dedupe and sort" {
  let cron = @moon-cron.parse("30,5,30,15 9 * * *").unwrap()
  assert_eq(cron.minutes, [5, 15, 30])
  // 星期 0 与 7 同为周日，去重后只剩一个
  let sun = @moon-cron.parse("0 0 * * 0,7").unwrap()
  assert_eq(sun.weekdays, [0])
}

///|
test "step from value" {
  // 标准 Cron：2/15 表示从 2 起每 15 分钟
  let cron = @moon-cron.parse("2/15 * * * *").unwrap()
  assert_eq(cron.minutes, [2, 17, 32, 47])
}

///|
test "unsupported syntax errors are explicit" {
  // @别名、Quartz 符号、英文缩写：申报明确不做，报错要点名
  assert_true(@moon-cron.parse("@daily") is Err(_))
  assert_true(@moon-cron.parse("0 0 L * *") is Err(_))
  assert_true(@moon-cron.parse("0 0 ? * *") is Err(_))
  assert_true(@moon-cron.parse("0 9 * JAN *") is Err(_))
  assert_true(@moon-cron.parse("0 9 * * MON") is Err(_))
  assert_true(@moon-cron.parse("") is Err(_))
  assert_true(@moon-cron.parse("0 0 0 * * *") is Err(_)) // 6 段含秒，不支持
}

///|
test "describe variants" {
  assert_eq(
    @moon-cron.parse("* * * * *").unwrap().describe(),
    "每天 每分钟",
  )
  assert_eq(
    @moon-cron.parse("0 9 * * 1-5").unwrap().describe(),
    "每周一、周二、周三、周四、周五 09:00",
  )
  assert_eq(
    @moon-cron.parse("0 0 1 * *").unwrap().describe(),
    "每月1日 00:00",
  )
  assert_eq(
    @moon-cron.parse("30 8 * 1 *").unwrap().describe(),
    "1月每天 08:30",
  )
  assert_eq(
    @moon-cron.parse("0,30 9 * * *").unwrap().describe(),
    "每天 09:00、09:30",
  )
}

///|
test "matches or semantics" {
  // 每月 1 日或周一：2026-12-28 周一命中，12-29 周二不命中，2027-01-01 命中
  let cron = @moon-cron.parse("0 0 1 * 1").unwrap()
  assert_true(
    cron.matches({ year: 2026, month: 12, day: 28, hour: 0, minute: 0, }),
  )
  assert_true(
    !cron.matches({ year: 2026, month: 12, day: 29, hour: 0, minute: 0, }),
  )
  assert_true(
    cron.matches({ year: 2027, month: 1, day: 1, hour: 0, minute: 0, }),
  )
}

///|
test "next_after excludes start itself" {
  let cron = @moon-cron.parse("38 9 * * *").unwrap()
  let t = cron
    .next_after({ year: 2026, month: 12, day: 25, hour: 9, minute: 38, })
    .unwrap()
  assert_eq(t.to_string(), "2026-12-26 09:38")
  // 年末最后一分钟之后跨年
  let every = @moon-cron.parse("* * * * *").unwrap()
  let ny = every
    .next_after({ year: 2026, month: 12, day: 31, hour: 23, minute: 59, })
    .unwrap()
  assert_eq(ny.to_string(), "2027-01-01 00:00")
}

///|
test "century leap year rule" {
  // 2100 不是闰年：2099 年之后下一个 2 月 29 日是 2104 年
  assert_true(!@moon-cron.is_leap_year(2100))
  assert_true(@moon-cron.is_leap_year(2000))
  let cron = @moon-cron.parse("0 12 29 2 *").unwrap()
  let t = cron
    .next_after({ year: 2099, month: 3, day: 1, hour: 0, minute: 0, })
    .unwrap()
  assert_eq(t.to_string(), "2104-02-29 12:00")
}

///|
test "impossible april 31 and next_n zero" {
  let cron = @moon-cron.parse("0 0 31 4 *").unwrap()
  assert_true(
    cron.next_after({ year: 2026, month: 1, day: 1, hour: 0, minute: 0, })
    is None,
  )
  let daily = @moon-cron.parse("38 9 * * *").unwrap()
  assert_eq(
    daily
    .next_n({ year: 2026, month: 12, day: 25, hour: 0, minute: 0, }, 0)
    .length(),
    0,
  )
}

///|
test "datetime validity" {
  assert_true(
    (
      { year: 2028, month: 2, day: 29, hour: 0, minute: 0, } :
      @moon-cron.DateTime).is_valid(),
  )
  assert_true(
    !(
      { year: 2026, month: 2, day: 29, hour: 0, minute: 0, } :
      @moon-cron.DateTime).is_valid(),
  )
  assert_true(
    !(
      { year: 2026, month: 13, day: 1, hour: 0, minute: 0, } :
      @moon-cron.DateTime).is_valid(),
  )
  assert_true(
    !(
      { year: 2026, month: 12, day: 25, hour: 24, minute: 0, } :
      @moon-cron.DateTime).is_valid(),
  )
}

///|
/// moon-cron: Cron 表达式解析与下次触发时间计算。
/// 5 段标准格式：分 时 日 月 星期。

///|
/// 一个本地时间点（不含时区，库不做时区换算）。
pub(all) struct DateTime {
  year : Int
  month : Int // 1-12
  day : Int // 1-31
  hour : Int // 0-23
  minute : Int // 0-59
} derive(Eq, Debug)

///|
/// 解析后的 Cron 表达式：每段是允许取值的集合（已排序去重）。
/// 星期段 0 和 7 都归一为 0（周日）。
pub(all) struct Cron {
  minutes : Array[Int]
  hours : Array[Int]
  days : Array[Int]
  months : Array[Int]
  weekdays : Array[Int]
  dom_restricted : Bool // 日段不是 *
  dow_restricted : Bool // 星期段不是 *
} derive(Eq, Debug)

///|
pub fn is_leap_year(year : Int) -> Bool {
  year % 4 == 0 && (year % 100 != 0 || year % 400 == 0)
}

///|
pub fn days_in_month(year : Int, month : Int) -> Int {
  match month {
    1 | 3 | 5 | 7 | 8 | 10 | 12 => 31
    4 | 6 | 9 | 11 => 30
    2 => if is_leap_year(year) { 29 } else { 28 }
    _ => 0
  }
}

///|
/// 自 1970-01-01 起的天数（Howard Hinnant days_from_civil 算法）。
fn days_from_civil(y0 : Int, m : Int, d : Int) -> Int {
  let y = if m <= 2 { y0 - 1 } else { y0 }
  let era = if y >= 0 { y } else { y - 399 } / 400
  let yoe = y - era * 400
  let mp = if m > 2 { m - 3 } else { m + 9 }
  let doy = (153 * mp + 2) / 5 + d - 1
  let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy
  era * 146097 + doe - 719468
}

///|
/// 星期几：0=周日 ... 6=周六。1970-01-01 是周四。
pub fn weekday_of(year : Int, month : Int, day : Int) -> Int {
  let days = days_from_civil(year, month, day)
  let w = (days + 4) % 7
  if w < 0 { w + 7 } else { w }
}

///|
fn pad2(n : Int) -> String {
  if n < 10 { "0" + n.to_string() } else { n.to_string() }
}

///|
pub fn DateTime::to_string(self : DateTime) -> String {
  "\{self.year}-\{pad2(self.month)}-\{pad2(self.day)} \{pad2(self.hour)}:\{pad2(self.minute)}"
}

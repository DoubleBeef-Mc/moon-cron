///|
/// moon-cron: Cron 表达式解析与下次触发时间计算。
///
/// 5 段标准格式：分 时 日 月 星期（POSIX 语义）。
/// 每段支持 `*`、单值、逗号列表、连字符范围、步长。
/// 日与星期同时限定时满足其一即触发（标准 Cron 或语义）。
///
/// 明确不支持（与项目申报书一致）：秒/年份扩展段、Quartz 的
/// L/W/#/? 符号、@daily 等别名、月份/星期英文缩写、时区与
/// 夏令时换算。时间按调用方给定的本地时间字段计算。

///|
/// 一个本地时间点（不含时区，库不做时区换算）。
#derive(Eq, Debug)
pub(all) struct DateTime {
  year : Int32
  month : Int32 // 1-12
  day : Int32 // 1-31
  hour : Int32 // 0-23
  minute : Int32 // 0-59
}

///|
/// 时间点字段是否合法（月份 1-12、日不超过当月天数、时分在范围内）。
/// CLI 用它拦截 2026-13-40T25:99 这类输入，库函数本身不做时区换算。
pub fn DateTime::is_valid(self : DateTime) -> Bool {
  self.month >= 1 &&
  self.month <= 12 &&
  self.day >= 1 &&
  self.day <= days_in_month(self.year, self.month) &&
  self.hour >= 0 &&
  self.hour <= 23 &&
  self.minute >= 0 &&
  self.minute <= 59
}

///|
/// 解析后的 Cron 表达式：每段是允许取值的集合（已排序去重）。
/// 星期段 0 和 7 都归一为 0（周日）。
#derive(Eq, Debug)
pub(all) struct Cron {
  minutes : Array[Int32]
  hours : Array[Int32]
  days : Array[Int32]
  months : Array[Int32]
  weekdays : Array[Int32]
  dom_restricted : Bool // 日段不是 *
  dow_restricted : Bool // 星期段不是 *
}

///|
pub fn is_leap_year(year : Int32) -> Bool {
  year % 4 == 0 && (year % 100 != 0 || year % 400 == 0)
}

///|
pub fn days_in_month(year : Int32, month : Int32) -> Int32 {
  if month == 2 {
    if is_leap_year(year) {
      29
    } else {
      28
    }
  } else if month == 4 || month == 6 || month == 9 || month == 11 {
    30
  } else if month >= 1 && month <= 12 {
    31
  } else {
    0
  }
}

///|
/// 自 1970-01-01 起的天数（Howard Hinnant days_from_civil 算法）。
fn days_from_civil(y0 : Int32, m : Int32, d : Int32) -> Int32 {
  let y = if m <= 2 { y0 - 1 } else { y0 }
  let era = (if y >= 0 { y } else { y - 399 }) / 400
  let yoe = y - era * 400
  let mp = if m > 2 { m - 3 } else { m + 9 }
  let doy = (153 * mp + 2) / 5 + d - 1
  let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy
  era * 146097 + doe - 719468
}

///|
/// 星期几：0=周日 ... 6=周六。1970-01-01 是周四。
pub fn weekday_of(year : Int32, month : Int32, day : Int32) -> Int32 {
  let days = days_from_civil(year, month, day)
  let w = (days + 4) % 7
  if w < 0 {
    w + 7
  } else {
    w
  }
}

///|
fn pad2(n : Int32) -> String {
  if n < 10 {
    "0" + n.to_string()
  } else {
    n.to_string()
  }
}

///|
pub fn DateTime::to_string(self : DateTime) -> String {
  "\{self.year}-\{pad2(self.month)}-\{pad2(self.day)} \{pad2(self.hour)}:\{pad2(self.minute)}"
}

///|
fn split_by(s : String, sep : Char) -> Array[String] {
  let out : Array[String] = []
  let buf = StringBuilder()
  for ch in s {
    if ch == sep {
      out.push(buf.to_string())
      buf.reset()
    } else {
      buf.write_char(ch)
    }
  }
  out.push(buf.to_string())
  out
}

///|
fn parse_uint(s : String) -> Int32? {
  if s.length() == 0 {
    return None
  }
  let mut n = 0
  for ch in s {
    if ch < '0' || ch > '9' {
      return None
    }
    n = n * 10 + (ch.to_int() - 48)
  }
  Some(n)
}

///|
fn contains(xs : Array[Int32], v : Int32) -> Bool {
  for x in xs {
    if x == v {
      return true
    }
  }
  false
}

///|
/// 解析一段字段，如 "*"、"1,15"、"1-5"、"*/15"、"1-30/2"。
/// lo/hi 为该段合法范围，name 用于报错定位。
fn parse_field(
  text : String,
  lo : Int32,
  hi : Int32,
  name : String,
) -> Result[Array[Int32], String] {
  // Quartz 符号与英文缩写明确不支持，点名报错
  for ch in text {
    if ch == 'L' || ch == 'W' || ch == '#' || ch == '?' {
      return Err(
        name + "段不支持 Quartz 符号 " + ch.to_string() + ": " + text,
      )
    }
    if (ch >= 'A' && ch <= 'Z') || (ch >= 'a' && ch <= 'z') {
      return Err(
        name +
        "段不支持英文缩写（如 JAN/MON），请用数字: " +
        text,
      )
    }
  }
  let values : Array[Int32] = []
  for item in split_by(text, ',') {
    if item.length() == 0 {
      return Err(name + "段有空列表项: " + text)
    }
    // 步长
    let slash = split_by(item, '/')
    if slash.length() > 2 {
      return Err(name + "段步长写法不对: " + item)
    }
    let mut step = 1
    if slash.length() == 2 {
      match parse_uint(slash[1]) {
        Some(s) =>
          if s == 0 {
            return Err(name + "段步长不能为 0: " + item)
          } else {
            step = s
          }
        None => return Err(name + "段步长不是数字: " + item)
      }
    }
    let range = slash[0]
    let mut start = lo
    let mut end = hi
    if range == "*" {
      // 全范围
    } else {
      let dash = split_by(range, '-')
      if dash.length() == 1 {
        match parse_uint(dash[0]) {
          Some(v) => {
            start = v
            end = if slash.length() == 2 { hi } else { v }
          }
          None => return Err(name + "段不是数字: " + item)
        }
      } else if dash.length() == 2 {
        match (parse_uint(dash[0]), parse_uint(dash[1])) {
          (Some(a), Some(b)) => {
            start = a
            end = b
          }
          _ => return Err(name + "段范围不是数字: " + item)
        }
      } else {
        return Err(name + "段范围写法不对: " + item)
      }
    }
    if start < lo || end > hi {
      return Err(
        name +
        "段越界（合法 " +
        lo.to_string() +
        "-" +
        hi.to_string() +
        "）: " +
        item,
      )
    }
    if start > end {
      return Err(name + "段范围反写: " + item)
    }
    let mut v = start
    while v <= end {
      if !contains(values, v) {
        values.push(v)
      }
      v = v + step
    }
  }
  // 排序（插入排序，集合很小）
  for i in 1..<values.length() {
    let mut j = i
    while j > 0 && values[j - 1] > values[j] {
      let tmp = values[j - 1]
      values[j - 1] = values[j]
      values[j] = tmp
      j = j - 1
    }
  }
  Ok(values)
}

///|
/// 解析 5 段 Cron 表达式：分 时 日 月 星期。
pub fn parse(expr : String) -> Result[Cron, String] {
  // @daily 等别名明确不支持，给出等价写法提示而不是笼统报错
  let trimmed = expr.trim()
  if trimmed.length() > 0 && trimmed[0] == '@' {
    return Err(
      "不支持 @ 别名（如 @daily），请写 5 段表达式，如每天零点写 \"0 0 * * *\"",
    )
  }
  // 段间空白容错：空格、制表符、连续空白都可
  let fields : Array[String] = []
  let buf = StringBuilder()
  let mut buf_len = 0
  for ch in expr {
    if ch == ' ' || ch == '\t' {
      if buf_len > 0 {
        fields.push(buf.to_string())
        buf.reset()
        buf_len = 0
      }
    } else {
      buf.write_char(ch)
      buf_len = buf_len + 1
    }
  }
  if buf_len > 0 {
    fields.push(buf.to_string())
  }
  if fields.length() != 5 {
    return Err(
      "表达式应为 5 段（分 时 日 月 星期），实际 " +
      fields.length().to_string() +
      " 段，如 \"38 9 * * *\"",
    )
  }
  let minutes = match parse_field(fields[0], 0, 59, "分钟") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let hours = match parse_field(fields[1], 0, 23, "小时") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let days = match parse_field(fields[2], 1, 31, "日") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let months = match parse_field(fields[3], 1, 12, "月") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let raw_weekdays = match parse_field(fields[4], 0, 7, "星期") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let weekdays : Array[Int32] = []
  for w in raw_weekdays {
    let v = if w == 7 { 0 } else { w }
    if !contains(weekdays, v) {
      weekdays.push(v)
    }
  }
  Ok({
    minutes,
    hours,
    days,
    months,
    weekdays,
    dom_restricted: fields[2] != "*",
    dow_restricted: fields[4] != "*",
  })
}

///|
/// 某时间点是否命中。日与星期同时限定时，标准 Cron 语义：满足其一即触发。
pub fn Cron::matches(self : Cron, t : DateTime) -> Bool {
  if !contains(self.minutes, t.minute) {
    return false
  }
  if !contains(self.hours, t.hour) {
    return false
  }
  if !contains(self.months, t.month) {
    return false
  }
  let dom_ok = contains(self.days, t.day)
  let dow_ok = contains(self.weekdays, weekday_of(t.year, t.month, t.day))
  if self.dom_restricted && self.dow_restricted {
    dom_ok || dow_ok
  } else if self.dom_restricted {
    dom_ok
  } else if self.dow_restricted {
    dow_ok
  } else {
    true
  }
}

///|
fn add_one_minute(t : DateTime) -> DateTime {
  let mut year = t.year
  let mut month = t.month
  let mut day = t.day
  let mut hour = t.hour
  let mut minute = t.minute + 1
  if minute > 59 {
    minute = 0
    hour = hour + 1
  }
  if hour > 23 {
    hour = 0
    day = day + 1
  }
  if day > days_in_month(year, month) {
    day = 1
    month = month + 1
  }
  if month > 12 {
    month = 1
    year = year + 1
  }
  { year, month, day, hour, minute, }
}

///|
fn next_month_start(t : DateTime) -> DateTime {
  if t.month == 12 {
    { year: t.year + 1, month: 1, day: 1, hour: 0, minute: 0, }
  } else {
    { year: t.year, month: t.month + 1, day: 1, hour: 0, minute: 0, }
  }
}

///|
fn next_day_start(t : DateTime) -> DateTime {
  if t.day >= days_in_month(t.year, t.month) {
    next_month_start(t)
  } else {
    { year: t.year, month: t.month, day: t.day + 1, hour: 0, minute: 0, }
  }
}

///|
fn next_hour_start(t : DateTime) -> DateTime {
  if t.hour >= 23 {
    next_day_start(t)
  } else {
    { year: t.year, month: t.month, day: t.day, hour: t.hour + 1, minute: 0, }
  }
}

///|
/// 从 from 之后（不含 from 本身）找下一次触发。
/// 按月/日/时整段跳跃而不是逐分钟扫描：无解表达式（如 2 月 30 日）
/// 也能在少量步数内确认。最多向前找 5 年，找不到返回 None，不死循环。
pub fn Cron::next_after(self : Cron, from : DateTime) -> DateTime? {
  let mut t = add_one_minute(from)
  while t.year <= from.year + 5 {
    if !contains(self.months, t.month) {
      t = next_month_start(t)
      continue
    }
    let dom_ok = contains(self.days, t.day)
    let dow_ok = contains(self.weekdays, weekday_of(t.year, t.month, t.day))
    let day_ok = if self.dom_restricted && self.dow_restricted {
      dom_ok || dow_ok
    } else if self.dom_restricted {
      dom_ok
    } else if self.dow_restricted {
      dow_ok
    } else {
      true
    }
    if !day_ok {
      t = next_day_start(t)
      continue
    }
    if !contains(self.hours, t.hour) {
      t = next_hour_start(t)
      continue
    }
    if contains(self.minutes, t.minute) {
      return Some(t)
    }
    t = add_one_minute(t)
  }
  None
}

///|
/// 接下来 n 次触发时间。
pub fn Cron::next_n(self : Cron, from : DateTime, n : Int32) -> Array[DateTime] {
  let out : Array[DateTime] = []
  let mut cur = from
  while out.length() < n {
    match self.next_after(cur) {
      Some(t) => {
        out.push(t)
        cur = t
      }
      None => break
    }
  }
  out
}

///|
fn join_ints(xs : Array[Int32]) -> String {
  let buf = StringBuilder()
  for i in 0..<xs.length() {
    if i > 0 {
      buf.write_string("、")
    }
    buf.write_string(xs[i].to_string())
  }
  buf.to_string()
}

///|
/// 把表达式翻成人话，如 38 9 * * * → 每天 09:38。
pub fn Cron::describe(self : Cron) -> String {
  let weekday_names = [
    "周日", "周一", "周二", "周三", "周四", "周五", "周六",
  ]
  let mut when = ""
  if self.months.length() < 12 {
    when = when + join_ints(self.months) + "月"
  }
  if self.dom_restricted && self.dow_restricted {
    when = when + join_ints(self.days) + "日或"
    for i in 0..<self.weekdays.length() {
      if i > 0 {
        when = when + "、"
      }
      when = when + weekday_names[self.weekdays[i]]
    }
  } else if self.dom_restricted {
    // 已限定月份时说「2月30日」，未限定时说「每月30日」
    when = when +
      (if self.months.length() < 12 { "" } else { "每月" }) +
      join_ints(self.days) +
      "日"
  } else if self.dow_restricted {
    when = when + "每"
    for i in 0..<self.weekdays.length() {
      if i > 0 {
        when = when + "、"
      }
      when = when + weekday_names[self.weekdays[i]]
    }
  } else if when.length() == 0 {
    when = "每天"
  } else {
    // 只限定了月份：如「1月每天」
    when = when + "每天"
  }
  let mut at = ""
  if self.hours.length() == 24 && self.minutes.length() == 60 {
    at = "每分钟"
  } else if self.hours.length() == 24 {
    at = "每小时的" + join_ints(self.minutes) + "分"
  } else if self.minutes.length() == 60 {
    at = join_ints(self.hours) + "点的每一分钟"
  } else {
    for hi in 0..<self.hours.length() {
      for mi in 0..<self.minutes.length() {
        if at.length() > 0 {
          at = at + "、"
        }
        at = at + pad2(self.hours[hi]) + ":" + pad2(self.minutes[mi])
      }
    }
  }
  when + " " + at
}

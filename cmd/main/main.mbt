///|
/// CLI: moon run cmd/main -- "38 9 * * *" [起始时间 YYYY-MM-DDTHH:MM] [次数]
/// 例: moon run cmd/main -- "38 9 * * *" 2026-12-25T21:00 3
fn parse_datetime(s : String) -> @lib.DateTime? {
  // 固定格式 YYYY-MM-DDTHH:MM，逐位解析
  let chars : Array[Char] = []
  for ch in s {
    chars.push(ch)
  }
  if chars.length() != 16 {
    return None
  }
  fn num(a : Int32, b : Int32) -> Int32? {
    let x = chars[a]
    let y = chars[b]
    if x < '0' || x > '9' || y < '0' || y > '9' {
      None
    } else {
      Some((x.to_int() - 48) * 10 + (y.to_int() - 48))
    }
  }
  let year_hi = num(0, 1)
  let year_lo = num(2, 3)
  let month = num(5, 6)
  let day = num(8, 9)
  let hour = num(11, 12)
  let minute = num(14, 15)
  match (year_hi, year_lo, month, day, hour, minute) {
    (Some(a), Some(b), Some(mo), Some(d), Some(h), Some(mi)) =>
      Some({ year: a * 100 + b, month: mo, day: d, hour: h, minute: mi, })
    _ => None
  }
}

///|
fn run(expr : String, from : @lib.DateTime, n : Int32) -> Unit {
  match @lib.parse(expr) {
    Err(e) => println("解析失败: " + e)
    Ok(cron) => {
      println("表达式: " + expr)
      println("人话: " + cron.describe())
      println(
        "起始: " +
        from.to_string() +
        " 之后接下来 " +
        n.to_string() +
        " 次:",
      )
      let ts = cron.next_n(from, n)
      if ts.length() == 0 {
        println("  （5 年内无触发，表达式可能无解）")
      }
      for t in ts {
        println("  " + t.to_string())
      }
    }
  }
}

///|
fn main {
  let args = @env.args()
  // args[0] 是程序名
  if args.length() < 2 {
    println(
      "用法: moon run cmd/main -- \"<cron表达式>\" [起始 YYYY-MM-DDTHH:MM] [次数]",
    )
    println("示例演示:")
    run(
      "38 9 * * *",
      { year: 2026, month: 12, day: 25, hour: 21, minute: 0, },
      3,
    )
    run(
      "0 9 * * 1",
      { year: 2026, month: 12, day: 25, hour: 21, minute: 0, },
      3,
    )
    run(
      "*/15 * * * *",
      { year: 2026, month: 12, day: 25, hour: 21, minute: 7, },
      4,
    )
    return
  }
  let expr = args[1]
  let mut from : @lib.DateTime = {
    year: 2026,
    month: 1,
    day: 1,
    hour: 0,
    minute: 0,
  }
  if args.length() >= 3 {
    match parse_datetime(args[2]) {
      Some(t) => from = t
      None => {
        println("起始时间格式不对，应为 YYYY-MM-DDTHH:MM")
        return
      }
    }
  }
  let mut n = 5
  if args.length() >= 4 {
    let mut v = 0
    let mut ok = true
    for ch in args[3] {
      if ch < '0' || ch > '9' {
        ok = false
      } else {
        v = v * 10 + (ch.to_int() - 48)
      }
    }
    if ok && v > 0 {
      n = v
    }
  }
  run(expr, from, n)
}

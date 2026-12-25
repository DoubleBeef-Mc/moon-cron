///|
/// CLI 入口：解析 Cron 表达式，输出人话描述和接下来 N 次触发时间。
///
/// 用法:
///   moon run cmd/main -- "<cron表达式>" [起始 YYYY-MM-DDTHH:MM] [次数]
///   moon run cmd/main -- --help
/// 例:
///   moon run cmd/main -- "38 9 * * *" 2026-12-25T21:00 3
/// 不带参数时打印用法并跑三组示例演示。

///|
fn print_help() -> Unit {
  println("moon-cron：Cron 表达式解析与下次触发时间计算")
  println("")
  println(
    "用法: moon run cmd/main -- \"<cron表达式>\" [起始 YYYY-MM-DDTHH:MM] [次数]",
  )
  println("      moon run cmd/main -- --help")
  println("")
  println("参数:")
  println(
    "  cron表达式  5 段：分 时 日 月 星期，如 \"38 9 * * *\"（每天 09:38）",
  )
  println(
    "              每段支持 *、单值、列表 1,15、范围 1-5、步长 */15",
  )
  println(
    "  起始时间    可选，默认 2026-01-01T00:00；不含起始时刻本身",
  )
  println("  次数        可选，1-100，默认 5")
  println("")
  println("示例:")
  println("  moon run cmd/main -- \"38 9 * * *\" 2026-12-25T21:00 3")
  println("  moon run cmd/main -- \"0 9 * * 1-5\" 2026-12-25T21:00 5")
  println("  moon run cmd/main -- \"*/15 * * * *\"")
  println("")
  println(
    "说明: 按本地时间字段计算，不做时区/夏令时换算；",
  )
  println(
    "      不支持 @daily 别名、秒段、Quartz 的 L/W/#/? 符号。",
  )
}

///|
/// 解析固定格式 YYYY-MM-DDTHH:MM，并校验字段合法性
/// （月份 1-12、日不超过当月天数含闰年、时 0-23、分 0-59）。
fn parse_datetime(s : String) -> @lib.DateTime? {
  let chars : Array[Char] = []
  for ch in s {
    chars.push(ch)
  }
  if chars.length() != 16 {
    return None
  }
  if chars[4] != '-' || chars[7] != '-' || chars[10] != 'T' || chars[13] != ':' {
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
    (Some(a), Some(b), Some(mo), Some(d), Some(h), Some(mi)) => {
      let t : @lib.DateTime = {
        year: a * 100 + b,
        month: mo,
        day: d,
        hour: h,
        minute: mi,
      }
      if t.is_valid() {
        Some(t)
      } else {
        None
      }
    }
    _ => None
  }
}

///|
fn run(expr : String, from : @lib.DateTime, n : Int32) -> Unit {
  match @lib.parse(expr) {
    Err(e) => {
      println("解析失败: " + e)
      println(
        "提示: 5 段格式为「分 时 日 月 星期」，如 \"38 9 * * *\" 表示每天 09:38。",
      )
      println("      运行 moon run cmd/main -- --help 查看完整用法。")
    }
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
        println(
          "  （5 年内无触发，表达式可能无解，如 2 月 30 日）",
        )
      } else if ts.length() < n {
        println(
          "  （5 年内只有 " + ts.length().to_string() + " 次触发）",
        )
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
  if args.length() >= 2 &&
    (args[1] == "--help" || args[1] == "-h" || args[1] == "help") {
    print_help()
    return
  }
  if args.length() < 2 {
    print_help()
    println("")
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
  if args.length() > 4 {
    println(
      "参数太多了。用法: moon run cmd/main -- \"<cron表达式>\" [起始 YYYY-MM-DDTHH:MM] [次数]",
    )
    println("表达式记得用引号包起来，如 \"38 9 * * *\"。")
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
        println(
          "起始时间不对: \"" +
          args[2] +
          "\"。应为 YYYY-MM-DDTHH:MM 且日期真实存在，如 2026-12-25T21:00。",
        )
        return
      }
    }
  }
  let mut n = 5
  if args.length() >= 4 {
    let mut v = 0
    let mut ok = args[3].length() > 0
    for ch in args[3] {
      if ch < '0' || ch > '9' {
        ok = false
      } else {
        v = v * 10 + (ch.to_int() - 48)
      }
    }
    if !ok || v < 1 || v > 100 {
      println(
        "次数不对: \"" + args[3] + "\"。应为 1-100 的整数，如 5。",
      )
      return
    }
    n = v
  }
  run(expr, from, n)
}

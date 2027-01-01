mod client;
mod parsers;

use anyhow::{anyhow, Result};
use chrono::Local;
use clap::{Parser, Subcommand, ValueEnum};
use client::JwClient;
use parsers::*;
use regex::Regex;
use std::collections::{BTreeMap, HashSet};
use std::fs;
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::Arc;
use std::time::Duration;

#[derive(Parser)]
#[command(
    name = "ycust-jw",
    version,
    about = "银科教务 CLI — 银川科技学院强智教务系统零依赖 Rust 客户端"
)]
struct Cli {
    /// 学号（也可通过环境变量 JW_USER 提供）
    #[arg(short = 'u', long = "user", env = "JW_USER", global = true)]
    user: Option<String>,

    /// 密码（也可通过环境变量 JW_PWD 提供）
    #[arg(short = 'p', long = "pwd", env = "JW_PWD", global = true)]
    pwd: Option<String>,

    /// 以 JSON 格式输出结果
    #[arg(long = "json", global = true)]
    json: bool,

    #[command(subcommand)]
    cmd: Cmd,
}

#[derive(Clone, Copy, ValueEnum)]
enum SearchMode {
    Teacher,
    Class,
    Course,
}

#[derive(Clone, Copy, ValueEnum)]
enum EvalMode {
    High,
    Perfect,
}

#[derive(Clone, Copy, ValueEnum)]
enum XkType {
    Ggxxk,
    Bxxk,
    Xxxk,
    Bxqjhxk,
    Knjxk,
    Cxxk,
}

impl XkType {
    fn key(self) -> &'static str {
        match self {
            XkType::Ggxxk => "ggxxk",
            XkType::Bxxk => "bxxk",
            XkType::Xxxk => "xxxk",
            XkType::Bxqjhxk => "bxqjhxk",
            XkType::Knjxk => "knjxk",
            XkType::Cxxk => "cxxk",
        }
    }
    fn camel(self) -> &'static str {
        match self {
            XkType::Ggxxk => "Ggxxk",
            XkType::Bxxk => "Bxxk",
            XkType::Xxxk => "Xxxk",
            XkType::Bxqjhxk => "Bxqjhxk",
            XkType::Knjxk => "Knjxk",
            XkType::Cxxk => "Cxxk",
        }
    }
}

#[derive(Subcommand)]
enum Cmd {
    /// 登录教务系统并保存本地会话
    Login,
    /// 检测当前登录会话是否有效
    Alive,
    /// 发送轻量心跳包保活
    Keepalive,
    /// 查看个人学籍信息
    Info {
        /// 显示完整身份证号与出生日期
        #[arg(long)]
        raw: bool,
    },
    /// 查询成绩与加权 GPA
    Grades {
        /// 指定学年学期（如 2026-2027-1），留空查全部
        #[arg(long)]
        term: Option<String>,
        /// 显示按学期汇总的加权 GPA
        #[arg(long)]
        gpa: bool,
        /// 显示全部原始记录（不去重）
        #[arg(long)]
        all: bool,
    },
    /// 查询个人课表
    Timetable {
        #[arg(long)]
        term: Option<String>,
        #[arg(long)]
        week: Option<u32>,
    },
    /// 导出标准 .ics 日历文件（含错峰作息）
    Ics {
        #[arg(long)]
        term: Option<String>,
        #[arg(long, default_value = "ycust_schedule.ics")]
        out: String,
    },
    /// 查看校历与当前教学周
    Calendar,
    /// 查询空教室（支持全天/上午/下午及 A1-A9/G1-G2 过滤）
    Rooms {
        #[arg(long, default_value_t = 1)]
        week: u32,
        /// 星期 1-7
        #[arg(long, default_value_t = 1)]
        day: u32,
        /// 节次：all(全天) | am(上午) | pm(下午) | 1..5 | 0102..0910
        #[arg(long, default_value = "1")]
        period: String,
        /// 教学楼前缀（如 A1..A9, G1, G2）
        #[arg(long, default_value = "")]
        building: String,
        #[arg(long)]
        term: Option<String>,
    },
    /// 蹭课查询（支持按教师、班级、课程名 + 任意周次）
    Search {
        #[arg(long, value_enum, default_value_t = SearchMode::Teacher)]
        mode: SearchMode,
        #[arg(long, default_value_t = 1)]
        week: u32,
        #[arg(long)]
        term: Option<String>,
        /// 关键词
        query: String,
    },
    /// 查询考试安排
    Exams {
        #[arg(long)]
        term: Option<String>,
    },
    /// 查看银川科技学院错峰作息时间表（离线）
    Schedule,
    /// 对照培养方案核对必修/限选/选修毕业学分进度
    Progress,
    /// 查询未获得学分 / 挂科预警
    Missing,
    /// 查看教学评价批次，或执行一键自动评教
    Eval {
        /// 自动填写未评教课程
        #[arg(long)]
        auto: bool,
        #[arg(long, value_enum, default_value_t = EvalMode::High)]
        mode: EvalMode,
        #[arg(long, default_value = "老师教学认真负责，讲解清晰，收获很大。")]
        comment: String,
        /// 正式提交（默认仅保存草稿）
        #[arg(long)]
        submit: bool,
    },
    /// 查看开放中的选课轮次
    Rounds,
    /// 检索选课通道课程列表
    Xklist {
        #[arg(long = "type", value_enum, default_value_t = XkType::Ggxxk)]
        xk_type: XkType,
        #[arg(long, default_value = "")]
        query: String,
    },
    /// 多线程高频抢课（支持全 6 通道）
    Xkgrab {
        #[arg(long = "type", value_enum, default_value_t = XkType::Ggxxk)]
        xk_type: XkType,
        #[arg(long)]
        kcid: String,
        #[arg(long)]
        jid: String,
        #[arg(long, default_value_t = 4)]
        threads: usize,
        #[arg(long, default_value_t = 350)]
        interval_ms: u64,
        #[arg(long, default_value_t = 60)]
        max_attempts: usize,
    },
    /// 教务公告
    Notice,
    /// 社会考试 / 四六级报名
    Society,
    /// 教材订购
    Textbook,
    /// 实验课表
    Labtable,
}

fn ensure_authed(cli: &Cli) -> Result<JwClient> {
    let mut c = JwClient::new(true)?;
    if let (Some(u), Some(p)) = (&cli.user, &cli.pwd) {
        if !c.is_alive().unwrap_or(false) {
            c.login(u, p)?;
        }
        return Ok(c);
    }
    if !c.is_alive()? {
        return Err(anyhow!("会话已过期，请先运行 `ycust-jw -u <学号> -p <密码> login`"));
    }
    Ok(c)
}

fn resolve_term(c: &JwClient, term: &Option<String>) -> Result<String> {
    if let Some(t) = term {
        if !t.trim().is_empty() {
            return Ok(t.trim().to_string());
        }
    }
    let html = c.get_text("/jxzl/jxzl_query")?;
    let (t, _) = parse_calendar_start(&html);
    Ok(t)
}

fn print_table(rows: &[Vec<String>]) {
    if rows.is_empty() {
        println!("未查询到数据");
        return;
    }
    for (i, r) in rows.iter().enumerate() {
        println!("{}", r.join(" | "));
        if i == 0 {
            println!("{}", "-".repeat(64));
        }
    }
}

fn main() -> Result<()> {
    let cli = Cli::parse();

    match &cli.cmd {
        Cmd::Schedule => {
            println!("银川科技学院作息时间表（无冬夏令时切换）：");
            println!("  第 1–2 节                 08:00–09:40  (08:00-08:45 / 休10分 / 08:55-09:40)");
            println!("  第 3–4 节（A1–A6）        10:00–11:40  (10:00-10:45 / 休10分 / 10:55-11:40)");
            println!("  第 3–4 节（A7–A9/G1–G2）  10:10–11:50  (10:10-10:55 / 休10分 / 11:05-11:50)");
            println!("  第 5–6 节                 14:00–15:35  (14:00-14:45 / 休5分  / 14:50-15:35)");
            println!("  第 7–8 节                 15:55–17:30  (15:55-16:40 / 休5分  / 16:45-17:30)");
            println!("  第 9–10 节                19:00–20:35  (19:00-19:45 / 休5分  / 19:50-20:35)");
            return Ok(());
        }
        Cmd::Login => {
            let u = cli
                .user
                .as_deref()
                .ok_or_else(|| anyhow!("请提供学号：-u <学号> 或设置 JW_USER"))?;
            let p = cli
                .pwd
                .as_deref()
                .ok_or_else(|| anyhow!("请提供密码：-p <密码> 或设置 JW_PWD"))?;
            let mut c = JwClient::new(false)?;
            c.login(u, p)?;
            println!("✅ 登录成功（学号 {u}），会话已保存至 {}", client::session_path().display());
            return Ok(());
        }
        Cmd::Alive => {
            let c = JwClient::new(true)?;
            let ok = c.is_alive()?;
            println!("{}", if ok { "✅ 会话有效" } else { "❌ 会话已失效" });
            if !ok {
                std::process::exit(1);
            }
            return Ok(());
        }
        Cmd::Keepalive => {
            let c = JwClient::new(true)?;
            let n = c.keepalive()?;
            println!("✅ 心跳成功（{} bytes）", n);
            return Ok(());
        }
        _ => {}
    }

    let c = ensure_authed(&cli)?;

    match &cli.cmd {
        Cmd::Info { raw } => {
            let html = c.get_text("/grxx/xsxx")?;
            let info = parse_student_info(&html, *raw);
            if cli.json {
                let map: BTreeMap<String, String> = info.into_iter().collect();
                println!("{}", serde_json::to_string_pretty(&map)?);
            } else {
                for (k, v) in info {
                    println!("{k:<6}: {v}");
                }
            }
        }
        Cmd::Calendar => {
            let html = c.get_text("/jxzl/jxzl_query")?;
            let (term, start) = parse_calendar_start(&html);
            let today = Local::now().date_naive();
            let cur_week = start.map(|d| ((today - d).num_days() / 7 + 1).clamp(1, 20));
            if cli.json {
                println!(
                    "{}",
                    serde_json::to_string_pretty(&serde_json::json!({
                        "term": term,
                        "week1_monday": start.map(|d| d.to_string()),
                        "current_week": cur_week,
                    }))?
                );
            } else {
                println!("当前学期：{term}");
                if let Some(d) = start {
                    println!("第1周周一：{d}");
                }
                if let Some(w) = cur_week {
                    println!("当前周次：第 {w} 周");
                }
            }
        }
        Cmd::Grades { term, gpa, all } => {
            let kksj = term.as_deref().unwrap_or("");
            let html = c.post_form(
                "/kscj/cjcx_list",
                &[("kksj", kksj), ("kcxz", ""), ("kcmc", ""), ("xsfs", "all")],
                Some("/kscj/cjcx_query"),
            )?;
            let raw_list = parse_grades(&html);
            let list = if *all { raw_list } else { dedup_grades(&raw_list) };
            if cli.json {
                println!("{}", serde_json::to_string_pretty(&list)?);
                return Ok(());
            }
            if *gpa {
                let mut by_term: BTreeMap<String, (usize, f64, f64)> = BTreeMap::new();
                for r in &list {
                    let e = by_term.entry(r.term.clone()).or_insert((0, 0.0, 0.0));
                    e.0 += 1;
                    e.1 += r.credit;
                    e.2 += r.credit * r.gpa;
                }
                println!("{:<14} {:>4} {:>7} {:>8}", "学期", "门数", "学分", "加权绩点");
                let (mut tn, mut tc, mut tw) = (0usize, 0.0, 0.0);
                for (t, (n, cr, w)) in &by_term {
                    let avg = if *cr > 0.0 { w / cr } else { 0.0 };
                    println!("{t:<14} {n:>4} {cr:>7.1} {avg:>8.3}");
                    tn += n;
                    tc += cr;
                    tw += w;
                }
                let tavg = if tc > 0.0 { tw / tc } else { 0.0 };
                println!("{:<14} {tn:>4} {tc:>7.1} {tavg:>8.3}", "合计");
            } else {
                println!("{:<12} {:<28} {:>6} {:>5} {:>5}", "学期", "课程", "成绩", "学分", "绩点");
                for r in &list {
                    println!(
                        "{:<12} {:<28} {:>6} {:>5.1} {:>5.2}",
                        r.term, r.name, r.score, r.credit, r.gpa
                    );
                }
                println!("\n共 {} 条记录", list.len());
            }
        }
        Cmd::Timetable { term, week } => {
            let t = resolve_term(&c, term)?;
            let path = match week {
                Some(w) => format!("/xskb/xskb_list.do?xnxq01id={t}&zc={w}"),
                None => format!("/xskb/xskb_list.do?xnxq01id={t}"),
            };
            let html = c.get_text(&path)?;
            let mut slots = parse_timetable(&html);
            if let Some(w) = week {
                slots.retain(|s| s.weeks.is_empty() || s.weeks.contains(w));
            }
            if cli.json {
                println!("{}", serde_json::to_string_pretty(&slots)?);
            } else {
                slots.sort_by_key(|s| (s.day_index, s.period_index));
                for s in &slots {
                    println!(
                        "{} 第{}节 ({}-{}) | {} | {} | {} | {}",
                        DAYS[s.day_index],
                        PERIOD_LABELS[s.period_index],
                        s.start_time,
                        s.end_time,
                        s.name,
                        s.room,
                        s.teacher,
                        s.weeks_raw
                    );
                }
                println!("\n共 {} 节课程（学期 {t}）", slots.len());
            }
        }
        Cmd::Ics { term, out } => {
            let cal_html = c.get_text("/jxzl/jxzl_query")?;
            let (cal_term, start_opt) = parse_calendar_start(&cal_html);
            let t = term.clone().unwrap_or(cal_term);
            let start = start_opt.unwrap_or_else(|| Local::now().date_naive());
            let html = c.get_text(&format!("/xskb/xskb_list.do?xnxq01id={t}"))?;
            let slots = parse_timetable(&html);
            let ics = build_ics(&slots, start, &t);
            fs::write(out, ics)?;
            println!("✅ 已导出 {} 门课的 ICS 日历到 {out}（第1周周一：{start}）", slots.len());
        }
        Cmd::Rooms {
            week,
            day,
            period,
            building,
            term,
        } => {
            let t = resolve_term(&c, term)?;
            let day_idx = day.saturating_sub(1).min(6) as usize;
            let w_str = week.to_string();
            let html = c.post_form(
                "/kbcx/kbxx_classroom_ifr",
                &[
                    ("xnxqh", &t),
                    ("skyx", ""),
                    ("xqid", ""),
                    ("jzwid", ""),
                    ("skjsid", ""),
                    ("skjs", ""),
                    ("zc1", &w_str),
                    ("zc2", &w_str),
                    ("skxq1", ""),
                    ("skxq2", ""),
                    ("jc1", ""),
                    ("jc2", ""),
                ],
                Some("/kbcx/kbxx_classroom"),
            )?;
            let rooms = parse_empty_rooms(&html, day_idx, period, building);
            if cli.json {
                println!("{}", serde_json::to_string_pretty(&rooms)?);
            } else {
                println!(
                    "第 {week} 周 {}（{}）空教室（共 {} 间）：",
                    DAYS[day_idx],
                    period,
                    rooms.len()
                );
                for chunk in rooms.chunks(6) {
                    println!("  {}", chunk.join("  "));
                }
            }
        }
        Cmd::Search {
            mode,
            week,
            term,
            query,
        } => {
            let t = resolve_term(&c, term)?;
            let w_str = week.to_string();
            let (endpoint, referer, form): (&str, &str, Vec<(&str, &str)>) = match mode {
                SearchMode::Teacher => (
                    "/kbcx/kbxx_teacher_ifr",
                    "/kbcx/kbxx_teacher",
                    vec![
                        ("xnxqh", &t),
                        ("skyx", ""),
                        ("zc1", &w_str),
                        ("zc2", &w_str),
                        ("jc1", ""),
                        ("jc2", ""),
                        ("skjs", query),
                    ],
                ),
                SearchMode::Class => (
                    "/kbcx/kbxx_xzb_ifr",
                    "/kbcx/kbxx_xzb",
                    vec![
                        ("xnxqh", &t),
                        ("skyx", ""),
                        ("zc1", &w_str),
                        ("zc2", &w_str),
                        ("jc1", ""),
                        ("jc2", ""),
                        ("skbj", query),
                    ],
                ),
                SearchMode::Course => (
                    "/kbcx/kbxx_kc_ifr",
                    "/kbcx/kbxx_kc",
                    vec![
                        ("xnxqh", &t),
                        ("skyx", ""),
                        ("kkyx", ""),
                        ("zzdKcSX", ""),
                        ("kc", query),
                        ("zc1", &w_str),
                        ("zc2", &w_str),
                        ("jc1", ""),
                        ("jc2", ""),
                    ],
                ),
            };
            let html = c.post_form(endpoint, &form, Some(referer))?;
            let items = parse_matrix_schedule(&html, query);
            if cli.json {
                println!("{}", serde_json::to_string_pretty(&items)?);
            } else if items.is_empty() {
                println!("第 {week} 周未查到与「{query}」相关的课表");
            } else {
                for m in &items {
                    println!(
                        "{} · {} 第{}节 | {}",
                        m.title, DAYS[m.day_index], PERIOD_LABELS[m.period_index], m.content
                    );
                }
                println!("\n共 {} 条记录", items.len());
            }
        }
        Cmd::Exams { term } => {
            let t = resolve_term(&c, term)?;
            let html = c.post_form(
                "/xsks/xsksap_list",
                &[("xnxq01id", &t), ("xqlb", "")],
                Some("/xsks/xsksap_query"),
            )?;
            let rows = parse_generic_tables(&html);
            if cli.json {
                println!("{}", serde_json::to_string_pretty(&rows)?);
            } else {
                print_table(&rows);
            }
        }
        Cmd::Progress => {
            let plan_html = c.get_text("/pyfa/topyfamx")?;
            let plan = parse_training_plan(&plan_html);
            let grade_html = c.post_form(
                "/kscj/cjcx_list",
                &[("kksj", ""), ("kcxz", ""), ("kcmc", ""), ("xsfs", "all")],
                Some("/kscj/cjcx_query"),
            )?;
            let eff = dedup_grades(&parse_grades(&grade_html));
            let passed: HashSet<String> = eff
                .iter()
                .filter(|g| g.gpa > 0.0)
                .map(|g| g.name.trim().to_string())
                .collect();

            if cli.json {
                let items: Vec<_> = plan
                    .iter()
                    .map(|p| {
                        serde_json::json!({
                            "code": p.code,
                            "name": p.name,
                            "module": p.module,
                            "credit": p.credit,
                            "passed": passed.contains(p.name.trim()),
                        })
                    })
                    .collect();
                println!("{}", serde_json::to_string_pretty(&items)?);
                return Ok(());
            }

            let passed_cnt = plan.iter().filter(|p| passed.contains(p.name.trim())).count();
            println!("培养方案 {} 门 | 已通过 {} 门\n", plan.len(), passed_cnt);
            for tp in ["必修", "限选", "选修"] {
                let items: Vec<&PlanItem> = plan.iter().filter(|p| p.module == tp).collect();
                if items.is_empty() {
                    continue;
                }
                let tot_c: f64 = items.iter().map(|p| p.credit).sum();
                let got_c: f64 = items
                    .iter()
                    .filter(|p| passed.contains(p.name.trim()))
                    .map(|p| p.credit)
                    .sum();
                println!(
                    "【{tp}】{} 门 / {:.1} 学分 → 已得 {:.1}，缺 {:.1}",
                    items.len(),
                    tot_c,
                    got_c,
                    (tot_c - got_c).max(0.0)
                );
                for m in items.iter().filter(|p| !passed.contains(p.name.trim())) {
                    println!("    未修/未通过: {:<30} {:>5.1} 学分", m.name, m.credit);
                }
                println!();
            }
        }
        Cmd::Missing => {
            let html = c.post_form(
                "/kscj/whdxfcx_list",
                &[("kksj", ""), ("kcxz", ""), ("kcmc", "")],
                Some("/kscj/cjcx_whdxfcx"),
            )?;
            let rows = parse_generic_tables(&html);
            if cli.json {
                println!("{}", serde_json::to_string_pretty(&rows)?);
            } else {
                print_table(&rows);
            }
        }
        Cmd::Eval {
            auto,
            mode,
            comment,
            submit,
        } => {
            let find_html = c.get_text("/xspj/xspj_find.do")?;
            if !*auto {
                let rows = parse_generic_tables(&find_html);
                print_table(&rows);
                return Ok(());
            }
            let re_list = Regex::new(r#"href=["']([^"']*xspj_list\.do[^"']*)["']"#)?;
            let re_edit = Regex::new(r#"openWindow\(['"]([^'"]*xspj_edit\.do[^'"]*)['"]"#)?;
            let mut handled = 0usize;
            for cap in re_list.captures_iter(&find_html) {
                let list_url = cap[1].replace("&amp;", "&");
                let list_html = c.get_text(&list_url)?;
                for ecap in re_edit.captures_iter(&list_html) {
                    let edit_url = ecap[1].replace("&amp;", "&");
                    let edit_html = c.get_text(&edit_url)?;
                    let form_info = parse_eval_form(&edit_html);
                    let mut form: Vec<(String, String)> = form_info
                        .hidden
                        .into_iter()
                        .filter(|(k, _)| k != "issubmit")
                        .collect();
                    form.push(("issubmit".to_string(), if *submit { "1" } else { "0" }.to_string()));
                    let mut first_radio = true;
                    for (name, opts) in &form_info.radios {
                        if opts.is_empty() {
                            continue;
                        }
                        let pick = match mode {
                            EvalMode::High if first_radio && opts.len() >= 2 => &opts[1],
                            _ => &opts[0],
                        };
                        first_radio = false;
                        form.push((name.clone(), pick.clone()));
                    }
                    for ta in &form_info.textareas {
                        form.push((ta.clone(), comment.clone()));
                    }
                    let resp = c.post_form_owned(&form_info.save_action, &form, Some(&edit_url))?;
                    handled += 1;
                    println!(
                        "  [{}] {} -> {} bytes",
                        if *submit { "已提交" } else { "已存草稿" },
                        edit_url,
                        resp.len()
                    );
                }
            }
            if handled == 0 {
                println!("当前没有待评教课程");
            } else {
                println!("✅ 共处理 {handled} 门课程");
            }
        }
        Cmd::Rounds => {
            let html = c.get_text("/xsxk/xklc_list")?;
            let rows = parse_generic_tables(&html);
            print_table(&rows);
        }
        Cmd::Xklist { xk_type, query } => {
            let rounds_html = c.get_text("/xsxk/xklc_list")?;
            let re_idx = Regex::new(r#"xsxk_index[^'"\s<>]*"#)?;
            if let Some(m) = re_idx.find(&rounds_html) {
                let _ = c.get_text(&format!("/xsxk/{}", m.as_str()))?;
            }
            let come_in = format!("/xsxkkc/comeIn{}", xk_type.camel());
            let _ = c.get_text_with_referer(&come_in, Some("/xsxk/xklc_list"))?;
            let list_path = format!("/xsxkkc/xsxk{}", xk_type.camel());
            let resp = c.post_form(
                &list_path,
                &[
                    ("kcxx", query),
                    ("skls", ""),
                    ("skxq", ""),
                    ("skjc", ""),
                    ("sfym", "false"),
                    ("sfct", "false"),
                    ("sEcho", "1"),
                    ("iDisplayStart", "0"),
                    ("iDisplayLength", "50"),
                ],
                Some(&come_in),
            )?;
            println!("{resp}");
        }
        Cmd::Xkgrab {
            xk_type,
            kcid,
            jid,
            threads,
            interval_ms,
            max_attempts,
        } => {
            let oper_path = format!("/xsxkkc/{}Oper", xk_type.key());
            let referer = format!("/xsxkkc/comeIn{}", xk_type.camel());
            let done = Arc::new(AtomicBool::new(false));
            let n_threads = (*threads).clamp(1, 16);
            println!(
                "🚀 启动 {n_threads} 线程并发抢课：{oper_path} (kcid={kcid}, jid={jid}, 间隔 {interval_ms}ms)"
            );
            let mut handles = Vec::new();
            for tid in 0..n_threads {
                let done_c = done.clone();
                let oper_c = oper_path.clone();
                let ref_c = referer.clone();
                let kcid_c = kcid.clone();
                let jid_c = jid.clone();
                let max_a = *max_attempts;
                let intv = *interval_ms;
                handles.push(std::thread::spawn(move || {
                    let Ok(wc) = JwClient::new(true) else {
                        return;
                    };
                    for attempt in 1..=max_a {
                        if done_c.load(Ordering::Relaxed) {
                            break;
                        }
                        let url = format!("{oper_c}?kcid={kcid_c}&cfbs=null&jx0404id={jid_c}&xkzy=&trjf=");
                        if let Ok(resp) = wc.get_text_with_referer(&url, Some(&ref_c)) {
                            let ok = resp.contains("\"success\":true") || resp.contains("选课成功");
                            println!("[T{tid} #{attempt}] {}", resp.chars().take(120).collect::<String>());
                            if ok {
                                done_c.store(true, Ordering::Relaxed);
                                println!("🎉 抢课成功！");
                                break;
                            }
                        }
                        std::thread::sleep(Duration::from_millis(intv));
                    }
                }));
            }
            for h in handles {
                let _ = h.join();
            }
        }
        Cmd::Notice => print_table(&parse_generic_tables(&c.get_text("/ggly/ysgg_query")?)),
        Cmd::Society => print_table(&parse_generic_tables(&c.get_text("/xsdjks/xsdjks_list")?)),
        Cmd::Textbook => print_table(&parse_generic_tables(&c.get_text("/xsjc/xsjc")?)),
        Cmd::Labtable => print_table(&parse_generic_tables(&c.get_text("/syjx/toXskb.do")?)),
        Cmd::Login | Cmd::Alive | Cmd::Keepalive | Cmd::Schedule => unreachable!(),
    }

    Ok(())
}

use chrono::{Duration, NaiveDate};
use regex::Regex;
use serde::Serialize;
use std::collections::{BTreeMap, BTreeSet, HashMap, HashSet};

pub const DAYS: [&str; 7] = ["周一", "周二", "周三", "周四", "周五", "周六", "周日"];
pub const PERIOD_LABELS: [&str; 5] = ["1-2", "3-4", "5-6", "7-8", "9-10"];

/// Exact YCUST staggered bell schedule (no winter/summer switch).
/// Period 3-4: A1-A6 -> 10:00-11:40; A7-A9 / G1-G2 -> 10:10-11:50.
pub fn period_time(period_idx: usize, room: &str) -> (&'static str, &'static str) {
    match period_idx {
        0 => ("08:00", "09:40"),
        1 => {
            let r = room.trim().to_ascii_uppercase();
            if r.starts_with("A7")
                || r.starts_with("A8")
                || r.starts_with("A9")
                || r.starts_with("G1")
                || r.starts_with("G2")
            {
                ("10:10", "11:50")
            } else {
                ("10:00", "11:40")
            }
        }
        2 => ("14:00", "15:35"),
        3 => ("15:55", "17:30"),
        _ => ("19:00", "20:35"),
    }
}

pub fn clean_cell(html: &str) -> String {
    let re_br = Regex::new(r"(?i)<br\s*/?>").unwrap();
    let re_tag = Regex::new(r"<[^>]+>").unwrap();
    let re_ws = Regex::new(r"[ \t\r\n]+").unwrap();
    let s = re_br.replace_all(html, " ");
    let s = re_tag.replace_all(&s, " ");
    let s = s
        .replace("&nbsp;", " ")
        .replace("&amp;", "&")
        .replace("&lt;", "<")
        .replace("&gt;", ">")
        .replace("&quot;", "\"");
    re_ws.replace_all(&s, " ").trim().to_string()
}

pub fn strip_to_cells(html: &str) -> Vec<String> {
    let re_script = Regex::new(r"(?is)<script[\s\S]*?</script>").unwrap();
    let re_style = Regex::new(r"(?is)<style[\s\S]*?</style>").unwrap();
    let re_tag = Regex::new(r"<[^>]+>").unwrap();
    let re_ws = Regex::new(r"\s+").unwrap();

    let s = re_script.replace_all(html, "");
    let s = re_style.replace_all(&s, "");
    let s = re_tag.replace_all(&s, "\x01");
    let s = s
        .replace("&nbsp;", " ")
        .replace("&amp;", "&")
        .replace("&lt;", "<")
        .replace("&gt;", ">")
        .replace("&quot;", "\"");

    s.split('\x01')
        .map(|c| re_ws.replace_all(c, " ").trim().to_string())
        .filter(|c| !c.is_empty())
        .collect()
}

#[derive(Debug, Clone, Serialize)]
pub struct GradeRecord {
    pub term: String,
    pub code: String,
    pub name: String,
    pub score: String,
    pub numeric_score: f64,
    pub credit: f64,
    pub gpa: f64,
    pub attr: String,
    pub nature: String,
}

pub fn parse_numeric_score(s: &str) -> f64 {
    let t = s.trim();
    if let Ok(v) = t.parse::<f64>() {
        return v;
    }
    match t {
        "优秀" => 95.0,
        "良好" => 85.0,
        "中等" => 75.0,
        "及格" => 65.0,
        "不及格" => 0.0,
        _ => 0.0,
    }
}

pub fn parse_grades(html: &str) -> Vec<GradeRecord> {
    let re_tr = Regex::new(r"(?is)<tr[^>]*>([\s\S]*?)</tr>").unwrap();
    let re_td = Regex::new(r"(?is)<td[^>]*>([\s\S]*?)</td>").unwrap();
    let mut out = Vec::new();
    for tr in re_tr.captures_iter(html) {
        let cells: Vec<String> = re_td
            .captures_iter(&tr[1])
            .map(|c| clean_cell(&c[1]))
            .collect();
        if cells.len() < 10 {
            continue;
        }
        if !cells[0].chars().all(|c| c.is_ascii_digit()) || cells[0].is_empty() {
            continue;
        }
        let term = cells[1].clone();
        let code = cells[2].clone();
        let name = cells[3].clone();
        let score = cells[4].clone();
        let credit = cells.get(6).and_then(|s| s.parse::<f64>().ok()).unwrap_or(0.0);
        let gpa = cells.get(8).and_then(|s| s.parse::<f64>().ok()).unwrap_or(0.0);
        let attr = cells.get(10).cloned().unwrap_or_default();
        let nature = cells.get(11).cloned().unwrap_or_default();
        out.push(GradeRecord {
            term,
            code,
            name,
            numeric_score: parse_numeric_score(&score),
            score,
            credit,
            gpa,
            attr,
            nature,
        });
    }
    out
}

pub fn dedup_grades(records: &[GradeRecord]) -> Vec<GradeRecord> {
    let mut best: BTreeMap<(String, String), GradeRecord> = BTreeMap::new();
    for r in records {
        let key = (r.term.clone(), r.code.clone());
        match best.get(&key) {
            Some(prev) if prev.gpa >= r.gpa && prev.numeric_score >= r.numeric_score => {}
            _ => {
                best.insert(key, r.clone());
            }
        }
    }
    best.into_values().collect()
}

#[derive(Debug, Clone, Serialize)]
pub struct CourseSlot {
    pub name: String,
    pub teacher: String,
    pub room: String,
    pub weeks_raw: String,
    pub weeks: Vec<u32>,
    pub day_index: usize,    // 0..6
    pub period_index: usize, // 0..4
    pub start_time: String,
    pub end_time: String,
}

pub fn parse_weeks_spec(raw: &str) -> Vec<u32> {
    let mut set = BTreeSet::new();
    let odd_only = raw.contains("单");
    let even_only = raw.contains("双");
    let re = Regex::new(r"(\d+)(?:\s*-\s*(\d+))?").unwrap();
    for cap in re.captures_iter(raw) {
        let a: u32 = cap[1].parse().unwrap_or(0);
        let b: u32 = cap.get(2).and_then(|m| m.as_str().parse().ok()).unwrap_or(a);
        if a == 0 || a > 30 || b > 30 || b < a {
            continue;
        }
        for w in a..=b {
            if odd_only && w % 2 == 0 {
                continue;
            }
            if even_only && w % 2 == 1 {
                continue;
            }
            set.insert(w);
        }
    }
    set.into_iter().collect()
}

pub fn parse_timetable(html: &str) -> Vec<CourseSlot> {
    let re_table = Regex::new(r#"(?is)<table[^>]+id=["']kbtable["'][^>]*>([\s\S]*?)</table>"#).unwrap();
    let table_html = re_table.captures(html).map(|c| c[1].to_string()).unwrap_or_else(|| html.to_string());

    let re_tr = Regex::new(r"(?is)<tr[^>]*>([\s\S]*?)</tr>").unwrap();
    let re_td = Regex::new(r"(?is)<td[^>]*>([\s\S]*?)</td>").unwrap();
    let re_kb = Regex::new(r#"(?is)<div[^>]+class=["']kbcontent["'][^>]*>([\s\S]*?)</div>"#).unwrap();
    let re_kb1 = Regex::new(r#"(?is)<div[^>]+class=["']kbcontent1["'][^>]*>([\s\S]*?)</div>"#).unwrap();
    let re_font = Regex::new(r#"(?is)<font[^>]+title=["']([^"']+)["'][^>]*>([\s\S]*?)</font>"#).unwrap();

    let mut out = Vec::new();
    let mut period_idx = 0usize;

    for tr in re_tr.captures_iter(&table_html) {
        let row = &tr[1];
        if !row.contains("<td") && !row.contains("<TD") {
            continue;
        }
        let tds: Vec<&str> = re_td.captures_iter(row).map(|c| c.get(1).unwrap().as_str()).collect();
        if tds.len() < 7 {
            continue;
        }
        if period_idx >= 5 {
            break;
        }
        for (day_idx, td) in tds.iter().take(7).enumerate() {
            let block_html = re_kb
                .captures(td)
                .or_else(|| re_kb1.captures(td))
                .map(|c| c[1].to_string())
                .unwrap_or_default();
            if block_html.trim().is_empty() {
                continue;
            }
            for seg in block_html.split("------") {
                let seg_clean = clean_cell(seg);
                if seg_clean.is_empty() {
                    continue;
                }
                let mut teacher = String::new();
                let mut room = String::new();
                let mut weeks_raw = String::new();
                for fc in re_font.captures_iter(seg) {
                    let title = fc[1].trim();
                    let val = clean_cell(&fc[2]);
                    if title.contains("老师") || title.contains("教师") {
                        teacher = val;
                    } else if title.contains("教室") {
                        room = val;
                    } else if title.contains("周次") {
                        weeks_raw = val;
                    }
                }
                // Course name is the text before the first <br> or <font>
                let first_line = seg
                    .split("<br")
                    .next()
                    .unwrap_or(seg)
                    .split("<font")
                    .next()
                    .unwrap_or(seg);
                let name = clean_cell(first_line);
                if name.is_empty() {
                    continue;
                }
                let weeks = parse_weeks_spec(&weeks_raw);
                let (st, et) = period_time(period_idx, &room);
                out.push(CourseSlot {
                    name,
                    teacher,
                    room,
                    weeks_raw,
                    weeks,
                    day_index: day_idx,
                    period_index: period_idx,
                    start_time: st.to_string(),
                    end_time: et.to_string(),
                });
            }
        }
        period_idx += 1;
    }
    out
}

pub fn parse_calendar_start(html: &str) -> (String, Option<NaiveDate>) {
    let re_term = Regex::new(r"(?is)<option[^>]+selected[^>]*>\s*([0-9]{4}-[0-9]{4}-[12])\s*</option>").unwrap();
    let term = re_term
        .captures(html)
        .map(|c| c[1].to_string())
        .unwrap_or_else(|| "2026-2027-1".to_string());

    let re_date = Regex::new(r"(\d{4})[-/年](\d{1,2})[-/月](\d{1,2})").unwrap();
    let mut first_date = None;
    for cap in re_date.captures_iter(html) {
        let y: i32 = cap[1].parse().unwrap_or(0);
        let m: u32 = cap[2].parse().unwrap_or(0);
        let d: u32 = cap[3].parse().unwrap_or(0);
        if (2020..=2035).contains(&y) {
            if let Some(dt) = NaiveDate::from_ymd_opt(y, m, d) {
                first_date = Some(dt);
                break;
            }
        }
    }
    (term, first_date)
}

pub fn build_ics(slots: &[CourseSlot], week1_monday: NaiveDate, term: &str) -> String {
    let mut lines = vec![
        "BEGIN:VCALENDAR".to_string(),
        "VERSION:2.0".to_string(),
        "PRODID:-//YCUST JWXT//ycust-jw Rust CLI//ZH".to_string(),
        "CALSCALE:GREGORIAN".to_string(),
        format!("X-WR-CALNAME:银科课表 {term}"),
        "X-WR-TIMEZONE:Asia/Shanghai".to_string(),
    ];
    for (idx, s) in slots.iter().enumerate() {
        let weeks = if s.weeks.is_empty() {
            (1..=18).collect::<Vec<u32>>()
        } else {
            s.weeks.clone()
        };
        let st = s.start_time.replace(':', "");
        let et = s.end_time.replace(':', "");
        for w in weeks {
            let offset_days = ((w as i64) - 1) * 7 + (s.day_index as i64);
            let date = week1_monday + Duration::days(offset_days);
            let dstr = date.format("%Y%m%d");
            lines.push("BEGIN:VEVENT".to_string());
            lines.push(format!("UID:ycust-{term}-{idx}-w{w}@ycust-jw"));
            lines.push(format!("DTSTART;TZID=Asia/Shanghai:{dstr}T{st}00"));
            lines.push(format!("DTEND;TZID=Asia/Shanghai:{dstr}T{et}00"));
            lines.push(format!("SUMMARY:{}", s.name));
            if !s.room.is_empty() {
                lines.push(format!("LOCATION:{}", s.room));
            }
            lines.push(format!(
                "DESCRIPTION:教师: {} | 第{}周 {} 第{}节",
                s.teacher, w, DAYS[s.day_index], PERIOD_LABELS[s.period_index]
            ));
            lines.push("END:VEVENT".to_string());
        }
    }
    lines.push("END:VCALENDAR".to_string());
    lines.join("\r\n") + "\r\n"
}

pub fn parse_empty_rooms(html: &str, day_idx: usize, period_mode: &str, building: &str) -> Vec<String> {
    let re_tr = Regex::new(r"(?is)<tr[^>]*>([\s\S]*?)</tr>").unwrap();
    let re_td = Regex::new(r"(?is)<t[dh][^>]*>([\s\S]*?)</t[dh]>").unwrap();
    let b_up = building.trim().to_ascii_uppercase();
    let mut rooms = Vec::new();

    for tr in re_tr.captures_iter(html) {
        let tds: Vec<String> = re_td.captures_iter(&tr[1]).map(|c| clean_cell(&c[1])).collect();
        if tds.len() < 36 {
            continue;
        }
        let room = tds[0].trim();
        if room.is_empty() || room.contains("教室") || room.contains("节次") {
            continue;
        }
        if !b_up.is_empty() && !room.to_ascii_uppercase().starts_with(&b_up) {
            continue;
        }
        let check_periods: Vec<usize> = match period_mode {
            "all" => vec![0, 1, 2, 3, 4],
            "am" => vec![0, 1],
            "pm" => vec![2, 3],
            "1" | "0102" => vec![0],
            "2" | "0304" => vec![1],
            "3" | "0506" => vec![2],
            "4" | "0708" => vec![3],
            "5" | "0910" => vec![4],
            _ => vec![0],
        };
        let is_free = check_periods.iter().all(|&p| {
            let col = 1 + day_idx * 5 + p;
            tds.get(col).map(|v| v.is_empty()).unwrap_or(false)
        });
        if is_free {
            rooms.push(room.to_string());
        }
    }
    rooms
}

#[derive(Debug, Clone, Serialize)]
pub struct MatrixItem {
    pub title: String,
    pub day_index: usize,
    pub period_index: usize,
    pub content: String,
}

pub fn parse_matrix_schedule(html: &str, query: &str) -> Vec<MatrixItem> {
    let re_tr = Regex::new(r"(?is)<tr[^>]*>([\s\S]*?)</tr>").unwrap();
    let re_td = Regex::new(r"(?is)<t[dh][^>]*>([\s\S]*?)</t[dh]>").unwrap();
    let q_low = query.trim().to_lowercase();
    let mut out = Vec::new();

    for tr in re_tr.captures_iter(html) {
        let tds: Vec<String> = re_td.captures_iter(&tr[1]).map(|c| clean_cell(&c[1])).collect();
        if tds.len() < 36 {
            continue;
        }
        let title = &tds[0];
        if title.is_empty()
            || title.contains("教师")
            || title.contains("班级")
            || title.contains("课程\\节次")
            || title.contains("课程/节次")
        {
            continue;
        }
        if !q_low.is_empty() && !title.to_lowercase().contains(&q_low) {
            continue;
        }
        for d in 0..7 {
            for p in 0..5 {
                let c = &tds[1 + d * 5 + p];
                if !c.is_empty() {
                    out.push(MatrixItem {
                        title: title.clone(),
                        day_index: d,
                        period_index: p,
                        content: c.clone(),
                    });
                }
            }
        }
        if out.len() >= 100 {
            break;
        }
    }
    out
}

#[derive(Debug, Clone, Serialize)]
pub struct PlanItem {
    pub code: String,
    pub name: String,
    pub module: String,
    pub credit: f64,
}

pub fn parse_training_plan(html: &str) -> Vec<PlanItem> {
    let cells = strip_to_cells(html);
    let re_code = Regex::new(r"^\d{9}$").unwrap();
    let mut out = Vec::new();
    let mut i = 0;
    while i < cells.len() {
        if re_code.is_match(&cells[i]) {
            let code = cells[i].clone();
            let name = cells.get(i + 1).cloned().unwrap_or_default();
            let module = cells.get(i + 2).cloned().unwrap_or_else(|| "其他".to_string());
            let credit = cells.get(i + 3).and_then(|s| s.parse::<f64>().ok()).unwrap_or(0.0);
            if !name.is_empty() {
                out.push(PlanItem {
                    code,
                    name,
                    module,
                    credit,
                });
            }
            i += 4;
        } else {
            i += 1;
        }
    }
    out
}

pub fn parse_student_info(html: &str, raw: bool) -> Vec<(String, String)> {
    let text = clean_cell(html);
    let keys = [
        "院系", "专业", "学制", "班级", "学号", "姓名", "性别", "出生日期", "政治面貌", "民族", "学习层次", "身份证号",
    ];
    let mut out = Vec::new();
    for k in keys {
        let pat = format!(r"{k}[：:]\s*([^\s]+)");
        if let Ok(re) = Regex::new(&pat) {
            if let Some(cap) = re.captures(&text) {
                let mut val = cap[1].trim().to_string();
                if !raw && (k == "身份证号" || k == "出生日期") && val.len() >= 6 {
                    let chars: Vec<char> = val.chars().collect();
                    if chars.len() > 6 {
                        let head: String = chars[..3].iter().collect();
                        let tail: String = chars[chars.len() - 2..].iter().collect();
                        val = format!("{head}****{tail}");
                    }
                }
                out.push((k.to_string(), val));
            }
        }
    }
    out
}

pub fn parse_generic_tables(html: &str) -> Vec<Vec<String>> {
    let re_tr = Regex::new(r"(?is)<tr[^>]*>([\s\S]*?)</tr>").unwrap();
    let re_td = Regex::new(r"(?is)<t[dh][^>]*>([\s\S]*?)</t[dh]>").unwrap();
    let mut rows = Vec::new();
    for tr in re_tr.captures_iter(html) {
        let cells: Vec<String> = re_td.captures_iter(&tr[1]).map(|c| clean_cell(&c[1])).collect();
        if cells.len() >= 2 && cells.iter().any(|c| !c.is_empty()) {
            rows.push(cells);
        }
    }
    rows
}

#[derive(Debug, Clone)]
pub struct EvalForm {
    pub save_action: String,
    pub hidden: Vec<(String, String)>,
    pub radios: BTreeMap<String, Vec<String>>,
    pub textareas: Vec<String>,
}

pub fn parse_eval_form(html: &str) -> EvalForm {
    let re_action = Regex::new(r#"(?is)<form[^>]+action=["']([^"']+)["']"#).unwrap();
    let save_action = re_action
        .captures(html)
        .map(|c| c[1].replace("/yckjxy_jsxsd", ""))
        .unwrap_or_else(|| "/xspj/xspj_save.do".to_string());

    let re_input = Regex::new(r#"(?is)<input\b([^>]+)>"#).unwrap();
    let re_attr = Regex::new(r#"(?i)(type|name|value)\s*=\s*["']([^"']*)["']"#).unwrap();
    let mut hidden = Vec::new();
    let mut radios: BTreeMap<String, Vec<String>> = BTreeMap::new();

    for cap in re_input.captures_iter(html) {
        let attrs_str = &cap[1];
        let mut map = HashMap::new();
        for a in re_attr.captures_iter(attrs_str) {
            map.insert(a[1].to_ascii_lowercase(), a[2].to_string());
        }
        let typ = map.get("type").map(|s| s.to_ascii_lowercase()).unwrap_or_default();
        let name = map.get("name").cloned().unwrap_or_default();
        let val = map.get("value").cloned().unwrap_or_default();
        if name.is_empty() {
            continue;
        }
        if typ == "hidden" {
            hidden.push((name, val));
        } else if typ == "radio" {
            radios.entry(name).or_default().push(val);
        }
    }

    let re_ta = Regex::new(r#"(?is)<textarea[^>]+name=["']([^"']+)["']"#).unwrap();
    let mut textareas = Vec::new();
    let mut seen = HashSet::new();
    for cap in re_ta.captures_iter(html) {
        let n = cap[1].to_string();
        if seen.insert(n.clone()) {
            textareas.push(n);
        }
    }

    EvalForm {
        save_action,
        hidden,
        radios,
        textareas,
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn test_bell_schedule_stagger() {
        assert_eq!(period_time(0, "A2-301"), ("08:00", "09:40"));
        assert_eq!(period_time(1, "A2-301"), ("10:00", "11:40"));
        assert_eq!(period_time(1, "A8-505"), ("10:10", "11:50"));
        assert_eq!(period_time(1, "G1-201"), ("10:10", "11:50"));
        assert_eq!(period_time(2, "A8-505"), ("14:00", "15:35"));
        assert_eq!(period_time(3, "A8-505"), ("15:55", "17:30"));
        assert_eq!(period_time(4, "A8-505"), ("19:00", "20:35"));
    }

    #[test]
    fn test_weeks_spec() {
        assert_eq!(parse_weeks_spec("1-4,6(周)"), vec![1, 2, 3, 4, 6]);
        assert_eq!(parse_weeks_spec("1-5(单周)"), vec![1, 3, 5]);
        assert_eq!(parse_weeks_spec("2-6(双周)"), vec![2, 4, 6]);
    }
}

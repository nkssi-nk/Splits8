import Foundation

// MARK: - 체급 (reference_data.js)

struct Division: Codable, Hashable {
    let key: String
    let name: String
    let push: Int, pull: Int, fc: Int, sb: Int, wb: Int, wbReps: Int
    let wbNote: String

    static let all: [Division] = [
        Division(key: "openM", name: "Open Men", push: 152, pull: 103, fc: 24, sb: 20, wb: 6, wbReps: 100, wbNote: ""),
        Division(key: "openW", name: "Open Women", push: 102, pull: 78, fc: 16, sb: 10, wb: 4, wbReps: 100, wbNote: ""),
        Division(key: "proM", name: "Pro Men", push: 202, pull: 153, fc: 32, sb: 30, wb: 9, wbReps: 100, wbNote: ""),
        Division(key: "proW", name: "Pro Women", push: 152, pull: 103, fc: 24, sb: 20, wb: 6, wbReps: 100, wbNote: ""),
        Division(key: "dblM", name: "Doubles Men", push: 152, pull: 103, fc: 24, sb: 20, wb: 6, wbReps: 100, wbNote: " · shared"),
        Division(key: "dblMP", name: "Doubles Men Pro", push: 202, pull: 153, fc: 32, sb: 30, wb: 9, wbReps: 100, wbNote: " · shared"),
        Division(key: "dblW", name: "Doubles Women", push: 102, pull: 78, fc: 16, sb: 10, wb: 4, wbReps: 100, wbNote: " · shared"),
        Division(key: "dblWP", name: "Doubles Women Pro", push: 152, pull: 103, fc: 24, sb: 20, wb: 6, wbReps: 100, wbNote: " · shared"),
        Division(key: "dblX", name: "Doubles Mixed", push: 152, pull: 103, fc: 24, sb: 20, wb: 6, wbReps: 100, wbNote: " · shared"),
    ]
    /// 키("openM") 또는 이름("Open Men") 둘 다 받음 — 기록에는 이름이 저장돼 있음
    static func of(_ key: String) -> Division {
        all.first { $0.key == key } ?? all.first { $0.name.caseInsensitiveCompare(key) == .orderedSame } ?? all[0]
    }

    /// Push 152 · Pull 103 · FC 2×24 · SB 20 · WB 6KG
    var spec: String { "Push \(push) · Pull \(pull) · FC 2×\(fc) · SB \(sb) · WB \(wb)KG" }
}

// MARK: - 스테이션

struct Station {
    let key: String
    let name: String
    let target: Int          // 기본 목표(초) — 워치 ST
    func detail(_ d: Division) -> String {
        switch key {
        case "skiErg": return "1K"
        case "sledPush": return "50M · \(d.push)KG"
        case "sledPull": return "50M · \(d.pull)KG"
        case "burpeeBroadJump": return "80M"
        case "row": return "1K"
        case "farmersCarry": return "200M · 2×\(d.fc)KG"
        case "sandbagLunges": return "100M · \(d.sb)KG"
        case "wallBalls": return "\(d.wbReps) REPS · \(d.wb)KG\(d.wbNote)"
        default: return ""
        }
    }
    static let all: [Station] = [
        Station(key: "skiErg", name: "SkiErg", target: 255),
        Station(key: "sledPush", name: "Sled Push", target: 190),
        Station(key: "sledPull", name: "Sled Pull", target: 270),
        Station(key: "burpeeBroadJump", name: "BBJ", target: 250),
        Station(key: "row", name: "Row", target: 265),
        Station(key: "farmersCarry", name: "Farmers Carry", target: 110),
        Station(key: "sandbagLunges", name: "Lunges", target: 270),
        Station(key: "wallBalls", name: "Wall Balls", target: 330),
    ]
    static func of(_ key: String) -> Station? { all.first { $0.key == key } }
}

/// 기본 구간 목표 (Split goals 초기값) — Run 270, 스테이션 tgtS0
enum Defaults {
    static let stationGoals = [240, 200, 270, 250, 265, 115, 270, 330]
    static var goals: [Int] { (0..<8).flatMap { [270, stationGoals[$0]] } }
    static let goalTime = 4320          // 1:12:00
    static let runs = ["200M", "400M", "800M", "1KM"]
    static let roxTarget = 30
}

// MARK: - 목표 시간 → 구간별 목표 나누기

/// 총 목표 시간을 러닝 8개 · 종목 8개(16칸)로 나눔. Roxzone(8 × 30초)은 빼고 나눔.
/// 균형형 = 같은 완주 시간대 실제 대회 중간값(HyroxBench) 비율, 러너형 = 거기서 러닝을 더 빠르게, 근력형 = 종목을 더 빠르게
enum GoalSplit {
    /// keep = 지금 내 구간 비율 그대로 / balanced / runner / strong / best = 내 최고 풀 시뮬레이션 비율
    static let styles: [String] = ["keep", "balanced", "runner", "strong", "best"]

    static func name(_ k: String) -> String {
        ["keep": "Current", "balanced": "Balanced", "runner": "Runner", "strong": "Strong", "best": "My best"][k] ?? "Balanced"
    }
    static func note(_ k: String) -> String {
        ["keep": "Keeps the ratio of your current split goals.",
         "balanced": "Real race medians at your goal time.",
         "runner": "Faster runs, a little more time on stations.",
         "strong": "Faster stations, a little more time on runs.",
         "best": "Follows the ratio of your best Full Simulation."][k] ?? ""
    }

    /// 16칸 비율 (합은 아무 값이나 됨 — 나눌 때 맞춤).
    /// balanced · runner · strong 은 같은 완주 시간대 실제 중간값(HyroxBench)에서 출발
    static func weights(_ style: String, current: [Int], best: [Int]?,
                        total: Int = Defaults.goalTime, division: String = "openM", rox: Int = Defaults.roxTarget) -> [Double] {
        let base: [Double] = HyroxBench.splits16(goal: total, division: division, rox: rox).map(Double.init)
        // 러닝 칸만 4% 빠르게 (합을 다시 맞추면 스테이션이 그만큼 비례로 느긋해짐) — 근력형은 반대
        func tilt(run: Double, st: Double) -> [Double] {
            base.enumerated().map { $0.offset % 2 == 0 ? $0.element * run : $0.element * st }
        }
        switch style {
        case "runner": return tilt(run: 0.96, st: 1)
        case "strong": return tilt(run: 1, st: 0.96)
        case "best":
            if let b = best, b.count == 16, b.reduce(0, +) > 0 { return b.map(Double.init) }
            return base
        case "keep":
            if current.count == 16, current.reduce(0, +) > 0 { return current.map(Double.init) }
            return base
        default: return base
        }
    }

    /// 16칸 목표(초). 5초 단위, 칸마다 최소 30초, 합계 = (총 목표 − Roxzone) 을 5초 단위로 맞춘 값
    static func split(total: Int, style: String, current: [Int], best: [Int]?, division: String = "openM", rox: Int = Defaults.roxTarget) -> [Int] {
        let w: [Double] = weights(style, current: current, best: best, total: total, division: division, rox: rox)
        let raw: Int = max(16 * 30, total - 8 * rox)
        return fit(w, target: Int((Double(raw) / 5).rounded()) * 5)
    }

    // MARK: 1.2.3 · 러닝 평균 페이스 먼저 → 남은 시간을 스테이션 · Roxzone 에 나눔

    /// 스테이션 한 칸 · Roxzone 한 번 최소(초)
    static let minStation: Int = 30
    static let minRox: Int = 20
    /// 러닝 페이스 고르는 범위(초/km)
    static let paceRange: ClosedRange<Int> = 150...720

    /// 나눈 결과: 16칸 목표 · Roxzone 1번 목표
    struct PaceSplit: Equatable {
        var goals: [Int]
        var rox: Int
        var runSum: Int { stride(from: 0, to: goals.count, by: 2).map { goals[$0] }.reduce(0, +) }
        var stSum: Int { stride(from: 1, to: goals.count, by: 2).map { goals[$0] }.reduce(0, +) }
        var roxSum: Int { rox * 8 }
    }

    /// 지금 방식(style)으로 나눴을 때 러닝 1 km 평균(초, 5초 단위) — 페이스 기본값
    static func defaultPace(total: Int, style: String, current: [Int], best: [Int]?, division: String, rox: Int) -> Int {
        let g: [Int] = split(total: total, style: style, current: current, best: best, division: division, rox: rox)
        return roundPace(runAvg(g) ?? 270)
    }

    /// 저장된 16칸의 러닝 평균(초). 없으면 nil
    static func runAvg(_ goals: [Int]) -> Int? {
        guard goals.count == 16 else { return nil }
        let runs: [Int] = stride(from: 0, to: 16, by: 2).map { goals[$0] }
        guard runs.allSatisfy({ $0 > 0 }) else { return nil }
        return Int((Double(runs.reduce(0, +)) / 8).rounded())
    }

    static func roundPace(_ p: Int) -> Int {
        min(paceRange.upperBound, max(paceRange.lowerBound, Int((Double(p) / 5).rounded()) * 5))
    }

    /// 러닝 8칸 = 페이스 × 1 km. 남은 시간(총 목표 − 러닝 합)을 스테이션 8칸 + Roxzone 에 지금 방식의 비율 그대로 나눔.
    /// 남은 시간이 최소(스테이션 8 × 30초 + Roxzone 8 × 20초)보다 적으면 nil (= 러닝만으로 목표를 넘음)
    static func byPace(total: Int, pace: Int, style: String, current: [Int], best: [Int]?, division: String, rox: Int) -> PaceSplit? {
        let remain: Int = total - pace * 8
        guard remain >= 8 * (minStation + minRox) else { return nil }
        let w: [Double] = weights(style, current: current, best: best, total: total, division: division, rox: rox)
        guard w.count == 16 else { return nil }
        let stW: [Double] = stride(from: 1, to: 16, by: 2).map { max(0.0001, w[$0]) }
        // 지금 방식의 스테이션 : Roxzone 비율 (Roxzone = 그 시간대 1번 목표 × 8)
        let base: [Int] = split(total: total, style: style, current: current, best: best, division: division, rox: rox)
        let baseSt: Double = Double(stride(from: 1, to: 16, by: 2).map { base[$0] }.reduce(0, +))
        let baseRox: Double = Double(8 * rox)
        let roxShare: Double = Double(remain) * baseRox / max(1, baseSt + baseRox)
        var roxEach: Int = Int((roxShare / 8 / 5).rounded()) * 5
        roxEach = min(120, max(minRox, roxEach))
        var stTotal: Int = Int((Double(remain - 8 * roxEach) / 5).rounded()) * 5
        if stTotal < 8 * minStation {
            roxEach = max(minRox, (remain - 8 * minStation) / 8 / 5 * 5)
            stTotal = Int((Double(remain - 8 * roxEach) / 5).rounded()) * 5
        }
        guard stTotal >= 8 * minStation else { return nil }
        let st: [Int] = fit(stW, target: stTotal)
        var goals: [Int] = []
        for i in 0..<8 { goals.append(pace); goals.append(st[i]) }
        return PaceSplit(goals: goals, rox: roxEach)
    }

    /// 비율 w 대로 target 을 5초 단위 칸으로 나눔 (칸마다 최소 30초, 합계 = target)
    static func fit(_ w: [Double], target: Int) -> [Int] {
        let sumW: Double = max(0.0001, w.reduce(0, +))
        let exact: [Double] = w.map { $0 / sumW * Double(target) }
        var out: [Int] = exact.map { max(30, Int(($0 / 5).rounded()) * 5) }
        // 반올림으로 생긴 차이를 5초씩 나눠서 합계를 맞춤 (반올림에서 손해·이득을 가장 많이 본 칸부터)
        var diff: Int = target - out.reduce(0, +)
        var guardCount = 0
        while diff != 0 && guardCount < 200 {
            guardCount += 1
            let step: Int = diff > 0 ? 5 : -5
            var pick: Int = -1
            var bestErr: Double = -Double.greatestFiniteMagnitude
            for i in 0..<out.count {
                if step < 0 && out[i] - 5 < 30 { continue }
                let err: Double = (exact[i] - Double(out[i])) * (step > 0 ? 1 : -1)
                if err > bestErr { bestErr = err; pick = i }
            }
            if pick < 0 { break }
            out[pick] += step
            diff -= step
        }
        return out
    }
}

// MARK: - 모드

/// 순서 = 화면에 나오는 순서 (워치 홈 카드 · 달력 점): Training → PFT → Full Simulation → Race
enum Mode: String, Codable, CaseIterable, Identifiable {
    case training, pft, sim, race
    var id: String { rawValue }
    var name: String {
        switch self {
        case .training: return "Training"
        case .pft: return "PFT"
        case .sim: return "Full Simulation"
        case .race: return "Race"
        }
    }
    var icon: String {
        switch self {
        case .training: return "modeTraining"
        case .pft: return "modePFT"
        case .sim: return "modeSim"
        case .race: return "modeRace"
        }
    }
}

// MARK: - PFT (Physical Fitness Test)

/// 등급: Gold 22:00 미만 · Silver 22:00–26:00 · Bronze 26:00 초과–30:00 · Iron 30:00 초과–35:00 · Unranked 35:00 초과 (남녀 같음).
/// Gold · Silver · Bronze 는 공식 기준 그대로, Iron · Unranked 는 SPLITS8 이 덧붙인 단계 (빌드 26).
enum PFTGrade: String, Codable, CaseIterable {
    case gold, silver, bronze, iron, unranked

    var label: String { rawValue.uppercased() }
    /// Gold / Silver / Bronze (문장 안에서)
    var word: String { rawValue.capitalized }

    /// 뱃지 바탕 그라데이션 (왼쪽 위 → 오른쪽 아래)
    var hex1: UInt32 {
        switch self { case .gold: return 0xFFE08A; case .silver: return 0xEEF1F4; case .bronze: return 0xE8A66E
        case .iron: return 0xA9B6C6; case .unranked: return 0x6E6E6A }
    }
    var hex2: UInt32 {
        switch self { case .gold: return 0xC9981E; case .silver: return 0x9098A1; case .bronze: return 0x9A5A28
        case .iron: return 0x4A5868; case .unranked: return 0x3A3A37 }
    }
    /// 뱃지 글자색
    var inkHex: UInt32 {
        switch self { case .gold: return 0x201600; case .silver: return 0x15181C; case .bronze: return 0x1D0F04
        case .iron: return 0x0E1318; case .unranked: return 0xB8B8B2 }
    }
    /// 높을수록 좋은 등급 (Gold 4 … Unranked 0)
    var rank: Int {
        switch self { case .gold: return 4; case .silver: return 3; case .bronze: return 2; case .iron: return 1; case .unranked: return 0 }
    }
    /// 한 단계 위 등급 (Gold 는 nil)
    var next: PFTGrade? {
        switch self { case .gold: return nil; case .silver: return .gold; case .bronze: return .silver; case .iron: return .bronze; case .unranked: return .iron }
    }
}

enum PFT {
    static let title = "PFT"
    /// 이 시간 미만이면 Gold
    static let goldLimit: Int = 22 * 60
    /// 이 시간 이하이면 Silver, 넘으면 Bronze
    static let silverLimit: Int = 26 * 60
    /// 이 시간 이하이면 Bronze, 넘으면 Iron
    static let bronzeLimit: Int = 30 * 60
    /// 이 시간 이하이면 Iron, 넘으면 Unranked
    static let ironLimit: Int = 35 * 60

    static func grade(_ total: Int) -> PFTGrade {
        if total < goldLimit { return .gold }
        if total <= silverLimit { return .silver }
        if total <= bronzeLimit { return .bronze }
        if total <= ironLimit { return .iron }
        return .unranked
    }

    /// 그 등급 안에 들려면 이 시간 이하여야 함 (Gold 는 goldLimit - 1)
    static func limit(_ g: PFTGrade) -> Int {
        switch g {
        case .gold: return goldLimit - 1
        case .silver: return silverLimit
        case .bronze: return bronzeLimit
        case .iron: return ironLimit
        case .unranked: return .max
        }
    }

    /// 여자 체급은 월볼 4 kg, 그 외 6 kg
    static func wallBallKg(_ d: Division) -> Int {
        ["openW", "proW", "dblW", "dblWP"].contains(d.key) ? 4 : 6
    }

    /// 종목 6개 (순서 고정). name = 기록에 남는 짧은 이름, long = 설명 화면용, amount = 설명 화면 오른쪽 값
    struct Item {
        let icon: String
        let name: String
        let long: String
        let kind: SegKind
        let target: Int         // 기본 목표(초). 합계 22:00
    }
    static let items: [Item] = [
        Item(icon: "run", name: "Run", long: "Run", kind: .run, target: 285),
        Item(icon: "burpeeBroadJump", name: "BBJ", long: "Burpee Broad Jumps", kind: .st, target: 225),
        Item(icon: "sandbagLunges", name: "Lunges", long: "Lunges", kind: .st, target: 195),
        Item(icon: "row", name: "Row", long: "Row", kind: .st, target: 240),
        Item(icon: "pushUp", name: "Push-Ups", long: "Push-Ups", kind: .st, target: 75),
        Item(icon: "wallBalls", name: "Wall Balls", long: "Wall Balls", kind: .st, target: 300),
    ]

    /// 운동 중·기록에 쓰는 세부 (러닝은 거리 계산 때문에 "1KM" 그대로)
    static func detail(_ i: Int, _ d: Division) -> String {
        switch i {
        case 0: return "1KM"
        case 1: return "50 REPS"
        case 2: return "100 REPS"
        case 3: return "1K"
        case 4: return "30 REPS"
        default: return "100 REPS · \(wallBallKg(d))KG"
        }
    }

    /// 설명 화면 오른쪽 값: 1000 M · 50 · 100 · 1000 M · 30 · 100 · 6 KG
    static func amount(_ i: Int, _ d: Division) -> String {
        switch i {
        case 0, 3: return "1000 M"
        case 1: return "50"
        case 2: return "100"
        case 4: return "30"
        default: return "100 · \(wallBallKg(d)) KG"
        }
    }

    /// 구간 순서. targets = 내 최고 기록의 구간 시간 6개 (없으면 기본 목표)
    static func seq(div: Division, targets: [Int]? = nil) -> [Seg] {
        var o: [Seg] = []
        for (i, it) in items.enumerated() {
            let t: Int = (targets?.count == items.count) ? targets![i] : it.target
            o.append(Seg(icon: it.icon, name: it.name, detail: detail(i, div), kind: it.kind, target: t))
        }
        return o
    }
}

enum SegKind: String, Codable { case run, st, rox }

/// 운동 중 구간 하나
struct Seg: Codable, Hashable {
    var icon: String
    var name: String
    var detail: String
    var kind: SegKind
    var target: Int
    // 18번 · 새 트레이닝 종류 (타바타 · EMOM · AMRAP · 인터벌 러닝 · 기능성 운동). 예전 구간엔 없음
    /// 이 초가 지나면 저절로 다음 구간 (타바타 운동/휴식 · EMOM 간격 · 시간 단계 · 세트 사이 휴식)
    var auto: Int? = nil
    /// 이 거리(m)를 뛰면 저절로 다음 구간 (인터벌 러닝 거리 단계 · GPS/워치 거리)
    var autoM: Int? = nil
    /// work · rest (타바타 · 기능성 휴식) / round (EMOM · AMRAP) / set (기능성) / fast · easy · walk · rest (인터벌 단계)
    var tag: String? = nil
    /// 인터벌 러닝 목표 페이스 (초/km)
    var tp: Int? = nil
    /// 몇 번째 (타바타·EMOM 라운드, 인터벌 반복, 기능성 세트). 워밍업·쿨다운은 nil
    var no: Int? = nil
    /// 기능성 운동: 목표 횟수 · 무게(kg)
    var reps: Int? = nil
    var kg: Double? = nil
}

/// 러닝 거리 (m)
func runMeters(_ detail: String) -> Double {
    let s = detail.uppercased()
    if s.hasSuffix("KM"), let v = Double(s.dropLast(2)) { return v * 1000 }
    if s.hasSuffix("M"), let v = Double(s.dropLast(1)) { return v }
    return 1000
}

/// 기본 목표 (워치 tgt): 러닝은 1KM당 270초
func defaultTarget(icon: String, detail: String) -> Int {
    if icon == "run" { return Int((runMeters(detail) / 1000 * 270).rounded()) }
    return Station.of(icon)?.target ?? 120
}

// MARK: - 트레이닝 프로그램

struct ProgItem: Codable, Hashable {
    var icon: String          // run 또는 스테이션 key
    var run: String?          // 러닝 거리 라벨 (200M/400M/800M/1KM)

    /// 1.2.1: 트레이닝에도 Roxzone 을 종목처럼 넣을 수 있음 (대표님 10-30)
    var isRox: Bool { icon == "roxzone" }
    /// 1.2.7: 휴식(Rest) — 정한 시간 없이 재기만 함. 사용자가 다음으로 넘길 때까지 (대표님 11-20)
    var isRest: Bool { icon == "rest" }
    func name() -> String { icon == "run" ? "Run" : isRox ? "Roxzone" : isRest ? "Rest" : (Station.of(icon)?.name ?? icon) }
    func detail(_ d: Division) -> String { icon == "run" ? (run ?? "1KM") : isRox ? "Transition" : isRest ? "" : (Station.of(icon)?.detail(d) ?? "") }
}

struct Program: Codable, Hashable, Identifiable {
    var id: String
    var name: String
    var sets: Int
    var seq: [ProgItem]
    var meta: String? = nil        // 기본 프로그램 설명 (예: 1 set · about 12 min)
    var quick: Bool = false        // 워치에서 만든 Quick training
    /// nil = 하이록스 트레이닝 / "hiit" = 고강도 인터벌 / "run" = 러닝 (예전 파일엔 없음)
    var kind: String? = nil
    var runKm: Int? = nil          // 러닝 총거리 km (0 = 자유)
    var indoor: Bool? = nil        // 러닝 · 인터벌 러닝: 실내(러닝머신)
    // 18번 · 새 종류 설정 (예전 파일엔 없음 → nil)
    var work: Int? = nil           // 타바타: 운동 초
    var rest: Int? = nil           // 타바타: 휴식 초 / 기능성: 세트 사이 휴식 초
    var rounds: Int? = nil         // 타바타 · EMOM 라운드 수
    var every: Int? = nil          // EMOM 간격 초
    var cap: Int? = nil            // AMRAP 총 시간 초
    var task: String? = nil        // EMOM · AMRAP 할 일 (줄마다 하나, 화면에 표시만)
    var steps: [IntervalStep]? = nil   // 인터벌 러닝 반복 묶음
    var repeats: Int? = nil        // 인터벌 러닝 반복 횟수
    var warm: IntervalStep? = nil  // 인터벌 러닝 워밍업 (선택)
    var cool: IntervalStep? = nil  // 인터벌 러닝 쿨다운 (선택)
    var moves: [StrengthMove]? = nil   // 기능성 운동 종목

    var isHIIT: Bool { kind == "hiit" }
    var isRun: Bool { kind == "run" }
    /// 하이록스 트레이닝이 아닌 카드 (HIIT · 러닝 · 18번 새 종류) — 구간 칩 대신 설정 시트로 엶
    var isOpen: Bool { kind != nil }
    /// 인터벌 러닝 (GPS · 실내/실외 고르기는 러닝과 같음)
    var isInterval: Bool { kind == WKind.interval }

    /// 만들어 둘 수 있는 트레이닝 개수 (기본 카드 · HIIT · 러닝 카드 포함 전체). 이미 더 많이 가진 경우 있던 것은 그대로 두고 새로 만드는 것만 막음
    static let freeLimit: Int = 5

    static let runChoices: [Int] = [3, 5, 10, 21, 0]
    /// "Run 5K" / "Free run" (번역 키)
    static func runName(_ km: Int) -> String { km > 0 ? "Run \(km)K" : "Free run" }

    static func hiit() -> Program {
        Program(id: "hiit." + UUID().uuidString.prefix(6), name: "HIIT", sets: 1, seq: [ProgItem(icon: "hiit")],
                meta: "Intervals · heart rate · calories", kind: "hiit")
    }
    static func run(km: Int, indoor: Bool, id: String? = nil) -> Program {
        Program(id: id ?? ("run." + UUID().uuidString.prefix(6)), name: runName(km), sets: 1,
                seq: [ProgItem(icon: "run", run: "1KM")],
                meta: indoor ? "Indoor · 1 km splits" : "Outdoor · 1 km splits",
                kind: "run", runKm: km, indoor: indoor)
    }

    static func presets() -> [Program] {
        return [
            Program(id: "p1", name: "Sled Intervals", sets: 1,
                    seq: [ProgItem(icon: "run", run: "1KM"), ProgItem(icon: "sledPush"),
                          ProgItem(icon: "run", run: "1KM"), ProgItem(icon: "sledPull")],
                    meta: "1 set · about 12 min"),
            Program(id: "p2", name: "Wall Ball Run", sets: 1,
                    seq: [ProgItem(icon: "run", run: "1KM"), ProgItem(icon: "wallBalls"), ProgItem(icon: "sandbagLunges")],
                    meta: "1 set · about 14 min"),
        ]
    }

    /// 아이폰 카드 설명
    var cardMeta: String { kindLine ?? meta.map { $0.l10n } ?? watchMeta }
    /// 워치 목록 설명
    var watchMeta: String { kindLine ?? (isOpen ? (meta ?? "").l10n : Self.setsText(sets, seq.count)) }
    /// 1 set · 8 segments (번역됨)
    static func setsText(_ sets: Int, _ segs: Int) -> String {
        if sets == 1 { return String(localized: "1 set · \(segs) segments") }
        return String(localized: "\(sets) sets · \(segs) segments")
    }
}

// MARK: - 트레이닝 링크 공유

/// 트레이닝 구성을 링크 글자에 담아 보냄 (서버 없이). 받은 쪽은 홈페이지의 작은 페이지에서 "SPLITS8 에서 열기"를 눌러 앱에 추가.
/// 링크 = base + "#" + token,  앱 전용 주소 = splits8://t?d=token,  token = "1." + base64url(JSON)
/// JSON: {"n": 이름, "s": 세트 수, "q": ["run:1KM", "sledPush", …]}  — HIIT · 러닝 카드는 보내지 않음(하이록스 트레이닝만)
enum ProgramLink {
    static let base = "https://nkssi-nk.github.io/splits8/t.html"
    static let scheme = "splits8"
    static let maxName = 40
    static let maxSeq = 16
    static let maxSets = 20

    private struct Payload: Codable {
        var n: String
        var s: Int
        var q: [String]
    }

    static func canShare(_ p: Program) -> Bool { !p.isOpen && !p.seq.isEmpty }

    static func token(_ p: Program) -> String? {
        guard canShare(p) else { return nil }
        let q: [String] = p.seq.prefix(maxSeq).map { $0.icon == "run" ? "run:" + ($0.run ?? "1KM") : $0.icon }
        let pay = Payload(n: String(p.name.prefix(maxName)), s: max(1, min(maxSets, p.sets)), q: q)
        let enc = JSONEncoder()
        enc.outputFormatting = [.sortedKeys]
        guard let d = try? enc.encode(pay) else { return nil }
        let b64: String = d.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
        return "1." + b64
    }

    static func webURL(_ p: Program) -> URL? {
        guard let t = token(p) else { return nil }
        return URL(string: base + "#" + t)
    }

    /// 받은 글자에서 트레이닝을 만듦. 모르는 종목·이상한 값이 하나라도 있으면 nil (남이 만든 글자라 엄격하게 확인)
    static func program(from token: String) -> Program? {
        guard token.hasPrefix("1."), token.count <= 4000 else { return nil }
        var b64: String = String(token.dropFirst(2))
            .replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while b64.count % 4 != 0 { b64 += "=" }
        guard let d = Data(base64Encoded: b64), let pay = try? JSONDecoder().decode(Payload.self, from: d) else { return nil }
        guard !pay.q.isEmpty, pay.q.count <= maxSeq, pay.s >= 1, pay.s <= maxSets else { return nil }
        var seq: [ProgItem] = []
        for x in pay.q {
            if x.hasPrefix("run:") {
                let label: String = String(x.dropFirst(4))
                guard Defaults.runs.contains(label) else { return nil }
                seq.append(ProgItem(icon: "run", run: label))
            } else {
                // 1.2.7: Roxzone · Rest 도 받음 (예전엔 Roxzone 이 들어간 트레이닝 링크를 거부했음)
                guard Station.of(x) != nil || x == "roxzone" || x == "rest" else { return nil }
                seq.append(ProgItem(icon: x))
            }
        }
        // 이름: 줄바꿈·조종 글자를 빼고 길이를 자름. 비면 기본 이름
        let cleaned: String = String(pay.n.unicodeScalars.filter { !CharacterSet.controlCharacters.contains($0) && !CharacterSet.newlines.contains($0) }
            .map { Character($0) })
        let name: String = String(cleaned.trimmingCharacters(in: .whitespaces).prefix(maxName))
        return Program(id: "s." + UUID().uuidString.prefix(8).lowercased(), name: name.isEmpty ? "Shared training" : name,
                       sets: pay.s, seq: seq)
    }

    /// splits8://t?d=token  또는  https://…/t.html#token  에서 token 꺼내기
    static func token(from url: URL) -> String? {
        if url.scheme?.lowercased() == scheme {
            let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
            return items.first { $0.name == "d" }?.value
        }
        if let f = url.fragment, f.hasPrefix("1.") { return f }
        return nil
    }
}

// MARK: - 기록 백업 파일

/// 기록 · 트레이닝을 파일 하나로 내보내고 다시 가져옴 (앱을 지웠다 깔거나 기기를 바꿀 때). 서버를 쓰지 않음
struct BackupFile: Codable {
    var app: String = "SPLITS8"
    var version: Int = 1
    var exportedAt: Date
    var records: [Record]
    var programs: [Program]

    static func fileName(_ date: Date) -> String { "SPLITS8-backup-" + Fm.ymd.string(from: date) + ".json" }

    func data() -> Data? {
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        return try? enc.encode(self)
    }

    static func read(_ data: Data) -> BackupFile? {
        guard data.count <= 60_000_000 else { return nil }
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        guard let b = try? dec.decode(BackupFile.self, from: data), b.app == "SPLITS8" else { return nil }
        return b
    }

    /// 가져오기: 이미 있는 기록(같은 id)은 건너뛰고 없는 것만 더함. (합친 목록, 새로 더한 개수)
    static func merge(_ incoming: [Record], into current: [Record]) -> ([Record], Int) {
        var ids: Set<UUID> = Set(current.map(\.id))
        var out: [Record] = current
        var added: Int = 0
        for r in incoming where !ids.contains(r.id) {
            ids.insert(r.id)
            out.append(r)
            added += 1
        }
        return (out, added)
    }

    /// 트레이닝: 같은 id 는 건너뛰고, 전체가 limit 을 넘지 않는 만큼만 더함. (합친 목록, 더한 개수)
    static func merge(_ incoming: [Program], into current: [Program], limit: Int) -> ([Program], Int) {
        var ids: Set<String> = Set(current.map(\.id))
        var out: [Program] = current
        var added: Int = 0
        for p in incoming where !ids.contains(p.id) {
            if out.count >= limit { break }
            ids.insert(p.id)
            out.append(p)
            added += 1
        }
        return (out, added)
    }
}

// MARK: - 대회

struct RaceEvent: Codable, Hashable {
    var name: String = ""
    var loc: String = ""
    var date: Date = Fm.ymd.date(from: "2026-09-13") ?? Date()
    /// 출발 시각 "HH:mm". 비어 있으면 아직 모름 (티켓에는 날짜만 있고, 출발 시간은 보통 대회장에서 등록할 때 나옴)
    var time: String = ""
    var dateEnd: Date? = nil
    /// 1.2.3: 러닝 한 번에 도는 바퀴 수 (대회 목록에서 고를 때 넣음). nil = 예전 저장값 → 대회 목록에서 찾음
    var laps: Int? = nil
    /// 1.2.3: 러닝 바퀴 수 (0 = 모름). 저장값이 없으면 같은 도시 · 같은 시작일의 대회 목록 값
    var lapsPerRun: Int {
        if let l = laps { return l }
        let d: String = Fm.ymd.string(from: date)
        return EventItem.knownLaps(city: name, start: d) ?? 0
    }
    var hasTime: Bool { time.split(separator: ":").compactMap { Int($0) }.count == 2 }
    var isSet: Bool { !name.trimmingCharacters(in: .whitespaces).isEmpty }
}

// MARK: - 친구 (계정 · Supabase)

struct Friend: Codable, Hashable, Identifiable {
    /// 빌드 24: 친구 최대 10명 (수락된 친구 + 보낸 요청). 이미 넘은 사람은 지우지 않고 추가만 막음
    static let freeLimit: Int = 10

    var id: String             // 상대 user id
    var name: String           // 닉네임
    var div: String            // Open Men
    var date: String           // 13 Sep 2026 (최고 Full Sim 날짜)
    var splits: [Int]          // 16개 (Run1, SkiErg, Run2, …) — 없으면 빈 배열
    var avatarUrl: String? = nil

    var first: String { name }
    var ini: String { String(name.prefix(1)).uppercased() }
    var total: Int { splits.reduce(0, +) + 8 * Defaults.roxTarget }
    var hasSplits: Bool { splits.count == 16 }
}

// MARK: - 대회 목록 (hyrox.com Find My Race · 2026-11-21 확인. 서버 events 표가 먼저, 못 받으면 이 목록. 중동 · 인도 = Asia-Pacific, 남아공 = Europe 칸)

struct EventItem: Codable, Hashable, Identifiable {
    var city: String
    var venue: String
    var region: String         // korea / asia / europe / americas
    var start: String          // yyyy-MM-dd
    var end: String
    /// 1.2.3: 러닝 한 번에 도는 바퀴 수. nil = 모름. 2026 서울 = 2 (공식 안내 "IN 은 두 번째에").
    /// 서버 목록에는 이 칸이 없어서 앱 안 목록(bundled)에서 찾아 넣음 (Supabase.events)
    var laps: Int? = nil
    var lapsPerRun: Int { laps ?? 0 }
    var id: String { city + start }
    /// 1.2.3: 앱 안 목록에 적어 둔 바퀴 수 (도시 + 시작일)
    static func knownLaps(city: String, start: String) -> Int? {
        city == "Seoul" && start == "2026-11-13" ? 2 : nil
    }

    static let regions = [("all", "All"), ("korea", "Korea"), ("asia", "Asia-Pacific"), ("europe", "Europe"), ("americas", "Americas")]
    static let bundled: [EventItem] = [
        ["Seoul","KINTEX, Goyang","korea","2026-11-13","2026-11-15"],
        ["Incheon","Songdo Convensia","korea","2027-05-13","2027-05-16"],
        ["Guangzhou","China","asia","2026-11-20","2026-11-22"],
        ["Singapore","Singapore","asia","2026-11-26","2026-11-29"],
        ["Gujarat","India","asia","2026-11-26","2026-11-28"],
        ["Dubai","UAE","asia","2026-11-27","2026-11-28"],
        ["Sanya","China","asia","2026-12-05","2026-12-06"],
        ["Melbourne","Australia","asia","2026-12-09","2026-12-13"],
        ["Kuala Lumpur","Malaysia","asia","2026-12-10","2026-12-13"],
        ["Hong Kong","Hong Kong","asia","2027-01-07","2027-01-10"],
        ["Noida","India","asia","2027-01-15","2027-01-17"],
        ["Osaka","Japan","asia","2027-01-21","2027-01-25"],
        ["Auckland","New Zealand","asia","2027-02-04","2027-02-07"],
        ["Bangkok","Thailand","asia","2027-02-11","2027-02-14"],
        ["Hanoi","Vietnam","asia","2027-03-06","2027-03-07"],
        ["Taipei","Chinese Taipei","asia","2027-03-12","2027-03-14"],
        ["Brisbane","Australia","asia","2027-03-31","2027-04-05"],
        ["Nagoya","Japan","asia","2027-04-16","2027-04-18"],
        ["Bengaluru","India","asia","2027-05-19","2027-05-23"],
        ["World Championships","AsiaWorld-Expo, Hong Kong","asia","2027-06-10","2027-06-13"],
        ["Poznań","Poland","europe","2026-11-20","2026-11-22"],
        ["Johannesburg","South Africa","europe","2026-11-26","2026-11-29"],
        ["Utrecht","Netherlands","europe","2026-11-26","2026-11-30"],
        ["London","ExCeL London","europe","2026-12-02","2026-12-06"],
        ["Milan","Italy","europe","2026-12-04","2026-12-06"],
        ["Stockholm","Sweden","europe","2026-12-10","2026-12-13"],
        ["Frankfurt","Germany","europe","2026-12-10","2026-12-13"],
        ["Paris","France","europe","2026-12-12","2026-12-20"],
        ["Gent","Belgium","europe","2026-12-17","2026-12-20"],
        ["Helsinki I","Finland","europe","2026-12-18","2026-12-20"],
        ["Manchester","UK","europe","2027-01-20","2027-01-31"],
        ["Amsterdam","Netherlands","europe","2027-01-22","2027-01-31"],
        ["Verona","Italy","europe","2027-01-28","2027-01-31"],
        ["Toulouse","France","europe","2027-02-03","2027-02-07"],
        ["Bilbao","Spain","europe","2027-02-05","2027-02-07"],
        ["Basel","Switzerland","europe","2027-02-12","2027-02-14"],
        ["Katowice","Poland","europe","2027-02-19","2027-02-21"],
        ["Vienna","Austria","europe","2027-02-19","2027-02-21"],
        ["Mechelen","Belgium","europe","2027-03-03","2027-03-07"],
        ["Glasgow","UK","europe","2027-03-10","2027-03-14"],
        ["Madrid","Spain","europe","2027-03-17","2027-03-21"],
        ["Copenhagen","Denmark","europe","2027-03-25","2027-03-28"],
        ["Cape Town","South Africa","europe","2027-03-25","2027-03-28"],
        ["Rotterdam","Netherlands","europe","2027-04-01","2027-04-04"],
        ["Bari","Italy","europe","2027-04-02","2027-04-04"],
        ["Warsaw","Poland","europe","2027-04-07","2027-04-11"],
        ["Paris Grand Palais","France","europe","2027-04-08","2027-04-12"],
        ["Cologne","Germany","europe","2027-04-08","2027-04-11"],
        ["Málaga","Spain","europe","2027-04-15","2027-04-18"],
        ["Helsinki II","Finland","europe","2027-04-16","2027-04-18"],
        ["London Olympia","Olympia London","europe","2027-04-24","2027-05-02"],
        ["Kraków","Poland","europe","2027-05-07","2027-05-09"],
        ["Lyon","France","europe","2027-05-12","2027-05-16"],
        ["Cardiff","UK","europe","2027-05-20","2027-05-29"],
        ["Rimini","Italy","europe","2027-05-27","2027-05-30"],
        ["Riga","Latvia","europe","2027-05-28","2027-05-30"],
        ["Dallas","USA","americas","2026-11-18","2026-11-22"],
        ["Rio de Janeiro","Brazil","americas","2026-11-21","2026-11-22"],
        ["Anaheim","USA","americas","2026-12-03","2026-12-06"],
        ["Nashville","USA","americas","2026-12-09","2026-12-13"],
        ["Vancouver","Canada","americas","2026-12-17","2026-12-20"],
        ["Chicago","USA","americas","2027-02-11","2027-02-15"],
        ["Cancun","Mexico","americas","2027-02-18","2027-02-21"],
        ["Phoenix","USA","americas","2027-02-25","2027-02-28"],
        ["Santiago","Chile","americas","2027-03-06","2027-03-06"],
        ["Las Vegas","USA","americas","2027-03-12","2027-03-14"],
        ["Guadalajara","Mexico","americas","2027-03-19","2027-03-21"],
        ["Buenos Aires","Argentina","americas","2027-03-20","2027-03-21"],
        ["Miami Beach","USA","americas","2027-03-26","2027-03-28"],
        ["Houston","USA","americas","2027-04-01","2027-04-04"],
        ["Monterrey","Mexico","americas","2027-04-16","2027-04-18"],
        ["Ottawa","Canada","americas","2027-04-21","2027-04-25"],
        ["Atlanta","USA","americas","2027-04-23","2027-04-25"],
        ["Minneapolis","USA","americas","2027-05-07","2027-05-09"],
        ["São Paulo","Brazil","americas","2027-05-08","2027-05-09"],
        ["San Diego","USA","americas","2027-05-13","2027-05-16"],
        ["Portland","USA","americas","2027-05-21","2027-05-23"],
    ].map { EventItem(city: $0[0], venue: $0[1], region: $0[2], start: $0[3], end: $0[4],
                      laps: knownLaps(city: $0[0], start: $0[3])) }
}

// MARK: - 기록

struct SegResult: Codable, Hashable {
    var icon: String
    var name: String
    var detail: String
    var kind: SegKind
    var time: Int
    var target: Int
    var hr: Int?
    var dist: Double?          // 러닝 거리(m)
    /// 워치가 팔 움직임으로 센 횟수 (스키 당긴 횟수 · 로잉 저은 횟수 · 월볼 던진 횟수). 참고용 짐작값 — 시간·순위·등급에는 쓰지 않음. 예전 기록엔 없음
    var reps: Int? = nil
    // 18번 · 새 종류 (예전 기록엔 없음). 기능성 운동은 reps = 실제 횟수(팔 움직임 짐작값 아님)
    var tag: String? = nil        // Seg.tag 그대로 + AMRAP 마지막 덜 한 라운드 = "part"
    var no: Int? = nil            // 몇 번째 라운드 · 반복 · 세트
    var work: Int? = nil          // EMOM: 할 일을 끝낸 시간(초, "끝" 누른 때)
    var kg: Double? = nil         // 기능성: 실제 무게
    var tp: Int? = nil            // 인터벌: 목표 페이스(초/km)
    /// 62번 · 러닝 구간 평균 케이던스 (분당 걸음). 예전 기록 · 걸음을 못 잰 기록엔 없음
    var cad: Int? = nil
    /// 62번 · 러닝 구간에서 오른 높이(m, 3 m 미만 흔들림은 뺌). 높이 있는 실외 경로가 있을 때만
    var up: Double? = nil
    /// 1.2.2: 건너뛴 구간 (운동 중 Skip, 또는 기록 화면에서 표시). 시간은 0, PB · 순위 · 배지에선 빠짐. 예전 기록엔 없음
    var skipped: Bool? = nil

    var isSkipped: Bool { skipped == true }
}

/// 스키 · 로잉 · 월볼 횟수 요약 (기록 화면 카드용). 워치가 팔 움직임으로 센 값이라 참고용
struct RepSummary: Equatable {
    let icon: String        // skiErg / row / wallBalls
    let count: Int          // 그 종목 횟수 합 (세트로 여러 번 나오면 모두 더함)
    let seconds: Int        // 그 종목 시간 합
    /// 분당 횟수 (스키 · 로잉 머신 화면의 SPM 과 같은 단위)
    var perMin: Int {
        guard seconds > 0 else { return 0 }
        return Int((Double(count) * 60 / Double(seconds)).rounded())
    }
}

/// 경로 한 점 (위도·경도 · 높이 · 시간)
struct RoutePt: Codable, Hashable {
    var a: Double   // latitude
    var o: Double   // longitude
    /// 62번 · 높이(m, 해발). 예전 기록 · 높이를 못 잰 점엔 없음
    var h: Double? = nil
    /// 62번 · 운동 시작부터 초 (일시정지 뺀 시간 = 구간 시간과 같은 시계). 예전 기록엔 없음
    var t: Int? = nil
}

struct HRPoint: Codable, Hashable {
    var t: Int                 // 시작부터 초
    var b: Int                 // bpm
}

struct Record: Codable, Hashable, Identifiable {
    var id = UUID()
    var mode: Mode
    var title: String          // 프로그램 이름 / 대회 이름 / Full Simulation
    var sets: Int = 1
    var date: Date
    var total: Int
    var segs: [SegResult]
    var hr: [HRPoint]
    var kcal: Int
    var avgHR: Int
    var maxHR: Int
    var division: String
    var goal: Int?             // 레이스 목표 시간
    var vsWord: String         // VS GOAL / VS BEST / VS JIHO
    var vsTarget: Int?         // 비교 기준 총 시간
    var partner: String? = nil // 더블 파트너 닉네임 (@ 없이). 예전 기록엔 없음
    var source: String? = nil  // "phone" = 워치 없이 아이폰으로 기록. nil = 워치
    var complete: Bool? = nil  // 끝까지 다 했는지 (End 로 중간에 끝내면 false). 예전 기록엔 없음 → 구간 수로 판단
    var endDate: Date? = nil   // 끝난 시각 (예전 기록엔 없음 → date + total)
    var place: String? = nil   // 동네 이름 "성수동, 서울" (폰에만 저장, 서버로 안 보냄)
    var route: [RoutePt]? = nil // 실외 러닝 경로 (폰에만)
    var kind: String? = nil    // "hiit" / "run" / 18번: "interval" · "tabata" · "emom" · "amrap" · "strength"
    /// 18번 · AMRAP: 마지막 반 라운드에서 더 한 동작 수 (끝난 뒤 입력). 예전 기록엔 없음
    var extra: Int? = nil
    // 62번 · 러닝 카드 기록 분석 (예전 기록 · 못 잰 기록엔 없음)
    var cadence: Int? = nil    // 평균 케이던스 (분당 걸음)
    /// 평균 보폭(m). 주의: Record 안에서 전역 stride(from:to:by:) 를 부르면 이 이름에 가려지니 Swift.stride 로 부를 것
    var stride: Double? = nil
    var ascent: Double? = nil  // 오른 높이 합계(m)
    /// 94번(빌드 28): 러닝 카드를 실내(GPS 없음)로 뛴 기록. 거리는 손목 움직임 짐작값 → "실내 · 추정 거리", 러닝 PB 에서 뺌. 예전 기록엔 없음
    var indoor: Bool? = nil
    /// 1.2.4: 대회 공식 결과에서 넣은 기록 (순위 · 공식 시간). 앱에서 잰 기록과 따로 하나 더 생김. 예전 기록엔 없음
    var official: OfficialResult? = nil

    /// 시작–끝
    var end: Date { endDate ?? date.addingTimeInterval(Double(total)) }
    var isHIIT: Bool { kind == "hiit" }
    var isRunKind: Bool { kind == "run" }
    /// 18번 새 종류 (인터벌 러닝 · 타바타 · EMOM · AMRAP · 기능성) — 하이록스 PB · 순위 · 시뮬 통계에 안 들어감
    var isNewKind: Bool { WKind.isNew(kind) }

    /// 러닝·스테이션 16개 (Roxzone 제외)
    var splits16: [Int]? {
        let s = segs.filter { $0.kind != .rox }.map(\.time)
        return s.count == 16 ? s : nil
    }
    /// PFT 구간 6개
    var pftSplits: [Int]? {
        guard mode == .pft else { return nil }
        let s = segs.filter { $0.kind != .rox }.map(\.time)
        return s.count == PFT.items.count ? s : nil
    }
    /// PFT 등급 (끝까지 한 정상 기록만)
    var pftGrade: PFTGrade? {
        guard mode == .pft, counts else { return nil }
        return PFT.grade(total)
    }
    var roxTotal: Int { segs.filter { $0.kind == .rox && $0.icon != "rest" }.map(\.time).reduce(0, +) }   // 1.2.7: 휴식은 Roxzone 합계에서 뺌
    var runs: [SegResult] { segs.filter { $0.kind == .run } }
    var runTotal: Int { runs.map(\.time).reduce(0, +) }
    var stationTotal: Int { segs.filter { $0.kind == .st }.map(\.time).reduce(0, +) }

    /// 평균 러닝 페이스 (초/km)
    var runPace: Int? {
        let r = runs
        guard !r.isEmpty else { return nil }
        let meters = r.map { $0.dist ?? runMeters($0.detail) }.reduce(0, +)
        guard meters > 0 else { return nil }
        return Int((Double(runTotal) / meters * 1000).rounded())
    }
}

// MARK: - 배경 빛 색 (테마)

/// 화면 뒤에 비치는 빛의 색. 빛만 바뀌고 노란 강조색(버튼 · 로고 · 고른 탭)은 그대로.
/// 공유 그림 Block · Ticket 의 빛 색도 같은 목록을 씀
enum GlowTheme: String, CaseIterable, Codable, Hashable {
    case yellow, orange, red, blue, purple, white

    var hex: UInt32 {
        switch self {
        case .yellow: return 0xFFE600
        case .orange: return 0xFF8C1A
        case .red: return 0xFF453A
        case .blue: return 0x338CFF
        case .purple: return 0xBF5AF2
        case .white: return 0xFFFFFF
        }
    }

    /// 같은 세기로 보이게 하는 보정 (파랑 · 보라는 같은 값이면 노랑보다 어둡게 보임, 흰색은 더 밝게 보임)
    var gain: Double {
        switch self {
        case .blue: return 1.3
        case .purple: return 1.2
        case .red: return 1.1
        case .white: return 0.8
        default: return 1
        }
    }

    var label: String {
        switch self {
        case .yellow: return "Yellow"
        case .orange: return "Orange"
        case .red: return "Red"
        case .blue: return "Blue"
        case .purple: return "Purple"
        case .white: return "White"
        }
    }

    /// 지금 앱에 적용된 색 (아이폰은 Store, 워치는 WatchStore 가 설정이 바뀔 때 넣음)
    static var current: GlowTheme = .yellow
}

// MARK: - 설정 (아이폰이 원본, 워치로 전달)

struct Settings: Codable, Hashable {
    var division = "openM"
    var hrMode = "age"            // age / manual
    var age = 32
    var manualHr = 190
    /// 1.2.5: 건강 앱의 안정 심박 (최근 값 평균). 있으면 심박 영역을 애플워치처럼 여유 심박 방식으로 계산
    var restHr: Int? = nil
    var runMode = "treadmill"     // outdoor / treadmill / curved
    var roxAuto = true
    var goals: [Int] = Defaults.goals
    var goalTime = Defaults.goalTime
    var event = RaceEvent()
    var friendId: String? = nil
    var tgtSrc = "mine"           // mine / friend
    var simCmp = "goal"           // goal / last / friend
    var hasOnboarded = false

    // 계정 (Supabase) — 없어도 앱은 다 됩니다
    var nickname: String? = nil
    var email: String? = nil
    var signMethod: String? = nil          // Email code / Apple
    var visibility = "friends"             // friends / public / private
    var lbTab = "sim"                      // 순위표: sim / race / stations
    var lbStation = "skiErg"
    var lbAllDivisions = false

    // 진동 알림 (워치) — 예전 저장 파일과 호환되도록 옵셔널로 저장
    var hapticZoneOpt: Bool? = nil          // 심박 존 바뀔 때 진동
    var hapticPaceOpt: Bool? = nil          // 목표보다 느려질 때 진동 (Race · Full Sim)
    var hapticZone: Bool {
        get { hapticZoneOpt ?? true }
        set { hapticZoneOpt = newValue }
    }
    var hapticPace: Bool {
        get { hapticPaceOpt ?? true }
        set { hapticPaceOpt = newValue }
    }

    // 차단한 사용자 (이 기기에 저장). 친구 목록 · 검색 · 순위표에서 숨김 — 예전 저장 파일과 호환되도록 옵셔널
    var blockedOpt: [BlockedUser]? = nil
    var blocked: [BlockedUser] {
        get { blockedOpt ?? [] }
        set { blockedOpt = newValue.isEmpty ? nil : newValue }
    }
    /// 16번: 숨긴 친구 (이 폰에만, 다른 기기와 안 맞춤). 차단 목록과 같은 모양 — 예전 저장 파일과 호환되도록 옵셔널
    var hiddenOpt: [BlockedUser]? = nil
    var hidden: [BlockedUser] {
        get { hiddenOpt ?? [] }
        set { hiddenOpt = newValue.isEmpty ? nil : newValue }
    }
    /// 17번: 친구 목록 순서 (id). 이 폰에만, 서버에 안 올림. 없는 친구는 맨 아래(서버 순서)
    var friendOrderOpt: [String]? = nil
    var friendOrder: [String] {
        get { friendOrderOpt ?? [] }
        set { friendOrderOpt = newValue.isEmpty ? nil : newValue }
    }

    // 배경 빛 색 (설정 > Theme). 노랑이 기본 — 예전 저장 파일과 호환되도록 옵셔널, 노랑이면 비워 둠
    var themeOpt: String? = nil
    /// 1.2.9 화면 모드 (설정 > Theme). nil = 다크(예전 그대로), "light" = 라이트. 아이폰 앱만 바뀜 (워치는 늘 다크)
    var appearOpt: String? = nil
    /// 워치 운동을 아이폰에 같이 보여 주기 (빌드 22). nil = 켬 — Settings.mirror (LiveSync.swift)
    var mirrorOpt: Bool? = nil
    /// 63번: 아이폰 앱 안에서 고른 언어(ko / en). nil = 기기 언어를 따름 → 워치도 같은 언어로
    var lang: String? = nil
    /// 이동(Roxzone) 1번 목표(초). nil = 예전 값 30초. 목표 시간으로 나눌 때 그 시간대 실제 중간값으로 채워짐
    var roxGoal: Int? = nil

    // 빌드 23: 가입 프로필 (모두 선택 · 예전 저장 파일과 호환되도록 옵셔널, 비어 있으면 nil)
    /// 성별 "M" / "W"
    var sex: String? = nil
    var heightCm: Int? = nil
    var weightKg: Double? = nil
    /// 태어난 해 (나이대 비교에 씀)
    var birthYear: Int? = nil
    /// 대회에 나가 본 적 있는지 (nil = 아직 답 안 함)
    var raced: Bool? = nil
    /// 대회에서 뛰는 디비전: Division 키(openM · proW · dblX …) 또는 "relay"
    var raceDivision: String? = nil
    /// 프로필 단계를 한 번 끝냈는지 (업데이트 뒤 한 번만 묻기 위해)
    var profileDone: Bool? = nil
    /// 빌드 24: 가입 때 적은 하이록스 최고 완주 시간(초). 목표 시간 기본값 · 구간 나누기에 씀
    var bestFinish: Int? = nil
    /// 사용자가 디비전 목록에서 직접 고른 적 있는지 (없으면 프로필의 대회 디비전으로 채워도 됨)
    var divPicked: Bool? = nil
    /// 더블 계획 (빌드 27: 몇 m씩 번갈아 · 누가 먼저 · 파트너). 예전 저장 파일과 호환되도록 옵셔널, 안 정했으면 nil
    var doublesPlan: DoublesPlan? = nil
    /// 빌드 27: 단위. nil / "metric" = kg · km, "imperial" = lb · mi (화면에만 적용, Units.swift)
    var units: String? = nil
    /// 98번(빌드 28): 횟수 세기 보정값 (종목 아이콘 → 기준값). 없으면 기본값. 워치에서 20회 해서 만듦
    var repCal: [String: RepTune]? = nil
    /// 91번(빌드 28): 홈 프로필 카드 오른쪽에 보일 것. nil / "auto" = 가장 최근에 세운 최고 기록, sim · race · pft · run · goal
    var homeShow: String? = nil
    /// 19번(빌드 29): 음성 안내 — 예전 저장 파일과 호환되도록 옵셔널 (nil = 기본값). 워치로도 같이 감 (WatchContext.settings)
    var voiceOpt: Bool? = nil              // 켜기 (기본 끄기 · 1.2.5: 새로 깔면 처음 설정 끝날 때 켬)
    var voiceEveryOpt: Int? = nil          // 러닝 알림 간격(m): 500 · 1000(기본) · 0 = 끄기
    var voiceDistOpt: Bool? = nil          // 러닝에서 말할 것: 거리 · 총 시간 · 평균 페이스 · 평균 심박 (1.2.5: 총 시간 · 심박은 기본 끔)
    var voiceTimeOpt: Bool? = nil
    var voicePaceOpt: Bool? = nil
    var voiceHrOpt: Bool? = nil
    /// 1.2.2: 레이스 · 시뮬 응원 양. nil = 적게(기본) · "mid" = 보통 · "high" = 많이
    var voiceCheerOpt: String? = nil
    /// 1.2.3: 레이스 바퀴 안내 (대회 바퀴 수를 알 때). nil = 켜기(기본)
    var voiceLapOpt: Bool? = nil

    var voiceOn: Bool {
        get { voiceOpt ?? false }
        set { voiceOpt = newValue ? true : nil }
    }
    var voiceEvery: Int {
        get { voiceEveryOpt ?? 1000 }
        set { voiceEveryOpt = newValue == 1000 ? nil : newValue }
    }
    var voiceDist: Bool {
        get { voiceDistOpt ?? true }
        set { voiceDistOpt = newValue ? nil : false }
    }
    /// 1.2.5: km 안내를 짧게 — 총 시간 · 심박은 처음엔 끔 (켜면 true 저장)
    var voiceTime: Bool {
        get { voiceTimeOpt ?? false }
        set { voiceTimeOpt = newValue ? true : nil }
    }
    var voicePace: Bool {
        get { voicePaceOpt ?? true }
        set { voicePaceOpt = newValue ? nil : false }
    }
    var voiceHr: Bool {
        get { voiceHrOpt ?? false }
        set { voiceHrOpt = newValue ? true : nil }
    }
    /// 1.2.2: 응원 양 "low" · "mid" · "high"
    var voiceCheer: String {
        get { voiceCheerOpt ?? "low" }
        set { voiceCheerOpt = newValue == "low" ? nil : newValue }
    }
    /// 1.2.3: 바퀴 안내 (기본 켬)
    var voiceLap: Bool {
        get { voiceLapOpt ?? true }
        set { voiceLapOpt = newValue ? nil : false }
    }
    /// 1.2.9: 음성 언어 — 한국어면 "ko", 아니면 "en". 앱 안에서 고른 언어 → 없으면 기기 언어
    var voiceLang: String {
        if let l = lang { return l == "ko" ? "ko" : "en" }
        return Fm.isKorean ? "ko" : "en"
    }
    /// 음성 안내 소리가 있는 언어인지 (1.2.9: 한국어 · 영어 둘 다 있어서 늘 참)
    var voiceLangOK: Bool { true }
    /// 운동 중에 실제로 말할지
    var voiceActive: Bool { voiceOn && voiceLangOK }

    var light: Bool {
        get { appearOpt == "light" }
        set { appearOpt = newValue ? "light" : nil }
    }

    var glow: GlowTheme {
        get { themeOpt.flatMap { GlowTheme(rawValue: $0) } ?? .yellow }
        set { themeOpt = newValue == .yellow ? nil : newValue.rawValue }
    }
    /// 이동 목표 (없으면 30초)
    var roxTarget: Int { roxGoal ?? Defaults.roxTarget }

    var signedIn: Bool { nickname != nil }

    var div: Division { Division.of(division) }
    var maxHR: Int { hrMode == "age" ? 220 - age : manualHr }

    /// 1.2.5: 쓸 수 있는 안정 심박 (35~100, 최대보다 20 넘게 낮을 때만)
    var restUsable: Int? {
        guard let r = restHr, (35...100).contains(r), r + 20 < maxHR else { return nil }
        return r
    }

    /// 1~5. 1.2.5: 안정 심박을 알면 애플워치와 같은 여유 심박 방식 (안정 + (최대 − 안정) × 60 · 70 · 80 · 90 %), 모르면 최대 심박의 %
    func zone(_ bpm: Double) -> Int {
        let mx: Double = Double(max(1, maxHR))
        let p: Double
        if let r = restUsable { p = (bpm - Double(r)) / (mx - Double(r)) } else { p = bpm / mx }
        return p >= 0.9 ? 5 : p >= 0.8 ? 4 : p >= 0.7 ? 3 : p >= 0.6 ? 2 : 1
    }

    /// 1.2.5: 영역 경계 심박 (pct = 50 · 60 · 70 · 80 · 90 · 100)
    func zoneBpm(_ pct: Int) -> Int {
        let mx: Double = Double(maxHR)
        if let r = restUsable { return Int((Double(r) + (mx - Double(r)) * Double(pct) / 100).rounded()) }
        return Int((mx * Double(pct) / 100).rounded())
    }
}

/// 98번(빌드 28): 스키 · 로잉 · 월볼 횟수 세기 기준값 (RepCounter). 워치 보정(20회)으로 사람마다 맞춤
struct RepTune: Codable, Hashable {
    /// 팔 움직임 세기(g)가 이 값을 넘으면 한 번
    var threshold: Double
    /// 이 값 아래로 내려와야 다음 것을 셀 준비
    var release: Double
    /// 두 번 사이 최소 간격(초)
    var minGap: Double
    /// 떨림 고르게 하기 (0~1)
    var smooth: Double
    /// 보정한 날 (기본값이면 nil)
    var date: Date? = nil

    /// 보정할 수 있는 종목 (아이콘 키)
    static let icons: [String] = ["skiErg", "row", "wallBalls"]

    /// 기본값. 97번(빌드 28): 월볼이 절반도 못 세서(40 → 17) 기준을 낮추고 고르게 하기를 줄임
    static let defaults: [String: RepTune] = [
        "skiErg": RepTune(threshold: 0.45, release: 0.20, minGap: 0.80, smooth: 0.80),
        "row": RepTune(threshold: 0.45, release: 0.18, minGap: 1.50, smooth: 0.85),
        "wallBalls": RepTune(threshold: 0.45, release: 0.30, minGap: 1.00, smooth: 0.70),
    ]

    /// 보정 기록(가속도 크기 · 시각)을 이 기준으로 세면 몇 번인지
    static func count(_ mags: [Double], times: [Double], tune: RepTune) -> Int {
        var level: Double = 0, armed = true, last: Double = -1000, n = 0
        for i in mags.indices {
            level = tune.smooth * level + (1 - tune.smooth) * mags[i]
            if armed {
                if level >= tune.threshold && times[i] - last >= tune.minGap { n += 1; last = times[i]; armed = false }
            } else if level <= tune.release {
                armed = true
            }
        }
        return n
    }

    /// 실제로 한 횟수(actual)가 나오게 기준을 찾음. 맞는 값이 여럿이면 그 가운데(가장 안정적인 값),
    /// 딱 맞는 값이 없으면 가장 가까운 값. 간격 · 고르게 하기는 기본값 그대로, 놓는 값은 기준의 45%
    static func fit(icon: String, mags: [Double], times: [Double], actual: Int) -> RepTune? {
        guard actual > 0, mags.count > 50, let base = defaults[icon] else { return nil }
        var best: [(th: Double, diff: Int)] = []
        var th: Double = 0.15
        while th <= 1.6 {
            var t: RepTune = base
            t.threshold = th; t.release = th * 0.45
            let d: Int = abs(count(mags, times: times, tune: t) - actual)
            best.append((th, d))
            th += 0.01
        }
        guard let minD = best.map({ $0.diff }).min() else { return nil }
        let good: [Double] = best.filter { $0.diff == minD }.map { $0.th }
        let pick: Double = good[good.count / 2]
        var out: RepTune = base
        out.threshold = (pick * 100).rounded() / 100
        out.release = (pick * 0.45 * 100).rounded() / 100
        out.date = Date()
        return out
    }
}

/// 차단한 사용자 (id = 서버 user id, name = 차단할 때의 닉네임 — 차단 목록에 보여 주려고)
struct BlockedUser: Codable, Hashable, Identifiable {
    var id: String
    var name: String
}

/// 닉네임에 쓸 수 없는 말 거르기 (기본 욕설 · 운영자 사칭). 숫자로 바꿔 쓴 것(0→o, 1→i …)과 밑줄을 풀어서 봄
enum NickFilter {
    private static let banned: [String] = [
        "fuck", "shit", "bitch", "cunt", "nigg", "fagg", "pussy", "whore", "slut",
        "nazi", "hitler", "porn", "asshole", "bastard", "retard",
        "admin", "official", "splits8", "moderator",
        "ssibal", "sibal", "gaesaek", "byungsin",
    ]

    static func plain(_ n: String) -> String {
        let map: [Character: Character] = ["0": "o", "1": "i", "3": "e", "4": "a", "5": "s", "7": "t", "8": "b"]
        return String(n.lowercased().filter { $0 != "_" }.map { map[$0] ?? $0 })
    }

    /// 써도 되는 닉네임인지
    static func allowed(_ n: String) -> Bool {
        let p: String = plain(n)
        let raw: String = n.lowercased().filter { $0 != "_" }
        return !banned.contains { p.contains($0) || raw.contains($0) }
    }
}

enum RunModes {
    static let keys = ["outdoor", "treadmill", "curved"]
    static func name(_ k: String) -> String {
        ["outdoor": "Outdoor", "treadmill": "Treadmill", "curved": "Curved treadmill"][k] ?? "Treadmill"
    }
    static func spec(_ k: String) -> String {
        ["outdoor": "GPS pace and distance",
         "treadmill": "Motion estimate · may differ from the machine",
         "curved": "Motion estimate · pace shown as approximate"][k] ?? ""
    }
}

// MARK: - 구간 순서 만들기

enum SeqBuilder {
    /// Full Simulation / Race: Run i, Roxzone, Station, Roxzone … (마지막 스테이션 뒤 Roxzone 없음)
    static func full(div: Division, rox: Bool, targets16: [Int], roxTarget: Int = Defaults.roxTarget) -> [Seg] {
        var o: [Seg] = []
        // 1.2.7: Roxzone 을 끄면 이동 시간은 다음 구간에 들어감 → 목표도 그만큼 더함
        // (러닝 뒤 이동 → 스테이션, 스테이션 뒤 이동 → 다음 러닝)
        let add: Int = rox ? 0 : roxTarget
        for i in 0..<8 {
            o.append(Seg(icon: "run", name: "Run \(i + 1)", detail: "1KM", kind: .run, target: targets16[i * 2] + (i > 0 ? add : 0)))
            if rox { o.append(Seg(icon: "roxzone", name: "Roxzone", detail: "Transition", kind: .rox, target: roxTarget)) }
            let s = Station.all[i]
            o.append(Seg(icon: s.key, name: s.name, detail: s.detail(div), kind: .st, target: targets16[i * 2 + 1] + add))
            if rox && i < 7 { o.append(Seg(icon: "roxzone", name: "Roxzone", detail: "Transition", kind: .rox, target: roxTarget)) }
        }
        return o
    }

    /// HIIT 라운드 (끝 없이 늘어남, 목표 없음)
    static func hiitRound(_ n: Int) -> Seg {
        Seg(icon: "hiit", name: "Round \(n)", detail: "Interval", kind: .st, target: 0)
    }
    /// 러닝 1km 구간
    static func runKm(_ n: Int, target: Int = 0) -> Seg {
        Seg(icon: "run", name: "KM \(n)", detail: "1KM", kind: .run, target: target)
    }

    /// 기본(워치 ST) 목표 16개
    static var defaultTargets16: [Int] { (0..<8).flatMap { [270, Station.all[$0].target] } }

    /// 트레이닝: 순서 × 세트. Roxzone 은 빌더에서 넣은 자리에만 (1.2.1, 목표 = roxTarget)
    static func training(_ p: Program, div: Division, bests: [String: Int], roxTarget: Int = Defaults.roxTarget) -> [Seg] {
        if WKind.isNew(p.kind) { return newKind(p) }
        if p.isHIIT { return [hiitRound(1)] }
        if p.isRun {
            let n: Int = max(1, p.runKm ?? 0)
            return (1...n).map { runKm($0, target: bests[SegKey.of(icon: "run", detail: "1KM")] ?? 0) }
        }
        var o: [Seg] = []
        for _ in 0..<max(1, p.sets) {
            for it in p.seq {
                if it.isRox {
                    o.append(Seg(icon: "roxzone", name: "Roxzone", detail: "Transition", kind: .rox, target: roxTarget))
                    continue
                }
                // 1.2.7: 휴식 — 회색 구간, 목표 없음(재기만), 최고 기록에 안 섞임
                if it.isRest {
                    o.append(Seg(icon: "rest", name: "Rest", detail: "", kind: .rox, target: 0))
                    continue
                }
                let d = it.detail(div)
                let key = SegKey.of(icon: it.icon, detail: d)
                // 최고 기록이 아직 없으면 0 (= 비교 안 함). 예전에는 기본 목표와 비교해서 헷갈렸음
                o.append(Seg(icon: it.icon, name: it.name(), detail: d, kind: it.icon == "run" ? .run : .st,
                             target: bests[key] ?? 0))
            }
        }
        return o
    }
}

enum SegKey {
    /// 러닝은 거리, 스테이션은 무게·거리까지 넣어 구분 (예: "sledPush|50M · 152KG")
    static func of(icon: String, detail: String) -> String { "\(icon)|\(detail)" }

    /// 최고 기록으로 써도 되는 시간인지 (너무 빠른 시험용 탭은 빼기)
    /// 러닝: 1KM 2:30 기준으로 거리 비례 · 스테이션: 30초 · 인터벌: 제외
    static func plausible(icon: String, detail: String, time: Int) -> Bool {
        if icon == "hiit" || icon == WKind.strengthIcon || icon == "roxzone" || icon == "rest" { return false }
        if icon == "run" {
            let m = runMeters(detail)
            return Double(time) >= Double(Record.minRun) * m / 1000
        }
        return time >= Record.minStation
    }
}

// MARK: - 아이폰 → 워치

struct WatchContext: Codable {
    var settings: Settings
    var programs: [Program]
    var friend: Friend?
    var simBest: [Int]?           // 최고 Full Simulation 16구간
    var simBestTotal: Int?
    var segBests: [String: Int]   // 트레이닝 구간별 최고
    var pftBest: [Int]? = nil     // 최고 PFT 6구간 (예전 저장 파일엔 없음)
    var pftBestTotal: Int? = nil
    var simLast: [Int]? = nil     // 가장 최근 Full Simulation 16구간 ("Compare with: Last" 일 때 목표)
    /// 빌드 27: 더블 계획 (번갈아 하기). 예전 저장 파일엔 없음 — 워치 화면의 doublesLine(for:plan:division:) 에 씀
    var doublesPlan: DoublesPlan? = nil
}

/// Full Simulation 을 할 때 구간 목표 16개와 비교 이름. Full Sim 화면의 "Compare with" 를 그대로 따름
/// (예전에는 친구 → 내 최고 → 기본값 순서라 "Goal" 을 골라도 목표가 쓰이지 않았음)
enum SimTarget {
    static func ok(_ a: [Int]?) -> [Int]? { (a?.count == 16) ? a : nil }

    /// cmp: goal / last / friend. 고른 기준의 기록이 없으면 마지막 기록 → 내 최고 → 기본값
    static func pick(cmp: String, goals: [Int], last: [Int]?, friend: [Int]?, friendFirst: String?,
                     best: [Int]?) -> (targets: [Int], word: String) {
        if cmp == "goal" { return (ok(goals) ?? Defaults.goals, "VS GOAL") }
        if cmp == "friend", let f = ok(friend) {
            let n: String = (friendFirst ?? "").uppercased()
            return (f, n.isEmpty ? "VS FRIEND" : "VS " + n)
        }
        if let l = ok(last) { return (l, "VS LAST") }
        if let b = ok(best) { return (b, "VS BEST") }
        return (SeqBuilder.defaultTargets16, "VS BEST")
    }
}

enum SyncKey {
    static let context = "ctx"
    static let record = "record"
    static let quick = "quick"     // 워치에서 만든 Quick training → 아이폰
    static let calib = "calib"     // 98번: 아이폰 → 워치 "이 종목 보정 시작" (아이콘 키)
    static let calibDone = "calibDone"   // 98번: 워치 → 아이폰 보정 결과 {"icon": …, "tune": RepTune JSON}
}

enum JSONStore {
    static let enc: JSONEncoder = { let e = JSONEncoder(); e.dateEncodingStrategy = .iso8601; return e }()
    static let dec: JSONDecoder = { let d = JSONDecoder(); d.dateDecodingStrategy = .iso8601; return d }()
    static func url(_ n: String) -> URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent(n)
    }
    static func save<T: Encodable>(_ v: T, _ n: String) {
        if let d = try? enc.encode(v) { try? d.write(to: url(n), options: .atomic) }
    }
    static func load<T: Decodable>(_ t: T.Type, _ n: String) -> T? {
        guard let d = try? Data(contentsOf: url(n)) else { return nil }
        return try? dec.decode(t, from: d)
    }
}

// MARK: - 운동 예약 (달력 · 미리 알림)

enum PlanReminder: String, Codable, CaseIterable, Identifiable {
    case none, hourBefore, dayBefore, weekBefore
    var id: String { rawValue }
    var label: String {
        switch self {
        case .none: return "None"
        case .hourBefore: return "1 hour before"
        case .dayBefore: return "Day before (8:00 PM)"
        case .weekBefore: return "Week before"
        }
    }
    var short: String {
        switch self {
        case .none: return ""
        case .hourBefore: return "1 hour before"
        case .dayBefore: return "Day before"
        case .weekBefore: return "Week before"
        }
    }
}

/// 달력에 예약한 운동. 레이스는 등록한 대회(settings.event)가 자동으로 달력에 뜨므로 여기엔 training / sim만.
struct PlannedWorkout: Codable, Hashable, Identifiable {
    var id = UUID()
    var mode: Mode                 // .training / .sim (.race는 대회 알림용으로만)
    var programId: String? = nil   // 트레이닝이면 프로그램 id
    var title: String              // 표시 이름 (프로그램 이름 / Full Simulation)
    var date: Date                 // 날짜 + 시간
    var reminder: PlanReminder = .dayBefore
}

extension Mode {
    /// 달력 점 색: 트레이닝 노랑 · PFT 보라 · 풀시뮬 하늘색 · 레이스 주황
    var calendarHex: UInt32 {
        switch self {
        case .training: return Appear.light ? 0xD1AC00 : 0xFFE600   // 1.2.9: 라이트 모드에선 흰 바탕에 보이게 진하게
        case .pft: return 0xBF5AF2
        case .sim: return 0x64D2FF
        case .race: return 0xFF9F0A
        }
    }
}


// MARK: - 이상한 기록 (미완료 · 확인 필요) — PB·최고 기록에서 뺌

enum RecordFlag: String {
    case incomplete     // 끝까지 안 하고 End
    case check          // 말이 안 되게 빠름 (세계기록보다 훨씬 빠르거나 탭 실수)
    case skipped        // 1.2.2: 구간을 건너뜀 (1~2개) — 정상 기록이지만 PB · 순위 · 배지에선 빠짐
    case partial        // 1.2.2: 3개 이상 건너뜀 → "부분 시뮬"

    var label: String {
        switch self {
        case .incomplete: return "Incomplete"
        case .check: return "Check"
        case .skipped: return "Skipped"
        case .partial: return "Partial"
        }
    }
}

extension Record {
    /// 횟수가 기록된 종목만 (스키 → 로잉 → 월볼 순서). 운동에 없거나 아이폰으로 기록했으면 빈 목록
    var repSummaries: [RepSummary] {
        var out: [RepSummary] = []
        for k in ["skiErg", "row", "wallBalls"] {
            let ss: [SegResult] = segs.filter { $0.icon == k && ($0.reps ?? 0) > 0 }
            if ss.isEmpty { continue }
            let c: Int = ss.map { $0.reps ?? 0 }.reduce(0, +)
            let t: Int = ss.map(\.time).reduce(0, +)
            out.append(RepSummary(icon: k, count: c, seconds: t))
        }
        return out
    }
}

extension Record {
    /// 개인 50분, 더블 45분보다 빠르면 확인 필요 (세계기록: Pro 남 51:59, 더블 Pro 남 47:41 — 2026)
    static let minSolo: Int = 50 * 60
    static let minDoubles: Int = 45 * 60
    /// 1km 런 2:30, 스테이션 30초보다 빠르면 확인 필요
    static let minRun: Int = 150
    /// 1.2.5: 레이스 러닝 1개 (대회장 러닝이 짧을 수 있음)
    static let minRaceRun: Int = 90
    static let minStation: Int = 30
    static let minPFT: Int = 10 * 60
    static let minPFTStation: Int = 15

    var isDoubles: Bool { division.lowercased().hasPrefix("doubles") || division.hasPrefix("dbl") }

    /// 끝까지 했는지 (예전 기록: Full Sim·Race 는 16구간이 다 있으면 끝까지 한 것으로 봄)
    var isComplete: Bool {
        if let complete { return complete }
        if mode == .pft { return pftSplits != nil }
        return mode == .training ? true : splits16 != nil
    }

    /// 1.2.2: 건너뛴 구간 수 (Roxzone 제외)
    var skippedCount: Int { segs.filter { $0.isSkipped && $0.kind != .rox }.count }
    var hasSkipped: Bool { skippedCount > 0 }
    /// 3개 이상 건너뛰면 "부분 시뮬"
    static let partialSkips: Int = 3

    /// nil = 정상
    var flag: RecordFlag? {
        if !isComplete { return .incomplete }
        // 1.2.2: 건너뛴 구간이 있으면 "너무 빠름" 검사 대신 건너뜀 표시 (시간 0 인 구간이 있어도 정상 기록)
        if hasSkipped { return skippedCount >= Self.partialSkips ? .partial : .skipped }
        guard mode != .training else { return nil }
        if mode == .pft {
            // PFT: 전체 10분, 러닝 2:30, 그 외 15초보다 빠르면 확인 필요
            if total < Self.minPFT { return .check }
            for s in segs {
                if s.kind == .run && s.time < Self.minRun { return .check }
                if s.kind == .st && s.time < Self.minPFTStation { return .check }
            }
            return nil
        }
        if total < (isDoubles ? Self.minDoubles : Self.minSolo) { return .check }
        // 1.2.5: 공식 기록은 공식 계측을 믿고 구간 검사 안 함 (서울처럼 러닝 1 이 한 바퀴뿐인 대회)
        if official != nil { return nil }
        // 1.2.5: 레이스는 대회장마다 러닝 거리가 달라서 러닝 1개 기준을 1:30 으로
        let minRun: Int = mode == .race ? Self.minRaceRun : Self.minRun
        for s in segs {
            if s.kind == .run && s.time < minRun { return .check }
            if s.kind == .st && s.time < Self.minStation { return .check }
        }
        return nil
    }

    /// PB·최고 기록·비교 기준에 넣어도 되는 기록인지
    var counts: Bool { flag == nil }
}

// MARK: - 1.2.5 · 최대 심박: 한 번만 튀는 값은 빼기

enum HRStat {
    /// 앞뒤 2개(5초 간격 점)의 가운데 값보다 10 넘게 높이 튄 점 하나는 최대에서 뺌 (손목 센서가 잠깐 튀는 것)
    static func robustMax(_ b: [Int]) -> Int {
        guard b.count >= 3 else { return b.max() ?? 0 }
        var best: Int = 0
        for i in b.indices {
            let nb: [Int] = (max(0, i - 2)...min(b.count - 1, i + 2)).filter { $0 != i }.map { b[$0] }.sorted()
            let mid: Int = nb[nb.count / 2]
            if b[i] - mid > 10 { continue }
            best = max(best, b[i])
        }
        return best > 0 ? best : (b.max() ?? 0)
    }
}

// MARK: - 1.2.5 · 실내 러닝 거리 고치기 (러닝머신에 나온 거리로)

extension Record {
    /// 러닝 구간 거리 합 (m) — 워치가 잰 값, 없으면 계획 거리
    var runMetersTotal: Double {
        segs.filter { $0.kind == .run }.reduce(0) { $0 + ($1.dist ?? runMeters($1.detail)) }
    }

    /// 러닝 기록의 거리를 meters 로 고쳐서 1 km 구간을 다시 나눔 (시간 · 총시간은 그대로, 구간 심박은 그 시간의 평균).
    /// 러닝 카드(자유 · 거리 러닝)만. 거리가 너무 작거나 크면 nil
    func withRunDistance(_ meters: Double) -> Record? {
        guard isRunKind else { return nil }
        let runs: [SegResult] = segs.filter { $0.kind == .run }
        let measured: Double = runMetersTotal
        guard !runs.isEmpty, measured > 0, meters >= 100, meters <= measured * 3 else { return nil }
        let f: Double = meters / measured
        // 구간 끝마다 (누적 거리, 누적 시간)
        var pts: [(d: Double, t: Double)] = [(0, 0)]
        var cd: Double = 0, ct: Double = 0
        for s in runs {
            cd += (s.dist ?? runMeters(s.detail)) * f
            ct += Double(s.time)
            pts.append((cd, ct))
        }
        func timeAt(_ d: Double) -> Double {
            for i in 1..<pts.count where d <= pts[i].d {
                let a = pts[i - 1], b = pts[i]
                return b.d > a.d ? a.t + (b.t - a.t) * (d - a.d) / (b.d - a.d) : b.t
            }
            return ct
        }
        let hrPts: [HRPoint] = hr.sorted { $0.t < $1.t }
        func avgHR(_ t0: Int, _ t1: Int) -> Int? {
            let b: [Int] = hrPts.filter { $0.t >= t0 && $0.t <= t1 }.map(\.b)
            return b.isEmpty ? nil : Int((Double(b.reduce(0, +)) / Double(b.count)).rounded())
        }
        let tpl: SegResult = runs[0]
        var out: [SegResult] = []
        var prevT: Int = 0
        var k: Int = 1
        while Double(k) * 1000 <= cd + 0.5 {
            let t: Int = Int(timeAt(Double(k) * 1000).rounded())
            out.append(SegResult(icon: tpl.icon, name: "KM \(k)", detail: "1KM", kind: .run, time: max(0, t - prevT), target: 0,
                                 hr: avgHR(prevT, t), dist: 1000))
            prevT = t
            k += 1
        }
        let rest: Double = cd - Double(k - 1) * 1000
        let restT: Int = Int(ct.rounded()) - prevT
        if rest >= 1 && restT > 0 {
            out.append(SegResult(icon: tpl.icon, name: "KM \(k)", detail: "1KM", kind: .run, time: restT, target: 0,
                                 hr: avgHR(prevT, Int(ct.rounded())), dist: (rest * 10).rounded() / 10))
        }
        var r: Record = self
        r.segs = out
        return r
    }
}

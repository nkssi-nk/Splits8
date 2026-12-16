import SwiftUI
import UIKit
import Observation
import StoreKit

@main
struct Splits8App: App {
    init() {
        Store.shared.activate()
        WatchMirror.shared.setUp()          // 52번: 워치가 운동을 아이폰에 같이 보여 줄 때
        if Demo.enabled && CommandLine.arguments.contains("--mirror") {
            WatchMirror.shared.demoStart()
            Router.shared.scr = .watchLive
        }
        if Demo.enabled && CommandLine.arguments.contains("--widgets") { Router.shared.scr = .widgets }
        // 1.2.9 화면 확인: 라이트 모드로 찍기
        if Demo.enabled && CommandLine.arguments.contains("--light") { Store.shared.settings.light = true }
        // 빌드 24 화면 확인: 새 가입 흐름 (닉네임 1 / 5 → 프로필 2~5 / 5)
        if Demo.enabled && CommandLine.arguments.contains("--nickflow") {
            Router.shared.profileDotOffset = 1
            Router.shared.scr = .nick
        }
        if Demo.enabled && CommandLine.arguments.contains("--profile") {
            Router.shared.startProfile(next: .home, offset: 1)
        }
        if Demo.enabled, let a = CommandLine.arguments.first(where: { $0.hasPrefix("--finish=") }) {
            let kind = String(a.dropFirst("--finish=".count))
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { Demo.showFinish(kind) }
        }
    }
    var body: some Scene {
        WindowGroup {
            LaunchGate {
                // 1.2.9 라이트 모드: 설정이 바뀌면 화면 전체를 다시 그림 (C 의 색이 모드를 따라 바뀜)
                PhoneRoot().id(Store.shared.settings.light)
            }
            // 링크로 받은 트레이닝 (splits8://t?d=…)
            .onOpenURL { Router.shared.handle(url: $0) }
            .preferredColorScheme(Store.shared.settings.light ? .light : .dark)
            .tint(C.accent)
        }
    }
}

/// 앱을 새로 켤 때마다(백그라운드에서 돌아올 때는 제외) 가운데 로고를 잠깐 보여 줍니다.
struct LaunchGate<Content: View>: View {
    @ViewBuilder var content: Content
    @State private var show = !CommandLine.arguments.contains("--demo") || CommandLine.arguments.contains("--launch")

    var body: some View {
        ZStack {
            content
            if show {
                LaunchLogoView()
                    .transition(.opacity)
                    .zIndex(1)
            }
        }
        .task {
            guard show else { return }
            // 1.2.9: 1초 넘지 않게 (보이는 시간 0.75초 + 사라짐 0.25초)
            try? await Task.sleep(nanoseconds: 750_000_000)
            withAnimation(.easeOut(duration: 0.25)) { show = false }
        }
    }
}

enum Scr: String {
    case splash, ob1, ob2, ob3
    case home, training, builder, sim, race, settings
    case setHr, setDiv, setRun, setGoals, setEvent, friends
    case setWorkout, setCalib   // 98번(빌드 28): 설정 › 운동 · 측정 · 종목 보정
    case auth, code, nick, findEvent, account
    case profileSetup       // 빌드 23: 가입 프로필 (성별 · 키/몸무게 · 태어난 해 · 대회 경험) — ProfileViews.swift
    case detail, share
    case phoneLive          // 워치 없이 아이폰으로 기록 (PhoneLiveView)
    case watchLive          // 워치 운동을 아이폰에서 같이 보기 (52번 · WatchLiveView)
    case widgets            // 화면 확인용: 위젯 · 잠금 화면 미리보기 (--demo 에서만)
}

/// 링크로 받은 교대 계획 (보낸 사람 입장의 계획 + 보낸 사람 닉네임)
struct IncomingDoubles: Identifiable {
    let id = UUID()
    var plan: DoublesPlan
    var sender: String?
}

/// 운동 예약 시트 요청 (달력 날짜 / 홈 UPCOMING 에서 엶)
struct PlanRequest: Equatable {
    var date: Date
    var mode: Mode                     // .training 또는 .sim (기본 선택)
    var existing: PlannedWorkout? = nil
}

/// 아이폰으로 기록 시작 요청
/// HIIT · 러닝 설정 시트 (새로 만들기 / 저장된 것 편집)
struct BonusRequest: Identifiable, Equatable {
    let id = UUID()
    var kind: String            // "hiit" / "run" / 18번: "interval" · "tabata" · "emom" · "amrap" · "strength"
    var existing: Program? = nil
}

struct PhoneRunRequest: Equatable {
    var mode: Mode
    var program: Program? = nil        // 트레이닝이면 프로그램
    var from: Scr = .home              // 끝나면 / 취소하면 돌아갈 화면
    /// 빌드 24: 앱이 꺼졌다 켜졌을 때 저장해 둔 기록 이어 받기 (phone_run.json)
    var resume: Bool = false
}

/// 화면 이동 (시안의 screen 상태와 같은 구조)
@Observable
final class Router {
    static let shared = Router()
    var scr: Scr = Router.launchResume != nil ? .phoneLive : (Store.shared.settings.hasOnboarded ? .home : .splash)
    var detail: Record?
    var detailFrom: Scr = .race
    /// Division · 심박 화면을 어디서 열었는지 (돌아갈 곳)
    var subFrom: Scr = .account
    /// 98번: 설정 › 운동 · 측정 에서 고른 보정 종목 (skiErg · row · wallBalls)
    var calibIcon: String = "wallBalls"
    var setDivFrom: Scr { get { subFrom } set { subFrom = newValue } }
    /// Friends 화면을 어디서 열었는지: 홈의 순위표(+ Add friends) 또는 설정
    var friendsFrom: Scr = .settings

    // 링크로 받은 트레이닝 (nil 이면 닫힘) · 읽을 수 없는 링크 · 5개가 꽉 참
    var incoming: Program? = nil
    var linkError = false
    var linkFull = false

    // 빌드 27: 링크로 받은 교대 계획 (보낸 사람 입장 그대로 · nil 이면 닫힘) · 읽을 수 없는 더블 링크
    var incomingDoubles: IncomingDoubles? = nil
    var dblLinkError = false
    /// 1.2.1: 내가 보낸 교대 계획 링크를 내 폰에서 열었을 때 (받으면 파트너가 나 자신이 되므로 받지 않음)
    var dblOwnLink = false

    /// splits8://t?d=… (트레이닝) · splits8://d?d=… (교대 계획) 로 앱이 열렸을 때. 우리 링크가 아니면 아무것도 안 함
    func handle(url: URL) {
        // 교대 계획: splits8://d?d=d1.…  또는  https://…/t.html#d1.…
        let isDoubles: Bool = (url.scheme?.lowercased() == ProgramLink.scheme && url.host?.lowercased() == DoublesLink.host)
            || (url.fragment?.hasPrefix(DoublesLink.prefix) ?? false)
        if isDoubles {
            guard let token = DoublesLink.token(from: url), let got = DoublesLink.read(token) else {
                dblLinkError = true
                return
            }
            // 1.2.1: 보낸 사람이 나면 받지 않음 (파트너 = 나 자신이 되고 순서가 뒤집히는 사고 막기)
            if let me = Store.shared.settings.nickname, let s = got.sender,
               me.caseInsensitiveCompare(s) == .orderedSame {
                dblOwnLink = true
                return
            }
            incomingDoubles = IncomingDoubles(plan: got.plan, sender: got.sender)
            return
        }
        guard url.scheme?.lowercased() == ProgramLink.scheme, url.host?.lowercased() == "t" else { return }
        guard let token = ProgramLink.token(from: url), let p = ProgramLink.program(from: token) else {
            linkError = true
            return
        }
        incoming = p
    }

    /// 받은 교대 계획을 내 계획으로 저장 (확인창에서 받기를 눌렀을 때). 먼저 하는 사람을 바꾸고 파트너 = 보낸 사람
    func acceptIncomingDoubles(_ d: IncomingDoubles) {
        incomingDoubles = nil
        let store = Store.shared
        store.settings.doublesPlan = d.plan.swapped(sender: d.sender)
        // 처음 안내 화면 · 운동 중에는 화면을 옮기지 않음
        if store.settings.hasOnboarded && scr != .phoneLive && scr != .builder { go(.race) }
    }

    /// 받은 트레이닝을 내 목록에 더함 (확인창에서 Add 를 눌렀을 때)
    func addIncoming(_ p: Program) {
        incoming = nil
        let store = Store.shared
        guard store.programs.count < Program.freeLimit else {
            // 확인창이 닫힌 뒤에 띄움 (닫히는 중에 바로 띄우면 안 뜰 때가 있음)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { self.linkFull = true }
            return
        }
        store.save(p)
        // 처음 안내 화면 · 운동 중에는 화면을 옮기지 않음
        if store.settings.hasOnboarded && scr != .phoneLive && scr != .builder { go(.training) }
    }

    // 계정
    var authReturn: Scr = .training     // 가입 끝나면 돌아갈 화면
    /// 1.2.1: 첫 화면에서 "계정이 있어요"로 로그인한 사람 (질문 없이 워치 연결 → 홈, 백업 가져오기 안내)
    var returning = false
    var authMode = "signup"             // signup / signin
    var email = ""
    var code = ""
    var nickDraft = ""
    /// 빌드 23 가입 프로필: 시작 단계(1~4) · 끝나면 갈 화면 · 프로필 화면에서 한 항목만 고치는 중인지
    var profileStep = 1
    var profileNext: Scr = .home
    var profileEdit = false
    /// 빌드 24: 가입 단계 점 앞에 닉네임 단계가 있으면 1 (1 / 5 … 5 / 5)
    var profileDotOffset = 0

    // 대회 편집
    var evDraft: RaceEvent? = nil

    /// Test 탭에서 고른 쪽: "pft" / "sim" (다음에 켜도 그대로)
    var testTab: String = Router.savedTestTab {
        didSet { if !Demo.enabled { UserDefaults.standard.set(testTab, forKey: "test.tab") } }
    }
    private static var savedTestTab: String {
        if Demo.enabled { return "pft" }
        // 88번: 처음엔 Full Sim (예전에 PFT 를 골라 둔 사람은 그대로)
        return UserDefaults.standard.string(forKey: "test.tab") == "pft" ? "pft" : "sim"
    }
    /// Test 탭의 PFT / Full Sim 으로 바로 가기
    func goTest(_ tab: String) {
        testTab = tab == "sim" ? "sim" : "pft"
        go(.sim)
    }
    /// 그 기록 종류의 탭 화면으로
    func goMode(_ m: Mode) {
        switch m {
        case .training: go(.training)
        case .pft: goTest("pft")
        case .sim: goTest("sim")
        case .race: go(.race)
        }
    }

    // 운동 예약 시트 (nil 이면 닫힘)
    var planRequest: PlanRequest? = nil
    func openPlan(date: Date, mode: Mode = .training, existing: PlannedWorkout? = nil) {
        planRequest = PlanRequest(date: date, mode: mode, existing: existing)
    }

    // 운동 끝 카드 (51번): 지금 띄운 기록 · 앱이 뒤에 있을 때 도착해 기다리는 워치 기록
    var finish: Record? = nil
    var pendingFinish: Record? = nil
    /// 빌드 27: 마지막으로 띄운 운동 끝 카드의 기록 (카드를 닫은 뒤 앱 평가 요청을 볼 때 씀)
    @ObservationIgnored var finishShown: Record? = nil
    /// 빌드 27: 앱을 열 때 받은 응원 · 친구 요청 알림 띠 (nil = 안 보임)
    var notice: AppNotice? = nil
    /// 4번: 홈 위에 띄울 새 버전 (nil = 안 보임)
    var updateVersion: String? = nil
    /// 16번: 친구를 숨긴 뒤 "Hidden · Undo" 띠 (nil = 안 보임)
    var hideUndo: HideUndo? = nil
    /// 17번: 목록 줄을 꾹 눌러 끄는 중 (그동안 스크롤 멈춤)
    var reordering = false
    /// 워치 운동을 아이폰에 같이 보여 주는 중 (52번)
    var liveMirror = false

    // 사진 크게 보기 (nil 이면 닫힘)
    var photoView: PhotoItem? = nil

    // HIIT · 러닝 설정 시트 (nil 이면 닫힘)
    var bonus: BonusRequest? = nil
    /// 18번: 트레이닝 만들기 — 종류 고르기 카드 시트
    var kindPicker = false

    // 아이폰으로 기록
    var phoneRun: PhoneRunRequest? = Router.launchResume

    /// 빌드 24: 아이폰으로 기록하던 중 앱이 꺼졌으면, 켤 때 그 기록 화면으로 바로
    static let launchResume: PhoneRunRequest? = {
        guard !Demo.enabled, Store.shared.settings.hasOnboarded, let s = PhoneRunEngine.pendingSnapshot() else { return nil }
        return PhoneRunRequest(mode: s.mode, program: nil, from: Scr(rawValue: s.from) ?? .home, resume: true)
    }()

    func startOnPhone(_ mode: Mode, program: Program? = nil) {
        phoneRun = PhoneRunRequest(mode: mode, program: program, from: scr)
        go(.phoneLive)
    }

    // 만들기 화면
    var editId: String?
    var draftSeq: [ProgItem] = []
    var draftName = ""
    var draftSets = 1
    var saveOpen = false

    /// 지금 화면의 "뒤로" 동작 (‹ 버튼이 화면에 뜰 때 등록) — 왼쪽 끝에서 밀어 뒤로 가기에 씀
    var backAction: (() -> Void)?

    func go(_ s: Scr) {
        guard s != scr else { return }
        backAction = nil
        TabBarScroll.shared.reset()
        withAnimation(.easeInOut(duration: 0.25)) { scr = s }
    }

    func newTraining() {
        editId = nil; draftName = ""; draftSets = 1
        // 기본: HYROX 한 바퀴 16구간 (Run 1KM + 스테이션 8개 순서대로) — 한 세트 최대 16
        let hyrox: [ProgItem] = Station.all.flatMap { [ProgItem(icon: "run", run: "1KM"), ProgItem(icon: $0.key)] }
        draftSeq = Array(hyrox.prefix(BuilderView.maxSeq))
        go(.builder)
    }
    func edit(_ p: Program) {
        editId = p.id; draftName = p.name; draftSets = p.sets; draftSeq = p.seq
        go(.builder)
    }
    /// 만들기 화면 Cancel
    func cancelDraft() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        editId = nil
        saveOpen = false
        scr = .builder            // 혹시 화면 상태가 어긋나 있어도 반드시 트레이닝으로 돌아가게
        go(.training)
    }
    /// 만들기 화면 Save: 바로 저장. 이름이 비면 "Training N"
    func saveDraft() {
        guard !draftSeq.isEmpty else { return }
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        let store = Store.shared
        let typed = draftName.trimmingCharacters(in: .whitespaces)
        let name = typed.isEmpty ? String(localized: "Training \(store.programs.count + 1)") : typed
        let old = store.programs.first { $0.id == editId }
        let p = Program(id: editId ?? "u\(Int(Date().timeIntervalSince1970))", name: name, sets: draftSets,
                        seq: draftSeq, meta: nil, quick: old?.quick ?? false)
        store.save(p)
        saveOpen = false
        editId = nil
        draftName = ""
        scr = .builder
        go(.training)
    }
    func open(_ r: Record, from: Scr) {
        detail = r; detailFrom = from; go(.detail)
    }
    func sub(_ s: Scr, from: Scr) { subFrom = from; go(s) }
    func toAuth(from: Scr, mode: String = "signup") {
        authReturn = from; authMode = mode; code = ""; nickDraft = ""; go(.auth)
    }
    var subBackLabel: String {
        switch subFrom {
        case .setEvent: return "Race event"
        case .ob1, .ob2: return "Back"
        case .settings: return "Settings"
        case .race: return "Race"
        case .sim: return "Full Sim"
        case .home: return "Home"
        case .setWorkout: return "Workout & tracking"
        default: return "Profile"
        }
    }

    // MARK: 위 고정 바 (시안 homeVals: bar · titles · backs)

    /// 고정 바 제목
    var barTitle: String {
        switch scr {
        case .home: return "Home"
        case .training: return "Training"
        case .sim: return "Test"
        case .race: return "Race"
        case .settings: return "Settings"
        case .findEvent: return "Find event"
        case .account: return "Profile"
        case .setHr: return "Max heart rate"
        case .setGoals: return "Split goals"
        case .setDiv: return "Division"
        case .setRun: return "Running"
        case .setWorkout: return "Workout & tracking"
        case .setCalib: return "Calibrate"
        case .friends: return "Friends"
        default: return ""
        }
    }
    /// 고정 바 왼쪽 뒤로 (없으면 SPLITS8 워드마크)
    var barBack: (label: String, action: () -> Void)? {
        switch scr {
        case .findEvent: return ("Race event", { self.go(.setEvent) })
        case .account, .setWorkout: return ("Settings", { self.go(.settings) })
        case .setRun, .setCalib: return ("Workout & tracking", { self.go(.setWorkout) })
        case .setGoals:
            // 87번: Full Sim 에서 들어왔으면 Full Sim 으로
            if subFrom == .sim { return ("Full Sim", { self.goTest("sim") }) }
            return ("Race", { self.go(.race) })
        case .friends:
            let home: Bool = friendsFrom == .home
            return (home ? "Home" : "Settings", { self.go(home ? .home : .settings) })
        case .setDiv, .setHr:
            let to = subFrom == scr ? Scr.account : subFrom
            return (subBackLabel, { self.go(to) })
        default: return nil
        }
    }
}

// MARK: - 링크로 받은 트레이닝 확인창

/// "이 트레이닝을 추가할까요?" · 읽을 수 없는 링크 · 5개가 꽉 찼을 때
struct IncomingTrainingAlerts: ViewModifier {
    @Bindable var r = Router.shared

    func body(content: Content) -> some View {
        content
            .alert("Add this training?", isPresented: Binding(get: { r.incoming != nil }, set: { if !$0 { r.incoming = nil } }),
                   presenting: r.incoming) { p in
                Button("Add") { r.addIncoming(p) }
                Button("Cancel", role: .cancel) { r.incoming = nil }
            } message: { p in
                Text(IncomingTrainingAlerts.summary(p))
            }
            .alert(IncomingTrainingAlerts.doublesTitle(r.incomingDoubles),
                   isPresented: Binding(get: { r.incomingDoubles != nil }, set: { if !$0 { r.incomingDoubles = nil } }),
                   presenting: r.incomingDoubles) { d in
                Button("Get plan") { r.acceptIncomingDoubles(d) }
                Button("Cancel", role: .cancel) { r.incomingDoubles = nil }
            } message: { _ in
                Text("Your swap plan will be replaced. Who goes first is swapped so it fits you.")
            }
            .alert("This is your own swap plan", isPresented: $r.dblOwnLink) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("You sent this link. Send it to your partner instead.")
            }
            .alert("This swap plan link can't be read", isPresented: $r.dblLinkError) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("The link may be cut off. Ask for it again.")
            }
            .alert("This training link can't be read", isPresented: $r.linkError) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("The link may be cut off. Ask for it again.")
            }
            .alert("You can save up to \(Program.freeLimit) trainings", isPresented: $r.linkFull) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("Delete one to make a new training.")
            }
    }

    /// "가테부님의 교대 계획을 받을까요?"
    static func doublesTitle(_ d: IncomingDoubles?) -> String {
        let n: String = d?.sender ?? ""
        if n.isEmpty { return "Get this swap plan?".l10n }
        return String(format: "Get %@'s swap plan?".l10n, n)
    }

    /// "Leg day\n8 segments × 2 sets"
    static func summary(_ p: Program) -> String {
        p.name + "\n" + String(localized: "\(p.seq.count) segments × \(p.sets) sets")
    }
}

// MARK: - 화면별 배경 빛

/// 배경 빛 자리를 앱을 켤 때마다 조금씩 다르게 (좌우 · 위아래 · 크기). 화면 확인용(--demo)에서는 늘 같은 자리
enum GlowDrift {
    static let dx: CGFloat = Demo.enabled ? 0 : CGFloat.random(in: -0.22...0.22)
    static let dy: CGFloat = Demo.enabled ? 0 : CGFloat.random(in: -0.03...0.07)
    static let scale: CGFloat = Demo.enabled ? 1 : CGFloat.random(in: 0.94...1.10)
}

extension Scr {
    /// 화면 배경 빛 (자리는 켤 때마다 조금 다름 — GlowDrift)
    var ambient: Ambient {
        var a: Ambient = baseAmbient
        if a == Ambient.none || a.linear { return a }
        a.cx += GlowDrift.dx
        a.cy += GlowDrift.dy
        a.rx *= GlowDrift.scale
        return a
    }

    var baseAmbient: Ambient {
        switch self {
        case .training: return .y(0.26, 1.2, 0.5, 0.5, 0)
        case .home: return .y(0.24, 1.3, 0.55, 0.5, 0)
        case .ob1: return .y(0.24, 1.2, 0.55, 0.5, 0)
        case .ob2: return Ambient(hex: 0xFF453A, alpha: 0.18, rx: 1.2, ry: 0.55, cx: 0.5, cy: 0.3)
        case .ob3: return Ambient(hex: 0x30D158, alpha: 0.16, rx: 1.2, ry: 0.55, cx: 0.5, cy: 0.3)
        case .builder: return .y(0.20, 1.1, 0.55, 0.5, 0.08)
        case .sim: return .y(0.20, 1.3, 0.55, 0.5, 0.3)
        case .race: return .y(0.28, 1.3, 0.55, 0.5, 1.0)
        case .settings: return Ambient(hex: 0xFFFFFF, alpha: 0.10, rx: 1.2, ry: 0.5, cx: 0.5, cy: 0)
        case .setHr: return Ambient(hex: 0xFF453A, alpha: 0.20, rx: 1.2, ry: 0.55, cx: 0.5, cy: 0.2)
        case .setGoals: return .y(0.18, 1.2, 0.55, 0.5, 0.4)
        case .setDiv: return .y(0.18, 1.2, 0.55, 0.5, 0.2)
        case .setRun: return Ambient(hex: 0x0A84FF, alpha: 0.20, rx: 1.2, ry: 0.55, cx: 0.5, cy: 0.2)
        case .setWorkout, .setCalib: return .y(0.18, 1.2, 0.55, 0.5, 0.2)
        case .setEvent: return .y(0.22, 1.2, 0.55, 0.5, 0.2)
        case .friends: return Ambient(hex: 0x30D158, alpha: 0.16, rx: 1.2, ry: 0.55, cx: 0.5, cy: 0.2)
        case .detail: return .y(0.24, 1.3, 0.5, 0.5, 0.1)
        case .share: return .y(0.14, 1.2, 0.55, 0.5, 0.5)
        case .auth: return .y(0.22, 1.2, 0.55, 0.5, 0)
        case .code: return .y(0.18, 1.2, 0.55, 0.5, 0.2)
        case .nick: return Ambient(hex: 0x30D158, alpha: 0.14, rx: 1.2, ry: 0.55, cx: 0.5, cy: 0.2)
        case .profileSetup: return .y(0.20, 1.2, 0.55, 0.5, 0.2)
        case .findEvent: return .y(0.22, 1.3, 0.5, 0.5, 0)
        case .account: return .y(0.18, 1.2, 0.5, 0.5, 0)
        case .splash: return .none
        case .phoneLive: return .y(0.18, 1.3, 0.5, 0.5, 0)
        case .watchLive, .widgets: return .none
        }
    }

    var tab: Scr? {
        switch self {
        case .home: return .home
        case .training, .builder: return .training
        case .sim: return .sim
        case .setGoals: return Router.shared.subFrom == .sim ? .sim : .race
        case .race, .setEvent, .findEvent: return .race
        case .friends: return Router.shared.friendsFrom == .home ? .home : .settings
        case .settings, .setHr, .setDiv, .setRun, .account, .setWorkout, .setCalib: return .settings
        default: return nil
        }
    }

    var showsTabs: Bool {
        [.home, .training, .sim, .race, .settings, .findEvent, .account, .setHr, .setGoals, .setDiv, .setRun, .setEvent, .friends, .setWorkout, .setCalib].contains(self)
    }
    /// 화면 자체 머리줄(Cancel · 제목 · Save)을 맨 위에 고정하는 화면
    var pinsNav: Bool { self == .builder }
    /// 위 고정 바 (44pt, 반투명 검정 + 흐림, 스크롤해도 제자리)
    var showsBar: Bool {
        [.home, .training, .sim, .race, .settings, .findEvent, .account, .setHr, .setGoals, .setDiv, .setRun, .friends, .setWorkout, .setCalib].contains(self)
    }
}

// MARK: - 루트

struct PhoneRoot: View {
    let r = Router.shared
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.requestReview) private var requestReview
    @State private var edgeDrag: CGFloat = 0

    /// 왼쪽 끝에서 밀어 뒤로: 화면 안 ‹/Cancel 이 등록한 동작, 없으면 고정 바의 뒤로
    private var edgeBack: (() -> Void)? { r.backAction ?? r.barBack?.action }

    var body: some View {
        let theme: GlowTheme = Store.shared.settings.glow
        return ZStack {
            C.bg.ignoresSafeArea()
            ZStack {
                ForEach([r.scr], id: \.self) { s in
                    // 테마(배경 빛 색)가 바뀌면 다시 그려 서서히 바뀜
                    AmbientLayer(a: s.ambient).id(theme).transition(.opacity)
                }
            }
            .animation(.easeInOut(duration: 0.5), value: r.scr)
            .animation(.easeInOut(duration: 0.5), value: theme)

            // 나가는 화면은 바로 없앰 (사라지는 중인 화면이 남아 터치를 가로막지 않게), 들어오는 화면만 부드럽게
            screen
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .transition(.asymmetric(insertion: .opacity, removal: .identity))
                .id(r.scr)
                .offset(x: edgeDrag)

            // 상태바 뒤 검은 그라데이션 (시안: linear-gradient(#000 60%, transparent), 54px)
            // 1.2.7: 운동 중 화면(폰 · 워치 같이 보기)은 바탕색이 위까지 이어지게 빼 둠 (시안과 같게)
            if r.scr != .splash && r.scr != .phoneLive && r.scr != .watchLive {
                GeometryReader { g in
                    LinearGradient(stops: [.init(color: C.bg, location: 0.6), .init(color: C.bg.opacity(0), location: 1)],
                                   startPoint: .top, endPoint: .bottom)
                        .frame(height: g.safeAreaInsets.top)
                        .ignoresSafeArea(edges: .top)
                        .allowsHitTesting(false)
                }
            }

            if r.scr.showsBar { TopBar8().transition(.identity) }

            // 아이폰처럼 화면 왼쪽 끝에서 오른쪽으로 밀면 뒤로.
            // SwiftUI 제스처는 스크롤 화면이 터치를 먼저 가져가서 안 먹었음 → UIKit 화면 가장자리 제스처로 교체
            // (다른 스크롤 제스처들이 이 제스처가 실패할 때까지 기다리게 해서 가장자리 밀기가 항상 우선)
            EdgeSwipeBack(
                enabled: edgeBack != nil && !r.saveOpen && r.photoView == nil,
                onChanged: { dx in edgeDrag = max(0, dx) * 0.6 },
                onEnded: { dx, vx in
                    let go: Bool = dx > 80 || (dx > 30 && vx > 500)
                    if go, let back = edgeBack {
                        edgeDrag = 0
                        back()
                    } else {
                        withAnimation(.snappy(duration: 0.25)) { edgeDrag = 0 }
                    }
                }
            )
            .frame(width: 0, height: 0)
            .allowsHitTesting(false)

            if r.scr.showsTabs {
                // 탭 바 뒤로 지나가는 내용이 탭 글자와 겹쳐도 읽히게: 화면 맨 아래 띠가 아래로 갈수록 살짝 어두워짐
                TabFade()
                    .frame(maxHeight: .infinity, alignment: .bottom)
                    .ignoresSafeArea(edges: .bottom)
                TabBar8()
                    .frame(maxHeight: .infinity, alignment: .bottom)
                    .padding(.horizontal, 20)
                    .padding(.bottom, 26)
                    .ignoresSafeArea(edges: .bottom)
            }

            // 만들기 화면 Cancel · Save: 스크롤해도 맨 위에 고정, 다른 것에 가리지 않게 맨 앞에
            if r.scr.pinsNav {
                BuilderBar()
                    .transition(.identity)
                    .zIndex(5)
            }

            if r.saveOpen { SaveSheet() }

            // 빌드 27: 받은 응원 · 친구 요청 알림 띠 (누르면 친구 화면)
            if let n = r.notice {
                NoticeBanner(text: n.text) { r.openNotice() }
                    .padding(.horizontal, 16)
                    .padding(.top, 50)
                    .frame(maxHeight: .infinity, alignment: .top)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .zIndex(8)
            }

            // 16번: 친구 숨긴 뒤 되돌리기 띠 (탭 바 위)
            if let u = r.hideUndo {
                HideUndoBanner { r.undoHide(u) }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 104)
                    .frame(maxHeight: .infinity, alignment: .bottom)
                    .ignoresSafeArea(edges: .bottom)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .zIndex(8)
            }

            if let p = r.photoView {
                PhotoViewer(item: p)
                    .transition(.opacity)
                    .zIndex(10)
            }
        }
        .animation(.easeOut(duration: 0.2), value: r.photoView)
        .sheet(isPresented: Binding(get: { r.kindPicker }, set: { r.kindPicker = $0 })) {
            KindPickerSheet()
                .presentationDetents([.large])
                .presentationBackground(C.ad(0x1C1C1E))
                .preferredColorScheme(Appear.light ? .light : .dark)
        }
        .sheet(item: Binding(get: { r.bonus }, set: { r.bonus = $0 })) { req in
            BonusSheet(req: req)
                .presentationDetents([.medium, .large])
                .presentationBackground(C.ad(0x1C1C1E))
                .preferredColorScheme(Appear.light ? .light : .dark)
        }
        .sheet(isPresented: Binding(get: { r.planRequest != nil }, set: { if !$0 { r.planRequest = nil } })) {
            if let req = r.planRequest {
                PlanSheet(request: req)
                    .presentationDetents([.large])
                    .presentationBackground(C.ad(0x1C1C1E))
                    .preferredColorScheme(Appear.light ? .light : .dark)
            }
        }
        .sheet(item: Binding(get: { r.finish }, set: { r.finish = $0 }), onDismiss: askReviewAfterFinish) { rec in
            FinishSheet(rec: rec)
                .onAppear { r.finishShown = rec }
                .presentationDetents([.height(440), .large])
                .presentationDragIndicator(.visible)
                .presentationBackground(C.ad(0x1C1C1E))
                .preferredColorScheme(Appear.light ? .light : .dark)
        }
        .onChange(of: scenePhase) { _, p in
            if p == .active {
                WatchMirror.shared.appBecameActive()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { r.flushFinish() }
            }
        }
        .modifier(IncomingTrainingAlerts())
        // 빌드 23: 앱이 앞에 있는 동안 — 다른 기기 로그인 확인(3분마다) · 업데이트 뒤 프로필 한 번 묻기
        .task(id: scenePhase == .active) {
            guard scenePhase == .active, !Demo.enabled else { return }
            await Store.shared.checkDevice()
            await Store.shared.retryAvatarIfNeeded()   // 15번
            await Store.shared.retryUploadsIfNeeded()  // 1.2.2: 못 올린 기록 다시
            // 1.2.5: 안정 심박 (심박 영역을 애플워치처럼) — 바뀌었을 때만 저장 (워치로도 감)
            if Store.shared.settings.hasOnboarded, let rh = await HealthProfile.restingHR(), rh != Store.shared.settings.restHr {
                Store.shared.settings.restHr = rh
            }
            await r.askProfileIfNeeded()
            await r.checkNotice()
            await r.checkUpdate()   // 4번
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 180_000_000_000)
                if Task.isCancelled { break }
                await Store.shared.checkDevice()
            }
        }
        .alert("Signed out because this account signed in on another device.",
               isPresented: Binding(get: { Store.shared.signedOutElsewhere }, set: { Store.shared.signedOutElsewhere = $0 })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Your records stay on this iPhone. Sign in again to use friends and leaderboards here.")
        }
        // 15번: 사진 올리기 실패 안내
        .alert("Couldn't upload your photo",
               isPresented: Binding(get: { Store.shared.avatarUploadFailed }, set: { Store.shared.avatarUploadFailed = $0 })) {
            Button("Try again") { Store.shared.retryAvatarNow() }
            Button("Later", role: .cancel) {}
        } message: {
            Text("Friends still see your old photo. We'll try again next time you open the app.")
        }
    }

    /// 빌드 27: 운동 끝 카드를 닫은 뒤, 좋은 순간이면 0.6초 뒤 App Store 평가 요청 (버전당 한 번 · 60일 간격)
    private func askReviewAfterFinish() {
        guard let rec = r.finishShown else { return }
        r.finishShown = nil
        guard ReviewAsk.allowed, ReviewAsk.goodMoment(rec) else { return }
        let router: Router = r
        let ask: RequestReviewAction = requestReview
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 600_000_000)
            // 운동 중 · 공유 화면으로 넘어갔거나 다른 카드가 떠 있으면 다음 기회에
            guard UIApplication.shared.applicationState == .active, router.finish == nil, !router.liveMirror,
                  router.scr.showsTabs || router.scr == .detail else { return }
            ReviewAsk.markAsked()
            ask()
        }
    }

    @ViewBuilder private var screen: some View {
        switch r.scr {
        case .splash: SplashView()
        case .ob1: Onboarding1()
        case .ob2: Onboarding2()
        case .ob3: Onboarding3()
        case .home: Scroll8 { HomeView() }
        case .training: Scroll8 { TrainingView() }
        case .builder: Scroll8 { BuilderView() }
        case .sim: Scroll8 { TestView() }
        case .race: Scroll8 { RaceView() }
        case .settings: Scroll8 { SettingsView() }
        case .setHr: Scroll8 { SetHrView() }
        case .setDiv: Scroll8 { SetDivView() }
        case .setRun: Scroll8 { SetRunView() }
        case .setWorkout: Scroll8 { SetWorkoutView() }
        case .setCalib: Scroll8 { SetCalibView() }
        case .setGoals: Scroll8 { SetGoalsView() }
        case .setEvent: Scroll8 { SetEventView() }
        case .friends: Scroll8 { FriendsView() }
        case .auth: AuthView()
        case .code: CodeView()
        case .nick: NickView()
        case .profileSetup: ProfileSetupView()
        case .findEvent: Scroll8 { FindEventView() }
        case .account: Scroll8 { AccountView() }
        case .detail: Scroll8 { DetailView() }
        case .share: Scroll8(bottom: 40) { ShareView() }
        case .phoneLive: PhoneLiveView()
        case .watchLive: WatchLiveView()
        case .widgets: Scroll8(bottom: 40) { WidgetPreviewView() }
        }
    }
}

/// 세로 스크롤. 시안 padding: 위 106(고정 바 있음) / 58(없음) — 상태바 54 를 빼면 52 / 4, 아래 120 (탭바 자리)
struct Scroll8<Content: View>: View {
    var bottom: CGFloat = 120
    @ViewBuilder var content: Content
    var body: some View {
        ScrollView(showsIndicators: false) {
            content
                .padding(.top, (Router.shared.scr.showsBar || Router.shared.scr.pinsNav) ? 52 : 4)
                .padding(.bottom, bottom)
                .background(alignment: .top) {
                    GeometryReader { g in
                        Color.clear.preference(key: ScrollY8.self, value: -g.frame(in: .named("s8scroll")).minY)
                    }
                    .frame(height: 0)
                }
        }
        .coordinateSpace(name: "s8scroll")
        .onPreferenceChange(ScrollY8.self) { y in
            // iOS 18 부터는 아래 ScrollTrack 이 스크롤 위치를 직접 받음 (예전 방식은 새 스크롤 뷰에서 값이 안 들어왔음)
            if #available(iOS 18.0, *) { return }
            TabBarScroll.shared.update(y)
        }
        .modifier(ScrollTrack())
        .scrollDismissesKeyboard(.interactively)
        // 17번: 줄을 꾹 눌러 끄는 동안은 스크롤하지 않음
        .scrollDisabled(Router.shared.reordering)
    }
}

/// iOS 18+: 스크롤 위치(맨 위 = 0)와 "손가락으로 끄는 중인지"를 스크롤 뷰에서 직접 받아 탭 바 접기/펴기에 씀
private struct ScrollTrack: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 18.0, *) {
            content
                .onScrollGeometryChange(for: CGFloat.self) { g in
                    // 끝을 넘어 당겨진 만큼(고무줄처럼 늘어난 부분)은 세지 않음 — 짧은 화면에서 접혔다 펴지지 않게
                    let end: CGFloat = max(0, g.contentSize.height + g.contentInsets.top + g.contentInsets.bottom - g.containerSize.height)
                    return min(g.contentOffset.y + g.contentInsets.top, end)
                } action: { _, y in
                    TabBarScroll.shared.update(y)
                }
                .onScrollPhaseChange { _, phase in
                    TabBarScroll.shared.dragging(phase == .interacting)
                }
        } else {
            content
        }
    }
}

/// 스크롤 위치 (위로 얼마나 올라갔는지, pt)
struct ScrollY8: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = nextValue() }
}

/// 아래 탭 바 접기/펴기: 내용을 아래로 읽어 내려가면(손가락을 위로) 아이콘만, 다시 위로 분명히 되돌리면(손가락을 아래로) 글자까지 펼침.
/// 손가락으로 끄는 동안에만 방향을 읽음 — 손을 뗀 뒤의 미끄러짐과 끝에서 튕겨 돌아오는 움직임은 무시
/// (빌드 19: 그 움직임이 "위로 올림"으로 읽혀 접혔다가 스프링처럼 바로 펴졌음)
@Observable
final class TabBarScroll {
    static let shared = TabBarScroll()
    var compact = false
    @ObservationIgnored private var last: CGFloat = 0
    @ObservationIgnored private var now: CGFloat = 0
    /// iOS 18+ 에서 끄는 중인지 알려 주기 시작하면 true (그 전 OS 는 항상 방향을 읽음)
    @ObservationIgnored private var phaseAware = false
    @ObservationIgnored private var isDragging = false

    /// 접기: 아래로 8pt / 펴기: 위로 30pt 이상 되돌렸을 때만
    private static let foldBy: CGFloat = 8
    private static let unfoldBy: CGFloat = 30

    func dragging(_ on: Bool) {
        phaseAware = true
        if on && !isDragging { last = now }      // 끌기 시작한 자리부터 다시 잼
        // 손을 뗄 때 한 번 더 봄: 짧게 튕겨 올린 경우(손가락은 30pt 를 못 갔지만 위로 올리려던 것)에도 펼침
        if !on && isDragging && now >= 24 && now - last < -12 { set(false); last = now }
        isDragging = on
    }

    func update(_ y: CGFloat) {
        now = y
        if y < 24 {                       // 맨 위 근처에서는 항상 펼침
            set(false); last = y; return
        }
        if phaseAware && !isDragging { return }
        let d: CGFloat = y - last
        if d > Self.foldBy { set(true); last = y }             // 아래로 읽어 내려감 → 접기
        else if d < -Self.unfoldBy { set(false); last = y }    // 위로 분명히 되돌림 → 펼치기
    }
    func reset() { last = 0; now = 0; isDragging = false; set(false) }
    private func set(_ v: Bool) {
        guard v != compact else { return }
        withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) { compact = v }
    }
}

// MARK: - 위 고정 바

/// 시안: top 54, 44 높이, 좌우 20, rgba(0,0,0,0.55) + blur 20, 아래 1px rgba(255,255,255,0.06).
/// 왼쪽 SPLITS8 (17/800) 또는 노랑 ‹ 뒤로, 오른쪽 제목 17/600
struct TopBar8: View {
    let r = Router.shared
    var body: some View {
        VStack(spacing: 0) {
            HStack {
                if let b = r.barBack {
                    Button(action: b.action) {
                        HStack(spacing: 2) {
                            Glyph("i_chevL", 22, C.accent)
                            Text(b.label.l10n).font(F.t(17))
                        }
                        .foregroundStyle(C.accent)
                        .frame(height: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .padding(.leading, -6)
                    .accessibilityIdentifier("back")
                } else {
                    // 빌드 26: 로고를 누르면 홈으로
                    Button { if r.scr != .home { r.go(.home) } } label: {
                        Wordmark(size: 17, tracking: -0.03)
                            .frame(height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("bar.logo")
                }
                Spacer(minLength: 12)
                Text(r.barTitle.l10n).font(F.t(17, .semibold)).tracking(-0.17).lineLimit(1)
            }
            .padding(.horizontal, 20)
            .frame(height: 44)
            .background {
                ZStack {
                    Rectangle().fill(.ultraThinMaterial)
                    Rectangle().fill(C.bg.opacity(Appear.light ? 0.78 : 0.55))
                }
                .ignoresSafeArea(edges: .top)
            }
            .overlay(alignment: .bottom) { Rectangle().fill(C.ink.opacity(0.06)).frame(height: 1) }
            Spacer(minLength: 0)
        }
    }
}

// MARK: - 떠 있는 탭바

/// 시안: 20 안쪽, 아래 26, 높이 62 캡슐, rgba(22,22,22,0.8) + blur 20 saturate 180, inset 0.5 rgba(255,255,255,0.1),
/// 그림자 0 8 24 rgba(0,0,0,0.5). 버튼 54 높이, 선택 rgba(255,255,255,0.08). 아이콘 26 · 글자 11/600
struct TabBar8: View {
    let r = Router.shared
    let scroll = TabBarScroll.shared
    struct Tab: Identifiable { let scr: Scr; let label: String; let icon: String; var id: String { label } }
    private let tabs: [Tab] = [
        Tab(scr: .home, label: "Home", icon: "i_home"), Tab(scr: .training, label: "Training", icon: "modeTraining"),
        Tab(scr: .sim, label: "Test", icon: "i_sim"), Tab(scr: .race, label: "Race", icon: "i_race"),
        Tab(scr: .settings, label: "Settings", icon: "i_gear"),
    ]

    // 고른 탭 표시: 아이콘 아래 짧은 노란 선. 선의 왼쪽 끝·오른쪽 끝을 따로 움직여서
    // 옮겨 갈 때 가는 쪽 끝이 먼저 뻗고 뒤쪽 끝이 늦게 따라붙음 (늘어났다 줄어드는 모양)
    @State private var edgeL: CGFloat = 0      // 선 왼쪽 끝이 있는 칸 번호 (0…4, 움직이는 동안 소수)
    @State private var edgeR: CGFloat = 0
    @State private var pop: Int? = nil         // 방금 고른 칸 (아이콘이 살짝 커졌다 돌아옴)

    private static let side: CGFloat = 6       // 바 안쪽 좌우 여백
    private static let lineW: CGFloat = 18
    private static let lineH: CGFloat = 3

    private var selected: Int? { tabs.firstIndex { $0.scr == r.scr.tab } }
    private var socialDot: Bool {
        let store = Store.shared
        return store.signedIn && (store.unseenCheers > 0 || !store.incoming.isEmpty)
    }
    private var barH: CGFloat { scroll.compact ? 50 : 64 }

    private var row: some View {
        HStack(spacing: 0) {
            ForEach(Array(tabs.enumerated()), id: \.element.id) { i, t in
                let on = r.scr.tab == t.scr
                let c = on ? C.accent : C.text2
                Button { r.go(t.scr) } label: {
                    VStack(spacing: 3) {
                        Group {
                            if t.icon == "modeTraining" { Icon8(t.icon, 25, c) } else { Glyph(t.icon, 24, c) }
                        }
                        .frame(width: 25, height: 24)
                        // 빌드 27: 받은 응원 · 친구 요청이 있으면 설정 탭에 빨간 점 (친구 화면이 설정 안에 있음)
                        .overlay(alignment: .topTrailing) {
                            if t.scr == .settings && socialDot {
                                Circle().fill(C.bad).frame(width: 8, height: 8).offset(x: 3, y: -1)
                                    .accessibilityHidden(true)
                            }
                        }
                        .scaleEffect(pop == i ? 1.14 : 1)
                        .offset(y: pop == i ? -2 : 0)
                        if !scroll.compact {   // 아래로 읽어 내려갈 땐 아이콘만, 위로 올리면 글자까지
                            Text(t.label.l10n).font(F.t(11, .semibold)).lineLimit(1).fixedSize()
                                .frame(height: 13)
                                .transition(.opacity.combined(with: .move(edge: .bottom)))
                        }
                    }
                    .foregroundStyle(c)
                    .padding(.bottom, scroll.compact ? 7 : 9)      // 아래 선 자리
                    .frame(maxWidth: .infinity).frame(height: barH)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("tab." + t.label)
            }
        }
        .padding(.horizontal, Self.side)
        .frame(height: barH)
        .overlay(alignment: .bottomLeading) { line }
        .animation(.easeInOut(duration: 0.25), value: r.scr.tab)
        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: scroll.compact)
        .onAppear { if let i = selected { edgeL = CGFloat(i); edgeR = CGFloat(i) } }
        .onChange(of: selected) { old, new in move(from: old, to: new) }
    }

    /// 노란 선 (길이 18 · 두께 3 · 둥근 끝 · 옅은 노란 빛). 글자와 5, 바 아래와 7 떨어짐
    private var line: some View {
        GeometryReader { g in
            let cell: CGFloat = (g.size.width - Self.side * 2) / CGFloat(tabs.count)
            let x0: CGFloat = Self.side + (edgeL + 0.5) * cell - Self.lineW / 2
            let x1: CGFloat = Self.side + (edgeR + 0.5) * cell + Self.lineW / 2
            Capsule().fill(C.accent)
                .frame(width: max(Self.lineH, x1 - x0), height: Self.lineH)
                .shadow(color: C.accent.opacity(0.55), radius: 4)
                .offset(x: min(x0, x1), y: g.size.height - Self.lineH - (scroll.compact ? 6 : 7))
                .opacity(selected == nil ? 0 : 1)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func move(from old: Int?, to new: Int?) {
        guard let new else { return }
        let to = CGFloat(new)
        guard let old, old != new else { edgeL = to; edgeR = to; return }
        let fast: Animation = .timingCurve(0.3, 0.9, 0.3, 1, duration: 0.24)
        let slow: Animation = .spring(response: 0.42, dampingFraction: 0.62).delay(0.05)
        if new > old {
            withAnimation(fast) { edgeR = to }
            withAnimation(slow) { edgeL = to }
        } else {
            withAnimation(fast) { edgeL = to }
            withAnimation(slow) { edgeR = to }
        }
        withAnimation(.spring(response: 0.2, dampingFraction: 0.5)) { pop = new }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.17) {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) { if pop == new { pop = nil } }
        }
    }

    var body: some View {
        if Appear.light {
            // 1.2.9 (대표님 11-27): 라이트 모드는 유리 대신 불투명 흰 바탕 (뒤 글자가 비쳐 지저분해서)
            row
                .background(Color.white, in: Capsule())
                .overlay(Capsule().strokeBorder(Color.black.opacity(0.06), lineWidth: 0.5))
                .shadow(color: .black.opacity(0.12), radius: 14, y: 6)
        } else if #available(iOS 26.0, *) {
            row
                // 유리가 뒤 내용을 직접 비추게 둠 (밑에 흐림 판을 깔면 유리 느낌이 사라졌음 — 빌드 19)
                .glassEffect(.regular.tint(Color(hex: 0x161616, alpha: 0.12)), in: Capsule())
                .overlay(Capsule().strokeBorder(C.ink.opacity(0.1), lineWidth: 0.5))
                .shadow(color: .black.opacity(0.5), radius: 12, y: 8)
        } else {
            row
                .background(.ultraThinMaterial, in: Capsule())
                .background(Color(hex: 0x161616, alpha: 0.25), in: Capsule())
                .overlay(Capsule().strokeBorder(C.ink.opacity(0.1), lineWidth: 0.5))
                .shadow(color: .black.opacity(0.5), radius: 12, y: 8)
        }
    }
}

/// 화면 맨 아래 띠: 아래로 갈수록 살짝 어두워짐 (탭 바와 겹친 글자가 읽히게). 흐리게 하지는 않음 — 유리 느낌을 살리려고.
/// 누르는 것은 막지 않음
struct TabFade: View {
    var body: some View {
        // 1.2.9: 라이트 모드는 바탕색(밝은 회색)으로 덮음
        LinearGradient(stops: [.init(color: (Appear.light ? C.bg : .black).opacity(0), location: 0),
                               .init(color: (Appear.light ? C.bg : .black).opacity(Appear.light ? 0.6 : 0.16), location: 0.5),
                               .init(color: (Appear.light ? C.bg : .black).opacity(Appear.light ? 0.92 : 0.32), location: 1)],
                       startPoint: .top, endPoint: .bottom)
            .frame(height: 96)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

// MARK: - 왼쪽 가장자리 밀어서 뒤로 (UIKit)

/// 창(window)에 UIScreenEdgePanGestureRecognizer 를 하나 붙임.
/// 다른 팬 제스처(스크롤 등)는 이 제스처가 실패해야 시작하므로 가장자리에서 밀면 항상 뒤로 가기가 먼저 잡힘.
struct EdgeSwipeBack: UIViewRepresentable {
    var enabled: Bool
    var onChanged: (CGFloat) -> Void
    var onEnded: (CGFloat, CGFloat) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> UIView {
        let v = UIView(frame: .zero)
        v.isUserInteractionEnabled = false
        context.coordinator.host = v
        context.coordinator.attachSoon()
        return v
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        context.coordinator.parent = self
        context.coordinator.recognizer?.isEnabled = enabled
        if context.coordinator.recognizer == nil { context.coordinator.attachSoon() }
    }

    static func dismantleUIView(_ uiView: UIView, coordinator: Coordinator) {
        if let g = coordinator.recognizer { g.view?.removeGestureRecognizer(g) }
        coordinator.recognizer = nil
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var parent: EdgeSwipeBack
        weak var host: UIView?
        var recognizer: UIScreenEdgePanGestureRecognizer?
        private var tries = 0

        init(_ parent: EdgeSwipeBack) { self.parent = parent }

        func attachSoon() {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self] in self?.attach() }
        }

        private func attach() {
            guard recognizer == nil else { return }
            guard let window = host?.window else {
                tries += 1
                if tries < 40 { attachSoon() }
                return
            }
            let g = UIScreenEdgePanGestureRecognizer(target: self, action: #selector(handle(_:)))
            g.edges = .left
            g.delegate = self
            g.isEnabled = parent.enabled
            window.addGestureRecognizer(g)
            recognizer = g
        }

        @objc func handle(_ g: UIScreenEdgePanGestureRecognizer) {
            let dx: CGFloat = g.translation(in: g.view).x
            switch g.state {
            case .changed:
                parent.onChanged(dx)
            case .ended:
                parent.onEnded(dx, g.velocity(in: g.view).x)
            case .cancelled, .failed:
                parent.onEnded(0, 0)
            default:
                break
            }
        }

        // 다른 제스처(스크롤 팬 등)는 가장자리 제스처가 실패할 때까지 기다림
        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                               shouldBeRequiredToFailBy otherGestureRecognizer: UIGestureRecognizer) -> Bool {
            // 탭(버튼)은 그대로, 끌기(스크롤·드래그) 제스처만 기다리게 함
            guard otherGestureRecognizer is UIPanGestureRecognizer else { return false }
            return !(otherGestureRecognizer is UIScreenEdgePanGestureRecognizer)
        }
    }
}

import SwiftUI
import HealthKit
import CoreLocation
import UniformTypeIdentifiers

// MARK: - 가입·온보딩 공통 틀

/// 시안: 스크롤 영역 padding 58(위, 상태바 54 포함) · 120(아래), 안쪽 div 는 padding 0 24 · min-height 100%.
/// 안전 영역 기준으로 위 4 · 아래 (120 − 아래 안전 영역). 키보드가 떠 있으면 아래 여백 없이 키보드 바로 위까지.
/// 내용이 길면 스크롤 (온보딩 1 체급 목록).
struct Page8<Content: View>: View {
    var spacing: CGFloat = 10
    @ViewBuilder var content: Content

    var body: some View {
        GeometryReader { g in
            let bottom = bottomPad(g.safeAreaInsets.bottom)
            let minH = max(0, g.size.height - 4 - bottom)
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: spacing) { content }
                    .padding(.horizontal, 24)
                    .frame(maxWidth: .infinity, minHeight: minH, alignment: .top)
                    .padding(.top, 4)
                    .padding(.bottom, bottom)
            }
            .scrollDismissesKeyboard(.interactively)
        }
    }

    private func bottomPad(_ inset: CGFloat) -> CGFloat {
        // 키보드가 올라오면 inset 이 커짐 → 버튼이 키보드 바로 위에 붙도록 0
        if inset > 80 { return 0 }
        return max(0, 120 - inset)
    }
}

/// h1 아래 회색 설명 (15, #8E8E93, 줄간 1.45)
struct PageSub: View {
    let text: String
    var body: some View {
        Text(text.l10n).font(F.t(15)).foregroundStyle(C.dText2).lineSpacing(15 * 0.45 - 3)
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
    }
}

// MARK: - I0 Launch

struct SplashView: View {
    let r = Router.shared
    var body: some View {
        ZStack(alignment: .bottomLeading) {
            GeometryReader { g in
                Image("splash").resizable().scaledToFill()
                    .frame(width: g.size.width, height: g.size.height, alignment: Alignment(horizontal: .center, vertical: .splashFocus))
                    .clipped()
            }
            .ignoresSafeArea()
            // 1.2.9: 노란 사진이라 위는 아주 살짝만 어둡게 (상태바 글자용)
            LinearGradient(stops: [.init(color: .black.opacity(0.18), location: 0), .init(color: .clear, location: 0.12),
                                   .init(color: .clear, location: 0.45), .init(color: .black.opacity(0.92), location: 0.78)],
                           startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
            bottomBlock
                .padding(.horizontal, 28).padding(.bottom, 30)
                .ignoresSafeArea(edges: .bottom)
        }
    }

    private var bottomBlock: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("8 RUNS · 8 STATIONS").font(F.t(11, .semibold)).tracking(0.28 * 11).foregroundStyle(C.yellow)
            Wordmark(size: 72, eightColor: .white, color: .white)   // 1.2.9: 흰 로고 (대표님 B안)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text("Every run. Every station. Every second on your wrist.")
                .font(F.t(15)).lineSpacing(15 * 0.45 - 3).foregroundStyle(.white.opacity(0.78))
                .frame(maxWidth: 300, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
            // 1.2.1: 처음 깐 사람 · 계정이 있는 사람을 첫 화면에서 바로 나눔 (같은 크기 버튼 두 개)
            YellowButton(action: { r.returning = false; r.go(.ob1) }) { Text("I'm new here") }
                .padding(.top, 10)
                .accessibilityIdentifier("splash.start")
            Button { r.toAuth(from: .splash, mode: "signin") } label: {
                Text("I have an account").font(F.t(17, .semibold)).foregroundStyle(.white)
                    .frame(maxWidth: .infinity).frame(height: 54)
                    .background(Color.white.opacity(0.14), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .buttonStyle(Press())
            .accessibilityIdentifier("splash.signin")
        }
    }
}

// MARK: - 앱 켤 때 로고 (1.2.9: 인스타 아웃트로와 같은 모양 — 검정 + 지글거리는 질감 + 가는 줄무늬 + 가운데 SPLITS8)

struct LaunchLogoView: View {
    @State private var appear = false
    var body: some View {
        ZStack {
            Color(red: 10 / 255, green: 10 / 255, blue: 11 / 255)
            GeometryReader { g in
                Image("launchbg").resizable().scaledToFill()
                    .frame(width: g.size.width, height: g.size.height).clipped()
            }
            LaunchGrain()
            VStack(spacing: 14) {
                Text("HYROX SPLIT TRACKER")
                    .font(F.t(11, .semibold)).tracking(0.32 * 11)
                    .foregroundStyle(Color(white: 0.55))
                Wordmark(size: 56, eightColor: C.yellow, color: .white)
                    .shadow(color: C.yellow.opacity(0.22), radius: 18)
            }
            .opacity(appear ? 1 : 0)
        }
        .ignoresSafeArea()
        .contentShape(Rectangle())
        .accessibilityIdentifier("launch.logo")
        .onAppear {
            // 로고가 한 번 깜빡 켜짐
            withAnimation(.easeOut(duration: 0.08)) { appear = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                withAnimation(.linear(duration: 0.05)) { appear = false }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.07) {
                    withAnimation(.easeOut(duration: 0.18)) { appear = true }
                }
            }
        }
    }
}

/// 필름 질감: 흰 점 타일을 1/12초마다 다른 자리로 옮겨 지글거리게
private struct LaunchGrain: View {
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 12)) { ctx in
            let k: Int = Int(ctx.date.timeIntervalSinceReferenceDate * 12)
            let dx: CGFloat = CGFloat((k * 73) % 256)
            let dy: CGFloat = CGFloat((k * 151) % 256)
            GeometryReader { g in
                Image("grain").resizable(resizingMode: .tile)
                    .frame(width: g.size.width + 256, height: g.size.height + 256)
                    .offset(x: -dx, y: -dy)
            }
            .clipped()
            .blendMode(.screen)
            .opacity(0.55)
        }
        .allowsHitTesting(false)
    }
}

/// 사진 초점 (CSS background-position center 30%)
private extension VerticalAlignment {
    enum SplashFocus: AlignmentID {
        static func defaultValue(in d: ViewDimensions) -> CGFloat { d.height * 0.3 }
    }
    static let splashFocus = VerticalAlignment(SplashFocus.self)
}

// MARK: - 온보딩 공통

struct ObFrame<Content: View>: View {
    let step: Int
    let title: String
    let sub: String
    let button: String
    let action: () -> Void
    @ViewBuilder var content: Content

    var body: some View {
        Page8(spacing: 10) {
            header
            LargeTitle(text: title, top: 10)
            PageSub(text: sub).padding(.bottom, 10)
            content
            Spacer(minLength: 0)
            YellowButton(action: action) { Text(button.l10n) }
                .padding(.bottom, 14)
                .accessibilityIdentifier("ob.next")
        }
        .onAppear {
            // 왼쪽 끝에서 밀면 이전 단계로
            // 빌드 27: 온보딩은 2단계 (디비전 → 워치). 나이 · 심박 화면은 빠짐 (설정 › 최대 심박에서 그대로)
            let prev: Scr = step == 1 ? .splash : .ob1
            Router.shared.backAction = { Router.shared.go(prev) }
        }
    }

    static var total: Int { 2 }

    /// 점 2개 (선택 22×6 노랑, 나머지 6×6 #2C2C2E) · "1 / 2" 13/600 자간 0.1em
    private var header: some View {
        HStack {
            HStack(spacing: 6) {
                ForEach(1...ObFrame<Content>.total, id: \.self) { n in
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .fill(n == step ? C.yellow : C.control)
                        .frame(width: n == step ? 22 : 6, height: 6)
                }
            }
            Spacer()
            Text(verbatim: "\(step) / \(ObFrame<Content>.total)").font(F.t(13, .semibold)).tracking(0.1 * 13).foregroundStyle(C.dText2).lineLimit(1)
        }
        .frame(height: 44)
    }
}

// MARK: - I0a Division (Settings › Division 과 같은 목록)

/// 시안 divRows: 이름 17 (선택 600 / 400), 스펙 13 회색 고정폭 숫자, 노란 체크 (온보딩 20 · 설정 18)
struct DivisionList: View {
    let store = Store.shared
    var checkSize: CGFloat = 20

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(Division.all.enumerated()), id: \.offset) { i, d in
                row(d, last: i == Division.all.count - 1)
            }
        }
        .card8()
    }

    private func row(_ d: Division, last: Bool) -> some View {
        let on = store.settings.division == d.key
        return Button { store.settings.division = d.key; store.settings.divPicked = true } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(d.name).font(F.t(17, on ? .semibold : .regular)).foregroundStyle(.white)
                    Text(d.spec).font(F.num(13, .regular)).foregroundStyle(C.dText2).lineLimit(1).minimumScaleFactor(0.8)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if on { Check8(size: checkSize) }
            }
            .padding(.vertical, 14).padding(.horizontal, 18)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .rowLine(!last)
        .accessibilityIdentifier("div." + d.key)
    }
}

struct Onboarding1: View {
    var body: some View {
        ObFrame(step: 1, title: "Your division", sub: "This sets your default weights and reps. You can change it anytime in Settings.",
                button: "Continue", action: { Router.shared.go(.ob3) }) {
            DivisionList(checkSize: 20)
        }
    }
}

// MARK: - I0b Heart rate zones (빌드 27: 온보딩에서 빠짐 — 나이는 가입 프로필의 태어난 해로 맞춤. 화면은 남겨 둠)

struct Onboarding2: View {
    let store = Store.shared

    var body: some View {
        let s = store.settings
        ObFrame(step: 2, title: "Heart rate zones", sub: "Z1–Z5 are calculated from your max heart rate. Heart rate colors on your watch follow these ranges.",
                button: "Continue", action: { Router.shared.go(.ob3) }) {
            Seg8(items: [("age", "By age"), ("manual", "Manual")], selected: s.hrMode) { store.settings.hrMode = $0 }
            inputCard
            HStack {
                Text("Max heart rate").font(F.t(13)).foregroundStyle(C.dText2)
                Spacer()
                Text("\(s.maxHR) BPM").font(F.num(15)).lineLimit(1)
            }
            .padding(.horizontal, 4)
            HStack(spacing: 4) {
                ForEach(0..<5, id: \.self) { i in Rectangle().fill(C.zones[i]) }
            }
            .frame(height: 8)
            .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
        }
    }

    /// AGE / 32 (44/600, 자간 −0.03em) · − (rgba 255 0.14) + (노란 유리) 44 원
    private var inputCard: some View {
        let s = store.settings
        let age = s.hrMode == "age"
        return HStack {
            VStack(alignment: .leading, spacing: 4) {
                Label8(age ? "AGE" : "MAX HEART RATE")
                Text("\(age ? s.age : s.manualHr)").font(F.num(44)).tracking(-0.03 * 44).lineLimit(1)
            }
            Spacer()
            HStack(spacing: 8) {
                Button { bump(-1) } label: {
                    Text("−").font(F.t(20)).foregroundStyle(.white)
                        .frame(width: 44, height: 44)
                        .background(Color.white.opacity(0.14), in: Circle())
                        .contentShape(Circle())
                }
                .buttonStyle(Press(scale: 0.94))
                .accessibilityIdentifier("hr.down")
                Button { bump(1) } label: {
                    Text("+").font(F.t(20)).foregroundStyle(.black)
                        .frame(width: 44, height: 44)
                        .yellowCapsule()
                }
                .buttonStyle(Press(scale: 0.94))
                .accessibilityIdentifier("hr.up")
            }
        }
        .padding(.vertical, 18).padding(.horizontal, 20)
        .card8()
    }

    private func bump(_ v: Int) {
        if store.settings.hrMode == "age" { store.settings.age += v } else { store.settings.manualHr += v }
    }
}

// MARK: - I0c Connect Apple Watch

struct Onboarding3: View {
    let store = Store.shared
    let r = Router.shared
    @State private var granted = false
    @State private var loc = CLLocationManager()
    @State private var importing = false
    @State private var restoreMessage: String?

    var body: some View {
        ObFrame(step: 2, title: r.returning ? "Welcome back" : "Connect Apple Watch",
                sub: r.returning ? "Your profile and friends are back. Allow access so Apple Watch can record again."
                                 : "Workouts and heart rate are measured on Apple Watch. Please allow access to Health data.",
                button: granted ? "Start training" : "Allow & connect", action: tap) {
            VStack(spacing: 0) {
                perm("i_permWatch", "Apple Watch", granted ? "Connected" : "Tap Allow to pair", last: false)
                perm("i_permHealth", "Health data", granted ? "Allowed · heart rate, workouts" : "Heart rate, workouts, distance", last: false)
                perm("i_permLoc", "Location", granted ? "Allowed · outdoor runs" : "Outdoor run pace (optional)", last: true)
            }
            .card8()
            if r.returning {
                // 1.2.1: 운동 기록은 서버에 없고 폰에만 있음 → 백업 파일이 있으면 여기서 바로 가져오기
                restoreCard
                Note8(text: "Workout records are saved on each phone, not in your account. If you saved a backup file, restore it here or later in Settings.")
            } else {
                Note8(text: "No account needed. Records are saved only on this device.")
            }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [UTType.json]) { restore($0) }
    }

    private var restoreCard: some View {
        Button { importing = true } label: {
            HStack(spacing: 14) {
                Glyph("i_device", 18, .white)
                    .frame(width: 36, height: 36)
                    .background(C.control, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text("Restore from backup").font(F.t(17, .medium)).foregroundStyle(.white)
                    Text((restoreMessage ?? "Bring back your workout records (optional)").l10n)
                        .font(F.t(13)).foregroundStyle(C.dText2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.vertical, 16).padding(.horizontal, 18)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .card8()
        .accessibilityIdentifier("ob.restore")
    }

    /// 설정 › 백업에서 가져오기와 같은 동작
    private func restore(_ result: Result<URL, Error>) {
        guard case .success(let url) = result else { return }
        let scoped: Bool = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url) else {
            restoreMessage = String(localized: "Couldn't open the file. If it's in iCloud, wait for it to download and try again.")
            return
        }
        guard let added = store.importBackup(data) else {
            restoreMessage = String(localized: "This file isn't a SPLITS8 backup.")
            return
        }
        if added.records == 0 && added.programs == 0 {
            restoreMessage = String(localized: "Nothing new to restore. Everything in this file is already here.")
        } else {
            restoreMessage = String(localized: "Restored \(added.records) records and \(added.programs) trainings.")
        }
    }

    /// 36 사각 (radius 10, 허용 전 #2C2C2E / 후 초록 0.15) · 이름 17/500 · 설명 13 회색 · 초록 체크 20
    private func perm(_ icon: String, _ name: String, _ sub: String, last: Bool) -> some View {
        HStack(spacing: 14) {
            Glyph(icon, 18, granted ? C.good : .white)
                .frame(width: 36, height: 36)
                .background(granted ? C.good.opacity(0.15) : C.control, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(name.l10n).font(F.t(17, .medium))
                Text(sub.l10n).font(F.t(13)).foregroundStyle(C.dText2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if granted { Check8(color: C.good, size: 20) }
        }
        .padding(.vertical, 16).padding(.horizontal, 18)
        .rowLine(!last)
    }

    private func tap() {
        if granted {
            store.settings.hasOnboarded = true
            // 1.2.5: 새로 깐 사람은 코치 음성 켜고 시작 (설정에서 끌 수 있음 · 예전 사용자 설정은 그대로)
            if store.settings.voiceOpt == nil { store.settings.voiceOpt = true }
            r.returning = false
            Router.shared.go(.home)
            return
        }
        let hs = HKHealthStore()
        // 빌드 23: 키 · 몸무게 · 성별 · 생년월일도 읽음 (가입 프로필을 미리 채우는 데만 씀)
        var read: Set<HKObjectType> = [HKQuantityType(.heartRate), HKQuantityType(.activeEnergyBurned),
                                       HKQuantityType(.distanceWalkingRunning), HKObjectType.workoutType()]
        read.formUnion(HealthProfile.readTypes)
        hs.requestAuthorization(toShare: [HKObjectType.workoutType()], read: read) { _, _ in
            DispatchQueue.main.async {
                loc.requestWhenInUseAuthorization()
                withAnimation { granted = true }
            }
        }
    }
}

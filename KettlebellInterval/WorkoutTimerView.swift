import SwiftUI
import UIKit

private enum ForgePalette {
    static let black = Color(red: 0.025, green: 0.027, blue: 0.03)
    static let panel = Color(red: 0.075, green: 0.08, blue: 0.085)
    static let steel = Color(red: 0.68, green: 0.71, blue: 0.73)
    static let ember = Color(red: 0.91, green: 0.36, blue: 0.13)
    static let calm = Color(red: 0.45, green: 0.66, blue: 0.73)
}

struct WorkoutTimerView: View {
    @StateObject private var model = WorkoutTimerModel()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL
    @ScaledMetric(relativeTo: .caption) private var smallLabelFontSize = 11

    var body: some View {
        ZStack {
            ForgePalette.black.ignoresSafeArea()
            ScrollView {
                VStack(spacing: 28) {
                    header
                    if model.phase == .ready {
                        setup
                    } else {
                        activeSession
                    }
                }
                .padding(.horizontal, 22)
                .padding(.top, 18)
                .padding(.bottom, 32)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
            }
        }
        .preferredColorScheme(.dark)
        .onChange(of: model.isSessionActive) { _, isActive in
            updateSessionDisplay(isActive: isActive)
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .active {
                model.updateClock()
                updateSessionDisplay(isActive: model.isSessionActive)
            } else if newPhase == .background {
                updateSessionDisplay(isActive: false)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIScreen.brightnessDidChangeNotification)) { _ in
            ScreenBrightnessController.respectUserBrightnessChange()
        }
        .onAppear {
            ScreenBrightnessController.recoverIfNeeded()
        }
        .onDisappear {
            updateSessionDisplay(isActive: false)
        }
        .alert(
            "Lock-Screen Cues",
            isPresented: Binding(
                get: { model.lockScreenCueMessageIsAlert && model.lockScreenCueMessage != nil },
                set: {
                    if !$0 {
                        model.lockScreenCueMessage = nil
                        model.lockScreenCueMessageIsAlert = false
                        model.lockScreenCueShouldOpenSettings = false
                    }
                }
            )
        ) {
            if model.lockScreenCueShouldOpenSettings {
                Button("Open Settings") {
                    if let settingsURL = URL(string: UIApplication.openSettingsURLString) {
                        openURL(settingsURL)
                    }
                }
            }
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.lockScreenCueMessage ?? "")
        }
    }

    private func updateSessionDisplay(isActive: Bool) {
        let keepAwake = isActive && scenePhase == .active
        UIApplication.shared.isIdleTimerDisabled = keepAwake

        if keepAwake && model.dimsDisplayDuringSession {
            ScreenBrightnessController.dim()
        } else {
            ScreenBrightnessController.restore()
        }
    }

    private var header: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 5) {
                Text("IRON / INTERVAL")
                    .font(.custom("AvenirNextCondensed-DemiBold", size: 18, relativeTo: .headline))
                    .tracking(1.2)
                    .foregroundStyle(ForgePalette.steel)
                Text("TRAINING TIMER")
                    .font(.system(size: smallLabelFontSize, weight: .medium))
                    .tracking(1.1)
                    .foregroundStyle(ForgePalette.steel.opacity(0.76))
            }
            Spacer()
            Image(systemName: "dumbbell.fill")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(ForgePalette.steel)
                .frame(width: 38, height: 38)
                .background(ForgePalette.panel, in: Circle())
                .overlay(Circle().stroke(ForgePalette.steel.opacity(0.25), lineWidth: 1))
                .accessibilityHidden(true)
        }
    }

    private var setup: some View {
        VStack(spacing: 22) {
            VStack(spacing: 6) {
                Text("SET YOUR PACE")
                    .font(.custom("AvenirNextCondensed-Heavy", size: 34, relativeTo: .largeTitle))
                    .tracking(0.4)
                    .foregroundStyle(.white)
                Text("NO DISTRACTIONS. JUST WORK.")
                    .font(.system(size: smallLabelFontSize, weight: .medium))
                    .tracking(0.9)
                    .foregroundStyle(ForgePalette.steel.opacity(0.92))
            }
            .padding(.top, 8)

            VStack(spacing: 0) {
                NumericSettingRow(title: "FIRE", detail: "WORK / MM:SS", value: $model.workSeconds, range: 1...WorkoutTimerModel.maximumIntervalSeconds, tint: ForgePalette.ember)
                divider
                NumericSettingRow(title: "CALM", detail: "REST / MM:SS", value: $model.restSeconds, range: 1...WorkoutTimerModel.maximumIntervalSeconds, tint: ForgePalette.calm)
                divider
                NumericSettingRow(title: "ROUNDS", detail: "REPEAT COUNT", value: $model.roundCount, range: 1...WorkoutTimerModel.maximumRounds, tint: ForgePalette.steel)
                divider
                NumericSettingRow(title: "WARM-UP", detail: "0 = OFF", value: $model.warmupSeconds, range: 0...WorkoutTimerModel.maximumIntervalSeconds, tint: ForgePalette.steel)
                divider
                NumericSettingRow(title: "COOL-DOWN", detail: "0 = OFF", value: $model.cooldownSeconds, range: 0...WorkoutTimerModel.maximumIntervalSeconds, tint: ForgePalette.steel)
            }
            .padding(.horizontal, 16)
            .background(ForgePalette.panel, in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(ForgePalette.steel.opacity(0.18), lineWidth: 1))

            Toggle(isOn: $model.usesVoice) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("VOICE CUES")
                        .font(.custom("AvenirNextCondensed-DemiBold", size: 17, relativeTo: .headline))
                        .tracking(0.8)
                        .foregroundStyle(.white)
                    Text("DEVICE SYNTHESIZED VOICE")
                        .font(.system(size: smallLabelFontSize, weight: .medium))
                        .tracking(0.4)
                        .foregroundStyle(ForgePalette.steel.opacity(0.82))
                }
            }
            .tint(ForgePalette.ember)
            .padding(.horizontal, 4)

            Toggle(isOn: $model.dimsDisplayDuringSession) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("DIM DISPLAY")
                        .font(.custom("AvenirNextCondensed-DemiBold", size: 17, relativeTo: .headline))
                        .tracking(0.8)
                        .foregroundStyle(.white)
                    Text("LOWER BRIGHTNESS • KEEP APP OPEN")
                        .font(.system(size: smallLabelFontSize, weight: .medium))
                        .tracking(0.3)
                        .foregroundStyle(ForgePalette.steel.opacity(0.82))
                }
            }
            .tint(ForgePalette.ember)
            .padding(.horizontal, 4)

            Toggle(
                isOn: Binding(
                    get: { model.lockScreenCuesEnabled },
                    set: { model.setLockScreenCuesEnabled($0) }
                )
            ) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("LOCK-SCREEN CUES")
                        .font(.custom("AvenirNextCondensed-DemiBold", size: 17, relativeTo: .headline))
                        .tracking(0.8)
                        .foregroundStyle(.white)
                    Text("BEEP ALERTS ONLY • BEST EFFORT WHEN LOCKED")
                        .font(.system(size: smallLabelFontSize, weight: .medium))
                        .tracking(0.3)
                        .foregroundStyle(ForgePalette.steel.opacity(0.82))
                }
            }
            .tint(ForgePalette.ember)
            .padding(.horizontal, 4)

            Text("MUSIC DIPS BRIEFLY FOR CUES")
                .font(.system(size: smallLabelFontSize, weight: .medium))
                .tracking(0.4)
                .foregroundStyle(ForgePalette.steel.opacity(0.72))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 4)

            Button(action: model.start) {
                HStack(spacing: 10) {
                    Image(systemName: "play.fill")
                    Text("START SESSION")
                        .tracking(1.2)
                }
                .font(.custom("AvenirNextCondensed-DemiBold", size: 19, relativeTo: .headline))
                .foregroundStyle(.black)
                .frame(maxWidth: .infinity)
                .frame(height: 58)
                .background(
                    LinearGradient(colors: [ForgePalette.steel, Color.white.opacity(0.8), ForgePalette.steel],
                                   startPoint: .topLeading, endPoint: .bottomTrailing),
                    in: RoundedRectangle(cornerRadius: 12)
                )
            }
            .buttonStyle(.plain)
        }
    }

    private var activeSession: some View {
        VStack(spacing: 27) {
            HStack {
                Text("ROUND")
                    .font(.custom("AvenirNextCondensed-DemiBold", size: 14, relativeTo: .headline))
                    .tracking(0.8)
                    .foregroundStyle(ForgePalette.steel.opacity(0.9))
                Spacer()
                Text(model.phase == .complete ? "FINISHED" : "\(model.currentRound)  /  \(model.roundCount)")
                    .font(.custom("AvenirNextCondensed-DemiBold", size: 16, relativeTo: .headline))
                    .monospacedDigit()
                    .tracking(0.6)
                    .foregroundStyle(.white)
            }
            .padding(.top, 24)

            ZStack {
                ZStack {
                    Circle()
                        .stroke(ForgePalette.steel.opacity(0.12), lineWidth: 8)
                    Circle()
                        .trim(from: 0, to: ringProgress)
                        .stroke(
                            AngularGradient(colors: [phaseColor.opacity(0.35), phaseColor, ForgePalette.steel],
                                            center: .center, startAngle: .degrees(0), endAngle: .degrees(300)),
                            style: StrokeStyle(lineWidth: 8, lineCap: .round)
                        )
                        .rotationEffect(.degrees(-90))
                        .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: model.remainingSeconds)
                }
                .scaleEffect(model.phase == .work && !reduceMotion ? 1.025 : 1)
                .animation(
                    reduceMotion ? nil : .easeInOut(duration: 0.8).repeatForever(autoreverses: true),
                    value: model.phase
                )

                VStack(spacing: 9) {
                    Text(model.phase.title)
                        .font(.custom("AvenirNextCondensed-DemiBold", size: 17, relativeTo: .headline))
                        .tracking(1.3)
                        .foregroundStyle(phaseColor)
                    Text(clockString(model.remainingSeconds))
                        .font(.custom("AvenirNextCondensed-DemiBold", size: 76, relativeTo: .largeTitle))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                        .minimumScaleFactor(0.7)
                        .lineLimit(1)
                        .contentTransition(reduceMotion ? .identity : .numericText())
                    Text(phaseSubtitle)
                        .font(.system(size: smallLabelFontSize, weight: .medium))
                        .tracking(0.7)
                        .foregroundStyle(ForgePalette.steel.opacity(0.9))
                }
            }
            .frame(width: 270, height: 270)
            .padding(.vertical, 10)

            if model.phase == .complete {
                Text("EFFORT EARNED.")
                    .font(.custom("AvenirNextCondensed-DemiBold", size: 17, relativeTo: .headline))
                    .tracking(1)
                    .foregroundStyle(ForgePalette.steel)
            }

            if let message = model.lockScreenCueMessage, !model.lockScreenCueMessageIsAlert {
                Text(message)
                    .font(.system(size: smallLabelFontSize, weight: .medium))
                    .foregroundStyle(ForgePalette.steel)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isStaticText)
            }

            HStack(spacing: 12) {
                if model.phase != .complete {
                    Button(action: model.pauseOrResume) {
                        controlButton(model.phase == .paused ? "RESUME" : "PAUSE",
                                      icon: model.phase == .paused ? "play.fill" : "pause.fill",
                                      filled: true)
                    }
                    .buttonStyle(.plain)

                    Button(action: model.skipPhase) {
                        controlButton("SKIP", icon: "forward.fill", filled: false)
                    }
                    .buttonStyle(.plain)
                }
                Button(action: model.reset) {
                    controlButton("RESET", icon: "arrow.counterclockwise", filled: false)
                }
                .buttonStyle(.plain)
            }
            .padding(.bottom, 16)
        }
        .padding(.horizontal, 18)
        .background(ForgePalette.panel.opacity(0.65), in: RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(ForgePalette.steel.opacity(0.2), lineWidth: 1))
    }

    private var phaseColor: Color {
        switch model.phase {
        case .work: ForgePalette.ember
        case .rest, .cooldown: ForgePalette.calm
        case .complete: ForgePalette.steel
        default: .white
        }
    }

    private var phaseSubtitle: String {
        switch model.phase {
        case .countdown: "THREE. TWO. ONE."
        case .work: "MOVE WITH INTENT"
        case .rest: "BREATHE. RESET."
        case .warmup: "PREPARE TO MOVE"
        case .cooldown: "BRING IT DOWN"
        case .paused: "SESSION ON HOLD"
        case .complete: "SESSION COMPLETE"
        case .ready: "READY"
        }
    }

    private var ringProgress: CGFloat {
        let total: Int
        switch model.phase {
        case .countdown: total = 3
        case .warmup: total = model.warmupSeconds
        case .work: total = model.workSeconds
        case .rest: total = model.restSeconds
        case .cooldown: total = model.cooldownSeconds
        default: total = 1
        }
        guard total > 0 else { return 0 }
        return CGFloat(model.remainingSeconds) / CGFloat(total)
    }

    private var divider: some View {
        Rectangle()
            .fill(ForgePalette.steel.opacity(0.12))
            .frame(height: 1)
    }

    private func controlButton(_ title: String, icon: String, filled: Bool) -> some View {
        HStack(spacing: 7) {
            Image(systemName: icon)
            Text(title)
                .tracking(1)
        }
        .font(.custom("AvenirNextCondensed-DemiBold", size: 15, relativeTo: .headline))
        .foregroundStyle(filled ? ForgePalette.black : ForgePalette.steel)
        .frame(maxWidth: .infinity)
        .frame(height: 48)
        .background(filled ? ForgePalette.steel : Color.clear, in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(ForgePalette.steel.opacity(filled ? 0 : 0.35), lineWidth: 1))
    }

    private func clockString(_ seconds: Int) -> String {
        TimerDisplayFormatter.string(for: seconds)
    }
}

enum TimerDisplayFormatter {
    static func string(for seconds: Int) -> String {
        let safeSeconds = max(0, seconds)
        let hours = safeSeconds / 3_600
        let minutes = safeSeconds % 3_600 / 60
        let seconds = safeSeconds % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, seconds)
        }
        return String(format: "%02d:%02d", safeSeconds / 60, seconds)
    }
}

private struct NumericSettingRow: View {
    @ScaledMetric(relativeTo: .caption) private var detailFontSize = 11
    let title: String
    let detail: String
    @Binding var value: Int
    let range: ClosedRange<Int>
    let tint: Color

    @State private var entry = ""
    @FocusState private var isEditing: Bool

    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.custom("AvenirNextCondensed-DemiBold", size: 17, relativeTo: .headline))
                    .tracking(0.7)
                    .foregroundStyle(tint)
                Text(detail)
                    .font(.system(size: detailFontSize, weight: .medium))
                    .tracking(0.3)
                    .foregroundStyle(ForgePalette.steel.opacity(0.78))
            }
            Spacer(minLength: 4)
            Button {
                value = max(range.lowerBound, value - 1)
            } label: {
                Image(systemName: "minus")
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Decrease \(title.lowercased())")
            .buttonStyle(.plain)

            TextField(title, text: $entry)
                .font(.custom("AvenirNextCondensed-DemiBold", size: 19, relativeTo: .body))
                .monospacedDigit()
                .foregroundStyle(.white)
                .keyboardType(.numberPad)
                .multilineTextAlignment(.center)
                .frame(width: 76)
                .focused($isEditing)
                .accessibilityLabel(title == "ROUNDS" ? "Round count" : "\(title.lowercased()) seconds")
                .onChange(of: entry) { _, input in
                    guard isEditing else { return }
                    let digits = input.filter(\.isNumber)
                    if digits != input {
                        entry = digits
                        return
                    }
                    guard let parsed = Int(digits) else { return }
                    value = min(range.upperBound, max(range.lowerBound, parsed))
                }
                .onChange(of: value) { _, updatedValue in
                    if !isEditing {
                        entry = displayValue(updatedValue)
                    }
                }
                .onChange(of: isEditing) { _, editing in
                    entry = editing ? String(value) : displayValue(value)
                }
                .onAppear {
                    entry = displayValue(value)
                }
                .toolbar {
                    ToolbarItemGroup(placement: .keyboard) {
                        Spacer()
                        Button("Done") {
                            isEditing = false
                        }
                    }
                }

            Button {
                value = min(range.upperBound, value + 1)
            } label: {
                Image(systemName: "plus")
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Increase \(title.lowercased())")
            .buttonStyle(.plain)
        }
        .foregroundStyle(ForgePalette.steel)
        .padding(.vertical, 10)
    }

    private func displayValue(_ value: Int) -> String {
        if title == "ROUNDS" {
            return String(value)
        }
        guard value > 0 else { return "OFF" }
        let hours = value / 3_600
        let minutes = value % 3_600 / 60
        let seconds = value % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, seconds)
        }
        return String(format: "%d:%02d", minutes, seconds)
    }
}

private enum ScreenBrightnessController {
    private static let brightnessKey = "WorkoutTimer.savedScreenBrightness"
    private static let dimmedKey = "WorkoutTimer.screenBrightnessIsDimmed"
    private static let dimLevel: CGFloat = 0.18

    static func dim() {
        guard let screen = activeScreen() else { return }
        let defaults = UserDefaults.standard

        if defaults.bool(forKey: dimmedKey) {
            screen.brightness = CGFloat(defaults.double(forKey: brightnessKey))
        }

        let originalBrightness = screen.brightness
        defaults.set(Double(originalBrightness), forKey: brightnessKey)
        defaults.set(true, forKey: dimmedKey)
        screen.brightness = min(originalBrightness, dimLevel)
    }

    static func restore() {
        let defaults = UserDefaults.standard
        guard defaults.bool(forKey: dimmedKey),
              let screen = activeScreen() else {
            return
        }
        screen.brightness = CGFloat(defaults.double(forKey: brightnessKey))
        clearSavedBrightness()
    }

    static func recoverIfNeeded() {
        restore()
    }

    static func respectUserBrightnessChange() {
        guard let screen = activeScreen(),
              UserDefaults.standard.bool(forKey: dimmedKey),
              abs(screen.brightness - dimLevel) > 0.01 else {
            return
        }
        clearSavedBrightness()
    }

    private static func activeScreen() -> UIScreen? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        return scenes.first(where: { $0.activationState == .foregroundActive })?.screen
            ?? scenes.first?.screen
    }

    private static func clearSavedBrightness() {
        let defaults = UserDefaults.standard
        defaults.removeObject(forKey: brightnessKey)
        defaults.removeObject(forKey: dimmedKey)
    }
}

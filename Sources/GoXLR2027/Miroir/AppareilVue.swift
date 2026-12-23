import GoXLRKit
import SwiftUI

/// L'appareil dessiné et ses zones cliquables, dans le conteneur de 520 × 588 points.
struct DeviceView: View {
    let session: AppSession
    let state: MiroirState
    var sharpness: Double = 1

    @Environment(\.palette) private var p

    var body: some View {
        let look = DeviceLook(session: session, state: state, palette: p)
        ZStack(alignment: .topLeading) {
            deskGlow(look)
            DeviceCanvas(look: look, sharpness: sharpness)
            zones
        }
        .frame(width: Geo.container.width, height: Geo.container.height, alignment: .topLeading)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(L("GoXLR Mini vue de dessus", "GoXLR Mini, top view"))
    }

    /// Reflet de l'accent sur le bureau, sous l'appareil.
    private func deskGlow(_ look: DeviceLook) -> some View {
        let accent = look.accent
        return ZStack(alignment: .topLeading) {
            if !accent.isBlack {
                Ellipse()
                    .fill(RadialGradient(colors: [accent.color(opacity: p.dark ? 0.2 : 0.07), .clear], center: .center, startRadius: 0, endRadius: 315))
                    .frame(width: 640, height: 620)
                    .offset(x: -60, y: -6)
                Ellipse()
                    .fill(accent.color(opacity: p.dark ? 0.9 : 0.3))
                    .frame(width: 360, height: 56)
                    .blur(radius: 34)
                    .offset(x: 80, y: 520)
            }
        }
        .frame(width: Geo.container.width, height: Geo.container.height, alignment: .topLeading)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var zones: some View {
        ZStack(alignment: .topLeading) {
            ForEach(Geo.rear.indices, id: \.self) { i in
                let socket = Geo.rear[i]
                if let jack = Jack(rawValue: socket.index) {
                    jackZone(jack, Geo.box(socket.x - socket.zone / 2, -156, socket.zone, 156))
                }
            }
            jackZone(.miniJack, Geo.box(Geo.frontMic - 56, Geo.h + 2, 112, Geo.edge - 4))
            jackZone(.phones, Geo.box(Geo.frontPhones - 56, Geo.h + 2, 112, Geo.edge - 4))
            PressZone(label: L("Liseré d’accent", "Accent trim"), hint: L("Couleur d’accent", "Accent color"), radius: 12, ring: state.isSelected(.accent)) {
                state.pick(.accent, session: session)
            }
            .placed(Geo.box(Geo.accent.x - Geo.accent.w / 2 - 40, Geo.accent.y - 40, Geo.accent.w + 80, 80))

            ForEach(FaderName.allCases, id: \.self) { fader in
                let x = Geo.faderX[fader.index]
                FaderZone(session: session, state: state, fader: fader)
                    .placed(Geo.box(x - Geo.zoneW / 2, Geo.zoneY, Geo.zoneW, Geo.zoneH))
            }
            ForEach(FaderName.allCases, id: \.self) { fader in
                muteZone(fader)
            }
            bleepZone
            coughZone
        }
        .frame(width: Geo.container.width, height: Geo.container.height, alignment: .topLeading)
    }

    private func buttonBox(_ x: Double, _ y: Double) -> CGRect {
        let w = Geo.buttonW + 22, h = Geo.buttonH + 22
        return Geo.box(x - w / 2, y - h / 2, w, h)
    }

    private func jackZone(_ jack: Jack, _ box: CGRect) -> some View {
        PressZone(label: jack.accessibilityLabel, hint: jack.accessibilityLabel, radius: 8) {
            state.pick(jack, session: session)
        }
        .placed(box)
    }

    private func muteZone(_ fader: FaderName) -> some View {
        let muted = session.muteState(of: fader).isMuted
        let name = session.channel(of: fader).label
        let lighting = state.screen == .light
        return PressZone(
            label: (muted ? L("Réactiver ", "Unmute ") : L("Couper ", "Mute ")) + name, hint: lighting ? "" : L("Appui long : coupe partout", "Long press: mutes everywhere"), radius: 11,
            ring: lighting && state.isSelected(.mute(fader)), pressed: muted,
            holdMilliseconds: lighting ? nil : Int(session.mixer?.settings.muteHoldDuration ?? 500),
            onLong: { session.muteLongPress(fader) }
        ) {
            if lighting {
                state.pick(.mute(fader), session: session)
            } else {
                session.muteTap(fader)
                if state.screen == .mix { state.selection = .fader(fader) }
            }
        }
        .placed(buttonBox(Geo.faderX[fader.index], Geo.muteY))
    }

    private var bleepZone: some View {
        PressZone(
            label: "Bleep", hint: L("Le bip se déclenche sur l’appareil ; ici, son réglage", "The bleep is triggered on the device; this is its setting"), radius: 11,
            ring: state.isSelected(.bleep), pressed: session.mixer?.buttonDown[.bleep] ?? false
        ) {
            state.pick(.bleep, session: session)
        }
        .placed(buttonBox(Geo.bleepX, Geo.bottomY))
    }

    private var coughZone: some View {
        let toggle = session.mixer?.coughButton.isToggle ?? false
        let lighting = state.screen == .light
        return PressZone(
            label: L("Cough, coupe-micro", "Cough, mic mute"), hint: session.coughPressUnavailableReason ?? L("Appui long : coupe partout", "Long press: mutes everywhere"), radius: 11,
            ring: state.isSelected(.cough), pressed: session.mixer?.coughButton.state.isMuted ?? false,
            holdMilliseconds: toggle && !lighting ? Int(session.mixer?.settings.muteHoldDuration ?? 500) : nil,
            onLong: { session.coughLongPress() }
        ) {
            if lighting {
                state.pick(.cough, session: session)
            } else {
                if state.screen == .mix { state.selection = .cough } else { state.pick(.cough, session: session) }
                session.coughTap()
            }
        }
        .placed(buttonBox(Geo.coughX, Geo.bottomY))
    }
}

extension View {
    /// Place une zone dans le conteneur de l'appareil.
    func placed(_ box: CGRect) -> some View {
        frame(width: box.width, height: box.height).offset(x: box.minX, y: box.minY)
    }
}

/// Anneau de sélection de la maquette (blanc, puis accent adouci).
struct SelectionRing: View {
    @Environment(\.palette) private var p
    let on: Bool
    let radius: Double

    var body: some View {
        if on {
            ZStack {
                RoundedRectangle(cornerRadius: radius + 4, style: .continuous).strokeBorder(p.accRGB.color(opacity: 0.45), lineWidth: 4).padding(-6)
                RoundedRectangle(cornerRadius: radius + 1, style: .continuous).strokeBorder(Color.white.opacity(0.85), lineWidth: 2).padding(-2)
            }
            .allowsHitTesting(false)
        }
    }
}

/// Zone transparente posée sur le dessin : clic, appui long facultatif, clavier, VoiceOver.
struct PressZone: View {
    let label: String
    var hint = ""
    var radius = 8.0
    var ring = false
    var pressed = false
    /// Durée de l'appui long ; `nil` : pas d'appui long.
    var holdMilliseconds: Int?
    var onLong: () -> Void = {}
    let onTap: () -> Void

    @State private var hovering = false
    @State private var down = false
    @State private var longFired = false
    @State private var timer: Task<Void, Never>?
    @FocusState private var focused: Bool
    @Environment(\.isEnabled) private var enabled

    var body: some View {
        RoundedRectangle(cornerRadius: radius, style: .continuous)
            .fill(Color.white.opacity(hovering && enabled ? 0.045 : 0.001))
            .overlay { SelectionRing(on: ring, radius: radius) }
            .contentShape(Rectangle())
            .onHover { hovering = $0 }
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in
                        guard !down else { return }
                        down = true
                        longFired = false
                        guard let holdMilliseconds else { return }
                        timer = Task {
                            try? await Task.sleep(for: .milliseconds(holdMilliseconds))
                            guard !Task.isCancelled else { return }
                            longFired = true
                            onLong()
                        }
                    }
                    .onEnded { _ in
                        down = false
                        timer?.cancel()
                        timer = nil
                        if !longFired { onTap() }
                    })
            .focusable(enabled)
            .focused($focused)
            .focusEffectDisabled()
            .modifier(FocusRing(focused: focused, radius: radius))
            .onKeyPress(keys: [.space, .return]) { _ in
                onTap()
                return .handled
            }
            .help(hint.isEmpty ? label : hint)
            .accessibilityElement()
            .accessibilityLabel(label)
            .accessibilityHint(hint)
            .accessibilityAddTraits(pressed ? [.isButton, .isSelected] : .isButton)
            .accessibilityAction { onTap() }
            .accessibilityAction(named: L("Appui long", "Long press")) { if holdMilliseconds != nil { onLong() } }
    }
}

/// Zone d'un fader : cliquer le choisit, glisser règle le volume (comme `faderDown` / `faderMove`).
struct FaderZone: View {
    let session: AppSession
    let state: MiroirState
    let fader: FaderName

    @State private var hovering = false
    /// Point de départ du glissement : ordonnée et volume à cet instant. `nil` hors glissement.
    @State private var drag: (y: Double, percent: Double)?
    @State private var active = false
    @FocusState private var focused: Bool
    @Environment(\.isEnabled) private var enabled

    private var channel: ChannelName { session.channel(of: fader) }
    /// Course du capuchon, en points de la zone.
    private var travel: Double { (Geo.cap0 - Geo.cap100) * Geo.scale }

    var body: some View {
        RoundedRectangle(cornerRadius: 14, style: .continuous)
            .fill(Color.white.opacity(hovering && enabled ? 0.045 : 0.001))
            .overlay { SelectionRing(on: state.isSelected(.fader(fader)), radius: 14) }
            .contentShape(Rectangle())
            .onHover { hovering = $0 }
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { gesture in
                        if !active {
                            active = true
                            begin(at: gesture.startLocation.y)
                        }
                        guard let drag else { return }
                        session.setVolume(channel, percent: drag.percent + (drag.y - gesture.location.y) / travel * 100)
                    }
                    .onEnded { _ in
                        active = false
                        drag = nil
                    })
            .focusable(enabled)
            .focused($focused)
            .focusEffectDisabled()
            .modifier(FocusRing(focused: focused, radius: 14))
            .onKeyPress(keys: [.upArrow, .rightArrow]) { _ in nudge(1) }
            .onKeyPress(keys: [.downArrow, .leftArrow]) { _ in nudge(-1) }
            .onKeyPress(.pageUp) { nudge(10) }
            .onKeyPress(.pageDown) { nudge(-10) }
            .onKeyPress(.home) { nudge(100) }
            .onKeyPress(.end) { nudge(-100) }
            .onKeyPress(keys: [.space, .return]) { _ in
                state.pick(.fader(fader), session: session)
                return .handled
            }
            .accessibilityElement()
            .accessibilityLabel("Fader \(fader.letter), \(channel.label)")
            .accessibilityValue(session.percentText(channel))
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: _ = nudge(1)
                case .decrement: _ = nudge(-1)
                @unknown default: break
                }
            }
            .accessibilityAction { state.pick(.fader(fader), session: session) }
    }

    /// Début du geste : choisit le fader ; sur l'écran Mixeur, prépare le glissement. Un clic loin
    /// du capuchon l'amène sous le pointeur.
    private func begin(at y: Double) {
        let onMixer = state.screen == .mix
        state.pick(.fader(fader), session: session)
        guard onMixer else { return }
        var percent = session.percent(channel)
        let bottom = (Geo.cap0 - Geo.zoneY) * Geo.scale
        if abs(y - (bottom - percent / 100 * travel)) > (Geo.capH / 2 + 22) * Geo.scale {
            percent = max(0, min(100, (bottom - y) / travel * 100))
            session.setVolume(channel, percent: percent)
        }
        drag = (y, percent)
    }

    private func nudge(_ step: Double) -> KeyPress.Result {
        session.setVolume(channel, percent: (session.percent(channel) + step).rounded())
        return .handled
    }
}

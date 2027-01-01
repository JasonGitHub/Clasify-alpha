import ClasifyCore
import SwiftUI

/// The Pocket skin from the mockup: a silver or black pocket player with an LCD and a click wheel.
/// It renders `state` and sends input actions. It holds no logic.
public struct PocketSkin: View {
    /// The device's size in points, as in the mockup: the photo's shape.
    public static let classicSize = CGSize(width: 366, height: 613)
    /// The classic's size, as the device shows with the Body setting off.
    public static let size = classicSize
    /// CLA-196: the device that shows for a state: the Body setting's (`body.on`), else as `size`.
    /// The window follows it, so a Body change resizes the window at once.
    @MainActor public static func size(_ state: AppState) -> CGSize {
        #if os(macOS)
        K3DBody.shown(state).size
        #else
        classicSize
        #endif
    }

    let state: AppState
    let send: @MainActor (Action) -> Void
    /// False in snapshot tests. See `ClickWheel.catchesScroll`.
    var interactive = true
    /// A wheel button drawn pressed, for snapshot tests and the 3D front's picture.
    var pressed: ClickWheel.Zone?
    /// CLA-119: the wheel key drawn as under the pointer, for the 3D front's picture.
    var hovered: ClickWheel.Zone?
    /// For tests: the color fade drawn at this fraction, from 0 (Silver) to 1 (Black).
    var fade: Double?
    /// CLA-202: the iPhone body, which fills the phone (`PhoneBody`).
    var phone = false

    @ReduceMotion private var reduceMotion
    /// CLA-402: the album screen's background pictures, shared with its dark copy (`DarkScreen`
    /// draws the screen again, with its own state).
    @State private var innerCache: InnerBackdropCache
    /// The small device on a setup screen: no glow, no fingertip dot, no keys and no drop shadow.
    @Environment(\.pocketPreview) private var preview
    /// SPIKE (CLA-101): off while the 3D flip draws this shadow itself.
    @Environment(\.pocketDropShadow) private var dropShadow
    @Environment(\.pocketShadowCopy) private var shadowCopy
    /// Changes 289 and 290: a color spin sets the color, with no fade.
    @Environment(\.spinColor) private var spinColor
    /// The frame test: this device reports the color it draws (`K3DFrameLog`).
    @Environment(\.reportsColor) private var reportsColor

    public init(state: AppState, send: @escaping @MainActor (Action) -> Void) {
        self.state = state
        self.send = send
        _innerCache = State(initialValue: InnerBackdropCache())
    }

    /// CLA-202: the iPhone body, which fills the view it is given, safe area included.
    public init(phoneState state: AppState, send: @escaping @MainActor (Action) -> Void) {
        self.state = state
        self.send = send
        self.phone = true
        _innerCache = State(initialValue: InnerBackdropCache())
    }

    init(state: AppState, interactive: Bool, pressed: ClickWheel.Zone? = nil, hovered: ClickWheel.Zone? = nil, fade: Double? = nil, phone: Bool = false,
         innerCache: InnerBackdropCache? = nil) {
        self.phone = phone
        _innerCache = State(initialValue: innerCache ?? InnerBackdropCache())
        self.state = state
        self.send = { _ in }
        self.interactive = interactive
        self.pressed = pressed
        self.hovered = hovered
        self.fade = fade
    }

    public var body: some View {
        face
            // Keys come through a window-level monitor, not SwiftUI focus (CLA-79).
            .catchesKeys(interactive && !preview) { key($0, repeated: $1) }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(
                "myPod pocket player. Arrow keys scroll, Return selects, Escape goes back, Space plays or pauses, S and R change shuffle and repeat.")
            #if os(macOS)
            // The window frame test (Jason's recording 13:10 JST 12-04): the color this device
            // draws, at each change, so a frame in the wrong color shows in the log at any frame rate.
            .onChange(of: color, initial: true) { _, color in
                if reportsColor && !preview, let sink = K3DFrameLog.sink { sink("pocket color=\(color.rawValue)") }
            }
            #endif
    }

    /// CLA-202: the body drawn, with its screen's measures. The screens read only the measures,
    /// so a new body is one more case here and in `PocketBodyPart`, and no `if` in the screens.
    private var part: PocketBodyPart {
        if phone { return state.phoneScreen == .short ? .phone43 : .phone }  // the Duo's outer display
        #if os(macOS)
        // CLA-196: the nano with the Body setting (`body.on`), also as a setup screen's small device.
        if state.shownBody == .nano { return .nano(K3DBody.NanoColor(color)) }
        #endif
        return .classic  // also inside a nano's setup screen
    }

    private var face: some View {
        Group {
            if phone && state.innerShows {
                // Plan part 10: the album screen, full window (it ignores the safe area), in
                // place of the phone body on the Duo's inner display or an iPhone on its side.
                // CLA-402: the same Keep Screen On dark look (CLA-226) and Brightness dim (CLA-360)
                // as the phone's screen, over the whole window.
                DarkScreen(dark: state.backlightDark) {
                    InnerAlbumScreen(state: state, cache: innerCache, input: input).overlay {
                        if state.features.brightness { ScreenDim(dim: state.screenDim, fades: state.top.screen == .brightness) }
                    }
                }
                .environment(\.innerBackdropCache, innerCache)  // the song list's scroll, for the dark copy
                .ignoresSafeArea()
            } else {
                switch part {
                case .classic: classic
                case .phone, .phone43: phoneBody
                #if os(macOS)
                case .nano(let color): nano(color)
                #endif
                }
            }
        }
        .environment(\.pocketMeasures, part.measures)
    }

    #if os(macOS)

    /// CLA-196: the nano: the classic's 2D drawing (`NanoBody`, card BL) on the 3D
    /// nano's shape, with the screen on its LCD and the classic's wheel on its wheel, the labels
    /// on the 3D model's spots. The 3D nano's front shows this picture as its 2D layer, so the
    /// device does not change at the start or the end of a turn.
    private func nano(_ color: K3DBody.NanoColor) -> some View {
        let b = K3DBody.nano(color), lcd = K3DTry.lcd(b), wheel = K3DTry.wheel(b), black = color == .black
        return ZStack(alignment: .topLeading) {
            PocketScreen(state: state, input: input, bezel: false)
                .offset(x: lcd.minX, y: lcd.minY)
            ClickWheel(
                input: input, color: black ? .black : .silver, catchesScroll: interactive,
                glowFrom: glowFrom, fingerFrom: fingerFrom, label: labelGlow, pressed: pressed, hovered: hovered,
                wheelSize: wheel.box.width, buttonRadius: wheel.button, labelSpots: K3DTry.nanoLabels,
                buttonTint: K3DTry.tint(color))
                .offset(x: wheel.box.minX, y: wheel.box.minY)
        }
        .frame(width: b.width, height: b.height, alignment: .topLeading)
        .background { NanoBody(color: color, shadow: !preview && dropShadow, copy: !preview && shadowCopy) }
    }
    #endif

    /// CLA-202: the iPhone body: the screen with no bezel and the flat wheel on black.
    private var phoneBody: some View {
        let parts = BuildParts.of(state.shownBuild, custom: state.custom)  // CLA-408
        // CLA-455: straight to the store, not through `input`: its click and its tap are not made here.
        // CLA-461: a touch on the switch lights the dark screen; on a lit one it starts the clocks again.
        let hold = state.features.holdSwitch && state.holdSwitchShown
            ? HoldSwitch.Setting(on: state.hold, touch: { send(.wake) }, tap: { send(.holdTap) }, slide: { send(.holdSlide) },
                                 send: { send(.setHold($0)) }) : nil
        return PhoneBody(screenHeight: part.measures.screenHeight, short: part == .phone43, parts: parts, hold: hold) {
            // CLA-226: Keep Screen On's dark state, over the screen only.
            // CLA-360: the Brightness setting dims the drawn screen, inside the dark state's content,
            // so Screen On's dark copy is drawn from the dimmed screen.
            DarkScreen(dark: state.backlightDark) {
                // CLA-366: a step on the Brightness screen fades; nothing else does.
                PocketScreen(state: state, input: input, bezel: false).overlay {
                    if state.features.brightness { ScreenDim(dim: state.screenDim, fades: state.top.screen == .brightness) }
                }
            }
        } wheel: { side, button in
            ClickWheel(
                input: input, follows: state.wheelFollows, letters: state.lettersFollowThumb, color: .black, catchesScroll: interactive,
                glowFrom: glowFrom, fingerFrom: fingerFrom, label: labelGlow, pressed: pressed, hovered: hovered,
                wheelSize: side, buttonRadius: button,
                // Classic feel (Designer 2): the play mark's bottom stays 17 wheel units above the wheel's bottom.
                labelSpots: ClickWheel.labelSpots(size: side).merging([.play: CGPoint(x: side / 2, y: (ClickWheel.size - 17 - 9.6 * ClickWheel.Flat.glyphScale / 2) * side / ClickWheel.size)]) { $1 },
                flat: state.features.bodyBuild ? .phone(parts: parts) : .phone(color: state.wheelColor), pressAreas: .quarters, lean: Self.lean(pressed, side: side), holdsCenter: state.centerHoldAdds,  // CLA-248; #809
                centerLight: Self.centerLight(on: state.top.screen), held: state.hold, dark: state.backlightDark)
        }
        .environment(\.firstRunOpening, opening)
        .modifier(PhonePalette(state: state))
    }

    /// A picture's pressed key (`pressed`) leans the wheel as a finger on its label does.
    private static func lean(_ pressed: ClickWheel.Zone?, side: CGFloat) -> ClickWheel.Lean {
        guard let pressed, let spot = ClickWheel.labelSpots(size: side)[pressed] else { return .init() }
        return .press(at: spot, size: side)
    }

    /// iPhone first run "Fade in": a launch on Hello opens with one line of light that draws the
    /// wheel and the screen (mock 26, opening 2). Not with Reduce Motion: the device is there.
    private var opening: FirstRunOpening? {
        guard !preview, !reduceMotion, state.helloOpens else { return nil }
        return FirstRunOpening(from: state.helloAt, waiting: !state.arrived)
    }

    /// The classic device.
    private var classic: some View {
        // The bezel and the wheel, centered, with the mockup's 55.8 point gap between them.
        VStack(spacing: 55.8) {
            PocketScreen(state: state, input: input)
            ClickWheel(
                input: input, color: color, catchesScroll: interactive,
                glowFrom: glowFrom, fingerFrom: fingerFrom, label: labelGlow, pressed: pressed, hovered: hovered)
                .animation(colorFade, value: color)
        }
        // The mockup's 24.8 point padding starts inside the 1 point border.
        .padding(.top, 25.8)
        .frame(width: Self.classicSize.width, height: Self.classicSize.height, alignment: .top)
        .background {
            // A new color crossfades in 0.45 s (card AW, changes 150 and 203).
            Bodies(black: fade ?? (color == .black ? 1 : 0), shadow: !preview && dropShadow, copy: !preview && shadowCopy)
                .animation(colorFade, value: color)
        }
    }

    /// The device's color: the state's, or a color spin's (changes 289 and 290).
    private var color: DeviceColor { spinColor ?? state.shownColor }
    /// A new color fades in, except during a spin: the spin changes it.
    private var colorFade: Animation? { spinColor == nil ? .easeInOut(duration: ColorPick.colorFade) : nil }

    /// The center glows on Hello from 13 s (from the start with Reduce Motion), and on the color
    /// pick from the first turn.
    private var glowFrom: Double? {
        if preview { return nil }
        switch state.top.screen {
        case .hello where state.firstRunFade:  // iPhone first run: after the one writing
            return state.helloAt + (reduceMotion ? 0 : (state.helloOpens ? FirstHello.opening : 0) + FirstHello.glowAt)
        case .hello: return state.helloAt + (reduceMotion ? 0 : Hello.glowAt)
        case .pay where state.payStep == .join: return state.payOpenedAt  // spec D: at once, as the join hint
        case .color where state.colorTurnAt > 0, .pickBody where state.colorTurnAt > 0: return state.colorTurnAt  // CLA-196
        default: return nil
        }
    }

    /// The wheel label of the first-time hint that shows (card BA, change 151).
    private var labelGlow: ClickWheel.LabelGlow? {
        guard !preview, let hint = state.hint, hint.onDevice else { return nil }
        let zones: [ClickWheel.Zone] = switch hint {
        case .menu, .tourMenu: [.menu]
        case .playPause, .tourPlay: [.play]
        case .next: [.next]
        case .tourNext: [.prev, .next]
        case .tourMenuBar, .tourTurn: []  // not on the device (`onDevice`)
        }
        return ClickWheel.LabelGlow(zones: zones, from: state.hintAt, breathes: Self.hintBreathes(hint))
    }

    /// First run v2 (spec section 3): the tour's Play step breathes, and (Jason 07:27 JST 12-18)
    /// its Next and MENU steps with the same light and breath. The Now Playing Play hint and the
    /// other hints keep the built glow.
    nonisolated static func hintBreathes(_ hint: Hint) -> Bool { hint == .tourPlay || hint == .tourNext || hint == .tourMenu }

    /// First run v2 (spec section 3): only the first run's Center hint on Hello takes the cool
    /// white light and wrap. The pay join hint and the color pick keep the built glow.
    nonisolated static func centerLight(on screen: Screen) -> Bool { screen == .hello }

    /// The fingertip dot shows the turn on the color pick until the first turn (card BQ, change
    /// 287). Not with Reduce Motion, as the AW comet before it.
    private var fingerFrom: Double? {
        // CLA-196: Pick Your myPod shows the turn as the color step does.
        guard !preview, !reduceMotion, [.color, .pickBody].contains(state.top.screen), state.colorTurnAt == 0 else { return nil }
        return state.colorAt
    }

    /// The device body, card BL v3 (CLA-101): BL's tone, side shade and top line, its 1 point
    /// edge and the matte grain.
    /// CLA-196: `size` and `radius` are the nano's with the Body setting; the classic's by default.
    static func device(_ color: DeviceColor, size: CGSize = BL.classic, radius: CGFloat = 34) -> some View {
        let black = color == .black
        let shape = RoundedRectangle(cornerRadius: radius)
        return BL.body(black: black, size: size, radius: radius)
            .overlay { shape.strokeBorder(Color.black.opacity(BL.edge(black: black)), lineWidth: 1) }
            .overlay {
                Grain.image.resizable(resizingMode: .tile)
                    .clipShape(RoundedRectangle(cornerRadius: radius - 1))
                    .padding(1)
                    .opacity(BL.grain(black: black))
                    .blendMode(.overlay)
            }
            .compositingGroup()  // so its opacity in the color fade applies to the body as a whole
    }

    /// How much lower than the device the shadow's shape starts.
    static let shadowDrop: CGFloat = 20

    /// The drop shadow's color at a point of the color fade: #1e1e1e at 30% for Silver, black at
    /// 45% for Black.
    static func shadowColor(_ black: Double) -> Color {
        let gray = Double(0x1e) / 255 * (1 - black)
        return Color(.sRGB, red: gray, green: gray, blue: gray, opacity: 0.3 + 0.15 * black)
    }

    /// The mockup's keys: arrows turn the wheel and skip, Return selects, Escape and Delete go back,
    /// Space plays, S and R change shuffle and repeat.
    /// CLA-183, card CS: on Search, the keys type. A letter, a number or Space types, Delete
    /// removes the last character, Return selects or opens, Escape is MENU and ↑/↓ turn the
    /// wheel. ←/→, S and R are no shortcuts there. Other keys pass on to the menus.
    static func action(for key: KeyEquivalent, searching: Bool = false) -> Action? {
        if searching {
            switch key {
            case .upArrow: return .wheel(-1)
            case .downArrow: return .wheel(1)
            case .return: return .select
            case .escape: return .menu
            case .delete: return .searchDelete
            default: return Search.types(key.character) ? .searchType(key.character) : nil
            }
        }
        return switch key {
        case .upArrow: .wheel(-1)
        case .downArrow: .wheel(1)
        case .return: .select
        case .escape, .delete: .menu
        case .space: .play
        case .rightArrow: .next
        case .leftArrow: .prev
        case "s", "S": .toggleShuffle
        case "r", "R": .cycleRepeat
        default: nil
        }
    }

    /// Sends the action for a key. Returns false for a key the device does not use, so it goes on
    /// to the menus.
    private func key(_ key: KeyEquivalent, repeated: Bool) -> Bool {
        guard let action = Self.action(for: key, searching: state.top.screen == .search) else { return false }
        if !repeated || Self.repeats(action) {
            input(action)
            if case .wheel = action { send(.inputUsed(.wheelKeys)) }  // CLA-97: each repeat is a step
        }
        return true
    }

    /// A held arrow key turns the wheel on, and a held key on Search types again. A held Space,
    /// Return or skip key acts once.
    static func repeats(_ action: Action) -> Bool {
        switch action {
        case .wheel, .searchType, .searchDelete: true  // a held key types again, as in a text field
        default: false
        }
    }

    /// CLA-97: the action only counts how the person gave input (`InputWay`).
    static func counts(_ action: Action) -> Bool {
        if case .inputUsed = action { return true }
        return false
    }

    /// CLA-257: the view sends the second step of a cover tap itself. The tap clicked already.
    static func followsTap(_ action: Action) -> Bool {
        if case .nowCoverFly = action { return true }
        return false
    }
    /// CLA-455: the hold switch. Its one click comes with its tap when hold really changed
    /// (`Store.onHoldChange`), so never here too.
    static func isHold(_ action: Action) -> Bool {
        if case .setHold = action { return true }
        return false
    }
    /// CLA-306 (Jason 11:16 and 12:08 JST 12-15): a Cover Flow finger move or lift. It makes no
    /// click sound; the click and tap per cover come from the store (`onFlowTick`).
    static func fingerMoves(_ action: Action) -> Bool {
        switch action {
        case .flowDrag, .flowLift: true
        // CLA-370: the thumb's follow clicks per cover in the store (`onWheelStep`), as the wheel.
        case .wheelFollow, .wheelFollowEnd, .wheelThumb: true
        // #1228: the album screen's page under a finger (a swipe to close). Each move clicked.
        case .pageDrag, .pageLift: true
        // #1283: the bar's progress line under a finger. Each move and the lift clicked. A tap
        // with no move is `.barSongTap`, a press (`InnerLineFinger.lift`).
        case .lineDrag, .lineLift, .lineCancel: true
        default: false
        }
    }

    /// Whether the action clicks here (with the Clicker setting on): a button press does. A key
    /// that repeats, an input count (CLA-97), a cover tap's second step (CLA-257) and a Cover
    /// Flow finger move (CLA-306) do not. A tap on a cover (`.flowTap`) is a press and clicks.
    static func clicks(_ action: Action) -> Bool {
        !repeats(action) && !counts(action) && !followsTap(action) && !fingerMoves(action) && !isHold(action)
    }

    /// CLA-336 (Jason "Ok" 15:43 JST 12-15): a tap on a side Cover Flow cover does not click
    /// here: it moves the strip, and the store's step gives its one click and tap
    /// (`Store.onFlowTick`); it clicked twice before. A tap on the middle cover (`sel`) is a
    /// press and still clicks here.
    static func clicks(_ action: Action, sel: Int) -> Bool {
        if case .flowTap(let index) = action, index != sel { return false }
        return clicks(action)
    }

    /// Whether a finger's `action` clicks here when it comes on `state`: the Clicker setting is
    /// on and the action is a press (`clicks(_:sel:)`). The iPhone's Simulator walk asks the same
    /// to count the clicks (#1228 sound checks). #1240: on the album screen a cover tap is
    /// compared with the album in the middle at `now` (`innerMiddle(at:)`, as the reducer opens
    /// it), not with the outer screen's row; a side cover's click and tap come from the store
    /// (`Store.onFlowTick`).
    public static func clicksOnInput(_ action: Action, in state: AppState,
                                     at now: Double = Date.timeIntervalSinceReferenceDate) -> Bool {
        // CLA-461: with hold on, only a press on the wheel clicks.
        state.clicker && !state.holdMutes(action) && clicks(action, sel: state.innerShows ? state.innerMiddle(at: now) : state.top.sel)
    }

    /// A button press clicks when the Clicker setting is on. A wheel step clicks in the app,
    /// and only when it moved something. Then it sends the action.
    private func input(_ action: Action) {
        // CLA-97: `.inputUsed` only counts the step next to it, so it does not click.
        if Self.clicksOnInput(action, in: state) { Clicker.shared.click() }
        send(action)
    }
}

/// CLA-202: a body that `PocketSkin` draws around the one set of screens. Each gives the
/// measures of its screen (`PocketMeasures`); the screens never ask which body it is.
enum PocketBodyPart: Equatable {
    /// The classic, in its device color: the Mac's measures.
    case classic
    /// CLA-202: the iPhone body (`PhoneBody`).
    case phone
    /// iPhone Duo outer display (Jason's BUILD OK 01:00 JST 12-23): the iPhone body with the 4:3 screen.
    case phone43
    #if os(macOS)
    /// CLA-196: the nano in its color. Its screen is its LCD's height.
    case nano(K3DBody.NanoColor)
    #endif

    @MainActor var measures: PocketMeasures {
        switch self {
        case .classic: PocketMeasures()
        case .phone: .phone
        case .phone43: .phone43
        #if os(macOS)
        case .nano(let color):
            PocketMeasures(screenHeight: K3DTry.lcd(K3DBody.nano(color)).height, nowTextTops: PocketMeasures.nanoTextTops)
        #endif
        }
    }
}

/// The two device bodies and their one drop shadow, at a point of the color fade (CLA-100).
/// The Silver body stays opaque, and the Black body fades in over it, so the desktop never
/// shows through. One shadow sits under both and changes its color, so Black has no double shadow.
private struct Bodies: View, Animatable {
    /// 0 is Silver, 1 is Black.
    var black: Double
    /// The drop shadow shows: not on a setup screen's small device, nor while the 3D flip draws it.
    let shadow: Bool
    /// CLA-299 step 2: with no shadow, the shadow's black copy still lies under the body
    /// (`pocketShadowCopy`).
    var copy = false

    // `Animatable` is nonisolated while `View` is on the main actor. `black` is a plain Double
    // in a value type, so reading and writing it from any isolation is safe.
    nonisolated var animatableData: Double {
        get { black }
        set { black = newValue }
    }

    var body: some View {
        ZStack {
            if shadow {
                // The shadow comes from a hidden copy of the body that starts lower, so it does not
                // reach above the device into the window's small top margin (CLA-94). The opaque
                // body above always covers it.
                RoundedRectangle(cornerRadius: 34).fill(Color.black).padding(.top, PocketSkin.shadowDrop)
                    .shadow(color: PocketSkin.shadowColor(black), radius: 20, y: 20)
            } else if copy {
                RoundedRectangle(cornerRadius: 34).fill(Color.black).padding(.top, PocketSkin.shadowDrop)
            }
            // Hidden once the fade ends, so no Silver shows at Black's soft outer edge.
            PocketSkin.device(.silver).opacity(black < 1 ? 1 : 0)
            PocketSkin.device(.black).opacity(black)
        }
    }
}

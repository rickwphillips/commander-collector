import SwiftUI

/// What an in-panel overlay should show. A seat owns one of these at a time;
/// every control in the panel asks for its overlay through this binding so
/// the overlay renders at the panel root (rotated with the seat), never as a
/// system sheet.
indirect enum SeatOverlay: Equatable, Identifiable {
    case stateMenu
    case rules(title: String, text: String)
    case focus(FocusTarget)
    case snapshot(sourceIdx: Int, partner: Bool)
    /// The zoomable card. `back` is the overlay to return to on close (the
    /// snapshot panel it was opened from), or nil to close everything.
    case preview(name: String, back: SeatOverlay? = nil)
    case concedeConfirm
    case qr
    /// Phone: a drawer opened over the seat, so the life row never moves.
    case drawer(SeatDrawer)

    var id: String {
        switch self {
        case .stateMenu: "menu"
        case .rules(let t, _): "rules-\(t)"
        case .focus(let f): "focus-\(f.id)"
        case .snapshot(let s, let p): "snap-\(s)-\(p)"
        case .preview(let n, _): "preview-\(n)"
        case .concedeConfirm: "concede"
        case .qr: "qr"
        case .drawer(let d): "drawer-\(d)"
        }
    }
}

enum SeatDrawer: String { case commanderDamage, counters }

/// Which counter a focus modal edits.
enum FocusTarget: Equatable {
    case life
    case poison
    case energy
    case experience
    case speed
    case tax(partner: Bool)
    case commanderDamage(sourceIdx: Int, partner: Bool)
    /// Two-Headed Giant: a named pilot's own counter.
    case memberEnergy(idx: Int)
    case memberExperience(idx: Int)
    case memberSpeed(idx: Int)
    case memberTax(idx: Int, partner: Bool)

    var id: String {
        switch self {
        case .life: "life"
        case .poison: "poison"
        case .energy: "energy"
        case .experience: "xp"
        case .speed: "speed"
        case .tax(let p): "tax-\(p)"
        case .commanderDamage(let s, let p): "cmd-\(s)-\(p)"
        case .memberEnergy(let i): "m-energy-\(i)"
        case .memberExperience(let i): "m-xp-\(i)"
        case .memberSpeed(let i): "m-speed-\(i)"
        case .memberTax(let i, let p): "m-tax-\(i)-\(p)"
        }
    }
}

/// Sizes for a stepper row; the web scales these to the viewport, the seat
/// panel picks a set from its own height.
struct StepperSize {
    var buttonFont: CGFloat = 20
    var valueFont: CGFloat = 18
    var buttonWidth: CGFloat = 32
    var buttonHeight: CGFloat = 30
    var valueWidth: CGFloat = 30
    var labelFont: CGFloat = 12
    static let compact = StepperSize(buttonFont: 17, valueFont: 15, buttonWidth: 28, buttonHeight: 26, valueWidth: 26, labelFont: 11)
}

/// The one counter primitive (web `StepperControl`): optional glyph + label,
/// `− value +` with long-press ±5 and a transient "+5"/"−5" tip, an optional
/// `/max` denominator (or a reserved blank so sibling rows align), and tap the
/// value to open the focus modal through `overlay`.
struct StepperControl<Label: View>: View {
    let value: Int
    /// Shown in place of the number (speed reads "MAX" at 4), in the same slot.
    var valueText: String? = nil
    var color: Color = .primary
    var max: Int? = nil
    var reserveMax = false
    var disableDec = false
    var glass = false
    var size: StepperSize = .init()
    var valueBlur: CGFloat = 0
    var focus: FocusTarget? = nil
    /// Accessibility prefix for UI tests: `<id>-dec`, `<id>-value`, `<id>-inc`.
    var identifier: String? = nil
    @Binding var overlay: SeatOverlay?
    /// An extra line under the stepper, inside the same backing.
    var footer: AnyView? = nil
    let onChange: (Int) -> Void
    @ViewBuilder let label: () -> Label
    /// Phone: the drawers are too narrow for `− value +`, so the row shows
    /// the value alone as a button and every change goes through the focus
    /// modal. (The life total keeps its own buttons; see `SeatPanel`.)
    @Environment(\.compactTable) private var compact

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
        HStack(spacing: 4) {
            label()
                .frame(maxWidth: .infinity, alignment: .leading)
            if !compact { StepButton(symbol: "minus", size: size, disabled: disableDec, id: identifier.map { "\($0)-dec" }) { onChange($0 ? -5 : -1) } }
            Text(valueText ?? "\(value)")
                .font(.system(size: compact ? size.valueFont * 1.15 : size.valueFont, weight: .bold).monospacedDigit())
                .foregroundStyle(color)
                .lineLimit(1).minimumScaleFactor(0.4)
                .frame(minWidth: compact ? size.valueWidth * 1.6 : size.valueWidth, maxWidth: valueText == nil ? nil : (compact ? size.valueWidth * 1.6 : size.valueWidth), minHeight: compact ? size.buttonHeight : 0)
                .background { if compact { RoundedRectangle(cornerRadius: 6).fill(Color.primary.opacity(0.08)) } }
                .blur(radius: valueBlur)
                .contentTransition(.numericText(value: Double(value)))
                .animation(.snappy(duration: 0.25), value: value)
                .contentShape(Rectangle())
                .accessibilityIdentifier(identifier.map { "\($0)-value" } ?? "")
                .onTapGesture { if let focus { overlay = .focus(focus) } }
            if !compact { StepButton(symbol: "plus", size: size, disabled: false, id: identifier.map { "\($0)-inc" }) { onChange($0 ? 5 : 1) } }
            if let max {
                // Same slot as the reserved blank, so a one-digit max ("/4")
                // does not pull its row's buttons out of line with the rest.
                Text("/00").font(.system(size: size.labelFont)).hidden().fixedSize().layoutPriority(1)
                    .overlay(alignment: .leading) { Text("/\(max)").font(.system(size: size.labelFont)).foregroundStyle(.secondary).fixedSize() }
            } else if reserveMax {
                Text("/00").font(.system(size: size.labelFont)).hidden().fixedSize()
            }
        }
        if let footer { footer }
        }
        .padding(.horizontal, 4)
        .padding(.vertical, 2)
        .background(GlassBacking(active: glass))
    }
}

/// `−` / `+`: tap for ±1, hold 0.5 s for ±5 (then a "+5" tip for 0.7 s). A
/// completed hold swallows the trailing tap, as the web's guardClick does.
struct StepButton: View {
    let symbol: String
    var size: StepperSize = .init()
    var disabled = false
    var id: String? = nil
    /// true when the hold fired (±5), false for a tap (±1).
    let action: (Bool) -> Void
    @State private var tip = false
    @State private var fired = false
    @State private var tick = 0

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size.buttonFont * 0.7, weight: .bold))
            .frame(width: size.buttonWidth, height: size.buttonHeight)
            .foregroundStyle(disabled ? Color.secondary.opacity(0.4) : Color.primary)
            .contentShape(Rectangle())
            .accessibilityIdentifier(id ?? "")
            .overlay(alignment: .top) {
                if tip {
                    Text(symbol == "minus" ? "−5" : "+5")
                        .font(.caption2.bold()).padding(.horizontal, 6).padding(.vertical, 2)
                        .background(Capsule().fill(Color(.systemGray)))
                        .foregroundStyle(.white)
                        .offset(y: -22)
                        .transition(.opacity)
                }
            }
            .onTapGesture {
                guard !disabled else { return }
                if fired { fired = false; return }
                SoundService.shared.playClick()
                action(false); tick += 1
            }
            .onLongPressGesture(minimumDuration: 0.5) {
                guard !disabled else { return }
                fired = true
                SoundService.shared.playClick()
                action(true); tick += 1
                withAnimation { tip = true }
                Task { try? await Task.sleep(for: .milliseconds(700)); withAnimation { tip = false } }
            }
            .sensoryFeedback(.increase, trigger: tick)
            .disabled(disabled)
    }
}

/// Enlarged counter editor (web `ControlFocusModal`): big value, ±1 buttons,
/// ±5 row. Rendered at the panel root so it faces the seat's player.
struct FocusModal: View {
    let title: String
    let value: Int
    /// Shown in place of the number (speed reads "MAX" at 4).
    var valueText: String? = nil
    var color: Color = .primary
    var disableDec = false
    let onChange: (Int) -> Void
    let onClose: () -> Void
    @Environment(\.colorScheme) private var scheme
    @Environment(\.compactTable) private var compact

    var body: some View {
        ZStack {
            Color.black.opacity(0.6).onTapGesture(perform: onClose)
            VStack(spacing: compact ? 4 : 10) {
                HStack {
                    Text(title).font(.system(size: compact ? 13 : 15, weight: .bold)).lineLimit(1).minimumScaleFactor(0.75).truncationMode(.tail)
                    Spacer(minLength: 4)
                    Button(action: onClose) { Image(systemName: "xmark").font(.footnote.bold()).padding(.horizontal, 8).padding(.vertical, 2).contentShape(Rectangle()) }.foregroundStyle(.secondary).accessibilityIdentifier("focus-close")
                }
                HStack(spacing: gap) {
                    bigButton("minus", disabled: disableDec) { SoundService.shared.playClick(); onChange(-1) }.accessibilityIdentifier("focus-dec")
                    Text(valueText ?? "\(value)")
                        .font(.system(size: compact ? 44 : 64, weight: .black).monospacedDigit())
                        .foregroundStyle(color)
                        .lineLimit(1).minimumScaleFactor(0.6)
                        .frame(minWidth: numberWidth, maxWidth: compact ? 90 : nil)
                        .contentTransition(.numericText(value: Double(value)))
                        .animation(.snappy, value: value)
                        .accessibilityIdentifier("focus-value")
                    bigButton("plus", disabled: false) { SoundService.shared.playClick(); onChange(1) }.accessibilityIdentifier("focus-inc")
                }
                HStack(spacing: gap) {
                    Button("−5") { SoundService.shared.playClick(); onChange(-5) }.disabled(disableDec).frame(width: 56, height: fiveHeight).accessibilityIdentifier("focus-dec5")
                    Text("±5").font(.caption).foregroundStyle(.secondary).frame(minWidth: numberWidth)
                    Button("+5") { SoundService.shared.playClick(); onChange(5) }.frame(width: 56, height: fiveHeight).accessibilityIdentifier("focus-inc5")
                }
                .font(.footnote.bold())
            }
            .padding(compact ? 8 : 16)
            // Capped on a phone: a long commander name shortens, it never widens this.
            .frame(minWidth: compact ? nil : 220, maxWidth: compact ? 214 : nil)
            .background(RoundedRectangle(cornerRadius: 14).fill(Theme.menuBackground(scheme)).shadow(radius: 16))
            .padding(compact ? 3 : 12)
        }
    }

    // A phone's shared-edge seat is about 222 x 141 pt, and all of this has to
    // fit inside it.
    private var gap: CGFloat { compact ? 8 : 14 }
    private var numberWidth: CGFloat { compact ? 64 : 90 }
    private var fiveHeight: CGFloat { compact ? 30 : 36 }

    private func bigButton(_ symbol: String, disabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: compact ? 24 : 30, weight: .bold)).frame(width: compact ? 48 : 64, height: compact ? 48 : 64)
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .foregroundStyle(disabled ? Color.secondary.opacity(0.4) : Color.primary)
    }
}

/// Frosted panel behind a control cluster while a busy animation runs, so the
/// numbers stay readable (web `glassBackingSx`). Padding is constant so the
/// toggle causes no layout shift; only the fill fades.
struct GlassBacking: View {
    let active: Bool
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        RoundedRectangle(cornerRadius: 8)
            .fill(scheme == .dark ? Color(red: 16/255, green: 14/255, blue: 12/255).opacity(0.34) : Color(red: 250/255, green: 248/255, blue: 244/255).opacity(0.44))
            .background(RoundedRectangle(cornerRadius: 8).fill(.ultraThinMaterial))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(scheme == .dark ? .black.opacity(0.4) : Color(hex: 0x5C5244).opacity(0.3), lineWidth: 1))
            .opacity(active ? 1 : 0)
            .animation(active ? .easeInOut(duration: 1.5) : .easeInOut(duration: 0.4), value: active)
            .allowsHitTesting(false)
    }
}


/// A transparent gesture layer: tap for one action, hold 0.5 s for another;
/// a completed hold swallows the trailing tap.
struct HoldOrTap: UIViewRepresentable {
    let onTap: () -> Void
    let onHold: () -> Void

    func makeUIView(context: Context) -> UIView {
        let v = UIView()
        v.backgroundColor = .clear
        v.isAccessibilityElement = false
        let hold = UILongPressGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.held(_:)))
        hold.minimumPressDuration = 0.5
        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.tapped))
        tap.require(toFail: hold)
        v.addGestureRecognizer(hold)
        v.addGestureRecognizer(tap)
        return v
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        context.coordinator.onTap = onTap
        context.coordinator.onHold = onHold
    }

    func makeCoordinator() -> Coordinator { Coordinator(onTap: onTap, onHold: onHold) }

    final class Coordinator: NSObject {
        var onTap: () -> Void
        var onHold: () -> Void
        init(onTap: @escaping () -> Void, onHold: @escaping () -> Void) { self.onTap = onTap; self.onHold = onHold }
        @objc func tapped() { onTap() }
        @objc func held(_ g: UILongPressGestureRecognizer) { if g.state == .began { onHold() } }
    }
}

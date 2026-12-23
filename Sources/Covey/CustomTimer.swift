import SwiftUI

/// The little window behind "Custom…".
@MainActor
enum CustomTimerWindow {
    private static let window = AppWindow(title: "Custom Timer", floats: true)

    static func show(for timer: CountdownTimer) {
        window.show {
            CustomTimerForm(start: { seconds in
                timer.start(seconds)
                window.close()
            }, cancel: window.close)
        }
    }
}

/// Hours, minutes and seconds as typed. "90" minutes is fine and means an hour and a half.
struct TimerInput: Equatable {
    var hours = "", minutes = "", seconds = ""

    init(_ total: Int) {
        if total >= 3600 { hours = String(total / 3600) }
        minutes = String(total / 60 % 60)
        if total % 60 > 0 { seconds = String(total % 60) }
    }

    /// Nil when there is nothing to count, or a day or more.
    var total: Int? {
        let sum = (Int(hours) ?? 0) * 3600 + (Int(minutes) ?? 0) * 60 + (Int(seconds) ?? 0)
        return (1..<86400).contains(sum) ? sum : nil
    }

    static func digits(_ text: String) -> String { String(text.filter { ("0"..."9").contains($0) }.prefix(3)) }
}

/// Laid out like a timer in Apple's Clock: big digits to type over, units underneath.
struct CustomTimerForm: View {
    var start: (TimeInterval) -> Void
    var cancel: () -> Void

    private enum Unit: Hashable { case hours, minutes, seconds }

    @AppStorage("customTimer") private var last = 20 * 60
    @State private var input = TimerInput(20 * 60)
    @FocusState private var focus: Unit?

    var body: some View {
        VStack(spacing: 20) {
            HStack(alignment: .top, spacing: 2) {
                field("hr", "Hours", $input.hours, .hours)
                colon
                field("min", "Minutes", $input.minutes, .minutes)
                colon
                field("sec", "Seconds", $input.seconds, .seconds)
            }
            HStack {
                Spacer()
                Button("Cancel", action: cancel).keyboardShortcut(.cancelAction)
                Button("Start") {
                    guard let total = input.total else { return }
                    last = total
                    start(TimeInterval(total))
                }
                .keyboardShortcut(.defaultAction)
                .disabled(input.total == nil)
            }
        }
        .padding(20)
        .frame(width: 320)
        .onAppear {
            input = TimerInput(last)
            focus = .minutes
        }
    }

    private static let digits = Font.system(size: 44, weight: .light).monospacedDigit()

    private var colon: some View {
        Text(":").font(Self.digits).foregroundStyle(.tertiary).frame(height: 60).accessibilityHidden(true)
    }

    private func field(_ unit: String, _ label: String, _ text: Binding<String>, _ id: Unit) -> some View {
        VStack(spacing: 4) {
            TextField("", text: Binding(get: { text.wrappedValue }, set: { text.wrappedValue = TimerInput.digits($0) }),
                      prompt: Text("0").foregroundStyle(.tertiary))
                .textFieldStyle(.plain)
                .font(Self.digits)
                .minimumScaleFactor(0.5)
                .multilineTextAlignment(.center)
                .focused($focus, equals: id)
                .frame(height: 60)
                .background(.quaternary.opacity(focus == id ? 1 : 0), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .accessibilityLabel(label)
            Text(unit).font(.subheadline).foregroundStyle(.secondary).accessibilityHidden(true)
        }
        .contentShape(Rectangle())
        .onTapGesture { focus = id }
    }
}

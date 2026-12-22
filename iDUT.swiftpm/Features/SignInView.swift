import GameController
import SwiftUI
import UIKit

/// 第一次打开时看到的页面。
struct WelcomeView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ZStack {
            SeaScene(phase: DayPhase(AppClock.now), horizon: 0.58).ignoresSafeArea()
            VStack(alignment: .leading, spacing: 10) {
                Group {
                    Text("i大工").font(.system(size: 52, weight: .bold, design: .rounded)).accessibilityAddTraits(.isHeader)
                    Text("课表、考试、玉兰卡和校园服务").font(.title3.weight(.medium)).opacity(0.92)
                }
                .foregroundStyle(.white)
                Spacer()
                GlassEffectContainer(spacing: 12) {
                    VStack(spacing: 12) {
                        Button { model.isSigningIn = true } label: {
                            Text("用学号登录").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.glassProminent)
                        Button { model.enterDemo() } label: {
                            Text("先看看演示").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.glass)
                        .tint(Color.primary)
                    }
                    .controlSize(.extraLarge)
                    .font(.headline)
                }
                Text("非官方应用，仅供个人使用")
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(0.8))
                    .frame(maxWidth: .infinity)
                    .padding(.top, 6)
            }
            .padding(.horizontal, 28)
            .padding(.top, 56)
            .padding(.bottom, 20)
            .frame(maxWidth: 480)
        }
    }
}

struct SignInView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var studentNumber = ""
    @State private var password = ""
    @State private var captcha = ""
    @State private var captchaImage: UIImage?
    @State private var needsCaptcha = false
    @State private var remembers = true
    @State private var isWorking = false
    @State private var problem: String?
    @FocusState private var focus: Field?
    /// 用应用自带的键盘输入。Swift Playground 里系统键盘出不来，只能这样打字。
    @State private var usesKeyPad = UserDefaults.standard.bool(forKey: Preference.keyPad)
    @State private var keyPadField = Field.number
    @State private var systemKeyboardShown = false

    private enum Field { case number, password, captcha }

    private var canSubmit: Bool {
        !isWorking && !studentNumber.isEmpty && !password.isEmpty && (!needsCaptcha || !captcha.isEmpty)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if usesKeyPad { keyPadRows } else { fields }
                    if needsCaptcha { captchaRow }
                } footer: {
                    VStack(alignment: .leading, spacing: 8) {
                        if let problem {
                            Label(problem, systemImage: "exclamationmark.circle.fill").foregroundStyle(.red)
                        }
                        Button(usesKeyPad ? "改用系统键盘" : "打不出字？用自带键盘") { switchKeyboard() }
                            .font(.footnote)
                            .buttonStyle(.borderless)
                    }
                }
                Section {
                    Toggle("记住密码", isOn: $remembers)
                } footer: {
                    Text("存在这台设备的钥匙串里，登录状态失效时用它自动重新登录。关掉后，失效时要手动输入。")
                }
                Section {
                    Button(action: submit) {
                        ZStack {
                            Text("登录").opacity(isWorking ? 0 : 1)
                            if isWorking { ProgressView() }
                        }
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glassProminent)
                    .controlSize(.large)
                    .disabled(!canSubmit)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                }
            }
            .navigationTitle("登录")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("取消", systemImage: "xmark") { dismiss() }
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if usesKeyPad {
                    KeyPad(text: keyPadText, doneTitle: isLastField ? "登录" : "下一项") {
                        if isLastField { submit() } else { keyPadField = next(after: keyPadField) }
                    }
                    .disabled(isWorking)
                }
            }
            .task { await watchSystemKeyboard() }
            .task { await openKeyboard() }
        }
        .interactiveDismissDisabled(isWorking)
    }

    @ViewBuilder
    private var fields: some View {
        TextField("学号", text: $studentNumber)
            .textContentType(.username)
            .keyboardType(.asciiCapable)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .focused($focus, equals: .number)
            .submitLabel(.next)
            .onSubmit { focus = .password }
        SecureField("统一认证密码", text: $password)
            .textContentType(.password)
            .focused($focus, equals: .password)
            .submitLabel(needsCaptcha ? .next : .go)
            .onSubmit { needsCaptcha ? (focus = .captcha) : submit() }
    }

    // MARK: 自带键盘

    @ViewBuilder
    private var keyPadRows: some View {
        keyPadRow(.number, "学号", studentNumber)
        keyPadRow(.password, "统一认证密码", String(repeating: "•", count: password.count))
    }

    private func keyPadRow(_ field: Field, _ title: String, _ shown: String) -> some View {
        Button { keyPadField = field } label: {
            HStack(spacing: 2) {
                Text(shown.isEmpty ? title : shown)
                    .foregroundStyle(shown.isEmpty ? Color.secondary : Color.primary)
                    .lineLimit(1)
                    .truncationMode(.head)
                if keyPadField == field {
                    Capsule().fill(Palette.accent).frame(width: 2, height: 20)
                }
                Spacer(minLength: 0)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityValue(field == .password ? "已输入\(password.count)位" : shown)
        .accessibilityAddTraits(keyPadField == field ? .isSelected : [])
    }

    private var keyPadText: Binding<String> {
        switch keyPadField {
        case .number: $studentNumber
        case .password: $password
        case .captcha: $captcha
        }
    }

    private var isLastField: Bool { keyPadField == (needsCaptcha ? .captcha : .password) }

    private func next(after field: Field) -> Field { field == .number ? .password : .captcha }

    private func switchKeyboard() {
        usesKeyPad.toggle()
        focus = usesKeyPad ? nil : .number
    }

    private func watchSystemKeyboard() async {
        for await _ in NotificationCenter.default.notifications(named: UIResponder.keyboardWillShowNotification) {
            systemKeyboardShown = true
        }
    }

    /// 先叫系统键盘。一秒多还没出来，又没接外接键盘，就换成自带键盘。
    private func openKeyboard() async {
        guard !usesKeyPad else { return }
        try? await Task.sleep(for: .milliseconds(400))
        focus = .number
        try? await Task.sleep(for: .milliseconds(1400))
        guard !Task.isCancelled, !systemKeyboardShown, GCKeyboard.coalesced == nil, studentNumber.isEmpty else { return }
        usesKeyPad = true
        focus = nil
    }

    private var captchaRow: some View {
        HStack {
            if usesKeyPad {
                keyPadRow(.captcha, "图片验证码", captcha)
            } else {
                TextField("图片验证码", text: $captcha)
                    .keyboardType(.asciiCapable)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .focused($focus, equals: .captcha)
                    .submitLabel(.go)
                    .onSubmit(submit)
            }
            Button { Task { await reloadCaptcha() } } label: {
                if let captchaImage {
                    Image(uiImage: captchaImage).resizable().scaledToFit().frame(height: 40).clipShape(.rect(cornerRadius: 6))
                } else {
                    Label("换一张", systemImage: "arrow.clockwise")
                }
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("验证码图片，点按换一张")
        }
    }

    private func submit() {
        guard canSubmit else { return }
        isWorking = true
        problem = nil
        focus = nil
        Task {
            defer { isWorking = false }
            do {
                try await model.signIn(
                    studentNumber: studentNumber.trimmingCharacters(in: .whitespaces),
                    password: password, captcha: captcha.trimmingCharacters(in: .whitespaces), remember: remembers
                )
            } catch SchoolError.captchaRequired(let image) {
                problem = needsCaptcha ? "验证码不对，换一张再试" : "学校要求输入图片验证码"
                needsCaptcha = true
                captcha = ""
                captchaImage = Self.decode(image)
                if captchaImage == nil { await reloadCaptcha() }
                if usesKeyPad { keyPadField = .captcha } else { focus = .captcha }
            } catch {
                problem = SchoolError.describe(error)
                captcha = ""
                if needsCaptcha { await reloadCaptcha() }
            }
        }
    }

    private func reloadCaptcha() async {
        let image = await model.captchaImage(studentNumber: studentNumber.trimmingCharacters(in: .whitespaces))
        captchaImage = image.flatMap(Self.decode)
    }

    private static func decode(_ text: String) -> UIImage? {
        let base64 = text.contains(",") ? String(text.split(separator: ",").last ?? "") : text
        return Data(base64Encoded: base64, options: .ignoreUnknownCharacters).flatMap(UIImage.init(data:))
    }
}

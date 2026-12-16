import FreefallCore
import SwiftUI

/// Each editor owns its draft. Editing one service never saves or clears the other.
struct CustomModelFields: View {
    @ObservedObject var state: AppState
    let service: CustomServer.Service
    @ViewState private var endpoint: String
    @ViewState private var model: String
    @ViewState private var key = ""
    @ViewState private var remove = false
    @ViewState private var failed = false
    @ViewState private var confirmHTTP = false

    init(state: AppState, service: CustomServer.Service) {
        self.state = state
        self.service = service
        let saved = service == .llm ? state.customLLM : state.customSTT
        _endpoint = ViewState(initialValue: saved?.baseURL ?? "")
        _model = ViewState(initialValue: saved?.model ?? "")
    }

    private var server: CustomServer? { CustomServer(service: service, endpoint: endpoint, model: model) }
    private var stored: CustomServer? { service == .llm ? state.customLLM : state.customSTT }
    private var savedKey: Bool {
        guard let server else { return false }
        return state.keyIsSaved(server.account)
    }
    private var dirty: Bool { server != stored || !key.isEmpty || remove }
    private var title: String { L10n.string(service.rawValue == "LLM" ? "LLM · Screen and text" : "STT · Speech to text") }

    var body: some View {
        Section {
            row(L10n.string("Endpoint")) {
                TextField("", text: $endpoint, prompt: Text(verbatim: "https://server.example/v1"))
                    .accessibilityLabel(String(format: L10n.string("%@ endpoint"), service.rawValue))
                    .help(String(format: L10n.string("OpenAI-compatible HTTP or HTTPS base URL, or the full URL ending in %@"), service.route))
                    .onChange(of: endpoint) { previous, _ in
                        if CustomServer.address(previous, for: service) != nil { key = "" }
                        remove = false
                        failed = false
                    }
            }
            row(L10n.string("Model")) {
                TextField("", text: $model, prompt: Text(L10n.string("Model ID")))
                    .accessibilityLabel(String(format: L10n.string("%@ model"), service.rawValue))
            }
            row(L10n.string("API key")) {
                if remove {
                    Text(L10n.string("Remove on save")).foregroundStyle(.secondary)
                    Spacer()
                    Button(L10n.string("Undo")) { remove = false }
                } else {
                    SecureField("", text: $key, prompt: Text(savedKey ? L10n.string("Saved in Keychain · type to replace") : L10n.string("Optional")))
                        .accessibilityLabel(String(format: L10n.string("%@ API key"), service.rawValue))
                    if savedKey && key.isEmpty {
                        Button { remove = true } label: { Image(systemName: "trash") }
                            .accessibilityLabel(String(format: L10n.string("Remove %@ key"), service.rawValue))
                            .help(L10n.string("Remove this key when you save"))
                    }
                }
            }
            Button(String(format: L10n.string("Save %@"), service.rawValue)) {
                if server?.insecure == true { confirmHTTP = true } else { save() }
            }
            .disabled(server == nil || !dirty)
            if !endpoint.isEmpty && CustomServer.address(endpoint, for: service) == nil {
                Text(L10n.string("Enter an HTTP or HTTPS URL without login details, a query or a fragment."))
                    .font(T.callout).foregroundStyle(.red)
            } else if server?.insecure == true {
                Text(L10n.string("HTTP sends data and any key without encryption. Use HTTPS when available."))
                    .font(T.callout).foregroundStyle(.orange)
            }
            if failed { Text(L10n.string("Could not update Keychain. Try again.")).foregroundStyle(.red) }
        } header: {
            FormHeader(title)
        }
        .alert(L10n.string("Use unencrypted HTTP?"), isPresented: $confirmHTTP) {
            Button(L10n.string("Cancel"), role: .cancel) {}
            Button(L10n.string("Use HTTP")) { save() }
        } message: {
            Text(String(format: L10n.string("Traffic to %@ can be read in transit, including your API key."), server?.recipient ?? ""))
        }
    }

    private func row<Content: View>(_ label: String, @ViewBuilder fields: () -> Content) -> some View {
        HStack(spacing: 8) {
            Text(label).frame(width: 76, alignment: .leading)
            fields()
        }
        .labelsHidden()
        .multilineTextAlignment(.leading)
        .textFieldStyle(.roundedBorder)
    }

    private func save() {
        guard let server else { return }
        let token = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard state.saveServer(server, key: token, remove: remove) else { failed = true; return }
        endpoint = server.baseURL
        model = server.model
        key = ""
        remove = false
        failed = false
    }
}

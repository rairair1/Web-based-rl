import SwiftUI

/// The app's home screen: the player's RuneLite Web servers.
struct ServerListView: View {
    @ObservedObject var store: ServerStore
    let onOpen: (Server) -> Void
    @State private var draft: ServerDraft? = nil

    init(store: ServerStore, onOpen: @escaping (Server) -> Void) {
        self.store = store
        self.onOpen = onOpen
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(store.servers) { server in
                        Button { onOpen(server) } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(server.name).font(.headline).foregroundStyle(.primary)
                                Text(server.url.absoluteString).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        .swipeActions {
                            Button(role: .destructive) { store.remove(server) } label: {
                                Label("Delete", systemImage: "trash")
                            }
                            Button { draft = ServerDraft(server) } label: {
                                Label("Edit", systemImage: "pencil")
                            }
                        }
                        .contextMenu {
                            Button { draft = ServerDraft(server) } label: { Label("Edit", systemImage: "pencil") }
                            Button(role: .destructive) { store.remove(server) } label: {
                                Label("Delete", systemImage: "trash")
                            }
                        }
                    }
                } footer: {
                    Text(
                        "Add the address of your own RuneLite Web server, the same one you would open in Safari. "
                            + "RuneLite runs there; this app shows it and turns your touches into mouse and "
                            + "keyboard input."
                    )
                }
            }
            .overlay {
                if store.servers.isEmpty {
                    VStack(spacing: 12) {
                        Image(systemName: "server.rack").font(.system(size: 40)).foregroundStyle(.orange)
                        Text("No servers yet").font(.title3.bold())
                        Button("Add server") { draft = ServerDraft() }.buttonStyle(.borderedProminent)
                    }
                }
            }
            .navigationTitle("RuneLite Web")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button { draft = ServerDraft() } label: { Image(systemName: "plus") }
                        .accessibilityLabel("Add server")
                }
            }
            .sheet(item: $draft) { draft in
                ServerEditor(draft: draft) { server in
                    store.save(server)
                    self.draft = nil
                } onCancel: {
                    self.draft = nil
                }
            }
        }
        .tint(.orange)
    }
}

struct ServerDraft: Identifiable {
    let id: UUID
    var name: String
    var address: String
    let isNew: Bool

    init() {
        id = UUID()
        name = ""
        address = ""
        isNew = true
    }

    init(_ server: Server) {
        id = server.id
        name = server.name
        address = server.url.absoluteString
        isNew = false
    }
}

private struct ServerEditor: View {
    @State var draft: ServerDraft
    let onSave: (Server) -> Void
    let onCancel: () -> Void

    private var url: URL? { Server.normalizedURL(from: draft.address) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Address", text: $draft.address, prompt: Text("pc.tailnet.ts.net"))
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .textContentType(.URL)
                    TextField("Name", text: $draft.name, prompt: Text(url?.host ?? "Home PC"))
                } footer: {
                    if let url {
                        Text("Opens \(url.absoluteString)")
                    } else if !draft.address.isEmpty {
                        Text("Enter a web address, for example https://pc.tailnet.ts.net or 192.168.1.20:8080")
                            .foregroundStyle(.red)
                    }
                }
                Section {
                    Text(
                        "Use HTTPS (for example Tailscale) whenever you play away from home. A plain http:// "
                            + "address is only safe on your own Wi-Fi."
                    )
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                }
            }
            .navigationTitle(draft.isNew ? "Add server" : "Edit server")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel", action: onCancel) }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        guard let url else { return }
                        let name = draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
                        onSave(Server(id: draft.id, name: name.isEmpty ? (url.host ?? "Server") : name, url: url))
                    }
                    .disabled(url == nil)
                }
            }
        }
    }
}

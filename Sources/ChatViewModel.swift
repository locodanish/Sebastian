import Foundation

struct ChatMessage: Identifiable, Codable {
    enum Role: String, Codable {
        case user
        case assistant
    }

    let id: UUID
    let role: Role
    var text: String

    init(id: UUID = UUID(), role: Role, text: String) {
        self.id = id
        self.role = role
        self.text = text
    }
}

struct ChatConversation: Identifiable, Codable {
    let id: UUID
    var title: String
    var messages: [ChatMessage]
    var isPinned: Bool
    let createdAt: Date
    var updatedAt: Date

    init(title: String) {
        let now = Date()
        id = UUID()
        self.title = title
        messages = []
        isPinned = false
        createdAt = now
        updatedAt = now
    }
}

@MainActor
final class ChatViewModel: ObservableObject {
    @Published private(set) var conversations: [ChatConversation]
    @Published private(set) var selectedConversationID: UUID?
    @Published private(set) var availableModels: [String] = []
    @Published private(set) var isLoadingModels = false
    @Published var prompt = ""
    @Published var isGenerating = false
    @Published var selectedModel: String
    @Published var errorMessage: String?
    @Published var modelErrorMessage: String?
    @Published var storageErrorMessage: String?

    private var generationTask: Task<Void, Never>?
    private var canPersist = true
    private let endpoint = URL(string: "http://127.0.0.1:11434/api/chat")!
    private let modelsEndpoint = URL(string: "http://127.0.0.1:11434/api/tags")!
    private static let defaultModel = "qwen2.5-coder:3b"
    private static let modelPreferenceKey = "selectedOllamaModel"

    var messages: [ChatMessage] {
        selectedConversation?.messages ?? []
    }

    var sortedConversations: [ChatConversation] {
        conversations.sorted {
            if $0.isPinned != $1.isPinned {
                return $0.isPinned
            }
            return $0.updatedAt > $1.updatedAt
        }
    }

    private var selectedConversation: ChatConversation? {
        guard let selectedConversationID else { return nil }
        return conversations.first { $0.id == selectedConversationID }
    }

    init() {
        selectedModel = UserDefaults.standard.string(forKey: Self.modelPreferenceKey) ?? Self.defaultModel
        do {
            conversations = try ConversationStore.load()
            selectedConversationID = Self.sorted(conversations).first?.id
        } catch {
            conversations = []
            selectedConversationID = nil
            canPersist = false
            storageErrorMessage = "Couldn't load saved chats: \(error.localizedDescription)"
        }
        Task {
            await refreshModels()
        }
    }

    func send(_ text: String? = nil) {
        let content = (text ?? prompt).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !content.isEmpty, !isGenerating else { return }

        prompt = ""
        errorMessage = nil

        let conversationID: UUID
        if let selectedConversationID, conversations.contains(where: { $0.id == selectedConversationID }) {
            conversationID = selectedConversationID
        } else {
            let conversation = ChatConversation(title: Self.title(for: content))
            conversationID = conversation.id
            conversations.append(conversation)
            selectedConversationID = conversationID
        }

        append(ChatMessage(role: .user, text: content), to: conversationID)
        persist()
        let responseIndex = conversations.first(where: { $0.id == conversationID })?.messages.count ?? 0
        append(ChatMessage(role: .assistant, text: ""), to: conversationID)
        isGenerating = true

        generationTask = Task {
            defer {
                isGenerating = false
                generationTask = nil
            }

            do {
                try await streamResponse(into: responseIndex, conversationID: conversationID)
            } catch is CancellationError {
                setResponseText("Generation stopped.", at: responseIndex, in: conversationID, onlyIfEmpty: true)
            } catch {
                errorMessage = error.localizedDescription
                setResponseText(
                    "I couldn't get a response from Ollama.",
                    at: responseIndex,
                    in: conversationID,
                    onlyIfEmpty: true
                )
            }
            touchConversation(conversationID)
            persist()
        }
    }

    func startNewChat() {
        guard !isGenerating else { return }
        selectedConversationID = nil
        errorMessage = nil
    }

    func selectConversation(_ id: UUID) {
        guard !isGenerating, conversations.contains(where: { $0.id == id }) else { return }
        selectedConversationID = id
        errorMessage = nil
    }

    func togglePinned(_ id: UUID) {
        guard !isGenerating, let index = conversations.firstIndex(where: { $0.id == id }) else { return }
        conversations[index].isPinned.toggle()
        persist()
    }

    func deleteConversation(_ id: UUID) {
        guard !isGenerating, conversations.contains(where: { $0.id == id }) else { return }
        conversations.removeAll { $0.id == id }
        if selectedConversationID == id {
            selectedConversationID = Self.sorted(conversations).first?.id
        }
        persist()
    }

    func stop() {
        generationTask?.cancel()
    }

    func selectModel(_ model: String) {
        guard !isGenerating, availableModels.contains(model) else { return }
        setSelectedModel(model)
    }

    func refreshModels() async {
        guard !isLoadingModels else { return }
        isLoadingModels = true
        modelErrorMessage = nil
        defer { isLoadingModels = false }

        do {
            var request = URLRequest(url: modelsEndpoint)
            request.httpMethod = "GET"
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let httpResponse = response as? HTTPURLResponse else {
                throw ChatError.invalidResponse
            }
            guard (200..<300).contains(httpResponse.statusCode) else {
                throw ChatError.httpStatus(httpResponse.statusCode)
            }

            let tags = try JSONDecoder().decode(OllamaTagsResponse.self, from: data)
            availableModels = Array(Set(tags.models.map(\.name))).sorted()
            if !availableModels.contains(selectedModel),
               let fallback = availableModels.first(where: { $0 == Self.defaultModel }) ?? availableModels.first {
                setSelectedModel(fallback)
            }
            if availableModels.isEmpty {
                modelErrorMessage = "No local models found in Ollama."
            }
        } catch {
            modelErrorMessage = "Couldn't load local models: \(error.localizedDescription)"
        }
    }

    private func streamResponse(into responseIndex: Int, conversationID: UUID) async throws {
        guard let conversation = conversations.first(where: { $0.id == conversationID }) else {
            throw ChatError.conversationUnavailable
        }

        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(ChatRequest(
            model: selectedModel,
            messages: [
                APIMessage(
                    role: "system",
                    content: "When you include code, put each code sample in its own fenced Markdown code block and keep explanations outside the blocks. Specify the language when you know it."
                )
            ] + conversation.messages.dropLast().map {
                APIMessage(role: $0.role.rawValue, content: $0.text)
            },
            stream: true
        ))

        let (bytes, response) = try await URLSession.shared.bytes(for: request)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw ChatError.invalidResponse
        }
        guard (200..<300).contains(httpResponse.statusCode) else {
            throw ChatError.httpStatus(httpResponse.statusCode)
        }

        for try await line in bytes.lines {
            try Task.checkCancellation()
            guard let data = line.data(using: .utf8) else { continue }
            let chunk = try JSONDecoder().decode(ChatChunk.self, from: data)
            if let error = chunk.error {
                throw ChatError.server(error)
            }
            if let content = chunk.message?.content, !content.isEmpty {
                appendToResponse(content, at: responseIndex, in: conversationID)
            }
            if chunk.done == true { break }
        }
    }

    private func append(_ message: ChatMessage, to conversationID: UUID) {
        guard let index = conversations.firstIndex(where: { $0.id == conversationID }) else { return }
        var conversation = conversations[index]
        conversation.messages.append(message)
        conversation.updatedAt = Date()
        conversations[index] = conversation
    }

    private func appendToResponse(_ text: String, at messageIndex: Int, in conversationID: UUID) {
        guard let index = conversations.firstIndex(where: { $0.id == conversationID }),
              conversations[index].messages.indices.contains(messageIndex) else { return }
        var conversation = conversations[index]
        conversation.messages[messageIndex].text += text
        conversations[index] = conversation
    }

    private func setResponseText(
        _ text: String,
        at messageIndex: Int,
        in conversationID: UUID,
        onlyIfEmpty: Bool
    ) {
        guard let index = conversations.firstIndex(where: { $0.id == conversationID }),
              conversations[index].messages.indices.contains(messageIndex) else { return }
        var conversation = conversations[index]
        if !onlyIfEmpty || conversation.messages[messageIndex].text.isEmpty {
            conversation.messages[messageIndex].text = text
            conversations[index] = conversation
        }
    }

    private func touchConversation(_ id: UUID) {
        guard let index = conversations.firstIndex(where: { $0.id == id }) else { return }
        var conversation = conversations[index]
        conversation.updatedAt = Date()
        conversations[index] = conversation
    }

    private func setSelectedModel(_ model: String) {
        selectedModel = model
        UserDefaults.standard.set(model, forKey: Self.modelPreferenceKey)
    }

    private func persist() {
        guard canPersist else { return }
        do {
            try ConversationStore.save(conversations)
            storageErrorMessage = nil
        } catch {
            storageErrorMessage = "Couldn't save chat history: \(error.localizedDescription)"
        }
    }

    private static func title(for prompt: String) -> String {
        let firstLine = prompt.split(whereSeparator: \.isNewline).first.map(String.init) ?? prompt
        guard firstLine.count > 48 else { return firstLine }
        return String(firstLine.prefix(48)) + "…"
    }

    private static func sorted(_ conversations: [ChatConversation]) -> [ChatConversation] {
        conversations.sorted {
            if $0.isPinned != $1.isPinned {
                return $0.isPinned
            }
            return $0.updatedAt > $1.updatedAt
        }
    }
}

private enum ConversationStore {
    static func load() throws -> [ChatConversation] {
        let url = try fileURL()
        guard FileManager.default.fileExists(atPath: url.path) else { return [] }
        let data = try Data(contentsOf: url)
        return try JSONDecoder().decode([ChatConversation].self, from: data)
    }

    static func save(_ conversations: [ChatConversation]) throws {
        let url = try fileURL()
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let data = try JSONEncoder().encode(conversations)
        try data.write(to: url, options: .atomic)
    }

    private static func fileURL() throws -> URL {
        guard let supportDirectory = FileManager.default.urls(
            for: .applicationSupportDirectory,
            in: .userDomainMask
        ).first else {
            throw ChatError.storageUnavailable
        }
        return supportDirectory
            .appendingPathComponent("LocalCoder", isDirectory: true)
            .appendingPathComponent("chats.json")
    }
}

private struct ChatRequest: Encodable {
    let model: String
    let messages: [APIMessage]
    let stream: Bool
}

private struct OllamaTagsResponse: Decodable {
    let models: [OllamaModel]
}

private struct OllamaModel: Decodable {
    let name: String
}

private struct APIMessage: Encodable {
    let role: String
    let content: String
}

private struct ChatChunk: Decodable {
    let message: ChunkMessage?
    let done: Bool?
    let error: String?
}

private struct ChunkMessage: Decodable {
    let content: String
}

private enum ChatError: LocalizedError {
    case conversationUnavailable
    case invalidResponse
    case httpStatus(Int)
    case server(String)
    case storageUnavailable

    var errorDescription: String? {
        switch self {
        case .conversationUnavailable:
            return "The selected chat is no longer available."
        case .invalidResponse:
            return "Ollama returned an invalid response."
        case .httpStatus(let code):
            return "Ollama returned HTTP \(code). Make sure the Ollama server is running."
        case .server(let message):
            return "Ollama: \(message)"
        case .storageUnavailable:
            return "The Application Support folder is unavailable."
        }
    }
}

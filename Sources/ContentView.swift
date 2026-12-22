import AppKit
import SwiftUI

private enum Palette {
    static let background = Color(red: 0.075, green: 0.09, blue: 0.105)
    static let panel = Color(red: 0.105, green: 0.125, blue: 0.14)
    static let raised = Color(red: 0.14, green: 0.16, blue: 0.175)
    static let accent = Color(red: 0.62, green: 0.91, blue: 0.59)
    static let secondaryText = Color(red: 0.62, green: 0.67, blue: 0.68)
}

struct ContentView: View {
    @StateObject private var chat = ChatViewModel()
    @FocusState private var composerFocused: Bool

    private let suggestions = [
        "Write a Python script to organize files by type",
        "Explain this code like I'm new to programming",
        "Help me debug a problem"
    ]

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            Rectangle()
                .fill(Color.white.opacity(0.07))
                .frame(width: 1)
            mainPanel
        }
        .background(Palette.background)
        .preferredColorScheme(.dark)
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 11) {
                Image(systemName: "terminal.fill")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Palette.background)
                    .frame(width: 36, height: 36)
                    .background(Palette.accent, in: RoundedRectangle(cornerRadius: 11))
                VStack(alignment: .leading, spacing: 2) {
                    Text("Sebastian")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.white)
                    Text("YOUR PRIVATE AI")
                        .font(.system(size: 9, weight: .bold, design: .rounded))
                        .tracking(1.2)
                        .foregroundStyle(Palette.secondaryText)
                }
            }
            .padding(.bottom, 30)

            Button {
                chat.startNewChat()
            } label: {
                Label("New chat", systemImage: "square.and.pencil")
                    .font(.system(size: 13, weight: .medium))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 11)
                    .background(Palette.raised, in: RoundedRectangle(cornerRadius: 9))
            }
            .buttonStyle(.plain)
            .disabled(chat.isGenerating)

            if !chat.sortedConversations.isEmpty {
                Text("CHATS")
                    .font(.system(size: 9, weight: .bold))
                    .tracking(1.1)
                    .foregroundStyle(Palette.secondaryText)
                    .padding(.top, 22)
                    .padding(.bottom, 8)

                ScrollView {
                    VStack(spacing: 4) {
                        ForEach(chat.sortedConversations) { conversation in
                            conversationRow(conversation)
                        }
                    }
                }
                .scrollIndicators(.hidden)
                .frame(maxHeight: .infinity)
            }

            Spacer(minLength: 12)

            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    Circle()
                        .fill(
                            chat.errorMessage == nil &&
                            chat.modelErrorMessage == nil &&
                            chat.storageErrorMessage == nil ? Palette.accent : .orange
                        )
                        .frame(width: 7, height: 7)
                    Text(
                        chat.errorMessage == nil &&
                        chat.modelErrorMessage == nil &&
                        chat.storageErrorMessage == nil ? "Ollama · local" : "See error below"
                    )
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.white.opacity(0.85))
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text("MODEL")
                        .font(.system(size: 9, weight: .bold))
                        .tracking(1.1)
                        .foregroundStyle(Palette.secondaryText)
                }
                modelPicker
                Text("Messages stay on this Mac.")
                    .font(.system(size: 10))
                    .foregroundStyle(Palette.secondaryText)
            }
            .padding(13)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Palette.panel, in: RoundedRectangle(cornerRadius: 11))
        }
        .padding(16)
        .frame(width: 220)
        .background(Palette.background)
    }

    private var modelPicker: some View {
        Menu {
            if chat.availableModels.isEmpty {
                Text(chat.isLoadingModels ? "Loading local models…" : "No local models found")
                    .disabled(true)
            } else {
                ForEach(chat.availableModels, id: \.self) { model in
                    Button {
                        chat.selectModel(model)
                    } label: {
                        if model == chat.selectedModel {
                            Label(model, systemImage: "checkmark")
                        } else {
                            Text(model)
                        }
                    }
                    .disabled(chat.isGenerating)
                }
            }

            Divider()
            Button {
                Task {
                    await chat.refreshModels()
                }
            } label: {
                Label(
                    chat.isLoadingModels ? "Refreshing…" : "Refresh model list",
                    systemImage: "arrow.clockwise"
                )
            }
            .disabled(chat.isLoadingModels || chat.isGenerating)
        } label: {
            HStack(spacing: 6) {
                Text(chat.selectedModel)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(.white.opacity(0.88))
            .contentShape(Rectangle())
        }
        .menuStyle(.borderlessButton)
        .disabled(chat.isGenerating)
    }

    private func conversationRow(_ conversation: ChatConversation) -> some View {
        let isSelected = chat.selectedConversationID == conversation.id
        return HStack(spacing: 4) {
            Button {
                chat.selectConversation(conversation.id)
            } label: {
                Text(conversation.title)
                    .font(.system(size: 11, weight: isSelected ? .medium : .regular))
                    .foregroundStyle(isSelected ? .white : Palette.secondaryText)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(chat.isGenerating)
            .help(conversation.title)

            Button {
                chat.togglePinned(conversation.id)
            } label: {
                Image(systemName: conversation.isPinned ? "pin.fill" : "pin")
                    .font(.system(size: 10))
                    .foregroundStyle(conversation.isPinned ? Palette.accent : Palette.secondaryText)
                    .frame(width: 19, height: 24)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(chat.isGenerating)
            .help(conversation.isPinned ? "Unpin chat" : "Pin chat")

            Button {
                chat.deleteConversation(conversation.id)
            } label: {
                Image(systemName: "trash")
                    .font(.system(size: 10))
                    .foregroundStyle(Palette.secondaryText)
                    .frame(width: 19, height: 24)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(chat.isGenerating)
            .help("Delete chat")
        }
        .padding(.leading, 9)
        .padding(.trailing, 5)
        .padding(.vertical, 3)
        .background(isSelected ? Palette.raised : .clear, in: RoundedRectangle(cornerRadius: 7))
    }

    private var mainPanel: some View {
        VStack(spacing: 0) {
            header
            if chat.messages.isEmpty {
                welcome
            } else {
                conversation
            }
            if let error = chat.errorMessage {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(.orange)
                    .frame(maxWidth: 700, alignment: .leading)
                    .padding(.horizontal, 24)
                    .padding(.bottom, 8)
            }
            if let modelError = chat.modelErrorMessage {
                Label(modelError, systemImage: "cpu")
                    .font(.system(size: 11))
                    .foregroundStyle(.orange)
                    .frame(maxWidth: 700, alignment: .leading)
                    .padding(.horizontal, 24)
                    .padding(.bottom, 8)
            }
            if let storageError = chat.storageErrorMessage {
                Label(storageError, systemImage: "externaldrive.badge.exclamationmark")
                    .font(.system(size: 11))
                    .foregroundStyle(.orange)
                    .frame(maxWidth: 700, alignment: .leading)
                    .padding(.horizontal, 24)
                    .padding(.bottom, 8)
            }
            composer
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 3) {
                Text("Coding assistant")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white)
                Text("Powered by Ollama on your Mac")
                    .font(.system(size: 11))
                    .foregroundStyle(Palette.secondaryText)
            }
            Spacer()
            Image(systemName: "lock.fill")
                .font(.system(size: 10))
            Text("PRIVATE")
                .font(.system(size: 9, weight: .bold))
                .tracking(1)
        }
        .foregroundStyle(Palette.accent)
        .padding(.horizontal, 24)
        .padding(.vertical, 16)
        .background(Palette.background.opacity(0.96))
        .overlay(alignment: .bottom) {
            Rectangle().fill(Color.white.opacity(0.07)).frame(height: 1)
        }
    }

    private var welcome: some View {
        VStack(alignment: .leading, spacing: 23) {
            VStack(alignment: .leading, spacing: 9) {
                Text("A little help\nwith your code.")
                    .font(.system(size: 38, weight: .semibold, design: .rounded))
                    .tracking(-1.3)
                    .lineSpacing(1)
                    .foregroundStyle(.white)
                Text("Ask a question, share an error, or start building something.")
                    .font(.system(size: 13))
                    .foregroundStyle(Palette.secondaryText)
            }
            VStack(spacing: 8) {
                ForEach(suggestions, id: \.self) { suggestion in
                    Button {
                        chat.send(suggestion)
                    } label: {
                        HStack(spacing: 11) {
                            Image(systemName: suggestionIcon(for: suggestion))
                                .font(.system(size: 12))
                                .foregroundStyle(Palette.accent)
                                .frame(width: 18)
                            Text(suggestion)
                                .font(.system(size: 12))
                                .foregroundStyle(.white.opacity(0.86))
                                .lineLimit(1)
                            Spacer(minLength: 4)
                            Image(systemName: "arrow.up.left")
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(Palette.secondaryText)
                        }
                        .padding(.horizontal, 13)
                        .padding(.vertical, 13)
                        .background(Palette.panel, in: RoundedRectangle(cornerRadius: 10))
                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.white.opacity(0.045)))
                    }
                    .buttonStyle(.plain)
                }
            }
            .frame(maxWidth: 440)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(30)
    }

    private var conversation: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 23) {
                    ForEach(chat.messages) { message in
                        messageRow(message)
                            .id(message.id)
                    }
                }
                .frame(maxWidth: 700, alignment: .leading)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 24)
                .padding(.vertical, 25)
            }
            .onChange(of: chat.messages.map(\.text)) { _ in
                guard let last = chat.messages.last else { return }
                withAnimation(.easeOut(duration: 0.16)) {
                    proxy.scrollTo(last.id, anchor: .bottom)
                }
            }
        }
    }

    @ViewBuilder
    private func messageRow(_ message: ChatMessage) -> some View {
        if message.role == .user {
            HStack {
                Spacer(minLength: 50)
                Text(message.text)
                    .font(.system(size: 13))
                    .lineSpacing(4)
                    .foregroundStyle(.white)
                    .textSelection(.enabled)
                    .padding(.horizontal, 15)
                    .padding(.vertical, 12)
                    .background(Palette.raised, in: RoundedRectangle(cornerRadius: 14))
            }
        } else {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "sparkle")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Palette.background)
                    .frame(width: 25, height: 25)
                    .background(Palette.accent, in: RoundedRectangle(cornerRadius: 8))
                Group {
                    if message.text.isEmpty && chat.isGenerating {
                        ProgressView()
                            .controlSize(.small)
                            .tint(Palette.accent)
                    } else {
                        formattedMessage(message.text)
                    }
                }
                .foregroundStyle(.white.opacity(0.9))
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @ViewBuilder
    private func formattedMessage(_ text: String) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(Array(markdownSegments(text).enumerated()), id: \.offset) { item in
                switch item.element {
                case .prose(let text):
                    if let formatted = try? AttributedString(
                        markdown: text,
                        options: .init(interpretedSyntax: .full)
                    ) {
                        Text(formatted)
                            .font(.system(size: 13))
                            .lineSpacing(4)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    } else {
                        Text(text)
                            .font(.system(size: 13))
                            .lineSpacing(4)
                            .textSelection(.enabled)
                    }
                case .code(let language, let source):
                    CodeBlockView(language: language, source: source)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func markdownSegments(_ text: String) -> [MarkdownSegment] {
        var segments: [MarkdownSegment] = []
        var proseLines: [String] = []
        var codeLines: [String] = []
        var language = ""
        var isInsideCodeBlock = false

        func appendProse() {
            guard !proseLines.isEmpty else { return }
            segments.append(.prose(proseLines.joined(separator: "\n")))
            proseLines.removeAll()
        }

        for line in text.components(separatedBy: .newlines) {
            let trimmedLine = line.trimmingCharacters(in: .whitespaces)
            if trimmedLine.hasPrefix("```") {
                if isInsideCodeBlock {
                    segments.append(.code(language: language, source: codeLines.joined(separator: "\n")))
                    codeLines.removeAll()
                    language = ""
                    isInsideCodeBlock = false
                } else {
                    appendProse()
                    language = String(trimmedLine.dropFirst(3)).trimmingCharacters(in: .whitespaces)
                    isInsideCodeBlock = true
                }
            } else if isInsideCodeBlock {
                codeLines.append(line)
            } else {
                proseLines.append(line)
            }
        }

        if isInsideCodeBlock {
            segments.append(.code(language: language, source: codeLines.joined(separator: "\n")))
        } else {
            appendProse()
        }
        return segments
    }

    private var composer: some View {
        VStack(spacing: 8) {
            HStack(alignment: .bottom, spacing: 10) {
                TextField("Ask anything about code...", text: $chat.prompt, axis: .vertical)
                    .font(.system(size: 13))
                    .lineLimit(1...5)
                    .textFieldStyle(.plain)
                    .focused($composerFocused)
                    .onSubmit {
                        guard !chat.prompt.contains("\n") else { return }
                        chat.send()
                    }
                    .disabled(chat.isGenerating)
                    .padding(.vertical, 8)

                Button {
                    if chat.isGenerating {
                        chat.stop()
                    } else {
                        chat.send()
                    }
                } label: {
                    Image(systemName: chat.isGenerating ? "stop.fill" : "arrow.up")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Palette.background)
                        .frame(width: 32, height: 32)
                        .background(Palette.accent, in: RoundedRectangle(cornerRadius: 10))
                }
                .buttonStyle(.plain)
                .disabled(!chat.isGenerating && chat.prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .opacity(!chat.isGenerating && chat.prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? 0.45 : 1)
            }
            .padding(.leading, 15)
            .padding(.trailing, 8)
            .padding(.vertical, 5)
            .background(Palette.panel, in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.white.opacity(0.08)))

            Text("Enter to send · Running locally with \(chat.selectedModel)")
                .font(.system(size: 10))
                .foregroundStyle(Palette.secondaryText)
        }
        .frame(maxWidth: 700)
        .padding(.horizontal, 24)
        .padding(.top, 12)
        .padding(.bottom, 14)
    }

    private func suggestionIcon(for suggestion: String) -> String {
        if suggestion.hasPrefix("Write") { return "curlybraces" }
        if suggestion.hasPrefix("Explain") { return "text.alignleft" }
        return "ant"
    }
}

private enum MarkdownSegment {
    case prose(String)
    case code(language: String, source: String)
}

private struct CodeBlockView: View {
    let language: String
    let source: String

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(language.isEmpty ? "CODE" : language.uppercased())
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .tracking(0.8)
                    .foregroundStyle(Palette.secondaryText)
                Spacer()
                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(source, forType: .string)
                } label: {
                    Label("Copy", systemImage: "doc.on.doc")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(Palette.secondaryText)
                }
                .buttonStyle(.plain)
                .help("Copy code")
            }
            .padding(.horizontal, 13)
            .padding(.vertical, 9)

            Rectangle()
                .fill(Color.white.opacity(0.07))
                .frame(height: 1)

            ScrollView(.horizontal) {
                Text(source)
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.9))
                    .textSelection(.enabled)
                    .fixedSize(horizontal: true, vertical: false)
                    .padding(13)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.background.opacity(0.85), in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.white.opacity(0.08)))
    }
}

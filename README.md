# Sebastian for Mac

A native macOS chat app for local Ollama models. Prompts are sent to `127.0.0.1`; this app does not use a cloud AI service.

Chat history is saved locally in `~/Library/Application Support/LocalCoder/chats.json` to preserve existing chats. Use the sidebar to reopen, pin, or delete saved chats.
Use the model menu in the sidebar to switch between models installed in Ollama; your selection is remembered locally.

## Build and run

Ollama should be running locally and have the model installed:

```sh
ollama pull qwen2.5-coder:3b
```

Then build and open the app:

```sh
./build.sh
open Sebastian.app
```

If Ollama is not already running, start it with:

```sh
ollama serve
```

The app bundle is built for Apple Silicon Macs and requires macOS 13 or later.
# Sebastian

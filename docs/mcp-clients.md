# Connect an MCP client

FilmCraft uses a local stdio child process. Build it with `cargo build --locked -p filmcraft-cli` and
use the absolute path to `target/debug/filmcraft-cli.exe` on Windows or `target/debug/filmcraft-cli`
on macOS and Linux. Substitute `release` for `debug` if you build with `--release`.

`mcp --demo` opens a fresh example in each client process. Use `mcp --project <absolute-path.fcproj>`
to open your own project, and save it explicitly through `file.saveAs`. Use the desktop bridge
for a single session shared with the open app.

## Codex

Add the following to `.codex/config.toml` in a trusted project. Use forward slashes for Windows
paths in TOML.

```toml
[mcp_servers.filmcraft-headless]
command = "C:/path/to/filmcraft-cli.exe"
args = ["mcp", "--demo"]
startup_timeout_sec = 20
tool_timeout_sec = 300
```

Use `codex mcp list` to confirm the entry was loaded. Use `/mcp` in a Codex session to see its tools.

## Claude Code

The repository's `.mcp.json` supplies a project-scoped entry. Set `FILMCRAFT_MCP_EXECUTABLE` in
Claude Code's launch environment if your binary is outside `target/debug`. Alternatively, from
another project, register the absolute executable there. On Windows, invoke the native
`claude.exe` if a PowerShell shim consumes the argument separator.

```text
claude mcp add --scope project filmcraft-headless -- <absolute-executable> mcp --demo
claude mcp list
```

Claude Code may ask you to approve the project MCP before using it in a chat.

## Antigravity and Gemini CLI

Merge the entry below into `.agents/mcp_config.json` for Antigravity or
`.gemini/settings.json` for Gemini CLI. Preserve other entries if the file already exists.

```json
{
  "mcpServers": {
    "filmcraft-headless": {
      "command": "C:/path/to/filmcraft-cli.exe",
      "args": ["mcp", "--demo"]
    }
  }
}
```

Check the server in Antigravity with `agy mcp list` or `/mcp`. In Gemini CLI use `gemini mcp list`
from a trusted project. These are local client configurations. Hosted Gemini and cloud MCP
connectors do not start the local stdio process.

## Desktop bridge and APIs

Start FilmCraft with `--control 9886` and give the app and the MCP child process the same
session-specific `FILMCRAFT_CONTROL_TOKEN` through their environment. Set the MCP arguments to
`["mcp", "--bridge", "127.0.0.1:9886"]`. In Codex set
`env_vars = ["FILMCRAFT_CONTROL_TOKEN"]` in the bridge server table. In clients that require an
explicit child environment, configure a reference to the inherited variable using the client's
environment expansion syntax. Keep the token out of project files. The [control protocol
reference](control-protocol.md#desktop-control-channel) describes the authenticated local
JSON-lines interface. The browser build has a separate [JavaScript API](web.md#windowfilmcraft-the-agent--test-api).

The FilmCraft MCP server and CLI make no calls to model APIs. For a model API integration, an
application can act as a local stdio client and forward tool calls to FilmCraft. A provider's hosted
HTTP MCP connector needs a separately deployed MCP server. The desktop TCP channel uses a
different protocol and should stay on loopback. FilmCraft's MCP currently runs with the local
user's file access, so only connect clients you trust with that access. See the API references for
[OpenAI Responses](https://developers.openai.com/api/docs/guides/tools-connectors-mcp),
[Claude Messages](https://platform.claude.com/docs/en/agents-and-tools/mcp-connector) and
[Gemini function calling](https://ai.google.dev/gemini-api/docs/function-calling).

## Verify the workflow

1. Run `doc_inspect` and confirm the demo project appears.
2. List commands with `command_list` and `{"filter":"vertical"}`.
3. In the demo, call `command_run` with `{"id":"file.newVerticalSequence","params":{"name":"MCP test"}}`.
4. Call `sequence_inspect` and check that width and height are 1080 and 1920.

The two inspection tools return structured JSON and text. Frame and screenshot tools return PNG
content. UI tools are available only in a desktop bridge session.

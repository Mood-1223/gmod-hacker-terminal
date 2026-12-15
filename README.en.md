<img align="right" src="docs/workshop.jpg" width="112" alt="Hacker Terminal pixel glove">

# Hacker Terminal for Garry’s Mod

[简体中文](README.md) · **English**

**HACK THE WORLD. REWRITE THE RULES.**

Press **F8** in single-player Sandbox or on an authorized private server. Ask the model to “Set gravity to one tenth of its current value,” then “Restore the previous gravity.” The game server checks permissions, targets and parameters before applying each plan. The model cannot run arbitrary Lua.

## Choose an edition

| Edition | Best for | Runtime requirements |
| --- | --- | --- |
| [Workshop standalone](https://github.com/Mood-1223/gmod-hacker-terminal/blob/codex/workshop-standalone/README.en.md) | Quick setup, in-game cloud settings and Workshop search | Garry’s Mod only |
| [Enhanced](https://github.com/Mood-1223/gmod-hacker-terminal/blob/main/README.en.md) | Downloading content packs, resolving dependencies, mounting assets and cleaning up idle copies | Python 3.10+, server-side GWSockets and a local bridge |

**Enable only one edition at a time.** They share an addon path and network messages. Move the old `addons/hacker_terminal` folder out of the game before switching. The UI is primarily in Chinese. Slash commands use English.

## Install the enhanced edition

**This is the `main` branch.** [Download the enhanced source ZIP](https://github.com/Mood-1223/gmod-hacker-terminal/archive/refs/heads/main.zip). For F8 and cloud commands without a bridge, [download the standalone ZIP](https://github.com/Mood-1223/gmod-hacker-terminal/archive/refs/heads/codex/workshop-standalone.zip) and follow the [standalone instructions](https://github.com/Mood-1223/gmod-hacker-terminal/blob/codex/workshop-standalone/README.en.md).

### 1. Set up the local bridge

Install Python 3.10 or later on the machine running the game server. For single-player, use your gaming PC. Download the [GWSockets 1.3.0](https://github.com/FredyH/GWSockets/releases/tag/1.3.0) module matching the **server process OS and architecture** and place it in `garrysmod/lua/bin/`. For example, a 64-bit Windows server process uses `gmsv_gwsockets_win64.dll`.

Extract the source archive. Run the commands for your OS in the project root. Adjust the path to the `garrysmod` directory containing both `addons` and `lua`.

**Windows · PowerShell**

```powershell
python install.py "D:\SteamLibrary\steamapps\common\GarrysMod\garrysmod"
.\run.bat
```

**Linux · Bash**

```bash
python3 install.py "$HOME/.local/share/Steam/steamapps/common/GarrysMod/garrysmod"
bash run.sh
```

The installer copies the addon and creates a shared authentication token. The launcher creates a virtual environment, installs aiohttp and starts a bridge on `127.0.0.1:18765`. Keep that window open while playing. When upgrading, retain `bridge/config.json` and rerun the installer so the tokens stay paired.

### 2. Test the game without a key

Restart GMod, enter single-player Sandbox and press **F8** or run `hacker_terminal` in the game console. Enter `/status` to check the bridge. Aim at open ground, try `/spawn zombie 3`, then `/undo`. Local game commands and `/find` still work with the bridge offline. Managed downloads require the bridge but work without a model.

### 3. Connect a model

In single-player, open **F8 → API**. Enter the base URL, model ID and API key, then click **保存到本机** (Save locally). For example, enter `https://api.openai.com/v1` and the bridge appends `/chat/completions`. Choose an OpenAI-compatible model that supports tool calls with nested arrays of objects. An optional `strong_model` handles complex tasks and one format correction attempt. Remote providers require HTTPS. Loopback endpoints also accept HTTP.

Try “Double the run speed of @Alice” or “Spawn three waves of four zombies five seconds apart.” The model can combine tools, offer an approximation or search for missing content. The terminal reports the results of each step.

<details>
<summary>Credentials, environment variables and the cloud check</summary>

The single-player form stores the key in plain text in `bridge/config.json`. Leave the key blank to reuse it at the same endpoint. Changing endpoints requires re-entry. On a server, edit the file directly and restart the bridge. See the [example settings](bridge/config.example.json) and preserve the existing `token` and `game_dir`.

`HACKER_BASE_URL`, `HACKER_MODEL`, `HACKER_STRONG_MODEL` and `HACKER_API_KEY` override file settings. Setting any of these disables saving through the form. The bridge authentication token `HACKER_TOKEN` must match the game configuration. Keep credentials out of client Lua, chat, packages and issues.

After the launcher has installed dependencies, run the appropriate command in a second terminal. It sends the model a synthetic gravity test (800 → 80) without connecting to a game. The provider may bill the request.

```powershell
.venv\Scripts\python.exe -m bridge.server --check
```

```bash
.venv/bin/python -m bridge.server --check
```

</details>

**Data and costs.** The model provider receives your prompt, up to six recent task records and context including the map, player names, IDs and stats. Calls and retries may incur charges. Inform other players, use a spending limit and enter credentials only with trusted addons installed.

## Terminal reference

Press **F8** to toggle the terminal. Type `@` or `/`, select with the arrow keys and press Tab to complete. Up and Down recall history when no suggestions are visible. Use `/players` to look up IDs, `@#2` to disambiguate a name or `@#2,@#3` to select multiple players.

| Command | Effect |
| --- | --- |
| `/status`, `/players`, `/nearby` | Inspect the map and your stats, list players or scan nearby entities |
| `/gravity 80`, `/time 0.5` | Set global gravity (0–3000) or time scale (0.1–3) |
| `/speed 500 @me`, `/jump 300 @all` | Set your run speed (50–1500) or everyone’s jump power (10–1000) |
| `/health 150 @#2`, `/armor 80 @me` | Set health (1–500) or armor (0–500) |
| `/spawn zombie 3 2` | Spawn three zombies per wave for two waves. Limits are eight per wave, five waves and 24 entities per task |
| `/local dragon`, `/find dragon` | Search installed content or look up Workshop items without installing them. `/find` also accepts an item ID |
| `/cancel`, `/undo`, `/undo gravity` | Stop pending steps, undo your latest changes or restore only the last gravity change |
| `/clear` | Clear conversation context and keep undo history |

Built-in spawn types include `zombie`, `fast_zombie`, `headcrab`, `citizen`, `crow`, `antlion`, `crate`, `barrel` and `chair`.

Each player can run one task at a time with up to six steps. Tasks continue when the terminal closes. Canceling cannot reverse completed changes or recall a request already sent to the provider. Undo applies to your own changes and may fail if a value changed, a player left or an entity disappeared. Changing maps clears the undo history.

## Manage Workshop content

Start with `/find dragon` to inspect candidates, sizes and declared dependencies. Use `/install ID` to select an item. Replace `ID` below with the numeric Workshop ID.

| Command | Purpose |
| --- | --- |
| `/install ID`, `/install dragon` | Install by ID or try the top search result if its dependency information is complete |
| `/addons` | Inspect mount status, size, usage count, last use and dependencies |
| `/pin ID`, `/unpin ID` | Protect a managed copy from automatic cleanup or remove the pin |
| `/updates`, `/update ID` | Check for updates or update one item. Mounted, pinned or referenced copies and changes of author may block replacement |
| `/remove ID`, `/cleanup` | Remove an unprotected managed copy or apply the idle cleanup policy |
| `/spawn wsID` | Spawn a verified prop using the exact alias reported by the manager |

When a resource manager starts a prompt with `install` followed by a space, `安装`, `帮我安装` or `下载并安装`, a model-selected Workshop search may install the top candidate. The game setting `auto_install` defaults to `false`. Enabling it also allows installation for other natural-language searches. Explicit `/find` commands always remain read-only.

### What the installer checks

- Single-player uses [Steam DownloadUGC](https://wiki.facepunch.com/gmod/steamworks.DownloadUGC) by default. The manager accepts allowlisted models, materials and audio in GMAD v3 archives, including legacy LZMA wrappers. It rejects Lua, binary modules, maps and unknown file types. File checks cannot guarantee third-party content is safe.
- The dependency graph supports up to 32 distinct nodes. Missing items, cycles, path conflicts and failed integrity checks stop the installation. External mounted items remain references. Check undeclared prerequisites manually.
- Single-player probes one representative file per package on both server and client. Rendering and behavior also depend on the map, cache and other addons. After restarting, use `/install ID` to recheck and mount existing copies with matching versions and digests. Cancellation can leave committed copies in place and Steam downloads may continue.

### Storage and cleanup

Managed files and their manifest live under `garrysmod/data/hacker/packages/`. Edit `bridge/config.json` and restart the bridge to change these settings.

| Setting | Default | Purpose |
| --- | --- | --- |
| `idle_days` / `cleanup_days` | 30 / 60 days | Flag idle copies, then allow cleanup. The first value must be lower |
| `item_mb` / `budget_mb` | 512 / 2048 MB | Per-package limit and total managed storage budget |
| `trusted_hashes` / `trusted_only` | `{}` / `false` | Map IDs to preapproved SHA-256 hashes of decompressed GMA files and optionally require approval |
| `steamcmd` / `steamcmd_library` | Unset | Absolute paths to the [SteamCMD](https://developer.valvesoftware.com/wiki/SteamCMD) executable and a separate staging library |

The manager checks for updates and eligible copies after connecting and every 24 hours while running. Idle time starts at the last verification or spawn, falling back to installation time. Cleanup skips pinned, referenced, subscribed, active, still-visible or modified copies. **Cleanup is limited to managed copies and does not unsubscribe players.** Steam caches may still occupy disk space.

## Private servers

The enhanced edition defaults to single-player access. Even the host needs multiplayer authorization. Edit `garrysmod/data/hacker/config.json` on the server, keep the original token and restart the server. Use strings for SteamID64 values.

| Field | Setting |
| --- | --- |
| `private` | Set to `true` only on an authorized private server |
| `allow` | Array of operator SteamID64 strings. An empty array denies all multiplayer requests |
| `managers` | Resource managers must appear in both this array and `allow` |
| `npcs` | Optional alias map such as `{"visitor":"npc_example"}`. Substitute a reviewed, registered NPC class |

Operators can affect global rules, other players and the server’s API balance. The in-game credentials form is single-player only. Configure private servers on the bridge machine. Other players need no API keys.

Server downloads require SteamCMD and a separate staging library. The bridge uses anonymous login and App ID 4000. To use this method in single-player, also set `use_steamcmd` to `true` in the game settings. Multiplayer verification covers only the server. Hosts should ensure clients have matching assets. The manager does not force subscriptions.

## Troubleshooting and development

- **Bridge offline.** Check GWSockets architecture, the bridge window and both tokens. `/status` checks bridge connectivity. Use the cloud check above to verify the model.
- **Missing Chinese characters.** Check Microsoft YaHei on Windows or Noto Sans CJK SC on Linux. For imprecise search results, try `/find ID`.
- **Bug reports.** Include the branch, OS, game mode, steps to reproduce and redacted logs in [Issues](https://github.com/Mood-1223/gmod-hacker-terminal/issues).

Run tests in a dedicated Python virtual environment.

```bash
python -m pip install -r tests/requirements.txt
python -m pytest -q tests
```

The suite covers simulated Lua 5.1 game APIs, loopback WebSockets, model responses and managed content lifecycles. Verify input, multiplayer synchronization, mounted assets and undo in game. See the [design research in Chinese](docs/RESEARCH.md) for background.

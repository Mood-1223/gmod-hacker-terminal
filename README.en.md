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

## Install the Workshop standalone edition

**This is the `codex/workshop-standalone` branch.** [Download the standalone source ZIP](https://github.com/Mood-1223/gmod-hacker-terminal/archive/refs/heads/codex/workshop-standalone.zip). No Python, GWSockets or background service is required.

1. Extract the ZIP. Copy only the `addon` folder into `garrysmod/addons/` and rename it `hacker_terminal`. Check that `garrysmod/addons/hacker_terminal/lua/autorun/hacker.lua` exists.
2. Restart the game and open a single-player Sandbox map. Press **F8** or run `hacker_terminal` in the game console if another binding takes precedence.
3. Try `/status`, then `/gravity 80` and `/undo gravity`. Aim at open ground, run `/spawn zombie 3`, then `/undo`. These commands and a few built-in Chinese phrases work without an API key.

## Flight, characters and the pause menu

Authorized players can click the pixel glove on the right side of the ESC menu to open the terminal. F8 still works. Press ESC in the terminal to close it.

| Command | Effect |
| --- | --- |
| `/fly on`, `/fly off` | Toggle flight. Move with WASD, ascend with Space, descend with Ctrl, boost with Shift and release to hover. Supports targets such as `@#2` and undo |
| `/characters`, `/characters Silver Wolf` | List up to eight matching player models and standard citizen NPC entries |
| `/character ID` | Spawn a citizen with the selected model and verify basic animations. Replace ID with a returned identifier such as `c123` |
| `/wear ID` | Apply a registered player model to yourself. Use `/undo` to restore it |

Local commands work without a key. Search uses registered names, paths, categories and tags. Add `"character_tags": {"models/example/hero.mdl": "anime girl hero"}` to the server’s `access.json`, substituting an actual lowercase path, then reload the map. Matching uses text and cannot infer identity from appearance. Custom NPCs and NextBots need separate support.

Cloud character requests also send matching names, paths and model types. Each task allows up to three model calls including continued planning and format retries. See the [tool design notes and English sources](docs/AGENT.md).

## Connect a cloud model

In single-player or as the listen-server host, open **F8 → API**. Enter a trusted HTTPS base URL, default model ID and API key. The provider must support OpenAI-compatible Chat Completions and Bearer authentication. For example, enter `https://api.openai.com/v1` and the addon appends `/chat/completions`. You can specify a second model for complex requests.

Click **应用设置** (Apply), then enter `/check`. This sends a synthetic gravity test and expects 800 → 80 without changing your map. Try “Double the run speed of @me and spawn two zombies.” If the tool format is incompatible, the addon can retry once with a JSON prompt.

- **Key storage.** By default the server keeps the key in memory for the current map. Selecting **记住密钥** (Remember key) writes plain text to `garrysmod/data/hacker_workshop/cloud.json`. Uncheck it and apply again to delete the file. Leave the key blank to reuse it at the same endpoint. Changing endpoints requires re-entry. Other addons may read saved settings, so use a spending limit and a trusted installation.
- **Data and costs.** The provider receives your prompt, up to six recent task records and game context including the map, player names, IDs and stats. Calls and retries may incur charges. Keep credentials out of chat, logs and issues.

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

## Multiplayer and Workshop content

Install the addon on the host. Other players can experience the NPCs, gravity changes and targeted effects without configuring a model. A client-only installation cannot control another server.

Single-player users and listen-server hosts have access by default. To authorize additional operators, create `garrysmod/data/hacker_workshop/access.json` on the server, replace `STEAMID64` with a trusted player’s numeric ID as a string, then reload the map.

```json
{
  "private": true,
  "allow": ["STEAMID64"],
  "resources": []
}
```

Operators can change global rules, affect other players and spend the host’s API quota. The key settings panel remains restricted to the host. Dedicated servers have no local host, so nobody has access until listed. Administrators can create `cloud.json` in the same directory, replace the placeholders and reload the map.

```json
{
  "base_url": "https://api.openai.com/v1",
  "model": "YOUR_MODEL_ID",
  "strong_model": "",
  "api_key": "YOUR_API_KEY"
}
```

The server distributes the client Lua files and glove icon. For extra models or materials, install and verify the content on the server first. List individual Workshop item IDs and dependency IDs as strings in `resources`. After a map reload, connecting clients receive [content download requests](https://wiki.facepunch.com/gmod/resource.AddWorkshop). Collection IDs are unsupported. This setting does not install server content or subscribe players.

`/find` lists candidates and dependency hints from Steam. Undeclared requirements may be missing. Switch to the enhanced edition for managed installation and disk cleanup.

## Testing and publishing

Run the following in the repository root. Only the development tests need Python.

```bash
python -m pip install -r tests/requirements.txt
python -m pytest -q tests
```

Tests simulate GMod, HTTP and Steam in Lua 5.1. Check F8, text input, cloud access, undo and two-player permissions in game before publishing. If Chinese glyphs are missing, check Microsoft YaHei or Noto Sans CJK SC.

<details>
<summary>Maintainers · Build a GMA and upload it to Steam</summary>

Package only `addon/`. Exclude the server’s `data/` directory and all keys. Use the [512×512 JPG](docs/workshop.jpg) or view the [128×128 source](docs/workshop.png). Run PowerShell from the repository root and adjust the game path first. **The last command creates a Workshop item using the current Steam account.** Run it only when ready to publish.

```powershell
$bin = "C:\Program Files (x86)\Steam\steamapps\common\GarrysMod\bin"
& "$bin\gmad.exe" create -folder "$PWD\addon" -out "$PWD\Hacker-Terminal-Workshop.gma"
& "$bin\gmpublish.exe" create -addon "$PWD\Hacker-Terminal-Workshop.gma" -icon "$PWD\docs\workshop.jpg"
```

For updates, reuse the existing item ID. See the [Facepunch publishing guide](https://wiki.facepunch.com/gmod/Workshop_Addon_Creation).

</details>

When [reporting an issue](https://github.com/Mood-1223/gmod-hacker-terminal/issues), include the branch, OS, game mode, steps to reproduce and redacted logs.

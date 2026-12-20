---
name: browser-agent
description: Drive the real Chrome on tower with browser-use, signing in with Bitwarden credentials fetched through agent-access (aac). Use when a task needs a logged-in website session (log in to X, check my account, wishlist, orders), JS-rendered or bot-protected pages, or clicking through a site.
---

# Browser agent (browser-use + agent-access on tower)

## The stack

Everything runs on the **tower** host (Unraid). The DSH container has no docker CLI, so every command goes through tower:

- From a tower remote-workspace session: plain `bash`.
- From any other session: `remote_ssh_exec` with profile `tower` (id `pmuo1fx1k3o0b`).

| Piece | Where |
|---|---|
| `browser-agent` container | `browser-use` CLI + `aac` 0.11; runs scripts as user `browseruse` |
| `browser-agent-chrome` container | the persistent Chrome (profile `/data/profile`, cookies survive restarts); the user can watch it live over noVNC at `http://10.0.0.24:6080` |
| Workspace | `/workspace` in the container = `/srv/appdata/browser-agent/workspace` on tower; one subfolder per site |
| aac pairing | `/home/browseruse/.access-protocol` (persisted); paired to the user's Bitwarden device |
| Wrapper | `/srv/appdata/t3code/home/.agents/skills/browser-agent/scripts/ba.sh` (tower path) |

Call the wrapper as `$BA` below:

```bash
BA=/srv/appdata/t3code/home/.agents/skills/browser-agent/scripts/ba.sh
$BA status                                   # aac pairing + open tabs
$BA py <<'PY'                                # browser-use Python, helpers pre-imported
new_tab("https://example.com"); wait_for_load()
print(page_info())
PY
$BA py --creds example.com -w /workspace/example < /srv/appdata/browser-agent/workspace/example/login.py
$BA shot NAME [--full]                       # prints a DSH path; open it with read_image
$BA sh 'ls /workspace'                       # shell in the agent container
```

`browser-use skill` (run via `$BA sh`) prints the full helper reference: `new_tab`, `goto_url`, `js`, `fill_input`, `click_at_xy`, `wait_for_load`, `cdp`, `capture_screenshot`, and the rest.

## Workflow

1. **Check state.** `$BA status`. Reuse a tab already on the target site (`switch_tab`); otherwise `new_tab(url)` once, then `goto_url` within it. Leave other tabs (the user's) alone.
2. **Look before acting.** Prefer DOM reads: `js("document.querySelector('main').innerText")`, or list visible inputs and buttons with their `id`, `name`, `type`. Use `$BA shot` + `read_image` when layout matters or a step stalls.
3. **Log in with secrets kept out of context.** Check `/srv/appdata/browser-agent/workspace/<site>/login.py` for an existing recipe first. Otherwise write one there that reads `AAC_USERNAME`, `AAC_PASSWORD`, `AAC_TOTP` from `os.environ` and prints only step names, never values. Run it with `$BA py --creds <bare-domain> -w /workspace/<site> < .../login.py`. The session cookie persists in Chrome, so later scripts need no `--creds`.
4. **Extract.** Scroll to load lazy content (`js("window.scrollBy(0,2000)")` in a loop), then pull structured text per card (`article`, list items) rather than the whole body.
5. **Save the recipe.** Leave working `login.py` and extraction scripts in the site folder, `chown -R 911:911` it, and use `/workspace/zalando/login.py` as the template.

Done when the user's question is answered from page data, and any new login recipe is saved in its site folder.

## Credentials (aac)

- `--creds` wraps the run in `aac run --domain D --env-all`, which injects `AAC_USERNAME`, `AAC_PASSWORD`, `AAC_TOTP`, `AAC_URI`, `AAC_NOTES`. Use the bare domain the vault item matches (`zalando.se`, not a URL).
- The value lives only inside the script process: build scripts to consume it, and print presence checks such as `"pass" if pw else "-"`.
- Exit 4 / "Request denied": no vault match, or the user declined on their device. Ask which domain the item is stored under.
- Exit 3 or no peer in `$BA status`: pairing is stale. Ask the user to run `aac listen` on their trusted device and give you the token, then `$BA sh 'aac connections clear sessions'` and run once with `aac run --token <TOKEN> ...` via `$BA sh`.
- Pause for the user at CAPTCHAs, email or SMS codes, and consent choices that the vault cannot answer; they can act in the noVNC view.

## Gotchas

- **Hidden tab**: a screenshot or scroll on a background tab times out after 60 s. `$BA shot` already retries with `activate_tab(current_tab())`; in your own scripts do the same once.
- **Stacked forms**: login pages often render every step (email, password, reset, register) at once and park the inactive ones off-screen (x around -9997). Test position with `getBoundingClientRect().x >= 0`, not `offsetParent`, and click the submit button inside the field's own `form`.
- **React inputs**: use `fill_input(sel, text)`, which types real key events. Verify by checking `value.length` against the expected length.
- **Screenshot paths**: `capture_screenshot` writes inside the container. Use `$BA shot`, which copies the file to `/home/t3/.dsh/cache/browser-agent/` where `read_image` can see it.

---
name: ship-this
description: Commit this session's work, push it, then archive this DeepSeek Harness session from the Web GUI sidebar. Use when the user says "ship this" or "ship it".
---

# Ship this

Three gated stages: commit, push, archive. Each stage starts only after the previous one succeeds. On any failure, stop, report the exact error, and leave the session unarchived.

## 1. Commit

1. List every path you created, edited, or deleted in this session: your `write` and `edit` calls, plus files your `bash` commands changed. This list is the commit scope.
2. Run `git status --porcelain` in each repository that holds those paths. Other dirty files stay unstaged; name them in the final report.
3. If a scoped path is missing from `git status`, it is already committed or ignored. Drop it from the list.
4. Stage only the scoped paths: `git add -- <path>...`. Use `git rm --cached`/`git add -A -- <path>` for deletions.
5. Commit with a Conventional Commits message that states what the session changed and why, in plain prose. Keep repository hooks enabled.
6. Nothing to stage and no unpushed commits (`git log @{u}..` is empty): report "nothing to ship" and stop.

Done when `git diff --cached` is empty and `git log -1` shows the new commit.

## 2. Push

1. `git push`. Without an upstream: `git push -u origin HEAD`.
2. A rejected push (non-fast-forward, hook, auth) stops the skill. Leave the repository as it is: no force push, no rebase, unless the user asks.

Done when `git status -sb` shows the branch up to date with its upstream.

## 3. Archive the session

Archiving calls `workspace/archiveSession` on the Web GUI. It hides the session from the sidebar and keeps its history on disk, so the user can restore it from the archived list.

### Find your session id

- First try `echo "$DSH_SESSION_ID"` in `bash`. Local workspaces set it.
- Remote-SSH workspaces leave it empty. Plant a nonce instead: call `todo_write` with one item whose content is `ship-nonce-<random hex>`. The archive script below matches the session whose `todos` projection holds that nonce.

### Read the cookie secret

Use the `read` tool on `~/.dsh/.credentials.yaml` on the Harness host (the host serving the GUI; `read` runs there even in Remote-SSH workspaces). The value is `records."client-connection/browser-session".payload.secret`. Keep it out of chat text and out of files.

### Schedule the archive

The GUI refuses to archive a session mid-turn (`workspace/session-active`). The script therefore waits until your turn ends before it archives.

1. Open the GUI URL from the runtime context ("DeepSeek Harness Web GUI URL") with `mcp__chrome-devtools__new_page`, `background: true`, `isolatedContext: "dsh-ship"`. A 401 page is expected; the script authenticates itself.
2. Run this with `mcp__chrome-devtools__evaluate_script`, `waitForStableDom: false`, after filling `SECRET` and either `SESSION_ID` or `NONCE` (leave the other as `''`):

```js
async () => {
  const SECRET = '...', SESSION_ID = '', NONCE = '';
  const b64u = (b) => btoa(String.fromCharCode(...new Uint8Array(b))).replaceAll('+', '-').replaceAll('/', '_').replace(/=+$/, '');
  const unb64u = (s) => Uint8Array.from(atob(s.replaceAll('-', '+').replaceAll('_', '/') + '='.repeat((4 - s.length % 4) % 4)), (c) => c.charCodeAt(0));
  const enc = new TextEncoder();
  const authority = location.host;
  const cookie = 'dsh-auth-' + b64u(await crypto.subtle.digest('SHA-256', enc.encode(authority)));
  const now = Date.now();
  const body = b64u(enc.encode(JSON.stringify({ version: 1, authority, issuedAt: now, expiresAt: now + 30 * 60 * 1000 })));
  const key = await crypto.subtle.importKey('raw', unb64u(SECRET), { name: 'HMAC', hash: 'SHA-256' }, false, ['sign']);
  document.cookie = `${cookie}=v1.${body}.${b64u(await crypto.subtle.sign('HMAC', key, enc.encode(body)))}; Path=/; Max-Age=1800`;
  const rpc = async (method, args) => (await (await fetch('/api/' + method, {
    method: 'POST', headers: { 'content-type': 'application/json' },
    body: JSON.stringify({ type: 'client-request', rpcId: crypto.randomUUID(), method, payload: { args } }),
  })).json()).result;
  const list = await rpc('session/list', { _request: {} });
  if (!list.ok) return list;
  const matches = SESSION_ID ? list.value.items.filter((i) => i.sessionId === SESSION_ID)
    : list.value.items.filter((i) => JSON.stringify(i.projections?.values?.todos ?? []).includes(NONCE));
  if (matches.length !== 1) return { error: 'expected exactly one session', matches: matches.map((i) => i.sessionId) };
  const sessionId = matches[0].sessionId;
  const archive = async (attempt) => {
    const r = await rpc('workspace/archiveSession', { request: { sessionId, stopActivity: attempt >= 12 } });
    document.title = r.ok ? 'archived ' + sessionId : 'archive pending: ' + r.error.code;
    if (!r.ok && r.error.code === 'workspace/session-active') setTimeout(() => archive(attempt + 1), 10000);
  };
  setTimeout(() => archive(0), 15000);
  return { scheduled: sessionId };
}
```

3. A result other than `{ scheduled: ... }` means the archive did not get scheduled. Report the returned error, close the page, and stop.

The script first tries 15 s after your turn ends, then retries every 10 s. After about two minutes it forces the archive with `stopActivity: true`, which stops any job or subagent still running in this session. Leave the page open; the tab title shows the outcome.

## Final report

End your turn right after scheduling the archive. Keep the reply short: commit hash and subject, branch and remote it was pushed to, dirty files left unstaged, and the archived session id. The session disappears from the sidebar shortly after this reply.

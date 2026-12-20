# Agent skills

The skills DeepSeek Harness loads for every session. Inside the `deepseek-harness`
container this directory is `/home/t3/.agents/skills`; on `tower` it is
`/srv/appdata/t3code/home/.agents/skills`.

## Layout

- **Own skills** are plain directories here: `blast-radius`, `browser-agent`,
  `council`, `how`, `ship-this`, `show-me-your-work`, `unslop`, `why`. Edit them in
  place and commit.
- **Linked skills** are symlinks into `/home/t3/.dsh/vendor/` or `/opt/dsh/skills/`.
  Git stores only the link, so the set of enabled third-party skills is versioned
  but their contents are not. Add a skill with `ln -s <target> <name>`, remove it by
  deleting the link.

## Vendor sources

Each of these is its own clone under `/home/t3/.dsh/vendor/`. Update with
`git -C <dir> pull`.

| Directory           | Upstream                                    |
| ------------------- | ------------------------------------------- |
| `caveman`           | https://github.com/JuliusBrussee/caveman    |
| `mattpocock-skills` | https://github.com/mattpocock/skills        |
| `impeccable`        | https://github.com/pbakaus/impeccable       |
| `tstack`            | https://github.com/t3dotgg/tstack           |
| `solidcraft-skills` | installed by `/srv/compose/solidcraft/auto-update` |
| `printlint-skill`   | installed with the printlint MCP server     |

The symlink targets are container paths, so they resolve inside `deepseek-harness`
and look broken from the host.

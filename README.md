# bash-prompts

Interactive selection prompts for Bash 3.2+, drawn inline in the terminal:

| Function | Asks for | Result |
|---|---|---|
| `pick_select` | one row | ID in `PICK_VALUE` |
| `pick_multiselect` | checked rows | flags in `PICK_STATE` |
| `pick_dependencies` | checked rows with prerequisites | flags in `PICK_STATE` |
| `pick_choices` | one value per row | values in `PICK_RESULT` |
| `pick_keybinding` | a key combination | key in `PICK_VALUE` |

Rows can be grouped, and the groups can be laid out as tabs, sub-tabs, or a left
column. Tested on macOS; it needs `tput`, `stty`, `dd`, `mktemp`, `cat`, and `rm`,
and key capture on macOS also uses `mkfifo` and `osascript`.

## Install

```bash
curl -fsSLO https://github.com/undervoke/bash-prompts/releases/latest/download/bash-prompts.sh
source ./bash-prompts.sh
```

Pin a version by replacing `latest/download` with `download/vX.Y.Z`. From a
checkout, source `lib/bash-prompts.sh` instead.

## Usage

Describe rows in parallel, zero-based arrays, call a function, and read the
result when it returns `0`:

```bash
source ./bash-prompts.sh
PICK_ID=(terminal editor browser)
PICK_LABEL=(Terminal Editor Browser)
PICK_GROUP=(Workspace Workspace Tools)
PICK_PROMPT='Which app should open?'

if pick_select; then
    printf 'Selected: %s\n' "$PICK_VALUE"
fi
```

```bash
PICK_ID=(editor keymap)
PICK_LABEL=('Editor' 'Editor key map')
PICK_VALUES=('installed, update, remove' 'not applied, apply')
PICK_OFF=('remove' 'not applied')
PICK_DEPS=('' 'editor')

if pick_choices; then
    printf '%s\n' "${PICK_RESULT[@]}"
fi
```

Every prompt returns `0` on submit, `1` on cancel, `2` on invalid input or
without an interactive terminal, `3` on Back, and `4` when an entry that opens
a screen was chosen; on `3` and `4` its outputs hold the unsubmitted state. `pick_run`, kept for compatibility, returns only `0` or `1`.

The prompt draws at the cursor and erases itself when it ends, so start it on a
fresh line and print results afterwards. `pick_screen <command>` runs a flow of
prompts on the alternate screen instead.

Callback functions (`PICK_EDIT`, `PICK_FORMAT`, `PICK_ON_CHANGE`,
`PICK_KEYBINDING_CHECK`, and the review hooks) run in the calling shell while the
prompt owns the terminal. They must not print, read standard input, or start
another prompt.

## Reference

The header of [`lib/bash-prompts.sh`](lib/bash-prompts.sh) lists every public
function and variable: row and group inputs, layouts (`PICK_TABS`,
`PICK_LEFTTABS`, `pick_group … tabs|side`), search, favorites, value and edit
rows, the submit tab and its review, keys, key bindings, and dependencies. Other
`pick_*` functions and `PICK_*` variables are internal.

Key bindings are arrays such as `PICK_KEYS_TOGGLE=(Space x)`, assigned after
sourcing; the prompt's hint line shows the active ones.

## Examples

`./demo` opens a launcher for the scripts in [`examples/`](examples/);
`./demo <name>` runs one directly, and `./demo --list` lists them.

## Build and release

`bash scripts/bundle.sh` builds the standalone `dist/bash-prompts.sh`. To
release, set `PICK_VERSION`, add its section to [CHANGELOG.md](CHANGELOG.md),
and push the tag `vX.Y.Z`; the release workflow attaches the bundle and
`LICENSE` to the GitHub Release.

## License

MIT; see [LICENSE](LICENSE).

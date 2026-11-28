#!/bin/bash
# A root tab holds a left column, whose entries may have tabs of their own.
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd -P) || exit 1
source "$ROOT/lib/bash-prompts.sh" || exit 2

PICK_PROMPT='Workspace settings'
PICK_TABS=1
pick_group general 'General'
pick_group profiles 'Profiles' '' side
pick_group desktop 'Desktop tools' profiles
pick_group editor 'Editor' desktop tabs
pick_group files 'Files' editor
pick_group display 'Display' editor
pick_group terminal 'Terminal' desktop tabs
pick_group shell 'Shell' terminal
pick_group sessions 'Sessions' terminal
pick_group services 'Services' profiles
pick_group sync 'Sync' services
pick_group apply 'Apply'

PICK_TAB=editor
PICK_SUBMIT_TAB=apply
PICK_KEYS_TOGGLE=(Space Enter)
PICK_KEYS_SUBMIT=()
PICK_CONFIRM_PROMPT='Save workspace settings?'
PICK_ID=(theme format save numbers wrap login restore sync)
PICK_LABEL=('Theme' 'Format on save' 'Auto-save' 'Line numbers' 'Word wrap' 'Login shell' 'Restore sessions' 'Sync settings')
PICK_GROUP=(general files files display display shell sessions sync)
PICK_VALUES=('system, light, dark' 'off, on' 'manual, after delay' 'on, off' 'off, on' 'default, bash, zsh' 'on, off' 'manual, automatic')

if pick_choices; then
    printf '%s (last shown: %s)\n' "$PICK_PROMPT" "$PICK_TAB"
    for ((i=0; i<${#PICK_ID[@]}; i++)); do
        [[ ${PICK_RESULT[i]} == "${PICK_CURRENT[i]}" ]] || printf '  %s: %s -> %s\n' "${PICK_ID[i]}" "${PICK_CURRENT[i]}" "${PICK_RESULT[i]}"
    done
else
    rc=$?
    if [[ $rc == 1 ]]; then printf 'Cancelled.\n'
    else printf 'Prompt failed (status %s).\n' "$rc" >&2; fi
    exit "$rc"
fi

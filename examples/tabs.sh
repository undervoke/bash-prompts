#!/bin/bash
# Root tabs with the default keys: Left/Right switch tabs from the bar and
# from the rows, Enter on the bar goes in, and Enter in the rows submits.
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd -P) || exit 1
source "$ROOT/lib/bash-prompts.sh" || exit 2

PICK_PROMPT='Which items should be included?'
PICK_TABS=1
pick_group tools 'Tools'
pick_group documents 'Documents'
PICK_ID=(editor formatter notes drafts)
PICK_LABEL=('Editor' 'Formatter' 'Notes' 'Drafts')
PICK_GROUP=(tools tools documents documents)
PICK_STATE=(1 0 0 0)

if pick_multiselect; then
    ids=
    pick_selected_indices
    for i in "${PICK_SELECTED_INDICES[@]}"; do
        ids="${ids:+$ids, }${PICK_ID[i]}"
    done
    printf '%s %s\n' "$PICK_PROMPT" "${ids:-(none)}"
else
    rc=$?
    if [[ $rc == 1 ]]; then printf 'Cancelled.\n'
    else printf 'Prompt failed (status %s).\n' "$rc" >&2; fi
    exit "$rc"
fi

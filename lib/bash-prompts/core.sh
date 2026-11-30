# bash-prompts: core item utilities and non-interactive helpers.
# Function definitions only; sourced in the caller shell by lib/bash-prompts.sh.

pick_err() {
    # With PICK_QUIET set (interactive use), route the message to the
    # on-screen notice instead of writing over the terminal frame.
    if [[ ${PICK_QUIET:-0} == 1 ]]; then
        pick_message "$PICK_STYLE_ERROR" "${PICK_MSG:+$PICK_MSG; }$*"
    else
        printf 'pick: %s\n' "$*" >&2
    fi
}

pick_message() {
    # $1 = style, $2 = text shown above the key hint until the next action.
    PICK_MSG_STYLE=$1
    PICK_MSG=$2
}

pick_trim() {
    local s=$1
    while [[ $s == ' '* || $s == $'\t'* ]]; do s=${s#?}; done
    while [[ $s == *' ' || $s == *$'\t' ]]; do s=${s%?}; done
    printf '%s' "$s"
}

pick_split_csv() {
    # Keep per-token normalization in the current shell because dependency
    # refresh calls it repeatedly; trim spaces/tabs, then trailing newlines
    # for compatibility with the previous $(pick_trim ...) substitution.
    PICK_SPLIT=()
    local csv=$1 part
    [[ -n $csv ]] || return 0
    while true; do
        part=${csv%%,*}
        while [[ $part == ' '* || $part == $'\t'* ]]; do part=${part#?}; done
        while [[ $part == *' ' || $part == *$'\t' ]]; do part=${part%?}; done
        while [[ $part == *$'\n' ]]; do part=${part%?}; done
        PICK_SPLIT[${#PICK_SPLIT[@]}]=$part
        [[ $csv == *,* ]] || break
        csv=${csv#*,}
    done
}

pick_find_id() {
    local want=$1 i
    for ((i=0; i<${#PICK_LABEL[@]}; i++)); do
        if [[ ${PICK_ID[i]-${PICK_LABEL[i]}} == "$want" ]]; then
            printf '%s' "$i"
            return 0
        fi
    done
    printf '%s' "-1"
}

pick_index_bucket() {
    # Mix sampled bytes into the caller's slot so shared prefixes and
    # suffixes do not concentrate the usual IDs in one bucket.
    local LC_ALL=C first middle last prev
    printf -v first '%d' "'${1:0:1}"
    printf -v middle '%d' "'${1:${#1}/2:1}"
    printf -v last '%d' "'${1: -1:1}"
    printf -v prev '%d' "'${1: -2:1}"
    slot=$(((first * 31 + middle * 13 + last * 17 + prev * 7 + ${#1} + ${2:-0}) & 255))
}

pick_id_bucket() {
    # Case-insensitive shell matching can equate keys with different hashes.
    if shopt -q nocasematch; then slot=0; else pick_index_bucket "$1"; fi
}

pick_index_lookup() {
    # $2 contains only row indices; $3 names the array of their keys.
    local k ref IFS=' '
    PICK_INDEX_AT=-1
    for k in $2; do
        ref="$3[$k]"
        if [[ ${!ref} == "$1" ]]; then PICK_INDEX_AT=$k; break; fi
    done
}

pick_validate_items() {
    local i id slot PICK_INDEX_AT
    PICK_ITEM_MAP=(); PICK_ITEM_KEYS=()
    for ((i=0; i<${#PICK_LABEL[@]}; i++)); do
        id=${PICK_ID[i]-${PICK_LABEL[i]}}
        pick_id_bucket "$id"
        pick_index_lookup "$id" "${PICK_ITEM_MAP[slot]-}" PICK_ITEM_KEYS
        if ((PICK_INDEX_AT >= 0)); then
            pick_err "duplicate ID '$id'"
            return 1
        fi
        PICK_ITEM_MAP[slot]+=" $i"
        PICK_ITEM_KEYS[i]=$id
    done
}

pick_find_id_into() {
    # $2 names the caller's result variable; the prompt owns the item index.
    local slot PICK_INDEX_AT
    pick_id_bucket "$1"
    pick_index_lookup "$1" "${PICK_ITEM_MAP[slot]-}" PICK_ITEM_KEYS
    printf -v "$2" '%s' "$PICK_INDEX_AT"
}

pick_find_label() {
    # $1 = label; prints the row index, or -1.
    local want=$1 i n
    n=${#PICK_LABEL[@]}
    for ((i=0; i<n; i++)); do
        if [[ ${PICK_LABEL[i]} == "$want" ]]; then printf '%s' "$i"; return 0; fi
    done
    printf '%s' "-1"
}

pick_focusable() {
    # $1 = item index; 0 when the row takes the focus. Unset means 1.
    # A non-numeric index never takes it, so a stale cursor cannot land.
    [[ -n ${1-} && $1 != *[!0-9]* && ${PICK_FOCUSABLE[$1]:-1} != 0 ]]
}

pick_has_focusable() {
    # 0 when at least one row in PICK_FOCUS takes the focus.
    local k
    for ((k=0; k<${#PICK_FOCUS[@]}; k++)); do
        pick_focusable "${PICK_FOCUS[k]}" && return 0
    done
    return 1
}

pick_edge_focusable() {
    # $1 = 1 for the first focusable row, -1 for the last. Sets
    # PICK_CURSOR; returns 1 when no row takes the focus.
    local dir=$1 n=${#PICK_FOCUS[@]} at
    ((n)) || return 1
    if ((dir > 0)); then at=0; else at=$((n - 1)); fi
    while ((at >= 0 && at < n)); do
        if pick_focusable "${PICK_FOCUS[at]}"; then PICK_CURSOR=$at; return 0; fi
        at=$((at + dir))
    done
    return 1
}

pick_focus_dir() {
    # $1 = -1 up, 1 down; moves PICK_CURSOR to the nearest focusable row
    # strictly in that direction, without wrapping. Returns 1 when there
    # is none.
    local dir=$1 at=$PICK_CURSOR n=${#PICK_FOCUS[@]}
    while true; do
        at=$((at + dir))
        ((at >= 0 && at < n)) || return 1
        pick_focusable "${PICK_FOCUS[at]}" || continue
        PICK_CURSOR=$at
        return 0
    done
}

pick_normalize_cursor() {
    # Keeps the cursor where it is when that row takes the focus, else
    # moves it to the first focusable row. A page of only unfocusable
    # rows keeps the cursor off the focus, like an empty page.
    if ((${#PICK_FOCUS[@]})) && ! pick_focusable "${PICK_FOCUS[PICK_CURSOR]:-}"; then
        pick_edge_focusable 1 || PICK_CURSOR=0
    fi
}

pick_selected_indices() {
    local i
    PICK_SELECTED_INDICES=()
    for ((i=0; i<${#PICK_LABEL[@]}; i++)); do
        [[ ${PICK_STATE[i]:-0} == 1 && ${PICK_VALID[i]:-1} != 0 ]] || continue
        PICK_SELECTED_INDICES[${#PICK_SELECTED_INDICES[@]}]=$i
    done
}

pick_sel_count() {
    local i n c=0
    n=${#PICK_LABEL[@]}
    for ((i=0; i<n; i++)); do [[ ${PICK_STATE[i]:-0} == 1 ]] && c=$((c + 1)); done
    printf '%s' "$c"
}

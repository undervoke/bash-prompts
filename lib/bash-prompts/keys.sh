# bash-prompts: key bindings, escape sequences, and the key hint.
# Function definitions only; sourced in the caller shell by lib/bash-prompts.sh.

pick_hint() {
    # $1 = width; fills PICK_HINT with the active bindings, wrapped to width.
    # Verbs follow the PICK_KEY_HELP order set by pick_prepare_keys.
    local cols=$1 i seg line= verbs help move=move turn=value lr=tab depth=${#PICK_PATH[@]} level=$PICK_LAYOUT_FOCUS kind
    if [[ -n $PICK_FIELD ]] || ((${#PICK_ROW_MENU[@]})); then PICK_HINT=("${PICK_FIELD_HINT:-Enter save  Esc cancel}"); return 0; fi
    if ((PICK_SEARCH_EDIT >= 0)); then
        PICK_HINT=('Up back  Enter list  Down continue  Esc clear'); return 0
    fi
    help=("${PICK_KEY_HELP[@]}")
    if ((PICK_CONFIRMING)); then
        move=scroll
        turn=choose
        lr=choose
        verbs=(up down - - prev next select - - - - back back back prev next)
        help[6]=Enter/Space
    elif [[ $PICK_MODE == single ]]; then verbs=(up down prev next - - - - - - select back cancel - - -)
    elif [[ $PICK_MODE == dependencies ]]; then verbs=(up down prev next - - toggle - all clear submit back cancel - - -)
    elif [[ $PICK_MODE == choices ]]; then
        verbs=(up down prev next prev next - - - - submit back cancel - - -)
        i=${PICK_FOCUS[PICK_CURSOR]:--1}
        if ((i < 0)); then i=${#PICK_LABEL[@]}; verbs[4]=-; verbs[5]=-; fi
        if pick_on_submit_page || [[ -z ${PICK_EDIT[i]-} && ${help[6]} != off ]]; then
            # Toggle and Edit do the same here.
            if [[ ${help[7]} != off ]]; then help[6]="${help[6]}/${help[7]}"; fi
            help[7]=off
        fi
        if pick_on_submit_page; then
            verbs[4]=-; verbs[5]=-; verbs[6]=choose
        else
            if ((PICK_SEARCH_EMPTY < 0)) && pick_focusable "$i" && [[ -z ${PICK_DISABLED[i]:-} ]] && pick_next_allowed "$i"; then pick_format_value "$i" "$PICK_NEXT"; verbs[6]="$PICK_ARROW $PICK_TEXT"; fi
            if [[ -n ${PICK_LINK[i]-} ]]; then verbs[4]=-; verbs[5]=-; verbs[6]='go to'; fi
            if [[ -n ${PICK_EDIT[i]-} ]]; then
                verbs[7]=edit
                ((${#PICK_KEYS_EDIT[@]})) || verbs[6]=edit
            elif [[ ${help[7]} != off ]]; then verbs[7]=${verbs[6]}; fi
        fi
    else verbs=(up down prev next - - toggle - all none submit back cancel - - -); fi
    [[ ${PICK_BACK:-0} != 1 ]] || verbs[12]=back
    [[ -z ${PICK_LEAVING:-} ]] || verbs[12]=leave
    # Without groups the group keys only move a page, which goes unnamed.
    if [[ ${verbs[3]} != - ]] && ((!PICK_CONFIRMING)) && ! pick_page_grouped; then verbs[2]=-; verbs[3]=-; fi
    if ((depth && level != 1 && !PICK_CONFIRMING)); then
        # Esc and the Cancel keys leave for the tabs here, whatever Esc is
        # bound to.
        for ((i=0; i<${#help[@]}; i++)); do
            seg=/${help[i]}/
            seg=${seg//\/Esc\//\/}
            seg=${seg#/}
            seg=${seg%/}
            help[i]=${seg:-off}
        done
        seg=Esc
        [[ ${help[12]} == off ]] || seg="$seg/${help[12]}"
        [[ ${help[13]} == off ]] || seg="$seg/${help[13]}"
        help[12]=off
        help[13]=$seg
        verbs[13]=tabs
        # Left leaves a page beside a column, and a column inside another
        # container; in a page of tabs, left and right switch tabs.
        if ((level)); then kind=${PICK_LAYOUT_KIND[${PICK_PATH[level - 1]}]}
        else kind=${PICK_LAYOUT_KIND[${PICK_PATH[depth - 1]}]}; fi
        if [[ $kind == side ]]; then
            [[ ${help[14]} == off ]] || help[13]="${help[14]}/${help[13]}"
            verbs[14]=-
            ((level)) || verbs[15]=-
        elif ((!level)); then
            verbs[14]=prev; verbs[15]=next
        fi
    fi
    if ((level && !PICK_CONFIRMING)); then
        verbs[2]=-; verbs[3]=-; verbs[4]=-; verbs[5]=-; verbs[6]=-; verbs[7]=-; verbs[10]=-
        verbs[14]=prev; verbs[15]=next
        # The left column goes up and down, and opens its tab to the right;
        # its submit item submits instead.
        if [[ ${PICK_LAYOUT_KIND[${PICK_PATH[level - 1]}]} == side ]]; then
            move=tab; verbs[14]=-; verbs[15]=open
            help[6]=${PICK_KEY_HELP[6]}; help[7]=${PICK_KEY_HELP[7]}
            if pick_at_side_submit; then
                if ! pick_inplace_review || [[ $PICK_REVIEW_STATE == running ]]; then verbs[15]=-; fi
                verbs[6]=submit
                for i in 7 10; do
                    [[ ${help[i]} != off ]] || continue
                    [[ ${help[6]} == off ]] && help[6]=${help[i]} || help[6]="${help[6]}/${help[i]}"
                    help[i]=off
                done
            else
                # Toggle shows or hides the panel; Edit and Submit open the tab.
                verbs[6]=panel
            fi
        else
            verbs[10]=open
        fi
    fi
    if ((!PICK_CONFIRMING)) && pick_at_opens; then
        # Toggle, Edit, and Submit all open the entry's screen.
        verbs[4]=-; verbs[5]=-; verbs[6]=-; verbs[7]=-; verbs[10]=open
        for i in 6 7; do
            [[ ${help[i]} != off ]] || continue
            [[ ${help[10]} == off ]] && help[10]=${help[i]} || help[10]="${help[10]}/${help[i]}"
        done
        if ((level)) && [[ ${PICK_LAYOUT_KIND[${PICK_PATH[level - 1]}]} == side ]]; then verbs[15]=-; fi
    fi
    if [[ ${verbs[10]} == submit && ${help[10]} != off ]] && ((PICK_SUBMIT_GROUP >= 0)); then
        # Submit acts on the focused row, as Toggle or Edit does.
        if [[ ${help[7]} != off ]]; then i=7; else i=6; fi
        [[ ${help[i]} == off ]] && help[i]=${help[10]} || help[i]="${help[i]}/${help[10]}"
        verbs[10]=-
    fi
    if ((PICK_REVIEW_FOCUS)); then
        move=scroll
        verbs=(up down - - - - - - - - - - - back - -)
        if pick_at_side_submit; then
            [[ ${help[14]} == off ]] || verbs[14]=back
            if [[ ${help[13]} == off ]]; then help[13]=Esc; else help[13]="Esc/${help[13]}"; fi
        fi
    fi
    # Each pair shares one segment when both its keys are bound.
    if [[ ${help[0]} != off && ${help[1]} != off ]]; then
        verbs[0]=-
        verbs[1]=$move
        help[1]="${help[0]} ${help[1]}"
    fi
    if [[ ${verbs[2]} != - && ${help[2]} != off && ${help[3]} != off ]]; then
        verbs[2]=-
        verbs[3]=group
        help[3]="${help[2]} ${help[3]}"
    fi
    if [[ ${verbs[4]} != - && ${help[4]} != off && ${help[5]} != off ]]; then
        verbs[4]=-
        verbs[5]=$turn
        help[5]="${help[4]} ${help[5]}"
    fi
    if [[ ${verbs[14]} == prev && ${verbs[15]} == next && ${help[14]} != off && ${help[15]} != off ]]; then
        verbs[14]=-
        verbs[15]=$lr
        help[15]="${help[14]} ${help[15]}"
    fi
    if [[ $PICK_FAVORITE_KEYS != off ]] && pick_favorite_column; then
        if [[ -n ${PICK_FAV_ON[PICK_FAV_AT]-} ]]; then verbs+=(unfavorite); else verbs+=(favorite); fi
        help+=("$PICK_FAVORITE_KEYS")
    fi
    if ((PICK_SEARCH_ENABLED && !PICK_CONFIRMING)); then
        pick_search_nearest
        if ((PICK_SEARCH_NEAREST >= 0)); then verbs+=(search); help+=("$PICK_SEARCH_KEYS"); fi
    fi
    PICK_HINT=()
    for ((i=0; i<${#verbs[@]}; i++)); do
        [[ ${verbs[i]} != - && ${help[i]} != off ]] || continue
        seg="${help[i]} ${verbs[i]}"
        if [[ -z $line ]]; then line=$seg
        elif ((${#line} + 2 + ${#seg} <= cols)); then line="$line  $seg"
        else PICK_HINT[${#PICK_HINT[@]}]=$line; line=$seg; fi
    done
    [[ -z $line ]] || PICK_HINT[${#PICK_HINT[@]}]=$line
}

pick_read_byte() {
    # dd honors the terminal's VMIN/VTIME; Bash 3.2 read -n imposes VMIN=1.
    # Keep a trailing newline so Enter is distinguishable from no input.
    seq=$(dd bs=1 count=1 2>/dev/null; printf '.')
    seq=${seq%.}
}

pick_read_key() {
    # With $1=1, only start a key if input is queued. Once started, finish
    # decoding it as usual. Returns 1 on cancellation/lost terminal and
    # 2 on resize or an empty queue.
    local start seq
    # The read carries a one-second timeout as an interrupt backstop:
    # a returning caller trap resumes inside read, so without it the
    # cancel would wait for the next keypress. A failure ends the
    # session unless it is a proven timeout with no pending interrupt;
    # only elapsed time distinguishes the two on Bash 3.2, where both
    # report the same status.
    PICK_PRESSED=
    if ((${PICK_SEARCH_EDIT:--1} >= 0)); then local LC_ALL=C; fi
    if ((${PICK_SEARCH_PENDING:-0})); then
        PICK_PRESSED=$PICK_SEARCH_BYTE
        PICK_SEARCH_PENDING=0
    elif [[ ${1:-0} == 1 ]]; then
        pick_read_byte
        [[ -z ${PICK_GOT_SIGNAL:-} ]] || return 1
        [[ -n $seq ]] || return 2
        PICK_PRESSED=$seq
    else
        while true; do
            start=$SECONDS
            if IFS= read -rsn1 -t 1 PICK_PRESSED; then break; fi
            [[ -z ${PICK_GOT_SIGNAL:-} ]] || return 1
            ((SECONDS - start >= 1)) || return 1
            # The timeout tick also picks up a resized terminal.
            pick_term_size
            [[ $PICK_TROWS == "$PICK_PREV_ROWS" && $PICK_TCOLS == "$PICK_PREV_COLS" ]] || return 2
        done
    fi
    pick_decode_key
}

pick_decode_key() {
    local seq part
    # A key that arrived after a returning handler fired must not be
    # dispatched: the terminal is already restored, so cancel instead
    # of acting on stale input.
    [[ -z ${PICK_GOT_SIGNAL:-} ]] || return 1
    if [[ $PICK_PRESSED == $'\e' ]]; then
        pick_read_byte
        if [[ -z $seq ]]; then
            # Give a split sequence the same 0.1s grace as a lone Esc.
            [[ -z ${PICK_GOT_SIGNAL:-} ]] || return 1
            stty time 1 || return 1
            [[ -z ${PICK_GOT_SIGNAL:-} ]] || return 1
            pick_read_byte
            [[ -z ${PICK_GOT_SIGNAL:-} ]] || return 1
            stty time 0 || return 1
        fi
        if [[ -n $seq ]]; then
            case $seq in
                '['|'O')
                    # Consume the whole terminal sequence, even if it
                    # is unmapped, so its tail cannot trigger a plain key.
                    while IFS= read -rsn1 -t 1 part; do
                        [[ -z ${PICK_GOT_SIGNAL:-} ]] || break
                        seq="$seq$part"
                        # Parameter and intermediate bytes, listed because a
                        # range would follow the locale's collation.
                        case $part in
                            [0123456789:\;\<=\>?]|[\ \!\"\#\$%\&\'\(\)\*+,./-]) ;;
                            *) break ;;
                        esac
                    done
                    ;;
            esac
        fi
        [[ -z ${PICK_GOT_SIGNAL:-} ]] || return 1
        case $seq in
            '') PICK_PRESSED=Esc ;;
            '[A'|'OA') PICK_PRESSED=Up ;;
            '[B'|'OB') PICK_PRESSED=Down ;;
            '[C'|'OC') PICK_PRESSED=Right ;;
            '[D'|'OD') PICK_PRESSED=Left ;;
            '[Z') PICK_PRESSED=Shift+Tab ;;
            '[5~') PICK_PRESSED=PgUp ;;
            '[6~') PICK_PRESSED=PgDn ;;
            '[13;9u'|'[27;9;13~') PICK_PRESSED=Cmd+Enter ;;
            $'\n'|$'\r') PICK_PRESSED=Option+Enter ;;
            *) PICK_PRESSED= ;;
        esac
    else
        case $PICK_PRESSED in
            ' ') PICK_PRESSED=Space ;;
            ''|$'\n'|$'\r') PICK_PRESSED=Enter ;;
            $'\t') PICK_PRESSED=Tab ;;
            $'\177'|$'\b') PICK_PRESSED=Backspace ;;
            [$'\x80'-$'\xff'])
                if ((${PICK_SEARCH_EDIT:--1} >= 0)); then pick_search_read_utf8; fi
                ;;
        esac
    fi
}

pick_bind_keys() {
    local action=$1 key i found help=
    local LC_ALL=C
    shift
    for key in "$@"; do
        [[ $key != ' ' ]] || key=Space
        case $key in
            Up|Down|Left|Right|PgUp|PgDn|Space|Enter|Esc|Tab|Shift+Tab|Backspace|Cmd+Enter|Option+Enter|[[:graph:]]) ;;
            *) pick_err "invalid key token '$key' for $action"; return 1 ;;
        esac
        found=0
        for ((i=0; i<${#PICK_BOUND_KEYS[@]}; i++)); do
            [[ ${PICK_BOUND_KEYS[i]} == "$key" ]] || continue
            if [[ ${PICK_BOUND_ACTIONS[i]} != "$action" ]]; then
                pick_err "key '$key' is assigned to both ${PICK_BOUND_ACTIONS[i]} and $action"
                return 1
            fi
            found=1
            break
        done
        ((found)) && continue
        PICK_BOUND_ACTIONS[${#PICK_BOUND_KEYS[@]}]=$action
        PICK_BOUND_KEYS[${#PICK_BOUND_KEYS[@]}]=$key
        [[ -z $help ]] || help="$help/"
        help="$help$key"
    done
    PICK_KEY_HELP[${#PICK_KEY_HELP[@]}]=${help:-off}
}

pick_prepare_keys() {
    PICK_BOUND_KEYS=()
    PICK_BOUND_ACTIONS=()
    PICK_KEY_HELP=()
    pick_bind_keys up "${PICK_KEYS_UP[@]}" || return 1
    pick_bind_keys down "${PICK_KEYS_DOWN[@]}" || return 1
    pick_bind_keys prev_group "${PICK_KEYS_PREV_GROUP[@]}" || return 1
    pick_bind_keys next_group "${PICK_KEYS_NEXT_GROUP[@]}" || return 1
    if [[ $PICK_MODE == choices && $PICK_ALONE == 0 || ${PICK_TABS:-0} == 1 ]] || pick_left_root; then
        pick_bind_keys prev_value "${PICK_KEYS_PREV_VALUE[@]}" || return 1
        pick_bind_keys next_value "${PICK_KEYS_NEXT_VALUE[@]}" || return 1
    else
        pick_bind_keys prev_value
        pick_bind_keys next_value
    fi
    if [[ $PICK_MODE == single ]]; then pick_bind_keys toggle
    else pick_bind_keys toggle "${PICK_KEYS_TOGGLE[@]}" || return 1; fi
    if [[ $PICK_MODE == choices ]]; then pick_bind_keys edit "${PICK_KEYS_EDIT[@]}" || return 1
    else pick_bind_keys edit; fi
    if [[ $PICK_MODE == single || $PICK_MODE == choices ]]; then
        pick_bind_keys all
        pick_bind_keys clear
    else
        pick_bind_keys all "${PICK_KEYS_ALL[@]}" || return 1
        pick_bind_keys clear "${PICK_KEYS_CLEAR[@]}" || return 1
    fi
    pick_bind_keys submit "${PICK_KEYS_SUBMIT[@]}" || return 1
    if [[ $PICK_MODE == dependencies && ${PICK_ALLOW_BACK:-0} == 0 ]]; then pick_bind_keys back
    else pick_bind_keys back "${PICK_KEYS_BACK[@]}" || return 1; fi
    pick_bind_keys cancel "${PICK_KEYS_CANCEL[@]}" || return 1
    pick_bind_keys leave "${PICK_KEYS_LEAVE[@]}" || return 1
    # Left and right move between tabs and columns, and choose on the
    # separate confirmation.
    if [[ $PICK_MODE == choices && $PICK_ALONE == 0 || ${PICK_TABS:-0} == 1 ]] || pick_left_root; then
        pick_bind_keys left "${PICK_KEYS_LEFT[@]}" || return 1
        pick_bind_keys right "${PICK_KEYS_RIGHT[@]}" || return 1
    else
        pick_bind_keys left
        pick_bind_keys right
    fi
}

pick_key_action() {
    local key=$1 i
    PICK_KEY_ACTION=
    for ((i=0; i<${#PICK_BOUND_KEYS[@]}; i++)); do
        if [[ ${PICK_BOUND_KEYS[i]} == "$key" ]]; then
            PICK_KEY_ACTION=${PICK_BOUND_ACTIONS[i]}
            return 0
        fi
    done
}

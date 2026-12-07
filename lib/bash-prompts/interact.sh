# bash-prompts: public entry points and the interactive loop.
# Function definitions only; sourced in the caller shell by lib/bash-prompts.sh.

pick_run() {
    local PICK_MODE=dependencies PICK_ALLOW_EMPTY=0 PICK_ALLOW_BACK=0 PICK_PRESERVE_INITIAL=0 i
    local -a PICK_ITEM_MAP=() PICK_ITEM_KEYS=()
    case ${PICK_DEPENDENCY_MODE:-cascade} in
        cascade|lock) ;;
        *) pick_err "unknown dependency mode '${PICK_DEPENDENCY_MODE}'"; return 1 ;;
    esac
    for ((i=0; i<${#PICK_LABEL[@]}; i++)); do
        PICK_DIRECT[i]=0; PICK_STATE[i]=0; PICK_AUTO[i]=0
    done
    pick_validate_items || return 1
    pick_close_indexed || return 1
    if pick_interact; then return 0; else return 1; fi
}

pick_interact() {
    local rc=1 i got box pending=0 PICK_COUNTS_DIRTY=1 PICK_CLIP_CACHE=1
    local PICK_VALUE_GENERATION=0 PICK_REVIEW_GENERATION=-1 PICK_REVIEW_STATE= PICK_REVIEW_PID=
    local PICK_REVIEW_FOCUS=0 PICK_REVIEW_EDGE=0 PICK_REVIEW_HEIGHT=0 PICK_REVIEW_HOOK=0
    local PICK_REVIEW_SPIN=0 PICK_REVIEW_LINE=-1 PICK_VIEW_ROWS=1 PICK_NUMBER_TYPED=
    local -a PICK_SPINNER_FRAMES=()
    local PICK_REVIEW_TITLE=${PICK_CONFIRM_PROMPT-}
    local -a PICK_SIGNALS=(INT TERM)
    local -a PICK_SIDE_LINES=() PICK_SIDE_ROW=() PICK_SIDE_WIDTH=() PICK_SIDE_ENTRIES=()
    local -a PICK_SIDE_TEXT=() PICK_SIDE_COLS=() PICK_SIDE_FIT=()
    local -a PICK_CLIP_MAP=() PICK_CLIP_KEYS=() PICK_CLIP_TEXT=() PICK_CLIP_WIDTH=()
    local PICK_SEARCH_ENABLED=0 PICK_SEARCH_EDIT=-1 PICK_SEARCH_RETURN_GROUP=-1 PICK_SEARCH_DIRTY=-1 PICK_SEARCH_EMPTY=-1
    local PICK_SEARCH_NEAREST=-1 PICK_SEARCH_KEYS=off PICK_SEARCH_PENDING=0 PICK_SEARCH_BYTE= PICK_SEARCH_TAIL= PICK_SEARCH_DEST=-1
    local PICK_SEARCH_ORDER= PICK_SEARCH_CHANGED=0 PICK_SEARCH_REPAINT=0 PICK_FAVORITE_KEYS=off PICK_FAV_AT=-1
    local PICK_SEARCH_PAINT_BOX=-1 PICK_SEARCH_PAINT_LINE=0 PICK_SEARCH_PAINT_COLS=0
    local PICK_SEARCH_PAINT_ROWS=0 PICK_SEARCH_PAINT_TEXT=
    local -a PICK_SEARCH_BOX=() PICK_SEARCH_QUERY=() PICK_SEARCH_ROWS=() PICK_SEARCH_TEXT=() PICK_SEARCH_TOTAL=()
    local -a PICK_SEARCH_HIDDEN=() PICK_SEARCH_COUNT=() PICK_SEARCH_REACH=() PICK_SEARCH_PAGE_ITEM=()
    local -a PICK_SEARCH_FAILED=() PICK_SEARCH_BLOCKED=()
    local -a PICK_SEARCH_HOME=() PICK_SEARCH_HOME_ITEM=() PICK_SEARCH_HOME_OFFSET=()
    pick_prepare_keys || return 2
    pick_prepare_text
    pick_build_focus || return 2
    if ((!PICK_ALONE)) && [[ -n ${PICK_ROOT_SEARCH-}${PICK_GROUP_SEARCH[*]-} ]]; then pick_search_prepare || return 2; fi
    if ((${#PICK_FAV_LABEL[@]})); then
        # Bound only here, so callers without favorites keep the key free.
        pick_bind_keys favorite "${PICK_KEYS_FAVORITE[@]}" || return 2
        PICK_FAVORITE_KEYS=${PICK_KEY_HELP[${#PICK_KEY_HELP[@]} - 1]}
        unset 'PICK_KEY_HELP[${#PICK_KEY_HELP[@]} - 1]'
    fi
    # Back from an entry's screen, the prompt starts on that entry's empty page.
    ((${#PICK_FOCUS[@]})) || pick_opens "$PICK_ROOT" || { pick_err "no selectable items"; return 2; }
    PICK_CURSOR=0
    if [[ $PICK_MODE == single ]]; then
        for ((i=0; i<${#PICK_FOCUS[@]}; i++)); do
            if [[ ${PICK_FOCUS[i]} == "$PICK_INITIAL_INDEX" ]]; then PICK_CURSOR=$i; break; fi
        done
    fi
    pick_normalize_cursor
    PICK_OFFSET=0
    PICK_MSG=
    PICK_FIELD=
    PICK_CONFIRMING=0
    PICK_SUBMIT_CHOSEN=-1
    PICK_NO_WINDOW=0
    PICK_GOT_SIGNAL=
    PICK_PREV_COUNT=0
    PICK_PREV_ROWS=
    PICK_PREV_COLS=
    if pick_inplace_review && [[ -n ${PICK_REVIEW_START-} ]]; then PICK_SIGNALS+=(HUP QUIT); fi
    pick_traps_save "${PICK_SIGNALS[@]}"
    for i in "${PICK_SIGNALS[@]}"; do trap "pick_on_signal $i" "$i"; done
    if ! pick_setup_term; then
        pick_cleanup_term
        PICK_SAVED_STTY=
        pick_traps_restore
        [[ -z ${PICK_GOT_SIGNAL:-} ]] || return 1
        pick_err "interactive selection needs a terminal"
        return 2
    fi
    pick_recalc_locks
    while true; do
        if [[ -n ${PICK_GOT_SIGNAL:-} ]]; then rc=1; break; fi
        if ((!pending && PICK_SEARCH_DIRTY >= 0)); then pick_search_refresh; fi
        if pick_inplace_review && pick_at_submit_entry; then
            if [[ -z $PICK_REVIEW_STATE || ( $PICK_REVIEW_STATE != paused && $PICK_REVIEW_GENERATION != "$PICK_VALUE_GENERATION" ) ]]; then
                pick_review_open
                pending=0
            fi
        else
            PICK_REVIEW_FOCUS=0
            if [[ $PICK_REVIEW_STATE == running ]]; then pick_review_cancel; fi
            [[ $PICK_REVIEW_STATE != paused ]] || PICK_REVIEW_STATE=
        fi
        if ((!pending)); then
            # A refused render ends the session instead of waiting for input.
            pick_render || { rc=1; break; }
            if [[ -n ${PICK_GOT_SIGNAL:-} ]]; then rc=1; break; fi
            if ((PICK_EDIT_FIRST)); then
                PICK_EDIT_FIRST=0
                pick_change_value
                continue
            fi
        fi
        got=0
        if [[ $PICK_REVIEW_STATE == running ]]; then
            pick_review_wait || got=$?
        else
            pick_read_key "$pending" || got=$?
        fi
        ((got != 1)) || { rc=1; break; }
        if ((got == 2)); then pending=0; continue; fi
        if [[ $PICK_REVIEW_STATE == running ]]; then pending=0; else pending=1; fi
        if ((PICK_SEARCH_EDIT >= 0)); then
            box=$PICK_SEARCH_EDIT
            pick_search_action
            if ((PICK_SEARCH_EDIT < 0)); then pick_search_leave "$box"; fi
            continue
        fi
        pick_key_action "$PICK_PRESSED"
        pick_number_action
        if ((PICK_CONFIRMING)); then
            # The review frame clamps its scroll offset after each key.
            pending=0
            pick_confirm_action
        else
            PICK_SUBMIT_CHOSEN=-1
            if pick_inplace_review && pick_at_submit_entry && pick_review_action; then
                pending=0
            else
                pick_layout_action
                if [[ $PICK_KEY_ACTION == search ]]; then
                    pick_search_open_nearest || :
                    continue
                fi
                pick_page_action
            fi
            if ((PICK_SEARCH_EMPTY >= 0)); then
                case $PICK_KEY_ACTION in
                    toggle|edit|prev_value|next_value) PICK_KEY_ACTION= ;;
                    submit) [[ $PICK_MODE != single ]] || PICK_KEY_ACTION= ;;
                esac
            fi
        fi
        case $PICK_KEY_ACTION in
            up)
                PICK_MSG=
                if ((!PICK_SEARCH_ENABLED)) || ! pick_search_move_up; then pick_move_up; fi
                ;;
            down) PICK_MSG=; pick_move_down ;;
            leave) PICK_MSG=; pick_focus_out ;;
            open) PICK_MSG=; pick_focus_in ;;
            prev_entry) PICK_MSG=; pick_move_entry -1 ;;
            next_entry) PICK_MSG=; pick_move_entry 1 ;;
            prev_turn) PICK_MSG=; pick_turn_entry -1 ;;
            next_turn) PICK_MSG=; pick_turn_entry 1 ;;
            prev_group) PICK_MSG=; pick_jump_group -1 ;;
            next_group) PICK_MSG=; pick_jump_group 1 ;;
            prev_tab) PICK_MSG=; pick_switch_page -1 ;;
            next_tab) PICK_MSG=; pick_switch_page 1 ;;
            toggle) if [[ $PICK_MODE == choices ]]; then pick_change_value; else pick_action toggle; fi ;;
            edit) pick_edit_row ;;
            favorite) if pick_favorite_column; then PICK_MSG=; pick_toggle_favorite; fi ;;
            prev_value) [[ $PICK_MODE != choices ]] || pick_next_value -1 ;;
            next_value) [[ $PICK_MODE != choices ]] || pick_next_value ;;
            confirmed|chosen) rc=0; break ;;
            all) pick_action all ;;
            clear) pick_action clear ;;
            cancel) if [[ ${PICK_BACK:-0} == 1 ]]; then rc=3; else rc=1; fi; break ;;
            back) rc=3; break ;;
            opens) rc=4; break ;;
            submit)
                if [[ -n ${PICK_GOT_SIGNAL:-} ]]; then rc=1; break; fi
                if [[ $PICK_MODE == single ]] && ((${#PICK_FOCUS[@]})) && ! pick_focusable "${PICK_FOCUS[PICK_CURSOR]}"; then
                    : # no focusable row: empty-page behavior, no message
                elif [[ $PICK_MODE == dependencies && ${PICK_ALLOW_EMPTY:-0} == 0 && $(pick_sel_count) == 0 ]]; then pick_message "$PICK_STYLE_ERROR" "Check at least one item to submit."
                elif [[ $PICK_MODE == choices ]] && pick_refuse_choices; then :
                elif pick_inplace_review; then
                    if ! pick_at_submit_entry; then
                        PICK_MSG=
                        pick_open_entry "$PICK_SUBMIT_GROUP"
                        if pick_on_submit_page; then PICK_LAYOUT_FOCUS=0; PICK_CURSOR=0; fi
                        pending=0
                    elif [[ $PICK_REVIEW_STATE == ready ]]; then rc=0; break; fi
                elif [[ $PICK_MODE == choices && -n ${PICK_CONFIRM_PROMPT-} ]]; then pick_confirm_open; pending=0
                else rc=0; break; fi
                ;;
        esac
    done
    pick_review_cancel
    if [[ -n $PICK_GOT_SIGNAL ]] && ((PICK_TRAPS_ARMED)); then pick_on_signal "$PICK_GOT_SIGNAL"; fi
    pick_cleanup_term
    PICK_SAVED_STTY=
    pick_traps_restore
    # Cancellation precedence at the final result boundary: a returning
    # caller trap may have fired as late as the cleanup above, so the
    # pending-signal check decides the outcome after restoration.
    if [[ -n ${PICK_GOT_SIGNAL:-} ]]; then rc=1; fi
    return "$rc"
}

pick_select() {
    local PICK_MODE=single PICK_INITIAL_INDEX=-1 PICK_LAST_VISIBLE=-1 index
    local -a PICK_ITEM_MAP=() PICK_ITEM_KEYS=()
    pick_validate_items || return 2
    if [[ ${PICK_VALUE+x} ]]; then
        pick_find_id_into "$PICK_VALUE" index
        if ((index < 0)); then
            pick_err "unknown initial ID '$PICK_VALUE'"
            return 2
        fi
        if [[ ${PICK_VALID[index]:-1} == 0 ]]; then
            pick_err "initial ID '$PICK_VALUE' is not available"
            return 2
        fi
        PICK_INITIAL_INDEX=$index
    fi
    local rc=0
    pick_interact || rc=$?
    if ((rc == 0 || rc == 3)); then
        index=${PICK_FOCUS[PICK_CURSOR]:-$PICK_LAST_VISIBLE}
        if ((index >= 0)) && pick_focusable "$index"; then PICK_VALUE=${PICK_ID[index]-${PICK_LABEL[index]}}; fi
    fi
    return "$rc"
}

pick_multiselect() {
    local PICK_MODE=multi i
    local -a PICK_ITEM_MAP=() PICK_ITEM_KEYS=()
    pick_validate_items || return 2
    for ((i=0; i<${#PICK_LABEL[@]}; i++)); do
        if [[ ${PICK_VALID[i]:-1} != 0 && ${PICK_STATE[i]:-0} == 1 ]]; then PICK_STATE[i]=1
        else PICK_STATE[i]=0; fi
    done
    pick_interact
}

pick_dependencies() {
    local PICK_MODE=dependencies PICK_ALLOW_EMPTY=1 PICK_ALLOW_BACK=1 PICK_PRESERVE_INITIAL=1 i
    local -a initial=("${PICK_STATE[@]}") PICK_ITEM_MAP=() PICK_ITEM_KEYS=()
    case ${PICK_DEPENDENCY_MODE:-cascade} in
        cascade|lock) ;;
        *) pick_err "unknown dependency mode '${PICK_DEPENDENCY_MODE}'"; return 2 ;;
    esac
    for ((i=0; i<${#PICK_LABEL[@]}; i++)); do
        PICK_DIRECT[i]=0
        PICK_STATE[i]=0
        PICK_AUTO[i]=0
    done
    # Validate the graph without changing the caller's preselected baseline.
    pick_validate_items || return 2
    pick_close_indexed || return 2
    for ((i=0; i<${#PICK_LABEL[@]}; i++)); do
        if [[ ${PICK_VALID[i]:-1} != 0 && ${initial[i]:-0} == 1 ]]; then
            PICK_DIRECT[i]=1; PICK_STATE[i]=1
        fi
    done
    pick_interact
}

pick_choices() {
    local PICK_MODE=choices
    local -a PICK_ITEM_MAP=() PICK_ITEM_KEYS=()
    pick_validate_items || return 2
    pick_prepare_choices || return 2
    pick_interact
}

pick_leave() {
    # $1 = title, $2 = stay label, $3 = leave label. The question has keys of
    # its own, as teakit's does, so a caller that rebinds Enter can still
    # answer it; the caller's rows, layout, values, and keys stay untouched.
    local PICK_PROMPT=${1:-Leave without submitting?} PICK_VALUE=stay PICK_BACK=0 PICK_NUMBERS=1 PICK_LEAVING=1 PICK_SUBMIT_CHOSEN rc=0
    local PICK_TABS=0 PICK_LEFTTABS=0 PICK_LEFTTABS_FRAME=0 PICK_TAB= PICK_SUBMIT_TAB= PICK_CONFIRM_PROMPT= PICK_ROOT_SEARCH=
    local -a PICK_ID=(stay leave) PICK_LABEL=("${2:-Stay}" "${3:-Leave}")
    local -a PICK_NOTE=() PICK_GROUP=() PICK_GROUP_ID=() PICK_GROUP_LABEL=() PICK_GROUP_PARENT=() PICK_GROUP_LAYOUT=() PICK_GROUP_TAIL=()
    local -a PICK_GROUP_SEARCH=() PICK_FILTER_TEXT=() PICK_SUBTABS=() PICK_SEPARATOR_BEFORE=() PICK_SEPARATOR_LABEL=()
    local -a PICK_DEPS=() PICK_VALID=() PICK_DISABLED=() PICK_FOCUSABLE=() PICK_LINK=() PICK_EDIT=()
    local -a PICK_VALUES=() PICK_CURRENT=() PICK_CHOICE=() PICK_OFF=() PICK_WHILE_OFF=() PICK_RESULT=()
    local -a PICK_COLUMNS=() PICK_COLUMN_ALIGN=() PICK_GROUP_COLUMNS=() PICK_HEADS=() PICK_CELLS=() PICK_FORMAT=() PICK_LABEL_STYLE=() PICK_DETAIL=() PICK_VALUE_ERROR=()
    local -a PICK_KEYS_UP=(Up k) PICK_KEYS_DOWN=(Down j) PICK_KEYS_SUBMIT=(Enter) PICK_KEYS_CANCEL=(q Q Esc)
    local -a PICK_KEYS_PREV_GROUP=() PICK_KEYS_NEXT_GROUP=() PICK_KEYS_PREV_TAB=() PICK_KEYS_NEXT_TAB=() PICK_KEYS_LEFT=() PICK_KEYS_RIGHT=()
    local -a PICK_KEYS_PREV_VALUE=() PICK_KEYS_NEXT_VALUE=() PICK_KEYS_TOGGLE=() PICK_KEYS_EDIT=() PICK_KEYS_ALL=() PICK_KEYS_CLEAR=()
    local -a PICK_KEYS_BACK=() PICK_KEYS_LEAVE=() PICK_KEYS_SEARCH=()
    pick_select || rc=$?
    case $rc in
        0) [[ $PICK_VALUE == leave ]] ;;
        1) return 0 ;;
        3) return 1 ;;
        *) return "$rc" ;;
    esac
}

# bash-prompts: scoped search text, input, and the filtered view of the picker.
# Function definitions only; sourced in the caller shell by lib/bash-prompts.sh.

pick_search_prepare() {
    local k g
    if [[ -n ${PICK_ROOT_SEARCH-} ]]; then PICK_SEARCH_BOX[0]=$PICK_ROOT_SEARCH; fi
    for k in "${!PICK_GROUP_SEARCH[@]}"; do
        g=$((k + 1))
        [[ -n ${PICK_GROUP_SEARCH[k]} && -n ${PICK_ENTRY_OF[g]+set} ]] || continue
        ((g != PICK_SUBMIT_GROUP)) || continue
        PICK_SEARCH_BOX[g]=${PICK_GROUP_SEARCH[k]}
    done
    ((${#PICK_SEARCH_BOX[@]})) || return 0
    PICK_SEARCH_ENABLED=1
    pick_bind_keys search "${PICK_KEYS_SEARCH[@]}" || return 1
    PICK_SEARCH_KEYS=${PICK_KEY_HELP[${#PICK_KEY_HELP[@]} - 1]}
    unset 'PICK_KEY_HELP[${#PICK_KEY_HELP[@]} - 1]'
}

pick_search_index() {
    # Index the subtree on first use; an owner's own label is not in its text.
    local box=$1 node g i labels=$3 IFS=' ' n=${#PICK_LABEL[@]}
    for node in ${PICK_GCHILDREN[$2]-}; do
        case $node in
            g*)
                g=${node#g}
                pick_search_index "$box" "$g" "$labels ${PICK_GLABEL[g]}"
                ;;
            i*)
                i=${node#i}
                PICK_SEARCH_ROWS[box]+=" $i"
                PICK_SEARCH_TEXT[box * n + i]="${PICK_LABEL[i]} ${PICK_NOTE[i]-} ${PICK_FILTER_TEXT[i]-}$labels"
                ;;
        esac
    done
}

pick_search_match() {
    # Only the edited box needs to match again. Track how many boxes hide a
    # row and update its group's blocked count when visibility flips.
    local LC_ALL=C IFS=$' \t\n\r\v\f' box=$1 i term n=${#PICK_LABEL[@]} restore=0 g key fail hidden
    local -a terms=()
    PICK_SEARCH_CHANGED=0
    read -r -a terms <<< "${PICK_SEARCH_QUERY[box]}"
    if ! shopt -q nocasematch; then shopt -s nocasematch; restore=1; fi
    for i in ${PICK_SEARCH_ROWS[box]}; do
        key=$((box * n + i)); fail=0
        for term in "${terms[@]}"; do
            if [[ ${PICK_SEARCH_TEXT[key]} != *"$term"* ]]; then fail=1; break; fi
        done
        ((fail != ${PICK_SEARCH_FAILED[key]:-0})) || continue
        PICK_SEARCH_CHANGED=1
        hidden=${PICK_SEARCH_HIDDEN[i]:-0}
        g=${PICK_IGROUP[i]}
        if ((fail)); then
            PICK_SEARCH_FAILED[key]=1
            PICK_SEARCH_HIDDEN[i]=$((hidden + 1))
            ((hidden == 0)) || continue
            PICK_SEARCH_BLOCKED[g]=$((${PICK_SEARCH_BLOCKED[g]:-0} + 1))
        else
            unset 'PICK_SEARCH_FAILED[key]'
            if ((hidden > 1)); then PICK_SEARCH_HIDDEN[i]=$((hidden - 1)); continue; fi
            unset 'PICK_SEARCH_HIDDEN[i]'
            PICK_SEARCH_BLOCKED[g]=$((PICK_SEARCH_BLOCKED[g] - 1))
        fi
    done
    if ((restore)); then shopt -u nocasematch; fi
}

pick_search_order() {
    local g=$1 node IFS=' '
    for node in ${PICK_GCHILDREN[g]-}; do
        if [[ $node == g* ]]; then pick_search_order "${node#g}"; fi
    done
    PICK_SEARCH_ORDER+=" $g"
}

pick_search_recoverable() {
    # Keep an empty box reachable if clearing its own query could help.
    local box=$1 p=$1 row above ok n=${#PICK_LABEL[@]} IFS=' '
    local -a enclosing=()
    while [[ -n ${PICK_ENTRY_OF[p]+set} ]]; do
        p=${PICK_ENTRY_OF[p]}
        if [[ -n ${PICK_SEARCH_QUERY[p]-} ]]; then enclosing+=("$p"); fi
    done
    ((${#enclosing[@]})) || return 0
    for row in ${PICK_SEARCH_ROWS[box]}; do
        ok=1
        for above in "${enclosing[@]}"; do
            if [[ -n ${PICK_SEARCH_FAILED[above * n + row]-} ]]; then ok=0; break; fi
        done
        ((ok)) && return 0
    done
    return 1
}

pick_search_counts() {
    local g p blocked IFS=' '
    local -a hidden=()
    PICK_SEARCH_COUNT=(); PICK_SEARCH_REACH=()
    ((${#PICK_SEARCH_HIDDEN[@]})) || return 0
    [[ -n $PICK_SEARCH_ORDER ]] || pick_search_order 0
    for g in $PICK_SEARCH_ORDER; do
        blocked=$((${PICK_SEARCH_BLOCKED[g]:-0} + ${hidden[g]:-0}))
        PICK_SEARCH_COUNT[g]=$((${PICK_GTOTS[g]:-0} - blocked))
        if ((!g && PICK_SUBMIT_GROUP >= 0)); then PICK_SEARCH_COUNT[0]=$((PICK_SEARCH_COUNT[0] - 2)); fi
        if ((PICK_SEARCH_COUNT[g])) || { [[ -n ${PICK_SEARCH_QUERY[g]-} ]] && pick_search_recoverable "$g"; }; then
            PICK_SEARCH_REACH[g]=1
        fi
        ((g)) || break
        p=${PICK_GPARENT[g]}
        if ((blocked)); then hidden[p]=$((${hidden[p]:-0} + blocked)); fi
        if ((${PICK_SEARCH_REACH[g]:-0})); then PICK_SEARCH_REACH[p]=1; fi
    done
}

pick_view_entries() {
    # Return the visible entries and active position without renumbering the
    # layout's remembered entry positions.
    local group=$1 entry selected IFS=' '
    entries=(${PICK_ENTRIES[group]-})
    at=${PICK_ENTRY_AT[group]:-0}
    [[ -n ${PICK_SEARCH_COUNT[0]+set} ]] || return 0
    selected=${entries[at]-}
    at=0
    local -a visible=()
    for entry in "${entries[@]}"; do
        ((entry == PICK_SUBMIT_GROUP || ${PICK_SEARCH_REACH[entry]:-0})) || continue
        if [[ $entry == "$selected" ]]; then at=${#visible[@]}; fi
        visible+=("$entry")
    done
    entries=("${visible[@]}")
}

pick_search_destination() {
    # Find a reachable page without changing the container's remembered choice.
    # $2=1 uses first entries rather than remembered ones.
    local g=$1 at filtered=0 entry next
    local -a entries=()
    PICK_SEARCH_DEST=-1
    if [[ -n ${PICK_SEARCH_COUNT[0]+set} ]]; then filtered=1; fi
    while [[ -n ${PICK_ENTRIES[g]-} ]]; do
        pick_view_entries "$g"
        next=-1
        for entry in "${entries[@]}"; do
            ((entry != PICK_SUBMIT_GROUP)) || continue
            ((next >= 0)) || next=$entry
            if ((${PICK_SEARCH_COUNT[entry]:-0})); then next=$entry; break; fi
        done
        ((next >= 0)) || break
        entry=${entries[at]:--1}
        if [[ ${2:-0} != 1 ]] && ((entry >= 0 && entry != PICK_SUBMIT_GROUP && PICK_ENTRY_POS[entry] == PICK_ENTRY_AT[g])); then
            next=$entry
        fi
        g=$next
    done
    if ((filtered && g != PICK_SUBMIT_GROUP && !${PICK_SEARCH_REACH[g]:-0})); then return 1; fi
    PICK_SEARCH_DEST=$g
}

pick_search_nav_destination() {
    local unit=$1 g=${PICK_NAV_GROUPS[$1]} first
    if pick_search_destination "$g"; then return 0; fi
    while [[ -n ${PICK_ENTRY_OF[g]+set} ]]; do
        g=${PICK_ENTRY_OF[g]}
        [[ -n ${PICK_SEARCH_QUERY[g]-} ]] || continue
        first=${PICK_FIRST_PAGE[g]}
        if ((unit == PICK_NAV_UNIT[first] && ${PICK_SEARCH_REACH[g]:-0} && !${PICK_SEARCH_COUNT[g]:-0})); then
            PICK_SEARCH_DEST=$g
            return 0
        fi
    done
    return 1
}

pick_search_refresh() {
    local box=$PICK_SEARCH_DIRTY page=$PICK_ROOT old=$PICK_ROOT row=${PICK_FOCUS[PICK_CURSOR]:--1} offset=$PICK_OFFSET
    local same=0 i
    PICK_SEARCH_DIRTY=-1
    if [[ $PICK_MODE == single ]] && ((row >= 0)); then PICK_LAST_VISIBLE=$row; fi
    pick_search_match "$box"
    if ((PICK_SEARCH_CHANGED)); then pick_search_counts
    elif [[ -n ${PICK_SEARCH_QUERY[box]} ]]; then
        if ((PICK_SEARCH_EDIT == box && PICK_SEARCH_PAINT_BOX == box)); then PICK_SEARCH_REPAINT=1; fi
        return 0
    fi
    if [[ -z ${PICK_SEARCH_QUERY[box]} ]]; then
        page=${PICK_SEARCH_HOME[box]}
        row=${PICK_SEARCH_HOME_ITEM[box]}
        offset=${PICK_SEARCH_HOME_OFFSET[box]}
    fi
    if ((page != PICK_SUBMIT_GROUP)) && { [[ -n ${PICK_ENTRIES[page]-} ]] ||
        { [[ -n ${PICK_SEARCH_COUNT[0]+set} ]] && ((!${PICK_SEARCH_COUNT[page]:-0})); }; }; then
        if pick_search_destination "$box" 1; then page=$PICK_SEARCH_DEST
        else page=$box; fi
    fi
    if ((page != old)); then pick_show_page "$page"
    else
        if ((page == PICK_SUBMIT_GROUP || ${PICK_SEARCH_COUNT[page]:--1} == ${#PICK_FOCUS[@]})); then
            same=1
            for i in "${PICK_FOCUS[@]}"; do
                [[ -z ${PICK_SEARCH_HIDDEN[i]-} ]] || { same=0; break; }
            done
        fi
        ((same)) || pick_build_rows keep-width
    fi
    if ((page == old)) || [[ -z ${PICK_SEARCH_QUERY[box]} ]]; then
        pick_search_cursor "$row"
        PICK_OFFSET=$offset
    elif [[ -n ${PICK_SEARCH_QUERY[box]} ]]; then
        PICK_CURSOR=0; PICK_OFFSET=0
        pick_normalize_cursor
    fi
    PICK_LAYOUT_FOCUS=0
}

pick_search_cursor() {
    # Locate a focusable row in the filtered view by identity, or use the
    # first focusable one.
    local k
    PICK_CURSOR=0
    for ((k=0; k<${#PICK_FOCUS[@]}; k++)); do
        [[ ${PICK_FOCUS[k]} != "$1" ]] || { PICK_CURSOR=$k; break; }
    done
    pick_normalize_cursor
}

pick_search_nearest() {
    local g=$PICK_ROOT from
    PICK_SEARCH_NEAREST=-1
    if pick_on_submit_page || pick_at_side_submit; then return 0; fi
    if ((PICK_LAYOUT_FOCUS)); then g=${PICK_PATH[PICK_LAYOUT_FOCUS - 1]}; fi
    while ((g >= 0)); do
        if [[ -n ${PICK_SEARCH_BOX[g]-} ]]; then PICK_SEARCH_NEAREST=$g; break; fi
        from=$g
        g=${PICK_ENTRY_OF[from]:--1}
    done
}

pick_search_open() {
    local box=$1
    local IFS=' '
    local -a rows=()
    PICK_SEARCH_EDIT=$box
    PICK_SEARCH_RETURN_GROUP=${2:--1}
    PICK_MSG=
    if [[ -z ${PICK_SEARCH_ROWS[box]+set} ]]; then
        PICK_SEARCH_ROWS[box]=
        if [[ $PICK_MODE == single && -z $PICK_SEARCH_ORDER ]]; then
            pick_group_totals
            pick_search_order 0
        fi
        pick_search_index "$box" "$box" ''
        rows=(${PICK_SEARCH_ROWS[box]})
        PICK_SEARCH_TOTAL[box]=${#rows[@]}
    fi
    if [[ -z ${PICK_SEARCH_QUERY[box]-} ]]; then
        PICK_SEARCH_HOME[box]=$PICK_ROOT
        PICK_SEARCH_HOME_ITEM[box]=${PICK_FOCUS[PICK_CURSOR]:--1}
        PICK_SEARCH_HOME_OFFSET[box]=$PICK_OFFSET
    fi
}

pick_search_open_nearest() {
    pick_search_nearest
    ((PICK_SEARCH_NEAREST >= 0)) || return 1
    pick_search_open "$PICK_SEARCH_NEAREST" "${1:--1}"
}

pick_search_climb_up() {
    # $1 = container to climb from, $2 = whose own bar may stop it (default $1).
    # Up stops at the first tab bar above the rows, so the bar takes focus
    # before the box that sits above it.
    local g=$1 from=${2:-$1}
    if pick_on_submit_page || pick_at_side_submit; then return 1; fi
    while ((g >= 0)); do
        if ((g != from)) && [[ ${PICK_LAYOUT_KIND[g]-} == tabs ]]; then
            pick_search_focus_container "$g"
            return
        fi
        if [[ -n ${PICK_SEARCH_BOX[g]-} ]]; then pick_search_open "$g" "$from"; return; fi
        g=${PICK_ENTRY_OF[g]:--1}
    done
    return 1
}

pick_search_open_group() {
    [[ -n ${PICK_SEARCH_BOX[$1]-} ]] || return 1
    if pick_on_submit_page || pick_at_side_submit; then return 1; fi
    pick_search_open "$1" "$1"
}

pick_search_move_up() {
    # Side columns handle Up at their first visible entry in pick_move_entry.
    # Up from the first focusable row opens the nearest box, even when
    # passive rows sit before it.
    local k
    if ((PICK_LAYOUT_FOCUS)); then pick_search_climb_up "${PICK_PATH[PICK_LAYOUT_FOCUS - 1]}"
    else
        for ((k=0; k<PICK_CURSOR; k++)); do
            pick_focusable "${PICK_FOCUS[k]}" && return 1
        done
        pick_search_climb_up "$PICK_ROOT" -1 || pick_search_open_nearest
    fi
}

pick_search_focus_container() {
    local k
    for ((k=0; k<${#PICK_PATH[@]}; k++)); do
        if ((PICK_PATH[k] == $1)); then PICK_LAYOUT_FOCUS=$((k + 1)); return 0; fi
    done
    return 1
}

pick_search_leave() {
    local box=$1
    if ((PICK_SEARCH_DIRTY >= 0)); then pick_search_refresh; fi
    PICK_LAYOUT_FOCUS=0
    case $PICK_PRESSED in
        Down)
            # Filtering may have pruned the origin. Fall back to the box's
            # own container, or its rows if it has no visible entries.
            if ((PICK_SEARCH_RETURN_GROUP >= 0 && PICK_ROOT != box)); then
                if pick_search_focus_container "$PICK_SEARCH_RETURN_GROUP" || pick_search_focus_container "$box"; then return 0; fi
            fi
            PICK_CURSOR=0; PICK_OFFSET=0
            pick_normalize_cursor
            ;;
        Up)
            if ((PICK_SEARCH_RETURN_GROUP >= 0)) && pick_search_focus_container "${PICK_ENTRY_OF[box]:--1}"; then return 0; fi
            PICK_CURSOR=0; pick_move_up
            ;;
    esac
}

pick_search_tail() {
    # Show the end of an overlong query, starting on a UTF-8 boundary.
    local LC_ALL=C text=$1 max=$2 end start w=0
    end=${#text}
    PICK_SEARCH_TAIL=
    while ((end && w < max)); do
        start=$((end - 1))
        while [[ ${text:start:1} == [$'\x80'-$'\xbf'] ]]; do start=$((start - 1)); done
        pick_clip "${text:start:end-start}" "$((max - w))"
        [[ -n $PICK_CLIPPED ]] || break
        PICK_SEARCH_TAIL=$PICK_CLIPPED$PICK_SEARCH_TAIL
        w=$((w + PICK_WIDTH))
        end=$start
    done
    PICK_WIDTH=$w
}

pick_search_line() {
    # Paint the field and count into PICK_TEXT, without the enclosing frames.
    local box=$1 width=$2 query=${PICK_SEARCH_QUERY[$1]-} edit=$((PICK_SEARCH_EDIT == $1))
    local border=0 cols=$2 prefix='Search: ' cursor= cursor_cells=0 count= count_cells=0
    local role=MUTED v=$PICK_BOX_V
    local value left right padding remaining
    if [[ $PICK_ELLIPSIS == … ]]; then prefix='⌕  '; fi
    if (($3 == 3 && width >= 6)); then border=1; cols=$((width - 4)); fi
    if ((edit)); then
        role=TITLE
        cursor=_
        if [[ $PICK_ELLIPSIS == … ]]; then cursor=█; fi
        cursor_cells=1
        v=$PICK_HEAVY_V
    fi
    if ((edit)) || [[ -n $query ]]; then
        count=${PICK_SEARCH_COUNT[box]:-${PICK_SEARCH_TOTAL[box]:-0}}
        case $count in 0) count='No matches' ;; 1) count='1 match' ;; *) count="$count matches" ;; esac
        if ((cols > ${#count} + cursor_cells + 5)); then count_cells=$((${#count} + 2)); else count=; fi
    fi
    pick_clip "$prefix" "$((cols - count_cells - cursor_cells))"
    left=$PICK_CLIPPED
    remaining=$((cols - count_cells - cursor_cells - PICK_WIDTH))
    value=$query
    if ((!edit)) && [[ -z $query ]]; then
        value=${PICK_SEARCH_BOX[box]}
        [[ $PICK_SEARCH_KEYS == off ]] || value+="   ( $PICK_SEARCH_KEYS )"
    fi
    pick_clip "$value" "$remaining"
    if ((edit)) && [[ $PICK_CLIPPED != "$value" ]]; then
        pick_search_tail "$value" "$remaining"
        left+=$PICK_SEARCH_TAIL
    else left+=$PICK_CLIPPED; fi
    left+=$cursor
    padding=$((remaining - PICK_WIDTH + count_cells - ${#count}))
    printf -v right '%*s%s' "$((padding > 0 ? padding : 0))" '' "$count"
    if ((border)); then pick_paint_role "$role" "$v $left$right $v"
    else pick_paint_role "$role" "$left$right"; fi
}

pick_search_frame() {
    # A container's box is a prefix of its own block, within its parent's walls.
    local box=$1 width=$2 role=MUTED tl=$PICK_BOX_TL tr=$PICK_BOX_TR bl=$PICK_BOX_BL br=$PICK_BOX_BR
    if ((search_rows == 3 && width >= 6)); then
        local PICK_BOX_H=$PICK_BOX_H
        if ((PICK_SEARCH_EDIT == box)); then
            role=TITLE; PICK_BOX_H=$PICK_HEAVY_H
            tl=$PICK_HEAVY_TL; tr=$PICK_HEAVY_TR; bl=$PICK_HEAVY_BL; br=$PICK_HEAVY_BR
        fi
        pick_box_rule "$((width - 2))"
        pick_paint_role "$role" "$tl$PICK_RULE$tr"; pick_frame_painted "$PICK_TEXT"
        pick_search_frame_line "$box" "$width"
        pick_paint_role "$role" "$bl$PICK_RULE$br"; pick_frame_painted "$PICK_TEXT"
    elif ((search_rows == 3)); then
        pick_frame_row ''
        pick_search_frame_line "$box" "$width"
        pick_frame_row ''
    else pick_search_frame_line "$box" "$width"; fi
}

pick_search_frame_line() {
    pick_search_line "$1" "$2" "$search_rows"
    if ((PICK_SEARCH_EDIT == $1)); then
        PICK_SEARCH_PAINT_BOX=$1
        PICK_SEARCH_PAINT_COLS=$2
        PICK_SEARCH_PAINT_ROWS=$search_rows
        PICK_SEARCH_PAINT_LINE=$frame_at
        PICK_SEARCH_PAINT_TEXT=$PICK_TEXT
    fi
    pick_frame_painted "$PICK_TEXT"
}

pick_search_repaint() {
    # Only the field changed. Start and finish on the frame's last line,
    # as with a full paint, so erase, resize, and signal handling still agree.
    local d=$PICK_SEARCH_PAINT_LINE
    pick_search_line "$PICK_SEARCH_PAINT_BOX" "$PICK_SEARCH_PAINT_COLS" "$PICK_SEARCH_PAINT_ROWS"
    PICK_FRAME_LEFT[d]=${PICK_FRAME_LEFT[d]%"$PICK_SEARCH_PAINT_TEXT"}$PICK_TEXT
    PICK_SEARCH_PAINT_TEXT=$PICK_TEXT
    pick_repaint_line "$d" "${PICK_FRAME_LEFT[d]}${PICK_FRAME_RIGHT[d]-}"
}

pick_search_read_utf8() {
    # Complete a character before dispatching it, even across queue drains.
    # A non-continuation belongs to the next key (it may be Enter or Esc).
    local LC_ALL=C lead=$PICK_PRESSED part k n low=$'\x80' high=$'\xbf'
    case $lead in
        [$'\xc2'-$'\xdf']) n=1 ;;
        [$'\xe0'-$'\xef']) n=2 ;;
        [$'\xf0'-$'\xf4']) n=3 ;;
        *) PICK_PRESSED=; return 0 ;;
    esac
    case $lead in
        $'\xe0') low=$'\xa0' ;; $'\xed') high=$'\x9f' ;;
        $'\xf0') low=$'\x90' ;; $'\xf4') high=$'\x8f' ;;
    esac
    PICK_PRESSED=
    for ((k=0; k<n; k++)); do
        IFS= read -rsn1 -t 1 part || return 0
        [[ -z $PICK_GOT_SIGNAL ]] || return 0
        if [[ $part < $'\x80' || $part > $'\xbf' ]]; then
            PICK_SEARCH_BYTE=$part; PICK_SEARCH_PENDING=1; return 0
        fi
        [[ $part < $low || $part > $high ]] && return 0
        lead+=$part
        low=$'\x80'; high=$'\xbf'
    done
    PICK_PRESSED=$lead
}

pick_search_action() {
    local LC_ALL=C box=$PICK_SEARCH_EDIT query=${PICK_SEARCH_QUERY[PICK_SEARCH_EDIT]-} before
    before=$query
    case $PICK_PRESSED in
        Enter|Up|Down) PICK_SEARCH_EDIT=-1 ;;
        Esc) query=; PICK_SEARCH_EDIT=-1 ;;
        Backspace)
            while [[ $query == *[$'\x80'-$'\xbf'] ]]; do query=${query%?}; done
            query=${query%?}
            ;;
        Space) query+=' ' ;;
        [[:graph:]]|[$'\xc2'-$'\xf4']*) query+=$PICK_PRESSED ;;
    esac
    if [[ $query != "$before" ]]; then
        PICK_SEARCH_QUERY[box]=$query
        PICK_SEARCH_DIRTY=$box
    fi
    return 0
}

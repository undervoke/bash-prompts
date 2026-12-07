# bash-prompts: layout containers and their active path through the group tree.
# Function definitions only; sourced in the caller shell by lib/bash-prompts.sh.

pick_left_root() {
    # Whether left tabs stand in place of the tabs: PICK_LEFTTABS is 1.
    [[ ${PICK_LEFTTABS[*]-} == 1 ]]
}

pick_layout_kinds() {
    # Map the root and explicit definitions to kinds. The legacy lists
    # fill only their original slots when no layout was given there.
    local id g parent kind
    PICK_LAYOUT_KIND=()
    if pick_left_root; then PICK_LAYOUT_KIND[0]=side
    elif [[ ${PICK_TABS:-0} == 1 ]]; then PICK_LAYOUT_KIND[0]=tabs; fi
    for ((g=1; g<=${#PICK_GROUP_ID[@]}; g++)); do
        kind=${PICK_GROUP_LAYOUT[g - 1]-}
        case $kind in
            '') ;;
            inline) PICK_LAYOUT_KIND[g]= ;;
            tabs|side) PICK_LAYOUT_KIND[g]=$kind ;;
            *) pick_err "group '${PICK_GID[g]}' has unknown layout '$kind'; use tabs, side, or inline"; return 1 ;;
        esac
    done
    if [[ ${PICK_LAYOUT_KIND[0]-} == tabs ]]; then
        for id in "${PICK_SUBTABS[@]}"; do
            pick_group_index "$id" 1
            g=$PICK_GROUP_INDEX
            ((g > 0)) && [[ -z ${PICK_LAYOUT_KIND[g]+set} ]] || continue
            if ((PICK_GPARENT[g] == 0)); then PICK_LAYOUT_KIND[g]=tabs; fi
        done
        for id in "${PICK_LEFTTABS[@]}"; do
            pick_group_index "$id" 1
            g=$PICK_GROUP_INDEX
            ((g > 0)) && [[ -z ${PICK_LAYOUT_KIND[g]+set} ]] || continue
            parent=${PICK_GPARENT[g]}
            if ((parent == 0)) || { ((PICK_GPARENT[parent] == 0)) && [[ ${PICK_LAYOUT_KIND[parent]-} == tabs ]]; }; then
                PICK_LAYOUT_KIND[g]=side
            fi
        done
    fi
    for ((g=1; g<=${#PICK_GROUP_ID[@]}; g++)); do
        case ${PICK_GROUP_LAYOUT[g - 1]-} in tabs|side) pick_layout_location "$g" || return 1 ;; esac
    done
}

pick_layout_location() {
    # $1 = group with an explicit layout. Walk entry links, skipping side
    # sections, even if no included rows link this group for display yet.
    local g=$1 parent above place what
    while ((g)); do
        parent=${PICK_GPARENT[g]}
        case ${PICK_LAYOUT_KIND[parent]-} in
            tabs) g=$parent; continue ;;
            side)
                pick_err "group '${PICK_GID[g]}' heads a side section; set the layout on a left tab in that section"
                return 1
                ;;
        esac
        place='the root rows'
        if ((parent)); then
            above=${PICK_GPARENT[parent]}
            if [[ ${PICK_LAYOUT_KIND[above]-} == side ]]; then g=$above; continue; fi
            place="the rows of '${PICK_GID[parent]}'"
        fi
        what=tabs
        [[ ${PICK_LAYOUT_KIND[g]} != side ]] || what='a left column'
        pick_err "group '${PICK_GID[g]}' needs to be a tab or left tab to hold $what: it is in $place"
        return 1
    done
}

pick_layout_children() {
    # $1 = group, $2 = kind of entry; fills children in display order for
    # pick_layout_walk. Items directly in the group have no page to show on.
    local node g i IFS=' '
    local -a tail=()
    children=()
    for node in ${PICK_GCHILDREN[$1]-}; do
        case $node in
            g*)
                g=${node#g}
                if pick_group_is_tail "${PICK_GID[g]}"; then tail[${#tail[@]}]=$g
                else children[${#children[@]}]=$g; fi
                ;;
            i*)
                i=${node#i}
                pick_err "item '${PICK_ID[i]-${PICK_LABEL[i]}}' needs a group to appear in a $2"
                return 1
                ;;
        esac
    done
    children+=("${tail[@]}")
}

pick_layout_submit() {
    # Reserves the last entry of the root container for submission. In
    # tabs its action rows take the indices after the real items.
    local g i n=${#PICK_LABEL[@]} count=${#PICK_SUBMIT_ACTIONS[@]}
    ((count)) || count=2
    [[ $PICK_MODE == choices && -n ${PICK_SUBMIT_TAB-} ]] || return 0
    pick_group_index "$PICK_SUBMIT_TAB" 1
    g=$PICK_GROUP_INDEX
    if ((g < 0)) || ((PICK_GPARENT[g] != 0)) || [[ ${PICK_GLINKED[g]:-0} == 1 ]]; then
        pick_err "PICK_SUBMIT_TAB must name a root group without items: '$PICK_SUBMIT_TAB'"
        return 1
    fi
    PICK_SUBMIT_GROUP=$g
    PICK_LAYOUT_KIND[g]=
    PICK_GCHILDREN[g]=
    for ((i=n; i<n+count; i++)); do
        PICK_IGROUP[i]=$g
        [[ ${PICK_LAYOUT_KIND[0]} != tabs ]] || PICK_ITEM_PAGE[i]=$g
    done
}

pick_layout_page_items() {
    # $1 = subtree, $2 = its page; maps each included item to that page.
    local node IFS=' '
    for node in ${PICK_GCHILDREN[$1]-}; do
        case $node in
            g*) pick_layout_page_items "${node#g}" "$2" ;;
            i*) PICK_ITEM_PAGE[${node#i}]=$2 ;;
        esac
    done
}

pick_layout_walk() {
    # $1 = group, $2 = number of enclosing containers, $3 = collapsed
    # side unit (-1 if none), $4 = labels of the enclosing entries.
    local g=$1 depth=$2 unit=$3 names=$4 kind=${PICK_LAYOUT_KIND[$1]-} what=tab e h k IFS=' '
    local -a children=() entries=() sections=()
    if [[ -z $kind ]]; then
        PICK_FIRST_PAGE[g]=$g
        PICK_PAGE_NAME[g]=$names
        pick_layout_page_items "$g" "$g"
        ((depth)) || return 0
        if ((unit < 0)); then unit=${#PICK_NAV_GROUPS[@]}; PICK_NAV_GROUPS+=("$g"); fi
        PICK_NAV_UNIT[g]=$unit
        return 0
    fi
    if ((depth >= 4)); then
        pick_err "group '${PICK_GID[g]}' exceeds maximum layout depth (4 containers)"
        return 1
    fi
    if ((g)); then
        if [[ $kind == side ]]; then what='left tab'; else what=sub-tab; fi
    fi
    pick_layout_children "$g" "$what" || return 1
    ((${#children[@]})) || return 0
    if [[ $kind == tabs ]]; then entries=("${children[@]}")
    else
        sections=("${children[@]}")
        for h in "${sections[@]}"; do
            pick_layout_children "$h" 'left tab' || return 1
            entries+=("${children[@]}")
        done
        if ((g)) && [[ -n ${PICK_GROUP_FAVORITES[g - 1]-} ]]; then
            PICK_FAV_LABEL[g]=${PICK_GROUP_FAVORITES[g - 1]}
            PICK_FAV_BASE[g]="${entries[*]}"
            pick_favorite_order "$g"
        fi
        if ((depth && unit < 0)); then unit=${#PICK_NAV_GROUPS[@]}; PICK_NAV_GROUPS+=("$g"); fi
    fi
    if ((!g)); then
        pick_layout_submit || return 1
        ((PICK_SUBMIT_GROUP < 0)) || entries+=("$PICK_SUBMIT_GROUP")
    fi
    PICK_ENTRIES[g]="${entries[*]}"
    PICK_ENTRY_AT[g]=0
    for ((k=0; k<${#entries[@]}; k++)); do
        e=${entries[k]}
        PICK_ENTRY_OF[e]=$g
        PICK_ENTRY_POS[e]=$k
        # The side submit item has no page; the tabs submit entry does.
        if [[ $kind == side ]] && ((e == PICK_SUBMIT_GROUP)); then continue; fi
        if ((depth)); then pick_layout_walk "$e" "$((depth + 1))" "$unit" "$names: ${PICK_GLABEL[e]}" || return 1
        else pick_layout_walk "$e" 1 "$unit" "${PICK_GLABEL[e]}" || return 1; fi
        PICK_FIRST_PAGE[g]=${PICK_FIRST_PAGE[g]-${PICK_FIRST_PAGE[e]}}
        if [[ $kind == side ]]; then
            h=${PICK_GPARENT[e]}
            PICK_FIRST_PAGE[h]=${PICK_FIRST_PAGE[h]-${PICK_FIRST_PAGE[e]}}
        fi
    done
}

pick_favorite_order() {
    # $1 = side container with favorites. Sets the caller's entries to its
    # favorites, then the others, each in the column's own order.
    local id e IFS=' '
    local -a rest=()
    entries=()
    for e in ${PICK_FAV_BASE[$1]}; do
        unset 'PICK_FAV_ON[e]'
        for id in "${PICK_FAVORITES[@]}"; do
            [[ ${PICK_GID[e]} == "$id" ]] || continue
            PICK_FAV_ON[e]=1
            break
        done
        if [[ -n ${PICK_FAV_ON[e]-} ]]; then entries+=("$e"); else rest+=("$e"); fi
    done
    entries+=("${rest[@]}")
}

pick_favorite_column() {
    # Whether the focus is on a left tab of a column with favorites; sets
    # PICK_FAV_AT to that entry.
    local g at
    local -a entries=()
    ((PICK_LAYOUT_FOCUS && !PICK_CONFIRMING && !PICK_REVIEW_FOCUS)) || return 1
    g=${PICK_PATH[PICK_LAYOUT_FOCUS - 1]}
    [[ -n ${PICK_FAV_LABEL[g]-} ]] || return 1
    pick_view_entries "$g"
    ((${#entries[@]})) || return 1
    PICK_FAV_AT=${entries[at]}
}

pick_toggle_favorite() {
    # Adds the focused left tab to PICK_FAVORITES, or takes it out. The
    # focus stays where it was, on the entry shown after it; on the one
    # before when none follows, or when a favorite is followed by none.
    local g e k at next id=${PICK_GID[PICK_FAV_AT]} IFS=' '
    local -a entries=() kept=()
    g=${PICK_ENTRY_OF[PICK_FAV_AT]}
    pick_view_entries "$g"
    next=${entries[at + 1]-}
    if ((at)) && [[ -z $next || -n ${PICK_FAV_ON[PICK_FAV_AT]-} && -z ${PICK_FAV_ON[next]-} ]]; then
        next=${entries[at - 1]}
    fi
    if [[ -n ${PICK_FAV_ON[PICK_FAV_AT]-} ]]; then
        for e in "${PICK_FAVORITES[@]}"; do [[ $e == "$id" ]] || kept+=("$e"); done
        PICK_FAVORITES=("${kept[@]}")
    else PICK_FAVORITES+=("$id"); fi
    pick_favorite_order "$g"
    PICK_ENTRIES[g]="${entries[*]}"
    for ((k=0; k<${#entries[@]}; k++)); do PICK_ENTRY_POS[${entries[k]}]=$k; done
    PICK_ENTRY_AT[g]=${PICK_ENTRY_POS[PICK_FAV_AT]}
    unset 'PICK_SIDE_ENTRIES[g]'
    [[ -z $next ]] || pick_open_entry "$next"
}

pick_layout_path() {
    # $1 = page group; remembers the entries on its path and publishes
    # the active path (outermost first) and page ID.
    local e=$1 g k
    local -a reverse=()
    PICK_PATH=()
    PICK_ROOT=$e
    while [[ -n ${PICK_ENTRY_OF[e]+set} ]]; do
        g=${PICK_ENTRY_OF[e]}
        PICK_ENTRY_AT[g]=${PICK_ENTRY_POS[e]}
        reverse+=("$g")
        e=$g
    done
    for ((k=${#reverse[@]} - 1; k>=0; k--)); do PICK_PATH+=("${reverse[k]}"); done
    if ((${#PICK_PATH[@]})) && [[ -z ${PICK_ENTRIES[PICK_ROOT]-} ]]; then PICK_TAB=${PICK_GID[PICK_ROOT]}; fi
}

pick_build_layout() {
    # Builds reachable containers, page lookups, and the initial active path.
    local g page
    PICK_ENTRIES=(); PICK_ENTRY_AT=(); PICK_ENTRY_OF=(); PICK_ENTRY_POS=()
    PICK_FIRST_PAGE=(); PICK_PAGE_NAME=(); PICK_ITEM_PAGE=()
    PICK_NAV_GROUPS=(); PICK_NAV_UNIT=()
    PICK_FAV_LABEL=(); PICK_FAV_BASE=(); PICK_FAV_ON=()
    PICK_PAGE_CURSOR=(); PICK_PAGE_OFFSET=()
    PICK_LAYOUT_FOCUS=0
    PICK_SUBMIT_GROUP=-1
    pick_layout_kinds || return 1
    pick_layout_walk 0 0 -1 '' || return 1
    for ((g=1; g<=${#PICK_GROUP_ID[@]}; g++)); do
        pick_opens "$g" || continue
        if [[ -z ${PICK_ENTRY_OF[g]+set} || -n ${PICK_LAYOUT_KIND[g]-} ]]; then
            pick_err "group '${PICK_GID[g]}' opens a screen, so it needs to be a tab or left tab"
            return 1
        fi
    done
    page=${PICK_FIRST_PAGE[0]:-0}
    if [[ -n ${PICK_ENTRIES[0]-} ]]; then
        # Skip the synthetic root, so an empty ID can still name a flat tab.
        pick_group_index "${PICK_TAB-}" 1
        g=$PICK_GROUP_INDEX
        if ((g > 0)); then page=${PICK_FIRST_PAGE[g]:-$page}; fi
    fi
    if [[ $PICK_MODE == single ]] && ((PICK_INITIAL_INDEX >= 0)) && ! pick_opens "$page"; then page=${PICK_ITEM_PAGE[PICK_INITIAL_INDEX]:-$page}; fi
    pick_layout_path "$page"
    # Back from the screen an entry opened, the focus is on that entry.
    if pick_opens "$page"; then PICK_LAYOUT_FOCUS=${#PICK_PATH[@]}; fi
}

pick_on_submit_page() {
    # Whether the current page holds the Submit and Cancel rows.
    ((PICK_ROOT == PICK_SUBMIT_GROUP))
}

pick_at_side_submit() {
    # The last entry of a root side container shows no page of its own.
    [[ ${PICK_LAYOUT_KIND[0]-} == side ]] && ((PICK_SUBMIT_GROUP >= 0)) &&
        ((PICK_ENTRY_AT[0] == PICK_ENTRY_POS[PICK_SUBMIT_GROUP]))
}

pick_at_opens() {
    # Whether the focus is on an entry that opens a screen, or on its empty
    # page. The side submit item leaves the page before it on the path.
    ((!PICK_LAYOUT_FOCUS || PICK_LAYOUT_FOCUS == ${#PICK_PATH[@]})) && pick_opens "$PICK_ROOT" && ! pick_at_side_submit
}

pick_show_page() {
    # $1 = page group; restores its cursor and viewport, and retains the
    # container focus where the new path has a corresponding level.
    local level=$PICK_LAYOUT_FOCUS from depth
    if ((level > 1)); then from=${PICK_PATH[level - 1]}; fi
    PICK_PAGE_CURSOR[PICK_ROOT]=$PICK_CURSOR
    PICK_PAGE_OFFSET[PICK_ROOT]=$PICK_OFFSET
    if ((${PICK_SEARCH_ENABLED:-0} && ${#PICK_FOCUS[@]})); then
        PICK_SEARCH_PAGE_ITEM[PICK_ROOT]=${PICK_FOCUS[PICK_CURSOR]}
        if [[ $PICK_MODE == single ]]; then PICK_LAST_VISIBLE=${PICK_FOCUS[PICK_CURSOR]}; fi
    fi
    pick_layout_path "$1"
    if ((level > 1)) && [[ ${PICK_PATH[level - 1]-} != "$from" ]]; then
        depth=${#PICK_PATH[@]}
        ((level <= depth)) || level=$depth
        if ((depth)) && [[ ${PICK_LAYOUT_KIND[from]} == side && ${PICK_LAYOUT_KIND[${PICK_PATH[depth - 1]}]} == side ]]; then
            level=$depth
        elif [[ ${PICK_LAYOUT_KIND[from]} == tabs ]]; then
            while ((level > 1)) && [[ ${PICK_LAYOUT_KIND[${PICK_PATH[level - 1]}]} != tabs ]]; do level=$((level - 1)); done
        fi
        PICK_LAYOUT_FOCUS=$level
    fi
    pick_build_rows
    PICK_CURSOR=${PICK_PAGE_CURSOR[$1]:-0}
    PICK_OFFSET=${PICK_PAGE_OFFSET[$1]:-0}
    pick_normalize_cursor
    if [[ -n ${PICK_SEARCH_PAGE_ITEM[$1]+set} ]]; then pick_search_cursor "${PICK_SEARCH_PAGE_ITEM[$1]}"; fi
    if ((PICK_LAYOUT_FOCUS > ${#PICK_PATH[@]})); then PICK_LAYOUT_FOCUS=${#PICK_PATH[@]}; fi
}

pick_open_entry() {
    # $1 = entry group; follows its remembered choices to a page.
    local g=$1 IFS=' '
    local -a entries
    if ((g == PICK_SUBMIT_GROUP)) && [[ ${PICK_LAYOUT_KIND[0]-} == side ]]; then
        PICK_ENTRY_AT[0]=${PICK_ENTRY_POS[g]}
        PICK_LAYOUT_FOCUS=1
        return 0
    fi
    if [[ -n ${PICK_SEARCH_COUNT[0]+set} ]]; then
        pick_search_destination "$g" || return 0
        pick_show_page "$PICK_SEARCH_DEST"
        return
    fi
    while [[ -n ${PICK_ENTRIES[g]-} ]]; do
        entries=(${PICK_ENTRIES[g]})
        g=${entries[PICK_ENTRY_AT[g]]}
    done
    pick_show_page "$g"
}

pick_switch_page() {
    # $1 = -1 for the previous navigation unit, 1 for the next.
    local n=${#PICK_NAV_GROUPS[@]} page=${PICK_FIRST_PAGE[PICK_ROOT]:-$PICK_ROOT} at k
    if ((PICK_SEARCH_EMPTY == 0 && PICK_SUBMIT_GROUP >= 0)) && [[ ${PICK_LAYOUT_KIND[0]-} == side ]]; then
        if pick_at_side_submit; then PICK_ENTRY_AT[0]=0; PICK_LAYOUT_FOCUS=0
        else pick_open_entry "$PICK_SUBMIT_GROUP"; fi
        return 0
    fi
    ((n)) || return 0
    at=${PICK_NAV_UNIT[page]:-0}
    if [[ -z ${PICK_SEARCH_COUNT[0]+set} ]]; then
        pick_open_entry "${PICK_NAV_GROUPS[(at + $1 + n) % n]}"
    else
        for ((k=0; k<n; k++)); do
            at=$(((at + $1 + n) % n))
            if pick_search_nav_destination "$at"; then pick_show_page "$PICK_SEARCH_DEST"; break; fi
        done
    fi
    # Focus that stays on the rows moves to the innermost side column on
    # the path, so a page beside a column opens at its left edge.
    ((!PICK_LAYOUT_FOCUS && PICK_ROOT != page)) || return 0
    for ((k=${#PICK_PATH[@]}; k>0; k--)); do
        if [[ ${PICK_LAYOUT_KIND[${PICK_PATH[k - 1]}]} == side ]]; then PICK_LAYOUT_FOCUS=$k; break; fi
    done
}

pick_move_entry() {
    # $1 = -1 for the previous entry, 1 for the next. Tabs and a root
    # column cycle; an embedded column leaves at its ends.
    local g=${PICK_PATH[PICK_LAYOUT_FOCUS - 1]} to n at
    local -a entries=()
    pick_view_entries "$g"
    n=${#entries[@]}
    ((n)) || return 0
    to=$((at + $1))
    if ((to < 0 && PICK_SEARCH_ENABLED)) && [[ ${PICK_LAYOUT_KIND[g]} == side ]]; then
        if pick_search_climb_up "$g"; then return 0; fi
    fi
    if ((!g)) || [[ ${PICK_LAYOUT_KIND[g]} == tabs ]]; then to=$(((to + n) % n))
    elif ((to < 0)); then PICK_LAYOUT_FOCUS=$((PICK_LAYOUT_FOCUS - 1)); return 0
    elif ((to == n)); then
        if [[ ${PICK_WRAP_NAVIGATION:-1} != 0 ]]; then pick_open_entry "${entries[0]}"; PICK_LAYOUT_FOCUS=1; fi
        return 0
    fi
    if ((!g)) && [[ ${PICK_LAYOUT_KIND[0]} == side ]] && ((entries[to] == PICK_SUBMIT_GROUP)); then PICK_ENTRY_AT[0]=${PICK_ENTRY_POS[PICK_SUBMIT_GROUP]}
    else pick_open_entry "${entries[to]}"; fi
}

pick_turn_entry() {
    # $1 = -1 for the entry before, 1 for the one after, in the innermost
    # tabs. The focus stays in the rows, or goes to the tabs of an entry
    # that holds tabs of its own.
    local depth=${#PICK_PATH[@]}
    PICK_LAYOUT_FOCUS=$depth
    pick_move_entry "$1"
    if ((${#PICK_PATH[@]} > depth)); then PICK_LAYOUT_FOCUS=$((depth + 1)); else PICK_LAYOUT_FOCUS=0; fi
}

pick_focus_out() {
    # Leaves the rows for their container, or a container for its parent.
    if ((!PICK_LAYOUT_FOCUS)); then PICK_LAYOUT_FOCUS=${#PICK_PATH[@]}
    else PICK_LAYOUT_FOCUS=$((PICK_LAYOUT_FOCUS - 1)); fi
}

pick_focus_in() {
    # Moves from a container to its entry's container or rows.
    if ((PICK_LAYOUT_FOCUS == 1 && PICK_SEARCH_EMPTY == 0 && PICK_SUBMIT_GROUP >= 0)); then
        local at
        local -a entries=()
        pick_view_entries 0
        pick_open_entry "${entries[at]}"
        if ! pick_at_side_submit; then
            if ((${#PICK_PATH[@]} > 1)); then PICK_LAYOUT_FOCUS=2; else PICK_LAYOUT_FOCUS=0; fi
        fi
    elif ((PICK_LAYOUT_FOCUS < ${#PICK_PATH[@]})); then PICK_LAYOUT_FOCUS=$((PICK_LAYOUT_FOCUS + 1))
    else PICK_LAYOUT_FOCUS=0; fi
}

pick_number_action() {
    # With PICK_NUMBERS, a digit moves to the row of that number on the
    # page, and in a single choice a complete number also chooses it. With
    # ten rows or more, a digit that can start a longer number waits for
    # the next key.
    local first=$PICK_NUMBER_TYPED n=${#PICK_FOCUS[@]} number
    PICK_NUMBER_TYPED=
    [[ ${PICK_NUMBERS:-0} == 1 && $PICK_MODE != choices && -z $PICK_KEY_ACTION && $PICK_PRESSED == [0-9] ]] || return 0
    ((!PICK_CONFIRMING && !PICK_LAYOUT_FOCUS && n)) || return 0
    number=$((10#$first$PICK_PRESSED))
    ((number >= 1 && number <= n)) || return 0
    pick_focusable "${PICK_FOCUS[number - 1]}" || return 0
    PICK_MSG=
    PICK_CURSOR=$((number - 1))
    if ((number * 10 <= n)); then PICK_NUMBER_TYPED=$number; return 0; fi
    [[ $PICK_MODE != single ]] || PICK_KEY_ACTION=submit
}

pick_move_up() {
    # Up moves through the rows and out through tabs. Wrapping at the top
    # reaches the last row or the last entry of the innermost side column.
    local depth=${#PICK_PATH[@]} g at IFS=' '
    local -a entries
    if ((PICK_LAYOUT_FOCUS > 1)); then pick_focus_out
    elif ((PICK_LAYOUT_FOCUS == 1)); then
        [[ ${PICK_WRAP_NAVIGATION:-1} != 0 ]] || return 0
        g=${PICK_PATH[depth - 1]}
        if [[ ${PICK_LAYOUT_KIND[g]} == side ]]; then
            pick_view_entries "$g"
            pick_open_entry "${entries[${#entries[@]} - 1]}"
            PICK_LAYOUT_FOCUS=$depth
        else
            PICK_LAYOUT_FOCUS=0
            pick_edge_focusable -1 || PICK_CURSOR=0
        fi
    elif pick_focus_dir -1; then :
    elif ((!${#PICK_FOCUS[@]})) || ! pick_has_focusable; then pick_focus_out
    elif ((depth)) && [[ ${PICK_LAYOUT_KIND[${PICK_PATH[depth - 1]}]} == tabs ]]; then PICK_LAYOUT_FOCUS=$depth
    elif [[ ${PICK_WRAP_NAVIGATION:-1} != 0 ]]; then pick_edge_focusable -1; fi
}

pick_move_down() {
    # Down enters a tab or moves through the rows; a wrapped tab page
    # returns to the outermost bar, a side page to its first row.
    local depth=${#PICK_PATH[@]} child
    if ((PICK_LAYOUT_FOCUS)); then
        if ((PICK_SEARCH_ENABLED)); then
            child=${PICK_PATH[PICK_LAYOUT_FOCUS]:-$PICK_ROOT}
            # At zero root matches the remaining bar leads to Submit.
            if ((child != PICK_PATH[PICK_LAYOUT_FOCUS - 1])) && pick_search_open_group "$child"; then return 0; fi
        fi
        pick_focus_in
    elif pick_focus_dir 1; then :
    elif ((!${#PICK_FOCUS[@]})) || ! pick_has_focusable; then
        if ((PICK_SEARCH_ENABLED)); then pick_search_open_nearest || :; fi
    elif [[ ${PICK_WRAP_NAVIGATION:-1} != 0 ]]; then
        pick_edge_focusable 1
        if ((depth)) && [[ ${PICK_LAYOUT_KIND[${PICK_PATH[depth - 1]}]} == tabs ]]; then
            if ((PICK_SEARCH_ENABLED)) && pick_search_open_group 0; then return 0; fi
            PICK_LAYOUT_FOCUS=1
        elif ((PICK_SEARCH_ENABLED)); then pick_search_open_nearest || :; fi
    fi
}

pick_layout_action() {
    # Interprets the bound action at the current level. Esc and the Cancel
    # keys leave a level except at the top, where Cancel applies. Left and
    # right switch tabs, and go out of and into a column.
    local depth=${#PICK_PATH[@]} level=$PICK_LAYOUT_FOCUS kind
    if [[ $PICK_KEY_ACTION == leave ]]; then
        if ((!depth || level == 1)); then PICK_KEY_ACTION=; fi
        return 0
    fi
    if ((!depth)); then
        case $PICK_KEY_ACTION in left|right) PICK_KEY_ACTION= ;; esac
        return 0
    fi
    if [[ $PICK_PRESSED == Esc || $PICK_KEY_ACTION == cancel ]] && ((level != 1)); then PICK_KEY_ACTION=leave; return 0; fi
    if pick_at_opens; then
        case $PICK_KEY_ACTION in toggle|edit|submit) PICK_KEY_ACTION=opens; return 0 ;; esac
    fi
    if ((!level)); then
        kind=${PICK_LAYOUT_KIND[${PICK_PATH[depth - 1]}]}
        case $PICK_KEY_ACTION in
            left) if [[ $kind == side ]]; then PICK_KEY_ACTION=leave; else PICK_KEY_ACTION=prev_turn; fi ;;
            right) if [[ $kind == side ]]; then PICK_KEY_ACTION=; else PICK_KEY_ACTION=next_turn; fi ;;
        esac
    elif [[ ${PICK_LAYOUT_KIND[${PICK_PATH[level - 1]}]} == side ]]; then
        case $PICK_KEY_ACTION in
            up) PICK_KEY_ACTION=prev_entry ;;
            down) PICK_KEY_ACTION=next_entry ;;
            left) if ((level == 1)); then PICK_KEY_ACTION=; else PICK_KEY_ACTION=leave; fi ;;
            *)
                if pick_at_side_submit; then
                    case $PICK_KEY_ACTION in
                        toggle|edit) PICK_KEY_ACTION=submit ;;
                        right|prev_value|next_value|prev_group|next_group) PICK_KEY_ACTION= ;;
                    esac
                else
                    case $PICK_KEY_ACTION in
                        prev_value|next_value) PICK_KEY_ACTION= ;;
                        right|toggle|edit|submit) PICK_KEY_ACTION=open ;;
                        prev_group|next_group) PICK_LAYOUT_FOCUS=0 ;;
                    esac
                fi
                ;;
        esac
    else
        case $PICK_KEY_ACTION in
            left) PICK_KEY_ACTION=prev_entry ;;
            right) PICK_KEY_ACTION=next_entry ;;
            prev_value|next_value) PICK_KEY_ACTION= ;;
            toggle|edit|submit) PICK_KEY_ACTION=open ;;
            prev_group|next_group) PICK_LAYOUT_FOCUS=0 ;;
        esac
    fi
}

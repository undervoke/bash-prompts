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
    # tabs its two action rows take the indices after the real items.
    local g i n=${#PICK_LABEL[@]}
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
    for ((i=n; i<n+2; i++)); do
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
    ((!${#PICK_PATH[@]})) || PICK_TAB=${PICK_GID[PICK_ROOT]}
}

pick_build_layout() {
    # Builds reachable containers, page lookups, and the initial active path.
    local g page
    PICK_ENTRIES=(); PICK_ENTRY_AT=(); PICK_ENTRY_OF=(); PICK_ENTRY_POS=()
    PICK_FIRST_PAGE=(); PICK_PAGE_NAME=(); PICK_ITEM_PAGE=()
    PICK_NAV_GROUPS=(); PICK_NAV_UNIT=()
    PICK_PAGE_CURSOR=(); PICK_PAGE_OFFSET=()
    PICK_LAYOUT_FOCUS=0
    PICK_SUBMIT_GROUP=-1
    pick_layout_kinds || return 1
    pick_layout_walk 0 0 -1 '' || return 1
    page=${PICK_FIRST_PAGE[0]:-0}
    if [[ -n ${PICK_ENTRIES[0]-} ]]; then
        # Skip the synthetic root, so an empty ID can still name a flat tab.
        pick_group_index "${PICK_TAB-}" 1
        g=$PICK_GROUP_INDEX
        if ((g > 0)); then page=${PICK_FIRST_PAGE[g]:-$page}; fi
    fi
    if [[ $PICK_MODE == single ]] && ((PICK_INITIAL_INDEX >= 0)); then page=${PICK_ITEM_PAGE[PICK_INITIAL_INDEX]:-$page}; fi
    pick_layout_path "$page"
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

pick_show_page() {
    # $1 = page group; restores its cursor and viewport, and retains the
    # container focus where the new path has a corresponding level.
    local level=$PICK_LAYOUT_FOCUS from depth
    if ((level > 1)); then from=${PICK_PATH[level - 1]}; fi
    PICK_PAGE_CURSOR[PICK_ROOT]=$PICK_CURSOR
    PICK_PAGE_OFFSET[PICK_ROOT]=$PICK_OFFSET
    pick_layout_path "$1"
    if ((level > 1)) && [[ ${PICK_PATH[level - 1]-} != "$from" ]]; then
        depth=${#PICK_PATH[@]}
        ((level <= depth)) || level=$depth
        if [[ ${PICK_LAYOUT_KIND[from]} == side && ${PICK_LAYOUT_KIND[${PICK_PATH[depth - 1]}]} == side ]]; then
            level=$depth
        elif [[ ${PICK_LAYOUT_KIND[from]} == tabs ]]; then
            while ((level > 1)) && [[ ${PICK_LAYOUT_KIND[${PICK_PATH[level - 1]}]} != tabs ]]; do level=$((level - 1)); done
        fi
        PICK_LAYOUT_FOCUS=$level
    fi
    pick_build_rows
    PICK_CURSOR=${PICK_PAGE_CURSOR[$1]:-0}
    PICK_OFFSET=${PICK_PAGE_OFFSET[$1]:-0}
}

pick_open_entry() {
    # $1 = entry group; follows its remembered choices to a page.
    local g=$1 IFS=' '
    local -a entries
    while [[ -n ${PICK_ENTRIES[g]-} ]]; do
        entries=(${PICK_ENTRIES[g]})
        g=${entries[PICK_ENTRY_AT[g]]}
    done
    pick_show_page "$g"
}

pick_switch_page() {
    # $1 = -1 for the previous navigation unit, 1 for the next.
    local n=${#PICK_NAV_GROUPS[@]} at=${PICK_NAV_UNIT[PICK_ROOT]}
    pick_open_entry "${PICK_NAV_GROUPS[(at + $1 + n) % n]}"
}

pick_move_entry() {
    # $1 = -1 for the previous entry, 1 for the next. Tabs and a root
    # column cycle; an embedded column leaves at its ends.
    local g=${PICK_PATH[PICK_LAYOUT_FOCUS - 1]} to n IFS=' '
    local -a entries=(${PICK_ENTRIES[g]})
    n=${#entries[@]}
    to=$((PICK_ENTRY_AT[g] + $1))
    if ((!g)) || [[ ${PICK_LAYOUT_KIND[g]} == tabs ]]; then to=$(((to + n) % n))
    elif ((to < 0)); then PICK_LAYOUT_FOCUS=$((PICK_LAYOUT_FOCUS - 1)); return 0
    elif ((to == n)); then
        if [[ ${PICK_WRAP_NAVIGATION:-1} != 0 ]]; then pick_open_entry "${entries[0]}"; PICK_LAYOUT_FOCUS=1; fi
        return 0
    fi
    if ((!g)) && [[ ${PICK_LAYOUT_KIND[0]} == side ]] && ((entries[to] == PICK_SUBMIT_GROUP)); then PICK_ENTRY_AT[0]=$to
    else pick_open_entry "${entries[to]}"; fi
}

pick_focus_out() {
    # Leaves the rows for their container, or a container for its parent.
    if ((!PICK_LAYOUT_FOCUS)); then PICK_LAYOUT_FOCUS=${#PICK_PATH[@]}
    else PICK_LAYOUT_FOCUS=$((PICK_LAYOUT_FOCUS - 1)); fi
}

pick_focus_in() {
    # Moves from a container to its entry's container or rows.
    if ((PICK_LAYOUT_FOCUS < ${#PICK_PATH[@]})); then PICK_LAYOUT_FOCUS=$((PICK_LAYOUT_FOCUS + 1))
    else PICK_LAYOUT_FOCUS=0; fi
}

pick_move_up() {
    # Up moves through the rows and out through tabs. Wrapping at the top
    # reaches the last row or the last entry of the innermost side column.
    local depth=${#PICK_PATH[@]} g IFS=' '
    local -a entries
    if ((PICK_LAYOUT_FOCUS > 1)); then pick_focus_out
    elif ((PICK_LAYOUT_FOCUS == 1)); then
        [[ ${PICK_WRAP_NAVIGATION:-1} != 0 ]] || return 0
        g=${PICK_PATH[depth - 1]}
        if [[ ${PICK_LAYOUT_KIND[g]} == side ]]; then
            entries=(${PICK_ENTRIES[g]})
            pick_open_entry "${entries[${#entries[@]} - 1]}"
            PICK_LAYOUT_FOCUS=$depth
        else PICK_LAYOUT_FOCUS=0; PICK_CURSOR=$((${#PICK_FOCUS[@]} - 1)); fi
    elif ((PICK_CURSOR > 0)); then PICK_CURSOR=$((PICK_CURSOR - 1))
    elif ((depth)) && [[ ${PICK_LAYOUT_KIND[${PICK_PATH[depth - 1]}]} == tabs ]]; then PICK_LAYOUT_FOCUS=$depth
    elif [[ ${PICK_WRAP_NAVIGATION:-1} != 0 ]]; then PICK_CURSOR=$((${#PICK_FOCUS[@]} - 1)); fi
}

pick_move_down() {
    # Down enters a tab or moves through the rows; a wrapped tab page
    # returns to the outermost bar, a side page to its first row.
    local depth=${#PICK_PATH[@]}
    if ((PICK_LAYOUT_FOCUS)); then pick_focus_in
    elif ((PICK_CURSOR < ${#PICK_FOCUS[@]} - 1)); then PICK_CURSOR=$((PICK_CURSOR + 1))
    elif [[ ${PICK_WRAP_NAVIGATION:-1} != 0 ]]; then
        PICK_CURSOR=0
        if ((depth)) && [[ ${PICK_LAYOUT_KIND[${PICK_PATH[depth - 1]}]} == tabs ]]; then PICK_LAYOUT_FOCUS=1; fi
    fi
}

pick_layout_action() {
    # Interprets the bound action at the current level. Esc always leaves
    # a level except at the top, where the caller's binding applies.
    local depth=${#PICK_PATH[@]} level=$PICK_LAYOUT_FOCUS
    ((depth)) || return 0
    if [[ $PICK_PRESSED == Esc ]] && ((level != 1)); then PICK_KEY_ACTION=leave; return 0; fi
    if ((!level)); then
        if [[ $PICK_KEY_ACTION == prev_value && ${PICK_LAYOUT_KIND[${PICK_PATH[depth - 1]}]} == side ]]; then PICK_KEY_ACTION=leave; fi
    elif [[ ${PICK_LAYOUT_KIND[${PICK_PATH[level - 1]}]} == side ]]; then
        case $PICK_KEY_ACTION in
            up) PICK_KEY_ACTION=prev_entry ;;
            down) PICK_KEY_ACTION=next_entry ;;
            *)
                if pick_at_side_submit; then
                    case $PICK_KEY_ACTION in
                        toggle|edit) PICK_KEY_ACTION=submit ;;
                        prev_value|next_value|prev_group|next_group) PICK_KEY_ACTION= ;;
                    esac
                else
                    case $PICK_KEY_ACTION in
                        prev_value) PICK_KEY_ACTION= ;;
                        next_value|toggle|edit) PICK_KEY_ACTION=open ;;
                        prev_group|next_group) PICK_LAYOUT_FOCUS=0 ;;
                        submit) [[ $PICK_MODE != single ]] || PICK_KEY_ACTION=open ;;
                    esac
                fi
                ;;
        esac
    else
        case $PICK_KEY_ACTION in
            prev_value) PICK_KEY_ACTION=prev_entry ;;
            next_value) PICK_KEY_ACTION=next_entry ;;
            toggle|edit) PICK_KEY_ACTION=open ;;
            prev_group|next_group) PICK_LAYOUT_FOCUS=0 ;;
            submit) [[ $PICK_MODE != single ]] || PICK_KEY_ACTION=open ;;
        esac
    fi
}
